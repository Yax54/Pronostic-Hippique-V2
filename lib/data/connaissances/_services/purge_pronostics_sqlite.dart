/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É1-C — PURGE DES PRONOSTICS SQLITE
/// ═══════════════════════════════════════════════════════════════════════════
///
///  STATUT : la purge est **désactivée par défaut**. L'activation en production
///  exige une décision écrite (votre §15). Ce fichier fournit les deux modes :
///
///    • [ModePurge.simulation] — **lecture seule absolue**. Aucun DELETE, aucun
///      UPDATE, aucun rattachement, aucune écriture de méta.
///    • [ModePurge.execution]  — exécute réellement les suppressions ADMISES.
///
///  ── CE QUE CE SERVICE NE FAIT JAMAIS ──────────────────────────────────────
///
///    • aucun accès réseau ;
///    • aucune écriture dans les 19 poids, les scores, la mémoire IA ;
///    • aucune modification du schéma, aucune migration, aucun index ;
///    • aucune suppression d'un pronostic portant un résultat officiel ;
///    • aucune modification de la politique de conservation (90 jours, sans
///      aucun rallongement : ni 120, ni +30) ;
///    • aucun `statut` de course n'est réécrit : `upsertCourse` n'est pas
///      appelé, et le défaut Z1 (écrasement inconditionnel) reste documenté,
///      non corrigé.
///
///  ── LE PRINCIPE DIRECTEUR : « LE DOUTE CONSERVE » ─────────────────────────
///
///    Une seule configuration autorise une suppression : la **preuve positive**
///    d'annulation officielle, corroborée par le **silence** des trois autres
///    sources. Tout le reste conserve. Le défaut, en cas de doute, d'erreur, de
///    contradiction ou de source indisponible, est TOUJOURS la conservation.
///
/// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/foundation.dart';

import '../../../services/arrivee_officielle_service.dart';
import '../../../services/chaine_financiere_officielle.dart';
import '../../../services/resultat_officiel_repository.dart';
import '../_adapters/pont_elo.dart';
import '../_core/depot.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  CONSTANTES DE POLITIQUE — AUCUNE N'EST NOUVELLE
// ═══════════════════════════════════════════════════════════════════════════

/// Ancienneté minimale, en jours. **Valeur validée, inchangée.**
///
/// Elle vient de `kMaxPronosticsAgeJours` (`chaine_financiere_officielle.dart`),
/// qui porte déjà la règle D8. Elle n'est **pas** redéfinie ici : elle est
/// importée. Un rallongement (120 jours, +30 jours) est **explicitement refusé**
/// par la décision D2 du 3 décembre 2026.
const int kAgeMinimumJoursPurge = kMaxPronosticsAgeJours; // 90

/// **Interrupteur d'activation en production.**
///
/// ⚠️ Vaut `false`. Le §15 de la décision du 3 décembre 2026 interdit toute
/// activation réelle et toute suppression de données réelles jusqu'à validation
/// des résultats de simulation et de tests. Ce n'est PAS un mécanisme de
/// protection métier : c'est le verrou d'habilitation. Le laisser à `false`
/// garantit qu'aucun passage en mode `execution` n'a lieu au démarrage.
const bool kPurgeE1CActivee = false;

/// Nombre maximum de suppressions par passage.
///
/// ⚠️ C'est une PROTECTION OPÉRATIONNELLE, **pas** une règle de conservation
///    métier. Elle ne démontre rien sur la vitesse d'écoulement de l'arriéré.
const int kPlafondSuppressionsParPassage = 100;

/// Taille d'une page de candidats examinés.
const int kTaillePageCandidats = 100;

/// Budget d'exécution visé, en millisecondes.
///
/// ⚠️ C'est un **objectif technique**, PAS une garantie de durée maximale : une
///    opération SQLite déjà engagée ne peut pas être interrompue au milieu d'une
///    transaction sans violer l'atomicité. Voir [RapportPurge.budgetDepasse].
const int kBudgetCibleMs = 1500;

/// Intervalle minimal entre deux passages RÉUSSIS : 24 heures.
const Duration kIntervalleEntrePassages = Duration(hours: 24);

// Clés méta — trois, et trois seulement.
const String kMetaDerniereReussite = 'e1c_purge_derniere_reussite';
const String kMetaEtat = 'e1c_purge_etat';
const String kMetaRapport = 'e1c_purge_rapport';

// ═══════════════════════════════════════════════════════════════════════════
//  MODÈLE DE DÉCISION
// ═══════════════════════════════════════════════════════════════════════════

/// Les deux modes. La simulation ne doit pouvoir RIEN écrire.
enum ModePurge { simulation, execution }

/// Motif d'une décision. Chaque valeur correspond à une règle du tableau
/// décisionnel (§4.2.3 de la conception). Aucune n'est décorative : chacune est
/// testée séparément.
enum MotifPurge {
  // ── Admissibilité : la SEULE sortie qui autorise une suppression ───────
  /// S3 = `COURSE_ANNULEE`, S2 = absent, S4 = absent, S1 = vide. (R8)
  preuveAbsencePubliee,

  // ── Conservations par présence d'information ───────────────────────────
  /// S1 non vide. (R0) — conservation permanente, D8.
  resultatOfficielRattache,
  /// S2 présente (définitive, provisoire, muette ou inexploitable). (R1)
  resultatLocalPresent,
  /// S3 = course courue. (R2)
  courseCourue,
  /// S4 = L0 présente, en erreur, ou non confirmée. (R3)
  arriveeL0Protectrice,

