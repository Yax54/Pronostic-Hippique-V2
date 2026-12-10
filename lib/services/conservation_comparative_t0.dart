/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / LOT 3 / É7 — HISTORISATION, ARCHIVAGE ET CONSERVATION
/// ═══════════════════════════════════════════════════════════════════════════
///
///  RÔLE
///  ────
///  Rendre OPPOSABLES les règles de conservation du POINT 5 du plan
///  fonctionnel (`docs/PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md`,
///  §5.1 à §5.3, qualifiées par ARB-20), en n'ajoutant AUCUN stockage
///  parallèle : les tables `c56_*` du LOT 2 portent déjà l'intégralité des
///  données nécessaires.
///
///  ── CE QUE CE SERVICE N'EST PAS ───────────────────────────────────────────
///
///  Ce service n'est PAS un second système d'archivage. Il ne crée pas de
///  table, ne migre pas de schéma, n'écrit aucune donnée nouvelle : il
///  **qualifie** et **lit** ce que les services du LOT 2 ont déjà persisté.
///  La seule chose qu'il produit est une **décision de conservation**
///  (`ConservationCourse`) et sa **justification**, jamais un enregistrement.
///
///  Il ne remplace ni `IaArchiveService` (archive d'éviction de la mémoire de
///  travail IA, 600 fiches), ni `PurgePronosticsSqlite` (purge des lignes de
///  `pronostics`), ni `PersistanceT0` / `PersistanceActualisationT0` (écriture
///  des états A et B). Il **s'appuie** sur eux.
///
///  ── POURQUOI IL EXISTE : LA LACUNE MESURÉE ───────────────────────────────
///
///  `[MESURÉ]` Avant ce fichier, le dépôt ne contenait :
///    • aucune structure de **transition** (§5.3 : ancien/nouveau classement,
///      ancien/nouveau score, variation, cause, justification) ;
///    • aucune **décision de conservation** opposable : la seule règle
///      appliquée (`PurgePronosticsSqlite`) porte sur la table `pronostics`,
///      jamais sur `c56_*` ;
///    • aucune **dérivation** des données nécessaires aux comparaisons
///      statistiques (§5.5) distinguant les six situations imposées.
///
///  Ces trois manques sont traités ici, dans **un seul** objet :
///  `ConservationCourse` porte ensemble la transition et l'historique
///  résumé, conformément à §5.3 (« L'historique résumé et les transitions
///  constituent UN SEUL ET MÊME OBJET »).
///
///  ── ISOLATION ABSOLUE VIS-À-VIS DE L'APPRENTISSAGE ───────────────────────
///
///  Ce service :
///   • ne lit JAMAIS `_pronostics`, `_poids`, `_seuils`, ni le TOP3 ;
///   • n'écrit AUCUNE ligne de `pronostics` ;
///   • n'appelle AUCUNE méthode d'apprentissage, de descente de gradient,
///     de calibration ou d'évolution ELO ;
///   • est en **LECTURE SEULE** sur les huit tables `c56_*`.
///
///  Aucune donnée produite ici ne peut donc être réinjectée dans
///  l'apprentissage : il n'existe aucun chemin de code qui y retourne.
///
///  ── LE PRINCIPE DIRECTEUR : « LE DOUTE CONSERVE » ────────────────────────
///
///  Déjà appliqué par `PurgePronosticsSqlite`. Il est repris ici sans
///  exception : toute lecture incomplète, toute jointure manquante, toute
///  contradiction interne produit `ConservationVerdict.conserver`. Aucun
///  chemin ne conclut à une suppression par défaut.
///
///  ── CE QUE CE SERVICE NE FAIT PAS, DÉLIBÉRÉMENT ──────────────────────────
///
///   • il **ne supprime rien** : `verserDecision` rend une décision, il ne
///     l'exécute pas. L'exécution reste `PurgePronosticsSqlite`, dont
///     l'interrupteur `kPurgeE1CActivee` vaut `false` ;
///   • il **ne reconstruit jamais** rétroactivement un pronostic initial
///     manquant (§5.6 : « ne jamais reconstruire »). Un instantané A absent
///     donne `reference: manquante`, jamais un A fabriqué ;
///   • il **ne modifie jamais** un état verrouillé : `c56_actualisation` et
///     `c56_verrou` sont lus, jamais réécrits ;
///   • il **ne crée aucune aura** : l'attribution relève d'É8.
///
///  ── RÉFÉRENCES CONTRACTUELLES ────────────────────────────────────────────
///
///   • `PLAN_FONCTIONNEL…CHANTIER56.md` §5.1 à §5.8 (règles opposables) ;
///   • `REGISTRE_ARBITRAGES_CHANTIER56.md` ARB-17, ARB-20, ARB-22 ;
///   • `schema_v6_c56.dart` (ARB-46) pour la structure des huit tables.
///
///  Aucune constante n'est nouvelle : les 90 jours viennent de
///  `kAgeMinimumJoursPurge`, lui-même issu de `kMaxPronosticsAgeJours`.
/// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import '../data/connaissances/_adapters/depot_sqlite.dart';
import '../data/connaissances/_core/identifiants.dart' show cleCourseIdentite;
import '../data/connaissances/_services/purge_pronostics_sqlite.dart'
    show kAgeMinimumJoursPurge;
import 'chaine_financiere_officielle.dart'
    show identiteDepuisContenu;
import 'ia_pronostic_engine.dart' show kLambdaT0;
import 'instantane_t0.dart';
// ★ ARB-53 — LA CONSTANTE DU VERROUILLAGE EST RÉUTILISÉE, JAMAIS RECOPIÉE.
//   `kFenetreVerrouillageT10` est la SEULE autorité des 10 minutes. Écrire un
//   second `Duration(minutes: 10)` ici créerait une seconde vérité, qui
//   divergerait au premier changement de la fenêtre.
import 'lecture_externe_t0.dart' show kFenetreVerrouillageT10;
import 'persistance_actualisation_t0.dart';
import 'persistance_t0.dart' show PersistanceT0;
import 'resultat_officiel_repository.dart' show IdentiteCoursePmu;

// ═══════════════════════════════════════════════════════════════════════════
//  1. DURÉES DE CONSERVATION — §5.1, AUCUNE VALEUR NOUVELLE
// ═══════════════════════════════════════════════════════════════════════════

/// Ancienneté maximale d'une **transition** ou d'un **historique résumé**.
///
/// §5.1 : « Historique résumé des changements et explications — **90 jours** ».
///
/// La valeur n'est PAS choisie ici : elle reprend `kMaxPronosticsAgeJours`
/// par l'intermédiaire de `kAgeMinimumJoursPurge`, pour qu'il soit
/// **impossible** que les deux règles divergent sans qu'un test le voie.
const int kConservationTransitionJours = kAgeMinimumJoursPurge;

/// Ancienneté maximale d'un pronostic final **sans** résultat officiel.
///
/// §5.1 : « Pronostic final SANS résultat officiel — **90 jours** ».
///
/// ⚠️ MÊME source que ci-dessus : `kAgeMinimumJoursPurge` (⇒
///    `kMaxPronosticsAgeJours`, = 90). Deux constantes distinctes qui
///    dériveraient vers deux valeurs différentes rendraient la politique
///    incohérente entre `pronostics` et `c56_*`.
const int kConservationPronosticSansResultatJours = kAgeMinimumJoursPurge;

/// Sentinelle de durée **illimitée** (§5.1, pronostic final AVEC résultat).
///
/// ⚠️ `-1` et non `null` : la valeur doit être **comparable** dans une
///    décision, et `null` se confondrait avec « inconnu ». Une durée nulle
///    ou négative signifie « pas de limite ».
const int kConservationIllimitee = -1;

