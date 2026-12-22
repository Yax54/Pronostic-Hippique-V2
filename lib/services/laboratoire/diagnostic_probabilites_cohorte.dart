/// ═══════════════════════════════════════════════════════════════════════════
///  ARB-A11 — RACCORDEMENT DIAGNOSTIQUE EFFECTIF DES PROBABILITÉS
///  Laboratoire IA — LECTURE SEULE, HORS APPRENTISSAGE
/// ═══════════════════════════════════════════════════════════════════════════
///
///  RÔLE
///  ────
///  Jusqu'à ce fichier, le diagnostic de probabilités d'ARB-A11 était CALCULÉ
///  dans deux services (`ia_pronostic_engine.dart:728`, `instantane_t0.dart:927`)
///  et consommé par AUCUN affichage : `kArbA11BasculeAffichage` valait `false`
///  et n'était lu nulle part. Le calcul existait, la mesure n'était pas
///  PUBLIÉE. C'est cette lacune que ce fichier ferme.
///
///  Il lit la cohorte RÉELLE conservée par le chantier 56 (`c56_*`), calcule
///  les quatre grandeurs DISTINCTES exigées par l'arbitrage, et rend un
///  agrégat mesurable. Il n'écrit rien, ne consulte aucune horloge, et n'est
///  appelé par aucun chemin de décision.
///
///  ── LES QUATRE GRANDEURS, ET POURQUOI ELLES NE DOIVENT JAMAIS ÊTRE FONDUES ─
///
///   ① SCORE IA — `score_brut` / `score_normalise`. Une note relative au
///      peloton. Elle ne s'interprète pas comme une fréquence, et sa somme
///      par course vaut 5,42 (mesuré), ce qui interdit d'en faire une
///      probabilité.
///   ② PROBABILITÉ DE VICTOIRE — `softmax(β·C)`, β = 0,0620. Somme à 1 par
///      course. C'est la seule des quatre qui soit une probabilité de
///      victoire au sens strict.
///   ③ PROBABILITÉ DE PAIEMENT — modèle de Harville à partir des
///      probabilités de victoire. ⚠️ MESURÉ TROP OPTIMISTE pour les favoris
///      (80,7 % prévus contre 64,3 % payés, §7 de la recherche). Elle est
///      publiée AVEC sa réserve, jamais comme un taux de réussite attendu.
///   ④ PROBABILITÉ DE BÉNÉFICE NET — `p_paiement · cote − 1`. Négative ⇒ le
///      pari est perdant en espérance. ⚠️ Elle exige la COTE, qui n'est PAS
///      conservée dans les tables `c56_*` : sans cote fournie par l'appelant,
///      elle est déclarée INDISPONIBLE avec son motif. On ne la remplace pas
///      par zéro, qui se lirait « équilibre ».
///
///  ── CE QUE CE FICHIER NE FAIT PAS, PAR CONSTRUCTION ───────────────────────
///
///   · il n'écrit RIEN : ni table, ni préférence, ni ligne ;
///   · il ne touche NI les sept seuils, NI la cascade de recommandation,
///     NI la mise, NI l'apprentissage, NI le β = 1 du chantier 56 ;
///   · il ne modifie AUCUN attendu : il mesure ce qui est déjà conservé ;
///   · il ne fabrique aucun diagnostic rétroactif : une course sans bruts
///     conservés est EXCLUE avec son motif, pas reconstruite ;
///   · il n'importe NI `IaMemoryService`, NI `ia_memory_service`, NI aucun
///     service d'apprentissage. La séparation est structurelle, pas
///     déclarative.
///
///  ── LA DISTINCTION QUE L'ARBITRAGE EXIGE, ET QUI EST ICI EXPLICITE ───────
///
///  ARB-A11 a soldé une dette de vocabulaire : 14,82 % désignait la
///  probabilité ATTRIBUÉE au gagnant, 23,02 % la FRÉQUENCE DE VICTOIRE du
///  1er sélectionné. Ces deux nombres ne mesurent pas la même chose et ne
///  doivent jamais être présentés côte à côte comme comparables. Le couple
///  comparable mesuré était 22,23 % / 20,45 %. Ce fichier rend donc, pour la
///  même population :
///    · `logLossParCourse` — la vraisemblance du GAGNANT (1 tirage/course) ;
///    · `logLossParPartant` — la même, divisée par l'effectif de la course.
///  La seconde n'est pas « meilleure » : elle est plus petite par
///  construction, et les comparer entre cohortes d'effectifs différents est
///  une faute de lecture.
library;

import 'dart:math' as math;

import '../diagnostic_probabilites_ia.dart';
import '../ia_memory_models.dart' show kVersionFormuleCriteres;
import '../verdict_place_reglementaire.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  1. LES QUATRE GRANDEURS D'UNE COURSE
// ═══════════════════════════════════════════════════════════════════════════

