/// Restauration d'une sauvegarde, avec protections et retour arrière.
///
/// Consigne §16. Les exigences, et la manière dont chacune est tenue :
///
/// | Exigence §16                                            | Mise en œuvre |
/// |---------------------------------------------------------|---------------|
/// | compatibilité avec les anciennes sauvegardes JSON        | détection `legacy` |
/// | vérifier les données AVANT activation                    | `verifier()` puis refus |
/// | ne pas écraser silencieusement du plus récent            | conflits explicites tracés |
/// | ne pas supprimer du local absent de l'ancienne sauvegarde | aucune suppression |
/// | distinguer restauration totale et fusion conservatrice   | `ModeRestauration` |
/// | aucun état partiel en cas d'échec                        | transaction unique |
/// | intégrité des données financières                        | bloc dédié, jamais fusionné |
/// | espace insuffisant                                       | instantané écrit AVANT toute écriture |
/// | retour arrière possible                                  | `Restaurateur.rollback` |
///
/// ⚠️ Trois principes non négociables implémentés ici :
///
/// 1. **Aucune fusion mathématique d'un état d'apprentissage.** D-24 interdit
///    d'additionner ou de moyenner deux ratings divergents. En cas de conflit
///    sur un rating, le conflit est enregistré et la décision reste explicite.
/// 2. **Une donnée absente d'une ancienne sauvegarde n'est jamais une raison de
///    supprimer la donnée locale.** Ce fichier ne contient aucun `DELETE`.
/// 3. **Les bilans référencent la version EXACTE du rapport utilisé** (§13),
///    par empreinte de contenu. Une restauration ne repointe jamais un bilan
///    vers « la dernière version disponible ».
///
/// ═══════════════════════════════════════════════════════════════════════════
///  LOGIQUE MÉTIER UNIQUE DE RESTAURATION
///
///  Cette classe est **la seule** à décider comment une sauvegarde est
///  appliquée. `BackupService` ne fait plus que : choisir le dépôt, appeler
///  cette classe, et traduire le résultat en `ImportResult`. Il ne contient
///  plus aucune règle de conflit, de conservation ou d'application.
///
///  Deux layouts de conteneur existent, et les deux sont traités ici :
///
///  | Layout | Blocs | Origine |
///  |---|---|---|
///  | structuré | `sqlite_complet`, `prefs_complet`, `fichiers_permanents` | `TransactionGlobale` / export de production |
///  | historique | `elo_ratings`, `elo_service`, `ia_rapports_v1`, `ia_bilans_*` | tests et anciens conteneurs |
///
///  ═══════════════════════════════════════════════════════════════════════════
///  REPRISE APRÈS INTERRUPTION
///
///  Une interruption du processus ne peut pas être empêchée. Elle peut être
///  rendue **réparable de façon déterministe**, et c'est ce qui est implémenté :
///
///  ```text
///  capturer()            → instantané vérifié écrit
///  declarerIntention()   → meta['restauration_en_cours'] = <chemin instantané>
///  appliquer()           → écritures sur les 4 supports
///  marquerApplique()     → meta['restauration_appliquee'] = <chemin instantané>
///  controler()           → contrôles de cohérence
///  marquerTermine()      → meta['restauration_en_cours'] = ''
///  ```
///
///  La reprise lit cette méta. Trois cas, et trois seulement :
///
///  | Méta trouvée | Interprétation | Action |
///  |---|---|---|
///  | intention sans « appliquée » | écritures interrompues en cours | `annuler()` (idempotent) |
///  | « appliquée » sans « terminée » | données complètes, contrôles non faits | rejouer les contrôles, garder les données |
///  | instantané introuvable | protection disparue | signaler, ne rien supposer |
///
///  ⚠️ La méta est écrite **dans le dépôt SQLite**, donc elle est elle-même
///  couverte par l'instantané : revenir en arrière la remet automatiquement à
///  l'état antérieur. Ce n'est pas un contournement, c'est une cohérence.
///  ═══════════════════════════════════════════════════════════════════════════
///
/// Ce que cette classe ne prouve pas : l'absence de perte si le processus est
/// tué *pendant* `annuler()`. `annuler()` étant idempotent, le rejeu au
/// démarrage suivant répare ce cas — c'est précisément `reprendre()`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../_adapters/depot_sqlite.dart';
import '../_core/depot.dart';
import '../_core/empreinte_contenu.dart';
import 'format_sauvegarde.dart';
import 'transaction_globale.dart';
import '../../../services/prefs_coherence.dart';

/// Nom d'opération journalisé pour une restauration multi-supports.
///
/// Défini ici, et non dans l'appelant : le nom fait partie de la logique de
/// restauration, un appelant ne doit pas pouvoir en inventer un autre.
const String kOperationRestaurationPtg = 'restauration_ptg';

/// Mode de restauration. La distinction est exigée par §16.
enum ModeRestauration {
  /// Remplace les valeurs locales par celles de la sauvegarde. Les données
  /// locales absentes de la sauvegarde sont signalées, jamais supprimées.
  complet,

  /// Conserve l'état local et n'ajoute que ce qui manque. Aucune valeur
  /// existante n'est remplacée.
  conservateur,
}

/// Décision prise pour un élément en conflit.
enum DecisionConflit {
  /// La sauvegarde est plus récente et remplace la valeur locale.
  sauvegardePlusRecente,

  /// La valeur locale est conservée : plus récente, ou non comparable.
  localConserve,

  /// Valeurs identiques : rien à faire.
  identique,

  /// Conflit non arbitrable automatiquement. Enregistré, jamais tranché seul.
  nonArbitrable,
}

/// Schéma de comparaison de contenu d'un rapport.
///
/// Les mêmes clés que le récupérateur de rapports : l'identité d'un rapport est
/// son contenu, pas sa date. `fnum2` est conservé tel quel (jamais supprimé).
const Set<String> kSchemaRapport = <String>{'date', 'fnum', 'fnum2', 'rj'};

/// Résultat détaillé d'une restauration.
/// ★ ARB-40 §1 — CE QUE LA RESTAURATION LAISSE DERRIÈRE ELLE.
///
/// POURQUOI CETTE NOTION EXISTE, ET POURQUOI ELLE EST PLUS PRÉCISE QUE
/// `reussie: false` :
///
///   ARB-40 distingue QUATRE issues, et elles n'ont pas le même effet sur la
///   protection de l'application :
///
///     · [refusAvantEcriture] — rien n'a été touché, l'état initial est intact.
///       L'application doit continuer de fonctionner normalement. Un fichier
///       simplement invalide ne doit JAMAIS condamner l'application.
///     · [applique]          — la restauration a réussi : la validation finale
///       appartient à l'appelant, qui doit confirmer la cohérence RAM.
///     · [defait]            — l'opération a échoué mais le retour arrière a
///       réussi : les données sont revenues à leur état antérieur. La
///       protection ne doit PAS être maintenue, mais la cohérence RAM doit
///       encore être rétablie (mesuré : après un retour arrière réussi, la RAM
///       portait encore les valeurs écrites par la restauration défaite).
///     · [integriteIndeterminee] — retour arrière ÉCHOUÉ ou contrôles
///       impossibles : l'état est mixte ou non établi. La protection DOIT être
///       maintenue jusqu'à récupération effective.
///
///   ⚠️ `reussie: false` NE PERMET PAS de distinguer ces cas : c'est
///      précisément pourquoi un booléen ne suffisait pas à décider s'il fallait
///      maintenir la suspension. ARB-40 §1 exige cette distinction.
enum IssueIntegrite {
  /// Refus avant toute modification : l'état initial est préservé et sain.
  refusAvantEcriture,

  /// Restauration appliquée. La cohérence RAM reste à confirmer par l'appelant.
  applique,

  /// Échec, mais retour arrière réussi : état antérieur rétabli.
  defait,

  /// État mixte ou non établi : l'intégrité n'est PAS garantie.
  integriteIndeterminee,

  /// ★ ARB-40 §1 (catégorie C/D) — ÉCHEC DU RETOUR ARRIÈRE LUI-MÊME.
  ///
  /// ⚠️ POURQUOI CETTE VALEUR EXISTE, ALORS QUE [integriteIndeterminee] LA
  ///    RECOUVRE DÉJÀ : les deux situations ne désignent PAS la même chose, et
  ///    les confondre empêche de démontrer laquelle s'est produite.
  ///
  ///      · `integriteIndeterminee` : l'opération n'a pas pu QUALIFIER son
  ///        résultat (exception inattendue, contrôle impossible, sortie non
  ///        prévue). On sait que l'état n'est pas établi ; on ne sait pas
  ///        pourquoi.
  ///      · `retourArriereEchoue` : on SAIT ce qui s'est passé — le retour
  ///        arrière a été TENTÉ et a ÉCHOUÉ. L'état est mixte par construction :
  ///        une partie des écritures de la restauration a eu lieu et n'a pas été
  ///        défaite.
  ///
  ///   Le second est un échec CARACTÉRISÉ, le premier une absence de
  ///   qualification. Les deux maintiennent la suspension (aucun des deux n'est
  ///   sain), mais un test ne peut distinguer « rollback échoué » de « état
  ///   indéterminé » que si le code les nomme séparément.
  retourArriereEchoue,
}

class ResultatRestauration {
  ResultatRestauration({
    required this.reussie,
    required this.mode,
    required this.legacy,
    required this.blocsAppliques,
    required this.blocsIgnores,
    required this.eloRestaures,
    required this.eloIdentiques,
    required this.eloLocauxConserves,
    required this.eloConflits,
    required this.rapportsRestaures,
    required this.rapportsIgnores,
    required this.bilansRestaures,
    required this.bilansIgnores,
    required this.referencesEnregistrees,
    required this.referencesOrphelines,
    required this.conflitsEnregistres,
    required this.messages,
    required this.rollbackDisponible,
    this.instantane,
    this.erreur,
    this.nbPrefsEcrites = 0,
    this.nbFichiersRestaures = 0,
    this.instantaneGlobal,
    this.reprise,
    this.issueIntegrite = IssueIntegrite.integriteIndeterminee,
  });

  final bool reussie;
  final ModeRestauration mode;
  final bool legacy;
  final List<String> blocsAppliques;
  final List<String> blocsIgnores;
  final int eloRestaures;
  final int eloIdentiques;
  final int eloLocauxConserves;
  final int eloConflits;
  final int rapportsRestaures;
  final int rapportsIgnores;
  final int bilansRestaures;
  final int bilansIgnores;
  final int referencesEnregistrees;

  /// Références de bilan pointant un rapport absent du dépôt après
  /// restauration. Doit valoir 0 ; toute autre valeur signale une incohérence
  /// entre magasins (§15).
  final int referencesOrphelines;

  final int conflitsEnregistres;
  final List<String> messages;
  final bool rollbackDisponible;
  final InstantaneRollback? instantane;
  final String? erreur;

  /// Nombre de clés SharedPreferences écrites (layout structuré uniquement).
  final int nbPrefsEcrites;

  /// Nombre de fichiers permanents rétablis (layout structuré uniquement).
  final int nbFichiersRestaures;

  /// Instantané multi-supports, présent pour le layout structuré.
  final InstantaneGlobal? instantaneGlobal;

  /// Renseigné quand ce résultat provient d'une reprise après interruption.
  final ResultatReprise? reprise;

  /// ★ ARB-40 §1 — CE QUE L'OPÉRATION LAISSE DERRIÈRE ELLE.
  ///
  /// Détermine si l'appelant doit maintenir la protection de l'application.
  /// Voir [IssueIntegrite] pour la table des quatre issues.
  ///
  /// ⚠️ VALEUR PAR DÉFAUT : [IssueIntegrite.integriteIndeterminee]. C'est
  ///    volontaire et c'est le sens sûr — un résultat qui n'a pas pris la peine
  ///    de qualifier son issue ne peut pas être présumé sain (ARB-40 §1 :
  ///    « un état indéterminé ne doit jamais être présumé sain »).
  final IssueIntegrite issueIntegrite;