// ═══════════════════════════════════════════════════════════════════════════
//  2. VOCABULAIRE — LES SIX SITUATIONS IMPOSÉES PAR §5.5
// ═══════════════════════════════════════════════════════════════════════════

/// Situation d'une course du point de vue de la comparaison A / B.
///
/// §5.5 impose de **ne jamais confondre** ces situations dans les
/// statistiques : « Ne pas mélanger ces situations dans les statistiques de
/// performance comme si elles étaient équivalentes. » Et §7 de la consigne
/// du LOT 3 ajoute : « Ne pas présenter une absence d'information comme une
/// absence d'évolution. »
enum SituationComparaison {
  /// L'analyse PMU a été réalisée ET le classement a effectivement bougé.
  analyseAvecEvolution,

  /// L'analyse PMU a été réalisée, et le classement est resté **identique**.
  ///
  /// ⚠️ Ce n'est PAS la même chose qu'une absence d'information : le travail
  ///    a eu lieu, il a simplement conclu à une stabilité.
  analyseSansEvolution,

  /// Aucune donnée PMU n'a été acquise. On ignore ce qu'une analyse aurait
  /// donné — ce n'est ni une évolution, ni une absence d'évolution.
  sansDonneesPmu,

  /// Des données PMU existent, mais l'actualisation finale n'a pas été
  /// réalisée (refus, antidatation, départ indéterminé, échec d'écriture).
  actualisationNonRealisee,

  /// La course n'a pas été close : le verrou T−10 n'a pas été posé par
  /// l'issue normale.
  verrouillageNormal, // voir `VerdictVerrouillage` pour le détail

  /// La course a été annulée : aucune comparaison de performance n'a de sens.
  courseAnnulee,
}

/// État du verrouillage T−10, distinct de la situation de comparaison.
///
/// ★ ARB-53 — QUATRE QUALIFICATIONS, ET NON TROIS.
///
///   Une valeur unique `retardeOuManque` FUSIONNAIT deux situations dont les
///   conséquences statistiques diffèrent radicalement :
///
///     · un verrou POSÉ EN RETARD protège un pronostic qui a évolué : l'état B
///       existe et la comparaison A/B a un second terme ;
///     · un verrou MANQUÉ signifie qu'AUCUN état B n'a été figé : la
///       comparaison n'a pas de second terme, et la course ne peut pas entrer
///       dans une cohorte appariée.
///
///   Les compter ensemble reviendrait à inclure dans les statistiques des
///   courses qui ne portent aucune mesure — ce que le §5.5 interdit.
///
/// ⚠️ AUCUN DÉCLENCHEUR N'EST MODIFIÉ. `kFenetreVerrouillageT10` reste à
///    10 minutes, et les règles de pose, de replanification et de reprise sont
///    intactes. Seule la QUALIFICATION de la situation change.
enum VerdictVerrouillage {
  /// Le verrou a été posé **dans les délais admis** : `instant_verrouillage`
  /// est antérieur ou égal à `cible_t10`.
  poseNormale,

  /// Le verrou a été posé, mais **APRÈS** `cible_t10`.
  ///
  /// `[MESURÉ — LOT 2]` : le code ne porte aucun garde-fou de retard, une
  /// course traitée 26 h après T−10 pose un verrou avec `retard = 88200 s`.
  /// Cette valeur EST publiée, jamais absorbée.
  ///
  /// ⚠️ DISTINCT de [manquee] : le verrou EXISTE, et l'état B a bien été figé
  ///    avant lui (voir `ConservationCourse.verrouillage` / `ResultatCloture`).
  poseRetardee,

  /// Aucun verrou n'a été posé, **alors qu'il était attendu**.
  ///
  /// ★ CONDITIONS CUMULATIVES, toutes trois nécessaires :
  ///   ① aucune ligne `c56_verrou` n'existe ;
  ///   ② l'heure de départ est connue et exploitable ;
  ///   ③ `cible_t10` est **révolue** par rapport à l'horloge du service.
  ///
  /// ⚠️ **NE JAMAIS qualifier « manquée » une course dont T−10 n'est pas encore
  ///    atteint.** Sans la condition ③, toute course FUTURE serait déclarée
  ///    manquée, et le taux de manquement ne mesurerait plus rien.
  manquee,

  /// Aucune information suffisante : ni verrou, ni référence fiable.
  indeterminate,
}

/// Nature de la référence IA initiale (ligne 1) disponible pour la comparaison.
enum EtatReferenceInitiale {
  /// L'instantané T₀ existe et est intégre : la copie fidèle est disponible.
  disponible,

  /// L'instantané T₀ n'existe pas. §5.6 interdit de le reconstruire : il est
  /// **manquant**, et aucune référence n'est fabriquée.
  manquante,

  /// L'instantané existe mais ne satisfait pas son contrôle d'intégrité.
  nonIntegre,
}

/// Verdict de conservation d'une course.
///
/// ⚠️ Il n'existe **que deux verdicts** : conserver, ou « supprimable selon une
///    règle explicite ». Le second n'est **jamais** produit par défaut : il
///    faut que toutes les conditions soient réunies ET explicitement
///    démontrées. Et même alors, ce service ne supprime rien.
enum ConservationVerdict {
  /// Conserver. Par défaut, en cas de doute, et dès qu'une condition manque.
  conserver,

  /// Toutes les conditions de suppression admise sont réunies.
  ///
  /// ⚠️ Ce n'est PAS une suppression : c'est la conclusion qu'une suppression
  ///    NE PERDRAIT RIEN. L'exécution reste hors de ce fichier.
  supprimableSelonRegle,
}

// ═══════════════════════════════════════════════════════════════════════════
//  3. TRANSITION — §5.3, UN SEUL OBJET POUR TRANSITIONS ET HISTORIQUE
// ═══════════════════════════════════════════════════════════════════════════

/// Cause d'une variation individuelle du score d'un cheval.
///
/// ⚠️ Ce vocabulaire est celui d'É8 (auras) : É7 ne fait que le **documenter**,
///    il n'attribue aucune aura et n'applique aucune règle mathématique.
///    Aucune causalité n'est inventée : une cause non démontrée vaut
///    `nonDeterminee`.
enum CauseTransition {
  /// Le score du cheval a bougé et son classement a suivi dans le même sens.
  variationIndividuelle,

  /// Le score du cheval n'a pas bougé : son déplacement de classement est
  /// mécanique (mouvement d'un autre Partant, ou retrait).
  deplacementMecanique,

  /// Le score du cheval a bougé sans que son classement change.
  scoreSansEffetSurRang,

  /// La causalité n'est pas démontrable avec les données conservées.
  nonDeterminee,
}

/// Une transition : le passage d'un état A à un état B, POUR UN CHEVAL.
///
/// §5.3 impose de conserver ensemble : identité de course, identité du cheval,
/// date et heure réelles, ancien et nouveau classement, variation de position,
/// ancien et nouveau score, informations responsables, justification démontrée,
/// contexte de vérification. Tout est ici, dans une seule classe.
///
/// ⚠️ LA TRANSITION N'EST PAS UN ÉTAT COMPLET. Elle porte ce qui est
///    nécessaire à la compréhension et à la VÉRIFICATION, pas la restitution
///    intégrale des 19 critères au temps B. §5.3 chiffre ce choix : une
///    transition est environ 10 fois plus légère qu'un état complet.
class TransitionCheval {
  const TransitionCheval({
    required this.cleIdentite,
    required this.cleCourse,
    required this.numero,
    required this.instantT0,
    required this.instantReference,
    required this.rangA,
    required this.rangB,
    required this.scoreA,
    required this.scoreB,
    required this.cause,
    required this.justification,
    required this.contexte,
  });