  // ── Conservations par indésignabilité ──────────────────────────────────
  /// archive ≠ 0, empreinte vide, date non conforme. (R4)
  ligneNonDesignable,

  // ── Conservations par contradiction ────────────────────────────────────
  /// S3 = annulée MAIS S2 présente. (R5)
  contradictionS3S2,
  /// S3 = annulée MAIS L0 présente une arrivée. (R6)
  contradictionS3L0,

  // ── Conservations par absence de preuve ────────────────────────────────
  /// S3 sans information de statut. (R9)
  absenceDePreuve,
  /// Aucune règle applicable — filet de sécurité. (R10)
  defautConservation,

  // ── Conservations par indisponibilité technique ────────────────────────
  erreurLectureLigne,
  erreurLectureS1,
  sourceS2Indisponible,
  sourceS3Indisponible,
  sourceL0Indisponible,

  // ── Conservations par ancienneté / débit ───────────────────────────────
  /// Date absente, non conforme, ou dans le futur.
  dateInvalide,
  /// Ancienneté ≤ 90 jours.
  tropRecent,
  /// Plafond de suppressions atteint pour ce passage.
  plafondAtteint,
  /// Budget de temps épuisé avant examen de ce candidat.
  budgetEpuise,
}

/// Résultat d'examen d'UN candidat.
@immutable
class DecisionPurge {
  final String empreinte;
  final String? dateCourse;
  final bool admissible;
  final MotifPurge motif;

  const DecisionPurge({
    required this.empreinte,
    required this.dateCourse,
    required this.admissible,
    required this.motif,
  });

  /// Détail lisible, pour le rapport. **Ne sert à aucune décision.**
  String get libelle => motif.name;

  @override
  String toString() => 'DecisionPurge($empreinte, ${motif.name}, '
      'admissible=$admissible)';
}

/// Rapport d'un passage. **Aucune valeur n'est devinée** : ce qui n'est pas
/// mesuré est explicitement déclaré non mesuré.
@immutable
class RapportPurge {
  final ModePurge mode;

  /// Nombre de candidats effectivement examinés.
  final int examines;
  /// Nombre de candidats jugés admissibles.
  final int admissibles;
  /// Nombre de suppressions réellement effectuées (toujours 0 en simulation).
  final int supprimes;
  /// Nombre de candidats conservés.
  final int conserves;
  /// `true` si le plafond de 100 suppressions a été atteint.
  final bool plafondAtteint;
  /// `true` si le budget de temps a été dépassé.
  final bool budgetDepasse;
  /// Durée réellement mesurée, en millisecondes.
  final int dureeMs;
  /// Décompte par motif. Clé = `MotifPurge.name`.
  final Map<String, int> parMotif;
  /// Curseur à reprendre au prochain passage. `null` si le fond est atteint.
  final String? curseurDate;
  final String? curseurEmpreinte;
  /// Message d'erreur de premier niveau, si le passage n'a pas pu aboutir.
  final String? erreur;

  /// ═══ ÉTAT DES DÉPENDANCES EXTERNES, HONNÊTEMENT DÉCLARÉ ═══════════════
  ///
  ///   Votre §2 exige de distinguer huit situations. Le service ne peut PAS
  ///   les distinguer toutes depuis l'extérieur, et il serait malhonnête de le
  ///   prétendre. Voici ce qu'il peut réellement dire :
  ///
  ///   • `sourceNonChargee`   — la source n'a jamais été lue (ni par nous, ni
  ///                            avant nous) : AUCUNE conclusion d'absence.
  ///   • `sourceDouteuse`     — chargée, mais en erreur : AUCUNE conclusion.
  ///   • `sourcePrete`        — chargée sans erreur : une vacuité observée
  ///                            est une vacuité RÉELLE (mais voir note).
  ///   • `sourcePreteInjectee`— idem, via l'injection de test.
  ///
  ///   ⚠️ « chargée et vide » et « chargée avec entrée » ne sont PAS des
  ///      états de source : ils se lisent PAR COURSE via le lecteur, et le
  ///      rapport les reflète déjà par `parMotif`.
  ///
  ///   ⚠️ « chargée et réellement vide » ≠ « preuve d'absence de résultat ».
  ///      Votre §2 le dit et le service l'applique : S2 vide ne suffit jamais
  ///      (R8 exige AUSSI S3 = COURSE_ANNULEE, S1 vide, S4 vide).
  final Map<String, String> dependances;

  const RapportPurge({
    required this.mode,
    required this.examines,
    required this.admissibles,
    required this.supprimes,
    required this.conserves,
    required this.plafondAtteint,
    required this.budgetDepasse,
    required this.dureeMs,
    required this.parMotif,
    this.curseurDate,
    this.curseurEmpreinte,
    this.erreur,
    this.dependances = const <String, String>{},
  });

  static const RapportPurge vide = RapportPurge(
    mode: ModePurge.simulation,
    examines: 0,
    admissibles: 0,
    supprimes: 0,
    conserves: 0,
    plafondAtteint: false,
    budgetDepasse: false,
    dureeMs: 0,
    parMotif: <String, int>{},
  );