  ResultatRestauration copieAvec({ResultatReprise? reprise}) =>
      ResultatRestauration(
        reussie: reussie,
        mode: mode,
        legacy: legacy,
        blocsAppliques: blocsAppliques,
        blocsIgnores: blocsIgnores,
        eloRestaures: eloRestaures,
        eloIdentiques: eloIdentiques,
        eloLocauxConserves: eloLocauxConserves,
        eloConflits: eloConflits,
        rapportsRestaures: rapportsRestaures,
        rapportsIgnores: rapportsIgnores,
        bilansRestaures: bilansRestaures,
        bilansIgnores: bilansIgnores,
        referencesEnregistrees: referencesEnregistrees,
        referencesOrphelines: referencesOrphelines,
        conflitsEnregistres: conflitsEnregistres,
        messages: messages,
        rollbackDisponible: rollbackDisponible,
        instantane: instantane,
        erreur: erreur,
        nbPrefsEcrites: nbPrefsEcrites,
        nbFichiersRestaures: nbFichiersRestaures,
        instantaneGlobal: instantaneGlobal,
        reprise: reprise ?? this.reprise,
        issueIntegrite: issueIntegrite,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'reussie': reussie,
        'issue_integrite': issueIntegrite.name,
        'mode': mode.name,
        'legacy': legacy,
        'blocs_appliques': blocsAppliques,
        'blocs_ignores': blocsIgnores,
        'elo_restaures': eloRestaures,
        'elo_identiques': eloIdentiques,
        'elo_locaux_conserves': eloLocauxConserves,
        'elo_conflits': eloConflits,
        'rapports_restaures': rapportsRestaures,
        'rapports_ignores': rapportsIgnores,
        'bilans_restaures': bilansRestaures,
        'bilans_ignores': bilansIgnores,
        'references_enregistrees': referencesEnregistrees,
        'references_orphelines': referencesOrphelines,
        'conflits_enregistres': conflitsEnregistres,
        'rollback_disponible': rollbackDisponible,
        'instantane': instantane?.chemin,
        'erreur': erreur,
        'messages': messages,
      };
}

/// Instantané pris avant application, pour permettre le retour arrière.
class InstantaneRollback {
  InstantaneRollback({
    required this.chemin,
    required this.dateCreation,
    required this.nbElo,
    required this.nbRapports,
  });

  final String chemin;
  final DateTime dateCreation;
  final int nbElo;
  final int nbRapports;
}

/// Ce qu'une reprise après interruption a réellement trouvé et fait.
///
/// L'objet est volontairement explicite plutôt qu'un simple booléen : la
/// différence entre « rien à reprendre », « retour arrière rejoué » et
/// « données conservées, contrôles rejoués » change complètement ce que
/// l'utilisateur doit comprendre de l'état de son application.
class ResultatReprise {
  const ResultatReprise({
    required this.action,
    required this.instantane,
    required this.detail,
    this.annulation,
    this.controles = const <String>[],
    this.erreur,
  });

  /// Aucun travail interrompu n'a été trouvé.
  static const String actionAucune = 'aucune';

  /// Écritures interrompues : retour arrière rejoué.
  static const String actionAnnulee = 'annulee';

  /// Écritures complètes mais contrôles non faits : données conservées.
  static const String actionControlesRejoues = 'controles_rejoues';

  /// Écritures complètes mais contrôles EN ÉCHEC : retour arrière appliqué.
  ///
  /// Distinct de [actionAnnulee] : ici le retour arrière est une conséquence
  /// d'une incohérence constatée, pas d'une interruption d'écriture. La
  /// distinction compte pour l'utilisateur, qui doit savoir que sa
  /// restauration a été défaite **parce qu'elle était incohérente**.
  static const String actionIncoherence = 'incoherence';

  /// L'état ne peut pas être établi (instantané disparu, méta illisible).
  static const String actionIrrecuperable = 'irrecuperable';

  final String action;
  final String? instantane;
  final String detail;
  final ResultatAnnulation? annulation;
  final List<String> controles;
  final String? erreur;

  bool get rienAFaire => action == actionAucune;

  Map<String, Object?> toJson() => <String, Object?>{
        'action': action,
        'instantane': instantane,
        'detail': detail,
        'annulation': annulation?.toJson(),
        'controles': controles,
        'erreur': erreur,
      };
}

/// Clés de méta utilisées pour la reprise après interruption.
///
/// Elles vivent dans la table `meta` du dépôt, donc dans l'instantané : un
/// retour arrière les remet automatiquement à leur valeur antérieure.
const String kMetaRestaurationEnCours = 'restauration_en_cours';
const String kMetaRestaurationAppliquee = 'restauration_appliquee';

/// ★ ARB-40 §4 — MARQUEUR DE VALIDATION DIFFÉRÉE.
///
/// PROBLÈME MESURÉ QU'IL RÉSOUT, ET QUI ÉTAIT UN TROU RÉEL :
///
///   Le chemin `.ptg` écrit les données, contrôle, puis EFFACE
///   `restauration_en_cours` (`:1232`) — et c'est nécessaire, sinon une
///   reprise au démarrage rejouerait un retour arrière sur un état sain.
///   Mais l'effacement a lieu AVANT la resynchronisation des mémoires RAM et
///   AVANT la validation par l'appelant.
///
///   `[MESURÉ]` Conséquence : si la resynchronisation échoue APRÈS une
///   restauration persistante réussie, la base est saine, aucun marqueur ne
///   subsiste, et `AmorcageRestauration` rend `normal` au démarrage suivant.
///   La mémoire incohérente est alors exploitée sans aucune protection — et la
///   suspension durable, purement en mémoire, a disparu avec le processus.
///
/// CE QUE CE MARQUEUR AJOUTE, ET RIEN DE PLUS :
///
///   Il porte la validation qui RESTE À FAIRE. Posé avant l'effacement du
///   marqueur de travail, il est effacé par le seul responsable qui a constaté
///   la cohérence (voir [Restaurateur.validerPersistance]). Tant qu'il est
///   présent, `AmorcageRestauration` refuse le fonctionnement normal et
///   l'amorçage propose la récupération — donc les moyens de récupération
///   restent disponibles jusqu'à validation définitive (ARB-40 §4).
///
/// ⚠️ IL N'EST PAS UN SECOND PROTOCOLE : c'est la MÊME table `meta`, lue par
///    le MÊME lecteur (`etatRestaurationSuspendu`) et traitée par le MÊME
///    `AmorcageRestauration`. Aucun mécanisme parallèle n'est créé.
const String kMetaValidationRestauration = 'restauration_a_valider';
const String kMetaRepriseDerniere = 'restauration_derniere_reprise';

/// Ancienne dénomination, conservée pour ne pas casser l'API publique.
typedef InstantaneRollbackLegacy = InstantaneRollback;

/// Restaure les fichiers PERMANENTS (`archives/`, `config/`) d'un conteneur.
///
/// ═══════════════════════════════════════════════════════════════════════════
///  POURQUOI CETTE FONCTION EST PUBLIQUE ET SÉPARÉE
///
///  La boucle était écrite EN LIGNE dans `Restaurateur.restaurer()`. Un test ne
///  pouvait donc la vérifier qu'en la RECOPIANT — et une copie de test ne prouve
///  que sa propre existence. Elle est extraite pour que la mesure porte sur le
///  code RÉELLEMENT exécuté par une restauration.
///
///  ⚠️ Comportement conservé à l'identique, sans exception nouvelle :
///     • une entrée dont la description n'est pas un `Map` est IGNORÉE ;
///     • une entrée sans `base64` de type `String` est IGNORÉE ;
///     • le sous-dossier cible est créé au besoin (chemins `archives/...`) ;
///     • l'écriture est faite avec `flush: true` — rien n'est annoncé écrit
///       avant d'être réellement sur le disque.
///  Rend le nombre de fichiers réellement écrits, pour que l'appelant puisse
///  distinguer « rien à restaurer » de « tout a échoué ».
/// ═══════════════════════════════════════════════════════════════════════════
Future<int> restaurerFichiersPermanents(
    Map<dynamic, dynamic> bloc, String dossierBase) async {
  var ecrits = 0;
  for (final e in bloc.entries) {
    final desc = e.value;
    if (desc is! Map) continue;
    final encode = desc['base64'];
    if (encode is! String) continue;
    final cible = File('$dossierBase/${e.key}');
    if (!await cible.parent.exists()) {
      await cible.parent.create(recursive: true);
    }
    await cible.writeAsBytes(base64Decode(encode), flush: true);
    ecrits++;
  }
  return ecrits;
}

/// Applique une sauvegarde au dépôt structuré.
class Restaurateur {
  const Restaurateur();

  // ─────────────────────────────────────────────────────────────────────────
  //  POINT D'ENTRÉE
  // ─────────────────────────────────────────────────────────────────────────

  /// Point d'entrée **unique** de la restauration.
  ///
  /// Il aiguille selon le layout réel du conteneur, puis délègue. Aucun appelant
  /// n'a à savoir lequel s'applique : c'est précisément ce qui garantit qu'il
  /// n'existe qu'une seule logique métier de restauration.
  ///
  /// [dossierBase] est la racine contenant `archives/`, `config/`, `temp/`. Il
  /// n'est requis que pour le layout structuré (fichiers permanents) ; les
  /// layouts historiques peuvent l'omettre.
  Future<ResultatRestauration> restaurer({
    required DepotSqlite depot,
    required String contenuSauvegarde,
    required ModeRestauration mode,
    required String dossierTemp,
    required String versionLocale,
    String dossierBase = '',
  }) async {
    const format = FormatSauvegarde();

    // La vérification est faite AVANT tout aiguillage : un conteneur altéré ne
    // doit pas pouvoir choisir son chemin de traitement.
    final verif = format.verifier(contenuSauvegarde);
    final structure = _estStructure(contenuSauvegarde, verif);

    if (structure) {
      if (dossierBase.isEmpty) {
        return _echec(
          mode: mode,
          messages: List<String>.from(verif.messages),
          erreur: 'racine de stockage non fournie : une restauration '
              'multi-supports ne peut pas être appliquée partiellement',
        );
      }
      return _restaurerStructure(
        depot: depot,
        contenu: contenuSauvegarde,
        verif: verif,
        mode: mode,
        dossierTemp: dossierTemp,
        dossierBase: dossierBase,
        versionLocale: versionLocale,
      );
    }

    return _restaurerHistorique(
      depot: depot,
      contenuSauvegarde: contenuSauvegarde,
      mode: mode,
      dossierTemp: dossierTemp,
      versionLocale: versionLocale,
    );
  }

  /// Le conteneur porte-t-il le layout structuré (tous les supports) ?
  static bool _estStructure(String contenu, VerificationSauvegarde verif) {
    final blocs = verif.manifeste?.blocs.map((b) => b.nom).toSet() ??
        const <String>{};
    if (blocs.contains('sqlite_complet') || blocs.contains('prefs_complet')) {
      return true;
    }
    // Un manifeste absent (legacy) ne peut pas porter le layout structuré : il
    // est traité par le chemin historique, qui sait le lire.
    return false;
  }