/// ★ PC-21 — ESPÉRANCE DE RENDEMENT NET PAR EURO MISÉ, ou son motif
/// d'indisponibilité.
///
/// ⚠️ RECTIFICATION DE TERMINOLOGIE (PC-21). Ce que cette classe porte n'est
///    PAS une « probabilité de bénéfice net » : une probabilité est bornée à
///    [0, 1], et `p · cote − 1` ne l'est pas. C'est une ESPÉRANCE de rendement
///    net, exprimée en euros gagnés par euro misé. La valeur 0,0 signifie
///    « équilibre théorique », jamais « équilibre parfait constaté ».
///
/// ⚠️ RECTIFICATION DE COHÉRENCE (PC-21). Le calcul était
///    `p_paiement · cote − 1`, où `p_paiement` est une probabilité de PAIEMENT en
///    Simple Placé (Harville) et la cote une cote Simple Gagnant : deux
///    grandeurs de natures différentes, donc un produit dépourvu de sens.
///    La seule combinaison homogène est celle d'une probabilité de VICTOIRE et
///    d'un multiplicateur brut du MÊME pari :
///
///        espérance nette par euro misé = p_victoire · multiplicateur_brut − 1
///
///    où le multiplicateur inclut la mise (convention établie et vérifiée :
///    `gain_calculator.dart` calcule `retour = mise * coteGagnant`).
///
/// ⚠️ Une cote Simple Gagnant n'est JAMAIS combinée à `paiementSoftmax`.
///    Aucun rapport Placé n'est fabriqué : le multiplicateur correspondant
///    n'est pas conservé, donc l'espérance Placée reste INDISPONIBLE.
///
/// ⚠️ Pourquoi une classe et non un `double?` : « espérance nulle » (`0.0`,
///    un fait calculé) et « non calculable faute de cote » sont deux choses
///    différentes. Les confondre ferait passer une absence de donnée pour un
///    équilibre parfait.
/// ⚠️ Ce n'est pas un ROI officiel, ni une preuve de rentabilité établie sur
///    des rapports réellement payés : c'est une espérance théorique.
class BeneficeNet {
  const BeneficeNet.disponible(this.valeur, {this.cote})
      : motif = null;

  const BeneficeNet.indisponible(String this.motif)
      : valeur = null,
        cote = null;

  /// `p_victoire · multiplicateur_brut − 1`. `null` si indisponible.
  final double? valeur;

  /// Motif d'indisponibilité. `null` si calculé.
  final String? motif;

  /// Multiplicateur effectivement utilisé. `null` si indisponible.
  final double? cote;

  bool get estDisponible => valeur != null;
}

/// Motif : aucune cote n'est conservée pour cette course.
///
/// ⚠️ RECTIFICATION (PC-21). Ce commentaire affirmait que la cote n'était
///    « pas persistée par `persistance_t0.dart` ». C'était vrai avant le
///    chantier PC-21, plus depuis : `c56_pronostic_initial.contenu` porte
///    désormais `cotes_t0` (et `c56_actualisation.contenu` porte `cotes`).
///    Ce motif ne doit donc plus être produit que lorsque le CONTENU ne porte
///    réellement aucune cote — pas par défaut.
const String kMotifBeneficeCoteNonConservee = 'cote_non_conservee_dans_c56';

/// Motif : aucune cote conservée ne correspond à CE numéro.
const String kMotifBeneficeCoteAbsente = 'cote_absente_pour_ce_numero';

/// Motif : la cote conservée existe mais son texte n'est pas exploitable.
const String kMotifBeneficeCoteIllisible = 'cote_conservee_illisible';

/// Motif : la cote conservée n'est pas admissible pour ce calcul
/// (multiplicateur brut < 1, ou provenance non établie).
const String kMotifBeneficeCoteNonAdmissible = 'cote_non_admissible_pour_le_calcul';

/// Motif : la probabilité de victoire du numéro est absente de la distribution.
const String kMotifBeneficeProbabiliteAbsente = 'probabilite_victoire_absente';

/// Motif : aucune arrivée exploitable, donc aucune cible d'apprentissage.
const String kMotifSansArrivee = 'arrivee_absente_ou_illisible';

/// Motif : la course n'a aucun brut conservé.
const String kMotifSansBruts = 'aucun_score_brut_conserve';

/// Motif : le gagnant de l'arrivée n'appartient pas à la distribution.
///
/// ⚠️ Ce cas n'est PAS une erreur : le champ analysé à T₀ peut légitimement
///    ne pas contenir le gagnant (non-partant découvert, arrivée corrigée).
///    Il est EXCLU de la log-loss, avec son motif, et il est COMPTÉ : une
///    exclusion silencieuse biaiserait la mesure.
const String kMotifGagnantHorsDistribution = 'gagnant_hors_distribution';

/// Toutes les grandeurs d'une course, conservées ensemble.
///
/// ⚠️ Aucune n'est dérivable d'une autre : c'est précisément la leçon
///    d'ARB-A11. On ne rend donc jamais l'une « à la place » d'une autre.
class MesureCourseProbabilites {
  const MesureCourseProbabilites({
    required this.cleIdentite,
    required this.idPronostic,
    required this.effectif,
    required this.nbInscritsConserves,
    required this.placesPayees,
    required this.victoireSoftmax,
    required this.victoireHistorique,
    required this.paiementSoftmax,
    required this.beneficeNet,
    required this.numeroGagnant,
    required this.scoreBrutGagnant,
    required this.motifExclusionLogLoss,
    required this.arriveePayee,
    this.discipline = kDisciplineInconnue,
  });

  final String cleIdentite;

  /// Clé primaire `c56_pronostic_initial.id`.
  final String idPronostic;

  /// ★ §5.1 — DISCIPLINE DE LA COURSE, telle que CONSERVÉE dans l'instantané T₀
  /// (`InstantaneT0.disciplineNormalisee`, sérialisée dans `contenu`).
  ///
  /// ⚠️ C'est un CRITÈRE DE COHORTE, pas une pondération. La discipline ne
  ///    réintroduit AUCUN apprentissage par discipline : elle sert uniquement à
  ///    découper la MÊME mesure probabilistique en sous-populations homogènes,
  ///    pour que deux nombres ne soient pas comparés entre des populations de
  ///    natures différentes (un Plat de 16 partants et un Trot monté de 12 ne
  ///    se lisent pas de la même façon).
  ///
  /// ⚠️ Elle vaut [kDisciplineInconnue] quand aucune valeur n'est conservée
  ///    pour la course : une absence de discipline est PUBLIÉE comme telle,
  ///    jamais rangée dans « Plat » par défaut.
  final String discipline;

  /// Nombre de partants couverts par la distribution.
  final int effectif;