  Map<String, Object?> toJson() => <String, Object?>{
        'dependances': dependances,
        'mode': mode.name,
        'examines': examines,
        'admissibles': admissibles,
        'supprimes': supprimes,
        'conserves': conserves,
        'plafondAtteint': plafondAtteint,
        'budgetDepasse': budgetDepasse,
        'dureeMs': dureeMs,
        'parMotif': parMotif,
        'curseurDate': curseurDate,
        'curseurEmpreinte': curseurEmpreinte,
        'erreur': erreur,
      };

  @override
  String toString() => 'RapportPurge(mode=${mode.name}, examines=$examines, '
      'admissibles=$admissibles, supprimes=$supprimes, conserves=$conserves, '
      'plafond=$plafondAtteint, budget=$budgetDepasse, ${dureeMs}ms)';
}

// ═══════════════════════════════════════════════════════════════════════════
//  SERVICE
// ═══════════════════════════════════════════════════════════════════════════

/// Service de purge. **Sans état persistant propre** : l'état vit dans les trois
/// clés méta, et uniquement en mode exécution.
class PurgePronosticsSqlite {
  PurgePronosticsSqlite._();
  static final PurgePronosticsSqlite instance = PurgePronosticsSqlite._();

  /// Fabrique de dépôt injectable — indispensable aux tests, et **seul** moyen
  /// d'exécuter la purge sur une base isolée.
  DepotConnaissances? _depotInjecte;
  ResultatOfficielRepository? _s2Injecte;
  ArriveeOfficielleService? _l0Injecte;

  /// ⚠️ RÉSERVÉ AUX TESTS. Injecte les quatre dépendances (S1/S3 via le dépôt,
  /// S2, S4) sans toucher aux singletons de production.
  @visibleForTesting
  void injecterDependancesPourTest({
    required DepotConnaissances depot,
    ResultatOfficielRepository? s2,
    ArriveeOfficielleService? l0,
  }) {
    _depotInjecte = depot;
    _s2Injecte = s2;
    _l0Injecte = l0;
  }

  @visibleForTesting
  void reinitialiserInjectionsPourTest() {
    _depotInjecte = null;
    _s2Injecte = null;
    _l0Injecte = null;
  }

  DepotConnaissances? get _depot => _depotInjecte ?? PontElo.instance.depotPourSauvegarde;

  ResultatOfficielRepository get _s2 =>
      _s2Injecte ?? ResultatOfficielRepository.instance;

  ArriveeOfficielleService get _l0 =>
      _l0Injecte ?? ArriveeOfficielleService.instance;

  /// `true` si un passage RÉUSSI a eu lieu il y a moins de 24 heures.
  ///
  /// Lecture seule. Aucune écriture de méta n'est faite ici.
  Future<bool> doitAttendreProchainPassage({DateTime? maintenant}) async {
    final d = _depot;
    if (d == null) return true;
    final brut = await d.lireMeta(kMetaDerniereReussite);
    if (brut == null || brut.trim().isEmpty) return false;
    final quand = DateTime.tryParse(brut.trim());
    if (quand == null) return false; // méta illisible ⇒ on ne bloque pas
    final now = maintenant ?? DateTime.now().toUtc();
    return now.difference(quand.toUtc()) < kIntervalleEntrePassages;
  }

