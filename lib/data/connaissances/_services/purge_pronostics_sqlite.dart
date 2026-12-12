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

import 'dart:convert';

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

// Clés méta.
//
// ⚠️ CINQ, et non plus trois. Les deux ajouts sont le correctif F-2 :
//    `kMetaCurseur` (point de reprise) et `kMetaSupprimesFenetre` (registre de
//    la fenêtre glissante). Elles vivent dans la table `meta` EXISTANTE :
//    aucune table nouvelle, aucune migration, schéma v4 inchangé.
const String kMetaDerniereReussite = 'e1c_purge_derniere_reussite';
const String kMetaEtat = 'e1c_purge_etat';
const String kMetaRapport = 'e1c_purge_rapport';

/// ★ F-2 — point de reprise persistant. Format : `{"d":"<date>","e":"<empreinte>"}`.
///
///   ⚠️ CE N'EST PAS LE MÊME OBJET QUE LE CURSEUR DU RAPPORT. Le curseur du
///      rapport décrit une pagination INTERNE à un passage ; celui-ci est
///      RELU au passage suivant pour reprendre. Les deux portent la même
///      valeur au moment de l'écriture, mais seule la méta fait autorité.
const String kMetaCurseur = 'e1c_purge_curseur';

/// ★ F-2 — registre des suppressions VALIDÉES de la fenêtre glissante.
///
///   Format compact et borné : `{"v":1,"h":[<ms>,<ms>,...]}` — au plus
///   [kPlafondSuppressionsParPassage] horodatages, donc 100 au maximum.
///   Aucun horodatage n'est conservé au-delà de [kFenetrePlafondSuppressions].
const String kMetaSupprimesFenetre = 'e1c_purge_supprimes_fenetre';

/// ★ L-F2-a — PREUVE DE VIE du registre : horodatage (ms epoch UTC) de la
/// DERNIÈRE suppression VALIDÉE, écrite **dans la même transaction** que la
/// comptabilisation du registre.
///
/// ══ POURQUOI CETTE MÉTA EXISTE ═════════════════════════════════════════════
///
///   Le registre, à lui seul, ne permet PAS de distinguer trois situations
///   pourtant opposées :
///
///   1. **Première utilisation** — aucun registre n'a jamais été écrit. Le
///      quota doit être plein : c'est le fonctionnement normal du service.
///   2. **Expiration légitime** — le registre a été vidé parce que toutes ses
///      entrées sont sorties de la fenêtre. Le quota doit être plein : c'est
///      la reconstitution normale par expiration.
///   3. **Disparition accidentelle** — le registre a été perdu après usage
///      (remise à zéro partielle, restauration incomplète, écriture tiers…).
///      Le quota ne doit PAS être rendu : c'est le défaut L-F2-a.
///
///   Le marqueur tranche entre ces trois cas SANS ambiguïté dans les cas
///   détectables :
///
///   | Registre | Marqueur | Écart marqueur → maintenant | Verdict           |
///   |----------|----------|------------------------------|-------------------|
///   | vide     | absent   | —                            | première util.    |
///   | vide     | présent  | **< 24 h**                   | **DISPARITION**   |
///   | vide     | présent  | **≥ 24 h**                   | expiration légit. |
///   | non vide | absent   | —                            | **incohérence**   |
///   | non vide | présent  | —                            | normal            |
///
///   La logique : si le marqueur date de MOINS de 24 h, la suppression qu'il
///   atteste est **encore dans la fenêtre**. Le registre devrait donc contenir
///   au moins cette entrée. Le trouver vide est une **contradiction démontrable**.
///   Si le marqueur date de 24 h ou plus, sa suppression est sortie de la
///   fenêtre : un registre vide est alors **cohérent** avec l'expiration.
///
///   ⚠️ LIMITE RÉSIDUELLE ASSUMÉE (documentée, non masquée) : si le registre
///      ET ce marqueur disparaissent **simultanément**, l'état est
///      indiscernable d'une première utilisation. Aucun mécanisme existant
///      (meta, journal_operations, bilans) ne permet de le détecter sans
///      créer une table ni une migration — les deux sont interdites. Cette
///      limite est déclarée, pas dissimulée.
const String kMetaDerniereSuppression = 'e1c_purge_derniere_suppression';