  /// `c56_pronostic_initial.nombre_partants` tel que CONSERVÉ.
  ///
  /// ⚠️ Ce n'est PAS le nombre d'inscrits au sens réglementaire : c'est
  ///    l'effectif du champ analysé à T₀. Il sert de BORNE INFÉRIEURE au
  ///    calcul des places payées, exactement comme `nbPartantsAnalyses`
  ///    d'ARB-57. On ne le présente jamais comme un nombre d'inscrits.
  final int nbInscritsConserves;

  /// Places payées retenues par la règle réglementaire, ou `null` si
  /// l'effectif conservé ne suffit pas à garantir 3 places.
  final int? placesPayees;

  /// ② Probabilité de victoire — softmax(β·C).
  final DiagnosticProbabilites victoireSoftmax;

  /// Contre-épreuve : la lecture HISTORIQUE `score/100`, qui n'est pas une
  /// probabilité. Conservée pour que l'erreur reste mesurable.
  final DiagnosticProbabilites victoireHistorique;

  /// ③ Probabilité de PAIEMENT par numéro (Harville). ⚠️ Réserve mesurée :
  ///    trop optimiste pour les favoris (80,7 % prévus / 64,3 % payés).
  final Map<String, double> paiementSoftmax;

  /// ④ ESPÉRANCE de rendement net par euro misé, par numéro.
  ///
  /// ⚠️ PC-21 — le nom du CHAMP est conservé (`beneficeNet`) pour ne pas
  ///    casser ses consommateurs, mais ce qu'il porte n'est PAS une probabilité :
  ///    voir [BeneficeNet]. Indisponible sans cote conservée.
  final Map<String, BeneficeNet> beneficeNet;

  /// Numéro du gagnant selon l'arrivée conservée. `null` si aucune arrivée.
  final String? numeroGagnant;

  /// `null` quand la course entre dans la log-loss ; sinon le MOTIF d'exclusion.
  final String? motifExclusionLogLoss;

  /// Numéros payés (dans l'ordre de l'arrivée) si l'arrivée est exploitable.
  final List<String> arriveePayee;

  bool get compteDansLogLoss => motifExclusionLogLoss == null;

  /// ① Le SCORE BRUT du gagnant, tel qu'il est CONSERVÉ.
  ///
  /// ⚠️ C'est la PREMIÈRE des quatre grandeurs, et la seule qui ne soit pas
  ///    une probabilité. Elle est publiée pour que la distinction d'ARB-A11
  ///    (« le score n'est pas une probabilité ») soit VISIBLE dans la sortie
  ///    et non seulement dans un commentaire.
  final double? scoreBrutGagnant;

  /// ② Probabilité de victoire attribuée au gagnant.
  double? get probabiliteVictoireGagnant =>
      numeroGagnant == null ? null : victoireSoftmax.probabilites[numeroGagnant];

  /// Contre-épreuve historique de ②.
  double? get probabiliteHistoriqueGagnant => numeroGagnant == null
      ? null
      : victoireHistorique.probabilites[numeroGagnant];

  /// TOP n selon ②, dans l'ordre décroissant.
  List<String> topSoftmax(int n) => _top(victoireSoftmax.probabilites, n);

  /// TOP n selon la lecture HISTORIQUE.
  List<String> topHistorique(int n) => _top(victoireHistorique.probabilites, n);

  /// Numéros du TOP n qui sont EFFECTIVEMENT payés.
  ///
  /// ⚠️ « payé » au sens RÉGLEMENTAIRE (places payées de la course), et non
  ///    « dans les trois premiers ». Un rang 3 sur 5 partants n'est pas payé.
  int payesParmi(List<String> numeros) {
    if (arriveePayee.isEmpty) return 0;
    int n = 0;
    for (final String num in numeros) {
      if (arriveePayee.contains(num)) n++;
    }
    return n;
  }