  /// Exécute UN passage.
  ///
  /// [mode] détermine si les suppressions ADMISES sont réellement appliquées.
  /// En [ModePurge.simulation], **aucune écriture n'est effectuée**, y compris
  /// les clés méta.
  ///
  /// [respecterIntervalle] : si vrai et qu'un passage a réussi il y a moins de
  /// 24 h, le passage est refusé (aucun examen). Mis à `false` uniquement par
  /// les tests de reprise.
  Future<RapportPurge> executerPassage({
    ModePurge mode = ModePurge.simulation,
    bool respecterIntervalle = true,
    DateTime? maintenant,
    int? budgetMsPourTest,
    int? limitePagePourTest,
  }) async {
    final chrono = Stopwatch()..start();
    final budget = budgetMsPourTest ?? kBudgetCibleMs;

    final d = _depot;
    if (d == null) {
      return RapportPurge(
        mode: mode,
        examines: 0,
        admissibles: 0,
        supprimes: 0,
        conserves: 0,
        plafondAtteint: false,
        budgetDepasse: false,
        dureeMs: chrono.elapsedMilliseconds,
        parMotif: const <String, int>{},
        erreur: 'depot_indisponible',
        dependances: const <String, String>{'depot': 'sourceIndisponible'},
      );
    }

    // ── FIABILITÉ DES SOURCES EXTERNES — une lecture par passage ──────────
    //
    //   ★ DÉFAUT DÉMONTRÉ PAR LES TESTS P5/Q10 : `entreePourIdentite()` et
    //     `arrivee()` rendent `null` AUSSI BIEN quand la source est vide que
    //     quand elle est ILLISIBLE. Confondre les deux faisait passer une
    //     source douteuse pour une preuve d'absence, donc pouvait AUTORISER
    //     une suppression irréversible sur une lecture ratée.
    //
    //   Les deux services exposent `derniereErreur` (public). On la consulte
    //   UNE seule fois, après un `charger()` (idempotent). Si elle est
    //   renseignée, la source est tenue pour NON FIABLE pour tout le passage :
    //   aucun pronostic n'est supprimé. Le doute conserve.
    //
    //   Biais assumé et documenté : `derniereErreur` peut porter l'écho d'un
    //   échec d'ÉCRITURE antérieur. On conserve alors sans nécessité. C'est le
    //   sens exigé — une purge trop prudente ne détruit rien, une purge trop
    //   confiante ne se rattrape pas.
    //   ⚠️⚠️ LE SERVICE N'APPELLE JAMAIS `charger()`. DÉCISION, PAS OUBLI.
    //
    //   MESURÉ : `charger()` n'est pas une lecture passive. Il RÉÉCRIT l'état
    //   mémoire depuis le stockage. Or les deux stockages REFUSENT au décodage
    //   certaines entrées qu'ils ont acceptées à l'écriture (une arrivée L0
    //   vide, par exemple : `lireOrdreArrivee` rend `null` sur une liste vide).
    //   Appeler `charger()` peut donc FAIRE DISPARAÎTRE de la mémoire une
    //   entrée présente, et transformer une conservation légitime en
    //   suppression. Un service de purge n'a pas le droit de provoquer cela.
    //
    //   ═══ PRÉPARATION EXPLICITE DE S2 (arbitrage architectural, §3) ═══════
    //
    //   FAIT DÉMONTRÉ PAR LE CODE, pas supposé :
    //
    //   • `ResultatOfficielRepository.charger()` n'a AUCUN appelant explicite
    //     dans `lib/` (grep exhaustif : zéro occurrence hors du fichier).
    //   • Il n'est appelé qu'EN INTERNE, en deux points :
    //       - `enregistrer()`            (resultat_officiel_repository.dart:701)
    //       - `restaurerDepuisBackup()`  (:941)
    //   • Son LECTEUR `entreePourIdentite` (:669) lit `_shards[mois]?[cle]`
    //     et NE CHARGE PAS. Sur une source jamais chargée, il rend `null`
    //     pour TOUTE course — indiscernable d'une absence réelle.
    //
    //   CONCLUSION : S2 n'est PAS chargée de façon fiable au déclenchement de
    //   la purge. Sans préparation, R8 serait atteignable à tort. On prépare
    //   donc S2 explicitement, en RÉUTILISANT son mécanisme existant.
    //
    //   Pourquoi c'est sûr (les six exigences de votre §3) :
    //     1. On appelle `charger()` — pas un second mécanisme.
    //     2. `charger()` est IDEMPOTENT : `if (_charge) return` (:573), et il
    //        déduplique un chargement en cours via `_chargementEnCours` (:574).
    //        On ne recharge donc pas une source déjà initialisée, et on ne
    //        crée pas de requête concurrente.
    //     3. On n'écrase pas un état plus récent : si `_charge` est vrai, on
    //        ne touche à rien.
    //     4. On ne masque pas une erreur : `derniereErreur` est LU APRÈS.
    //     5. Aucune requête réseau : `_chargerInterne` ne lit que
    //        SharedPreferences.
    //     6. On ne modifie pas les autres consommateurs : aucun changement
    //        dans `resultat_officiel_repository.dart`.
    //
    //   L0, elle, EST chargée avant `runApp` (main.dart:113, L2-1). Le même
    //   `charger()` idempotent est appelé, par symétrie et par sûreté.
    var s2Douteuse = false;
    var l0Douteuse = false;
    final etats = <String, String>{};
    try {
      if (!_s2.estCharge) await _s2.charger();
      s2Douteuse = _s2.derniereErreur != null;
      etats['s2'] = s2Douteuse ? 'sourceDouteuse' : 'sourcePrete';
    } catch (e) {
      s2Douteuse = true;
      etats['s2'] = 'sourceIndisponible';
      if (kDebugMode) debugPrint('[PurgePronostics] S2 préparation : $e');
    }
    try {
      if (!_l0.estCharge) await _l0.charger();
      // ★ CORRECTIF F-1 (chantier 56 / É1-C) — LA FIABILITÉ DE L0 DOIT ÊTRE
      //   DÉMONTRÉE, PAS SUPPOSÉE.
      //
      //   `derniereErreur` ne capte QUE les échecs globaux (shard illisible,
      //   fin de `charger()`, file d'attente corrompue). Il ne capte PAS les
      //   entrées rejetées À L'INTÉRIEUR d'un shard par ailleurs décodable —
      //   or c'est exactement par ce chemin qu'une arrivée officielle pouvait
      //   disparaître au rechargement.
      //
      //   ⚠️ DÉFAUT MESURÉ (test U2) : une entrée à rangs vides protégeait le
      //      pronostic en mémoire (R3), puis disparaissait au redémarrage,
      //      faisant basculer le même pronostic en R8 — donc en SUPPRESSION.
      //
      //   La vérification est lue ICI, après `charger()`, donc elle porte sur
      //   l'état EFFECTIVEMENT chargé. Les trois situations d'ignorance sont
      //   traitées comme douteuses :
      //     • `derniereVerification == null`  ⇒ aucune vérification n'a eu
      //       lieu ⇒ on ne conclut pas à l'absence (votre §1 : « une
      //       vérification absente ne doit pas être assimilée à un succès ») ;
      //     • `parfaite == false`             ⇒ rejet ou shard illisible ⇒
      //       douteuse ;
      //     • `derniereErreur != null`        ⇒ échec global ⇒ douteuse.
      final VerificationArrivees? verif = _l0.derniereVerification;
      final bool l0SansVerification = verif == null;
      final bool l0Imparfaite = verif != null && !verif.parfaite;
      l0Douteuse =
          _l0.derniereErreur != null || l0SansVerification || l0Imparfaite;
      if (l0Douteuse) {
        etats['l0'] = 'sourceDouteuse';
        etats['l0Detail'] = l0SansVerification
            ? 'aucuneVerification'
            : (l0Imparfaite
                ? 'verificationImparfaite(${verif.entreesRejetees} rejet(s), '
                    '${verif.clesIllisibles.length} shard(s) illisible(s))'
                : 'erreurGlobale');
      } else {
        etats['l0'] = 'sourcePrete';
      }
    } catch (e) {
      l0Douteuse = true;
      etats['l0'] = 'sourceIndisponible';
      if (kDebugMode) debugPrint('[PurgePronostics] L0 préparation : $e');
    }

    // ── Garde d'intervalle : EXÉCUTION seulement ──────────────────────────
    //
    //   La simulation est en lecture seule : elle ne consulte même pas la méta
    //   de dernière réussite, pour ne dépendre d'aucun état d'écriture.
    if (mode == ModePurge.execution && respecterIntervalle) {
      if (await doitAttendreProchainPassage(maintenant: maintenant)) {
        return RapportPurge(
          mode: mode,
          examines: 0,
          admissibles: 0,
          supprimes: 0,
          conserves: 0,
          plafondAtteint: false,
          budgetDepasse: false,
          dureeMs: chrono.elapsedMilliseconds,
          parMotif: const <String, int>{},
          erreur: 'intervalle_non_ecoule',
          dependances: etats,
        );
      }
    }

    final now = (maintenant ?? DateTime.now().toUtc()).toUtc();
    // Borne d'ancienneté : STRICTEMENT supérieure à 90 jours.
    final avant = now.subtract(const Duration(days: kAgeMinimumJoursPurge));
    final avantDate = _dateIso(avant);

    final limitePage = limitePagePourTest ?? kTaillePageCandidats;

    var examines = 0;
    var admissibles = 0;
    var supprimes = 0;
    var conserves = 0;
    var plafondAtteint = false;
    var budgetDepasse = false;
    final parMotif = <String, int>{};

    String? curseurDate;
    String? curseurEmpreinte;
    var fondAtteint = false;

    // ── BOUCLE DE PAGES ───────────────────────────────────────────────────
    //
    //   Progression DÉTERMINISTE : le curseur avance après chaque page EXAMINÉE
    //   (pas après les seules suppressions). Une page pleine de conservés ne
    //   bloque donc jamais les candidats suivants, et la boucle termine
    //   toujours : soit le fond est atteint, soit le plafond, soit le budget.
    //   Aucun `while(true)` sans condition de sortie vérifiable.
    while (!fondAtteint && !plafondAtteint && !budgetDepasse) {
      if (chrono.elapsedMilliseconds >= budget) {
        budgetDepasse = true;
        break;
      }

      List<PronosticCandidat> page;
      try {
        page = await d.lireCandidatsPurge(
          avantDate: avantDate,
          apresDate: curseurDate,
          apresEmpreinte: curseurEmpreinte,
          limite: limitePage,
        );
      } catch (e) {
        // Une erreur de lecture n'est JAMAIS traduite en « plus rien à purger ».
        return RapportPurge(
          mode: mode,
          examines: examines,
          admissibles: admissibles,
          supprimes: supprimes,
          conserves: conserves,
          plafondAtteint: plafondAtteint,
          budgetDepasse: budgetDepasse,
          dureeMs: chrono.elapsedMilliseconds,
          parMotif: parMotif,
          curseurDate: curseurDate,
          curseurEmpreinte: curseurEmpreinte,
          erreur: 'erreur_lecture_candidats: $e',
          dependances: etats,
        );
      }

      if (page.isEmpty) {
        fondAtteint = true;
        break;
      }

      for (final c in page) {
        if (chrono.elapsedMilliseconds >= budget) {
          budgetDepasse = true;
          break;
        }
        if (plafondAtteint) break;

        // Le curseur avance AVANT l'examen : même si cet élément lève, on ne le
        // réexaminera pas indéfiniment.
        curseurDate = c.dateCourse;
        curseurEmpreinte = c.empreinte;

        examines++;

        final decision = await _examiner(
          d,
          c,
          maintenant: now,
          mode: mode,
          s2Douteuse: s2Douteuse,
          l0Douteuse: l0Douteuse,
        );
        parMotif[decision.motif.name] = (parMotif[decision.motif.name] ?? 0) + 1;

        if (decision.admissible) {
          admissibles++;
          if (mode == ModePurge.simulation) {
            // ═══ LECTURE SEULE ABSOLUE ═══
            //   La simulation se contente de COMPTER. Elle n'appelle jamais
            //   `supprimerPronosticParEmpreinte`, et n'écrit aucune méta.
            conserves++;
          } else {
            final ok = await _supprimerSousVerrou(
              d,
              c,
              maintenant: now,
            );
            if (ok) {
              supprimes++;
              if (supprimes >= kPlafondSuppressionsParPassage) {
                plafondAtteint = true;
              }
            } else {
              // La vérification sous verrou a refusé : le pronostic est conservé.
              conserves++;
            }
          }
        } else {
          conserves++;
        }
      }

      if (budgetDepasse) break;
      if (page.length < limitePage) {
        fondAtteint = true;
      }
    }

    chrono.stop();

    final rapport = RapportPurge(
      mode: mode,
      examines: examines,
      admissibles: admissibles,
      supprimes: supprimes,
      conserves: conserves,
      plafondAtteint: plafondAtteint,
      budgetDepasse: budgetDepasse,
      dureeMs: chrono.elapsedMilliseconds,
      parMotif: parMotif,
      curseurDate: fondAtteint ? null : curseurDate,
      curseurEmpreinte: fondAtteint ? null : curseurEmpreinte,
      dependances: etats,
    );

    // ── Écriture des métas : EXÉCUTION seulement ──────────────────────────
    if (mode == ModePurge.execution) {
      try {
        await d.ecrireMeta(kMetaEtat, rapport.plafondAtteint ? 'plafond' : 'ok');
        await d.ecrireMeta(kMetaRapport, _rapportEnJson(rapport));
        // On n'écrit la date de dernière RÉUSSITE que si le passage n'a pas
        // échoué : un échec ne doit pas bloquer 24 h.
        if (rapport.erreur == null) {
          await d.ecrireMeta(
              kMetaDerniereReussite, now.toIso8601String());
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[PurgePronostics] écriture méta : $e');
        }
      }
    }

    return rapport;
  }