/// ★ F-2 — largeur de la fenêtre glissante du plafond cumulé.
///
///   ⚠️ Ne pas confondre avec [kIntervalleEntrePassages] : la première borne le
///      NOMBRE DE SUPPRESSIONS sur une période glissante, la seconde borne la
///      FRÉQUENCE des passages. Deux responsabilités distinctes.
const Duration kFenetrePlafondSuppressions = Duration(hours: 24);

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

  /// La date de la colonne et la date portée par le contenu désignent deux
  /// journées différentes : aucune preuve ne peut être attribuée (E10-12).
  dateContradictoire,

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

  /// ★ F-2 — nombre de suppressions déjà VALIDÉES dans la fenêtre glissante au
  /// moment où ce passage a commencé (avant ses propres suppressions).
  final int suppressionsDansFenetreAvant;

  /// ★ F-2 — quota réellement disponible au début du passage, après application
  /// du plafond cumulé. Peut être `0` alors que le plafond par passage ne
  /// serait pas atteint.
  final int quotaDisponible;

  /// ★ F-2 — `true` si le passage a été BORNÉ par le plafond cumulé de la
  /// fenêtre (et non par le plafond de 100 par passage).
  final bool plafondFenetreAtteint;

  /// ★ F-2 — `true` si la méta du registre existe mais est illisible. Aucune
  /// suppression n'est alors possible.
  final bool registreCorrompu;

  /// ★ L-F2-b — `true` si un horodatage postérieur à l'instant de référence a
  /// été observé dans le registre persistant.
  ///
  /// ⚠️ INDICATEUR SEUL. Il ne reflète pas une décision : les horodatages
  ///    futurs sont COMPTÉS dans la fenêtre, donc ils ne rendent aucun quota.
  ///    Ce champ existe pour rendre l'incohérence temporelle visible dans le
  ///    rapport, pas pour la traiter.
  final bool horodatageFuturObserve;

  /// ★ F-2 — `true` si un autre passage est en cours et que celui-ci a été
  /// refusé (protection contre les déclenchements concurrents).
  final bool dejaEnCours;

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
    this.suppressionsDansFenetreAvant = 0,
    this.quotaDisponible = kPlafondSuppressionsParPassage,
    this.plafondFenetreAtteint = false,
    this.registreCorrompu = false,
    this.horodatageFuturObserve = false,
    this.dejaEnCours = false,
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
        'suppressionsDansFenetreAvant': suppressionsDansFenetreAvant,
        'quotaDisponible': quotaDisponible,
        'plafondFenetreAtteint': plafondFenetreAtteint,
        'horodatageFuturObserve': horodatageFuturObserve,
      };

  @override
  String toString() => 'RapportPurge(mode=${mode.name}, examines=$examines, '
      'admissibles=$admissibles, supprimes=$supprimes, conserves=$conserves, '
      'plafond=$plafondAtteint, budget=$budgetDepasse, ${dureeMs}ms)';
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★ F-2 — REGISTRE DE LA FENÊTRE GLISSANTE DES SUPPRESSIONS
// ═══════════════════════════════════════════════════════════════════════════

/// État du registre des suppressions validées sur [kFenetrePlafondSuppressions].
///
/// ══ POURQUOI PAS UN COMPTEUR + UNE DATE DE REMISE À ZÉRO ════════════════════
///
///   Un couple `(compteur, dateDeRemiseAZero)` ne décrit PAS une fenêtre
///   glissante : il décrit une fenêtre FIXE. Avec 40 suppressions à T puis 40 à
///   T+23 h, le compteur vaut 80 et la remise à zéro n'a pas eu lieu ; mais 40
///   suppressions à T+23 h 59 puis 40 à T+24 h 01 repartent de zéro alors que
///   80 suppressions ont eu lieu en 3 minutes d'écart réel. Ce n'est pas un
///   plafond sur 24 heures, c'est un plafond sur des tranches.
///
///   On conserve donc les HORODATAGES des suppressions validées. La fenêtre est
///   alors exacte par construction : on ne compte que ce qui est réellement
///   dans `[maintenant - 24 h, maintenant]`.
///
/// ══ BORNAGE ═════════════════════════════════════════════════════════════════
///
///   Le registre ne peut jamais dépasser [kPlafondSuppressionsParPassage]
///   entrées (100), puisque c'est aussi le plafond cumulé. Une structure
///   bornée, compacte (un entier de millisecondes par suppression) et
///   vérifiable.
class RegistreFenetre {
  /// Horodatages (ms epoch UTC) des suppressions VALIDÉES, du plus ancien au
  /// plus récent. Tronqué à la fenêtre à la lecture.
  final List<int> horodatages;

  /// `true` si la méta existe mais n'a PAS pu être décodée.
  ///
  /// ⚠️ Un registre illisible n'autorise AUCUNE suppression : il est traité
  ///    comme « quota épuisé ». C'est le sens exigé — « en cas d'état douteux,
  ///    privilégier la conservation ». Un compteur corrompu ne doit JAMAIS
  ///    rendre automatiquement un quota de 100.
  final bool corrompu;

  const RegistreFenetre._(this.horodatages) : corrompu = false;

  /// Constructeur explicite, réservé aux tests.
  ///
  /// Il permet de POSER un registre connu (horodatages choisis) pour vérifier
  /// l'expiration et la frontière des 24 h avec une horloge contrôlée, sans
  /// dépendre du rythme réel des suppressions. Le constructeur privé `_` reste
  /// celui utilisé par la production.
  @visibleForTesting
  const RegistreFenetre.pourTest(this.horodatages) : corrompu = false;

  const RegistreFenetre.vide() : horodatages = const <int>[], corrompu = false;

  const RegistreFenetre.corrompu() : horodatages = const <int>[], corrompu = true;

