// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 4
//  PANNEAU DES STATISTIQUES COMPARATIVES — PREMIER CONSOMMATEUR APPLICATIF
// ═══════════════════════════════════════════════════════════════════════════
///
///  RÔLE
///  ────
///  Rend RÉELLEMENT ACCESSIBLES à l'utilisateur les indicateurs comparatifs
///  produits par `StatistiquesComparatives`. Avant ce fichier, le service
///  existait, était testé, et n'avait AUCUN consommateur : ses statistiques
///  n'étaient consultables nulle part.
///
///  ── CE QUE CE PANNEAU N'EST PAS ───────────────────────────────────────────
///
///   • Il ne REMPLACE aucune statistique historique. Il s'ajoute sous la
///     section « Vos paris suivis » de l'onglet Statistiques, qui garde ses
///     propres calculs (`IaStats`, `IaMemoryService`) strictement intacts.
///   • Il ne touche PAS à l'apprentissage : il n'importe pas
///     `ia_memory_service.dart` en écriture, n'appelle aucun `enregistrer*`,
///     et ne modifie ni poids ni seuil ni calibration.
///   • Il n'écrit RIEN en base : lecture seule, comme le service qu'il pilote.
///   • Il ne relance PAS le moteur IA : aucun recalcul rétroactif.
///
///  ── LA DISTINCTION QUI GOUVERNE TOUT L'AFFICHAGE ─────────────────────────
///
///   · Une MESURE porte sur des états réellement conservés ;
///   · une SIMULATION porte sur des règles de pari et une mise identique,
///     appliquées à des rapports officiels RÉELLEMENT publiés ;
///   · un GAIN RÉELLEMENT ENCAISSÉ n'est pas calculé ici du tout.
///
///   Un libellé ambigu ferait passer une simulation pour un gain. Chaque
///   bloc porte donc son mot : « simulé ».
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';

import '../../data/connaissances/_adapters/depot_sqlite.dart';
import '../../data/connaissances/_adapters/pont_elo.dart';
import '../../services/conservation_comparative_t0.dart'
    show
        ConservationComparativeT0,
        ConservationCourse,
        SituationComparaison,
        VerdictVerrouillage;
import '../../services/mesure_m1_m2_m3.dart' show MesuresM1M2M3;
import '../../services/resultat_officiel_repository.dart'
    show IdentiteCoursePmu;
import '../../services/statistiques_comparatives.dart';

/// Une course retenue pour l'analyse comparative.
///
/// ═══════════════════════════════════════════════════════════════════════════
///  ★ LOT 3 — LA CLÉ PMU RÉSOLUE, ET POURQUOI ELLE EST INDISPENSABLE
///
///  `[MESURÉ]` : le panneau ne disposait que de `c56_pronostic_initial` et
///  transmettait sa colonne `cle_course` — un condensé `co_<16 hex>` — aux
///  services qui attendent la forme `R{réunion}C{course}_{ddmmyyyy}`
///  (`ArriveeOfficielleService`, `ResultatOfficielRepository`). Mesure :
///  `co_d77d1db067ebcbbc` contre `R7C14_10122026`. Aucun rapprochement n'était
///  possible, et le panneau annonçait « résultat officiel exploitable : 0 »
///  alors que le résultat AUTHENTIQUE était conservé.
///
///  [cleCoursePmu] porte donc la forme EXIGÉE par ces services, obtenue par
///  [IdentiteCoursePmu.courseKey] APRÈS rapprochement par `cleCourseIdentite`.
///  Elle n'est JAMAIS déduite de [cleCourse] : les deux conventions ne sont pas
///  convertibles l'une en l'autre, et prétendre le contraire serait la
///  troisième convention que la consigne interdit.
///
///  `null` ⇒ l'identité PMU n'a PAS été établie. Ce n'est pas « pas de
///  résultat » : c'est « on ne sait pas à quelle course PMU cela correspond ».
///  [motifRapprochement] nomme la cause, et l'indisponibilité est PUBLIÉE.
/// ═══════════════════════════════════════════════════════════════════════════
class _CourseCandidate {
  _CourseCandidate({
    required this.cleIdentite,
    required this.cleCourse,
    required this.cleCoursePmu,
    required this.motifRapprochement,
    required this.identite,
  });

  final String cleIdentite;

  /// Colonne `c56_pronostic_initial.cle_course` — conservée pour l'audit, JAMAIS
  /// transmise aux services PMU.
  final String cleCourse;

  /// La forme `R{réunion}C{course}_{ddmmyyyy}`, ou `null` si non rapprochable.
  final String? cleCoursePmu;

  /// Motif de la résolution, publié tel quel en cas d'absence.
  final MotifRapprochementIdentite motifRapprochement;

  /// L'identité TYPÉE, quand elle existe.
  ///
  /// ⚠️ `null` signifie « aucune identité PMU établie », jamais « identité
  ///    inconnue mais probablement celle-ci ». Les services qui acceptent une
  ///    `IdentiteCoursePmu` reçoivent CETTE valeur, jamais une reconstruction
  ///    depuis [cleCourse].
  final IdentiteCoursePmu? identite;

  bool get identiteResolue => identite != null;

  /// Résolution publiée : identité ET motif, cohérents entre eux.
  ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
      get resolution => (identite: identite, motif: motifRapprochement);
}

/// ★ D1 — LA COMPARAISON DE SIMULATIONS, SUR IDENTITÉS APPARIÉES.
///
/// POURQUOI CETTE CLASSE EXISTE
/// ────────────────────────────
///   La version du commit `d0b5859` simulait DEUX FOIS `b.classement` : une fois
///   en Simple Gagnant, une fois en Quinté+. Elle n'exécutait AUCUNE simulation
///   sur `s.classement`. Le bloc intitulé « Simulation comparative » ne
///   comparait donc pas deux pronostics : il comparait deux TYPES DE PARI
///   appliqués au MÊME pronostic. C'est le défaut D1.
///
/// CE QUE LA COMPARAISON EXIGE
/// ───────────────────────────
///   Les deux bilans comparés portent sur les MÊMES `cle_identite`. Une course
///   simulable d'un seul côté est ÉCARTÉE de la comparaison, avec son motif.
///   Deux populations de même CARDINALITÉ ne sont pas appariées pour autant :
///   seule l'identité fait foi.
///
/// ⚠️ AUCUN SECOND MOTEUR DE CALCUL. Les deux côtés passent par
///    `StatistiquesComparatives.simulerPari()` et `agreger()`, donc par
///    `resoudreGainTicketDepuisDonnees` et les rapports PMU authentiques.
class _ComparaisonSimulations {
  _ComparaisonSimulations({
    required this.libelleTypePari,
    required this.profondeur,
    required this.bilanIAInitiale,
    required this.bilanIAPmu,
    required this.nbIdentitesExaminees,
    required this.nbIdentitesAppariees,
    required this.nbExcluesIAInitialeSeule,
    required this.nbExcluesIAPmuSeule,
    required this.nbExcluesDesDeuxCotes,
    required this.motifsExclusionIAInitialeSeule,
    required this.motifsExclusionIAPmuSeule,
  });

  final String libelleTypePari;
  final int profondeur;

  /// Bilan de l'état IA INITIALE, RESTREINT aux identités appariées.
  final BilanSimulation bilanIAInitiale;

  /// Bilan de l'état IA + PMU, sur EXACTEMENT les mêmes identités.
  final BilanSimulation bilanIAPmu;

  final int nbIdentitesExaminees;
  final int nbIdentitesAppariees;

  /// Courses simulables pour IA initiale mais pas pour IA + PMU.
  final int nbExcluesIAInitialeSeule;

  /// Courses simulables pour IA + PMU mais pas pour IA initiale.
  final int nbExcluesIAPmuSeule;

  /// Courses simulables pour aucun des deux.
  final int nbExcluesDesDeuxCotes;

  final Map<String, int> motifsExclusionIAInitialeSeule;
  final Map<String, int> motifsExclusionIAPmuSeule;

  /// `true` si au moins une course est comparable des deux côtés.
  bool get estComparable => nbIdentitesAppariees > 0;

  /// Écart de ROI entre IA + PMU et IA initiale, si les deux sont calculables.
  ///
  /// ⚠️ `null` dès qu'un des deux ROI manque : on ne soustrait pas à `null`.
  double? get ecartRoi {
    final double? a = bilanIAInitiale.roi;
    final double? b = bilanIAPmu.roi;
    if (a == null || b == null) return null;
    return b - a;
  }

  /// Écart de résultat net simulé (IA + PMU − IA initiale).
  double? get ecartNet =>
      estComparable ? bilanIAPmu.beneficeNet - bilanIAInitiale.beneficeNet : null;
}

/// Le résultat complet d'une analyse de cohorte, prêt à l'affichage.
class _AnalyseCohorte {
  _AnalyseCohorte({
    required this.nbCoursesConservees,
    required this.nbCoursesAvecEtatComplet,
    required this.nbCoursesAvecResultatOfficiel,
    required this.exclusions,
    required this.identitesNonResolues,
    required this.situations,
    required this.profondeurs,
    required this.profondeursExaminables,
    required this.comparaisons,
    required this.nbPronosticsIdentiques,
    required this.nbPronosticsChampIdentiqueOrdreDifferent,
    required this.amplitudeMoyenne,
    required this.amplitudeMaximale,
    required this.nbAmplitudesMesurables,
    required this.nbChevauxDeplaces,
    required this.nbEntrees,
    required this.nbSorties,
    required this.rangMoyenB,
    required this.rangMoyenS,
    required this.nbRangMoyenMesurable,
    required this.profondeursAmeliorees,
    required this.profondeursDefavorables,
    required this.profondeursInchangees,
    required this.ajustements,
    required this.mesures,
    required this.nbMesuresIndisponiblesTotal,
    required this.pmu,
    required this.referencePMU,
    required this.nbRefPmuT0,
    required this.nbRefPmuT10,
  });

  final int nbCoursesConservees;
  final int nbCoursesAvecEtatComplet;
  final int nbCoursesAvecResultatOfficiel;

  /// Motif d'exclusion → nombre de courses. Jamais un total muet.
  final Map<String, int> exclusions;

  /// Motif de non-rapprochement d'identité → nombre de courses.
  ///
  /// ★ LOT 3 — ce dictionnaire rend VISIBLE la cause réelle d'une absence de
  ///   résultat officiel lorsqu'elle tient au RAPPROCHEMENT et non aux données.
  ///   Une course non rapprochable n'est pas une course sans résultat.
  final Map<String, int> identitesNonResolues;

  /// Situation contractuelle → nombre de courses.
  /// Situation → nombre de courses. Clé = LIBELLÉ, pas valeur d'énumération.
  final Map<String, int> situations;

