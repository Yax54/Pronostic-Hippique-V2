// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-36
//  IDENTIFICATION FIABLE DE LA PREMIÈRE INSTALLATION
//
//  ═══════════════════════════════════════════════════════════════════════════
//   LE PROBLÈME QUE CE FICHIER RÉSOUT
//  ═══════════════════════════════════════════════════════════════════════════
//
//  ARB-33 a corrigé le service : `IaPersonalityService.init()` n'écrit plus
//  `ia_date_installation` quand le mode n'est pas `premiereInstallation`.
//  Mais le MODE devait encore être décidé quelque part. Le critère retenu
//  alors — « le magasin SharedPreferences est totalement vide » — a été
//  DÉFINITIVEMENT REJETÉ par ARB-36, et pour trois raisons mesurables :
//
//    1. il est CONTINGENT au moment de la mesure (tout code qui écrit avant,
//       y compris une migration, le rend faux) ;
//    2. il ne distingue pas « jamais installé » de « sauvegarde restaurée
//       vide de toute clé » — cas explicitement cité par ARB-36 ;
//    3. il ne survit à RIEN : ni à une interruption, ni à un rollback.
//
//  ═══════════════════════════════════════════════════════════════════════════
//   CE QUI EST UTILISÉ, DANS CET ORDRE
//  ═══════════════════════════════════════════════════════════════════════════
//
//  ARB-36 impose : « Préférer d'abord une information fiable existante
//  (contexte de démarrage, résultat de reprise) ». C'est donc l'ordre :
//
//    ÉTAPE 1 — CONTEXTE DE DÉMARRAGE (le plus fiable, coût nul)
//      Un contexte EXPLICITE dit ce qui est en train de se passer : démarrage
//      ordinaire, restauration en cours, reprise après interruption, ou
//      retour arrière. Si le contexte est « restauration »/« reprise »/
//      « rollback », l'issue est CERTAINE et aucun marqueur n'est consulté :
//      ce n'est JAMAIS une première installation, quel que soit l'état du
//      stockage. C'est le seul moyen de tenir la contrainte « une
//      restauration ne doit pas être transformée en première installation ».
//
//    ÉTAPE 2 — RÉSULTAT DE REPRISE (persistant, autoritaire quand présent)
//      `kMetaRestaurationEnCours`, `kMetaRestaurationAppliquee` et
//      `kMetaRepriseDerniere` vivent dans la table `meta` du dépôt SQLite.
//      Mesuré : la restauration ne réécrit PAS `meta` depuis le contenu du
//      conteneur (elle recopie les tables de connaissances, pas `meta`), donc
//      ces marqueurs décrivent l'HISTOIRE DE CET APPAREIL et non le contenu
//      de la sauvegarde. Leur présence prouve qu'une restauration a eu lieu
//      ici : ce n'est donc pas une première installation.
//
//    ÉTAPE 3 — MARQUEUR LOCAL PERSISTANT (le seul que ce fichier crée)
//      Un témoin booléen, sans date estimée, écrit UNE fois et jamais
//      réécrit. Son rôle n'est pas de dater quoi que ce soit : il atteste
//      seulement qu'une installation a déjà été observée sur cet appareil.
//      Il ne peut donc pas inventer de date.
//
//  ⚠️ LES SEPT INDICES MATÉRIELS SONT UNIQUEMENT DES FAITS OBSERVABLES,
//     JAMAIS DES DATES. Aucun d'eux n'est converti en date d'installation :
//     ils servent à répondre « une installation a-t-elle déjà eu lieu ? »,
//     jamais « quand ? ». L'absence de tous ces faits sur une installation
//     PRÉEXISTANTE ne prouve pas qu'elle est neuve — c'est précisément
//     pourquoi l'étape 4 existe.
//
//    ÉTAPE 4 — INCERTITUDE DÉCLARÉE (le défaut prudent)
//      Si rien ne permet de conclure, l'issue est `incertaine`. L'appelant
//      DOIT alors traiter l'âge comme indéterminé : aucune date n'est
//      inventée, rien n'est écrit. C'est la seule réponse honnête, et c'est
//      la réponse par DÉFAUT de ce module.
//
//  ═══════════════════════════════════════════════════════════════════════════
//   COMPORTEMENT POUR UNE INSTALLATION PRÉEXISTANTE (exigence ARB-36)
//  ═══════════════════════════════════════════════════════════════════════════
//
//  « L'absence du marqueur ne prouve pas une nouvelle installation. » C'est
//  la raison d'être de l'étape 3 avant l'étape 4 : une installation
//  antérieure à l'existence du marqueur est RECONNUE par les faits matériels
//  de l'étape 3, et se voit répondre `installationExistante` — pas
//  `premiereInstallation`. Le marqueur est alors seulement POSÉ (pour les
//  démarrages suivants), sans qu'aucune date ne soit écrite.
//
//  ═══════════════════════════════════════════════════════════════════════════
//   CE QUE CE MODULE NE FAIT PAS
//  ═══════════════════════════════════════════════════════════════════════════
//
//    • aucune écriture de `ia_date_installation` : c'est le rôle EXCLUSIF de
//      `IaPersonalityService.init(mode: premiereInstallation)` ;
//    • aucune écriture d'une quelconque date estimée, nulle part ;
//    • aucune modification des données d'apprentissage, des poids, des
//      seuils, de l'ELO, des badges, des préférences, ni des règles PMU ou
//      financières ;
//    • aucune écriture sur le disque quand l'issue est `incertaine`.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/connaissances/_adapters/organisation_fichiers.dart'
    show OrganisationFichiers, kDossiers;