  /// ★ L-F2-b — `true` si au moins un horodatage est POSTÉRIEUR à l'instant
  /// de référence.
  ///
  /// Un horodatage futur n'a qu'une origine concevable : recul de l'horloge
  /// après une suppression réelle. Il signale une incohérence temporelle
  /// détectable.
  ///
  /// ⚠️ Ce booléen est une OBSERVATION, pas une sanction : voir
  ///    [dansLaFenetre], qui COMPTE les horodatages futurs au lieu de les
  ///    ignorer. Observer ne suffit pas, il faut que le calcul de quota
  ///    lui-même ne les abandonne pas.
  bool aDesHorodatagesFuturs(DateTime maintenant) {
    for (final int t in horodatages) {
      if (t > maintenant.millisecondsSinceEpoch) return true;
    }
    return false;
  }

  /// Ne garde que ce qui est dans la fenêtre `]maintenant - 24 h, +∞[`.
  ///
  /// ══ L-F2-b — PAS DE BORNE HAUTE ═════════════════════════════════════════
  ///
  ///   La borne basse reste EXCLUSIVE : une suppression à exactement
  ///   `maintenant - 24 h` est sortie de la fenêtre (frontière testée à la
  ///   milliseconde près, test `B2`).
  ///
  ///   ⚠️ DÉFAUT CORRIGÉ : la borne haute était INCLUSIVE (`t <= maintenant`).
  ///      Un recul d'horloge de 2 h plaçait alors les suppressions réellement
  ///      effectuées dans le « futur », donc hors fenêtre : 100 suppressions
  ///      devenaient 0 et un quota plein était rendu artificiellement
  ///      (constat `[B4-MESURE]`, désormais corrigé par les tests `B4`/`B4b`).
  ///
  ///   Un horodatage postérieur à `maintenant` ne peut avoir qu'une origine :
  ///   une suppression réelle, horodatée, puis une horloge revenue en arrière.
  ///   Il est donc COMPTÉ. Compter ne détruit rien et ne rend aucun quota :
  ///   c'est le comportement conservatoire minimal.
  ///
  ///   Conséquence maîtrisée : après un recul d'horloge, les suppressions
  ///   restent comptabilisées et expirent normalement au terme de leur propre
  ///   fenêtre de 24 h, mesurée depuis LEUR horodatage — pas depuis l'horloge
  ///   courante, qui n'est pas fiable. L'historique de consommation n'est donc
  ///   jamais perdu (exigence du §2 du mandat).
  List<int> dansLaFenetre(DateTime maintenant) {
    final int borneBasse = maintenant.millisecondsSinceEpoch -
        kFenetrePlafondSuppressions.inMilliseconds;
    final List<int> out = <int>[];
    for (final int t in horodatages) {
      if (t > borneBasse) out.add(t);
    }
    return out;
  }

  /// Quota encore disponible pour un passage. Jamais négatif.
  int quotaDisponible(DateTime maintenant) {
    if (corrompu) return 0;
    final int utilise = dansLaFenetre(maintenant).length;
    final int reste = kPlafondSuppressionsParPassage - utilise;
    return reste < 0 ? 0 : reste;
  }

  /// ★ L-F2-a — CONFRONTATION DU REGISTRE À SA PREUVE DE VIE.
  ///
  /// Rend le registre EFFECTIF, c'est-à-dire celui qui doit servir au calcul
  /// de quota. Trois issues :
  ///
  /// - le registre est rendu **tel quel** quand les deux preuves concordent ;
  /// - il est rendu `vide()` quand l'absence est **légitime** (première
  ///   utilisation, ou expiration réelle attestée par un marqueur ancien) ;
  /// - il est rendu `corrompu()` quand la confrontation révèle une
  ///   **contradiction démontrable** — auquel cas [quotaDisponible] rend `0`
  ///   et la conservation s'applique.
  ///
  /// ⚠️ On ne « répare » jamais : on ne réinvente ni un registre ni un quota.
  static RegistreFenetre confronter(
    RegistreFenetre registre,
    int? derniereSuppressionMs,
    DateTime maintenant,
  ) {
    if (registre.corrompu) return const RegistreFenetre.corrompu();

    final bool marqueurPresent = derniereSuppressionMs != null;
    final bool registreVide = registre.horodatages.isEmpty;

    // ── Cas 1 : registre NON VIDE, marqueur ABSENT ────────────────────────
    //    Contradiction : des suppressions sont comptabilisées, mais aucune
    //    preuve de vie ne les accompagne. Le marqueur est écrit dans la MÊME
    //    transaction que le registre : son absence alors que le registre
    //    existe prouve qu'un des deux a été altéré.
    //
    //    ⚠️ Conséquence assumée : les entrées finiront par expirer, l'élagage
    //       de fin de passage les retirera, le registre deviendra vide, et le
    //       service repartira normalement après au plus 24 h. Le blocage est
    //       donc BORNÉ, jamais définitif.
    if (!registreVide && !marqueurPresent) {
      return const RegistreFenetre.corrompu();
    }

    // ── Cas 2 : registre NON VIDE, marqueur PRÉSENT ───────────────────────
    //    Cohérent. Le registre fait foi.
    if (!registreVide && marqueurPresent) return registre;

    // ── Cas 3 : registre VIDE, marqueur ABSENT ────────────────────────────
    //    Aucune trace d'usage : c'est une PREMIÈRE UTILISATION légitime, ou
    //    l'état normal après expiration complète. Quota plein.
    //
    //    ⚠️ LIMITE DÉCLARÉE : une disparition SIMULTANÉE des deux preuves est
    //       indiscernable de ce cas. Voir la documentation de
    //       [kMetaDerniereSuppression]. Aucun mécanisme existant ne permet de
    //       la détecter sans table nouvelle ni migration.
    if (registreVide && !marqueurPresent) return const RegistreFenetre.vide();

    // ── Cas 4 : registre VIDE, marqueur PRÉSENT ───────────────────────────
    //    Il faut trancher entre EXPIRATION LÉGITIME et DISPARITION.
    //
    //    Le marqueur atteste d'une suppression réelle à `derniereSuppressionMs`.
    //    Si cet instant est encore DANS la fenêtre (écart < 24 h), cette
    //    suppression devrait figurer au registre : le trouver vide est une
    //    contradiction démontrable ⇒ DISPARITION ⇒ conservation.
    //
    //    Si l'écart atteint ou dépasse 24 h, la suppression est sortie de la
    //    fenêtre : un registre vide est exactement ce qu'on attend ⇒
    //    EXPIRATION LÉGITIME ⇒ quota plein.
    final int ecart =
        maintenant.millisecondsSinceEpoch - derniereSuppressionMs!;
    if (ecart < kFenetrePlafondSuppressions.inMilliseconds) {
      return const RegistreFenetre.corrompu();
    }
    return const RegistreFenetre.vide();
  }

