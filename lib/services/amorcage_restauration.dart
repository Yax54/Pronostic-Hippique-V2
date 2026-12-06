/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É4-B4 — AMORÇAGE : LA REPRISE DÉCIDE DU DÉMARRAGE (ARB-19)
///
///  DÉFAUT MESURÉ AVANT CE FICHIER. `main.dart` appelait
///
///      await RepriseRestaurationService.instance.executerAuDemarrage();
///
///  en JETANT le résultat, APRÈS `AlertService.init()`, `IaMemoryService.init()`,
///  `IaArchiveService.charger()`, `ArriveeOfficielleService.charger()`,
///  `EloService.init()` et l'amorçage de la surveillance ELO. Trois
///  conséquences, toutes vérifiables :
///
///    1. la reprise s'exécutait APRÈS que les services consommateurs aient lu
///       et mis en cache des données qu'elle allait ensuite modifier ;
///    2. un échec de reprise (instantané absent, retour arrière impossible,
///       exception) n'empêchait RIEN : les migrations, `DataRefreshService` et
///       `runApp()` s'enchaînaient sur un état potentiellement partiel ;
///    3. `DepotSqlite.exigerEtatSain()` — la protection écrite pour ce cas —
///       n'avait AUCUN appelant de production (mesuré : deux occurrences dans
///       `lib/`, ses définitions).
///
///  CE FICHIER EST LE RACCORDEMENT, PAS UN DIAGNOSTIC DE PLUS. Il est le seul
///  mécanisme que `main.dart` consulte pour décider s'il a le droit de démarrer
///  le fonctionnement normal. Les trois issues sont celles de la consigne :
///
///    • [EtatAmorcage.normal]   — aucun travail interrompu, ou travail constaté
///      sans objet : démarrage normal ;
///    • [EtatAmorcage.recupere] — travail interrompu, reprise RÉUSSIE et état
///      redevenu sain : démarrage normal APRÈS récupération ;
///    • [EtatAmorcage.bloque]   — récupération impossible, dépôt inaccessible,
///      exception, ou marqueur de suspension toujours présent : AUCUN service
///      consommateur, AUCUNE application normale.
///
///  ⚠️ CE QUE CE FICHIER NE FAIT PAS, ET QU'IL NE FAUT PAS CROIRE
///  ─────────────────────────────────────────────────────────────
///   • il ne décide aucune règle métier de restauration : la décision reste
///     entièrement dans `Restaurateur.reprendre()`, qui n'est pas modifié ;
///   • il n'efface aucun marqueur, ne supprime aucune donnée, ne « répare »
///     rien. Sur échec, les instantanés, marqueurs et journaux restent en
///     place : ils sont la preuve et le support d'une nouvelle tentative ;
///   • il n'invente pas de porte de sortie. Une récupération réellement
///     impossible laisse l'application bloquée, avec une nouvelle tentative
///     possible (bouton) mais aucun contournement des protections.
library;

import 'package:flutter/foundation.dart';

import '../data/connaissances/_adapters/depot_sqlite.dart';
import '../data/connaissances/_adapters/pont_elo.dart';
import '../data/connaissances/_sauvegarde/restaurateur.dart';
import 'coordination_restauration.dart';
import 'coordinateur_resynchronisation_ram.dart';
import 'reprise_restauration_service.dart';

/// Issue de l'amorçage, pour `main.dart` et pour l'écran de récupération.
enum EtatAmorcage {
  /// Aucun travail interrompu : le fonctionnement normal est autorisé.
  normal,

  /// Travail interrompu, repris avec succès, état redevenu sain.
  recupere,

  /// L'état n'est pas établi : le fonctionnement normal est INTERDIT.
  bloque,
}

/// Verdict d'amorçage. Volontairement explicite plutôt qu'un booléen : la
/// différence entre « rien à faire » et « récupéré » change ce que
/// l'utilisateur doit comprendre, et « bloqué » doit dire POURQUOI.
class VerdictAmorcage {
  const VerdictAmorcage({
    required this.etat,
    required this.motif,
    this.bilan,
    this.suspendu,
    this.suspenduAvant,
    this.erreur,
  });