import 'amorcage_restauration.dart' show AmorcageRestauration, EtatAmorcage;
import '../services/prefs_coherence.dart';

/// Clé du marqueur LOCAL persistant (étape 3).
///
/// ⚠️ Elle est VOLONTAIREMENT ABSENTE de `BackupService._toutesLesCles` :
///
///   • la conserver après une réinitialisation complète serait un mensonge :
///     le reset ramène l'application à l'état d'usine, donc à « installation
///     neuve ». Le contrat de reset existant est respecté parce que le
///     marqueur n'est PAS protégé de l'effacement ;
///   • elle ne doit pas être écrasée par un import de sauvegarde : puisqu'elle
///     n'est pas dans la liste des clés sauvegardées, un conteneur `.ptg` ne
///     peut ni la porter, ni la remplacer. Une installation déjà observée ici
///     reste donc une installation déjà observée, même après restauration
///     d'une sauvegarde faite ailleurs.
///
/// ⚠️ Elle n'est pas non plus dans `_keysConfigIA` : ce n'est ni une
///    configuration, ni une préférence, ni une donnée de connaissance.
const String kCleMarqueurInstallation = 'systeme_installation_observee_v1';

/// Contexte de démarrage fourni par l'appelant.
///
/// Un contexte EXPLICITE est plus fiable que toute inférence sur le stockage :
/// il décrit ce qui est réellement en train de se passer. C'est pourquoi il
/// est consulté AVANT tout autre indice (étape 1).
enum ContexteDemarrage {
  /// Démarrage ordinaire de l'application. Rien d'extraordinaire n'est en
  /// cours — c'est le cas NORMAL, et le seul où une inference soit légitime.
  ordinaire,

  /// Une restauraTION de sauvegarde est en cours ou vient d'avoir lieu.
  /// ⇒ JAMAIS une première installation, quel que soit l'état du stockage.
  restauration,

  /// Reprise après une opération interrompue.
  /// ⇒ JAMAIS une première installation : l'appareil porte un historique.
  repriseApresInterruption,

  /// Retour arrière technique (rollback) en cours ou terminé.
  /// ⇒ JAMAIS une première installation.
  rollback,
}

/// Issue de l'identification.
enum IssueInstallation {
  /// Première installation RÉELLE, établie sur des faits concordants.
  ///
  /// C'est la SEULE issue qui autorise l'écriture de `ia_date_installation`
  /// par `IaPersonalityService.init(mode: premiereInstallation)`.
  premiereInstallation,

  /// Une installation a déjà été observée sur cet appareil. Aucune date ne
  /// doit être créée : soit elle existe déjà, soit son absence est
  /// authentique et doit le rester.
  installationExistante,

  /// Rien ne permet de conclure. L'âge doit rester INDÉTERMINÉ, et RIEN ne
  /// doit être écrit. C'est le défaut prudent.
  incertaine,
}