  /// Identité unique de la course (colonne `cle_identite`).
  final String cleIdentite;

  /// Clé canonique de la course (`R{nR}C{nC}_{date}`) — sert la jointure avec
  /// le résultat officiel.
  final String cleCourse;

  /// Identité du cheval : son numéro de programme, seule identité stable
  /// disponible dans `c56_*` (le nom n'y est pas persisté).
  final String numero;

  /// Instant de production de l'état A, **jamais reconstruit** (§5.6).
  final DateTime instantT0;

  /// Instant de référence de l'état B.
  final DateTime instantReference;

  /// Rang initial (état A). `null` si A ne portait pas ce partant.
  final int? rangA;

  /// Rang actualisé (état B). `null` si B ne porte pas ce partant.
  final int? rangB;

  /// Score normalisé A. `null` si absent de A.
  final double? scoreA;

  /// Score normalisé B. `null` si absent de B.
  final double? scoreB;

  /// Cause INDIVIDUELLE retenue, telle que mesurée.
  final CauseTransition cause;

  /// Justification **démontrée**, lisible. Jamais vide.
  ///
  /// ⚠️ Elle décrit ce que les données CONSERVÉES établissent, et rien de
  ///    plus. Aucune hypothèse causale n'y est ajoutée.
  final String justification;

  /// Contexte nécessaire à la VÉRIFICATION de la justification.
  ///
  /// Contient au minimum : le nombre de partants de A et de B, la présence ou
  /// non d'une évolution du champ, et les numéros entrés/sortis. Sans ces
  /// éléments, un déplacement mécanique serait invisible.
  final Map<String, Object?> contexte;

  /// Variation de position : `rangA − rangB`. Positif = progression.
  ///
  /// `null` si l'un des deux rangs est inconnu : une variation ne se calcule
  /// pas sur une absence.
  int? get variation =>
      (rangA == null || rangB == null) ? null : rangA! - rangB!;

  /// Variation de score normalisé. `null` si l'un des deux est inconnu.
  double? get variationScore =>
      (scoreA == null || scoreB == null) ? null : scoreB! - scoreA!;

  /// `true` si le score a effectivement bougé (au-delà du bruit de
  /// représentation des flottants, seuil 1e-10 identique à
  /// `PersistanceActualisationT0._arrondi`).
  bool get scoreAEvolue => variationScore != null && variationScore!.abs() > 1e-10;

  @override
  String toString() => 'TransitionCheval($cleIdentite/#$numero, '
      'rang $rangA→$rangB, score $scoreA→$scoreB, ${cause.name})';
}

// ═══════════════════════════════════════════════════════════════════════════
//  4. DÉCISION DE CONSERVATION — §5.1 et §5.2
// ═══════════════════════════════════════════════════════════════════════════

/// Décision de conservation POUR UNE COURSE, avec sa justification complète.
///
/// C'est l'objet central d'É7 : il rend la règle **opposable**, c'est-à-dire
/// vérifiable pièce par pièce. Chaque champ dit ce qui a été mesuré, aucun ne
/// résume une intention.
class ConservationCourse {
  const ConservationCourse({
    required this.cleIdentite,
    required this.cleCourse,
    required this.verdict,
    required this.joursConservation,
    required this.raison,
    required this.reference,
    required this.situation,
    required this.verrouillage,
    required this.resultatOfficielPresent,
    required this.ageJours,
    required this.decisions,
  });

  final String cleIdentite;
  final String cleCourse;
  final ConservationVerdict verdict;

  /// Durée applicable en jours, ou [kConservationIllimitee].
  final int joursConservation;

  /// Motif lisible de la décision. Jamais vide.
  final String raison;

  /// État de la référence IA initiale (§5.6).
  final EtatReferenceInitiale reference;

  /// Situation de comparaison (§5.5), ou `null` si la course est illisible.
  final SituationComparaison? situation;

  /// État du verrouillage T−10.
  final VerdictVerrouillage verrouillage;

  /// `true` si un résultat officiel est **effectivement** rattaché.
  final bool resultatOfficielPresent;

  /// Ancienneté de la course, en jours, calculée depuis `instant_t0`.
  ///
  /// ⚠️ `null` si l'instant T₀ est illisible : on ne fabrique pas d'âge.
  final int? ageJours;

  /// Décisions élémentaires, dans l'ordre où elles ont été évaluées.
  ///
  /// C'est la traçabilité qui rend la règle opposable : un refus de
  /// suppression doit pouvoir être rattaché à UNE ligne.
  final List<DecisionElementaire> decisions;

  bool get conserver => verdict == ConservationVerdict.conserver;

  bool get sansResultatOfficiel => !resultatOfficielPresent;

  /// `true` si la durée est illimitée.
  bool get illimitee => joursConservation == kConservationIllimitee;

  @override
  String toString() {
    final String duree = illimitee ? 'illimité' : '$joursConservation j';
    return 'ConservationCourse($cleIdentite, ${verdict.name}, '
        '$duree, $raison)';
  }
}

/// Une brique de décision, avec sa conclusion et son motif.
///
/// Sert la vérification ligne à ligne. Un `ConservationCourse` qui refuse une
/// suppression nomme **la** décision qui l'a refusée.
class DecisionElementaire {
  const DecisionElementaire({
    required this.regle,
    required this.conclutConserver,
    required this.motif,
  });

  /// Identifiant stable de la règle (ex. `« §5.1 — résultat officiel »`).
  final String regle;

  /// `true` si cette règle, à elle seule, impose la conservation.
  final bool conclutConserver;

  /// Motif mesuré, jamais une intention.
  final String motif;

  @override
  String toString() =>
      'DecisionElementaire($regle, ${conclutConserver ? "CONSERVER" : "neutre"})';
}

// ═══════════════════════════════════════════════════════════════════════════
//  5. LE SERVICE
// ═══════════════════════════════════════════════════════════════════════════

/// Lecture seule et qualification de la conservation des données `c56_*`.
///
/// ⚠️ AUCUNE ÉCRITURE. Voir l'en-tête du fichier.
class ConservationComparativeT0 {
  ConservationComparativeT0({
    required DepotSqlite depot,
    DateTime Function()? horloge,
  })  : _depot = depot,
        _horloge = horloge ?? (() => DateTime.now().toUtc());

  final DepotSqlite _depot;

  /// Point d'injection d'horloge, dans le style déjà retenu par
  /// `DeclencheurTemporelT10(horloge:)`. Permet une décision **reproductible**
  /// sans jamais modifier l'horloge système.
  final DateTime Function() _horloge;

  // ═══════════════════════════════════════════════════════════════════════
  //  5.1 · DÉCISION DE CONSERVATION
  // ═══════════════════════════════════════════════════════════════════════