  final EtatAmorcage etat;

  /// Motif stable, destiné aux tests et au journal (jamais à l'utilisateur).
  final String motif;

  /// Bilan de la reprise, quand elle a pu être tentée.
  final BilanRepriseDemarrage? bilan;

  /// Chemin d'instantané encore marqué « en cours » APRÈS la reprise.
  final String? suspendu;

  /// Chemin d'instantané marqué « en cours » AVANT la reprise.
  final String? suspenduAvant;

  /// Message d'erreur technique, quand il y en a un.
  final String? erreur;

  /// `true` si et seulement si le fonctionnement normal est autorisé.
  bool get autoriseFonctionnementNormal => etat != EtatAmorcage.bloque;

  /// Explication destinée à l'utilisateur, sans jargon interne.
  String get explicationUtilisateur {
    switch (etat) {
      case EtatAmorcage.normal:
        return 'Démarrage normal.';
      case EtatAmorcage.recupere:
        final r = bilan?.resultat;
        if (r == null) return 'Une opération interrompue a été terminée.';
        switch (r.action) {
          case ResultatReprise.actionAnnulee:
            return 'Une restauration interrompue a été annulée : vos données '
                'antérieures ont été rétablies.';
          case ResultatReprise.actionControlesRejoues:
            return 'Une restauration interrompue a été finalisée : les données '
                'restaurées ont été vérifiées et conservées.';
          case ResultatReprise.actionIncoherence:
            return 'Une restauration interrompue s\'est révélée incohérente à '
                'la vérification : elle a été annulée et vos données '
                'antérieures ont été rétablies.';
          default:
            return 'Une opération interrompue a été traitée.';
        }
      case EtatAmorcage.bloque:
        switch (motif) {
          case 'suspendu_persistant':
            return 'Une restauration est restée inachevée et n\'a pas pu être '
                'terminée. Vos données n\'ont pas été modifiées par cette '
                'tentative.';
          case 'irrecuperable':
            return 'Une restauration interrompue n\'a pas pu être analysée. '
                'Aucune donnée n\'a été supprimée.';
          case 'retour_arriere_echoue':
            return 'Une restauration incohérente n\'a pas pu être défaite. '
                'Aucune donnée n\'a été supprimée.';
          case 'depot_inaccessible':
            return 'Le stockage de l\'application n\'a pas pu être ouvert. '
                'Aucune donnée n\'a été supprimée.';
          case 'reprise_impossible':
            return 'La vérification de vos données interrompues n\'a pas pu '
                'aboutir. Aucune donnée n\'a été supprimée.';
          default:
            return 'L\'état de vos données n\'a pas pu être établi. Aucune '
                'donnée n\'a été supprimée.';
        }
    }
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'etat': etat.name,
        'motif': motif,
        'suspendu': suspendu,
        'suspendu_avant': suspenduAvant,
        'erreur': erreur,
        'reprise': bilan?.resultat?.toJson(),
      };
}

/// Coordinateur d'amorçage : ouverture minimale, reprise, puis décision.
///
/// L'ordre des trois étapes est le contrat, pas une commodité :
///
///   1. **ouverture minimale** — `PontElo.ouvrir()` ouvre le dépôt et crée
///      l'arborescence, SANS charger aucun rating (mesuré : `ouvrir()` ne lit
///      ni `elo_ratings` ni SharedPreferences) ; la reprise a besoin du dépôt,
///      elle n'a pas besoin de l'ELO ;
///   2. **reprise** — `Restaurateur.reprendre()`, seule logique métier ;
///   3. **décision** — relire le marqueur APRÈS la reprise et confronter le
///      bilan. Un marqueur qui survit à la reprise signifie que celle-ci n'a
///      pas abouti, quelle que soit sa réponse.
class AmorcageRestauration {
  AmorcageRestauration({
    this.racineForcee,
    Future<bool> Function()? ouvreur,
    Future<String?> Function(DepotSqlite depot)? lecteurSuspendu,
    Future<BilanRepriseDemarrage> Function()? reprise,
    Future<bool> Function()? resynchroniseur,
  })  : _ouvreur = ouvreur,
        _lecteurSuspendu = lecteurSuspendu,
        _reprise = reprise,
        _resynchroniseur = resynchroniseur;