  /// Profondeur k → nombre de courses réellement INTERROGEABLES à cette
  /// profondeur (l'arrivée officielle permettait de poser la question).
  ///
  /// ⚠️ Distinct de [profondeurs], qui compte les courses CONCLUES. Une même
  ///    course peut être interrogeable pour TOP1 et non concluante pour TOP2 si
  ///    l'arrivée ne publie qu'une place.
  final Map<int, int> profondeursExaminables;

  /// Profondeur k → nombre de courses réellement MESURABLES à cette profondeur.
  ///
  /// ★ D3 — c'est ce dictionnaire, et lui seul, qui sert de DÉNOMINATEUR.
  ///   Le nombre `nbCoursesAvecResultatOfficiel` est un effectif GÉNÉRAL : il
  ///   compte toutes les courses dont l'arrivée est connue, y compris celles où
  ///   le TOP k n'est PAS calculable (arrivée partielle : moins de k places
  ///   connues). L'utiliser comme dénominateur d'un TOP k produit un rapport
  ///   faux, et c'est exactement le défaut D3 du commit `d0b5859`.
  final Map<int, int> profondeurs;

  /// Les simulations comparatives, une par type de pari.
  ///
  /// ★ D1 — chaque entrée porte DEUX bilans (IA initiale et IA + PMU) calculés
  ///   sur des identités appariées, plus les motifs d'exclusion de chaque côté.
  final Map<String, _ComparaisonSimulations> comparaisons;

  final int nbPronosticsIdentiques;
  final int nbPronosticsChampIdentiqueOrdreDifferent;

  final double? amplitudeMoyenne;
  final int? amplitudeMaximale;
  final int nbAmplitudesMesurables;

  /// Nombre total de chevaux dont le rang a changé, toutes courses confondues.
  final int nbChevauxDeplaces;

  final int nbEntrees;
  final int nbSorties;

  final double? rangMoyenB;
  final double? rangMoyenS;
  final int nbRangMoyenMesurable;

  /// Profondeur k → nombre de courses MESURABLES où IA + PMU fait MIEUX.
  final Map<int, int> profondeursAmeliorees;

  /// Profondeur k → nombre de courses MESURABLES où IA + PMU fait MOINS BIEN.
  final Map<int, int> profondeursDefavorables;

  /// Profondeur k → nombre de courses MESURABLES sans aucune différence.
  ///
  /// ⚠️ Trois faits distincts, jamais fondus : « identique » n'est ni une
  ///    amélioration ni une dégradation.
  final Map<int, int> profondeursInchangees;

  /// Indicateur → décompte Bénéfique / Défavorable / Sans effet / Non évaluable.
  ///
  /// ★ D4 — produit par `agregerAjustements`, jamais recalculé ici.
  final Map<String, BilanAjustements> ajustements;

  /// Profondeur → valeurs M1/M2/M3 réellement mesurées, avec leurs effectifs.
  ///
  /// ★ D2 — les VALEURS, pas seulement leur nombre. Une profondeur sans aucune
  ///   mesure disponible n'a AUCUNE entrée ici : ce n'est pas « zéro », c'est
  ///   « indisponible ».
  final Map<int, _BilanMesure> mesures;

  /// Nombre total de mesures indisponibles, toutes profondeurs confondues.
  final int nbMesuresIndisponiblesTotal;

  /// Profondeur → comparaison de performance des deux références PMU.
  ///
  /// ★ PARTIE B — une VRAIE comparaison appariée, pas un compteur.
  final Map<int, _BilanReferencesPmu> pmu;

  final Map<ReferenceTemporelle, int> referencePMU;
  final int nbRefPmuT0;
  final int nbRefPmuT10;
}

/// ★ D2 — LES VALEURS M1/M2/M3 D'UNE PROFONDEUR, AVEC LEUR EFFECTIF.
///
/// ⚠️ Les moyennes portent sur les SEULES courses mesurables. `nbIndisponibles`
///    est publié séparément : il ne dilue pas les moyennes, et il n'est jamais
///    présenté comme une valeur nulle.
class _BilanMesure {
  const _BilanMesure({
    required this.profondeur,
    required this.nbDisponibles,
    required this.nbIndisponibles,
    required this.pBMoyen,
    required this.pSMoyen,
    required this.m1Moyen,
    required this.m2Moyen,
    required this.m3Moyen,
    required this.motifsIndisponibilite,
  });

  final int profondeur;
  final int nbDisponibles;
  final int nbIndisponibles;
  final double pBMoyen;
  final double pSMoyen;
  final double m1Moyen;
  final double m2Moyen;
  final double m3Moyen;
  final Map<String, int> motifsIndisponibilite;

  int get nbExaminees => nbDisponibles + nbIndisponibles;
}

/// ★ PARTIE B — COMPARAISON APPARIÉE DES DEUX RÉFÉRENCES PMU.
class _BilanReferencesPmu {
  const _BilanReferencesPmu({
    required this.profondeur,
    required this.nbAppariees,
    required this.perfPmuT0,
    required this.perfPmuT10,
    required this.nbT10MeilleureQueT0,
  });

  final int profondeur;

  /// Courses où LES DEUX références existent ET où le TOP k est calculable.
  final int nbAppariees;

  final double perfPmuT0;
  final double perfPmuT10;
  final int nbT10MeilleureQueT0;
}

class StatistiquesComparativesPanel extends StatefulWidget {
  const StatistiquesComparativesPanel({super.key});

  @override
  State<StatistiquesComparativesPanel> createState() =>
      _StatistiquesComparativesPanelState();
}