/// Diagnostic complet, avec la RAISON de l'issue.
///
/// ⚠️ La raison est rendue à l'appelant pour qu'une décision ne soit jamais
///    présentée sans sa justification. Un `premiereInstallation` sans raison
///    identifiable ne doit pas être utilisé.
@immutable
class DiagnosticInstallation {
  const DiagnosticInstallation({
    required this.issue,
    required this.raison,
    required this.faitsObservables,
    required this.marqueurPresentAvant,
  });

  final IssueInstallation issue;

  /// Justification lisible de l'issue. Jamais vide.
  final String raison;

  /// Faits matériels observés, dans l'ordre de consultation. Sert à montrer
  /// que la décision ne repose pas sur une hypothèse.
  final List<String> faitsObservables;

  /// Le marqueur local était-il déjà présent AVANT cet appel ?
  ///
  /// Permet de distinguer « installation neuve » de « installation
  /// préexistante dont le marqueur vient d'être posé ».
  final bool marqueurPresentAvant;

  /// Vrai pour [IssueInstallation.incertaine] : l'appelant NE DOIT PAS
  /// présenter d'âge, ni écrire de date.
  bool get ageDoitResterIndetermine => issue == IssueInstallation.incertaine;

  @override
  String toString() => 'DiagnosticInstallation(issue: ${issue.name}, '
      'raison: $raison, faits: ${faitsObservables.join(" | ")}, '
      'marqueurAvant: $marqueurPresentAvant)';
}

/// Identification de la première installation.
///
/// ⚠️ CLASSE SANS ÉTAT : elle ne conserve rien entre deux appels. Un état
///    interne rendrait le résultat dépendant de l'ordre des appels, donc non
///    reproductible — exactement le défaut du critère « prefs vide ».
class IdentificationInstallation {
  const IdentificationInstallation._();

  /// Racine des données, injectable pour les tests (§14 : jamais les données
  /// réelles de l'utilisateur).
  static String? _racineForceePourTest;

  /// Injecte une racine isolée. Réservé aux tests.
  @visibleForTesting
  static void definirRacinePourTest(String? racine) {
    _racineForceePourTest = racine;
  }