  /// Instance de production, utilisée par `main.dart`.
  static final AmorcageRestauration instance = AmorcageRestauration();

  /// Racine imposée. Réservé aux tests : en production, la racine est celle
  /// du répertoire privé de l'application, résolue par `OrganisationFichiers`.
  final String? racineForcee;

  final Future<bool> Function()? _ouvreur;
  final Future<String?> Function(DepotSqlite depot)? _lecteurSuspendu;
  final Future<BilanRepriseDemarrage> Function()? _reprise;

  /// ★ ARB-40 §5 — resynchronisation des mémoires, utilisée comme PREUVE DE
  /// COHÉRENCE avant de lever une suspension durable. Injectable pour les
  /// tests, comme les trois autres portes ci-dessus.
  final Future<bool> Function()? _resynchroniseur;

  VerdictAmorcage? _dernier;

  /// ★ ARB-40 §5 — journal des décisions de PROTECTION (levée ou maintien).
  ///
  /// ⚠️ SÉPARÉ DE [dernier], ET C'EST DÉLIBÉRÉ : le verdict d'amorçage ne dit
  ///    rien de la suspension durable, qui est une décision d'une autre nature.
  ///    Les confondre rendrait impossible de démontrer, test à l'appui, LAQUELLE
  ///    des deux protections a réellement agi.
  final List<String> journal = <String>[];

  /// Dernier verdict rendu, pour l'interface et le journal.
  VerdictAmorcage? get dernier => _dernier;

  /// Exécute l'amorçage. **Ne lève jamais** : toute anomalie devient un verdict
  /// bloquant, jamais une exception qui empêcherait d'afficher l'écran de
  /// récupération. Un plantage ici serait pire que le défaut corrigé.
  Future<VerdictAmorcage> executer() async {
    // ── 1. OUVERTURE MINIMALE ────────────────────────────────────────────
    bool ouvert;
    try {
      ouvert = await (_ouvreur ??
          () => PontElo.instance.ouvrir(racineForcee: racineForcee))();
    } catch (e) {
      final v = VerdictAmorcage(
        etat: EtatAmorcage.bloque,
        motif: 'depot_inaccessible',
        erreur: '$e',
      );
      _dernier = v;
      return v;
    }
    if (!ouvert) {
      final v = const VerdictAmorcage(
        etat: EtatAmorcage.bloque,
        motif: 'depot_inaccessible',
      );
      _dernier = v;
      return v;
    }

    final depot = PontElo.instance.depotPourSauvegarde;
    if (depot == null) {
      final v = const VerdictAmorcage(
        etat: EtatAmorcage.bloque,
        motif: 'depot_inaccessible',
      );
      _dernier = v;
      return v;
    }

    // ── 2. MARQUEUR AVANT REPRISE ────────────────────────────────────────
    // Sert uniquement au verdict (et au diagnostic), jamais à décider à la
    // place de `reprendre()`. Un marqueur illisible rend l'état indéterminable
    // : c'est un blocage, pas une supposition optimiste.
    String? avant;
    try {
      avant = await (_lecteurSuspendu ?? (d) => d.etatRestaurationSuspendu())(depot);
    } catch (e) {
      final v = VerdictAmorcage(
        etat: EtatAmorcage.bloque,
        motif: 'etat_indeterminable',
        erreur: '$e',
      );
      _dernier = v;
      return v;
    }

    // ── 3. REPRISE ───────────────────────────────────────────────────────
    BilanRepriseDemarrage bilan;
    try {
      bilan = await (_reprise ??
          () => RepriseRestaurationService.instance.executerAuDemarrage())();
    } catch (e) {
      // `executerAuDemarrage()` absorbe déjà ses erreurs ; si malgré tout une
      // exception remonte, la reprise n'a pas pu être tentée jusqu'au bout.
      final v = VerdictAmorcage(
        etat: EtatAmorcage.bloque,
        motif: 'reprise_impossible',
        suspenduAvant: avant,
        erreur: '$e',
      );
      _dernier = v;
      return v;
    }

    // ── 4. MARQUEUR APRÈS REPRISE ────────────────────────────────────────
    String? apres;
    try {
      apres = await (_lecteurSuspendu ?? (d) => d.etatRestaurationSuspendu())(depot);
    } catch (e) {
      final v = VerdictAmorcage(
        etat: EtatAmorcage.bloque,
        motif: 'etat_indeterminable',
        bilan: bilan,
        suspenduAvant: avant,
        erreur: '$e',
      );
      _dernier = v;
      return v;
    }

    final v = _decider(bilan: bilan, avant: avant, apres: apres);
    _dernier = v;

    // ── 5. ★ ARB-40 §5 — LA PROTECTION EST RELÂCHÉE ICI SI, ET SEULEMENT SI,
    //      L'ÉTAT EST DÉMONTRÉ SAIN.
    //
    //  POURQUOI À CET ENDROIT PRÉCIS : c'est le seul point d'exécution qui
    //  dispose à la fois (a) du verdict de reprise persistant et (b) d'un état
    //  de stockage ouvert et vérifié. Le faire ailleurs — dans un écran, un
    //  minuteur, un producteur — serait exactement la « libération arbitraire »
    //  qu'ARB-40 §3 interdit.
    //
    //  ⚠️ CE N'EST PAS UNE SECONDE DÉCISION : le verdict est déjà rendu par
    //     `_decider()`, qui n'est pas modifié. On CONSOMME ce verdict pour
    //     accorder ou refuser la levée. Aucune règle n'est réécrite ici.
    //
    //  ⚠️ UNE LEVÉE N'A JAMAIS LIEU SANS PREUVE DE COHÉRENCE MÉMOIRE : ARB-40
    //     §5 impose « après récupération réussie ET vérification de la cohérence
    //     persistante ET RAM ». Une resynchronisation en échec laisse donc la
    //     suspension posée, même si les données persistantes sont saines.
    await _relacherProtectionSiSain(v);
    return v;
  }