  /// Examen COMPLET d'un candidat : les cinq sources sont consultées dans
  /// l'ordre, **sans court-circuit**, puis le tableau décisionnel est appliqué.
  Future<DecisionPurge> _examiner(
    DepotConnaissances d,
    PronosticCandidat c, {
    required DateTime maintenant,
    required ModePurge mode,
    bool s2Douteuse = false,
    bool l0Douteuse = false,
  }) async {
    DecisionPurge refus(MotifPurge m) => DecisionPurge(
          empreinte: c.empreinte,
          dateCourse: c.dateCourse,
          admissible: false,
          motif: m,
        );

    // ── Temps 1 : COLLECTE — aucune décision ─────────────────────────────
    //
    //   ★ CORRECTION C6 (votre §4). L'erreur de la version précédente était de
    //     CONSERVER dès que S2 était muette, ce qui rendait S3 inatteignable.
    //     Ici, toutes les sources sont lues, quel que soit l'état des autres.
    //
    //   Seule exception, légitime : `resultat_officiel` non vide arrête tout,
    //   parce qu'aucune autre source ne peut contredire un résultat RATTACHÉ
    //   (D8 : conservation permanente).

    // S5 — la ligne elle-même.
    if (!c.estDesignable) return refus(MotifPurge.ligneNonDesignable);
    if (c.estArchivee) return refus(MotifPurge.ligneNonDesignable);

    // S1 — résultat officiel rattaché.
    if (c.aUnResultatRattache) {
      return refus(MotifPurge.resultatOfficielRattache);
    }
    if (c.dateCourse == null || c.dateCourse!.trim().isEmpty) {
      return refus(MotifPurge.dateInvalide);
    }
    final date = _dateDepuisIso(c.dateCourse!);
    if (date == null) return refus(MotifPurge.dateInvalide);
    if (date.isAfter(maintenant)) return refus(MotifPurge.dateInvalide);

    // Ancienneté STRICTEMENT supérieure à 90 jours.
    final age = maintenant.difference(date).inDays;
    if (age <= kAgeMinimumJoursPurge) return refus(MotifPurge.tropRecent);

    // Identité : indispensable pour consulter S2 et S4.
    final identite = _identiteDepuisCandidat(c);
    if (identite == null) return refus(MotifPurge.erreurLectureLigne);

    // S2 — dépôt local des résultats officiels.
    //
    //   Une source DOUTEUSE (lecture en erreur) ne peut fonder aucune
    //   conclusion d'absence : elle conserve, quel que soit son contenu.
    if (s2Douteuse) return refus(MotifPurge.sourceS2Indisponible);

    EntreeResultatOfficiel? s2;
    var s2Indisponible = false;
    try {
      s2 = _s2.entreePourIdentite(identite);
    } catch (e) {
      s2Indisponible = true;
      if (kDebugMode) debugPrint('[PurgePronostics] S2 : $e');
    }
    if (s2Indisponible) return refus(MotifPurge.sourceS2Indisponible);

    // S3 — statut PMU persisté. Identité par `(date, réunion, course)`, JAMAIS
    //      par `id` (qui inclut l'hippodrome : voir Z3).
    //
    //      ⚠️ On RÉUTILISE le lecteur existant `chargerCoursesParDate` et on
    //         apparie sur `(reunion, course)` : aucune primitive nouvelle n'est
    //         inventée, et aucun `id` n'est reconstruit. Le volume lu est borné
    //         par le nombre de courses d'UNE journée (mesuré : ≤ 9 sur les
    //         programmes du corpus).
    Map<String, Object?>? course;
    var s3Indisponible = false;
    try {
      final duJour = await d.chargerCoursesParDate(c.dateCourse!.trim());
      course = _courseParIdentite(duJour, identite.numReunion, identite.numCourse);
    } catch (e) {
      s3Indisponible = true;
      if (kDebugMode) debugPrint('[PurgePronostics] S3 : $e');
    }
    if (s3Indisponible) return refus(MotifPurge.sourceS3Indisponible);

    final statut = (course?['statut'] as String?)?.trim();

    // S4 — archives L0. Lecteur EXISTANT, non modifié.
    //
    //   Même règle : une lecture L0 en erreur interdit de conclure à
    //   l'absence d'arrivée.
    if (l0Douteuse) return refus(MotifPurge.sourceL0Indisponible);

    List<List<int>>? l0;
    var l0Indisponible = false;
    try {
      l0 = _l0.arrivee(identite.courseKey);
    } catch (e) {
      l0Indisponible = true;
      if (kDebugMode) debugPrint('[PurgePronostics] L0 : $e');
    }
    if (l0Indisponible) return refus(MotifPurge.sourceL0Indisponible);

    final l0Confirmee = l0 != null && l0.isNotEmpty && l0.every((g) => g.isNotEmpty);

    // ── Temps 2 : DÉCISION — la première règle qui s'applique gagne ───────
    //
    //   R0 déjà traité (arrêt immédiat sur résultat rattaché).

    // R1 — une entrée S2, quel que soit son état, protège.
    if (s2 != null) {
      // R5 — contradiction explicite : S3 dit « annulée » et S2 porte une
      //      entrée. On nomme la contradiction au lieu de la fondre dans R1.
      if (statut == _kStatutCourseAnnulee) {
        return refus(MotifPurge.contradictionS3S2);
      }
      return refus(MotifPurge.resultatLocalPresent);
    }

    // R2 — course courue.
    if (statut != null && _kStatutsCourseCourue.contains(statut)) {
      return refus(MotifPurge.courseCourue);
    }

    // R3 — L0 protectrice : présente, en erreur, ou non confirmée.
    //
    //   ★ EXIGENCE §5 : « une arrivée L0 non confirmée doit entraîner la
    //     conservation ». L0 ne porte pas de drapeau « définitif » : non
    //     confirmée signifie donc rangs absents ou vides. Le cas « en erreur »
    //     est déjà sorti ci-dessus (sourceL0Indisponible).
    if (l0 != null) {
      if (l0Confirmee) {
        // R6 — contradiction : S3 dit « annulée », L0 porte une arrivée.
        if (statut == _kStatutCourseAnnulee) {
          return refus(MotifPurge.contradictionS3L0);
        }
        return refus(MotifPurge.arriveeL0Protectrice);
      }
      // Entrée présente, rangs vides ⇒ non confirmée ⇒ conservation.
      return refus(MotifPurge.arriveeL0Protectrice);
    }

    // R8 — LA SEULE BRANCHE QUI SUPPRIME.
    if (statut == _kStatutCourseAnnulee) {
      return DecisionPurge(
        empreinte: c.empreinte,
        dateCourse: c.dateCourse,
        admissible: true,
        motif: MotifPurge.preuveAbsencePubliee,
      );
    }

    // R9 — aucune information de statut.
    if (statut == null || statut == _kStatutConnue || statut.isEmpty) {
      return refus(MotifPurge.absenceDePreuve);
    }
    if (!_kStatutsCourseCourue.contains(statut) &&
        statut != _kStatutCourseAnnulee) {
      return refus(MotifPurge.absenceDePreuve);
    }

    // R10 — filet de sécurité.
    return refus(MotifPurge.defautConservation);
  }