  /// Identifie l'installation.
  ///
  /// [contexte] décrit ce que l'appelant sait de la situation courante. Le
  /// défaut est [ContexteDemarrage.ordinaire] : c'est le cas normal, et c'est
  /// aussi celui où l'inférence est permise.
  ///
  /// [poserMarqueur] autorise l'écriture du marqueur (étape 3). Laisser à
  /// `false` rend l'appel STRICTEMENT en lecture ; c'est utile pour un test
  /// qui veut observer sans rien changer sur le disque.
  static Future<DiagnosticInstallation> identifier({
    ContexteDemarrage contexte = ContexteDemarrage.ordinaire,
    bool poserMarqueur = true,
  }) async {
    final faits = <String>[];

    // ─────────────────────────────────────────────────────────────────────
    //  ÉTAPE 1 — CONTEXTE DE DÉMARRAGE : autoritaire, coût nul.
    // ─────────────────────────────────────────────────────────────────────
    if (contexte != ContexteDemarrage.ordinaire) {
      faits.add('contexte de démarrage = ${contexte.name}');
      // On lit quand même le marqueur : c'est une LECTURE, elle n'engage rien.
      final prefs = await SharedPreferences.getInstance();
      final present = _lireMarqueur(prefs);
      return DiagnosticInstallation(
        issue: IssueInstallation.installationExistante,
        raison: 'contexte explicite `${contexte.name}` : une restauration, une '
            'reprise ou un rollback n\'est JAMAIS une première installation, '
            'quel que soit l\'état du stockage (ARB-36 §1)',
        faitsObservables: List<String>.unmodifiable(faits),
        marqueurPresentAvant: present,
      );
    }
    faits.add('contexte de démarrage = ordinaire');

    final prefs = await SharedPreferences.getInstance();

    // ─────────────────────────────────────────────────────────────────────
    //  ÉTAPE 2 — RÉSULTAT DE REPRISE (marqueurs du dépôt, histoire locale).
    //  ⚠️ LUS EN LECTURE SEULE. Aucun n'est écrit ici.
    // ─────────────────────────────────────────────────────────────────────
    final marqueurAvant = _lireMarqueur(prefs);

    final signalReprise = _lireSignalReprise(faits);

    // ─────────────────────────────────────────────────────────────────────
    //  ÉTAPE 3 — FAITS MATÉRIELS OBSERVABLES.
    //  ⚠️ AUCUN N'EST UNE DATE. Ils répondent « déjà installé ? », pas
    //     « quand ? ».
    // ─────────────────────────────────────────────────────────────────────
    final List<String> faitsMateriels = <String>[];

    // (a) le marqueur local lui-même
    if (marqueurAvant) {
      faitsMateriels.add('marqueur local `$kCleMarqueurInstallation` présent');
    }

    // (b) une date d'installation déjà écrite (par une install antérieure)
    if (prefs.getString('ia_date_installation') != null) {
      faitsMateriels.add('`ia_date_installation` déjà présent');
    }

    // (c) toute clé de connaissance déjà présente — un appareil vierge n'en a
    //     aucune. On teste l'EXISTENCE, pas la valeur : aucune date n'est lue.
    // ★ COHÉRENCE PREFS : l'inventaire matériel lit le STOCKAGE réel. Sur un
    //   cache amputé par un `reload()` concurrent, un appareil déjà installé
    //   pouvait être déclaré vierge.
    final clesPresentes =
        (await PrefsCoherence.instance.toutesLesCles()).toSet();
    if (clesPresentes.isNotEmpty) {
      // On nomme un exemple pour que le fait soit vérifiable, sans exposer de
      // valeur. Un tri rend le message déterministe.
      final exemple = (clesPresentes.toList()..sort()).first;
      faitsMateriels.add('${clesPresentes.length} clé(s) déjà présente(s) '
          'dans SharedPreferences (ex. `$exemple`)');
    }

    // (d) la base structurée existe sur le disque
    final String? baseExistante = await _cheminBaseExistante();
    if (baseExistante != null) {
      faitsMateriels.add('base structurée présente ($baseExistante)');
    }

    // (e) des archives segmentées existent
    final String? archivesExistantes = await _cheminDossierNonVide('archives');
    if (archivesExistantes != null) {
      faitsMateriels.add('archives présentes ($archivesExistantes)');
    }

    // (f) une configuration existe
    final String? configExistante = await _cheminDossierNonVide('config');
    if (configExistante != null) {
      faitsMateriels.add('configuration présente ($configExistante)');
    }

    // (g) une sauvegarde a déjà été exportée
    final String? sauvegardesExistantes =
        await _cheminDossierNonVide('sauvegardes');
    if (sauvegardesExistantes != null) {
      faitsMateriels.add('sauvegardes exportées présentes '
          '($sauvegardesExistantes)');
    }

    faits.addAll(faitsMateriels);

    // ─────────────────────────────────────────────────────────────────────
    //  DÉCISION
    // ─────────────────────────────────────────────────────────────────────

    // (1) Un signal de reprise prouve qu'une restauration a eu lieu ici.
    if (signalReprise != null) {
      faits.add('signal de reprise : $signalReprise');
      return _conclure(
        issue: IssueInstallation.installationExistante,
        raison: 'un marqueur de restauration/reprise est présent '
            '(`$signalReprise`) : une restauration a déjà eu lieu sur cet '
            'appareil, ce n\'est donc pas une première installation',
        faits: faits,
        marqueurAvant: marqueurAvant,
        poserMarqueur: poserMarqueur,
        prefs: prefs,
      );
    }

    // (2) Des faits matériels existent : l'appareil a déjà été utilisé.
    if (faitsMateriels.isNotEmpty) {
      return _conclure(
        issue: IssueInstallation.installationExistante,
        raison: 'au moins un fait matériel atteste une installation '
            'antérieure (${faitsMateriels.first}) ; l\'absence du marqueur '
            'local ne prouve PAS une nouvelle installation (ARB-36)',
        faits: faits,
        marqueurAvant: marqueurAvant,
        poserMarqueur: poserMarqueur,
        prefs: prefs,
      );
    }

    // (3) AUCUN fait matériel. Deux lectures possibles, et elles ne sont PAS
    //     équivalentes :
    //       • installation réellement neuve → écrire la date est CORRECT ;
    //       • appareil préexistant dont tous les faits ont disparu (dossier
    //         de données vidé par l'utilisateur, par exemple) → écrire serait
    //         INVENTER une date.
    //     Rien ne permet de trancher entre les deux. ARB-36 impose alors de
    //     garder l'âge INDÉTERMINÉ plutôt que d'inventer une date.
    //
    //     ⚠️ C'EST UNE DÉCISION, PAS UN OUBLI. Un appareil réellement neuf
    //        n'obtiendra donc pas de date d'installation au premier
    //        démarrage : son ancienneté restera « inconnue » jusqu'à ce qu'un
    //        fait permette de conclure. C'est le prix explicite de la règle
    //        « ne pas inventer de date ».
    return _conclure(
      issue: IssueInstallation.incertaine,
      raison: 'aucun fait observable ne permet d\'établir qu\'une '
          'installation a déjà eu lieu, et aucun ne permet d\'établir le '
          'contraire. ARB-36 : on garde l\'ancienneté INDÉTERMINÉE plutôt '
          'que d\'inventer une date — rien n\'est écrit',
      faits: faits,
      marqueurAvant: marqueurAvant,
      poserMarqueur: false, // Rien n'est écrit quand l'issue est incertaine.
      prefs: prefs,
    );
  }