  /// Décide de la levée de la suspension durable, et laisse une trace.
  ///
  /// Isolé de [executer] pour être lisible ligne à ligne. Ne lève jamais.
  Future<void> _relacherProtectionSiSain(VerdictAmorcage v) async {
    final coordination = CoordinationRestauration.instance;
    if (!coordination.suspenduDurablement) return;

    if (!v.autoriseFonctionnementNormal) {
      // Récupération non aboutie : on CONSERVE tout, et on le dit. Aucun
      // reset, aucune suppression d'acquis (ARB-40 §5).
      journal.add(
        'ARB-40 §5 — récupération non aboutie (${v.motif}) : suspension '
        'durable CONSERVÉE, éléments de récupération intacts.',
      );
      return;
    }

    final memoireOk = await _verifierCoherenceMemoire();
    if (!memoireOk) {
      journal.add(
        'ARB-40 §5 — données persistantes saines MAIS mémoire non cohérente : '
        'suspension durable CONSERVÉE (ARB-40 §4).',
      );
      return;
    }

    if (coordination.leverSuspensionDurable(
      par: 'AmorcageRestauration (récupération vérifiée)',
    )) {
      journal.add(
        'ARB-40 §5 — cohérence persistante ET mémoire confirmées : suspension '
        'durable levée, fonctionnement normal autorisé.',
      );
    }
  }