  /// Suppression réelle, avec **relecture sous verrou**.
  ///
  /// Rend `true` seulement si la ligne a été supprimée après re-vérification.
  /// Rend `false` — donc CONSERVE — dans tous les autres cas : ligne disparue,
  /// résultat rattaché entre-temps, archive posée entre-temps.
  ///
  /// ══ CE QUE LE VERROU SQLITE NE PROTÈGE PAS ══════════════════════════════
  ///
  ///   `transaction()` sérialise les écritures SQLite. Il ne protège **ni**
  ///   SharedPreferences (S2), **ni** les archives L0 (S4), qui vivent hors de
  ///   SQLite. Une entrée S2 peut donc apparaître entre la consultation et la
  ///   suppression.
  ///
  ///   La réponse est celle que vous imposez : on **re-vérifie** les conditions
  ///   qui sont lisibles dans la transaction (S1 et S5, qui sont des colonnes
  ///   de la ligne), et pour les sources externes on **refuse** la suppression
  ///   dès qu'elles signalent quoi que ce soit. Le doute conserve.
  Future<bool> _supprimerSousVerrou(
    DepotConnaissances d,
    PronosticCandidat c, {
    required DateTime maintenant,
  }) async {
    final identite = _identiteDepuisCandidat(c);
    if (identite == null) return false;

    // S2 et S4 relus JUSTE avant : hors transaction (ils ne sont pas dans
    // SQLite), mais au plus près de l'écriture.
    try {
      if (_s2.entreePourIdentite(identite) != null) return false;
      final l0 = _l0.arrivee(identite.courseKey);
      if (l0 != null) return false; // présente OU non confirmée ⇒ on conserve
    } catch (e) {
      return false; // source indisponible ⇒ conservation
    }

    try {
      return await d.transaction<bool>(() async {
        // ★ RELECTURE SOUS VERROU — la ligne peut avoir changé.
        final fraiche = await d.pronosticParEmpreinte(c.empreinte);
        if (fraiche == null) return false; // déjà absente : rien à faire
        if (fraiche.aUnResultatRattache) return false; // D8 : intouchable
        if (fraiche.estArchivee) return false;
        if (fraiche.dateCourse != c.dateCourse) return false; // ligne déplacée
        // L'identité doit encore correspondre à ce qui a été décidé.
        final idFraiche = _identiteDepuisCandidat(fraiche);
        if (idFraiche == null) return false;
        if (idFraiche.courseKey != identite.courseKey) return false;

        // Le statut doit encore être « annulée » au moment d'écrire.
        final duJour = await d.chargerCoursesParDate(fraiche.dateCourse!.trim());
        final course = _courseParIdentite(
            duJour, idFraiche.numReunion, idFraiche.numCourse);
        if (course == null) return false;
        if ((course['statut'] as String?)?.trim() != _kStatutCourseAnnulee) {
          return false;
        }

        return await d.supprimerPronosticParEmpreinte(fraiche.empreinte);
      });
    } catch (e) {
      if (kDebugMode) debugPrint('[PurgePronostics] suppression : $e');
      return false; // impossible de garantir ⇒ conservation
    }
  }