class _StatistiquesComparativesPanelState
    extends State<StatistiquesComparativesPanel> {
  static const Color _card = Color(0xFF111F30);
  static const Color _gold = Color(0xFFFFD700);

  bool _chargement = true;
  String? _erreur;
  _AnalyseCohorte? _analyse;

  /// Mise de simulation UNIQUE, appliquée à toutes les courses.
  ///
  /// ⚠️ C'est une mise de SIMULATION, explicitement affichée comme telle. Elle
  ///    n'est présentée nulle part comme une mise réellement engagée.
  static const double kMiseSimulation = 1.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  DepotSqlite? get _depot => PontElo.instance.depotPourSauvegarde;

  Future<void> _charger() async {
    final DepotSqlite? depot = _depot;
    if (depot == null) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = 'Base de connaissances non ouverte sur cet appareil.';
      });
      return;
    }

    try {
      final StatistiquesComparatives st =
          StatistiquesComparatives(depot: depot);
      final ConservationComparativeT0 conservation =
          ConservationComparativeT0(depot: depot);

      // ── 1. Inventaire des courses conservées ──────────────────────────────
      final List<Map<String, Object?>> lignes =
          await depot.requeteBruteParametree(
        'SELECT p.cle_identite, p.cle_course '
        'FROM c56_pronostic_initial p '
        'WHERE p.cle_identite IS NOT NULL AND p.cle_identite <> \'\' '
        'ORDER BY p.instant_t0 DESC',
        const <Object?>[],
      );

      // ── 1.bis RAPPROCHEMENT DES IDENTITÉS — UN SEUL INDEX POUR LA COHORTE ─
      //
      //   ★ L'INDEX EST CONSTRUIT UNE FOIS, ICI, et réutilisé pour toutes les
      //   courses. Construire l'index dans la boucle ferait un parcours complet
      //   du dépôt par course : coût `courses × entrées`, exactement ce que la
      //   consigne interdit.
      //
      //   ⚠️ La résolution passe par `StatistiquesComparatives`, donc par
      //      `cleCourseIdentite` et `identiteDepuisContenu` : AUCUNE troisième
      //      convention n'est introduite, et la table `courses` n'est pas lue —
      //      la correction doit fonctionner avec `courses` VIDE.
      final Map<String, ResolutionIdentitePmu> indexIdentites =
          await st.construireIndexIdentites();

      final List<_CourseCandidate> courses = <_CourseCandidate>[];
      for (final Map<String, Object?> l in lignes) {
        final Object? ci = l['cle_identite'];
        final Object? cc = l['cle_course'];
        if (ci is! String || ci.isEmpty) continue;
        if (cc is! String || cc.isEmpty) continue;

        final ResolutionIdentitePmu? r = indexIdentites[ci];
        final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
            resolution = r == null
                ? (
                    identite: null,
                    motif: MotifRapprochementIdentite.introuvable,
                  )
                : r.resolution;
        courses.add(_CourseCandidate(
          cleIdentite: ci,
          cleCourse: cc,
          cleCoursePmu: resolution.identite?.courseKey,
          motifRapprochement: resolution.motif,
          identite: resolution.identite,
        ));
      }

      // ── 2. Parcours de la cohorte ────────────────────────────────────────
      final Map<String, int> exclusions = <String, int>{};

      /// Situations exprimées en LIBELLÉS, pas en valeurs d'énumération.
      ///
      /// ⚠️ Pourquoi : les neuf situations contractuelles ne se répartissent
      ///    PAS toutes sur `SituationComparaison` (qui en porte six). Trois
      ///    d'entre elles vivent ailleurs dans le modèle conservé :
      ///    « Clôture retardée » et « Clôture manquée » dans
      ///    `VerdictVerrouillage`, « Résultat officiel indisponible » dans
      ///    `ConservationCourse.sansResultatOfficiel`, et « Modification du
      ///    champ » dans `c56_actualisation.champ_evolue`. Les fondre dans
      ///    l'énumération de conservation créerait la classification
      ///    parallèle que la consigne interdit ; les ignorer les rendrait
      ///    invisibles. On les PUBLIE donc par leur libellé.
      final Map<String, int> situations = <String, int>{};
      final Map<int, int> profondeursReussies = <int, int>{};
      final Map<int, int> profondeursTotales = <int, int>{};

      //   ★ D3 — LES COMPTEURS PAR PROFONDEUR, TOUS DISTINCTS.
      //
      //   ⚠️ « Mieux classé », « moins bien classé » et « sans différence » sont
      //      trois faits DIFFÉRENTS. Les fondre dans un seul compteur
      //      d'« améliorations » ferait passer une égalité pour un recul, ou
      //      l'inverse. Et le dénominateur est `profondeursTotales[k]`, JAMAIS
      //      `nbCoursesAvecResultatOfficiel`.
      final Map<int, int> profondeursDegradees = <int, int>{};
      final Map<int, int> profondeursSansDifference = <int, int>{};

      //   ★ D3 — L'EFFECTIF RÉELLEMENT INTERROGEABLE, PAR PROFONDEUR.
      //
      //   Une course dont l'arrivée officielle ne publie que TROIS places ne
      //   permet pas de conclure un TOP4 ni un TOP5 : `indicateurTopN` rend
      //   `null`, et c'est CORRECT — inventer « ce cheval n'est pas arrivé »
      //   alors qu'on ne connaît que trois places serait fabriquer un échec.
      //
      //   Ce compteur répond donc à « combien de courses AI-JE PU interroger
      //   pour cette profondeur ? », tandis que `profondeursTotales` répond à
      //   « combien ont RÉELLEMENT pu être conclues ? ». Les deux sont publiés :
      //   c'est ce qui rend lisible un `0 / 1` (une course examinée, aucune
      //   concluante) au lieu de le confondre avec un `0 / 0` (rien à
      //   examiner). Le dénominateur affiché est [profondeursTotales] — celui
      //   des courses CONCLUES — et JAMAIS `nbCoursesAvecResultatOfficiel`,
      //   qui est un effectif GÉNÉRAL : c'était le défaut D3.
      final Map<int, int> profondeursExaminables = <int, int>{};

      //   ★ LOT 3 — LES IDENTITÉS NON RAPPROCHABLES, COMPTÉES PAR MOTIF.
      //
      //   « Aucun résultat officiel conservé » et « identité PMU non
      //   rapprochable » ne sont PAS le même fait. Les fondre ferait afficher
      //   « pas de résultat » là où la vérité est « on ne sait pas à quelle
      //   course cela correspond ». On les publie séparément, avec le motif.
      final Map<String, int> identitesNonResolues = <String, int>{};

      //   ★ D1 — quatre cartes de simulations, indexées par `cle_identite`.
      //
      //   L'ancien code n'en avait que DEUX, toutes deux alimentées par
      //   `b.classement` : le « ROI comparatif » ne comparait rien. Chaque
      //   course produit désormais une simulation issue de l'état IA INITIALE
      //   et une issue de l'état IA + PMU, pour chaque type de pari.
      //
      //   ⚠️ La clé d'indexation est `cle_identite` : c'est la seule identité
      //      UNIQUE de `c56_pronostic_initial` (contrainte UNIQUE du schéma v6).
      //      Deux pronostics peuvent partager un `cle_course` ; ils ne partagent
      //      jamais un `cle_identite`. Indexer sur `cle_course` confondrait deux
      //      courses distinctes.
      final Map<String, ResultatSimule<ResultatSimulationPari>>
          simpleIAInitiale = <String, ResultatSimule<ResultatSimulationPari>>{};
      final Map<String, ResultatSimule<ResultatSimulationPari>> simpleIAPmu =
          <String, ResultatSimule<ResultatSimulationPari>>{};
      final Map<String, ResultatSimule<ResultatSimulationPari>>
          quinteIAInitiale = <String, ResultatSimule<ResultatSimulationPari>>{};
      final Map<String, ResultatSimule<ResultatSimulationPari>> quinteIAPmu =
          <String, ResultatSimule<ResultatSimulationPari>>{};

      double sommeEcart = 0.0;

      //   ★ D2 — LES VALEURS RÉELLES, ET PLUS SEULEMENT LEUR NOMBRE.
      //
      //   L'ancien code ne conservait que `nbMesures` : le panneau affichait
      //   « Mesures M1 / M2 / M3 calculées : N », ce qui ne dit RIEN des valeurs.
      //   On conserve ici, par profondeur de sélection, les P(B), P(S), M1, M2,
      //   M3 effectivement rendus par `mesurerPourCourse`, ainsi que les
      //   indisponibilités motivées.
      //
      //   ⚠️ Aucune formule n'est recalculée ici : les valeurs sont celles du
      //      service `MesureM1M2M3`, telles quelles.
      final Map<int, int> nbMesuresDisponibles = <int, int>{};
      final Map<int, int> nbMesuresIndisponibles = <int, int>{};
      final Map<int, double> sommePB = <int, double>{};
      final Map<int, double> sommePS = <int, double>{};
      final Map<int, double> sommeM1 = <int, double>{};
      final Map<int, double> sommeM2 = <int, double>{};
      final Map<int, double> sommeM3 = <int, double>{};
      //   Motif d'indisponibilité → nombre de courses, PAR PROFONDEUR.
      final Map<int, Map<String, int>> motifsMesureIndisponible =
          <int, Map<String, int>>{};

      //   ★ D4 — les qualifications d'ajustement, une carte PAR COURSE.
      //
      //   Les méthodes existent déjà dans le service et y sont testées, mais
      //   AUCUN affichage ne les exploitait : la fonctionnalité était
      //   inaccessible à l'utilisateur. On collecte donc les qualifications
      //   réellement produites, pour les agréger avec `agregerAjustements`.
      final List<Map<String, AjustementQualifie>> ajustementsParCourse =
          <Map<String, AjustementQualifie>>[];

      //   ★ PARTIE B — les références PMU servent à une VRAIE comparaison de
      //   performance, pas à un simple compteur. On conserve donc les
      //   indicateurs calculés sur les deux références PMU, quand elles existent.
      final Map<int, int> nbPmuT0Mesurable = <int, int>{};
      final Map<int, int> nbPmuT10Mesurable = <int, int>{};
      final Map<int, double> sommePmuT0 = <int, double>{};
      final Map<int, double> sommePmuT10 = <int, double>{};
      //   Nombre de courses où les DEUX références PMU existent (comparaison
      //   appariée) et où le TOP k est calculable pour les deux.
      final Map<int, int> nbPmuAppariees = <int, int>{};
      final Map<int, int> nbPmuT10MeilleureQueT0 = <int, int>{};

      int avecEtatComplet = 0;
      int avecResultat = 0;
      int identiques = 0;
      int champIdentiqueOrdreDifferent = 0;
      int nbAmplitudes = 0;
      int nbDeplaces = 0;
      int maxEcart = 0;
      int entrees = 0;
      int sorties = 0;

      double sommeRangB = 0.0;
      double sommeRangS = 0.0;
      int nbRangMesurable = 0;

      final Map<ReferenceTemporelle, int> refs =
          <ReferenceTemporelle, int>{for (final ReferenceTemporelle r
              in ReferenceTemporelle.values) r: 0};

      //   Bornage : on n'analyse pas une base entière sans limite. 200 courses
      //   récentes suffisent à une statistique lisible, et le nombre examiné
      //   est AFFICHÉ — jamais présenté comme la totalité.
      final int limite = courses.length > 200 ? 200 : courses.length;

      for (int i = 0; i < limite; i++) {
        final _CourseCandidate c = courses[i];

        // ── 2.a Les quatre références, chacune avec sa disponibilité ───────
        final Map<ReferenceTemporelle, EtatPronostic?> quatre =
            await st.lireQuatreReferences(c.cleIdentite);
        for (final MapEntry<ReferenceTemporelle, EtatPronostic?> e
            in quatre.entries) {
          if (e.value != null) refs[e.key] = (refs[e.key] ?? 0) + 1;
        }

        final EtatPronostic? b = quatre[ReferenceTemporelle.iaInitialeT0];
        final EtatPronostic? s = quatre[ReferenceTemporelle.iaPmuT10];

        // ── 2.b Situation contractuelle — réutilise la qualification
        //     existante, aucune classification parallèle n'est créée.
        //
        //   ⚠️ `qualifierConservation` rend TOUJOURS un `ConservationCourse`
        //      (il ne rend jamais `null`) : un dossier illisible produit des
        //      décisions explicites, pas une absence d'objet.
        final ConservationCourse cc =
            await conservation.qualifierConservation(c.cleIdentite);
        final SituationComparaison? situation = cc.situation;
        if (situation == null) {
          situations['situation non qualifiable (course illisible)'] =
              (situations['situation non qualifiable (course illisible)'] ??
                      0) +
                  1;
        } else {
          situations[_libelle(situation)] =
              (situations[_libelle(situation)] ?? 0) + 1;
        }

        // ── 2.b.bis Les situations que `SituationComparaison` ne porte pas
        //     et que le modèle conserve AILLEURS. Les nommer est le seul
        //     moyen de les rendre visibles ; les inventer dans l'énumération
        //     de conservation serait une classification parallèle.
        final String cleVerrou = _libelleVerrou(cc.verrouillage);
        situations[cleVerrou] = (situations[cleVerrou] ?? 0) + 1;
        if (cc.sansResultatOfficiel) {
          const String cle = 'Résultat officiel indisponible';
          situations[cle] = (situations[cle] ?? 0) + 1;
        }
        if (await _champARemue(c.cleIdentite)) {
          const String cle = 'Modification du champ des partants';
          situations[cle] = (situations[cle] ?? 0) + 1;
        }

        // ── 2.c Disponibilité du résultat officiel ─────────────────────────
        //
        //   ★ LOT 3 — LA CLÉ TRANSMISE EST CELLE QUE LE SERVICE ATTEND.
        //
        //   `arriveeOfficielle` attend `R{réunion}C{course}_{ddmmyyyy}`. Lui
        //   passer `c.cleCourse` (`co_<16 hex>`) rendait mécaniquement `null`,
        //   et TOUT le bloc statistique basculait en « indisponible » : c'était
        //   le défaut de raccordement mesuré.
        //
        //   ⚠️ Identité non résolue ⇒ on ne devine RIEN. La course est déclarée
        //      non rapprochable, avec son motif, et elle n'est PAS comptée comme
        //      « sans résultat » : ce sont deux faits différents.
        //   ⚠️ L'ARRIVÉE EST CHERCHÉE SUR LES DEUX SOURCES AUTHENTIQUES, par
        //      l'IDENTITÉ — jamais par la clé `co_`. `arriveeOfficielle` seule
        //      ne lit que le niveau L0 et déclarait donc « indisponible » une
        //      course dont le résultat est conservé en L1 par la chaîne
        //      financière. Voir `arriveeOfficiellePourIdentite`.
        final IdentiteCoursePmu? identite = c.resolution.identite;
        // ★ E10-06 : les deux sources sont lues et comparées. L'arrivée
        //   retenue est celle d'avant (L0 d'abord) ; une contradiction ou une
        //   différence de profondeur est COMPTÉE et affichée.
        final LectureArriveeOfficielle? lectureArrivee = identite == null
            ? null
            : StatistiquesComparatives.lireArriveeOfficielle(identite);
        final List<List<int>>? arrivee = lectureArrivee?.arrivee;
        final String? cleConcordance = lectureArrivee == null
            ? null
            : StatistiquesComparatives.libelleConcordance(
                lectureArrivee.concordance);
        if (cleConcordance != null) {
          situations[cleConcordance] = (situations[cleConcordance] ?? 0) + 1;
        }
        if (!c.identiteResolue) {
          final String motif = 'identité PMU non rapprochable '
              '(${c.motifRapprochement.name})';
          identitesNonResolues[motif] = (identitesNonResolues[motif] ?? 0) + 1;
        }

        // ★ É10 renforcée / PC-09 (E10-04) — LA COMPARAISON PMU N'A BESOIN NI
        //   DE B NI DE S. Elle se trouvait après le filtre qui écarte les
        //   courses sans B ou sans S : l'indisponibilité de la méthode IA
        //   faussait la mesure de la méthode PMU. Elle est faite ici, dès que
        //   l'arrivée officielle est connue.
        if (arrivee != null && arrivee.isNotEmpty) {
        final EtatPronostic? pmu0 = quatre[ReferenceTemporelle.pmuT0];
        final EtatPronostic? pmu10 = quatre[ReferenceTemporelle.pmuT10];
        if (pmu0 != null && pmu10 != null) {
          for (final int k in StatistiquesComparatives.kProfondeursPari) {
            final double? v0 = st.indicateurTopN(arrivee, k)(pmu0.classement);
            final double? v10 =
                st.indicateurTopN(arrivee, k)(pmu10.classement);
            if (v0 == null || v10 == null) continue;
            nbPmuAppariees[k] = (nbPmuAppariees[k] ?? 0) + 1;
            sommePmuT0[k] = (sommePmuT0[k] ?? 0.0) + v0;
            sommePmuT10[k] = (sommePmuT10[k] ?? 0.0) + v10;
            nbPmuT0Mesurable[k] = (nbPmuT0Mesurable[k] ?? 0) + 1;
            nbPmuT10Mesurable[k] = (nbPmuT10Mesurable[k] ?? 0) + 1;
            if (v10 > v0) {
              nbPmuT10MeilleureQueT0[k] =
                  (nbPmuT10MeilleureQueT0[k] ?? 0) + 1;
            }
          }
        }
        }

        if (b == null || s == null) {
          // ★ PC-13 (E10-03) : une actualisation conservée mais illisible
          //   n'est pas une actualisation absente. Le motif le dit.
          final bool sIllisible =
              s == null && st.motifEtatSIllisible(c.cleIdentite) != null;
          // ★ NA-08 : « jamais contrôlée » n'est pas « contrôlée trop tard »
          //   ni « contrôle en échec ». La trace des contrôles le dit.
          final String? motifControle =
              st.motifControleSansEtatS(c.cleIdentite);
          final String motifS = sIllisible
              ? 'actualisation conservée mais illisible'
              : (motifControle == null
                  ? 'aucune actualisation conservée'
                  : 'aucune actualisation conservée — $motifControle');
          final String motif = b == null && s == null
              ? (sIllisible
                  ? 'état IA initial absent ; actualisation illisible'
                  : 'état IA initial et actualisé tous deux absents')
              : (b == null ? 'état IA initial absent' : motifS);
          exclusions[motif] = (exclusions[motif] ?? 0) + 1;
          continue;
        }
        avecEtatComplet++;
        // ★ NA-08 : l'état S de cette course vient de la PREUVE d'un contrôle
        //   sans évolution. Elle entre dans les mesures avec un écart nul, et
        //   elle est comptée à part pour que l'effectif reste lisible.
        if (st.preuveSansEvolution(c.cleIdentite) != null) {
          const String cle = 'Contrôle sans évolution (preuve conservée)';
          situations[cle] = (situations[cle] ?? 0) + 1;
        }

        // ── 2.d Indicateurs de mouvement — ils ne demandent AUCUN résultat
        //     officiel : les exclure faute de résultat serait une confusion.
        final MouvementsClassement mv = st.mouvements(b, s);
        if (mv.identique) {
          identiques++;
        } else if (mv.champIdentique) {
          champIdentiqueOrdreDifferent++;
        }
        entrees += mv.entrees.length;
        sorties += mv.sorties.length;

        final AmplitudeVariations? amp = st.amplitudeVariations(b, s);
        if (amp != null) {
          nbAmplitudes++;
          nbDeplaces += amp.nbChevauxDeplaces;
          sommeEcart += amp.ecartMoyen;
          if (amp.ecartMaximal > maxEcart) maxEcart = amp.ecartMaximal;
        }

        // ── 2.e Résultat officiel ──────────────────────────────────────────
        if (arrivee == null || arrivee.isEmpty) {
          //   ★ La cause est NOMMÉE : identité non rapprochable, ou résultat
          //   réellement absent. Deux indisponibilités, deux libellés.
          final String motif = c.identiteResolue
              ? 'résultat officiel indisponible'
              : 'identité PMU non rapprochable : aucun rapprochement tenté';
          exclusions[motif] = (exclusions[motif] ?? 0) + 1;
          continue;
        }
        avecResultat++;

        // ── 2.f Performances par profondeur, sur la MÊME population ───────
        //
        //   ★ D3 — `indicateurTopN` rend `null` quand l'arrivée officielle ne
        //   permet pas de conclure (arrivée PARTIELLE : moins de k places
        //   connues, ou vainqueur inconnu). Ce `null` n'est ni un échec ni une
        //   réussite : la course est simplement non mesurable POUR CETTE
        //   PROFONDEUR. On l'exclut donc du dénominateur de cette profondeur —
        //   et de celle-là seulement.
        for (final int k in StatistiquesComparatives.kProfondeursPari) {
          final double? vB = st.indicateurTopN(arrivee, k)(b.classement);
          final double? vS = st.indicateurTopN(arrivee, k)(s.classement);
          profondeursExaminables[k] = (profondeursExaminables[k] ?? 0) + 1;
          if (vB == null || vS == null) continue;
          profondeursTotales[k] = (profondeursTotales[k] ?? 0) + 1;
          if (vS > vB) {
            profondeursReussies[k] = (profondeursReussies[k] ?? 0) + 1;
          } else if (vS < vB) {
            profondeursDegradees[k] = (profondeursDegradees[k] ?? 0) + 1;
          } else {
            profondeursSansDifference[k] =
                (profondeursSansDifference[k] ?? 0) + 1;
          }
        }

        // ── 2.g Rang moyen — indicateur IMPLÉMENTÉ et raccordé ici ─────────
        final int nonClasse = 99;
        // ★ PC-03 (NA-09) : rang moyen sans la pénalité arbitraire de 99.
        final double? rmB =
            st.indicateurRangMoyenCensure(arrivee, 3)(b.classement);
        final double? rmS =
            st.indicateurRangMoyenCensure(arrivee, 3)(s.classement);
        if (rmB != null && rmS != null) {
          sommeRangB += rmB;
          sommeRangS += rmS;
          nbRangMesurable++;
        }

        // ── 2.g.bis LES DEUX RÉFÉRENCES PMU, RÉELLEMENT COMPARÉES ──────────
        //
        //   ★ PARTIE B — l'affichage antérieur ne publiait qu'un COMPTEUR de
        //   références disponibles (« PMU à T₀ : 3 »), ce qui ne démontre aucune
        //   comparaison de performance. On calcule donc les mêmes indicateurs
        //   sur `pmuT0` et sur `pmuT10`, et on ne retient que les courses où
        //   LES DEUX existent : une comparaison appariée, jamais un compteur.
        //
        //   ⚠️ Une référence absente n'est JAMAIS remplacée par une plus
        //      récente, ni reconstruite depuis le pronostic. Le service
        //      `lireReferencePmu` applique déjà cette règle ; on ne fait que
        //      constater son `null`.
        // (comparaison PMU T₀ / T−10 : déplacée AVANT le filtre B/S — E10-04)

        // ── 2.h Mesure M1/M2/M3 — la même qui est contractuelle ────────────
        //
        //   ★ D2 — ONCONSERVE LES VALEURS, PAS LEUR NOMBRE.
        //   `mesurerPourCourse` est appelée PAR PROFONDEUR : chaque profondeur a
        //   son propre P (TOP1, TOP2…), ses propres P(B), P(C), P(S) et donc ses
        //   propres M1, M2, M3. Mélanger les profondeurs dans une moyenne unique
        //   comparerait des grandeurs de nature différente.
        for (final int k in StatistiquesComparatives.kProfondeursPari) {
          // ★ PC-16 (OPT-1) — `b` et `s` sont DÉJÀ lus une fois pour cette course,
          //   plus haut dans cette même boucle (`lireQuatreReferences` appelle
          //   `lireEtatB` et `lireDernierEtatS`, soit EXACTEMENT les deux
          //   lectures que le service referait ici). On les lui passe donc en
          //   `bDejaLu` / `sDejaLu` : le corps du service est inchangé, le
          //   calcul est identique bit à bit, et 5 profondeurs ne relisent plus
          //   la base. ~22 requêtes SQL par course → 2.
          //   ⚠️ Sans ces paramètres, le service relit : le comportement d'un
          //      appelant qui ne fournit rien reste celui d'avant.
          final MesuresM1M2M3? mesure = await st.mesurerPourCourse(
            cleIdentite: c.cleIdentite,
            cleCourse: c.cleCoursePmu ?? c.cleCourse,
            P: st.indicateurTopN(arrivee, k),
            bDejaLu: b,
            sDejaLu: s,
          );
          if (mesure == null) {
            nbMesuresIndisponibles[k] = (nbMesuresIndisponibles[k] ?? 0) + 1;
            final Map<String, int> m =
                motifsMesureIndisponible.putIfAbsent(k, () => <String, int>{});
            const String motif =
                'état IA initial ou actualisation absente : aucune mesure';
            m[motif] = (m[motif] ?? 0) + 1;
            continue;
          }
          if (!mesure.estDisponible) {
            nbMesuresIndisponibles[k] = (nbMesuresIndisponibles[k] ?? 0) + 1;
            final Map<String, int> m =
                motifsMesureIndisponible.putIfAbsent(k, () => <String, int>{});
            final String motif = mesure.motif.isEmpty
                ? 'mesure indisponible (motif non fourni)'
                : mesure.motif;
            m[motif] = (m[motif] ?? 0) + 1;
            continue;
          }
          final double? pB = mesure.pB;
          final double? pS = mesure.pS;
          final double? m1 = mesure.m1;
          final double? m2 = mesure.m2;
          final double? m3 = mesure.m3;
          if (pB == null || pS == null || m1 == null || m2 == null || m3 == null) {
            //   Une mesure « disponible » dont un champ manque n'est PAS comptée
            //   comme mesurée : on ne fabrique aucune valeur.
            nbMesuresIndisponibles[k] = (nbMesuresIndisponibles[k] ?? 0) + 1;
            final Map<String, int> m =
                motifsMesureIndisponible.putIfAbsent(k, () => <String, int>{});
            const String motif = 'valeur partielle rendue par le service';
            m[motif] = (m[motif] ?? 0) + 1;
            continue;
          }
          nbMesuresDisponibles[k] = (nbMesuresDisponibles[k] ?? 0) + 1;
          sommePB[k] = (sommePB[k] ?? 0.0) + pB;
          sommePS[k] = (sommePS[k] ?? 0.0) + pS;
          sommeM1[k] = (sommeM1[k] ?? 0.0) + m1;
          sommeM2[k] = (sommeM2[k] ?? 0.0) + m2;
          sommeM3[k] = (sommeM3[k] ?? 0.0) + m3;
        }

        // ── 2.h.bis QUALIFICATION DES AJUSTEMENTS — D4 ──────────────────────
        //
        //   ★ Les catégories Bénéfique / Défavorable / Sans effet / Non
        //   évaluable ne sont PAS recalculées ici : `qualifierAjustementsCourse`
        //   applique déjà `qualifierAjustement`, avec le sens déclaré de chaque
        //   indicateur (rang moyen = inférieur meilleur). Aucune seconde
        //   classification n'est créée.
        // ★ PC-16 (OPT-1) — mêmes états B/S DÉJÀ lus, donc aucune relecture
        //   supplémentaire : la qualification est identique. La boucle interne
        //   de `qualifierAjustementsCourse` appelait `qualifierAjustementPourCourse`
        //   N fois, qui relisait B et S N fois ; désormais les deux états
        //   descendent tels quels par `bDejaLu` / `sDejaLu`.
        ajustementsParCourse.add(
          await st.qualifierAjustementsCourse(
            cleIdentite: c.cleIdentite,
            arrivee: arrivee,
            nonClasse: nonClasse,
            bDejaLu: b,
            sDejaLu: s,
          ),
        );

        // ── 2.i Simulations — DEUX pronostics RÉELLEMENT DISTINCTS ─────────
        //
        //   ★ D1 — `b.classement` ET `s.classement`. La version antérieure
        //   simulait deux fois `b.classement` : le « ROI comparatif » ne
        //   comparait que deux types de pari du MÊME pronostic.
        //
        //   ⚠️ Aucune règle de gain n'est réécrite : les deux côtés passent par
        //      `simulerPari`, qui délègue au moteur unique
        //      (`resoudreGainTicketDepuisDonnees`). Même course, même résultat
        //      officiel, mêmes rapports, même mise, même type de pari.
        final String libelleSimple =
            StatistiquesComparatives.kLibellePariParProfondeur[1]!;
        final String libelleQuinte =
            StatistiquesComparatives.kLibellePariParProfondeur[5]!;

        //   ★ LOT 3 — LA CLÉ PMU RÉSOLUE, JAMAIS LA CLÉ `co_`.
        //
        //   `simulerPari` résout l'entrée officielle par
        //   `entreePourCourseKey(courseKey)`, donc par une clé
        //   `R{réunion}C{course}_{ddmmyyyy}`. Lui passer `co_<16 hex>` rendait
        //   « aucun résultat officiel conservé pour cette course » — et les
        //   quatre simulations étaient indisponibles, ce qui rendait D1
        //   INVÉRIFIABLE à l'écran.
        //
        //   ⚠️ Identité non résolue ⇒ AUCUNE simulation n'est produite : on
        //      enregistre un `ResultatSimule.indisponible` MOTIVÉ, jamais un
        //      montant nul qui se lirait comme une perte. C'est la seule façon
        //      de ne pas attribuer un résultat à la mauvaise course.
        if (!c.identiteResolue) {
          final ResultatSimule<ResultatSimulationPari> indisponible =
              ResultatSimule<ResultatSimulationPari>.indisponible(
            'identité PMU non rapprochable (${c.motifRapprochement.name}) : '
            'aucun résultat ne peut être attribué à cette course',
          );
          simpleIAInitiale[c.cleIdentite] = indisponible;
          simpleIAPmu[c.cleIdentite] = indisponible;
          quinteIAInitiale[c.cleIdentite] = indisponible;
          quinteIAPmu[c.cleIdentite] = indisponible;
        } else {
          final String clePmu = c.cleCoursePmu!;
          simpleIAInitiale[c.cleIdentite] = st.simulerPari(
            courseKey: clePmu,
            libelleTypePari: libelleSimple,
            selection: b.classement.take(1).toList(growable: false),
            miseParCourse: kMiseSimulation,
          );
          simpleIAPmu[c.cleIdentite] = st.simulerPari(
            courseKey: clePmu,
            libelleTypePari: libelleSimple,
            selection: s.classement.take(1).toList(growable: false),
            miseParCourse: kMiseSimulation,
          );
          quinteIAInitiale[c.cleIdentite] = st.simulerPari(
            courseKey: clePmu,
            libelleTypePari: libelleQuinte,
            selection: b.classement.take(5).toList(growable: false),
            miseParCourse: kMiseSimulation,
          );
          quinteIAPmu[c.cleIdentite] = st.simulerPari(
            courseKey: clePmu,
            libelleTypePari: libelleQuinte,
            selection: s.classement.take(5).toList(growable: false),
            miseParCourse: kMiseSimulation,
          );
        }
      }

      // ── 3. Agrégation, sur populations IDENTIQUES ────────────────────────
      //
      //   ★ D3 — `profondeurs` conserve désormais le DÉNOMINATEUR réel par
      //   profondeur. La version antérieure n'y stockait que le NUMÉRATEUR
      //   (`profondeurs[k] = reu`) et jetait `tot` après s'en être servi comme
      //   simple garde : l'affichage retombait alors sur
      //   `nbCoursesAvecResultatOfficiel`, un effectif GÉNÉRAL, et publiait un
      //   rapport faux dès qu'une arrivée était partielle.
      final Map<int, int> profondeursDenominateur = <int, int>{};
      final Map<int, int> profondeursAmeliorees = <int, int>{};
      final Map<int, int> profondeursDefavorables = <int, int>{};
      final Map<int, int> profondeursInchangees = <int, int>{};
      //   ★ D3 — TOUTES LES PROFONDEURS SONT PUBLIÉES, Y COMPRIS CELLES DONT
      //   L'EFFECTIF MESURABLE EST NUL.
      //
      //   `[MESURÉ]` — deux versions se sont trompées, dans deux directions
      //   opposées :
      //     · la version `d0b5859` affichait `0 / <effectif GÉNÉRAL>`, ce qui se
      //       lit « mesurée et ratée » : un ÉCHEC fabriqué ;
      //     · une version intermédiaire SAUTAIT la profondeur (`if (tot == 0)
      //       continue`), ce qui la rend invisible — l'utilisateur ne peut alors
      //       pas distinguer « pas de course mesurable » de « cette profondeur
      //       n'est pas suivie ».
      //
      //   On publie donc la profondeur AVEC SON dénominateur réel, fût-il nul.
      //   `0 / 0` est une ABSENCE de mesure, et se lit comme telle ; ce n'est ni
      //   un succès, ni un échec. Le dénominateur n'est JAMAIS
      //   `nbCoursesAvecResultatOfficiel`.
      final Map<int, int> profondeursExaminablesPubliees = <int, int>{};
      for (final int k in StatistiquesComparatives.kProfondeursPari) {
        profondeursDenominateur[k] = profondeursTotales[k] ?? 0;
        profondeursAmeliorees[k] = profondeursReussies[k] ?? 0;
        profondeursDefavorables[k] = profondeursDegradees[k] ?? 0;
        profondeursInchangees[k] = profondeursSansDifference[k] ?? 0;
        profondeursExaminablesPubliees[k] = profondeursExaminables[k] ?? 0;
      }

      // ★ D1 — LES QUATRE BILANS, APPARIÉS PAR IDENTITÉ.
      final Map<String, _ComparaisonSimulations> comparaisons =
          <String, _ComparaisonSimulations>{
        StatistiquesComparatives.kLibellePariParProfondeur[1]!:
            _apparierSimulations(
          libelleTypePari:
              StatistiquesComparatives.kLibellePariParProfondeur[1]!,
          profondeur: 1,
          iaInitiale: simpleIAInitiale,
          iaPmu: simpleIAPmu,
        ),
        StatistiquesComparatives.kLibellePariParProfondeur[5]!:
            _apparierSimulations(
          libelleTypePari:
              StatistiquesComparatives.kLibellePariParProfondeur[5]!,
          profondeur: 5,
          iaInitiale: quinteIAInitiale,
          iaPmu: quinteIAPmu,
        ),
      };

      // ★ D4 — agrégation des qualifications DÉJÀ produites par le service.
      final Map<String, BilanAjustements> ajustements =
          StatistiquesComparatives.agregerAjustements(ajustementsParCourse);

      if (!mounted) return;
      setState(() {
        _analyse = _AnalyseCohorte(
          nbCoursesConservees: courses.length,
          nbCoursesAvecEtatComplet: avecEtatComplet,
          nbCoursesAvecResultatOfficiel: avecResultat,
          exclusions: Map<String, int>.unmodifiable(exclusions),
          identitesNonResolues:
              Map<String, int>.unmodifiable(identitesNonResolues),
          situations: Map<String, int>.unmodifiable(situations),
          profondeurs: Map<int, int>.unmodifiable(profondeursDenominateur),
          profondeursExaminables:
              Map<int, int>.unmodifiable(profondeursExaminablesPubliees),
          profondeursAmeliorees: Map<int, int>.unmodifiable(profondeursAmeliorees),
          profondeursDefavorables:
              Map<int, int>.unmodifiable(profondeursDefavorables),
          profondeursInchangees:
              Map<int, int>.unmodifiable(profondeursInchangees),
          comparaisons: Map<String, _ComparaisonSimulations>.unmodifiable(
              comparaisons),
          ajustements: Map<String, BilanAjustements>.unmodifiable(ajustements),
          mesures: Map<int, _BilanMesure>.unmodifiable(
            <int, _BilanMesure>{
              for (final int k in StatistiquesComparatives.kProfondeursPari)
                if ((nbMesuresDisponibles[k] ?? 0) > 0)
                  k: _BilanMesure(
                    profondeur: k,
                    nbDisponibles: nbMesuresDisponibles[k] ?? 0,
                    nbIndisponibles: nbMesuresIndisponibles[k] ?? 0,
                    pBMoyen: (sommePB[k] ?? 0.0) /
                        (nbMesuresDisponibles[k] ?? 1),
                    pSMoyen: (sommePS[k] ?? 0.0) /
                        (nbMesuresDisponibles[k] ?? 1),
                    m1Moyen: (sommeM1[k] ?? 0.0) /
                        (nbMesuresDisponibles[k] ?? 1),
                    m2Moyen: (sommeM2[k] ?? 0.0) /
                        (nbMesuresDisponibles[k] ?? 1),
                    m3Moyen: (sommeM3[k] ?? 0.0) /
                        (nbMesuresDisponibles[k] ?? 1),
                    motifsIndisponibilite: Map<String, int>.unmodifiable(
                      motifsMesureIndisponible[k] ?? const <String, int>{},
                    ),
                  ),
            },
          ),
          nbMesuresIndisponiblesTotal:
              nbMesuresIndisponibles.values.fold(0, (int a, int b) => a + b),
          pmu: Map<int, _BilanReferencesPmu>.unmodifiable(<int, _BilanReferencesPmu>{
            for (final int k in StatistiquesComparatives.kProfondeursPari)
              if ((nbPmuAppariees[k] ?? 0) > 0)
                k: _BilanReferencesPmu(
                  profondeur: k,
                  nbAppariees: nbPmuAppariees[k] ?? 0,
                  perfPmuT0: (sommePmuT0[k] ?? 0.0) / (nbPmuAppariees[k] ?? 1),
                  perfPmuT10:
                      (sommePmuT10[k] ?? 0.0) / (nbPmuAppariees[k] ?? 1),
                  nbT10MeilleureQueT0: nbPmuT10MeilleureQueT0[k] ?? 0,
                ),
          }),
          nbPronosticsIdentiques: identiques,
          nbPronosticsChampIdentiqueOrdreDifferent:
              champIdentiqueOrdreDifferent,
          amplitudeMoyenne: nbAmplitudes > 0 ? sommeEcart / nbAmplitudes : null,
          amplitudeMaximale: nbAmplitudes > 0 ? maxEcart : null,
          nbAmplitudesMesurables: nbAmplitudes,
          nbChevauxDeplaces: nbDeplaces,
          nbEntrees: entrees,
          nbSorties: sorties,
          rangMoyenB: nbRangMesurable > 0
              ? sommeRangB / nbRangMesurable
              : null,
          rangMoyenS: nbRangMesurable > 0
              ? sommeRangS / nbRangMesurable
              : null,
          nbRangMoyenMesurable: nbRangMesurable,
          referencePMU: Map<ReferenceTemporelle, int>.unmodifiable(refs),
          nbRefPmuT0: refs[ReferenceTemporelle.pmuT0] ?? 0,
          nbRefPmuT10: refs[ReferenceTemporelle.pmuT10] ?? 0,
        );
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = 'Lecture impossible : $e';
      });
    }
  }

  /// ★ D1 — APPARIE DEUX CARTES DE SIMULATIONS PAR IDENTITÉ.
  ///
  /// Rend une [_ComparaisonSimulations] dont les DEUX bilans portent sur les
  /// MÊMES `cle_identite`. Une course simulable d'un seul côté est ÉCARTÉE des
  /// deux bilans comparés, et son motif est conservé.
  ///
  /// ⚠️ POURQUOI CE N'EST PAS UN `where` SUR LES CLÉS COMMUNES SEULEMENT :
  ///    la consigne exige les MOTIFS d'exclusion. Une course écartée sans motif
  ///    rendrait le bilan incompréhensible (« pourquoi 7 et pas 10 ? »). On
  ///    construit donc les deux cartes restreintes ET les trois décomptes
  ///    d'exclusion.
  ///
  /// ⚠️ La comparaison ne porte QUE sur les courses où LES DEUX simulations sont
  ///    exploitables. Comparer un bilan à 10 courses avec un bilan à 7 courses
  ///    produirait deux taux dont la différence ne mesurerait pas l'effet du
  ///    PMU, mais la différence de population.
  static _ComparaisonSimulations _apparierSimulations({
    required String libelleTypePari,
    required int profondeur,
    required Map<String, ResultatSimule<ResultatSimulationPari>> iaInitiale,
    required Map<String, ResultatSimule<ResultatSimulationPari>> iaPmu,
  }) {
    final Set<String> toutes = <String>{
      ...iaInitiale.keys,
      ...iaPmu.keys,
    };

    final Map<String, ResultatSimule<ResultatSimulationPari>> appariesB =
        <String, ResultatSimule<ResultatSimulationPari>>{};
    final Map<String, ResultatSimule<ResultatSimulationPari>> appariesS =
        <String, ResultatSimule<ResultatSimulationPari>>{};

    final Map<String, int> motifsBSeule = <String, int>{};
    final Map<String, int> motifsSSeule = <String, int>{};
    int excluesBSeule = 0;
    int excluesSSeule = 0;
    int excluesDeux = 0;

    for (final String cle in toutes) {
      final ResultatSimule<ResultatSimulationPari>? rb = iaInitiale[cle];
      final ResultatSimule<ResultatSimulationPari>? rs = iaPmu[cle];
      final bool dispoB = rb != null && rb.estDisponible;
      final bool dispoS = rs != null && rs.estDisponible;

      if (dispoB && dispoS) {
        appariesB[cle] = rb;
        appariesS[cle] = rs;
        continue;
      }
      if (dispoB && !dispoS) {
        excluesBSeule++;
        final String motif = rs == null
            ? 'aucune simulation produite pour IA + PMU'
            : (rs.motifIndisponibilite ?? 'indisponible sans motif');
        motifsBSeule[motif] = (motifsBSeule[motif] ?? 0) + 1;
        continue;
      }
      if (!dispoB && dispoS) {
        excluesSSeule++;
        final String motif = rb == null
            ? 'aucune simulation produite pour IA initiale'
            : (rb.motifIndisponibilite ?? 'indisponible sans motif');
        motifsSSeule[motif] = (motifsSSeule[motif] ?? 0) + 1;
        continue;
      }
      excluesDeux++;
    }

    return _ComparaisonSimulations(
      libelleTypePari: libelleTypePari,
      profondeur: profondeur,
      bilanIAInitiale: StatistiquesComparatives.agreger(
        libelleTypePari: libelleTypePari,
        miseParCourse: kMiseSimulation,
        resultats: appariesB,
      ),
      bilanIAPmu: StatistiquesComparatives.agreger(
        libelleTypePari: libelleTypePari,
        miseParCourse: kMiseSimulation,
        resultats: appariesS,
      ),
      nbIdentitesExaminees: toutes.length,
      nbIdentitesAppariees: appariesB.length,
      nbExcluesIAInitialeSeule: excluesBSeule,
      nbExcluesIAPmuSeule: excluesSSeule,
      nbExcluesDesDeuxCotes: excluesDeux,
      motifsExclusionIAInitialeSeule:
          Map<String, int>.unmodifiable(motifsBSeule),
      motifsExclusionIAPmuSeule: Map<String, int>.unmodifiable(motifsSSeule),
    );
  }

  /// Traduit `VerdictVerrouillage` en libellés contractuels.
  ///
  /// ⚠️ ARB-53 — `VerdictVerrouillage` porte désormais QUATRE valeurs, et
  ///    « retardée » n'est plus fusionnée avec « manquée ». La distinction est
  ///    statistiquement significative : un verrou posé en retard protège un
  ///    état B réel, un verrou manqué ne protège rien.
  static String _libelleVerrou(VerdictVerrouillage v) {
    switch (v) {
      case VerdictVerrouillage.poseNormale:
        return 'Clôture normale';
      case VerdictVerrouillage.poseRetardee:
        return 'Clôture retardée';
      case VerdictVerrouillage.manquee:
        return 'Clôture manquée (T−10 révolu sans verrou)';
      case VerdictVerrouillage.indeterminate:
        return 'Clôture indéterminée (aucun verrou conservé)';
    }
  }

  /// Le champ des partants a-t-il changé entre l'instantané et l'actualisation ?
  ///
  /// ⚠️ Lecture de `c56_actualisation.champ_evolue`, colonne écrite par
  ///    `persistance_actualisation_t0.dart` sous la forme `1` / `0`. `null`
  ///    (colonne absente) n'est PAS interprété comme « pas d'évolution » : on
  ///    répond `false` faute de pouvoir affirmer le contraire, et aucune
  ///    situation n'est alors revendiquée.
  Future<bool> _champARemue(String cleIdentite) async {
    final DepotSqlite? depot = _depot;
    if (depot == null) return false;
    final List<Map<String, Object?>> lignes =
        await depot.requeteBruteParametree(
      'SELECT a.champ_evolue FROM c56_actualisation a '
      'JOIN c56_pronostic_initial p ON p.id = a.id_pronostic_initial '
      'WHERE p.cle_identite = ? AND a.champ_evolue = 1 LIMIT 1',
      <Object?>[cleIdentite],
    );
    return lignes.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    if (_chargement) {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
        ),
      );
    }
    if (_erreur != null) {
      return _cadre(
        titre: '🔬 Statistiques comparatives',
        enfants: <Widget>[
          Text(
            _erreur!,
            style: const TextStyle(color: Colors.white60, fontSize: 13),
          ),
        ],
      );
    }
    final _AnalyseCohorte a = _analyse!;
    if (a.nbCoursesConservees == 0) {
      return _cadre(
        titre: '🔬 Statistiques comparatives',
        enfants: <Widget>[
          const Text(
            'Aucun pronostic conservé sur cet appareil. Ces statistiques '
            'apparaîtront dès qu\'un pronostic aura été enregistré.',
            style: TextStyle(color: Colors.white60, fontSize: 13),
          ),
        ],
      );
    }

    return _cadre(
      titre: '🔬 Statistiques comparatives — IA initiale vs IA + PMU',
      enfants: <Widget>[
        _buildEffectifs(a),
        const SizedBox(height: 14),
        _buildReferences(a),
        const SizedBox(height: 14),
        _buildPerformances(a),
        const SizedBox(height: 14),
        _buildMesuresM1M2M3(a),
        const SizedBox(height: 14),
        _buildAjustements(a),
        const SizedBox(height: 14),
        _buildRangMoyen(a),
        const SizedBox(height: 14),
        _buildMouvements(a),
        const SizedBox(height: 14),
        _buildSituations(a),
        const SizedBox(height: 14),
        _buildSimulations(a),
        const SizedBox(height: 12),
        _buildAvertissement(),
      ],
    );
  }

  // ── Cadre général ─────────────────────────────────────────────────────────
  Widget _cadre({required String titre, required List<Widget> enfants}) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _gold.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            titre,
            style: const TextStyle(
              color: _gold,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          ...enfants,
        ],
      ),
    );
  }

  Widget _sousTitre(String texte) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text(
          texte,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _ligne(String libelle, String valeur, {Color? couleur}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              flex: 3,
              child: Text(
                libelle,
                style: const TextStyle(color: Colors.white54, fontSize: 12.5),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                valeur,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: couleur ?? Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );

  // ── Effectifs : la base de toute lecture honnête ───────────────────────────
  Widget _buildEffectifs(_AnalyseCohorte a) {
    final int examinees =
        a.nbCoursesConservees > 200 ? 200 : a.nbCoursesConservees;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Effectifs de la cohorte'),
        _ligne('Courses conservées', '${a.nbCoursesConservees}'),
        _ligne('Courses examinées (200 max)', '$examinees'),
        _ligne('Avec état IA initial ET actualisé',
            '${a.nbCoursesAvecEtatComplet}'),
        _ligne('Avec résultat officiel exploitable',
            '${a.nbCoursesAvecResultatOfficiel}'),
        if (a.exclusions.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          const Text(
            'Courses exclues, avec leur motif :',
            style: TextStyle(color: Colors.white54, fontSize: 12.5),
          ),
          for (final MapEntry<String, int> e in a.exclusions.entries)
            _ligne('· ${e.key}', '${e.value}',
                couleur: Colors.orange.shade300),
        ],
        if (a.identitesNonResolues.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          const Text(
            'Identités PMU non rapprochables (cause de l\'absence de résultat) :',
            style: TextStyle(color: Colors.white54, fontSize: 12.5),
          ),
          for (final MapEntry<String, int> e in a.identitesNonResolues.entries)
            _ligne('· ${e.key}', '${e.value}',
                couleur: Colors.amberAccent),
        ],
      ],
    );
  }

  // ── Les quatre références temporelles ─────────────────────────────────────
  Widget _buildReferences(_AnalyseCohorte a) {
    int n(ReferenceTemporelle r) => a.referencePMU[r] ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Références temporelles disponibles'),
        _ligne('① IA initiale à T₀', '${n(ReferenceTemporelle.iaInitialeT0)}',
            couleur: Colors.lightBlueAccent),
        _ligne('② PMU à T₀', '${n(ReferenceTemporelle.pmuT0)}',
            couleur: a.nbRefPmuT0 == 0 ? Colors.white38 : Colors.tealAccent),
        _ligne('③ IA + PMU à T−10', '${n(ReferenceTemporelle.iaPmuT10)}',
            couleur: Colors.lightBlueAccent),
        _ligne('④ PMU à T−10', '${n(ReferenceTemporelle.pmuT10)}',
            couleur: a.nbRefPmuT10 == 0 ? Colors.white38 : Colors.tealAccent),
        if (a.nbRefPmuT0 == 0 || a.nbRefPmuT10 == 0)
          const Padding(
            padding: EdgeInsets.only(top: 5),
            child: Text(
              'Une référence PMU absente n\'est jamais remplacée par une '
              'référence plus récente, ni reconstruite à partir du pronostic.',
              style: TextStyle(color: Colors.white38, fontSize: 11.5),
            ),
          ),
        const SizedBox(height: 9),
        const Text(
          '★ Comparaison PMU T₀ → T−10 (courses où LES DEUX références '
          'existent) :',
          style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700),
        ),
        if (a.pmu.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Indisponible : aucune course ne possède les DEUX références PMU '
              'avec un TOP k calculable. Aucun compteur ne remplace une '
              'comparaison.',
              style: TextStyle(color: Colors.white38, fontSize: 11.5),
            ),
          )
        else
          for (final MapEntry<int, _BilanReferencesPmu> e in a.pmu.entries)
            _ligne(
              'TOP ${e.key} : T₀ ${e.value.perfPmuT0.toStringAsFixed(3)} → '
              'T−10 ${e.value.perfPmuT10.toStringAsFixed(3)} '
              '(${e.value.nbT10MeilleureQueT0}/${e.value.nbAppariees})'
              ' · IC 95 % ${StatistiquesComparatives.bornesWilson95(e.value.nbT10MeilleureQueT0, e.value.nbAppariees)}',
              '',
            ),
      ],
    );
  }

  // ── Performances par profondeur ───────────────────────────────────────────
  Widget _buildPerformances(_AnalyseCohorte a) {
    if (a.profondeurs.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sousTitre('Performances par profondeur de classement'),
          const Text(
            'Indisponible : aucune course ne permet de calculer un TOP k '
            'comparable sur les deux états. Ce n\'est pas un échec, c\'est une '
            'absence de donnée.',
            style: TextStyle(color: Colors.white38, fontSize: 12.5),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Performances par profondeur de classement'),
        const Text(
          'Chaque profondeur est rapportée à SON propre effectif mesurable, '
          'jamais au nombre général de courses avec résultat. ⚠️ Un TOP k n\'est '
          'PAS un pari de type k.',
          style: TextStyle(color: Colors.white38, fontSize: 11.5),
        ),
        const SizedBox(height: 7),
        _ligne('Courses avec résultat officiel (général)',
            '${a.nbCoursesAvecResultatOfficiel}'),
        const SizedBox(height: 5),
        for (final MapEntry<int, int> e in a.profondeurs.entries) ...<Widget>[
          //   ⚠️ NUMÉRATEUR ET DÉNOMINATEUR SONT CEUX DE LA PROFONDEUR. Le
          //      second terme est `e.value`, JAMAIS
          //      `a.nbCoursesAvecResultatOfficiel` : c'est la correction D3.
          _ligne(
            'TOP ${e.key} — mesurables',
            '${(a.profondeursAmeliorees[e.key] ?? 0) + (a.profondeursDefavorables[e.key] ?? 0) + (a.profondeursInchangees[e.key] ?? 0)} / ${e.value}'
            '${e.value == 0 ? "  (sur ${a.profondeursExaminables[e.key] ?? 0} interrogeable(s))" : ""}',
          ),
          _ligne(
            '   · IA + PMU meilleure',
            '${a.profondeursAmeliorees[e.key] ?? 0} / ${e.value}'
            '${e.value > 0 ? " (${((a.profondeursAmeliorees[e.key] ?? 0) / e.value * 100).toStringAsFixed(1)} %)" : ""}'
            ' · IC 95 % ${StatistiquesComparatives.bornesWilson95(a.profondeursAmeliorees[e.key] ?? 0, e.value)}',
            couleur: Colors.lightGreenAccent,
          ),
          _ligne(
            '   · IA + PMU moins bonne',
            '${a.profondeursDefavorables[e.key] ?? 0} / ${e.value}'
            ' · IC 95 % ${StatistiquesComparatives.bornesWilson95(a.profondeursDefavorables[e.key] ?? 0, e.value)}',
            couleur: Colors.orangeAccent,
          ),
          _ligne(
            '   · sans différence',
            '${a.profondeursInchangees[e.key] ?? 0} / ${e.value}',
          ),
          // ★ E10-07 : zéro mesuré, non évaluable, indisponible et cohorte
          //   vide sont quatre états distincts, nommés.
          _ligne(
            '   · état de la mesure',
            StatistiquesComparatives.libelleEtatProfondeur(
              nbCourses: a.nbCoursesConservees,
              examinables: a.profondeursExaminables[e.key] ?? 0,
              mesurables: e.value,
            ),
            couleur: Colors.white54,
          ),
        ],
      ],
    );
  }

  // ── ★ D2 — VALEURS M1 / M2 / M3 RÉELLEMENT MESURÉES ───────────────────────
  Widget _buildMesuresM1M2M3(_AnalyseCohorte a) {
    if (a.mesures.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sousTitre('Mesures M1 / M2 / M3'),
          Text(
            'Indisponible : aucune mesure n\'a pu être produite '
            '(${a.nbMesuresIndisponiblesTotal} course(s) sans état complet). '
            'Aucune valeur numérique n\'est affichée faute de mesure réelle.',
            style: const TextStyle(color: Colors.white38, fontSize: 12.5),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Mesures M1 / M2 / M3 — valeurs effectivement mesurées'),
        const Text(
          'M1 = P(C) − P(B) · M2 = P(S) − P(C) · M3 = P(S) − P(B) = M1 + M2. '
          'Moyennes sur les seules courses mesurables de chaque profondeur.',
          style: TextStyle(color: Colors.white38, fontSize: 11.5),
        ),
        const SizedBox(height: 7),
        for (final MapEntry<int, _BilanMesure> e in a.mesures.entries) ...<Widget>[
          Text(
            'TOP ${e.key} — ${e.value.nbDisponibles} mesure(s) sur '
            '${e.value.nbExaminees} course(s) examinée(s)',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          _ligne('   P(B) IA initiale',
              e.value.pBMoyen.toStringAsFixed(4)),
          _ligne('   P(S) IA + PMU', e.value.pSMoyen.toStringAsFixed(4)),
          _ligne('   M1 = P(C) − P(B)', e.value.m1Moyen.toStringAsFixed(4),
              couleur: Colors.lightBlueAccent),
          _ligne('   M2 = P(S) − P(C)', e.value.m2Moyen.toStringAsFixed(4),
              couleur: Colors.white54),
          _ligne('   M3 = P(S) − P(B)', e.value.m3Moyen.toStringAsFixed(4),
              couleur: Colors.lightBlueAccent),
          if (e.value.nbIndisponibles > 0)
            for (final MapEntry<String, int> m
                in e.value.motifsIndisponibilite.entries)
              _ligne('   · indisponible : ${m.key}', '${m.value}',
                  couleur: Colors.orange.shade300),
          const SizedBox(height: 6),
        ],
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Text(
            '⚠️ M2 = 0 est la CONSÉQUENCE MATHÉMATIQUE de λ = 0 (β = 1 ⇒ S = C). '
            'Ce n\'est PAS une mesure de l\'apport des 18 coefficients externes, '
            'qui restent non activés et non mesurés ici.',
            style: TextStyle(color: Colors.orangeAccent, fontSize: 11.5),
          ),
        ),
      ],
    );
  }

  // ── ★ D4 — CATÉGORISATION DES AJUSTEMENTS, ENFIN VISIBLE ──────────────────
  Widget _buildAjustements(_AnalyseCohorte a) {
    if (a.ajustements.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sousTitre('Ajustements — qualification par indicateur'),
          const Text(
            'Indisponible : aucune qualification n\'a pu être produite. Une '
            'absence de donnée n\'est jamais qualifiée « sans effet ».',
            style: TextStyle(color: Colors.white38, fontSize: 12.5),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Ajustements — qualification par indicateur'),
        const Text(
          'Bénéfique / Défavorable / Sans effet / Non évaluable. Proportions '
          'calculées sur les seules courses ÉVALUÉES : les non évaluables ne '
          'sont ni un succès ni un échec. Aucun score global.',
          style: TextStyle(color: Colors.white38, fontSize: 11.5),
        ),
        const SizedBox(height: 7),
        for (final MapEntry<String, BilanAjustements> e
            in a.ajustements.entries) ...<Widget>[
          Text(
            '${e.key}'
            '${e.value.sens == SensPerformance.inferieurEstMeilleur ? "  (plus petit = meilleur)" : ""}',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          _ligne(
            '   Bénéfique',
            '${e.value.nbBenefiques} / ${e.value.nbEvalues}'
            '${e.value.tauxBenefiques == null ? "" : " (${(e.value.tauxBenefiques! * 100).toStringAsFixed(1)} %)"}'
            ' · IC 95 % ${StatistiquesComparatives.bornesWilson95(e.value.nbBenefiques, e.value.nbEvalues)}',
            couleur: Colors.lightGreenAccent,
          ),
          _ligne(
            '   Défavorable',
            '${e.value.nbDefavorables} / ${e.value.nbEvalues}'
            '${e.value.tauxDefavorables == null ? "" : " (${(e.value.tauxDefavorables! * 100).toStringAsFixed(1)} %)"}'
            ' · IC 95 % ${StatistiquesComparatives.bornesWilson95(e.value.nbDefavorables, e.value.nbEvalues)}',
            couleur: Colors.orangeAccent,
          ),
          _ligne(
            '   Sans effet',
            '${e.value.nbSansEffet} / ${e.value.nbEvalues}',
          ),
          _ligne(
            '   Non évaluable',
            '${e.value.nbNonEvaluables} / ${e.value.nbExamines}',
            couleur: Colors.white54,
          ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  // ── Rang moyen : indicateur effectivement raccordé ─────────────────────────
  Widget _buildRangMoyen(_AnalyseCohorte a) {
    if (a.nbRangMoyenMesurable == 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sousTitre('Rang moyen du TOP3 dans l\'arrivée'),
          const Text(
            'Indisponible : aucun résultat officiel ne permet de classer les '
            'trois premiers chevaux.',
            style: TextStyle(color: Colors.white38, fontSize: 12.5),
          ),
        ],
      );
    }
    final double b = a.rangMoyenB!;
    final double s = a.rangMoyenS!;
    final String sens = s < b
        ? 'amélioration'
        : (s > b ? 'dégradation' : 'inchangé');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Rang moyen du TOP3 dans l\'arrivée'),
        const Text(
          'Plus petit = meilleur. Un cheval non classé est pénalisé à 99, '
          'jamais noté 0.',
          style: TextStyle(color: Colors.white38, fontSize: 11.5),
        ),
        const SizedBox(height: 6),
        _ligne('IA initiale', b.toStringAsFixed(2)),
        _ligne('IA + PMU', s.toStringAsFixed(2)),
        _ligne('Évolution', sens,
            couleur: s < b
                ? Colors.lightGreenAccent
                : (s > b ? Colors.orangeAccent : Colors.white70)),
        _ligne('Courses mesurables', '${a.nbRangMoyenMesurable}'),
      ],
    );
  }

  // ── Mouvements de classement ──────────────────────────────────────────────
  Widget _buildMouvements(_AnalyseCohorte a) {
    final int n = a.nbCoursesAvecEtatComplet;
    if (n == 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sousTitre('Mouvements de classement'),
          const Text(
            'Indisponible : aucune course ne possède les deux états.',
            style: TextStyle(color: Colors.white38, fontSize: 12.5),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Mouvements de classement — sur $n courses'),
        _ligne('Pronostics strictement identiques',
            '${a.nbPronosticsIdentiques}'),
        _ligne('Même champ, ordre différent',
            '${a.nbPronosticsChampIdentiqueOrdreDifferent}'),
        _ligne('Chevaux entrés', '${a.nbEntrees}'),
        _ligne('Chevaux sortis', '${a.nbSorties}'),
        if (a.nbAmplitudesMesurables > 0) ...<Widget>[
          _ligne('Amplitude moyenne des rangs',
              a.amplitudeMoyenne!.toStringAsFixed(2)),
          _ligne('Amplitude maximale', '${a.amplitudeMaximale}'),
          _ligne('Chevaux déplacés (total)', '${a.nbChevauxDeplaces}'),
          _ligne('Courses à amplitude mesurable',
              '${a.nbAmplitudesMesurables}'),
          const Padding(
            padding: EdgeInsets.only(top: 5),
            child: Text(
              '⚠️ Une amplitude mesure un DÉPLACEMENT, pas une amélioration. '
              'Une montée et une descente de même grandeur comptent pareil.',
              style: TextStyle(color: Colors.white38, fontSize: 11.5),
            ),
          ),
        ],
      ],
    );
  }

  // ── Situations contractuelles ─────────────────────────────────────────────
  Widget _buildSituations(_AnalyseCohorte a) {
    if (a.situations.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre('Situations contractuelles rencontrées'),
        for (final MapEntry<String, int> e in a.situations.entries)
          _ligne('· ${e.key}', '${e.value}'),
      ],
    );
  }

  static String _libelle(SituationComparaison s) {
    switch (s) {
      case SituationComparaison.analyseAvecEvolution:
        return 'Évolution du classement';
      case SituationComparaison.analyseSansEvolution:
        return 'Pronostic sans évolution';
      case SituationComparaison.sansDonneesPmu:
        return 'Données PMU indisponibles';
      case SituationComparaison.actualisationNonRealisee:
        return 'Actualisation non réalisée';
      case SituationComparaison.verrouillageNormal:
        return 'Verrouillage (voir état du verrou)';
      case SituationComparaison.courseAnnulee:
        return 'Course annulée';
    }
  }

  // ── Simulations : jamais présentées comme des gains encaissés ─────────────
  Widget _buildSimulations(_AnalyseCohorte a) {
    final String mise = kMiseSimulation.toStringAsFixed(2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _sousTitre(
            'Simulation comparative (mise $mise €/course, par type de pari)'),
        const Text(
          '⚠️ SIMULATION, pas un gain encaissé. Aucun de ces paris n\'a '
          'forcément été joué. Les montants proviennent des rapports '
          'officiellement publiés et du moteur unique de résolution.',
          style: TextStyle(color: Colors.orangeAccent, fontSize: 11.5),
        ),
        const SizedBox(height: 4),
        const Text(
          '★ Deux simulations INDÉPENDANTES par course : l\'une sur le '
          'classement IA INITIALE (T₀), l\'autre sur le classement IA + PMU '
          '(T−10). Les deux cohortes sont appariées sur l\'identité exacte de '
          'la course.',
          style: TextStyle(color: Colors.white54, fontSize: 11.5),
        ),
        const SizedBox(height: 10),
        for (final MapEntry<String, _ComparaisonSimulations> e
            in a.comparaisons.entries) ...<Widget>[
          Text(
            '── ${e.key} ──',
            style: const TextStyle(
              color: _gold,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          _buildBilan('IA INITIALE (T₀) — ${e.key}', e.value.bilanIAInitiale),
          const SizedBox(height: 8),
          _buildBilan('IA + PMU (T−10) — ${e.key}', e.value.bilanIAPmu),
          const SizedBox(height: 8),
          _buildComparaison(e.value),
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  /// La comparaison proprement dite : écarts, courses comparables, exclusions.
  Widget _buildComparaison(_ComparaisonSimulations c) {
    if (!c.estComparable) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'COMPARAISON',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 3, left: 6),
            child: Text(
              'Indisponible : aucune course n\'est simulable des DEUX côtés '
              '(${c.nbIdentitesExaminees} examinée(s), '
              '${c.nbExcluesIAInitialeSeule} côté IA initiale seule, '
              '${c.nbExcluesIAPmuSeule} côté IA + PMU seule, '
              '${c.nbExcluesDesDeuxCotes} des deux côtés). Aucun ROI nul n\'est '
              'affiché à la place.',
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ),
        ],
      );
    }
    final double? ecartRoi = c.ecartRoi;
    final double? ecartNet = c.ecartNet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(
          'COMPARAISON (identités appariées)',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        _ligne('Courses réellement comparables',
            '${c.nbIdentitesAppariees} / ${c.nbIdentitesExaminees}'),
        _ligne(
          'Écart de ROI (IA + PMU − IA initiale)',
          ecartRoi == null
              ? '—'
              : '${(ecartRoi * 100).toStringAsFixed(1)} pts',
          couleur: (ecartRoi ?? 0) >= 0
              ? Colors.lightGreenAccent
              : Colors.orangeAccent,
        ),
        _ligne(
          'Écart de résultat net simulé',
          ecartNet == null ? '—' : '${ecartNet.toStringAsFixed(2)} €',
          couleur: (ecartNet ?? 0) >= 0
              ? Colors.lightGreenAccent
              : Colors.orangeAccent,
        ),
        _ligne('Exclues — IA initiale seule', '${c.nbExcluesIAInitialeSeule}',
            couleur: Colors.orange.shade300),
        _ligne('Exclues — IA + PMU seule', '${c.nbExcluesIAPmuSeule}',
            couleur: Colors.orange.shade300),
        _ligne('Exclues — des deux côtés', '${c.nbExcluesDesDeuxCotes}',
            couleur: Colors.orange.shade300),
        for (final MapEntry<String, int> m
            in c.motifsExclusionIAInitialeSeule.entries)
          _ligne('   · IA initiale seule : ${m.key}', '${m.value}',
              couleur: Colors.orange.shade300),
        for (final MapEntry<String, int> m
            in c.motifsExclusionIAPmuSeule.entries)
          _ligne('   · IA + PMU seule : ${m.key}', '${m.value}',
              couleur: Colors.orange.shade300),
      ],
    );
  }

  Widget _buildBilan(String titre, BilanSimulation b) {
    if (!b.estExploitable) {
      final String motif = b.motifsExclusion.keys.firstOrNull ??
          'aucune course simulable';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            titre,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 3, left: 6),
            child: Text(
              'Indisponible : $motif',
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          titre,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        _ligne('Courses simulables',
            '${b.nbCoursesSimulables} / ${b.nbCoursesExaminees}'),
        _ligne('Gagnantes', '${b.nbGagnantes}'),
        _ligne('Perdantes', '${b.nbPerdantes}'),
        if (b.nbRemboursees > 0)
          _ligne('Remboursées', '${b.nbRemboursees}'),
        _ligne('Mises simulées', '${b.misesEngagees.toStringAsFixed(2)} €'),
        _ligne('Montant reversé', '${b.montantReverse.toStringAsFixed(2)} €'),
        _ligne(
          'ROI simulé',
          b.roi == null ? '—' : '${(b.roi! * 100).toStringAsFixed(1)} %',
          couleur: (b.roi ?? 0) >= 0
              ? Colors.lightGreenAccent
              : Colors.orangeAccent,
        ),
        if (b.motifsExclusion.isNotEmpty)
          for (final MapEntry<String, int> e in b.motifsExclusion.entries)
            _ligne('· exclu : ${e.key}', '${e.value}',
                couleur: Colors.orange.shade300),
      ],
    );
  }

  Widget _buildAvertissement() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(9),
      ),
      child: const Text(
        'Ces statistiques comparatives sont distinctes des statistiques '
        'historiques ci-dessus, qui gardent leurs propres calculs. Elles '
        'n\'influencent ni l\'apprentissage, ni les poids, ni les seuils de '
        'l\'IA. λ = 0 : l\'état IA + PMU et l\'état de contrôle sont le même '
        'état mathématique.',
        style: TextStyle(color: Colors.white38, fontSize: 11.5),
        textAlign: TextAlign.center,
      ),
    );
  }
}