  /// ★ ARB-40 §4/§5 — preuve de cohérence mémoire, ou `false` si elle ne peut
  /// pas être établie.
  ///
  /// ⚠️ NE LÈVE JAMAIS, et rend `false` sur exception : une preuve impossible
  ///    n'autorise pas la levée. C'est le sens sûr exigé par ARB-40 §1.
  Future<bool> _verifierCoherenceMemoire() async {
    try {
      final resynchroniseur = _resynchroniseur;
      if (resynchroniseur != null) return await resynchroniseur();
      final bilan =
          await CoordinateurResynchronisationRam.instance.resynchroniser(
        motif: 'récupération au démarrage (ARB-40 §5)',
      );
      return bilan.reussi;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[Amorcage] ARB-40 §5 — preuve de cohérence mémoire '
            'IMPOSSIBLE ($e) : la suspension durable n\'est pas levée');
      }
      return false;
    }
  }

  /// Table de décision. Elle est séparée de [executer] pour être lisible et
  /// vérifiable ligne à ligne, sans effet de bord.
  VerdictAmorcage _decider({
    required BilanRepriseDemarrage bilan,
    required String? avant,
    required String? apres,
  }) {
    // (a) Un marqueur qui SURVIT à la reprise prouve que la reprise n'a pas
    //     abouti, quelle que soit la réponse qu'elle a rendue. C'est le
    //     contrôle le plus direct de l'état réellement restauré.
    if (apres != null) {
      return VerdictAmorcage(
        etat: EtatAmorcage.bloque,
        motif: 'suspendu_persistant',
        bilan: bilan,
        suspendu: apres,
        suspenduAvant: avant,
      );
    }

    // (b) Reprise impossible à tenter (dépôt non ouvert au moment de l'appel,
    //     exception absorbée par le service).
    if (bilan.erreur != null && bilan.resultat == null) {
      return VerdictAmorcage(
        etat: EtatAmorcage.bloque,
        motif: 'reprise_impossible',
        bilan: bilan,
        suspenduAvant: avant,
        erreur: bilan.erreur,
      );
    }

    final r = bilan.resultat;

    // (c) Aucun travail constaté : le cas normal.
    if (r == null) {
      return VerdictAmorcage(
        etat: EtatAmorcage.normal,
        motif: 'aucun_travail',
        bilan: bilan,
        suspenduAvant: avant,
      );
    }

    // (d) L'état ne peut pas être établi.
    if (r.action == ResultatReprise.actionIrrecuperable) {
      return VerdictAmorcage(
        etat: EtatAmorcage.bloque,
        motif: 'irrecuperable',
        bilan: bilan,
        suspenduAvant: avant,
        erreur: r.erreur,
      );
    }

    // (e) Un retour arrière annoncé mais NON réussi laisse un état mixte : les
    //     écritures de la restauration ont eu lieu et n'ont pas été défaites.
    final ann = r.annulation;
    if (r.action == ResultatReprise.actionAnnulee ||
        r.action == ResultatReprise.actionIncoherence) {
      final reussi = ann?.reussie ?? false;
      if (!reussi) {
        return VerdictAmorcage(
          etat: EtatAmorcage.bloque,
          motif: 'retour_arriere_echoue',
          bilan: bilan,
          suspenduAvant: avant,
          erreur: ann?.erreur ?? r.erreur,
        );
      }
      return VerdictAmorcage(
        etat: EtatAmorcage.recupere,
        motif: r.action == ResultatReprise.actionAnnulee
            ? 'retour_arriere_reussi'
            : 'incoherence_annulee',
        bilan: bilan,
        suspenduAvant: avant,
      );
    }

    // (f) Écritures complètes, contrôles rejoués et passés : l'état restauré
    //     est conservé et vérifié.
    if (r.action == ResultatReprise.actionControlesRejoues) {
      return VerdictAmorcage(
        etat: EtatAmorcage.recupere,
        motif: 'controles_rejoues',
        bilan: bilan,
        suspenduAvant: avant,
      );
    }

    // (g) Action inconnue : on ne suppose pas qu'elle est bénigne.
    return VerdictAmorcage(
      etat: EtatAmorcage.bloque,
      motif: 'action_non_reconnue',
      bilan: bilan,
      suspenduAvant: avant,
      erreur: r.action,
    );
  }

  /// Réinitialise l'état mémorisé. Réservé aux tests.
  @visibleForTesting
  void reinitialiserPourTest() {
    _dernier = null;
  }
}