  /// Lit le marqueur local de façon DÉFENSIVE.
  ///
  /// ── POURQUOI CE N'EST PAS UN `getBool()` DIRECT ─────────────────────────
  ///   MESURÉ (test M9) : `SharedPreferences.getBool()` fait un cast
  ///   `as bool?` (`shared_preferences_legacy.dart:118`) et LÈVE une
  ///   `TypeError` si la valeur stockée n'est pas un booléen. Une valeur
  ///   corrompue — ou écrite par une version antérieure au type actuel —
  ///   ferait donc planter l'identification ENTIÈRE, donc le démarrage.
  ///
  ///   Une lecture défensive rend `false` dans ce cas : le marqueur est
  ///   considéré ABSENT, ce qui est le choix PRUDENT (on ne conclut pas
  ///   « installé » sur une valeur illisible), et les faits matériels
  ///   prennent le relais. Aucune exception n'est convertie en succès :
  ///   la valeur fautive reste sur le disque, et l'anomalie est journalisée.
  static bool _lireMarqueur(SharedPreferences prefs) {
    final Object? brut = prefs.get(kCleMarqueurInstallation);
    if (brut == null) return false;
    if (brut is bool) return brut;
    // Type inattendu : on ne convertit PAS (une date ne devient pas `true`),
    // on le signale et on considère le marqueur absent.
    debugPrint('[IdentificationInstallation] ⚠️ marqueur '
        '`$kCleMarqueurInstallation` de type inattendu '
        '(${brut.runtimeType}) — ignoré, considéré ABSENT');
    return false;
  }

  /// Termine le diagnostic, en posant le marqueur quand c'est autorisé.
  ///
  /// ⚠️ LE MARQUEUR N'EST POSÉ QUE POUR `installationExistante`. C'est
  ///    volontaire : le poser sur une issue `incertaine` reviendrait à créer
  ///    un FAIT à partir d'une incertitude, et fausserait tous les démarrages
  ///    suivants — exactement le travers du critère « prefs vide ».
  static Future<DiagnosticInstallation> _conclure({
    required IssueInstallation issue,
    required String raison,
    required List<String> faits,
    required bool marqueurAvant,
    required bool poserMarqueur,
    required SharedPreferences prefs,
  }) async {
    var aPose = false;
    if (poserMarqueur &&
        issue == IssueInstallation.installationExistante &&
        !marqueurAvant) {
      // Témoin BOOLÉEN : aucune date, aucune estimation. Il atteste seulement
      // qu'une installation a été observée ici.
      aPose = await PrefsCoherence.instance.ecrire(() => prefs.setBool(kCleMarqueurInstallation, true));
      if (!aPose) {
        // Un échec n'est pas avalé : il est DIT. Il n'invalide pas l'issue
        // (les faits matériels restent vrais), mais l'appelant saura que le
        // marqueur manquera au prochain démarrage.
        faits = List<String>.from(faits)
          ..add('⚠️ marqueur local NON écrit (refus du stockage)');
      } else {
        faits = List<String>.from(faits)
          ..add('marqueur local posé (témoin booléen, sans date)');
      }
    }

    return DiagnosticInstallation(
      issue: issue,
      raison: raison,
      faitsObservables: List<String>.unmodifiable(faits),
      marqueurPresentAvant: marqueurAvant,
    );
  }