  static List<String> _top(Map<String, double> p, int n) {
    final List<MapEntry<String, double>> e = p.entries.toList()
      ..sort((MapEntry<String, double> a, MapEntry<String, double> b) {
        final int c = b.value.compareTo(a.value);
        // Départage DÉTERMINISTE par numéro : sans lui, deux partants à
        // probabilité égale changeraient de place d'un appel à l'autre, et
        // la mesure ne serait pas reproductible.
        return c != 0 ? c : a.key.compareTo(b.key);
      });
    return <String>[for (final MapEntry<String, double> x in e.take(n)) x.key];
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  2. L'AGRÉGAT D'UNE COHORTE
// ═══════════════════════════════════════════════════════════════════════════

/// Résultat agrégé d'une cohorte. Toutes les valeurs sont MESURÉES sur les
/// courses effectivement conservées ; aucune n'est extrapolée.
class DiagnosticCohorte {
  const DiagnosticCohorte({
    required this.nbCoursesLues,
    required this.nbCoursesMesurables,
    required this.nbCoursesAvecPlacesPayees,
    required this.exclusions,
    required this.effectifCumule,
    required this.logLossParCourseSoftmax,
    required this.logLossParCourseHistorique,
    required this.brierParPartantSoftmax,
    required this.brierParPartantHistorique,
    required this.top3PayesSoftmax,
    required this.top3PayesHistorique,
    required this.top3Evaluables,
    required this.nbEsperancesExploitables,
    required this.nbEsperancesNonExploitables,
    required this.motifsEsperanceExclusion,
    required this.lignes,
    required this.versionFormule,
    this.parDiscipline = const <String, DiagnosticParDiscipline>{},
  });

  /// Nombre de lignes `c56_pronostic_initial` lues.
  final int nbCoursesLues;

  /// Nombre de courses entrées dans la log-loss.
  final int nbCoursesMesurables;

  /// Nombre de courses dont les places payées ont pu être établies.
  final int nbCoursesAvecPlacesPayees;

  /// Courses exclues, par MOTIF. Jamais un total muet.
  final Map<String, int> exclusions;

  /// Somme des effectifs des courses mesurables — le dénominateur de la
  /// log-loss « par partant ».
  final int effectifCumule;

  /// −ln p(gagnant), moyennée sur les courses. `null` si aucune course.
  final double? logLossParCourseSoftmax;
  final double? logLossParCourseHistorique;

  /// La MÊME erreur, divisée par l'effectif de chaque course puis moyennée
  /// sur les partants. ⚠️ Plus petite par construction : elle ne se compare
  /// pas à la précédente, et ne s'interprète pas comme « meilleure ».
  final double? brierParPartantSoftmax;
  final double? brierParPartantHistorique;

  /// Nombre de courses où le TOP 3 softmax contient exactement `k` payés,
  /// indexé par `k`. Sert à publier la fréquence de paiement du TOP 3.
  final Map<int, int> top3PayesSoftmax;
  final Map<int, int> top3PayesHistorique;

  /// Nombre de courses où le paiement du TOP 3 est évaluable.
  final int top3Evaluables;

  /// ★ PC-21 — UNITÉ DE COMPTAGE : LE CHEVAL (une observation = un
  /// partant d'une course). Ce n'est ni un nombre de courses, ni un nombre de
  /// paris : chaque partant porteur d'une cote conservée compte pour un.
  ///
  /// Nombre de partants dont l'espérance de rendement net est CALCULÉE.
  final int nbEsperancesExploitables;

  /// Nombre de partants dont l'espérance n'est PAS calculable, tous motifs
  /// confondus. ⚠️ Ce n'est jamais un zéro : ces partants sont EXCLUS du
  /// calcul, pas valorisés à 0.
  final int nbEsperancesNonExploitables;

  /// Motifs de non-calcul, par libellé stable. Même forme que [exclusions]
  /// (jamais un total muet). Un motif distinct par cause distincte.
  final Map<String, int> motifsEsperanceExclusion;

  final List<MesureCourseProbabilites> lignes;

  /// Version méthodologique LUE dans les préférences par l'appelant, ou
  /// `null` si inconnue. ⚠️ On ne la déduit pas de la version du code.
  final String? versionFormule;

  bool get estVide => nbCoursesMesurables == 0;

  /// Vrai si l'effectif mesurable atteint le minimum de publication par
  /// discipline ([kEffectifMinimalParDiscipline]).
  ///
  /// ⚠️ Cette propriété ne sert QU'À la ventilation par discipline. Elle ne
  ///    restreint pas la publication du diagnostic GLOBAL, dont le contrat
  ///    historique reste inchangé : c'est le même résultat, vu sous l'angle
  ///    d'une sous-population.
  bool get estPubliableParDiscipline =>
      nbCoursesMesurables >= kEffectifMinimalParDiscipline;

  /// ★ §5.1 — LA MÊME MESURE, VENTILÉE PAR DISCIPLINE.
  ///
  /// Clé = `Plat` / `Trot` / `Obstacle` / [kDisciplineInconnue]. Chaque valeur
  /// est produite par [ventilerParDiscipline], c'est-à-dire par la MÊME
  /// boucle que le global : les définitions ne peuvent pas diverger.
  ///
  /// ⚠️ La somme des `nbCoursesMesurables` des disciplines ÉGALE le
  ///    `nbCoursesMesurables` global. C'est vérifié par contre-épreuve : une
  ///    ventilation qui perdrait des courses en silence serait un mensonge par
  ///    omission.
  ///
  /// ⚠️ Ne pas confondre avec `StatDiscipline` de `backtesting_service.dart` :
  ///    celui-ci compte des PARIS RÉGLÉS (gagnés/perdus, gain net) ; celui-là
  ///    mesure la QUALITÉ DES PROBABILITÉS (log-loss, Brier). Deux questions
  ///    différentes, deux sources différentes, aucune fusion.
  final Map<String, DiagnosticParDiscipline> parDiscipline;

  /// Vrai si au moins une discipline atteint l'effectif de publication.
  bool get aUneDisciplinePubliable =>
      parDiscipline.values.any((DiagnosticParDiscipline d) => d.estPubliable);

  /// Diagnostic d'une discipline, ou `null` si elle n'est pas représentée.
  DiagnosticParDiscipline? pourDiscipline(String discipline) =>
      parDiscipline[normaliserDisciplineCohorte(discipline)];
}

/// ★ §5.1 — LA MÊME MESURE PROBABILISTIQUE, POUR UNE SEULE DISCIPLINE.
///
/// Ce n'est PAS un diagnostic concurrent : c'est le MÊME agrégat, calculé sur
/// un sous-ensemble de la MÊME population, par la MÊME fonction
/// ([agregerDiagnostic]). Les grandeurs portent donc exactement la même
/// définition que celles du global — sans quoi les deux ne se compareraient
/// plus.
///
/// ⚠️ RÈGLE DE LECTURE, PORTÉE PAR LA CLASSE ET NON PAR UN COMMENTAIRE :
///    une discipline comptant moins de [kEffectifMinimalParDiscipline] courses
///    mesurables ne publie AUCUN taux. Ce n'est pas de la prudence décorative :
///    sur 3 courses, une log-loss varie du simple au triple, et l'afficher
///    donnerait à un artefact d'échantillon l'apparence d'une propriété de la
///    discipline.
class DiagnosticParDiscipline {
  const DiagnosticParDiscipline({
    required this.discipline,
    required this.nbCoursesLues,
    required this.nbCoursesMesurables,
    required this.nbCoursesAvecPlacesPayees,
    required this.effectifCumule,
    required this.logLossParCourseSoftmax,
    required this.logLossParCourseHistorique,
    required this.brierParPartantSoftmax,
    required this.brierParPartantHistorique,
    required this.top3PayesSoftmax,
    required this.top3Evaluables,
    required this.exclusions,
  });

  /// `Plat`, `Trot`, `Obstacle`, ou [kDisciplineInconnue].
  final String discipline;

  final int nbCoursesLues;
  final int nbCoursesMesurables;
  final int nbCoursesAvecPlacesPayees;
  final int effectifCumule;

  /// `null` quand [estPubliable] est faux — jamais un zéro de complaisance.
  final double? logLossParCourseSoftmax;
  final double? logLossParCourseHistorique;
  final double? brierParPartantSoftmax;
  final double? brierParPartantHistorique;

  /// Distribution du nombre de payés dans le TOP 3 softmax, indexée par `k`.
  final Map<int, int> top3PayesSoftmax;
  final int top3Evaluables;

  /// Courses exclues de la log-loss, par motif. Jamais un total muet, et
  /// jamais confondu avec les exclusions des AUTRES disciplines.
  final Map<String, int> exclusions;

  /// Vrai si l'effectif mesurable atteint le minimum de publication.
  bool get estPubliable => nbCoursesMesurables >= kEffectifMinimalParDiscipline;

  /// Vrai si la discipline est renseignée (donc pas [kDisciplineInconnue]).
  bool get estRenseignee => discipline != kDisciplineInconnue;

  /// Taux de courses dont les 3 premiers softmax sont TOUS payés.
  ///
  /// `null` si non publiable ou si aucune course n'est évaluable : un taux sur
  /// zéro course évaluable n'est pas « 0 % », c'est une mesure absente.
  double? get tauxTop3Complet {
    if (!estPubliable || top3Evaluables == 0) return null;
    return (top3PayesSoftmax[3] ?? 0) / top3Evaluables;
  }
}

/// ★ §5.1 — EFFECTIF MINIMAL DE PUBLICATION D'UNE STATISTIQUE PAR DISCIPLINE.
///
/// ⚠️ Cette constante ne modifie AUCUN seuil de décision, AUCUN poids,
///    AUCUNE règle métier. Elle ne gouverne que la PUBLICATION d'une mesure de
///    laboratoire : en dessous, la valeur reste calculée mais n'est pas
///    affichée comme un taux.
const int kEffectifMinimalParDiscipline = 30;

/// Motif d'indisponibilité d'un agrégat (base fermée, aucun chiffre inventé).
const String kMotifDepotIndisponible = 'base_de_connaissances_non_ouverte';

// ═══════════════════════════════════════════════════════════════════════════
//  ★ §5.1 — LA DISCIPLINE COMME CRITÈRE DE COHORTE
// ═══════════════════════════════════════════════════════════════════════════

/// Discipline PUBLIÉE quand aucune n'est conservée pour la course.
///
/// ⚠️ Ce n'est pas une discipline : c'est l'aveu d'une donnée absente. La
///    distinguer de `Plat` est indispensable — ranger les inconnues dans une
///    discipline réelle ferait baisser artificiellement son taux de réussite.
const String kDisciplineInconnue = 'inconnue';

/// Les trois disciplines d'accueil de l'application, dans un ordre STABLE.
///
/// Ce sont les mêmes regroupements que `IaTabDiscipline` (`Plat`, `Trot`,
/// `Obstacle`) : `Trot` agrège Attelé et Monté, `Obstacle` agrège Haies et
/// Steeple. Le regroupement est fait ICI, une seule fois, pour que le
/// laboratoire et l'onglet d'audit ne puissent pas diverger.
const List<String> kDisciplinesCohorte = <String>['Plat', 'Trot', 'Obstacle'];

/// Ramène une discipline conservée à l'une des trois familles de
/// [kDisciplinesCohorte], ou à [kDisciplineInconnue].
///
/// ⚠️ Fonction PURE et TOTALE : elle ne lit rien, n'écrit rien, ne consulte
///    aucune horloge, et rend toujours une valeur connue. Un libellé qu'elle
///    ne reconnaît pas est déclaré INCONNU — jamais deviné par ressemblance.
///
/// Les graphies prises en charge sont celles réellement produites par le
/// chantier 56 : « Plat », « Trot », « Trot Attelé », « Trot Monté »,
/// « Attelé », « Monté », « Obstacle », « Haies », « Steeple », « Steeple
/// Chase », « Cross ». La casse et les accents sont normalisés.
String normaliserDisciplineCohorte(String? brute) {
  if (brute == null) return kDisciplineInconnue;
  final String d = brute
      .trim()
      .toLowerCase()
      .replaceAll('é', 'e')
      .replaceAll('è', 'e')
      .replaceAll('ê', 'e')
      .replaceAll('à', 'a');
  if (d.isEmpty) return kDisciplineInconnue;
  // L'ORDRE DES TESTS COMPTE : « trot monte » contient « trot », et
  // « obstacle » ne doit pas être avalé par un test sur « cl » quelconque.
  if (d.contains('obstacle') ||
      d.contains('haies') ||
      d.contains('steeple') ||
      d.contains('cross')) {
    return 'Obstacle';
  }
  if (d.contains('trot') || d.contains('attele') || d.contains('monte')) {
    return 'Trot';
  }
  if (d.contains('plat')) return 'Plat';
  return kDisciplineInconnue;
}

/// Construit le diagnostic agrégé à partir des lectures déjà effectuées.
///
/// ⚠️ Fonction PURE : elle ne lit aucune base, ne consulte aucune horloge.
///    La lecture est faite par l'appelant, ce qui rend cette partie testable
///    sans SQLite et sans Flutter.
DiagnosticCohorte agregerDiagnostic({
  required List<MesureCourseProbabilites> cours,
  required int nbCoursesLues,
  String? versionFormule,
  bool ventiler = true,
}) {
  final Map<String, int> exclusions = <String, int>{};
  final Map<int, int> top3Soft = <int, int>{};
  final Map<int, int> top3Hist = <int, int>{};

  int nbMesurables = 0;
  int nbAvecPlaces = 0;
  int effectifCumule = 0;
  int top3Eval = 0;

  // ★ PC-21 — ESPÉRANCES DE RENDEMENT NET : comptées en CHEVAUX.
  //   Aucune n'est un zéro : une espérance non calculable est EXCLUE et
  //   COMPTÉE avec son motif. Un partant sans cote conservée n'empêche
  //   JAMAIS les autres mesures sportives de la course d'être valides :
  //   ce comptage est indépendant de la log-loss et du Brier.
  int nbEspExploitables = 0;
  int nbEspNonExploitables = 0;
  final Map<String, int> motifsEsp = <String, int>{};

  double sommeLLSoftmax = 0.0;
  double sommeLLHist = 0.0;
  double sommeBrierSoft = 0.0;
  double sommeBrierHist = 0.0;

  for (final MesureCourseProbabilites c in cours) {
    if (!c.compteDansLogLoss) {
      final String m = c.motifExclusionLogLoss!;
      exclusions[m] = (exclusions[m] ?? 0) + 1;
      continue;
    }
    final double? pSoft = c.probabiliteVictoireGagnant;
    final double? pHist = c.probabiliteHistoriqueGagnant;
    if (pSoft == null || pHist == null || pSoft <= 0.0) {
      exclusions[kMotifGagnantHorsDistribution] =
          (exclusions[kMotifGagnantHorsDistribution] ?? 0) + 1;
      continue;
    }
    nbMesurables++;
    effectifCumule += c.effectif;
    sommeLLSoftmax += -_ln(pSoft);
    sommeLLHist += -_ln(pHist);

    // Brier « par partant » : erreur quadratique moyenne sur l'indicatrice
    // du gagnant. Le dénominateur est l'effectif RÉEL de la distribution,
    // jamais un effectif nominal.
    double bs = 0.0;
    double bh = 0.0;
    c.victoireSoftmax.probabilites.forEach((String num, double p) {
      final double y = num == c.numeroGagnant ? 1.0 : 0.0;
      bs += (p - y) * (p - y);
    });
    c.victoireHistorique.probabilites.forEach((String num, double p) {
      final double y = num == c.numeroGagnant ? 1.0 : 0.0;
      bh += (p - y) * (p - y);
    });
    sommeBrierSoft += bs / c.effectif;
    sommeBrierHist += bh / c.effectif;

    if (c.placesPayees != null && c.arriveePayee.isNotEmpty) {
      nbAvecPlaces++;
      top3Eval++;
      final int ks = c.payesParmi(c.topSoftmax(3));
      final int kh = c.payesParmi(c.topHistorique(3));
      top3Soft[ks] = (top3Soft[ks] ?? 0) + 1;
      top3Hist[kh] = (top3Hist[kh] ?? 0) + 1;
    }
  }

  // ★ PC-21 — agrégation des espérances, sur TOUTES les courses lues, y
  //   compris celles exclues de la log-loss : l'indisponibilité d'une cote est
  //   un fait qui se mesure même sur une course sans arrivée exploitable.
  for (final MesureCourseProbabilites c in cours) {
    c.beneficeNet.forEach((String numero, BeneficeNet b) {
      if (b.estDisponible) {
        nbEspExploitables++;
      } else {
        nbEspNonExploitables++;
        final String m = b.motif ?? 'motif_non_fourni';
        motifsEsp[m] = (motifsEsp[m] ?? 0) + 1;
      }
    });
  }

  return DiagnosticCohorte(
    nbCoursesLues: nbCoursesLues,
    nbCoursesMesurables: nbMesurables,
    nbCoursesAvecPlacesPayees: nbAvecPlaces,
    exclusions: exclusions,
    effectifCumule: effectifCumule,
    logLossParCourseSoftmax:
        nbMesurables == 0 ? null : sommeLLSoftmax / nbMesurables,
    logLossParCourseHistorique:
        nbMesurables == 0 ? null : sommeLLHist / nbMesurables,
    brierParPartantSoftmax:
        nbMesurables == 0 ? null : sommeBrierSoft / nbMesurables,
    brierParPartantHistorique:
        nbMesurables == 0 ? null : sommeBrierHist / nbMesurables,
    top3PayesSoftmax: top3Soft,
    top3PayesHistorique: top3Hist,
    top3Evaluables: top3Eval,
    nbEsperancesExploitables: nbEspExploitables,
    nbEsperancesNonExploitables: nbEspNonExploitables,
    motifsEsperanceExclusion: motifsEsp,
    lignes: cours,
    versionFormule: versionFormule,
    parDiscipline:
        ventiler ? ventilerParDiscipline(cours) : const <String, DiagnosticParDiscipline>{},
  );
}

/// ★ §5.1 — VENTILE LA MÊME COHORTE PAR DISCIPLINE.
///
/// Fonction PURE : elle ne lit aucune base, ne consulte aucune horloge, et se
/// contente de regrouper les mesures DÉJÀ construites par leur champ
/// [MesureCourseProbabilites.discipline]. Aucune grandeur n'est recalculée par
/// une seconde formule : le regroupement est fait, puis [agregerDiagnostic]
/// est rappelé sur chaque sous-liste — donc exactement le même code.
///
/// ⚠️ Aucun diagnostic n'est produit pour une discipline qui ne porte AUCUNE
///    course : publier un agrégat vide laisserait croire à une mesure nulle
///    alors qu'il n'y a rien à mesurer. La liste des disciplines réellement
///    présentes est donc celle des clés de la map rendue.
Map<String, DiagnosticParDiscipline> ventilerParDiscipline(
  List<MesureCourseProbabilites> cours,
) {
  final Map<String, List<MesureCourseProbabilites>> groupes =
      <String, List<MesureCourseProbabilites>>{};
  for (final MesureCourseProbabilites c in cours) {
    groupes.putIfAbsent(c.discipline, () => <MesureCourseProbabilites>[]).add(c);
  }

  final Map<String, DiagnosticParDiscipline> out =
      <String, DiagnosticParDiscipline>{};
  // Ordre STABLE : les trois familles connues d'abord, puis l'inconnue.
  for (final String d in <String>[...kDisciplinesCohorte, kDisciplineInconnue]) {
    final List<MesureCourseProbabilites>? sous = groupes[d];
    if (sous == null || sous.isEmpty) continue;
    final DiagnosticCohorte agg = agregerDiagnostic(
      cours: sous,
      nbCoursesLues: sous.length,
      // ⚠️ `ventiler: false` — SANS CELA LA FONCTION SE RAPPELLE INDÉFINIMENT.
      //    Défaut réel mesuré : `agregerDiagnostic` → `ventilerParDiscipline`
      //    → `agregerDiagnostic` → … jusqu'au débordement de pile, avalé par le
      //    `catch` de l'appelant et publié comme `lecture_c56_echouee`. La
      //    ventilation est une opération de PREMIER NIVEAU : une discipline
      //    n'a pas de sous-disciplines.
      ventiler: false,
    );
    out[d] = DiagnosticParDiscipline(
      discipline: d,
      nbCoursesLues: agg.nbCoursesLues,
      nbCoursesMesurables: agg.nbCoursesMesurables,
      nbCoursesAvecPlacesPayees: agg.nbCoursesAvecPlacesPayees,
      effectifCumule: agg.effectifCumule,
      logLossParCourseSoftmax:
          agg.estPubliableParDiscipline ? agg.logLossParCourseSoftmax : null,
      logLossParCourseHistorique:
          agg.estPubliableParDiscipline ? agg.logLossParCourseHistorique : null,
      brierParPartantSoftmax:
          agg.estPubliableParDiscipline ? agg.brierParPartantSoftmax : null,
      brierParPartantHistorique:
          agg.estPubliableParDiscipline ? agg.brierParPartantHistorique : null,
      top3PayesSoftmax: agg.top3PayesSoftmax,
      top3Evaluables: agg.top3Evaluables,
      exclusions: agg.exclusions,
    );
  }
  return out;
}

double _ln(double x) => x <= 0.0 ? double.negativeInfinity : math.log(x);

// ═══════════════════════════════════════════════════════════════════════════
//  3. CONSTRUCTION D'UNE MESURE DE COURSE (fonction PURE)
// ═══════════════════════════════════════════════════════════════════════════

/// Construit une mesure à partir de données DÉJÀ LUES.
///
/// [bruts] : `numero → score_brut`.
/// [normalises] : `numero → score_normalise`.
/// [arriveeGroupes] : chaîne conservée, format `"3,7,1"` (vérifié à la source
/// dans `lecture_externe_t0.dart:497` — ce n'est PAS du JSON).
/// [cotes] : multiplicateurs BRUTS du Simple Gagnant, par numéro, tels que
/// CONSERVÉS (`cotes_t0` de l'instantané). Absent ⇒ ④ est déclarée
/// INDISPONIBLE avec son motif.
///
/// ⚠️ PC-21 — ces multiplicateurs sont ceux du SIMPLE GAGNANT, et ils sont
///    combinés à la probabilité de VICTOIRE, jamais à `paiementSoftmax`
///    (probabilité de paiement en Simple Placé). Mélanger les deux était le
///    défaut de cohérence corrigé ici.
MesureCourseProbabilites construireMesureCourse({
  required String cleIdentite,
  required String idPronostic,
  required Map<String, double> bruts,
  required Map<String, double> normalises,
  required int effectifConserve,
  required String? arriveeGroupes,
  Map<String, int>? rangsOfficiels,
  bool effectifEstBorne = false,
  Map<String, double>? cotes,
  Set<String>? cotesIllisibles,
  double beta = kArbA11Beta,
  String? discipline,
}) {
  final DiagnosticProbabilites soft = diagnostiquerProbabilites(
    bruts: bruts,
    beta: beta,
  );
  final DiagnosticProbabilites hist = diagnostiquerLectureHistorique(
    scoresAffiches: normalises,
  );

  // Ordre de la distribution : celui des numéros, STABLE et reproductible.
  final List<String> numeros = bruts.keys.toList()..sort();
  final List<double> pSoft = <double>[
    for (final String n in numeros) soft.probabilites[n] ?? 0.0,
  ];

  int? places = effectifEstBorne && effectifConserve < 8
      ? null
      : placesPayeesSimplePlace(effectifConserve);
  // Borne inférieure : dès 8 partants analysés, il y a au moins 8 inscrits.
  if (places == null && effectifConserve >= 8) places = 3;

  final Map<String, double> paiement = <String, double>{};
  if (places != null && numeros.isNotEmpty && pSoft.isNotEmpty) {
    // ⚠️ Le calcul passe par `probabilitesPaiementDepuisVictoire`, qui vit
    //    dans le SEUL fichier autorisé à consommer `variantes_mathematiques`
    //    (garde VM-18). Ce module ne touche donc jamais directement aux
    //    variantes de recherche.
    paiement.addAll(probabilitesPaiementDepuisVictoire(
      numeros: numeros,
      probabilitesVictoire: pSoft,
      nbPlaces: places,
    ));
  }

  // ── ④ ESPÉRANCE DE RENDEMENT NET — p_victoire · cote − 1 ─────────────────
  //
  //  ⚠️ PC-21 — LE CALCUL ÉTAIT INCOHÉRENT : il combinait `paiement[n]`, une
  //     probabilité de PAIEMENT en Simple Placé (Harville), avec une cote
  //     SIMPLE GAGNANT. Deux grandeurs de natures différentes : leur produit
  //     n'a pas de sens économique.
  //
  //     La seule combinaison homogène est p_victoire · multiplicateur_brut − 1,
  //     le multiplicateur étant celui du MÊME pari que la probabilité, et
  //     incluant la mise (convention vérifiée : `gain_calculator.dart` calcule
  //     `retour = mise * coteGagnant`).
  //
  //  ⚠️ `paiementSoftmax` n'entre PAS dans ce calcul. Il reste publié tel quel
  //     comme grandeur ③ d'ARB-A11, avec sa réserve mesurée (80,7 % prévus /
  //     64,3 % payés) : on ne le supprime pas, on cesse de s'en servir là où il
  //     n'a rien à faire.
  //
  //  ⚠️ Séparée des motifs : « aucune cote conservée », « cote absente pour ce
  //     numéro », « cote illisible », « cote non admissible », « probabilité
  //     absente ». Aucun de ces cas n'est un zéro, et aucun n'est confondu avec
  //     un autre.
  //
  //  ★★ PC-21 / §3.3 (15/12/2026) — ORDRE DES TESTS CORRIGÉ.
  //     Avant : `cotes == null` → « aucune cote conservée » ; puis `cotes[n]`
  //     manquant → « absente ». Une cote CONSERVÉE MAIS ILLISIBLE avait été
  //     retirée de la table en amont, donc elle tombait dans « absente ».
  //     Maintenant [cotesIllisibles] est consulté AVANT l'absence : une cause
  //     de corruption n'est plus publiée comme une cause de non-collecte.
  //     Les cinq états restent distincts et aucun n'est fusionné.
  final Set<String> illisibles = cotesIllisibles ?? const <String>{};
  final Map<String, BeneficeNet> benef;
  if (cotes == null) {
    benef = <String, BeneficeNet>{
      for (final String n in numeros)
        n: const BeneficeNet.indisponible(kMotifBeneficeCoteNonConservee),
    };
  } else {
    benef = <String, BeneficeNet>{
      for (final String n in numeros)
        n: () {
          final double? cote = cotes[n];
          if (cote == null) {
            // Le numéro est-il coté mais illisible, ou pas coté du tout ?
            if (illisibles.contains(n)) {
              return const BeneficeNet.indisponible(kMotifBeneficeCoteIllisible);
            }
            return const BeneficeNet.indisponible(kMotifBeneficeCoteAbsente);
          }
          //   Un multiplicateur brut est nécessairement >= 1 : la mise est
          //   comprise dans le retour. Une valeur < 1 n'est pas un
          //   multiplicateur de Gain, elle est refusée et non interprétée.
          if (cote < 1.0) {
            return const BeneficeNet.indisponible(kMotifBeneficeCoteNonAdmissible);
          }
          final double? p = soft.probabilites[n];
          if (p == null) {
            return const BeneficeNet.indisponible(kMotifBeneficeProbabiliteAbsente);
          }
          return BeneficeNet.disponible(p * cote - 1.0, cote: cote);
        }(),
    };
  }

  final List<String> arrivee =
      rangsOfficiels?.keys.toList() ?? _lireArrivee(arriveeGroupes);
  final List<String> premiers = rangsOfficiels == null
      ? arrivee.take(1).toList()
      : <String>[for (final e in rangsOfficiels.entries) if (e.value == 1) e.key];
  final String? gagnant = premiers.length == 1 ? premiers.single : null;

  String? motif;
  if (bruts.isEmpty) {
    motif = kMotifSansBruts;
  } else if (arrivee.isEmpty) {
    motif = kMotifSansArrivee;
  } else if (gagnant == null) {
    motif = 'gagnant_non_unique';
  } else if (!soft.probabilites.containsKey(gagnant)) {
    motif = kMotifGagnantHorsDistribution;
  }

  final List<String> payes = places == null
      ? const <String>[]
      : rangsOfficiels == null
          ? arrivee.take(places).toList(growable: false)
          : rangsOfficiels.length < places
              ? const <String>[]
              : <String>[
                  for (final e in rangsOfficiels.entries)
                    if (e.value <= places) e.key,
                ];

  return MesureCourseProbabilites(
    cleIdentite: cleIdentite,
    idPronostic: idPronostic,
    effectif: bruts.length,
    nbInscritsConserves: effectifConserve,
    placesPayees: places,
    victoireSoftmax: soft,
    victoireHistorique: hist,
    paiementSoftmax: paiement,
    beneficeNet: benef,
    numeroGagnant: gagnant,
    scoreBrutGagnant: gagnant == null ? null : bruts[gagnant],
    motifExclusionLogLoss: motif,
    arriveePayee: payes,
    discipline: normaliserDisciplineCohorte(discipline),
  );
}

/// Décode l'arrivée conservée. Format réel : `"3,7,1"`, jamais du JSON.
///
/// Rend une liste vide si la chaîne est absente ou vide : on ne fabrique pas
/// d'arrivée. Les jetons non numériques sont ignorés sans exception.
List<String> _lireArrivee(String? arrivee) {
  if (arrivee == null) return const <String>[];
  final String s = arrivee.trim();
  if (s.isEmpty) return const <String>[];
  final List<String> out = <String>[];
  for (final String jeton in s.split(',')) {
    final String t = jeton.trim();
    if (t.isEmpty) continue;
    final int? n = int.tryParse(t);
    if (n == null || n <= 0) continue;
    out.add(t);
  }
  return out;
}

/// Version méthodologique attendue par défaut pour les mesures du Laboratoire.
///
/// ⚠️ C'est un libellé de TRACE, pas une déduction : il n'est publié que si
///    l'appelant n'a pas lu de version réellement persistée.
String get kVersionFormuleLaboratoire => kVersionFormuleCriteres;