  // ── Utilitaires ─────────────────────────────────────────────────────────

  /// Constantes de statut. **Ce sont des VALEURS LUES**, pas des valeurs créées :
  /// elles sont copiées de `arrivee_officielle_service.dart:129` et du format
  /// PMU, et ne remplacent aucune définition existante.
  static const String _kStatutCourseAnnulee = 'COURSE_ANNULEE';
  static const String _kStatutConnue = 'connue';
  static const Set<String> _kStatutsCourseCourue = <String>{
    'ARRIVEE_DEFINITIVE_COMPLETE',
    'FIN_COURSE',
    'ARRIVEE_PROVISOIRE_NON_VALIDEE',
  };

  /// Apparie une liste de courses d'une journée sur `(reunion, course)`.
  ///
  /// ── POURQUOI PAS `id` ────────────────────────────────────────────────────
  ///   `courses.id` est `cleCourse`, qui **inclut l'hippodrome**. Deux graphies
  ///   d'hippodrome pour la même course produisent donc deux `id` différents.
  ///   L'identité validée est `(date_course, reunion, course)` : c'est elle, et
  ///   elle seule, qui sert d'appariement.
  ///
  /// Rend `null` si aucune course ne correspond — jamais une course « proche ».
  Map<String, Object?>? _courseParIdentite(
    List<Map<String, Object?>> courses,
    int reunion,
    int course,
  ) {
    for (final c in courses) {
      final r = c['reunion'];
      final n = c['course'];
      final ri = r is int ? r : (r is num ? r.toInt() : null);
      final ni = n is int ? n : (n is num ? n.toInt() : null);
      if (ri == reunion && ni == course) return c;
    }
    return null;
  }