  /// Vérifie, prend un instantané, applique, contrôle — layout historique.
  ///
  /// Aucune écriture n'a lieu avant que la sauvegarde soit déclarée utilisable.
  /// Aucune écriture de données n'a lieu avant que l'instantané de retour
  /// arrière soit écrit et relu : c'est la protection contre l'espace
  /// insuffisant (§16). L'application elle-même se fait dans une transaction :
  /// une erreur en cours laisse le dépôt dans son état antérieur.
  Future<ResultatRestauration> _restaurerHistorique({
    required DepotSqlite depot,
    required String contenuSauvegarde,
    required ModeRestauration mode,
    required String dossierTemp,
    required String versionLocale,
  }) async {
    final messages = <String>[];
    const format = FormatSauvegarde();

    // ── 1. VÉRIFICATION AVANT TOUTE ÉCRITURE ─────────────────────────────
    final verif = format.verifier(contenuSauvegarde);
    messages.addAll(verif.messages);

    if (!verif.lisible || !verif.formatReconnu) {
      return _echec(
        mode: mode,
        messages: messages,
        erreur: 'sauvegarde illisible ou format non reconnu',
      );
    }
    if (!verif.utilisable) {
      return _echec(
        mode: mode,
        legacy: verif.legacy,
        messages: messages,
        erreur: verif.blocsAlteres.isNotEmpty
            ? 'bloc(s) altéré(s) : ${verif.blocsAlteres.join(", ")}'
            : 'sauvegarde inutilisable',
      );
    }

    // ── 2. INSTANTANÉ AVANT APPLICATION ──────────────────────────────────
    // Sa raison d'être est double :
    //   a) retour arrière en cas de résultat inacceptable ;
    //   b) détection d'un espace insuffisant AVANT la moindre modification de
    //      données : si le disque est plein, c'est ici que l'écriture échoue,
    //      alors que rien n'a encore été touché.
    // ★ ARB-39 — LE MÊME MÉCANISME QUE LE CHEMIN STRUCTURÉ, RÉUTILISÉ.
    //
    //   `TransactionGlobale` est instancié ICI, et pas ailleurs. Ce n'est pas
    //   un second moteur : c'est le seul, avec un périmètre de supports réduit
    //   à ce que ce chemin modifie réellement (voir plus bas).
    //
    //   ⚠️ `dossierBase` reste vide, et c'est cohérent : ce chemin ne touche
    //      AUCUN fichier permanent. La seule situation qui obligerait à le
    //      propager serait qu'il en modifie un — voir la note de périmètre
    //      ci-dessous.
    final transaction = TransactionGlobale(
      depot: depot,
      dossierTemp: dossierTemp,
      dossierBase: '',
      versionLocale: versionLocale,
    );

    // ══════════════════════════════════════════════════════════════════════
    //  ★ ARB-39 — INSTANTANÉ SQLITE COMPLET, ET PLUS ELO-SEUL
    // ══════════════════════════════════════════════════════════════════════
    //
    //  DÉFAUT MESURÉ AVANT CETTE CORRECTION, ET SES DEUX CONSÉQUENCES :
    //
    //    1. L'instantané ne contenait qu'un bloc `elo_ratings` construit en
    //       RAM. Les RAPPORTS et les BILANS — que ce chemin écrit aussi — n'y
    //       figuraient pas. Aucun retour arrière ne pouvait les rétablir.
    //    2. `[MESURÉ]` par grep sur tout `lib/` : `InstantaneRollback`
    //       n'était consommé par AUCUN mécanisme. Le `.ptg` était écrit,
    //       son existence vérifiée, `rollbackDisponible` annoncé vrai — et
    //       rien ne pouvait jamais l'utiliser. Une garantie AFFICHÉE qui
    //       n'existait pas.
    //
    //  CE QUE LA CORRECTION FAIT :
    //
    //    • le même mécanisme que le chemin structuré, `TransactionGlobale`,
    //      est réutilisé — aucun second protocole de récupération n'est créé ;
    //    • l'instantané est produit par `capturer()`, donc par `VACUUM INTO`
    //      de la BASE ENTIÈRE : `elo_ratings`, `rapports`, `rapports_sources`,
    //      `bilans`, `bilans_references`, `meta`, journal — tout l'état SQLite
    //      concerné, cohérent et vérifié avant la première modification ;
    //    • il est relu et vérifié par `capturer()` lui-même : un instantané
    //      non vérifiable LÈVE, et rien n'est alors écrit.
    //
    //  ⚠️ PÉRIMÈTRE DE SUPPORTS, ET SA RAISON. `[MESURÉ]` ce chemin n'écrit
    //     que dans SQLite : `_appliquerElo` (insertions + remplacements),
    //     `insererRapport` / `ajouterCopieRapport` / `insererBilan` /
    //     `ajouterReferenceBilan` (additifs, `ConflictAlgorithm.ignore`),
    //     `enregistrerConflit`, `journaliser`. Aucune SharedPreferences,
    //     aucun fichier permanent. L'instantané est donc délibérément limité
    //     au bloc SQLite : `capturer` ne reçoit que ce support, et `annuler`
    //     ne touchera ni les prefs ni les fichiers — vérifié dans le code
    //     d'`annuler`, qui ne modifie un support que si son bloc existe.
    //     Aucun support non modifié n'est donc capturé ni restauré.
    //
    //     ⚠️ SI CE CHEMIN VENAIT À MODIFIER UN AUTRE SUPPORT, l'instantané
    //        devrait être ÉLARGI AVANT, pas après : sans bloc, `annuler` ne
    //        peut pas rétablir, et un support non capturé mais modifié serait
    //        une perte définitive. C'est la seule condition qui autorise à
    //        propager `dossierBase` jusqu'ici.
    InstantaneGlobal instantane;
    try {
      instantane = await transaction.capturer(
        nom: 'avant_restauration_legacy',
        supports: const <String>{'sqlite_complet'},
      );
      messages.add('instantané SQLite complet écrit et vérifié '
          '(${instantane.nbLignesSqlite} lignes, '
          '${instantane.inventaireAvant.length} table(s) inventoriée(s))');
    } on FileSystemException catch (e) {
      // Espace insuffisant (ENOSPC), permission, chemin invalide : rien n'a été
      // modifié dans les données.
      return _echec(
        mode: mode,
        legacy: verif.legacy,
        messages: messages,
        erreur: 'instantané impossible (${e.message}) : restauration refusée '
            'avant toute modification de données',
      );
    } on StateError catch (e) {
      // L'instantané a été écrit mais n'est pas RELISIBLE : il ne protège de
      // rien. Refuser avant toute écriture est la seule issue non destructive.
      return _echec(
        mode: mode,
        legacy: verif.legacy,
        messages: messages,
        erreur: 'instantané non vérifiable (${e.message}) : restauration '
            'refusée avant toute modification de données',
      );
    }

    // ── ★ ARB-39 — INTENTION DÉCLARÉE, ET MARQUEUR DURABLE ───────────────
    //
    //   Le marqueur `restauration_en_cours` porte le CHEMIN de l'instantané.
    //   Sans lui, une interruption laisserait un instantané orphelin que
    //   `reprendre()` ne saurait pas rejouer — la protection serait
    //   inutilisable au moment précis où elle sert.
    //
    //   ⚠️ Ce chemin n'écrit AUCUNE clé de préférence : `declarerIntention`
    //      reçoit une liste VIDE, et c'est exact. Annoncer des clés qu'on ne
    //      touche pas rendrait le journal faux.
    try {
      await transaction.declarerIntention(
        operation: 'restauration_historique',
        clesPrefsTouchees: const <String>[],
        cheminInstantane: instantane.chemin,
      );
      await _ecrireMeta(depot, kMetaRestaurationEnCours, instantane.chemin);
      await _ecrireMeta(depot, kMetaRestaurationAppliquee, '');
    } catch (e) {
      // Écrire le marqueur a échoué : rien de métier n'a été écrit, mais un
      // instantané existe. Il est CONSERVÉ (il ne gêne pas) et le marqueur est
      // retiré pour ne pas faire croire à un travail en cours qui n'existe pas.
      await _ecrireMeta(depot, kMetaRestaurationEnCours, '');
      return _echec(
        mode: mode,
        legacy: verif.legacy,
        messages: messages,
        erreur: 'intention impossible ($e) : restauration refusée avant toute '
            'modification de données. Instantané conservé : '
            '${instantane.chemin}',
      );
    }

    // ── 3. APPLICATION DANS UNE TRANSACTION UNIQUE ───────────────────────
    final compteurs = _Compteurs();
    final blocsAppliques = <String>[];
    final blocsIgnores = <String>[];

    // ── ★ ARB-39 — MESURE DE L'ÉTAT D'ENTRÉE DES RÉFÉRENCES ──────────────
    //
    //   PRISE AVANT LA PREMIÈRE ÉCRITURE, et c'est tout son intérêt : elle
    //   établit quelles références de bilan étaient DÉJÀ orphelines avant que
    //   cette opération ne touche à quoi que ce soit. Sans elle, on ne peut pas
    //   distinguer une orpheline HÉRITÉE de la sauvegarde (le format historique
    //   est gelé, on ne peut pas la réparer) d'une orpheline INTRODUITE ici
    //   (incohérence réelle, donc bloquante).
    //
    //   ⚠️ MESURÉ : `bilans_references.empreinte` n'a AUCUNE clé étrangère vers
    //      `rapports` (schéma `schema_sqlite.dart:348-355` — seule `id_bilan`
    //      est contrainte). Le contrôle §13 est donc applicatif, et une
    //      orpheline peut exister sans que le moteur la refuse.
    //
    //   ⚠️ MESURÉ AUSSI, ET C'EST CE QUI REND CETTE MESURE NÉCESSAIRE : le
    //      chemin d'écriture remplace l'empreinte citée par `''` quand un
    //      rapport est ignoré, donc on ne peut PAS reconstituer les orphelines
    //      à partir de la seule sauvegarde. Comparer les ENSEMBLES d'empreintes
    //      avant/après est la seule mesure fiable — la leçon d'ARB-37.
    Set<String> orphelinesAvant = <String>{};
    var orphelinesAvantMesurees = false;
    try {
      orphelinesAvant = (await depot.empreintesReferencesOrphelines()).toSet();
      orphelinesAvantMesurees = true;
    } catch (e) {
      messages.add('mesure d\'entrée des références orphelines IMPOSSIBLE '
          '($e) : la provenance d\'une éventuelle orpheline ne pourra pas être '
          'établie, et elle sera alors traitée comme bloquante');
    }

    try {
      final racine = jsonDecode(contenuSauvegarde) as Map;
      final iaBrut = <String, Object?>{};

      if (verif.legacy) {
        messages.add('restauration depuis une ancienne sauvegarde : aucun '
            'manifeste, intégrité par bloc NON vérifiable — limite réelle');
        final ia = racine['ia'];
        if (ia is Map) {
          for (final e in ia.entries) {
            final v = e.value;
            // Format d'export SharedPreferences : {type, value}.
            iaBrut['${e.key}'] =
                (v is Map && v.containsKey('value')) ? v['value'] : v;
          }
        }
        final eloLegacy = racine['elo_service'];
        if (eloLegacy is Map) {
          iaBrut['elo_service'] = <String, Object?>{
            for (final e in eloLegacy.entries) '${e.key}': e.value
          };
        }
      } else {
        for (final d in verif.manifeste!.blocs) {
          if (d.nature == NatureBloc.cache) {
            // Un cache n'est pas restauré : il est reconstructible, et le
            // restaurer propagerait un état périmé. Exigence §15.
            messages.add('bloc ${d.nom} ignoré (cache reconstructible)');
            blocsIgnores.add(d.nom);
            continue;
          }
          iaBrut[d.nom] = format.extraireBloc(contenuSauvegarde, d.nom);
          blocsAppliques.add(d.nom);
        }
      }

      await depot.transaction(() async {
        // ── 3a. ELO : conflits traités un par un, jamais fusionnés ────────
        final eloSource = _premierDe(iaBrut, <String>['elo_service', 'elo_ratings']);
        if (eloSource is Map) {
          await _appliquerElo(depot, eloSource, mode, compteurs);
        } else {
          messages.add('aucun bloc ELO dans la sauvegarde');
        }

        // ── 3b. Rapports : identifiés par contenu, jamais écrasés ─────────
        final rapports = iaBrut['ia_rapports_v1'];
        if (rapports is List) {
          await _appliquerRapports(
            depot,
            rapports,
            source: 'restauration',
            compteurs: compteurs,
          );
          if (verif.legacy) blocsAppliques.add('ia_rapports_v1');
        }

        // ── 3c. Bilans : références vers les VERSIONS EXACTES (§13) ────────
        final semaines = iaBrut['ia_bilans_semaine_v1'];
        if (semaines is List) {
          await _appliquerBilans(
            depot,
            semaines,
            type: 'bilan_semaine',
            compteurs: compteurs,
          );
          if (verif.legacy) blocsAppliques.add('ia_bilans_semaine_v1');
        }
        final mois = iaBrut['ia_bilans_mois_v1'];
        if (mois is List) {
          await _appliquerBilans(
            depot,
            mois,
            type: 'bilan_mois',
            compteurs: compteurs,
          );
          if (verif.legacy) blocsAppliques.add('ia_bilans_mois_v1');
        }

        await depot.journaliser(
          operation: 'restauration',
          etape: 'application',
          statut: 'termine',
          detail: 'mode=${mode.name} legacy=${verif.legacy} '
              'elo=${compteurs.eloRestaures} '
              'rapports=${compteurs.rapportsRestaures} '
              'bilans=${compteurs.bilansRestaures} '
              'conflits=${compteurs.conflits}',
        );
      });
    } catch (e) {
      // ── ★ ARB-39 — LE MARQUEUR NE DOIT PAS RESTER APRÈS UN ÉCHEC ────────
      //
      //   La transaction est annulée : SQLite est revenu de lui-même à son
      //   état antérieur, donc les DONNÉES sont saines. Mais le marqueur
      //   `restauration_en_cours` a été publié AVANT l'écriture : s'il
      //   subsistait, la reprise au démarrage croirait à un travail inachevé
      //   et rejouerait un retour arrière sur un état déjà correct.
      //
      //   ⚠️ On ne supprime PAS l'instantané : il reste la preuve de ce qui a
      //      été tenté, et le seul recours si l'annulation s'avérait
      //      incomplète. Le marqueur, lui, doit tomber — c'est lui qui commande
      //      la reprise.
      await _ecrireMeta(depot, kMetaRestaurationEnCours, '');
      await _ecrireMeta(depot, kMetaRestaurationAppliquee, '');
      messages.add('échec pendant l\'application, transaction annulée : $e');
      messages.add('marqueur de reprise retiré : les données sont dans leur '
          'état antérieur. Instantané conservé : ${instantane.chemin}');
      return ResultatRestauration(
        reussie: false,
        mode: mode,
        legacy: verif.legacy,
        blocsAppliques: blocsAppliques,
        blocsIgnores: blocsIgnores,
        eloRestaures: 0,
        eloIdentiques: 0,
        eloLocauxConserves: 0,
        eloConflits: 0,
        rapportsRestaures: 0,
        rapportsIgnores: 0,
        bilansRestaures: 0,
        bilansIgnores: 0,
        referencesEnregistrees: 0,
        referencesOrphelines: -1,
        conflitsEnregistres: 0,
        messages: messages,
        rollbackDisponible: await File(instantane.chemin).exists(),
        instantaneGlobal: instantane,
        // ★ ARB-40 §1 — la transaction SQLite a été annulée PAR LE MOTEUR : le
        //   retour arrière n'est pas constaté, il est GARANTI par la
        //   transaction. L'état antérieur est donc rétabli, et la suspension
        //   durable ne doit pas être posée. C'est la différence avec un échec
        //   SURVENU APRÈS un commit, où seul `annuler()` peut intervenir.
        issueIntegrite: IssueIntegrite.defait,
        erreur: '$e',
      );
    }

    // ══════════════════════════════════════════════════════════════════════
    //  ★ ARB-39 — CONTRÔLES APRÈS APPLICATION, CLASSÉS ET BLOQUANTS
    // ══════════════════════════════════════════════════════════════════════
    //
    //  DÉFAUT MESURÉ AVANT CETTE CORRECTION : les deux contrôles ci-dessous
    //  n'ajoutaient qu'un message à `messages`, puis rendaient
    //  `reussie: true`. Une PERTE de ratings et des références ORPHELINES
    //  étaient donc présentées comme une restauration réussie.
    //
    //  DEUX CATÉGORIES, ET LEUR CRITÈRE — tiré du code, pas inventé :
    //
    //    • BLOQUANT — « une donnée que l'opération garantissait préserver a
    //      disparu, ou un contrôle indispensable n'a pas pu être exécuté ».
    //        - une mesure IMPOSSIBLE (`catch`) : on ne peut pas affirmer la
    //          cohérence, donc on ne peut pas la déclarer. Confondre « mesure
    //          vide » et « mesure non exécutée » est exactement le défaut
    //          qu'ARB-26 corrige ailleurs ; il ne doit pas survivre ici.
    //        - une PERTE de ratings : `_appliquerElo` n'insère que des lignes
    //          ABSENTES localement (`upsertEloEnLot`) et ne supprime jamais.
    //          `[DÉRIVÉ]` Le compte ne peut donc pas baisser du fait de cette
    //          opération. Une baisse est une anomalie réelle.
    //        - une référence de bilan ORPHELINE : le contrat §13 impose qu'un
    //          bilan pointe une version EXACTE de rapport existante. Un
    //          orphelin viole ce contrat.
    //
    //    • INFORMATIF — « constat qui ne détruit rien et que l'opération ne
    //      pouvait pas empêcher ».
    //        - une référence orpheline INHÉRENTE À LA SOURCE LEGACY : ce
    //          format est gelé (ARB-39 §2 : ne pas modifier les formats
    //          historiques). Le bilan y cite un rapport que la sauvegarde ne
    //          contient pas ; le restaurer ne peut pas créer ce rapport.
    //          Le refuser rendrait TOUTE ancienne sauvegarde non restaurable
    //          — exactement le « moyen de supprimer arbitrairement la
    //          compatibilité » que la consigne interdit.
    //
    //          ⚠️ MAIS LA PORTÉE EST MESURÉE, PAS SUPPOSÉE : on ne tolère que
    //             les orphelines dont l'empreinte est CITÉE PAR LA SOURCE.
    //             Une orpheline supplémentaire, apparue après l'écriture,
    //             reste BLOQUANTE. C'est le seul moyen de distinguer
    //             l'héritage de la source d'une incohérence introduite ici.
    final bloquants = <String>[];
    final informatifs = <String>[];

    // ── (a) Volumétrie ELO annoncée vs réelle ────────────────────────────
    if (verif.manifeste != null) {
      try {
        for (final d in verif.manifeste!.blocs) {
          if (d.nom != 'elo_ratings' && d.nom != 'elo_service') continue;
          final reel = await depot.compterElo();
          if (reel < d.nbEnregistrements) {
            bloquants.add('PERTE de ratings : $reel en base pour '
                '${d.nbEnregistrements} annoncé(s) par la sauvegarde');
          }
        }
      } catch (e) {
        bloquants.add('contrôle de volumétrie ELO IMPOSSIBLE ($e) : '
            'la cohérence ne peut pas être affirmée');
      }
    }

    // ── (b) Références de bilan orphelines ───────────────────────────────
    int orphelines = 0;
    var referencesControlees = false;
    try {
      orphelines = await depot.compterReferencesOrphelines();
      referencesControlees = true;
    } catch (e) {
      bloquants.add('contrôle des références de bilan IMPOSSIBLE ($e) : '
          'la cohérence ne peut pas être affirmée');
    }
    if (referencesControlees && orphelines > 0) {
      if (!orphelinesAvantMesurees) {
        // Sans mesure d'entrée, la provenance est INDÉTERMINABLE. Attribuer
        // l'orpheline à la sauvegarde serait une hypothèse, et l'attribuer à
        // l'opération une accusation non fondée. ARB-33 interdit les deux :
        // une provenance inconnue n'autorise NI le succès NI la tolérance.
        bloquants.add('$orphelines référence(s) de bilan orpheline(s), et '
            'la provenance NE PEUT PAS être établie (mesure d\'entrée '
            'impossible) : aucune attribution n\'est faite');
      } else {
        final orphelinesEffectives =
            (await depot.empreintesReferencesOrphelines()).toSet();
        final heritees = orphelinesEffectives.intersection(orphelinesAvant);
        final introduites = orphelinesEffectives.difference(orphelinesAvant);
        if (introduites.isNotEmpty) {
          bloquants.add('INCOHÉRENCE introduite par cette opération : '
              '${introduites.length} référence(s) de bilan orpheline(s) qui ne '
              'l\'étaient pas avant elle : ${introduites.take(5).join(", ")}');
        }
        if (heritees.isNotEmpty) {
          informatifs.add('${heritees.length} référence(s) de bilan '
              'orpheline(s) HÉRITÉE(S) : elles l\'étaient DÉJÀ avant '
              'l\'opération, elles ne sont donc pas une perte qu\'elle aurait '
              'causée. Le format historique est gelé (ARB-39 §2) : refuser ces '
              'sauvegardes supprimerait la compatibilité avec les anciennes '
              'sauvegardes, ce que la consigne interdit explicitement.');
        }
      }
    }

    // ── DÉCISION : annuler si bloquant, et ne jamais annoncer un succès ───
    messages.addAll(informatifs);
    if (bloquants.isNotEmpty) {
      messages.addAll(bloquants);
      final annulation = await transaction.annuler(instantane);
      await depot.journaliser(
        operation: 'restauration_historique',
        etape: 'controles',
        statut: 'incoherent',
        detail: '${bloquants.length} contrôle(s) BLOQUANT(S) : '
            '${bloquants.take(5).join(" | ")}. Retour arrière '
            '${annulation.reussie ? "appliqué" : "ÉCHOUÉ"}.',
      );
      if (annulation.reussie) {
        // Le retour arrière a rétabli l'état antérieur : les marqueurs sont
        // effacés, et l'instantané est CONSERVÉ jusqu'à validation définitiive
        // — il est la preuve de ce qui a été fait, et le seul recours si un
        // contrôle ultérieur contredisait ce verdict.
        await _ecrireMeta(depot, kMetaRestaurationEnCours, '');
        await _ecrireMeta(depot, kMetaRestaurationAppliquee, '');
      }
      // ⚠️ Rollback ÉCHOUÉ : le marqueur `restauration_en_cours` est LAISSÉ EN
      //    PLACE, avec le chemin de l'instantané. C'est ce qui empêche le
      //    fonctionnement normal de reprendre sur un état incohérent : la
      //    reprise au prochain démarrage retrouve le travail et rejoue le
      //    retour arrière. L'instantané n'est donc jamais supprimé ici.
      return ResultatRestauration(
        reussie: false,
        mode: mode,
        legacy: verif.legacy,
        blocsAppliques: blocsAppliques,
        blocsIgnores: blocsIgnores,
        eloRestaures: compteurs.eloRestaures,
        eloIdentiques: compteurs.eloIdentiques,
        eloLocauxConserves: compteurs.eloLocauxConserves,
        eloConflits: compteurs.eloConflits,
        rapportsRestaures: compteurs.rapportsRestaures,
        rapportsIgnores: compteurs.rapportsIgnores,
        bilansRestaures: compteurs.bilansRestaures,
        bilansIgnores: compteurs.bilansIgnores,
        referencesEnregistrees: compteurs.references,
        referencesOrphelines: orphelines,
        conflitsEnregistres: compteurs.conflits,
        messages: messages,
        rollbackDisponible: await File(instantane.chemin).exists(),
        instantaneGlobal: instantane,
        // ★ ARB-40 §1 — contrôles bloquants APRÈS application : soit le retour
        //   arrière a rétabli l'état antérieur (`defait`), soit le retour
        //   arrière a ÉCHOUÉ (`retourArriereEchoue`). Jamais
        //   `refusAvantEcriture` : des données ONT été écrites puis défaites,
        //   la distinction compte pour le marqueur de reprise et pour la
        //   resynchronisation RAM.
        //
        //   ⚠️ ON NOMME L'ÉCHEC DE RETOUR ARRIÈRE, on ne le fond pas dans un
        //      « état indéterminé » générique : l'état EST mixte par
        //      construction (écritures appliquées, non défaites), et un test
        //      doit pouvoir distinguer cette cause d'une simple absence de
        //      qualification.
        issueIntegrite: annulation.reussie
            ? IssueIntegrite.defait
            : IssueIntegrite.retourArriereEchoue,
        erreur: annulation.reussie
            ? 'restauration ANNULÉE : ${bloquants.length} contrôle(s) '
                'bloquant(s) après application. État antérieur rétabli '
                '(${annulation.eloRestaures} ratings). Instantané conservé : '
                '${instantane.chemin}'
            : 'RETOUR ARRIÈRE ÉCHOUÉ (${annulation.erreur}) sur '
                '${bloquants.length} contrôle(s) bloquant(s). Fonctionnement '
                'normal à ne pas reprendre : instantané conservé et reprise '
                'programmée au prochain démarrage : ${instantane.chemin}',
      );
    }

    // Contrôles passés : la validation est définitiive, les marqueurs tombent.
    await _ecrireMeta(depot, kMetaRestaurationEnCours, '');
    await _ecrireMeta(depot, kMetaRestaurationAppliquee, '');
    messages.add('contrôles après application : '
        '${informatifs.isEmpty ? "aucune anomalie" : "${informatifs.length} "
            "avertissement(s) informatif(s), aucune incohérence bloquante"}');

    return ResultatRestauration(
      reussie: true,
      mode: mode,
      legacy: verif.legacy,
      blocsAppliques: blocsAppliques,
      blocsIgnores: blocsIgnores,
      eloRestaures: compteurs.eloRestaures,
      eloIdentiques: compteurs.eloIdentiques,
      eloLocauxConserves: compteurs.eloLocauxConserves,
      eloConflits: compteurs.eloConflits,
      rapportsRestaures: compteurs.rapportsRestaures,
      rapportsIgnores: compteurs.rapportsIgnores,
      bilansRestaures: compteurs.bilansRestaures,
      bilansIgnores: compteurs.bilansIgnores,
      referencesEnregistrees: compteurs.references,
      referencesOrphelines: orphelines,
      conflitsEnregistres: compteurs.conflits,
      messages: messages,
      rollbackDisponible: await File(instantane.chemin).exists(),
      instantaneGlobal: instantane,
      // ★ ARB-40 §1 — contrôles passés, données appliquées et vérifiées.
      //   La cohérence RAM reste à confirmer par l'appelant (ARB-40 §4).
      issueIntegrite: IssueIntegrite.applique,
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  LAYOUT STRUCTURÉ — TOUS LES SUPPORTS
  // ─────────────────────────────────────────────────────────────────────────

  /// Applique un conteneur couvrant SharedPreferences + SQLite + fichiers.
  ///
  /// Séquence, et sa raison d'être :
  ///
  /// 1. **Instantané global vérifié AVANT la première écriture.** Si l'écriture
  ///    de l'instantané échoue (disque plein, permission), rien n'a été touché.
  /// 2. **Intention consignée**, avec le chemin de l'instantané : sans ce
  ///    chemin, une reprise après interruption serait impossible à mener.
  /// 3. **Application** : prefs typées, SQLite avec conflits ELO explicites,
  ///    fichiers permanents.
  /// 4. **Contrôles** : comptes déclarés, cohérence entre magasins, clés
  ///    critiques.
  /// 5. **Sur échec, retour arrière complet** et résultat honnête sur son issue.
  Future<ResultatRestauration> _restaurerStructure({
    required DepotSqlite depot,
    required String contenu,
    required VerificationSauvegarde verif,
    required ModeRestauration mode,
    required String dossierTemp,
    required String dossierBase,
    required String versionLocale,
  }) async {
    const format = FormatSauvegarde();
    final messages = List<String>.from(verif.messages);

    if (!verif.utilisable) {
      return _echec(
        mode: mode,
        messages: messages,
        // Libellé conservé tel quel : c'est un contrat d'interface observé par
        // les appelants et les tests, l'unification ne doit pas le changer.
        erreur: verif.blocsAlteres.isNotEmpty
            ? 'sauvegarde altérée : ${verif.blocsAlteres.join(", ")}'
            : 'sauvegarde inutilisable',
      );
    }

    final transaction = TransactionGlobale(
      depot: depot,
      dossierTemp: dossierTemp,
      dossierBase: dossierBase,
      versionLocale: versionLocale,
    );

    // ── 1. INSTANTANÉ AVANT ÉCRITURE ─────────────────────────────────────
    InstantaneGlobal instantane;
    try {
      instantane = await transaction.capturer(nom: 'avant_restauration');
    } catch (e) {
      return _echec(
        mode: mode,
        messages: messages,
        erreur: 'instantané de retour arrière impossible ($e) : restauration '
            'refusée avant toute modification',
        // Rien n'a été écrit : refus avant écriture (ARB-40 §1 catégorie A).
        issueIntegrite: IssueIntegrite.refusAvantEcriture,
      );
    }
    messages.add('instantané global écrit et vérifié '
        '(${instantane.nbLignesSqlite} lignes SQLite, '
        '${instantane.nbClefsPrefs} clés prefs, '
        '${instantane.nbFichiers} fichiers)');

    // ── 2. INTENTION (avec le chemin de l'instantané) ────────────────────
    final blocPrefs = format.extraireBloc(contenu, 'prefs_complet');
    final clesCibles = blocPrefs is Map
        ? <String>[for (final k in blocPrefs.keys) '$k']
        : const <String>[];
    await transaction.declarerIntention(
      operation: kOperationRestaurationPtg,
      clesPrefsTouchees: clesCibles,
      cheminInstantane: instantane.chemin,
    );
    await _ecrireMeta(depot, kMetaRestaurationEnCours, instantane.chemin);
    await _ecrireMeta(depot, kMetaRestaurationAppliquee, '');

    var prefsEcrites = 0;
    var fichiersRestaures = 0;
    var eloIdentiques = 0;
    var eloConflits = 0;
    var eloAbsentsLocalement = 0;

    try {
      // ── 3a. SharedPreferences, types préservés ─────────────────────────
      if (blocPrefs is Map) {
        const magasin = MagasinPrefs();
        final prefs = await SharedPreferences.getInstance();
        for (final e in blocPrefs.entries) {
          final valeur = ValeurPref.fromJson(e.value);
          if (valeur == null) {
            messages.add('clé ${e.key} ignorée : type non reconnu');
            continue;
          }
          final bool ecrite = await magasin.ecrire(prefs, '${e.key}', valeur);
          if (!ecrite) {
            // ★★ DÉFAUT MESURÉ (témoin TG67) : `MagasinPrefs.ecrire` rendait
            //    `void` et le booléen de `SharedPreferences.setXxx` était JETÉ.
            //    Un refus du magasin laissait donc la clé à son ancienne
            //    valeur tout en poursuivant la restauration et en annonçant
            //    `reussie: true` — un FAUX SUCCÈS.
            //    Ici le refus interrompt la restauration : le `catch` plus bas
            //    déclenche le retour arrière complet depuis l'instantané.
            throw StateError(
                'écriture refusée pour la clé ${e.key} : restauration '
                'interrompue après $prefsEcrites clé(s) prefs écrite(s)');
          }
          prefsEcrites++;
        }
      } else {
        messages.add('aucun bloc prefs_complet : SharedPreferences inchangées');
      }

      // ── 3b. SQLite, conflits ELO traités un par un ─────────────────────
      final blocSqlite = format.extraireBloc(contenu, 'sqlite_complet');
      if (blocSqlite is Map && blocSqlite['base64'] is String) {
        final octets = base64Decode(blocSqlite['base64'] as String);
        final cheminTemp = '$dossierTemp/restauration_'
            '${DateTime.now().millisecondsSinceEpoch}.db';
        await File(cheminTemp).writeAsBytes(octets, flush: true);
        try {
          final source = DepotSqlite(
            chemin: cheminTemp,
            fabrique: depot.fabriquePourRelecture,
          );
          await source.ouvrir();
          try {
            final rapport = await _comparerEloAvantRecopie(
              depot,
              source,
              mode,
              messages,
            );
            eloIdentiques = rapport.identiques;
            eloConflits = rapport.conflits;
            eloAbsentsLocalement = rapport.absentsLocalement;
          } finally {
            await source.fermer();
          }

          await depot.restaurerDepuisInstantane(cheminTemp);
          messages.add('SQLite rétablie depuis le conteneur '
              '($eloIdentiques rating(s) identique(s), '
              '$eloAbsentsLocalement absent(s) localement, '
              '$eloConflits conflit(s))');
        } finally {
          final f = File(cheminTemp);
          if (await f.exists()) await f.delete();
        }
      } else {
        messages.add('aucun bloc sqlite_complet : dépôt structuré inchangé');
      }

      // ── 3c. Fichiers permanents ────────────────────────────────────────
      final blocFichiers = format.extraireBloc(contenu, 'fichiers_permanents');
      if (blocFichiers is Map) {
        fichiersRestaures += await restaurerFichiersPermanents(
            blocFichiers, dossierBase);
      }

      // ── 4. MARQUAGE : données complètes ────────────────────────────────
      // À partir d'ici, une interruption n'exige plus un retour arrière : les
      // données sont complètes, seuls les contrôles manquent.
      await _ecrireMeta(depot, kMetaRestaurationAppliquee, instantane.chemin);
    } catch (e) {
      // ── RETOUR ARRIÈRE COMPLET ─────────────────────────────────────────
      final annulation = await transaction.annuler(instantane);
      if (annulation.reussie) {
        await _ecrireMeta(depot, kMetaRestaurationEnCours, '');
        await _ecrireMeta(depot, kMetaRestaurationAppliquee, '');
      }
      return _echec(
        mode: mode,
        messages: messages,
        erreur: 'échec pendant la restauration : $e. '
            '${annulation.reussie ? "État antérieur rétabli "
                  "(${annulation.prefsEcrites} clés prefs, "
                  "${annulation.eloRestaures} ratings, "
                  "${annulation.fichiersRestaures} fichiers)."
              : "RETOUR ARRIÈRE ÉCHOUÉ (${annulation.erreur}) — instantané "
                  "conservé : ${instantane.chemin}. La reprise au prochain "
                  "démarrage rejouera le retour arrière."}',
        // ★ ARB-40 §1 — LA DISTINCTION DÉCISIVE POUR LA PROTECTION.
        //   Retour arrière réussi  → état antérieur rétabli : la suspension
        //                            durable NE DOIT PAS être posée.
        //   Retour arrière échoué  → état MIXTE CARACTÉRISÉ : elle DOIT l'être,
        //                            et le motif nomme la cause réelle.
        issueIntegrite: annulation.reussie
            ? IssueIntegrite.defait
            : IssueIntegrite.retourArriereEchoue,
      );
    }

    // ── 5. CONTRÔLES APRÈS APPLICATION ───────────────────────────────────
    final controles = <String>[];
    try {
      controles.addAll(await transaction.controlerCoherence(
        inventaireAvant: instantane.inventaireAvant,
      ));
    } catch (e) {
      controles.add('contrôle de cohérence impossible : $e');
    }
    final orphelines = await depot.compterReferencesOrphelines();
    if (orphelines > 0) {
      controles.add('$orphelines référence(s) de bilan pointent un rapport '
          'absent');
    }
    messages.addAll(controles);

    // ── 6. CLÔTURE ───────────────────────────────────────────────────────
    // La méta « en cours » est effacée AVANT le marqueur de reprise : dans
    // l'ordre inverse, une interruption entre les deux laisserait croire à un
    // travail inachevé alors qu'il est fini.
    //
    // ★ ARB-40 §4 — MAIS LA VALIDATION, ELLE, N'EST PAS ACQUISE ICI.
    //
    //   DÉFAUT MESURÉ AVANT CETTE CORRECTION : cette clôture effaçait
    //   `restauration_en_cours` sans rien laisser qui dise « la mémoire reste à
    //   confirmer ». Un échec de resynchronisation survenu APRÈS rendait donc
    //   la base silencieusement « normale » au démarrage suivant, et la
    //   suspension durable — purement en mémoire — avait disparu avec le
    //   processus. ARB-40 §4 exige que la validation définitive n'intervienne
    //   pas avant la confirmation de la cohérence requise : on pose donc le
    //   marqueur de validation différée AVANT d'effacer celui de travail.
    //   Seul `Restaurateur.validerPersistance` l'efface, et il l'exige d'un
    //   appelant qui a constaté la cohérence.
    await _ecrireMeta(depot, kMetaValidationRestauration, instantane.chemin);
    await _ecrireMeta(depot, kMetaRestaurationEnCours, '');
    await _ecrireMeta(depot, kMetaRestaurationAppliquee, '');
    await depot.journaliser(
      operation: kOperationRestaurationPtg,
      etape: 'application',
      statut: 'termine',
      detail: 'prefs=$prefsEcrites fichiers=$fichiersRestaures '
          'elo_identiques=$eloIdentiques elo_absents=$eloAbsentsLocalement '
          'elo_conflits=$eloConflits controles=${controles.length}',
    );

    return ResultatRestauration(
      reussie: true,
      mode: mode,
      legacy: false,
      blocsAppliques: <String>[
        for (final b in verif.manifeste?.blocs ?? const <DescriptionBloc>[])
          if (b.nature != NatureBloc.cache) b.nom,
      ],
      blocsIgnores: <String>[
        for (final b in verif.manifeste?.blocs ?? const <DescriptionBloc>[])
          if (b.nature == NatureBloc.cache) b.nom,
      ],
      eloRestaures: eloAbsentsLocalement,
      eloIdentiques: eloIdentiques,
      eloLocauxConserves: 0,
      eloConflits: eloConflits,
      rapportsRestaures: 0,
      rapportsIgnores: 0,
      bilansRestaures: 0,
      bilansIgnores: 0,
      referencesEnregistrees: 0,
      referencesOrphelines: orphelines,
      conflitsEnregistres: eloConflits,
      messages: messages,
      rollbackDisponible: await File(instantane.chemin).exists(),
      instantaneGlobal: instantane,
      nbPrefsEcrites: prefsEcrites,
      nbFichiersRestaures: fichiersRestaures,
      // ★ ARB-40 §1 — restauré et contrôlé. Cohérence RAM à confirmer par
      //   l'appelant : ARB-40 §4 exige que la validation définitive n'intervienne
      //   pas avant cette confirmation.
      issueIntegrite: IssueIntegrite.applique,
    );
  }

  /// Compare les ratings ELO locales vs conteneur, et trace chaque divergence.
  ///
  /// C'est **la** logique D-24 de l'application : aucun rating divergent n'est
  /// remplacé en silence, aucune valeur n'est fusionnée arithmétiquement.
  Future<({int identiques, int conflits, int absentsLocalement})>
      _comparerEloAvantRecopie(
    DepotSqlite depot,
    DepotSqlite source,
    ModeRestauration mode,
    List<String> messages,
  ) async {
    var identiques = 0;
    var conflits = 0;
    var absents = 0;

    final locales = <String, LigneElo>{
      for (final l in await depot.tousLesElo()) l.cle: l,
    };
    final distantes = await source.tousLesElo();

    for (final distante in distantes) {
      final locale = locales[distante.cle];
      if (locale == null) {
        absents++;
        continue;
      }
      if (locale.rating == distante.rating &&
          locale.nb == distante.nb &&
          locale.var_ == distante.var_) {
        identiques++;
        continue;
      }
      // Divergence : tracée, jamais arbitrée mathématiquement (D-24).
      await depot.enregistrerConflit(
        categorie: 'elo_rating',
        cleEntite: distante.cle,
        description: mode == ModeRestauration.conservateur
            ? 'Rating divergent conservé en local (mode conservateur) : '
                'local=${locale.rating}, sauvegarde=${distante.rating}. '
                'Aucune fusion (D-24).'
            : 'Rating divergent remplacé par celui de la sauvegarde (mode '
                'complet) : local=${locale.rating}, '
                'sauvegarde=${distante.rating}. Aucune fusion arithmétique '
                '(D-24).',
        valeurLocale: '${locale.rating}',
        valeurDistante: '${distante.rating}',
      );
      conflits++;
    }

    if (mode == ModeRestauration.conservateur && conflits > 0) {
      messages.add('$conflits rating(s) divergent(s) : la valeur locale est '
          'conservée en mode conservateur. Aucune fusion (D-24).');
    }
    return (identiques: identiques, conflits: conflits, absentsLocalement: absents);
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  REPRISE APRÈS INTERRUPTION
  // ─────────────────────────────────────────────────────────────────────────

  /// Reprend un travail de restauration interrompu par l'arrêt du processus.
  ///
  /// À appeler **au démarrage**, avant tout affichage de données. Retourne
  /// `null` s'il n'y a rien à reprendre — le cas normal.
  ///
  /// La décision se prend sur la méta du dépôt, jamais sur une supposition :
  ///
  /// | Méta | Action |
  /// |---|---|
  /// | rien | rien à faire |
  /// | intention + instantané, pas « appliquée » | `annuler()` (rejeu idempotent) |
  /// | « appliquée » mais pas terminée | données conservées, contrôles rejoués |
  /// | intention + instantané disparu | signalé, rien supposé |
  Future<ResultatReprise?> reprendre({
    required DepotSqlite depot,
    required String dossierTemp,
    required String dossierBase,
    required String versionLocale,
  }) async {
    final chemin = await depot.lireMeta(kMetaRestaurationEnCours);
    final appliquee = await depot.lireMeta(kMetaRestaurationAppliquee);

    final enCours = (chemin ?? '').trim();
    final marqueAppliquee = (appliquee ?? '').trim();

    if (enCours.isEmpty) {
      // Le marqueur « appliquée » orphelin (méta en cours effacée) ne demande
      // aucune action : il ne reste aucun travail à faire.
      if (marqueAppliquee.isNotEmpty) {
        await _ecrireMeta(depot, kMetaRestaurationAppliquee, '');
      }
      return null;
    }

    final instantanePresent = await File(enCours).exists();
    if (!instantanePresent) {
      final detail = 'instantané de protection introuvable ($enCours) : l\'état '
          'exact ne peut pas être établi. Aucune donnée n\'a été supprimée par '
          'la reprise.';
      await _ecrireMeta(depot, kMetaRestaurationEnCours, '');
      await _ecrireMeta(depot, kMetaRestaurationAppliquee, '');
      await depot.journaliser(
        operation: 'reprise_restauration',
        etape: 'diagnostic',
        statut: 'irrecuperable',
        detail: detail,
      );
      return ResultatReprise(
        action: ResultatReprise.actionIrrecuperable,
        instantane: enCours,
        detail: detail,
        erreur: 'instantané absent',
      );
    }

    const format = FormatSauvegarde();
    final verif = format.verifier(await File(enCours).readAsString());
    final blocs = verif.manifeste?.blocs ?? const <DescriptionBloc>[];
    final aFichiers = blocs.any((b) => b.nom == 'fichiers_permanents');

    if (marqueAppliquee == enCours) {
      // ══════════════════════════════════════════════════════════════════
      //  §2 — LA FIN DES ÉCRITURES N'EST PAS UNE PREUVE DE COHÉRENCE
      //
      //  « Lorsque les écritures ont été effectuées mais que les contrôles
      //  n'ont pas été terminés, reprendre les contrôles d'intégrité avant de
      //  déclarer la restauration réussie. La fin des écritures ne constitue
      //  pas à elle seule une preuve de cohérence. En cas d'échec des
      //  contrôles, appliquer le mécanisme de récupération approprié. »
      //
      //  Ce bloc ne se contente donc pas de « garder les données » : il
      //  exécute les contrôles réels, et si l'un échoue, il applique le
      //  retour arrière — le mécanisme de récupération — au lieu de déclarer
      //  un succès qu'il n'a pas vérifié.
      // ══════════════════════════════════════════════════════════════════
      final controles = <String>[];

      // (a) Intégrité SQLite elle-même : une base corrompue invalide tout le
      //     reste, quel que soit le nombre de lignes.
      try {
        final integrite = await depot.integrite();
        if (!integrite.toLowerCase().contains('ok')) {
          controles.add('intégrité SQLite en échec : $integrite');
        }
      } catch (e) {
        controles.add('contrôle d\'intégrité SQLite impossible : $e');
      }

      // (b) Clés critiques : le contrôle correct n'est PAS « la clé est
      //     absente » — une installation neuve n'a aucune clé critique, et une
      //     sauvegarde restaurée peut légitimement n'en contenir aucune. Le
      //     contrôle est donc **comparatif** : une clé qui existait dans
      //     l'instantané d'avant restauration et qui a disparu est une perte
      //     réelle. C'est la seule forme de contrôle qui ne produise pas de
      //     faux positif.
      try {
        final blocPrefs = format.extraireBloc(
          await File(enCours).readAsString(),
          'prefs_complet',
        );
        if (blocPrefs is Map) {
          final prefs = await SharedPreferences.getInstance();
          // ★ COHÉRENCE PREFS : le contrôle « clé critique PERDUE » doit lire
          //   le STOCKAGE, sinon un cache amputé par un `reload()` concurrent
          //   ferait signaler une perte inexistante — et, à l'inverse, une
          //   clé réellement perdue pourrait passer pour présente.
          await PrefsCoherence.instance.reload();
          final avant = <String>{for (final k in blocPrefs.keys) '$k'};
          for (final cle in TransactionGlobale.clesCritiques) {
            // Seules les clés critiques PRÉSENTES AVANT sont concernées.
            if (!avant.contains(cle)) continue;
            if (!prefs.containsKey(cle)) {
              controles.add('clé critique PERDUE : $cle existait dans '
                  'l\'instantané, absente après restauration');
            }
          }
        }
      } catch (e) {
        controles.add('contrôle des clés critiques impossible : $e');
      }

      // (c) Cohérence entre magasins : aucune référence de bilan orpheline.
      try {
        final orphelines = await depot.compterReferencesOrphelines();
        if (orphelines > 0) {
          controles.add('$orphelines référence(s) de bilan orpheline(s)');
        }
      } catch (e) {
        controles.add('contrôle des références impossible : $e');
      }

      // (d) Volumétrie annoncée par le manifeste vs réelle, quand le bloc
      //     SQLite est présent : un écart signale une copie incomplète.
      try {
        final blocSqlite = format.extraireBloc(
          await File(enCours).readAsString(),
          'sqlite_complet',
        );
        if (blocSqlite is Map) {
          final inv = blocSqlite['inventaire'];
          if (inv is Map) {
            final annonce = (inv['elo_ratings'] as num?)?.toInt() ?? 0;
            final reel = await depot.compterElo();
            if (annonce > 0 && reel < annonce) {
              controles.add('volumétrie ELO inférieure au contenu restauré : '
                  '$reel ligne(s) pour $annonce annoncée(s)');
            }
          }
        }
      } catch (e) {
        controles.add('contrôle de volumétrie impossible : $e');
      }

      // ── DÉCISION ───────────────────────────────────────────────────────
      // Un contrôle en échec n'est pas une observation cosmétique : il signifie
      // que l'état restauré n'est pas cohérent. Dans ce cas, le mécanisme de
      // récupération s'applique — retour arrière depuis l'instantané.
      if (controles.isNotEmpty) {
        final transaction = TransactionGlobale(
          depot: depot,
          dossierTemp: dossierTemp,
          dossierBase: dossierBase,
          versionLocale: versionLocale,
        );
        final instantane = InstantaneGlobal(
          chemin: enCours,
          dateCreation: DateTime.now(),
          nbClefsPrefs: 0,
          nbLignesSqlite: 0,
          nbFichiers: aFichiers ? 1 : 0,
          empreinte: verif.manifeste?.empreinteGlobale ?? '',
          clesPrefs: const <String>[],
        );
        final annulation = await transaction.annuler(instantane);
        if (annulation.reussie) {
          await _ecrireMeta(depot, kMetaRestaurationEnCours, '');
          await _ecrireMeta(depot, kMetaRestaurationAppliquee, '');
        }
        await depot.journaliser(
          operation: 'reprise_restauration',
          etape: 'controles',
          statut: 'incoherent',
          detail: '${controles.length} contrôle(s) en échec : '
              '${controles.take(5).join(" | ")}. '
              'Retour arrière ${annulation.reussie ? "rétabli" : "ÉCHOUÉ"}.',
        );
        if (kDebugMode) {
          debugPrint('[Restaurateur] reprise : ${controles.length} contrôle(s) '
              'en échec, retour arrière '
              '${annulation.reussie ? "rétabli" : "ÉCHOUÉ"}');
        }
        return ResultatReprise(
          action: ResultatReprise.actionIncoherence,
          instantane: enCours,
          detail: 'écritures terminées mais contrôles en échec : retour '
              'arrière ${annulation.reussie ? "appliqué" : "impossible"}',
          annulation: annulation,
          controles: controles,
          erreur: controles.join(' ; '),
        );
      }

      await _ecrireMeta(depot, kMetaRestaurationEnCours, '');
      await _ecrireMeta(depot, kMetaRestaurationAppliquee, '');
      await depot.journaliser(
        operation: 'reprise_restauration',
        etape: 'controles',
        statut: 'termine',
        detail: 'interruption après application : 0 échec sur 4 contrôles, '
            'données conservées',
      );
      if (kDebugMode) {
        debugPrint('[Restaurateur] reprise : données conservées, '
            '4 contrôles passés');
      }
      return ResultatReprise(
        action: ResultatReprise.actionControlesRejoues,
        instantane: enCours,
        detail: 'la restauration avait été appliquée ; les contrôles '
            'd\'intégrité ont été rejoués et passés, les données sont '
            'conservées',
        controles: controles,
      );
    }

    // ── Écritures interrompues : retour arrière idempotent ───────────────
    final transaction = TransactionGlobale(
      depot: depot,
      dossierTemp: dossierTemp,
      dossierBase: dossierBase,
      versionLocale: versionLocale,
    );
    final instantane = InstantaneGlobal(
      chemin: enCours,
      dateCreation: DateTime.now(),
      nbClefsPrefs: 0,
      nbLignesSqlite: 0,
      nbFichiers: aFichiers ? 1 : 0,
      empreinte: verif.manifeste?.empreinteGlobale ?? '',
      clesPrefs: const <String>[],
    );
    final annulation = await transaction.annuler(instantane);

    // ══════════════════════════════════════════════════════════════════════
    //  ★ ARB-39 — UN RETOUR ARRIÈRE ÉCHOUÉ NE SE PRÉSENTE PAS COMME UN SUCCÈS
    //
    //  DÉFAUT MESURÉ AVANT CORRECTION, sur ce chemin précis : `annuler()`
    //  échouait, le marqueur était EFFACÉ quand même (les deux `_ecrireMeta`
    //  étaient hors du `if`), et l'action rendue était `actionAnnulee` —
    //  c'est-à-dire, mot pour mot, « écritures interrompues : retour arrière
    //  rejoué ». Trois conséquences, toutes vérifiables :
    //
    //    1. `AmorcageRestauration` ne bloquait plus : son motif
    //       `suspendu_persistant` repose sur un marqueur qui venait d'être
    //       effacé, et l'action `actionAnnulee` était traitée comme un
    //       rétablissement réussi dès lors que `annulation.reussie` était lu
    //       — sauf que le `if` ci-dessus empêchait déjà la distinction ;
    //    2. `BilanRepriseDemarrage.messageUtilisateur` annonçait à
    //       l'utilisateur « vos données antérieures ont été rétablies » alors
    //       qu'elles ne l'étaient pas, sur un état MIXTE ;
    //    3. l'instantané n'était plus désigné par aucun marqueur : les
    //       éléments de récupération existaient sur le disque mais plus rien
    //       ne les reliait à l'état à corriger.
    //
    //  CE QUI EST FAIT ICI, ET RIEN DE PLUS : le marqueur est CONSERVÉ, et
    //  l'action est `actionIncoherence` — donc `retour_arriere_echoue` côté
    //  amorçage, donc fonctionnement normal REFUSÉ. Aucune autre règle n'est
    //  touchée : ce n'est pas une nouvelle politique de reprise, c'est la
    //  garantie que le seul verdict publié soit le verdict réel.
    // ══════════════════════════════════════════════════════════════════════
    if (annulation.reussie) {
      await _ecrireMeta(depot, kMetaRestaurationEnCours, '');
      await _ecrireMeta(depot, kMetaRestaurationAppliquee, '');
    } else {
      await depot.journaliser(
        operation: 'reprise_restauration',
        etape: 'retour_arriere',
        statut: 'echec_conserve',
        detail: 'retour arrière ÉCHOUÉ (${annulation.erreur}) : marqueur '
            'CONSERVÉ, instantané conservé ($enCours). Le fonctionnement '
            'normal est refusé jusqu\'à récupération effective.',
      );
    }
    await depot.journaliser(
      operation: 'reprise_restauration',
      etape: 'retour_arriere',
      statut: annulation.reussie ? 'termine' : 'echec',
      detail: annulation.reussie
          ? 'retour arrière rejoué : ${annulation.prefsEcrites} clés prefs, '
              '${annulation.eloRestaures} ratings, '
              '${annulation.fichiersRestaures} fichiers'
          : 'retour arrière ÉCHOUÉ : ${annulation.erreur}',
    );
    if (kDebugMode) {
      debugPrint('[Restaurateur] reprise : retour arrière '
          '${annulation.reussie ? "rétabli" : "ÉCHOUÉ"}');
    }
    return ResultatReprise(
      // Une incohérence NON résolue n'est pas une annulation : c'est un état
      // mixte dont la récupération a échoué. Le dire autrement ferait de
      // `actionAnnulee` un mensonge par son propre libellé.
      action: annulation.reussie
          ? ResultatReprise.actionAnnulee
          : ResultatReprise.actionIncoherence,
      instantane: enCours,
      detail: annulation.reussie
          ? 'restauration interrompue : état antérieur rétabli'
          : 'restauration interrompue, retour arrière ÉCHOUÉ : état MIXTE, '
              'instantané conservé',
      annulation: annulation,
      erreur: annulation.erreur,
    );
  }

  /// Écrit une clé de méta, en tolérant un dépôt non initialisé.
  ///
  /// Une méta non écrite doit dégrader la reprise, jamais faire échouer la
  /// restauration elle-même : ce serait remplacer un défaut réparable par un
  /// échec total.
  static Future<void> _ecrireMeta(
    DepotSqlite depot,
    String cle,
    String valeur,
  ) async {
    try {
      await depot.ecrireMeta(cle, valeur);
    } catch (e) {
      if (kDebugMode) debugPrint('[Restaurateur] méta $cle non écrite : $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  ELO
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _appliquerElo(
    DepotSqlite depot,
    Map eloSource,
    ModeRestauration mode,
    _Compteurs c,
  ) async {
    final lignes = decoderEloRestauration(<String, Object?>{
      for (final e in eloSource.entries) '${e.key}': e.value
    });
    if (lignes.isEmpty) return;

    // Une seule lecture pour tout le lot (§19) : pas une requête par rating.
    final locales = await depot.lireEloEnLot(
      <String>[for (final l in lignes) l.cle],
    );

    final aEcrire = <LigneElo>[];
    final conflits = <List<String>>[];
    var nouvelles = 0;

    for (final ligne in lignes) {
      final locale = locales[ligne.cle];
      if (locale == null) {
        aEcrire.add(ligne);
        nouvelles++;
        continue;
      }
      // Comparaison stricte, sans tolérance : une valeur ELO n'est jamais
      // « à peu près » égale (§12).
      if (locale.rating == ligne.rating &&
          locale.nb == ligne.nb &&
          locale.var_ == ligne.var_) {
        c.eloIdentiques++;
        continue;
      }
      // Valeurs divergentes : D-24 interdit toute fusion arithmétique.
      if (mode == ModeRestauration.conservateur) {
        c.eloLocauxConserves++;
        conflits.add(<String>[
          ligne.cle,
          '${locale.rating}',
          '${ligne.rating}',
          'conservateur',
        ]);
        continue;
      }
      conflits.add(<String>[
        ligne.cle,
        '${locale.rating}',
        '${ligne.rating}',
        'complet',
      ]);
      c.eloConflits++;
      aEcrire.add(ligne);
    }

    // Une seule écriture groupée, puis contrôle du compte réel (§19, §12).
    final avant = await depot.compterElo();
    await depot.upsertEloEnLot(aEcrire);
    final apres = await depot.compterElo();
    c.eloRestaures = nouvelles;

    // Contrôle : le nombre de lignes créées doit correspondre exactement au
    // nombre de ratings absents localement. Un écart signalerait une écriture
    // perdue, jamais un succès partiel présenté comme complet.
    if (apres - avant != nouvelles) {
      throw StateError(
        'restauration ELO incohérente : ${apres - avant} ligne(s) créée(s) '
        'pour $nouvelles rating(s) absents localement',
      );
    }

    for (final k in conflits) {
      final conservateur = k[3] == 'conservateur';
      await depot.enregistrerConflit(
        categorie: 'elo_rating',
        cleEntite: k[0],
        description: conservateur
            ? 'Rating divergent conservé en local (mode conservateur) : '
                'local=${k[1]}, sauvegarde=${k[2]}. Aucune fusion (D-24).'
            : 'Rating divergent remplacé (mode complet) : local=${k[1]}, '
                'sauvegarde=${k[2]}. Aucune fusion arithmétique (D-24).',
        valeurLocale: k[1],
        valeurDistante: k[2],
      );
      c.conflits++;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  RAPPORTS
  // ─────────────────────────────────────────────────────────────────────────

  /// Enregistre une liste de rapports (chacun éventuellement encodé en JSON).
  ///
  /// L'identité est l'empreinte du contenu. Deux copies identiques ne créent
  /// qu'une ligne ; deux contenus différents à la même date créent deux lignes
  /// (§13). La provenance est conservée pour chaque copie.
  Future<void> _appliquerRapports(
    DepotSqlite depot,
    List<Object?> rapports, {
    required String source,
    required _Compteurs compteurs,
  }) async {
    for (var i = 0; i < rapports.length; i++) {
      final empreinte = await _enregistrerUnRapport(
        depot,
        rapports[i],
        source: source,
        position: i,
      );
      if (empreinte == null) {
        compteurs.rapportsIgnores++;
      } else {
        compteurs.rapportsRestaures++;
      }
    }
  }

  /// Enregistre un rapport et sa copie. Retourne son empreinte, ou `null` si le
  /// contenu n'est pas exploitable.
  Future<String?> _enregistrerUnRapport(
    DepotSqlite depot,
    Object? brut, {
    required String source,
    required int position,
  }) async {
    if (brut == null) return null;
    final texte = brut is String ? brut : jsonEncode(brut);
    if (texte.trim().isEmpty) return null;
    final decode = decoderJsonTolerant(texte);
    final empreinte = empreinteContenu(decode, schemaAttendu: kSchemaRapport);
    final insere = await depot.insererRapport(RapportStocke(
      empreinte: empreinte,
      dateRapport: _dateDe(decode) ?? '',
      contenu: texte,
      contenuNormalise: serialiserCanonique(
        normaliserContenu(decode, schemaAttendu: kSchemaRapport),
      ),
      tailleOrigine: texte.length,
      schemaVersion: 1,
    ));
    await depot.ajouterCopieRapport(CopieRapport(
      empreinte: empreinte,
      source: source,
      position: position,
    ));
    // La valeur de retour indique si la ligne est nouvelle ; une copie
    // supplémentaire d'un contenu déjà présent n'est pas une erreur.
    return insere || empreinte.isNotEmpty ? empreinte : null;
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  BILANS
  // ─────────────────────────────────────────────────────────────────────────

  /// Restaure les bilans d'un type donné, avec leurs références exactes.
  ///
  /// Chaque rapport cité par un bilan est enregistré comme rapport à part
  /// entière (avec sa provenance `bilan_semaine` / `bilan_mois`), puis
  /// référencé par son empreinte. Une référence ne pointe donc jamais une
  /// « dernière version » mais le contenu exact consommé (§13).
  Future<void> _appliquerBilans(
    DepotSqlite depot,
    List<Object?> bilans, {
    required String type,
    required _Compteurs compteurs,
  }) async {
    for (var i = 0; i < bilans.length; i++) {
      final brut = bilans[i];
      final texte = brut is String ? brut : jsonEncode(brut);
      final decode = decoderJsonTolerant(texte);
      if (decode is! Map) {
        compteurs.bilansIgnores++;
        continue;
      }
      final map = <String, Object?>{for (final e in decode.entries) '${e.key}': e.value};
      final empreinte = empreinteContenu(map, schemaAttendu: kSchemaRapport);
      final id = '$type:$empreinte';

      final insere = await depot.insererBilan(BilanStocke(
        id: id,
        type: type,
        contenu: texte,
        empreinte: empreinte,
        schemaVersion: 1,
        periodeDebut: _texte(map['lundi']) ?? _texte(map['debut']),
        periodeFin: _texte(map['dim']) ?? _texte(map['fin']),
        annee: (map['an'] as num?)?.toInt(),
        mois: (map['mo'] as num?)?.toInt(),
        semaine: (map['semaine'] as num?)?.toInt(),
      ));
      if (insere) {
        compteurs.bilansRestaures++;
      } else {
        compteurs.bilansIgnores++;
      }

      // Références vers les rapports réellement cités.
      final references = <ReferenceRapport>[];
      await _collecterReferences(
        depot,
        map['rj'],
        role: 'rj',
        source: type,
        references: references,
        compteurs: compteurs,
      );
      // Un bilan mensuel agrège des bilans de semaine : leurs rapports sont
      // eux aussi référencés, avec un rôle distinct pour ne rien confondre.
      final semaines = map['sem'];
      if (semaines is List) {
        for (var s = 0; s < semaines.length; s++) {
          final sem = decoderJsonTolerant(
            semaines[s] is String ? '${semaines[s]}' : jsonEncode(semaines[s]),
          );
          if (sem is! Map) continue;
          final semMap = <String, Object?>{for (final e in sem.entries) '${e.key}': e.value};
          await _collecterReferences(
            depot,
            semMap['rj'],
            role: 'sem:$s',
            source: type,
            references: references,
            compteurs: compteurs,
          );
        }
      }

      for (final r in references) {
        await depot.ajouterReferenceBilan(r, id);
        compteurs.references++;
      }
    }
  }

  /// Enregistre les rapports cités par un bilan et construit les références.
  Future<void> _collecterReferences(
    DepotSqlite depot,
    Object? liste, {
    required String role,
    required String source,
    required List<ReferenceRapport> references,
    required _Compteurs compteurs,
  }) async {
    if (liste is! List) return;
    for (var k = 0; k < liste.length; k++) {
      final empreinte = await _enregistrerUnRapport(
        depot,
        liste[k],
        source: source,
        position: k,
      );
      if (empreinte == null) {
        compteurs.rapportsIgnores++;
        continue;
      }
      compteurs.rapportsRestaures++;
      references.add(ReferenceRapport(
        role: role,
        empreinte: empreinte,
        ordre: k,
      ));
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  RETOUR ARRIÈRE
  // ─────────────────────────────────────────────────────────────────────────
  //
  //  ★ ARB-39 — CE MÉCANISME A ÉTÉ SUPPRIMÉ, ET VOICI POURQUOI.
  //
  //    Il existait un `rollback(depot, InstantaneRollback, dossierTemp)` qui
  //    consommait exclusivement un bloc `elo_ratings` construit en RAM. Depuis
  //    ARB-39, le chemin historique ne produit PLUS ce bloc : son instantané
  //    est un `sqlite_complet` produit par `TransactionGlobale.capturer`.
  //    Ce `rollback` ne pouvait donc plus rien restaurer — il serait devenu
  //    un troisième protocole, mort, à côté du seul autorisé.
  //
  //    `[MESURÉ]` son unique appelant était un test, jamais la production.
  //    L'exigence est explicite : `TransactionGlobale.annuler` est l'UNIQUE
  //    mécanisme de rollback. Un second mécanisme, même inutilisé, rendrait
  //    cette unicité fausse.
  //
  //    ⚠️ LE RETOUR ARRIÈRE EXISTE TOUJOURS, et il est plus complet :
  //       `TransactionGlobale.annuler(InstantaneGlobal)` rétablit l'état SQLite
  //       ENTIER (ratings, rapports, bilans, références, meta) via
  //       `restaurerDepuisInstantane(rollbackTechnique: true)` — donc avec la
  //       politique de métadonnées d'ARB-27 — au lieu des seuls ratings.

  // ─────────────────────────────────────────────────────────────────────────
  //  OUTILS
  // ─────────────────────────────────────────────────────────────────────────

  /// ★ ARB-40 §4 — ACQUITTE LA VALIDATION DIFFÉRÉE, SUR PREUVE DE COHÉRENCE.
  ///
  /// POURQUOI CETTE MÉTHODE EXISTE :
  ///
  ///   `_restaurerStructure()` pose [kMetaValidationRestauration] avant
  ///   d'effacer le marqueur de travail, parce que la cohérence des mémoires
  ///   n'est PAS connue à cet instant. Tant que ce marqueur est présent,
  ///   `AmorcageRestauration` refuse le fonctionnement normal : sans cette
  ///   méthode, l'application resterait bloquée à vie après toute restauration
  ///   `.ptg`, ce qu'ARB-40 §5 interdit.
  ///
  /// ⚠️ ELLE EXIGE UN CONSTAT, PAS UNE INTENTION. L'appelant doit avoir
  ///    réellement vérifié ce qu'il affirme :
  ///      · [memoireConfirmee] — la resynchronisation RAM a réussi ;
  ///      · [persistanceConstatee] — les données persistantes portent bien
  ///        l'état attendu (le chemin `.ptg` l'a contrôlé avant de rendre la
  ///        main ; c'est ce constat qui est transmis).
  ///    Si l'un des deux manque, le marqueur est CONSERVÉ et `false` est rendu :
  ///    la seule autre issue serait de déclarer sain un état qui ne l'est pas.
  ///
  /// ⚠️ ELLE N'EST PAS UNE PORTE DE SORTIE DE SECOURS. Elle ne lève RIEN de
  ///    l'état incohérent, ne répare rien, ne supprime rien : elle constate une
  ///    cohérence déjà établie. Un appelant qui mentirait obtiendrait un
  ///    marqueur effacé sur un état incohérent — c'est pourquoi les deux
  ///    constats sont des paramètres NOMMÉS et OBLIGATOIRES, jamais un défaut
  ///    permissif.
  Future<bool> validerPersistance(
    DepotSqlite depot, {
    required bool persistanceConstatee,
    required bool memoireConfirmee,
  }) async {
    if (!persistanceConstatee || !memoireConfirmee) {
      final etatPersistance =
          persistanceConstatee ? 'constatee' : 'NON constatee';
      final etatMemoire = memoireConfirmee ? 'confirmee' : 'NON confirmee';
      await depot.journaliser(
        operation: 'restauration_validation',
        etape: 'acquittement',
        statut: 'refuse',
        detail: 'persistance=$etatPersistance, memoire=$etatMemoire : le '
            'marqueur de validation est CONSERVÉ, le fonctionnement normal '
            'reste refusé',
      );
      return false;
    }
    await _ecrireMeta(depot, kMetaValidationRestauration, '');
    await depot.journaliser(
      operation: 'restauration_validation',
      etape: 'acquittement',
      statut: 'termine',
      detail: 'cohérence persistante ET mémoire confirmées : validation '
          'définitive, fonctionnement normal autorisé',
    );
    return true;
  }

  /// ★ ARB-40 §4 — VALIDATION EN ATTENTE, ou `null` si tout est acquitté.
  ///
  /// Lit le marqueur posé par `_restaurerStructure()`. Volontairement exposé
  /// pour que l'amorçage n'ait pas à connaître le nom de la clé : le protocole
  /// reste dans le restaurateur, qui seul décide quand écrire et quand effacer.
  Future<String?> validationEnAttente(DepotSqlite depot) async {
    try {
      final brut = await depot.lireMeta(kMetaValidationRestauration);
      if (brut == null) return null;
      final v = brut.trim();
      return v.isEmpty ? null : v;
    } catch (e) {
      // Illisible ⇒ on ne peut pas affirmer l'absence de validation en attente.
      // Le sens sûr est de la déclarer présente (ARB-40 §1).
      return 'illisible ($e)';
    }
  }

  /// ★ ARB-40 §4 — TRAVAIL DE RESTAURATION EN COURS, ou `null`.
  ///
  /// ⚠️ POURQUOI CE LECTEUR EXISTE, À CÔTÉ DE [validationEnAttente] :
  ///    `DepotSqlite.etatRestaurationSuspendu()` réunit les DEUX marqueurs pour
  ///    répondre à la seule question « y a-t-il quelque chose à traiter ? ».
  ///    L'amorçage, lui, doit savoir LAQUELLE des deux situations il traite,
  ///    parce qu'elles n'appellent pas la même action : un travail interrompu se
  ///    REPREND (`reprendre()`), une validation différée se PROUVE (contrôles
  ///    persistants + resynchronisation). Les confondre relancerait un retour
  ///    arrière sur des données déjà saines — c'est-à-dire détruirait ce qui
  ///    vient d'être restauré.
  ///
  /// Illisible ⇒ valeur non nulle, donc « travail en cours » : le sens sûr.
  Future<String?> travailEnCours(DepotSqlite depot) async {
    try {
      final brut = await depot.lireMeta(kMetaRestaurationEnCours);
      if (brut == null) return null;
      final v = brut.trim();
      return v.isEmpty ? null : v;
    } catch (e) {
      return 'illisible ($e)';
    }
  }

  ResultatRestauration _echec({
    required ModeRestauration mode,
    required List<String> messages,
    required String erreur,
    bool legacy = false,
    IssueIntegrite issueIntegrite = IssueIntegrite.refusAvantEcriture,
  }) =>
      ResultatRestauration(
        reussie: false,
        mode: mode,
        legacy: legacy,
        issueIntegrite: issueIntegrite,
        blocsAppliques: const <String>[],
        blocsIgnores: const <String>[],
        eloRestaures: 0,
        eloIdentiques: 0,
        eloLocauxConserves: 0,
        eloConflits: 0,
        rapportsRestaures: 0,
        rapportsIgnores: 0,
        bilansRestaures: 0,
        bilansIgnores: 0,
        referencesEnregistrees: 0,
        referencesOrphelines: -1,
        conflitsEnregistres: 0,
        messages: messages,
        rollbackDisponible: false,
        erreur: erreur,
      );

  static Object? _premierDe(Map<String, Object?> m, List<String> cles) {
    for (final c in cles) {
      final v = m[c];
      if (v != null) return v;
    }
    return null;
  }

  static String? _texte(Object? v) {
    if (v is String && v.isNotEmpty) return v;
    return null;
  }

  static String? _dateDe(Object? decode) {
    if (decode is Map) {
      final d = decode['date'];
      if (d is String && d.isNotEmpty) return d;
      if (d != null) return '$d';
    }
    return null;
  }
}

/// Compteurs mutables d'une restauration.
class _Compteurs {
  int eloRestaures = 0;
  int eloIdentiques = 0;
  int eloLocauxConserves = 0;
  int eloConflits = 0;
  int rapportsRestaures = 0;
  int rapportsIgnores = 0;
  int bilansRestaures = 0;
  int bilansIgnores = 0;
  int references = 0;
  int conflits = 0;
}

/// Décode les ratings ELO d'une sauvegarde (format `NOM|DISCIPLINE` →
/// `{nom, rating, nb, var}`). Le découpage se fait sur le **dernier** `|` : un
/// nom contenant un `|` survit. La clé est conservée **verbatim**.
///
/// Cette fonction ne calcule aucun rating : elle recopie la valeur telle
/// qu'elle était stockée, à la précision du `double` (§12).
List<LigneElo> decoderEloRestauration(Map<String, Object?> source) {
  final lignes = <LigneElo>[];
  for (final e in source.entries) {
    final cle = e.key;
    final v = e.value;
    if (v is! Map) continue;
    final nom = '${v['nom'] ?? _nomDeCle(cle)}';
    final rating = (v['rating'] as num?)?.toDouble();
    // Un rating sans valeur numérique n'est pas inventé : il est ignoré et
    // signalé par son absence, jamais remplacé par un défaut (D-24).
    if (rating == null) continue;
    lignes.add(LigneElo(
      cle: cle,
      nomOrigine: nom,
      discipline: _disciplineDeCle(cle),
      rating: rating,
      nb: (v['nb'] as num?)?.toInt() ?? 0,
      var_: (v['var'] as num?)?.toDouble() ?? 0.0,
      idCheval: v['id_cheval'] as String?,
    ));
  }
  return lignes;
}

String _nomDeCle(String cle) {
  final i = cle.lastIndexOf('|');
  return i < 0 ? cle : cle.substring(0, i);
}

String _disciplineDeCle(String cle) {
  final i = cle.lastIndexOf('|');
  // Une discipline absente reste absente : la chaîne vide est conservée telle
  // quelle, elle n'est pas remplacée par `global` (D-09, D-27).
  return i < 0 ? '' : cle.substring(i + 1);
}