  /// Qualifie la conservation d'une course, sans RIEN écrire.
  ///
  /// Les règles sont évaluées dans l'ordre de §5.1, et la PREMIÈRE qui impose
  /// la conservation gagne. L'ordre n'est pas cosmétique : « résultat officiel
  /// présent » doit primer sur toute règle de durée, sans quoi un pronostic
  /// avec résultat pourrait être déclaré supprimable par ancienneté — ce que
  /// la consigne interdit explicitement.
  Future<ConservationCourse> qualifierConservation(String cleIdentite) async {
    final List<DecisionElementaire> decisions = <DecisionElementaire>[];

    // ── Lecture de l'instantané A. Sans lui, aucune décision n'est fondée. ──
    final Map<String, Object?>? ligneA =
        await _lireLignePronosticInitial(cleIdentite);
    if (ligneA == null) {
      decisions.add(const DecisionElementaire(
        regle: '§5.6 — référence IA initiale',
        conclutConserver: true,
        motif: 'aucun instantané T₀ : rien n\'est qualifié, rien n\'est '
            'supprimé. Aucune référence n\'est reconstruite.',
      ));
      return ConservationCourse(
        cleIdentite: cleIdentite,
        cleCourse: '',
        verdict: ConservationVerdict.conserver,
        joursConservation: kConservationIllimitee,
        raison: 'instantané T₀ absent — conservation par défaut (§5.6)',
        reference: EtatReferenceInitiale.manquante,
        situation: null,
        verrouillage: VerdictVerrouillage.indeterminate,
        resultatOfficielPresent: false,
        ageJours: null,
        decisions: decisions,
      );
    }

    final String cleCourse = (ligneA['cle_course'] as String?) ?? '';
    final String? instantT0Iso = ligneA['instant_t0'] as String?;
    final DateTime? instantT0 = _parser(instantT0Iso);
    final int? ageJours =
        instantT0 == null ? null : _horloge().difference(instantT0).inDays;

    // ── État de la référence : lecture de l'intégrité, sans reconstruction. ──
    final EtatReferenceInitiale reference =
        await _qualifierReference(cleIdentite);

    // ── Résultat officiel : jonction par IDENTITÉ, jamais par supposition.
    //
    //   ⚠️ Deux sources distinctes portent un résultat officiel :
    //     (a) `pronostics.resultat_officiel` — colonne texte ;
    //     (b) `c56_pronostic_initial.arrivee_groupes` — copie de l'arrivée
    //         connue au moment de T₀.
    //   Elles sont lues SÉPARÉMENT et jamais confondues : (b) peut être
    //   renseignée à T₀ par un rejeu, sans qu'un résultat officiel définitif
    //   ait été enregistré. Seule la présence d'une arrivée exploitable est
    //   retenue, et elle est PUBLIÉE telle quelle.
    final bool resultatParArrivee =
        (ligneA['arrivee_groupes'] as String?)?.trim().isNotEmpty ?? false;
    final bool resultatParPronostics =
        await _existeResultatOfficielPour(cleIdentite);
    final bool resultatOfficielPresent =
        resultatParArrivee || resultatParPronostics;

    // ── RÈGLE 1 (§5.1) : pronostic final AVEC résultat officiel ⇒ ILLIMITÉ. ──
    //
    //   ⚠️ PRIME sur toute règle de durée. La consigne est explicite :
    //      « Les pronostics possédant un résultat officiel ne doivent jamais
    //       être supprimés automatiquement en raison de leur ancienneté. »
    if (resultatOfficielPresent) {
      decisions.add(DecisionElementaire(
        regle: '§5.1 — pronostic final AVEC résultat officiel',
        conclutConserver: true,
        motif: 'résultat officiel présent '
            '(${resultatParArrivee ? 'arrivée enregistrée' : ''}'
            '${resultatParArrivee && resultatParPronostics ? " + " : ""}'
            '${resultatParPronostics ? "ligne pronostics" : ""}) : '
            'durée ILLIMITÉE, aucune suppression par ancienneté possible.',
      ));

      final SituationComparaison situation =
          await _qualifierSituation(cleIdentite, ligneA);
      final VerdictVerrouillage verrou =
          await _qualifierVerrouillage(cleIdentite);

      return ConservationCourse(
        cleIdentite: cleIdentite,
        cleCourse: cleCourse,
        verdict: ConservationVerdict.conserver,
        joursConservation: kConservationIllimitee,
        raison: 'résultat officiel présent — conservation illimitée (§5.1)',
        reference: reference,
        situation: situation,
        verrouillage: verrou,
        resultatOfficielPresent: true,
        ageJours: ageJours,
        decisions: decisions,
      );
    }

    decisions.add(const DecisionElementaire(
      regle: '§5.1 — pronostic final AVEC résultat officiel',
      conclutConserver: false,
      motif: 'aucun résultat officiel rattaché : la durée illimitée ne '
          's\'applique pas.',
    ));

    // ── RÈGLE 2 (§5.6) : référence initiale manquante ou non intègre ────────
    //
    //   On ne supprime pas ce qu'on ne peut pas comparer. Une référence
    //   initiale absente rendrait la comparaison A/B impossible : conserver est
    //   la seule décision qui préserve la possibilité de comparer plus tard,
    //   et §5.6 interdit formellement de la reconstruire.
    if (reference != EtatReferenceInitiale.disponible) {
      decisions.add(DecisionElementaire(
        regle: '§5.6 — référence IA initiale',
        conclutConserver: true,
        motif: 'référence initiale ${reference.name} : la comparaison A/B '
            'est impossible, donc la conservation prime (§5.6 interdit toute '
            'reconstruction rétroactive).',
      ));

      final SituationComparaison situation =
          await _qualifierSituation(cleIdentite, ligneA);
      final VerdictVerrouillage verrou =
          await _qualifierVerrouillage(cleIdentite);

      return ConservationCourse(
        cleIdentite: cleIdentite,
        cleCourse: cleCourse,
        verdict: ConservationVerdict.conserver,
        joursConservation: kConservationIllimitee,
        raison: 'référence initiale ${reference.name} — conservation par '
            'défaut (§5.6)',
        reference: reference,
        situation: situation,
        verrouillage: verrou,
        resultatOfficielPresent: false,
        ageJours: ageJours,
        decisions: decisions,
      );
    }

    decisions.add(const DecisionElementaire(
      regle: '§5.6 — référence IA initiale',
      conclutConserver: false,
      motif: 'référence initiale intègre : la conservation n\'est pas imposée '
          'par cette règle.',
    ));

    // ── RÈGLE 3 (§5.1) : pronostic final SANS résultat officiel ⇒ 90 jours ──
    //
    //   ⚠️ L'âge est INCONNU ⇒ CONSERVER. On ne supprime jamais sur une
    //      ancienneté non mesurée (« le doute conserve »).
    final SituationComparaison situation =
        await _qualifierSituation(cleIdentite, ligneA);

    // §5.5 : une course annulée n'entre dans aucune statistique de
    // performance. Elle n'est pour autant PAS supprimée sur cette base : le
    // §5.1 ne prévoit aucune règle de suppression pour elle.
    if (situation == SituationComparaison.courseAnnulee) {
      decisions.add(const DecisionElementaire(
        regle: '§5.5 — course annulée',
        conclutConserver: true,
        motif: 'course annulée : aucune comparaison de performance n\'est '
            'possible, et §5.1 ne prévoit aucune suppression sur ce motif.',
      ));
    }

    final VerdictVerrouillage verrou = await _qualifierVerrouillage(cleIdentite);

    if (ageJours == null) {
      decisions.add(const DecisionElementaire(
        regle: '§5.1 — pronostic final SANS résultat officiel (90 j)',
        conclutConserver: true,
        motif: 'ancienneté NON MESURABLE (instant T₀ illisible) : aucune '
            'suppression n\'est fondée sur une ancienneté inconnue.',
      ));
      return ConservationCourse(
        cleIdentite: cleIdentite,
        cleCourse: cleCourse,
        verdict: ConservationVerdict.conserver,
        joursConservation: kConservationIllimitee,
        raison: 'ancienneté non mesurable — conservation par défaut',
        reference: reference,
        situation: situation,
        verrouillage: verrou,
        resultatOfficielPresent: false,
        ageJours: null,
        decisions: decisions,
      );
    }

    final bool auDelaDe90 =
        ageJours > kConservationPronosticSansResultatJours;
    decisions.add(DecisionElementaire(
      regle: '§5.1 — pronostic final SANS résultat officiel (90 j)',
      conclutConserver: !auDelaDe90,
      motif: 'âge mesuré = $ageJours jour(s), seuil = '
          '$kConservationPronosticSansResultatJours jour(s) : '
          '${auDelaDe90 ? "au-delà du seuil" : "dans la fenêtre de conservation"}.',
    ));

    final bool conserver = !auDelaDe90 ||
        situation == SituationComparaison.courseAnnulee;

    return ConservationCourse(
      cleIdentite: cleIdentite,
      cleCourse: cleCourse,
      verdict: conserver
          ? ConservationVerdict.conserver
          : ConservationVerdict.supprimableSelonRegle,
      joursConservation: kConservationPronosticSansResultatJours,
      raison: conserver
          ? 'sans résultat officiel, âge $ageJours ≤ '
              '$kConservationPronosticSansResultatJours j (§5.1)'
          : 'sans résultat officiel, âge $ageJours > '
              '$kConservationPronosticSansResultatJours j (§5.1) — '
              'suppression ADMISE, non exécutée par ce service',
      reference: reference,
      situation: situation,
      verrouillage: verrou,
      resultatOfficielPresent: false,
      ageJours: ageJours,
      decisions: decisions,
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  5.2 · TRANSITIONS ET HISTORIQUE RÉSUMÉ (§5.3) — UN SEUL OBJET
  // ═══════════════════════════════════════════════════════════════════════

  /// Reconstruit les transitions A → B pour TOUS les partants d'une course,
  /// en **lisant** les états déjà persistés. Aucun recalcul.
  ///
  /// ⚠️ Le classement B retenu est celui de la DERNIÈRE actualisation
  ///    enregistrée — `PersistanceActualisationT0.relireDerniere`, jamais une
  ///    reconstruction depuis l'horloge ni depuis un état A modifié.
  ///
  /// Les états A et B proviennent de sources distinctes et **jamais
  /// recalculées** : A vient de `c56_pronostic_initial` (immuable), B de
  /// `c56_actualisation` (immuable après écriture).
  ///
  /// Rend une liste VIDE si l'un des deux états manque : on ne fabrique aucune
  /// transition à partir d'un état incomplet.
  Future<List<TransitionCheval>> transitions(String cleIdentite) async {
    final InstantaneT0? a = await _lireInstantaneA(cleIdentite);
    if (a == null) return const <TransitionCheval>[];

    final Map<String, Object?>? brutB =
        await PersistanceActualisationT0(_depot).relireDerniere(cleIdentite);
    if (brutB == null) return const <TransitionCheval>[];

    final Map<String, Object?>? contenu = _map(brutB['contenu']);
    if (contenu == null) return const <TransitionCheval>[];

    final DateTime? instantReference =
        _parser(brutB['instant_actualisation'] as String?);
    if (instantReference == null) return const <TransitionCheval>[];

    // ── Classement et scores de A, tels que PERSISTÉS. ────────────────────
    final Map<String, int> rangA = <String, int>{
      for (final ScoreNormaliseT0 s in a.normalises) s.numero: s.rangInitial,
    };
    final Map<String, double> scoreA = <String, double>{
      for (final ScoreNormaliseT0 s in a.normalises) s.numero: s.scoreNormalise,
    };

    // ── Classement et scores de B, tels que PERSISTÉS. ────────────────────
    final Map<String, double> scoreB = <String, double>{};
    for (final Object? o in (contenu['scores'] as List?) ?? const <Object?>[]) {
      final Map<String, Object?>? m = _map(o);
      if (m == null) continue;
      final Object? n = m['numero'];
      final Object? s = m['score_normalise'];
      if (n is String && s is num) scoreB[n] = s.toDouble();
    }

    final List<String> classementB =
        ((contenu['classement'] as List?) ?? const <Object?>[])
            .whereType<String>()
            .toList(growable: false);
    final Map<String, int> rangB = <String, int>{
      for (int i = 0; i < classementB.length; i++) classementB[i]: i + 1,
    };

    // ── Contexte COMMUN à toutes les transitions de cette course. ─────────
    //
    //   ⚠️ Sans lui, un déplacement purement mécanique serait INVISIBLE : on
    //      ne saurait pas qu'un partant est entré ou sorti du champ.
    final Set<String> numerosA = a.champ.numerosAnalyses.toSet();
    final Set<String> numerosB = scoreB.keys.toSet();
    final List<String> entres = numerosB.difference(numerosA).toList()..sort();
    final List<String> sortis = numerosA.difference(numerosB).toList()..sort();
    final bool champEvolue = entres.isNotEmpty || sortis.isNotEmpty;

    final Map<String, Object?> contexte = <String, Object?>{
      'champ_evolue': champEvolue,
      'nombre_partants_a': a.champ.nombrePartants,
      'nombre_partants_b': contenu['nombre_partants'],
      'numeros_entres': entres,
      'numeros_sortis': sortis,
      'cle_embarquee_b': contenu['champ_evolue'],
    };

    // ── Transitions : union des partants de A et de B. ────────────────────
    //
    //   Un partant de A absent de B n'est PAS ignoré : il est une transition
    //   à part entière (sortie du champ), dont la cause est mécanique.
    final Set<String> tous = <String>{...numerosA, ...numerosB};
    final List<String> ordonnes = tous.toList()
      ..sort((String x, String y) => _comparerNumeros(x, y));

    final List<TransitionCheval> out = <TransitionCheval>[];
    for (final String numero in ordonnes) {
      final int? rA = rangA[numero];
      final int? rB = rangB[numero];
      final double? sA = scoreA[numero];
      final double? sB = scoreB[numero];

      final CauseTransition cause = _qualifierCause(
        rangA: rA,
        rangB: rB,
        scoreA: sA,
        scoreB: sB,
        champEvolue: champEvolue,
      );

      out.add(TransitionCheval(
        cleIdentite: a.cleIdentite,
        cleCourse: a.cleCourse,
        numero: numero,
        instantT0: a.instantT0,
        instantReference: instantReference,
        rangA: rA,
        rangB: rB,
        scoreA: sA,
        scoreB: sB,
        cause: cause,
        justification: _justifier(
          cause: cause,
          numero: numero,
          rangA: rA,
          rangB: rB,
          scoreA: sA,
          scoreB: sB,
          champEvolue: champEvolue,
          entres: entres,
          sortis: sortis,
        ),
        contexte: contexte,
      ));
    }
    return out;
  }

  /// Sérialise les transitions d'une course sous forme d'une liste de cartes
  /// JSON — la forme « historique résumé » de §5.3.
  ///
  /// ⚠️ Cette sérialisation ne persiste RIEN : elle rend la transition
  ///    **vérifiable** et **transportable**. L'écriture éventuelle relève de
  ///    `PersistanceActualisationT0`, qui a déjà persisté les états dont ces
  ///    transitions sont dérivées.
  Future<List<Map<String, Object?>>> historiqueResume(
    String cleIdentite,
  ) async {
    final List<TransitionCheval> t = await transitions(cleIdentite);
    return <Map<String, Object?>>[
      for (final TransitionCheval x in t) x.toJson(),
    ];
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  5.3 · QUALIFICATION DE LA SITUATION (§5.5)
  // ═══════════════════════════════════════════════════════════════════════

  Future<SituationComparaison> _qualifierSituation(
    String cleIdentite,
    Map<String, Object?> ligneA,
  ) async {
    // 1. Course annulée : lue sur `statut_course`, JAMAIS déduite.
    final String? statut = (ligneA['statut_course'] as String?)?.toLowerCase();
    if (statut != null &&
        (statut.contains('annul') || statut == 'a' || statut.contains('cancel'))) {
      return SituationComparaison.courseAnnulee;
    }

    // 2. Aucune donnée PMU : aucune référence externe n'a été acquise.
    final int nbReferences = await _compter(
      'c56_reference_externe',
      cleIdentite,
    );
    if (nbReferences == 0) return SituationComparaison.sansDonneesPmu;

    // 3. Des données PMU existent : l'actualisation finale a-t-elle eu lieu ?
    final int nbActualisations = await _compter(
      'c56_actualisation',
      cleIdentite,
    );
    if (nbActualisations == 0) {
      //   ⚠️ Ne PAS confondre avec « aucune évolution » : des données PMU
      //      existent mais n'ont pas été exploitées.
      return SituationComparaison.actualisationNonRealisee;
    }

    // 4. Une actualisation existe : le classement a-t-il bougé ?
    final InstantaneT0? a = await _lireInstantaneA(cleIdentite);
    if (a == null) return SituationComparaison.actualisationNonRealisee;

    final Map<String, Object?>? brutB =
        await PersistanceActualisationT0(_depot).relireDerniere(cleIdentite);
    final Map<String, Object?>? contenu =
        brutB == null ? null : _map(brutB['contenu']);
    if (contenu == null) return SituationComparaison.actualisationNonRealisee;

    final List<String> classementB =
        ((contenu['classement'] as List?) ?? const <Object?>[])
            .whereType<String>()
            .toList(growable: false);
    final List<String> classementA = <String>[
      for (final ScoreNormaliseT0 s in (a.normalises.toList()
        ..sort((ScoreNormaliseT0 x, ScoreNormaliseT0 y) =>
            x.rangInitial.compareTo(y.rangInitial))))
        s.numero,
    ];

    final bool identique = classementA.length == classementB.length &&
        <int>[
          for (int i = 0; i < classementA.length; i++)
            if (classementA[i] != classementB[i]) i,
        ].isEmpty;

    return identique
        ? SituationComparaison.analyseSansEvolution
        : SituationComparaison.analyseAvecEvolution;
  }

  /// Qualifie le verrouillage T−10 d'une course — ARB-53.
  ///
  /// ★ QUATRE ISSUES, DÉRIVÉES DES SEULES DONNÉES CONSERVÉES.
  ///
  ///   ① une ligne `c56_verrou` existe :
  ///        · `instant_verrouillage ≤ cible_t10`  → [VerdictVerrouillage.poseNormale] ;
  ///        · `instant_verrouillage >  cible_t10`  → [VerdictVerrouillage.poseRetardee] ;
  ///        · l'un des deux instants est illisible → [VerdictVerrouillage.indeterminate]
  ///          (on ne devine JAMAIS un instant de verrouillage).
  ///   ② aucune ligne :
  ///        · départ connu ET `cible_t10` révolue → [VerdictVerrouillage.manquee] ;
  ///        · sinon (T−10 pas encore atteint, ou départ inexploitable)
  ///          → [VerdictVerrouillage.indeterminate].
  ///
  /// ⚠️ Ce service ne MODIFIE rien : il lit, il qualifie. Aucun verrou n'est
  ///    posé, aucun pronostic n'est reconstruit, aucune donnée historique n'est
  ///    réécrite. Voir ARB-53 §53.3.
  Future<VerdictVerrouillage> _qualifierVerrouillage(String cleIdentite) async {
    final List<Map<String, Object?>> lignes =
        await _depot.requeteBruteParametree(
      'SELECT v.etat, v.cible_t10, v.instant_verrouillage '
      'FROM c56_verrou v '
      'JOIN c56_pronostic_initial p ON p.id = v.id_pronostic_initial '
      'WHERE p.cle_identite = ? LIMIT 1',
      <Object?>[cleIdentite],
    );

    // ── ① AUCUN VERROU : « manquée » seulement si T−10 est RÉVOLU. ────────
    if (lignes.isEmpty) {
      return _qualifierAbsenceDeVerrou(cleIdentite);
    }

    final Map<String, Object?> l = lignes.first;
    final String? etat = (l['etat'] as String?)?.toLowerCase();

    //   ⚠️ Le retard N'EST PAS masqué. `[MESURÉ — LOT 2]` : aucune garde-fou
    //      n'existe dans le code, donc `instant_verrouillage` peut être très
    //      postérieur à `cible_t10`. On le constate, on ne le juge pas ici.
    final DateTime? cible = _parser(l['cible_t10'] as String?);
    final DateTime? pose = _parser(l['instant_verrouillage'] as String?);
    if (cible == null || pose == null) {
      //   Aucun instant de verrouillage n'est INVENTÉ. Si le libellé d'état
      //   atteste d'une pose mais que l'instant manque, la qualification
      //   reste INDÉTERMINÉE : on ne peut pas dire si la pose était à l'heure.
      return VerdictVerrouillage.indeterminate;
    }
    if (etat == null || etat.trim().isEmpty) {
      //   Un verrou SANS état lisible n'est pas qualifiable : la qualification
      //   exige l'état, et une chaîne vide n'est pas un état.
      return VerdictVerrouillage.indeterminate;
    }

    //   Une pose APRÈS la cible est un retard : publié comme tel, et DISTINCT
    //   d'un verrou manqué.
    return pose.isAfter(cible)
        ? VerdictVerrouillage.poseRetardee
        : VerdictVerrouillage.poseNormale;
  }

  /// Aucune ligne `c56_verrou` : distinguer « manquée » d'« indéterminée ».
  ///
  /// ★ LA SEULE CHOSE QUI AUTORISE À DIRE « MANQUÉE » EST QUE T−10 SOIT PASSÉ.
  ///   On lit donc l'heure de départ conservée dans `c56_pronostic_initial`,
  ///   et on la compare à l'horloge du service. Aucune heure n'est inventée :
  ///   si `heure_depart` est absente ou inexploitable, la réponse est
  ///   [VerdictVerrouillage.indeterminate] — jamais [VerdictVerrouillage.manquee].
  Future<VerdictVerrouillage> _qualifierAbsenceDeVerrou(
    String cleIdentite,
  ) async {
    final List<Map<String, Object?>> lignes =
        await _depot.requeteBruteParametree(
      'SELECT heure_depart FROM c56_pronostic_initial '
      'WHERE cle_identite = ? LIMIT 1',
      <Object?>[cleIdentite],
    );
    if (lignes.isEmpty) return VerdictVerrouillage.indeterminate;

    final DateTime? depart = _parser(lignes.first['heure_depart'] as String?);
    if (depart == null) return VerdictVerrouillage.indeterminate;

    //   `cible_t10 = depart − kFenetreVerrouillageT10`. La constante est
    //   RÉUTILISÉE, jamais recopiée : une seconde valeur de 10 minutes
    //   créerait une seconde vérité du verrouillage.
    final DateTime cible = depart.subtract(kFenetreVerrouillageT10);

    //   T−10 est révolu ⇒ la clôture ÉTAIT due et n'a pas eu lieu.
    //   T−10 n'est pas encore atteint ⇒ attente normale, donc INDÉTERMINÉ.
    return _horloge().isAfter(cible)
        ? VerdictVerrouillage.manquee
        : VerdictVerrouillage.indeterminate;
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  5.4 · OUTILS INTERNES
  // ═══════════════════════════════════════════════════════════════════════

  /// Cause individuelle, mesurée exclusivement sur les données conservées.
  ///
  /// ⚠️ AUCUNE règle mathématique n'est appliquée ici : c'est une
  ///    CLASSIFICATION de ce que les données montrent, destinée à être
  ///    vérifiable. L'attribution d'une aura (É8) est un autre travail.
  static CauseTransition _qualifierCause({
    required int? rangA,
    required int? rangB,
    required double? scoreA,
    required double? scoreB,
    required bool champEvolue,
  }) {
    // Départ ou arrivée dans le champ : la causalité individuelle n'est pas
    // établie par les scores seuls.
    if (rangA == null || rangB == null) {
      return CauseTransition.deplacementMecanique;
    }
    final bool scoreDifferent =
        scoreA != null && scoreB != null && (scoreB - scoreA).abs() > 1e-10;
    final bool rangDifferent = rangA != rangB;

    if (!scoreDifferent && !rangDifferent) return CauseTransition.nonDeterminee;
    if (!scoreDifferent && rangDifferent) {
      // Score inchangé, rang changé : le déplacement ne vient PAS du cheval.
      return CauseTransition.deplacementMecanique;
    }
    if (scoreDifferent && !rangDifferent) {
      return CauseTransition.scoreSansEffetSurRang;
    }
    // Score ET rang ont bougé. On ne conclut à une causalité individuelle que
    // si le champ est STABLE : avec un champ modifié, l'attribution serait
    // indémontrable.
    return champEvolue
        ? CauseTransition.nonDeterminee
        : CauseTransition.variationIndividuelle;
  }

  static String _justifier({
    required CauseTransition cause,
    required String numero,
    required int? rangA,
    required int? rangB,
    required double? scoreA,
    required double? scoreB,
    required bool champEvolue,
    required List<String> entres,
    required List<String> sortis,
  }) {
    final String champs = champEvolue
        ? 'champ MODIFIÉ (entrés: ${entres.isEmpty ? "—" : entres.join(",")} ; '
            'sortis: ${sortis.isEmpty ? "—" : sortis.join(",")})'
        : 'champ STABLE';
    final String rangs = 'rang $rangA → $rangB';
    final String scores = 'score '
        '${scoreA == null ? "—" : scoreA.toStringAsFixed(6)} → '
        '${scoreB == null ? "—" : scoreB.toStringAsFixed(6)}';

    switch (cause) {
      case CauseTransition.variationIndividuelle:
        return 'Cheval #$numero : $scores ET $rangs, $champs. Le score a '
            'bougé et le rang a suivi dans le même sens, à champ constant : '
            'la variation est individuelle et démontrée par les données '
            'conservées.';
      case CauseTransition.deplacementMecanique:
        if (rangA == null || rangB == null) {
          return 'Cheval #$numero : présent dans un seul des deux états '
              '($rangs). La causalité individuelle n\'est pas établie : le '
              'mouvement relève du champ, pas du cheval.';
        }
        return 'Cheval #$numero : $scores (INCHANGÉ) et $rangs, $champs. '
            'Le score n\'a pas bougé : le déplacement de rang est MÉCANIQUE, '
            'imputable au mouvement d\'autres partants ou au champ.';
      case CauseTransition.scoreSansEffetSurRang:
        return 'Cheval #$numero : $scores ET $rangs, $champs. Le score a bougé '
            'mais le rang est inchangé : aucun effet sur le classement.';
      case CauseTransition.nonDeterminee:
        return 'Cheval #$numero : $scores, $rangs, $champs. Les données '
            'conservées n\'établissent pas la causalité individuelle : '
            'aucune cause n\'est attribuée.';
    }
  }

  Future<InstantaneT0?> _lireInstantaneA(String cleIdentite) async {
    final List<Map<String, Object?>> lignes =
        await _depot.requeteBruteParametree(
      'SELECT contenu FROM c56_pronostic_initial WHERE cle_identite = ? LIMIT 1',
      <Object?>[cleIdentite],
    );
    if (lignes.isEmpty) return null;
    final Map<String, Object?>? c = _map(lignes.first['contenu']);
    if (c == null) return null;
    try {
      //   ⚠️ On relit par la FABRIQUE de production : aucune reconstruction
      //      manuelle ne pourrait diverger du format persisté.
      return InstantaneT0.fromJson(c.cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Object?>?> _lireLignePronosticInitial(
    String cleIdentite,
  ) async {
    final List<Map<String, Object?>> lignes =
        await _depot.requeteBruteParametree(
      'SELECT cle_course, instant_t0, arrivee_groupes, statut_course, '
      'empreinte, contenu FROM c56_pronostic_initial '
      'WHERE cle_identite = ? LIMIT 1',
      <Object?>[cleIdentite],
    );
    return lignes.isEmpty ? null : lignes.first;
  }

  /// Un résultat officiel existe-t-il pour cette course ?
  ///
  /// ══ POURQUOI LA JONCTION NE PORTE PAS SUR `cle_course` ═══════════════════
  ///
  ///   `[MESURÉ — ce tour]` Le rapprochement par `cle_course` est **FAUX**, et
  ///   il est faux pour deux raisons cumulatives mesurées sur le dépôt :
  ///
  ///   ① `cle_course` n'est PAS `R{nR}C{nC}_{date}` : c'est un condensé
  ///      `co_<16 hex>` (`identifiants.dart:177`) calculé sur
  ///      `date|R|C|hippodrome`. La documentation de `IdentiteCoursePmu.courseKey`
  ///      décrit une AUTRE clé (`R{numR}C{numC}_{ddmmyyyy}`), qui est celle de
  ///      `TrackedCourse`, pas celle de `pronostics.cle_course`.
  ///
  ///   ② Les deux producteurs n'appellent PAS `cleCourse` avec les mêmes
  ///      arguments. Mesure : `c56_pronostic_initial.cle_course` vaut
  ///      `co_fc46bf4d5fef661f` (hippodrome OMIS, via
  ///      `adaptateur_identite_t0`) tandis que `pronostics.cle_course` vaut
  ///      `co_aabb66e661f86294` (hippodrome « VINCENNES » fourni, via
  ///      `DepotPronosticsExternes._cleCourse`). **Pour la MÊME course, les
  ///      deux clés diffèrent.** Une jointure sur `cle_course` ne peut donc
  ///      jamais rien rattacher.
  ///
  ///   Le patron CORRECT est celui DÉJÀ employé en production par
  ///   `PurgePronosticsSqlite` (`purge_pronostics_sqlite.dart:1680-1707`) :
  ///   on passe par les trois composantes `(date, réunion, course)`, lues dans
  ///   le `contenu` de la ligne `pronostics` par `identiteDepuisContenu`, puis
  ///   on reconstruit `cleCourseIdentite` — la clé de RAPPROCHEMENT validée.
  ///   Aucun algorithme n'est réécrit ici : les deux fonctions sont appelées.
  Future<bool> _existeResultatOfficielPour(String cleIdentite) async {
    if (cleIdentite.trim().isEmpty) return false;

    //   On ne lit QUE les lignes qui portent un résultat (index disponible),
    //   et on s'arrête dès qu'une identité concorde.
    final List<Map<String, Object?>> lignes =
        await _depot.requeteBruteParametree(
      'SELECT contenu FROM pronostics WHERE resultat_officiel IS NOT NULL',
      const <Object?>[],
    );
    if (lignes.isEmpty) return false;

    for (final Map<String, Object?> ligne in lignes) {
      final Object? brut = ligne['contenu'];
      if (brut is! String || brut.trim().isEmpty) continue;

      //   ⚠️ Le `contenu` est lu TEL QUEL, jamais resérialisé : une
      //      resérialisation peut différer d'un octet et produire une
      //      identité qui ne correspond à rien (avertissement reproduit de
      //      `PurgePronosticsSqlite._identiteDepuisCandidat`).
      //
      //   Le type de retour est `IdentiteCoursePmu?` : il est déclaré, jamais
      //   supposé. Aucun `dynamic` n'est introduit.
      final IdentiteCoursePmu? identite = identiteDepuisContenu(brut);
      if (identite == null) continue;

      //   `IdentiteCoursePmu` n'expose ni `dateIso` ni formateur : on lit ses
      //   trois composantes TYPÉES et on reconstruit la date ISO à partir de
      //   ses entiers, sans passer par une locale ni par `toString()`.
      final String dateIso = _isoDepuisIdentite(identite);
      if (dateIso.isEmpty) continue;

      final String candidate = cleCourseIdentite(
        dateCourse: dateIso,
        reunion: identite.numReunion,
        course: identite.numCourse,
      );
      if (candidate == cleIdentite) return true;
    }
    return false;
  }

  /// `AAAA-MM-JJ` depuis les composantes entières d'une identité PMU.
  ///
  /// ⚠️ Aucune locale, aucun `toString()` de `DateTime` : le format est
  ///    construit à la main pour être identique à celui de
  ///    `cleCourseIdentite` (`identifiants.dart:212`).
  static String _isoDepuisIdentite(IdentiteCoursePmu identite) {
    final int annee = identite.date.year;
    final int mois = identite.date.month;
    final int jour = identite.date.day;
    return '${annee.toString().padLeft(4, '0')}-'
        '${mois.toString().padLeft(2, '0')}-'
        '${jour.toString().padLeft(2, '0')}';
  }

  Future<int> _compter(String table, String cleIdentite) async {
    //   ⚠️ `table` n'est JAMAIS une entrée utilisateur : les deux seules
    //      valeurs sont des littéraux de ce fichier.
    final List<Map<String, Object?>> lignes =
        await _depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM $table t '
      'JOIN c56_pronostic_initial p ON p.id = t.id_pronostic_initial '
      'WHERE p.cle_identite = ?',
      <Object?>[cleIdentite],
    );
    return ((lignes.first['n'] as num?) ?? 0).toInt();
  }

  /// Qualifie la référence initiale SANS rien reconstruire.
  ///
  /// ══ POURQUOI ON PASSE PAR `PersistanceT0.relire()` ════════════════════════
  ///
  ///   `[MESURÉ — ce tour]` La version précédente n'appelait que
  ///   `InstantaneT0.integre()`, qui recalcule l'empreinte **depuis le contenu
  ///   JSON** (`instantane_t0.dart:384`). Ce contrôle ne voit donc JAMAIS les
  ///   colonnes de la ligne ni les tables ENFANTS. Mesure : après
  ///   `UPDATE c56_score_brut SET score_brut = 999.0`, `integre()` rendait
  ///   toujours `true` et la référence était déclarée « disponible » alors que
  ///   la base portait une valeur fausse.
  ///
  ///   `PersistanceT0.relire()` est le contrôle de PRODUCTION qui couvre ce
  ///   cas : il enchaîne ① désérialisabilité, ② empreinte de contenu,
  ///   ③ `_verifierCoherenceColonnes` — qui confronte les colonnes de la ligne
  ///   ET les lignes enfants (`c56_score_brut`, `c56_parametre_fige`, …) au
  ///   contenu relu. Son propre commentaire cite exactement ce scénario
  ///   (`persistance_t0.dart:556-566`).
  ///
  ///   ⚠️ Aucune réparation, aucune reconstruction : une `StateError` est
  ///      TRADUITE en `nonIntegre` et PUBLIÉE. Le `null` (identité absente)
  ///      reste `manquante` — l'appelant a déjà vérifié la ligne, donc un
  ///      `null` ici signale une course qui a disparu entre deux lectures.
  Future<EtatReferenceInitiale> _qualifierReference(
    String cleIdentite,
  ) async {
    try {
      final InstantaneT0? i =
          await PersistanceT0(_depot).relire(cleIdentite);
      if (i == null) return EtatReferenceInitiale.manquante;
      return EtatReferenceInitiale.disponible;
    } on StateError {
      //   Contenu illisible, empreinte divergente, colonnes incohérentes avec
      //   les tables enfants : la référence est REFUSÉE. Elle n'est jamais
      //   absorbée ni réparée.
      return EtatReferenceInitiale.nonIntegre;
    } catch (_) {
      //   Toute autre anomalie de lecture est traitée comme une corruption :
      //   le doute conserve, et une référence douteuse n'est pas « disponible ».
      return EtatReferenceInitiale.nonIntegre;
    }
  }

  static Map<String, Object?>? _map(Object? o) {
    if (o is Map) return o.cast<String, Object?>();
    if (o is String) {
      try {
        final Object? d = jsonDecode(o);
        if (d is Map) return d.cast<String, Object?>();
      } catch (_) {/* illisible ⇒ null, jamais une map fabriquée */}
    }
    return null;
  }

  static DateTime? _parser(String? iso) {
    if (iso == null) return null;
    return DateTime.tryParse(iso)?.toUtc();
  }

  /// Ordre des numéros : numérique si possible, lexical sinon.
  ///
  /// ⚠️ Un tri lexical pur placerait « 10 » avant « 2 » : le classement serait
  ///    faux et les transitions trompeuses.
  static int _comparerNumeros(String a, String b) {
    final int? ia = int.tryParse(a);
    final int? ib = int.tryParse(b);
    if (ia != null && ib != null) return ia.compareTo(ib);
    if (ia != null) return -1;
    if (ib != null) return 1;
    return a.compareTo(b);
  }

  /// Aucune constante de poids, de seuil ni de calibration n'est exposée : ce
  /// service n'en utilise aucune. `kLambdaT0` est seulement RAPPELÉ dans le
  /// contexte des transitions pour rendre λ vérifiable sans jointure.
  static double get lambdaRappel => kLambdaT0;
}

// ═══════════════════════════════════════════════════════════════════════════
//  6. SÉRIALISATION — une transition EST un enregistrement d'historique
// ═══════════════════════════════════════════════════════════════════════════

/// Version du format de l'historique résumé.
///
/// ⚠️ Versionner dès maintenant évite la tentation de « deviner » un ancien
///    format : un contenu sans cette clé est illisible, pas « ancien ».
const String kVersionHistoriqueResume = 'hist-v1';

extension TransitionChevalJson on TransitionCheval {
  /// Forme sérialisée d'une transition — l'« historique résumé » de §5.3.
  ///
  /// Contient exactement les dix informations exigées par la consigne du
  /// LOT 3 §6 : identité de course, identité du cheval, date et heure réelles,
  /// ancien et nouveau classement, variation de position, ancien et nouveau
  /// score, informations responsables, justification démontrée, contexte.
  Map<String, Object?> toJson() => <String, Object?>{
        'format': kVersionHistoriqueResume,
        'cle_identite': cleIdentite,
        'cle_course': cleCourse,
        'numero': numero,
        // « Date et heure RÉELLES du changement » : l'instant de référence B
        // est l'instant réel de l'actualisation, jamais un instant reconstruit.
        'instant_t0': instantT0.toUtc().toIso8601String(),
        'instant_reference': instantReference.toUtc().toIso8601String(),
        'rang_ancien': rangA,
        'rang_nouveau': rangB,
        'variation_position': variation,
        'score_ancien': scoreA,
        'score_nouveau': scoreB,
        'variation_score': variationScore,
        'cause': cause.name,
        'justification': justification,
        'contexte': contexte,
        'lambda': kLambdaT0,
      };
}