  /// Lit le RÉSULTAT DE REPRISE déjà établi par `AmorcageRestauration`.
  ///
  /// ── POURQUOI CETTE SOURCE, ET PAS UNE LECTURE DIRECTE DU DÉPÔT ──────────
  ///   `AmorcageRestauration.executer()` est appelé dans `main()` AVANT
  ///   `_initialiserConsommateurs()`, donc avant ce module. Il a déjà ouvert
  ///   le dépôt et déjà interrogé `Restaurateur.reprendre()`. Son verdict
  ///   [VerdictAmorcage] est donc :
  ///     • DÉJÀ CALCULÉ (aucun coût, aucune seconde connexion concurrente —
  ///       ce que §4 interdit) ;
  ///     • PLUS FIABLE qu'une lecture de drapeaux : il porte le résultat réel
  ///       de la reprise, pas seulement l'existence d'un marqueur ;
  ///     • EXACTEMENT l'« information fiable existante (contexte de démarrage,
  ///       résultat de reprise) » qu'ARB-36 demande de préférer.
  ///
  ///   ⚠️ On ne déduit JAMAIS « installation neuve » de l'absence de verdict.
  ///      `dernier == null` signifie seulement que l'amorçage n'a pas été
  ///      exécuté (test unitaire, par exemple) — pas que rien ne s'est passé.
  static String? _lireSignalReprise(List<String> faits) {
    final verdict = AmorcageRestauration.instance.dernier;
    if (verdict == null) {
      faits.add('aucun verdict d\'amorçage disponible — le résultat de '
          'reprise ne peut pas être consulté');
      return null;
    }
    faits.add('verdict d\'amorçage : ${verdict.etat.name} '
        '(motif `${verdict.motif}`)');

    // (a) Une reprise a RÉELLEMENT eu lieu : l'appareil porte un travail
    //     interrompu qui a été traité. Ce n'est pas une première installation.
    if (verdict.etat == EtatAmorcage.recupere) {
      return 'amorçage `${verdict.motif}` : une restauration interrompue a '
          'été reprise sur cet appareil';
    }

    // (b) Un instantané était marqué « en cours » AVANT la reprise, même si
    //     la reprise n'a rien eu à faire. Le fait qu'une restauration ait été
    //     ENTAMÉE ici suffit : ce n'est pas une première installation.
    if (verdict.suspenduAvant != null) {
      return 'un instantané de restauration était suspendu avant l\'amorçage '
          '(`${verdict.suspenduAvant}`) : une restauration a été engagée sur '
          'cet appareil';
    }

    // (c) Un instantané reste suspendu APRÈS la reprise : l'état n'est pas
    //     sain, mais il prouve aussi qu'une restauration a été engagée.
    if (verdict.suspendu != null) {
      return 'un instantané de restauration reste suspendu après l\'amorçage '
          '(`${verdict.suspendu}`) : une restauration a été engagée ici';
    }

    return null;
  }

  /// Chemin de la base structurée si elle existe, `null` sinon.
  static Future<String?> _cheminBaseExistante() async {
    try {
      final org = await OrganisationFichiers.initialiser(
        racineForcee: _racineForceePourTest,
      );
      final f = File(org.cheminBase);
      return await f.exists() ? f.path : null;
    } catch (_) {
      return null;
    }
  }

  /// Chemin d'un dossier déclaré, s'il existe ET contient au moins une entrée.
  ///
  /// ⚠️ `OrganisationFichiers.initialiser()` CRÉE les six dossiers. Un dossier
  ///    existant ne prouve donc RIEN : seule la présence d'une entrée à
  ///    l'intérieur est un fait. C'est pourquoi on teste le contenu.
  static Future<String?> _cheminDossierNonVide(String nom) async {
    try {
      final org = await OrganisationFichiers.initialiser(
        racineForcee: _racineForceePourTest,
      );
      final dir = Directory(org.chemin(nom));
      if (!await dir.exists()) return null;
      final contenu = await dir.list().toList();
      return contenu.isEmpty ? null : dir.path;
    } catch (_) {
      return null;
    }
  }

  /// Les dossiers déclarés, exposés en lecture seule pour les diagnostics.
  static List<String> get dossiersDeclares =>
      List<String>.unmodifiable(kDossiers.map((d) => d.nom));
}