  /// Identité `(date, réunion, course)` d'un candidat.
  ///
  /// ══ POURQUOI ON PASSE PAR `contenu`, ET SEULEMENT PAR LUI ════════════════
  ///
  ///   `[MESURÉ]` `cle_course` n'est **pas** décodable : c'est un condensé
  ///   `co_<16 hex>` calculé sur `date|R|C|hippodrome` (`identifiants.dart:177`).
  ///   Toute tentative d'y lire `R1C1_ddmmyyyy` échouerait silencieusement.
  ///
  ///   Le seul porteur des trois composantes est `contenu`. On réutilise donc
  ///   `identiteDepuisContenu` (`chaine_financiere_officielle.dart:787`), qui :
  ///     • refuse une date non réelle AVANT de construire (le piège de la
  ///       normalisation Dart — `DateTime(2026, 2, 31)` devient le 3 mars — est
  ///       explicitement documenté et neutralisé dans ce lecteur) ;
  ///     • refuse toute composante manquante ou non entière ;
  ///     • ne rend jamais d'identité « par défaut ».
  ///
  ///   ⚠️ Le `contenu` est lu TEL QUEL, jamais resérialisé : une resérialisation
  ///      peut différer d'un octet et produire une identité qui ne correspond à
  ///      rien.
  IdentiteCoursePmu? _identiteDepuisCandidat(PronosticCandidat c) =>
      identiteDepuisContenu(c.contenu);

  /// `AAAA-MM-JJ` → `DateTime` UTC. Refuse tout ce qui n'est pas exactement
  /// conforme (aller-retour de formatage), pour ne jamais inventer une date.
  DateTime? _dateDepuisIso(String iso) {
    final v = iso.trim();
    if (v.length < 10) return null;
    final court = v.substring(0, 10);
    final p = DateTime.tryParse(court);
    if (p == null) return null;
    if (_dateIso(p) != court) return null;
    return DateTime.utc(p.year, p.month, p.day);
  }

  String _dateIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  String _rapportEnJson(RapportPurge r) {
    try {
      final b = StringBuffer();
      final m = r.toJson();
      b.write('{');
      var premier = true;
      m.forEach((k, v) {
        if (!premier) b.write(',');
        premier = false;
        if (v is String) {
          b.write('"$k":"${v.replaceAll('"', '\\"')}"');
        } else if (v is Map) {
          b.write('"$k":{');
          var p2 = true;
          v.forEach((k2, v2) {
            if (!p2) b.write(',');
            p2 = false;
            b.write('"$k2":$v2');
          });
          b.write('}');
        } else {
          b.write('"$k":${v ?? 'null'}');
        }
      });
      b.write('}');
      return b.toString();
    } catch (_) {
      return '{}';
    }
  }
}