  /// ★ L-F2-a — décode le marqueur de preuve de vie : un entier de
  /// millisecondes epoch UTC, écrit en clair.
  ///
  /// Rend `null` si la méta est absente, vide ou **illisible**. Un marqueur
  /// illisible est traité comme ABSENT : il ne peut donc jamais servir à
  /// accuser à tort un registre sain, ni à blanchir un registre disparu.
  static int? decoderMarqueur(String? brut) {
    if (brut == null) return null;
    final String s = brut.trim();
    if (s.isEmpty) return null;
    final int? v = int.tryParse(s);
    if (v == null || v < 0) return null;
    return v;
  }

  /// Sérialisation compacte : `{"v":1,"h":[...]}`.
  String encoder() {
    final List<int> h = horodatages;
    final StringBuffer b = StringBuffer('{"v":1,"h":[');
    for (int i = 0; i < h.length; i++) {
      if (i > 0) b.write(',');
      b.write(h[i]);
    }
    b.write(']}');
    return b.toString();
  }

  /// Décodage STRICT. Toute anomalie rend [RegistreFenetre.corrompu].
  ///
  /// ⚠️ On ne « répare » pas silencieusement : réparer un registre illisible
  ///    revient à s'inventer un quota. On refuse, et la conservation s'applique.
  static RegistreFenetre decoder(String? brut) {
    if (brut == null) return const RegistreFenetre.vide();
    final String s = brut.trim();
    if (s.isEmpty) return const RegistreFenetre.vide();
    try {
      final Object? racine = jsonDecode(s);
      if (racine is! Map) return const RegistreFenetre.corrompu();
      final Object? v = racine['v'];
      if (v is! int || v != 1) return const RegistreFenetre.corrompu();
      final Object? h = racine['h'];
      if (h is! List) return const RegistreFenetre.corrompu();
      final List<int> out = <int>[];
      for (final Object? e in h) {
        if (e is! int) return const RegistreFenetre.corrompu();
        out.add(e);
      }
      out.sort();
      return RegistreFenetre._(List<int>.unmodifiable(out));
    } catch (_) {
      return const RegistreFenetre.corrompu();
    }
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  SERVICE
// ═══════════════════════════════════════════════════════════════════════════

/// Service de purge. **Sans état persistant propre** : l'état vit dans les cinq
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

    // ═══════════════════════════════════════════════════════════════════════
    //  ★ F-2 — PROTECTION CONTRE LES DÉCLENCHEMENTS CONCURRENTS
    // ═══════════════════════════════════════════════════════════════════════
    //
    //   Deux passages simultanés liraient le MÊME registre de fenêtre et
    //   chacun croirait disposer du quota complet : 2 × 100 suppressions au
    //   lieu de 100. Le verrou SQLite sérialise les transactions unitaires,
    //   pas la décision « puis-je encore supprimer », qui est prise bien plus
    //   tôt et pour tout le passage.
    //
    //   On refuse donc le second passage. Refuser est sûr : il ne détruit
    //   rien, et un passage ultérieur retrouvera le quota réel.
    //
    //   ⚠️ PORTÉE : EXÉCUTION SEULEMENT. La simulation n'écrit rien et ne
    //      consomme aucun quota ; la bloquer n'apporterait aucune sûreté et
    //      contredirait la déduplication de `charger()` que le test S7
    //      démontre. Seul le mode qui supprime est sérialisé.
    //
    //   ⚠️ Ce verrou est un booléen remis à `false` dans un `finally` : il ne
    //      peut pas rester bloqué même si le passage lève.
    if (_passageEnCours && mode == ModePurge.execution) {
      chrono.stop();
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
        erreur: 'passage_deja_en_cours',
        dejaEnCours: true,
      );
    }
    // Le verrou n'est POSÉ qu'en exécution : la simulation ne doit jamais être
    // empêchée, et elle ne doit jamais empêcher une exécution.
    final bool poserVerrou = mode == ModePurge.execution;
    if (poserVerrou) _passageEnCours = true;
    try {
      return await _executerPassageInterne(
        mode: mode,
        respecterIntervalle: respecterIntervalle,
        maintenant: maintenant,
        budget: budget,
        budgetMsPourTest: budgetMsPourTest,
        limitePagePourTest: limitePagePourTest,
        chrono: chrono,
      );
    } finally {
      if (poserVerrou) _passageEnCours = false;
      chrono.stop();
    }
  }

  /// `true` pendant qu'un passage s'exécute. Voir la garde ci-dessus.
  bool _passageEnCours = false;

  /// Sonde de test : un passage est-il en cours ?
  @visibleForTesting
  bool get passageEnCoursPourTest => _passageEnCours;

  Future<RapportPurge> _executerPassageInterne({
    required ModePurge mode,
    required bool respecterIntervalle,
    required DateTime? maintenant,
    required int budget,
    required int? budgetMsPourTest,
    required int? limitePagePourTest,
    required Stopwatch chrono,
  }) async {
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

    // ═══════════════════════════════════════════════════════════════════════
    //  ★★ F-2 — REPRISE PERSISTANTE ET PLAFOND CUMULÉ SUR 24 HEURES
    // ═══════════════════════════════════════════════════════════════════════
    //
    //   DEUX RESPONSABILITÉS DISTINCTES, ET ON NE LES CONFOND PAS :
    //     • le CURSEUR dit OÙ reprendre (position dans l'ordre
    //       `date_course ASC, empreinte ASC`) ;
    //     • le REGISTRE dit COMBIEN on a déjà supprimé dans la fenêtre.
    //
    //   ⚠️ Un curseur remis à zéro (fond atteint) ne remet JAMAIS le registre à
    //      zéro : le quota est une ressource consommée, pas une position.

    String? curseurDate;
    String? curseurEmpreinte;
    var fondAtteint = false;

    var suppressionsDansFenetreAvant = 0;
    var quotaDisponible = kPlafondSuppressionsParPassage;
    var plafondFenetreAtteint = false;
    var registreCorrompu = false;

    /// ★ L-F2-b — un horodatage postérieur à l'instant de référence a été
    /// observé. Purement informatif : la décision est déjà prise par
    /// `dansLaFenetre`, qui les compte.
    var horodatageFuturObserve = false;

    // Copie de travail du registre, en mémoire. Elle n'est mutée qu'APRÈS le
    // commit d'une suppression, jamais avant. Elle alimente le plafond cumulé
    // et la traçabilité ; elle n'est JAMAIS réécrite en bloc à la fin.
    List<int> registreCourant = <int>[];

    // Les deux états persistants ne sont lus QU'EN EXÉCUTION. La simulation ne
    // les consulte même pas : elle doit rester entièrement en lecture seule et
    // ne dépendre d'aucun état d'écriture.
    if (mode == ModePurge.execution) {
      // ── Curseur ─────────────────────────────────────────────────────────
      //   Une méta absente, vide ou illisible ⇒ `null` ⇒ reprise depuis le
      //   début. C'est la dégradation SÛRE : on réexamine, on ne saute rien.
      try {
        final String? brut = await d.lireMeta(kMetaCurseur);
        final ({String? date, String? empreinte}) lu = _decoderCurseur(brut);
        curseurDate = lu.date;
        curseurEmpreinte = lu.empreinte;
      } catch (e) {
        curseurDate = null;
        curseurEmpreinte = null;
        if (kDebugMode) debugPrint('[PurgePronostics] curseur illisible : $e');
      }

      // ── Registre de la fenêtre + preuve de vie (L-F2-a) ──────────────────
      //   Une méta corrompue n'octroie AUCUN quota (conservation), elle ne
      //   remet jamais 100 suppressions à disposition.
      try {
        final String? brut = await d.lireMeta(kMetaSupprimesFenetre);
        final int? derniereSuppression =
            RegistreFenetre.decoderMarqueur(await d.lireMeta(kMetaDerniereSuppression));

        // ★ L-F2-a — la confrontation registre ↔ preuve de vie décide si
        //   l'absence est LÉGITIME (première utilisation, expiration réelle)
        //   ou si elle résulte d'une DISPARITION. Un registre perdu après
        //   usage ne rend plus un quota de 100.
        final RegistreFenetre reg = RegistreFenetre.confronter(
          RegistreFenetre.decoder(brut),
          derniereSuppression,
          now,
        );

        registreCorrompu = reg.corrompu;
        suppressionsDansFenetreAvant = reg.dansLaFenetre(now).length;
        quotaDisponible = reg.quotaDisponible(now);
        registreCourant = reg.dansLaFenetre(now);
        // ★ L-F2-b — observation de l'incohérence temporelle, pour la
        //   traçabilité du rapport. Elle ne modifie AUCUNE décision : les
        //   horodatages futurs sont déjà comptés par `dansLaFenetre`.
        horodatageFuturObserve = reg.aDesHorodatagesFuturs(now);
      } catch (e) {
        registreCorrompu = true;
        suppressionsDansFenetreAvant = 0;
        quotaDisponible = 0;
        registreCourant = <int>[];
        if (kDebugMode) debugPrint('[PurgePronostics] registre illisible : $e');
      }
    }

    // Le plafond EFFECTIF de ce passage est le plus petit des deux : 100 par
    // passage, et ce qu'il reste dans la fenêtre. Une reprise ne rouvre donc
    // pas un quota : elle hérite de celui qui reste.
    final int plafondEffectif = quotaDisponible < kPlafondSuppressionsParPassage
        ? quotaDisponible
        : kPlafondSuppressionsParPassage;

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
          suppressionsDansFenetreAvant: suppressionsDansFenetreAvant,
          quotaDisponible: quotaDisponible,
          plafondFenetreAtteint: plafondFenetreAtteint,
          registreCorrompu: registreCorrompu,
          horodatageFuturObserve: horodatageFuturObserve,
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

        // ★★ F-2 — LE PLAFOND EFFECTIF EST CONTRÔLÉ AVANT LA SUPPRESSION.
        //
        //   ⚠️ DÉFAUT ÉVITÉ (mesuré à la conception, puis couvert par test) :
        //      contrôler le plafond SEULEMENT après avoir supprimé laisserait
        //      passer une suppression de trop quand le quota de la fenêtre est
        //      à zéro. Le plafond cumulé serait alors dépassé de 1 à chaque
        //      passage borné, ce qui suffirait à le contourner.
        //
        //   On s'arrête donc AVANT d'examiner dès que le quota est épuisé.
        //   `fondAtteint` reste faux : le curseur est conservé, et le parcours
        //   reprendra là où il s'est arrêté quand le quota sera renouvelé.
        if (mode == ModePurge.execution && supprimes >= plafondEffectif) {
          plafondAtteint = true;
          if (plafondEffectif < kPlafondSuppressionsParPassage) {
            plafondFenetreAtteint = true;
          }
          break;
        }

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
            final bool ok = await _supprimerSousVerrou(
              d,
              c,
              maintenant: now,
              horodatage: now.millisecondsSinceEpoch,
            );
            if (ok) {
              supprimes++;
              // ★ F-2 : la suppression est COMMITÉE, et le registre a été
              //   écrit dans la MÊME transaction. On ne met à jour la copie
              //   mémoire qu'à partir d'ici, jamais avant : elle ne peut donc
              //   pas décrire une suppression qui n'existe pas.
              registreCourant = <int>[
                ...registreCourant,
                now.millisecondsSinceEpoch,
              ];
              if (registreCourant.length > kPlafondSuppressionsParPassage) {
                registreCourant = registreCourant
                    .sublist(registreCourant.length -
                        kPlafondSuppressionsParPassage);
              }
              if (supprimes >= plafondEffectif) {
                plafondAtteint = true;
                if (plafondEffectif < kPlafondSuppressionsParPassage) {
                  plafondFenetreAtteint = true;
                }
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

    // Une page vide alors qu'aucune suppression n'était possible ne signifie
    // PAS que le fond est atteint : le parcours s'est arrêté sur le quota. On
    // le distingue explicitement pour ne pas remettre le curseur à zéro.
    final bool arretSurQuotaSeul =
        plafondFenetreAtteint && supprimes == 0 && !fondAtteint;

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
      suppressionsDansFenetreAvant: suppressionsDansFenetreAvant,
      quotaDisponible: quotaDisponible,
      plafondFenetreAtteint: plafondFenetreAtteint,
      registreCorrompu: registreCorrompu,
      horodatageFuturObserve: horodatageFuturObserve,
    );
    // `arretSurQuotaSeul` sert uniquement à la trace : il documente le cas où
    // le passage n'a rien pu faire faute de quota, sans que le fond soit atteint.
    if (kDebugMode && arretSurQuotaSeul) {
      debugPrint('[PurgePronostics] passage borné par le quota de la fenêtre '
          '(aucune suppression possible, fond non atteint)');
    }

    // ── Écriture des métas : EXÉCUTION seulement ──────────────────────────
    //
    //   ⚠️ ORDRE VOLONTAIRE. Le registre n'est PAS réécrit en fin de passage :
    //      il est déjà écrit DANS la transaction de chaque suppression, ce qui
    //      rend la comptabilisation atomique (voir `_supprimerSousVerrou`).
    //      La fin de passage ne fait qu'ÉLAGUER les entrées sorties de la
    //      fenêtre, puis écrit le curseur.
    //
    //      Cas par cas :
    //      • interruption AVANT le commit d'une suppression ⇒ la suppression
    //        ET son horodatage sont annulés ensemble ⇒ quota intact, aucune
    //        consommation fantôme.
    //      • interruption APRÈS le commit ⇒ l'horodatage a été écrit DANS la
    //        même transaction ⇒ quota correctement débité. Il n'existe AUCUNE
    //        fenêtre où la suppression existerait sans son décompte.
    //      • erreur d'écriture de la méta DANS la transaction ⇒ la transaction
    //        échoue, donc la suppression est ANNULÉE : on ne laisse jamais une
    //        suppression définitive dont la comptabilisation serait perdue.
    //      • erreur d'écriture de méta EN FIN DE PASSAGE (élagage, curseur) ⇒
    //        le curseur n'est pas écrit, le passage suivant réexaminera. On
    //        préfère réexaminer que sauter.
    if (mode == ModePurge.execution) {
      try {
        // 1) Registre de la fenêtre — ÉLAGAGE seulement, PAS d'ajout.
        //
        //    ⚠️ DÉFAUT ÉVITÉ (bug réel, corrigé avant tout test) : le registre
        //       est déjà écrit DANS la transaction de chaque suppression, avec
        //       son horodatage. Rajouter ici `horodatagesAjoutes` le comptait
        //       DEUX FOIS, ce qui doublait la consommation de quota et rendait
        //       le plafond cumulé effectif de 50 suppressions au lieu de 100.
        //
        //    On se contente donc de RELIRE l'état réellement persisté et d'en
        //    retirer ce qui est sorti de la fenêtre. Aucune valeur n'est
        //    inventée ici.
        final RegistreFenetre persiste =
            RegistreFenetre.decoder(await d.lireMeta(kMetaSupprimesFenetre));
        if (!persiste.corrompu) {
          // ★ L-F2-b — les horodatages FUTURS sont désormais CONSERVÉS par
          //   `dansLaFenetre` : l'élagage ne peut donc plus détruire la trace
          //   d'une suppression réelle à cause d'un recul d'horloge.
          final List<int> elague = persiste.dansLaFenetre(now);
          if (elague.length != persiste.horodatages.length) {
            await d.ecrireMeta(
                kMetaSupprimesFenetre, RegistreFenetre._(elague).encoder());
          }

          // ★ L-F2-a — LE MARQUEUR N'EST JAMAIS RÉÉCRIT ICI.
          //
          //   Il n'est écrit qu'à l'endroit où une suppression RÉELLE est
          //   validée, dans la transaction de cette suppression. Le réécrire
          //   en fin de passage à `now` reviendrait à prétendre qu'une
          //   suppression vient d'avoir lieu : ce serait une preuve de vie
          //   inventée, qui blanchirait un registre disparu.
          //
          //   Seul cas où le marqueur est retiré : le registre est devenu VIDE
          //   par expiration réelle. Le marqueur n'a alors plus d'objet, et le
          //   laisser ferait croire à une suppression récente — donc, par
          //   confrontation, à une disparition. On le supprime pour rester
          //   cohérent, et le quota est rendu par expiration (cas légitime).
          if (elague.isEmpty) {
            await d.ecrireMeta(kMetaDerniereSuppression, '');
          }
        }

        // 2) Curseur — `null` quand le fond est atteint, ce qui remet le
        //    parcours au début au cycle suivant. Réexaminer des pronostics
        //    CONSERVÉS est voulu : une conservation n'est pas un jugement
        //    définitif.
        await d.ecrireMeta(kMetaCurseur, _encoderCurseur(
          fondAtteint ? null : curseurDate,
          fondAtteint ? null : curseurEmpreinte,
        ));

        // 3) État, rapport, date de réussite.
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

  // ── Sérialisation des deux états persistants de F-2 ──────────────────────

  /// `{"d":"<date>","e":"<empreinte>"}`, ou `{"d":null,"e":null}`.
  String _encoderCurseur(String? date, String? empreinte) {
    final String d = date == null ? 'null' : '"${date.replaceAll('"', '')}"';
    final String e =
        empreinte == null ? 'null' : '"${empreinte.replaceAll('"', '')}"';
    return '{"d":$d,"e":$e}';
  }

  /// Décodage STRICT et SANS EXCEPTION d'un curseur persisté.
  ///
  /// Toute anomalie (JSON invalide, champ manquant, type inattendu, curseur
  /// partiel) rend `(null, null)` : le parcours repart du DÉBUT. C'est la
  /// dégradation sûre — on réexamine, on ne saute rien.
  ({String? date, String? empreinte}) _decoderCurseur(String? brut) {
    if (brut == null) return (date: null, empreinte: null);
    final String s = brut.trim();
    if (s.isEmpty) return (date: null, empreinte: null);
    try {
      final Object? racine = jsonDecode(s);
      if (racine is! Map) return (date: null, empreinte: null);
      final Object? d = racine['d'];
      final Object? e = racine['e'];
      if (d is! String || e is! String) return (date: null, empreinte: null);
      if (d.trim().isEmpty || e.trim().isEmpty) {
        return (date: null, empreinte: null);
      }
      // Un curseur PARTIEL (un seul des deux champs) est incohérent : la
      // comparaison SQL `(date_course > ? OR (date_course = ? AND empreinte > ?))`
      // exige les DEUX. On ne devine pas.
      return (date: d, empreinte: e);
    } catch (_) {
      return (date: null, empreinte: null);
    }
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

    // ★ É10 renforcée / PC-01 (E10-12) — DATE CONTRADICTOIRE.
    //
    //   La preuve d'annulation est cherchée à la date de la COLONNE, puis
    //   rapprochée par (réunion, course) de l'identité du CONTENU. Si les deux
    //   dates diffèrent, la preuve trouvée concerne une autre journée : elle
    //   ne prouve rien pour cette ligne. On conserve et on le dit.
    if (identite.date.year != date.year ||
        identite.date.month != date.month ||
        identite.date.day != date.day) {
      return refus(MotifPurge.dateContradictoire);
    }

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
    int? horodatage,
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

        final bool ok =
            await d.supprimerPronosticParEmpreinte(fraiche.empreinte);
        if (!ok) return false;

        // ══════════════════════════════════════════════════════════════════
        //  ★★ F-2 — LE QUOTA EST RELU ET VÉRIFIÉ DANS LA TRANSACTION
        // ══════════════════════════════════════════════════════════════════
        //
        //   ⚠️ DÉFAUT CORRIGÉ (démontré par le test E1) : le registre utilisé
        //      pour autoriser la suppression provenait de la lecture faite au
        //      DÉBUT du passage. Entre cette lecture et l'écriture réelle, un
        //      autre passage — autre connexion, autre processus — pouvait avoir
        //      consommé le quota. Autoriser sur une valeur périmée permettait
        //      alors un dépassement du plafond cumulé.
        //
        //   Ici le registre est RELU dans la transaction qui réalise la
        //   suppression, et le quota est recalculé sur cette valeur fraîche.
        //   Si le quota est épuisé, la suppression est REFUSÉE (conservation) :
        //   on n'écrit rien, la transaction rend `false`.
        //
        //   La relecture et la réécriture sont dans la MÊME transaction, donc
        //   sérialisées par le verrou d'écriture de SQLite : deux connexions
        //   indépendantes ne peuvent pas lire le même quota puis l'incrémenter
        //   chacune de leur côté (voir test E2, deux dépôts distincts).
        final RegistreFenetre registreFrais =
            RegistreFenetre.decoder(await d.lireMeta(kMetaSupprimesFenetre));

        // Un registre illisible n'octroie AUCUN quota : il ne rend jamais 100
        // suppressions. C'est le sens exigé — une erreur détectable conserve.
        if (registreFrais.corrompu) return false;

        // ★ L-F2-a — LA PREUVE DE VIE EST RELUE ET CONFRONTÉE ICI AUSSI.
        //
        //   Le registre frais est confronté au marqueur DANS la transaction.
        //   Si la confrontation révèle une disparition (registre vide alors
        //   qu'un marqueur récent existe), `confronter` rend un registre
        //   `corrompu` et la suppression est refusée.
        final RegistreFenetre registreEffectif = RegistreFenetre.confronter(
          registreFrais,
          RegistreFenetre.decoderMarqueur(
              await d.lireMeta(kMetaDerniereSuppression)),
          maintenant,
        );
        if (registreEffectif.corrompu) return false; // état douteux ⇒ conservation

        final List<int> dejaDansLaFenetre = registreEffectif.dansLaFenetre(maintenant);
        if (dejaDansLaFenetre.length >= kPlafondSuppressionsParPassage) {
          return false; // quota de la fenêtre épuisé ⇒ conservation
        }

        if (horodatage != null) {
          final List<int> maj = <int>[...dejaDansLaFenetre, horodatage];
          final List<int> borne = maj.length > kPlafondSuppressionsParPassage
              ? maj.sublist(maj.length - kPlafondSuppressionsParPassage)
              : maj;
          await d.ecrireMeta(
              kMetaSupprimesFenetre, RegistreFenetre._(borne).encoder());

          // ★★ L-F2-a — LA PREUVE DE VIE EST ÉCRITE DANS LA MÊME TRANSACTION.
          //
          //   Registre et marqueur sont ainsi validés ou annulés ENSEMBLE.
          //   Il ne peut exister d'état persisté où le registre compte une
          //   suppression que le marqueur ignore.
          //
          //   Le marqueur porte l'horodatage le PLUS RÉCENT effectivement
          //   écrit, jamais une valeur approchée ni l'heure courante.
          final int marqueur = horodatage > borne.last ? horodatage : borne.last;
          await d.ecrireMeta(kMetaDerniereSuppression, '$marqueur');
        }

        return true;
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
