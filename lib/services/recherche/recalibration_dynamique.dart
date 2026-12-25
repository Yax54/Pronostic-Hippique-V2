// ═══════════════════════════════════════════════════════════════════════════
//  §8.4 — RECALIBRATION DYNAMIQUE — PARTIE PURE (CALCULS SEULEMENT)
//
//  ── CE QUE CE MODULE EST ───────────────────────────────────────────────────
//
//  Le MÉCANISME de recalibration prescrit par le §8.4 de la Consigne D :
//  objet de calibration DATÉ et COHÉRENT, liaison explicite entre les
//  pondérations et leur calibration, échantillon minimal, réestimation de
//  β, de γ et des paramètres concernés, déclencheur d'écart prévu/observé
//  supérieur à deux erreurs-types, séparation CHRONOLOGIQUE entre ajustement
//  et évaluation indépendante.
//
//  ── CE QUE CE MODULE N'EST PAS ─────────────────────────────────────────────
//
//  • Il n'est appelé par AUCUN moteur, AUCUN écran, AUCUN seuil. Il ne
//    modifie donc aucun pronostic, aucun poids, aucune décision. Le
//    branchement dans les outils du BLOC 2 relève du §12, pas d'ici.
//  • Il n'est PAS un apprentissage : il ne touche NI θ, NI les 19 poids,
//    NI la formule S (β = 1, λ = 0). La durée de l'apprentissage cumulatif
//    V6 reste SANS LIMITE DE DURÉE — la fenêtre de recalibration
//    probabiliste, elle, répond à des exigences d'EFFECTIF propres à la
//    calibration. Les deux ne doivent JAMAIS être confondues.
//  • Les paramètres INITIAUX de Fable restent ceux LIVRÉS au démarrage
//    ([kCalibrationInitiale]). La dynamical recalibration ne les remplace
//    pas : elle produit un objet distinct, daté, et c'est le magasin
//    (`recalibration_dynamique_store.dart`) qui décide de le conserver.
//  • Aucun état, aucune horloge, aucune écriture, aucune graine aléatoire :
//    tout est PUR et DÉTERMINISTE. Deux exécutions sur les mêmes entrées
//    rendent exactement les mêmes nombres.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:math' as math;

import '../../utils/elo_empreinte.dart' show empreinte64Brut;
import '../laboratoire/decoupage_selection_pc11.dart'
    show DecoupageTemporal, ObservationDatee, decouperParDateDeRupture;
import 'calibration_probabilites.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  1. LES CONSTANTES DU MÉCANISME
// ═══════════════════════════════════════════════════════════════════════════

/// Effectif MINIMAL de courses terminées admissibles exigé par le §8.4 pour
/// qu'une recalibration soit tentée : « Échantillon d'au moins 2 000 courses
/// terminées admissibles ».
///
/// ⚠️ C'est un plancher de CALIBRATION, pas une limite de durée. Il ne réduit
///    jamais le corpus d'apprentissage V6, qui reste cumulatif et sans limite.
const int kEffectifMinimalRecalibration = 2000;

/// D2, dossier du 15 décembre, lignes 291–292. Le seuil complet
/// 2 ET vaut 0,9 / √n (3,674 points à 600). C'est la convention D2,
/// pas une estimation empirique de l'incertitude de chaque journée.
const int kMultiplicateurSeuilEcart = 2;
const double kFacteurErreurTypeEcartPremier = 0.9 / kMultiplicateurSeuilEcart;

/// Rythme MENSUEL de la recalibration.
///
/// ⚠️ Fable le PROPOSE. Il n'est présenté ICI, comme partout ailleurs, que
///    comme un rythme proposé : la consigne interdit explicitement de le
///    présenter comme une fréquence scientifiquement optimisée. Aucune
///    search de cadence n'a été menée, et ce nombre n'en prétend pas tenir
///    lieu.
const Duration kCadenceMensuelleProposee = Duration(days: 30);

/// Origine déclarée d'un objet de calibration.
const String kOrigineCalibrationInitiale = 'initiale_fable';
const String kOrigineCalibrationReestimee = 'reestimee';

/// Version de schéma du blob persisté (`ia_calibration_v1`).
const int kVersionSchemaCalibration = 1;

// ═══════════════════════════════════════════════════════════════════════════
//  2. LES VALEURS INITIALES LIVRÉES (Fable, D3 — §8.1 et §8.2)
// ═══════════════════════════════════════════════════════════════════════════
//
//  ⚠️ PROVENANCE, sans ambiguïté :
//   • β initial = 0,0871 .......... paramètre de Fable, VALIDÉ par l'utilisateur.
//     Il porte déjà le nom `kS82BetaFige` dans `calibration_probabilites.dart`,
//     qui est FIGÉE pour le protocole §8.2. On la RÉUTILISE, on ne la recopie pas.
//   • γ initial = 1,018 ........... paramètre de Fable (§8.1, référence PMU).
//   • Les QUATRE premiers recalages Platt (SG, SP/G+P, CG, CP) sont les valeurs
//     de la table D3 de Fable : elles avaient été recalculées par énumération
//     exacte (g41/g42) et déclarées EXACTES au §8.2 — « elles ne sont pas
//     touchées ici, ni dans ce fichier, ni ailleurs ».
//   • Les TROIS derniers (Tiercé, Trio réel, Quarté+) ne sont plus ceux de la
//     simulation f30 : le §8.2 les a RÉ-ESTIMÉS par énumération exacte et a
//     remplacé les valeurs simulées. On utilise donc les constantes §8.2,
//     jamais les valeurs simulées.

/// γ initial de la référence PMU : `qᵢ = (1/coteᵢ)^γ / Σⱼ (1/coteⱼ)^γ`.
///
/// Valeur de Fable (§8.1) : 1,018. Aucune autre valeur n'est utilisée ici.
const double kGammaPmuInitial = 1.018;

/// Ordonnée du recalage Platt du Simple Gagnant (Fable, D3).
const double kPlattSimpleGagnantOrdonnee = -0.2673;

/// Pente du recalage Platt du Simple Gagnant (Fable, D3).
const double kPlattSimpleGagnantPente = 0.7851;

/// Ordonnée du recalage Platt du Simple Placé et de la composante Placé du
/// Gagnant+Placé (Fable, D3).
const double kPlattSimplePlaceOrdonnee = -0.2214;

/// Pente du recalage Platt du Simple Placé / composante Placé du G+P.
const double kPlattSimplePlacePente = 0.5898;

/// Ordonnée du recalage Platt du Couplé Gagnant (Fable, D3).
const double kPlattCoupleGagnantOrdonnee = -0.5130;

/// Pente du recalage Platt du Couplé Gagnant.
const double kPlattCoupleGagnantPente = 0.8600;

/// Ordonnée du recalage Platt du Couplé Placé (Fable, D3).
const double kPlattCouplePlaceOrdonnee = -0.6801;

/// Pente du recalage Platt du Couplé Placé.
const double kPlattCouplePlacePente = 0.6508;

/// Les SEPT événements dont le recalage Platt est calibré (§8.2, tableau D3).
const List<String> kEvenementsCalibres = <String>[
  'simple_gagnant',
  'simple_place_gp',
  'couple_gagnant',
  'couple_place',
  'tierce_critere',
  'trio_reel',
  'quarte_plus_critere',
];

/// Un recalage logistique à deux paramètres : `σ(ordonnee + pente·logit(H))`.
///
/// ⚠️ CONVENTION NOMMÉE, PAS DE LETTRE `a` NI `b`. Le dépôt mélange deux
///    conventions (voir `calibration_probabilites.dart`) : `a` y est la PENTE
///    alors que les scripts f30/g41/g45 nomment `a` l'ORDONNÉE. Nommer les
///    deux ici supprime la seule ambiguïté qui puisse produire un recalage
///    silencieusement faux.
class Platt {
  const Platt({required this.ordonnee, required this.pente});

  final double ordonnee;
  final double pente;

  /// Applique le recalage à une probabilité `H` (bornée, par la sigmoïde).
  double appliquer(double h) => reclibrerPlattExplicite(
        h,
        pente: pente,
        ordonnee: ordonnee,
      );

  bool get estValide => ordonnee.isFinite && pente.isFinite && pente > 0.0;

  Map<String, dynamic> toJson() =>
      <String, dynamic>{'ordonnee': ordonnee, 'pente': pente};

  static Platt? depuisJson(Object? brut) {
    if (brut is! Map) return null;
    final Object? o = brut['ordonnee'];
    final Object? p = brut['pente'];
    if (o is! num || p is! num) return null;
    final Platt platt = Platt(ordonnee: o.toDouble(), pente: p.toDouble());
    return platt.estValide ? platt : null;
  }

  @override
  String toString() => 'Platt(ordonnee=$ordonnee, pente=$pente)';
}

/// Paramètres numériques d'une calibration : β, γ et les sept recalages Platt.
///
/// C'est l'OBJET que la recalibration produit, et c'est lui qui est DATÉ dans
/// [ObjetCalibrationDate]. Il n'est jamais appliqué implicitement : toute
/// application passe par une méthode nommée, donc visible.
class ParametresCalibration {
  const ParametresCalibration({
    required this.beta,
    required this.gamma,
    required this.platt,
    this.plattNonApplicables = const <String>{},
  });

  /// Température du Softmax `pᵢ = exp(β·sᵢ) / Σⱼ exp(β·sⱼ)`, sur l'échelle
  /// BRUTE pondérée `sᵢ = Σₖ wₖ · noteᵢₖ`.
  final double beta;

  /// Exposant de la référence PMU `qᵢ = (1/coteᵢ)^γ / Σⱼ (1/coteⱼ)^γ`.
  final double gamma;

  /// Les sept recalages, indexés par membre de [kEvenementsCalibres].
  final Map<String, Platt> platt;

  // Repli historique conservé pour lecture, interdit sur le nouveau bêta.
  final Set<String> plattNonApplicables;

  bool get betaDecisionnelValide => beta.isFinite && beta > 0 && beta < 1;
  bool autorisePlatt(String e) => !plattNonApplicables.contains(e);

  /// Cohérence INTERNE : toutes les grandeurs sont finies, β > 0, γ > 0,
  /// les sept événements sont présents, chaque pente est > 0.
  bool get estCoherent {
    if (!beta.isFinite || beta <= 0.0) return false;
    if (!gamma.isFinite || gamma <= 0.0) return false;
    for (final String e in kEvenementsCalibres) {
      final Platt? p = platt[e];
      if (p == null || !p.estValide) return false;
    }
    return true;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'beta': beta,
        'gamma': gamma,
        if (plattNonApplicables.isNotEmpty)
          'plattNonApplicables': (plattNonApplicables.toList()..sort()),
        'platt': <String, dynamic>{
          for (final String e in kEvenementsCalibres)
            e: (platt[e] ?? const Platt(ordonnee: 0.0, pente: 1.0)).toJson(),
        },
      };

  /// Reconstruit des paramètres depuis un JSON. Rend `null` si le contenu est
  /// incohérent : on ne « répare » jamais silencieusement une calibration.
  static ParametresCalibration? depuisJson(Object? brut) {
    if (brut is! Map) return null;
    final Object? b = brut['beta'];
    final Object? g = brut['gamma'];
    if (b is! num || g is! num) return null;
    final Object? exclus = brut['plattNonApplicables'];
    if (brut.containsKey('plattNonApplicables') &&
        (exclus is! List || exclus.any((e) => e is! String || !kEvenementsCalibres.contains(e)))) {
      return null;
    }
    final Object? brutPlatt = brut['platt'];
    if (brutPlatt is! Map) return null;
    final Map<String, Platt> table = <String, Platt>{};
    for (final String e in kEvenementsCalibres) {
      final Platt? p = Platt.depuisJson(brutPlatt[e]);
      if (p == null) return null;
      table[e] = p;
    }
    final ParametresCalibration parametres = ParametresCalibration(
      beta: b.toDouble(),
      gamma: g.toDouble(),
      platt: table,
      plattNonApplicables: exclus is List
          ? Set<String>.unmodifiable(exclus.whereType<String>())
          : const <String>{},
    );
    return parametres.estCoherent ? parametres : null;
  }

  @override
  String toString() => 'ParametresCalibration(beta=$beta, gamma=$gamma, '
      'platt=${platt.length} événements)';
}

/// Les paramètres INITIAUX livrés — β 0,0871, γ 1,018 et les sept recalages
/// desquels on n'a remplacé que les trois qui étaient simulés (§8.2).
///
/// ⚠️ Ce sont EUX les paramètres « livrés au démarrage ». La recalibration
///    dynamique ne les écrase pas : elle produit un objet SÉPARÉ, daté.
ParametresCalibration get kParametresInitiaux => const ParametresCalibration(
      beta: kS82BetaFige,
      gamma: kGammaPmuInitial,
      platt: <String, Platt>{
        'simple_gagnant': Platt(
            ordonnee: kPlattSimpleGagnantOrdonnee,
            pente: kPlattSimpleGagnantPente),
        'simple_place_gp': Platt(
            ordonnee: kPlattSimplePlaceOrdonnee,
            pente: kPlattSimplePlacePente),
        'couple_gagnant': Platt(
            ordonnee: kPlattCoupleGagnantOrdonnee,
            pente: kPlattCoupleGagnantPente),
        'couple_place': Platt(
            ordonnee: kPlattCouplePlaceOrdonnee, pente: kPlattCouplePlacePente),
        'tierce_critere': Platt(
            ordonnee: kPlattTierceOrdonnee20261216,
            pente: kPlattTiercePente20261216),
        'trio_reel': Platt(
            ordonnee: kPlattTrioReelOrdonnee20261216,
            pente: kPlattTrioReelPente20261216),
        'quarte_plus_critere': Platt(
            ordonnee: kPlattQuartePlusOrdonnee20261216,
            pente: kPlattQuartePlusPente20261216),
      },
    );

// ═══════════════════════════════════════════════════════════════════════════
//  3. L'ÉCART PRÉVU/OBSERVÉ DU PREMIER — LE DÉCLENCHEUR DE D2
// ═══════════════════════════════════════════════════════════════════════════
//
//  L'écart du PREMIER, c'est la différence entre la probabilité de victoire
//  PRÉVUE pour le favori et le taux de victoire OBSERVÉ du favori.
//
//  ⚠️ Ce n'est PAS l'ECE. L'ECE pondère toutes les tranches et mesure la FORME
//     de la calibration ; le déclencheur de D2 porte sur le PREMIER seul, et
//     c'est lui, et lui seul, qui arme la réestimation. Les deux grandeurs
//     sont calculées séparément, et l'ECE reste publiée pour le diagnostic.

/// L'écart prévu/observé du premier, avec son erreur-type et son seuil.
///
/// Toutes les grandeurs sont des FRACTIONS (0,07 = 7 points), jamais des
/// pourcentages — l'affichage convertit, le calcul non.
class EcartPremier {
  const EcartPremier({
    required this.nbCourses,
    required this.premierPrevuMoyen,
    required this.premierObserve,
    required this.ecart,
    required this.erreurType,
    required this.seuil,
  });

  /// Nombre de courses entrant dans la mesure.
  final int nbCourses;

  /// Moyenne des probabilités de victoire PRÉVUES du premier (le favori du
  /// modèle), sur les courses de la fenêtre.
  final double premierPrevuMoyen;

  /// Taux de victoire OBSERVÉ du premier.
  final double premierObserve;

  /// `premierPrevuMoyen − premierObserve`. Positif = le modèle SURESTIME.
  final double ecart;

  /// Demi-seuil conventionnel D2, 0,45 / √n.
  final double erreurType;

  /// Seuil de déclenchement : `2 × erreurType` (D2, « deux erreurs-types »).
  final double seuil;

  /// Le déclencheur est ARMÉ si `|écart| > seuil`.
  ///
  /// ⚠️ Comparaison STRICTE : un écart EXACTEMENT égal à deux erreurs-types
  ///    n'arme pas la recalibration. C'est la lecture littérale de D2
  ///    (« supérieur à deux erreurs-types »).
  bool get declencheurArme => ecart.abs() > seuil;

  /// PART de l'écart mesuré en erreurs-types. Utile au diagnostic, et c'est
  /// cette grandeur — et non `ecart` seul — qui est comparable d'une fenêtre
  /// à l'autre.
  double get ecartEnErreursTypes =>
      erreurType > 0.0 ? ecart.abs() / erreurType : 0.0;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'nbCourses': nbCourses,
        'premierPrevuMoyen': premierPrevuMoyen,
        'premierObserve': premierObserve,
        'ecart': ecart,
        'erreurType': erreurType,
        'seuil': seuil,
        'declencheurArme': declencheurArme,
      };
}

/// Observé par course : la probabilité prévue pour le PREMIER et le résultat.
///
/// [premierPrevu] est la plus forte probabilité du modèle dans la course ;
/// [premierGagnant] vaut `true` si c'est bien ce cheval qui a gagné.
class ObservationPremier {
  const ObservationPremier({
    required this.date,
    required this.premierPrevu,
    required this.premierGagnant,
  });

  /// Date de la course — sert à la SÉPARATION CHRONOLOGIQUE, jamais à autre
  /// chose.
  final DateTime date;

  final double premierPrevu;
  final bool premierGagnant;
}

/// Calcule l'écart prévu/observé du premier sur [observations].
///
/// PURE. Rend `null` si la liste est vide : aucun écart n'existe alors, et
/// rendre 0,0 laisserait croire à une calibration parfaite.
EcartPremier? ecartPremier(
  List<ObservationPremier> observations,
) {
  if (observations.isEmpty) return null;
  double somme = 0.0;
  double correction = 0.0;
  int gagnants = 0;
  for (final ObservationPremier o in observations) {
    final v = o.premierPrevu - correction;
    final suivant = somme + v;
    correction = (suivant - somme) - v;
    somme = suivant;
    if (o.premierGagnant) gagnants++;
  }
  final int n = observations.length;
  final double prevu = somme / n;
  final double observe = gagnants / n;
  final double erreurType = kFacteurErreurTypeEcartPremier / math.sqrt(n);
  return EcartPremier(
    nbCourses: n,
    premierPrevuMoyen: prevu,
    premierObserve: observe,
    ecart: prevu - observe,
    erreurType: erreurType,
    seuil: kMultiplicateurSeuilEcart * erreurType,
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  4. LES ESTIMATEURS — AJUSTEMENT SUR UNE PÉRIODE, PUIS ÉVALUATION
//     INDÉPENDANTE SUR UNE AUTRE (séparation chronologique)
// ═══════════════════════════════════════════════════════════════════════════
//
//  ⚠️ RÈGLE CENTRALE, ET C'EST ELLE QUE LE §8.4 NOMME « séparation
//     chronologique entre ajustement et évaluation indépendante » :
//
//     l'ajustement ne voit QUE des courses ANTÉRIEURES à la date de rupture ;
//     l'évaluation ne voit QUE des courses POSTÉRIEURES. Aucune course ne
//     participe aux deux. Le découpage n'est JAMAIS aléatoire.
//
//  Le découpage lui-même est DÉJÀ ÉCRIT ET PROUVÉ : `decouperParDateDeRupture`
//  (`decoupage_selection_pc11.dart`), qui prend la MÉDIANE des journées
//  distinctes et refuse de découper quand la partition ne serait pas honnête.
//  On le RÉUTILISE — on ne le réécrit pas.

/// Un couple (probabilité prévue, résultat observé) pour un événement binaire.
class PaireCalibration {
  const PaireCalibration({required this.h, required this.y});

  /// Probabilité AVANT recalage (Harville, Softmax, …). Doit être dans ]0 ; 1[.
  final double h;

  /// 1 si l'événement s'est produit, 0 sinon.
  final int y;

  bool get estValide => h.isFinite && h > 0.0 && h < 1.0 && (y == 0 || y == 1);
}

/// Ajuste un recalage logistique `σ(a + b·logit(H))` par maximum de
/// vraisemblance, par itérations de Newton (IRLS).
///
/// Rend `null` si l'échantillon est vide, s'il ne contient qu'UNE seule
/// valeur distincte de `H` (la pente est alors non identifiable : le Hessien
/// est singulier), ou si l'itération diverge. Rendre `null` est un REFUS
/// explicite : on ne renvoie jamais un couple par défaut.
Platt? ajusterPlatt(
  List<PaireCalibration> paires, {
  int iterationsMax = 100,
  double tolerance = 1e-12,
}) {
  final List<PaireCalibration> valides =
      paires.where((PaireCalibration p) => p.estValide).toList();
  // Il faut au moins 2 points d'appui, et au moins 2 logit distincts.
  if (valides.length < 2) return null;
  final Set<double> logitsDistincts = <double>{
    for (final PaireCalibration p in valides)
      (logitProba(p.h) * 1e6).roundToDouble(),
  };
  if (logitsDistincts.length < 2) return null;

  double a = 0.0; // ordonnée
  double b = 1.0; // pente (départ : identité, aucun recalage)
  for (int it = 0; it < iterationsMax; it++) {
    double g0 = 0.0, g1 = 0.0; // gradient
    double h00 = 0.0, h01 = 0.0, h11 = 0.0; // Hessien (négatif)
    for (final PaireCalibration p in valides) {
      final double x = logitProba(p.h);
      final double z = a + b * x;
      final double s = sigmoide(z);
      final double w = s * (1.0 - s);
      g0 += (p.y - s);
      g1 += (p.y - s) * x;
      h00 += w;
      h01 += w * x;
      h11 += w * x * x;
    }
    final double det = h00 * h11 - h01 * h01;
    if (!det.isFinite || det.abs() < 1e-14) return null;
    final double da = (h11 * g0 - h01 * g1) / det;
    final double db = (h00 * g1 - h01 * g0) / det;
    // Pas de Newton plafonné : une vraisemblance logistique est concave, mais
    // un échantillon quasi séparable ferait exploser la pente. On borne le
    // déplacement, on ne borne jamais le résultat.
    final double norme = math.sqrt(da * da + db * db);
    final double k = norme > 5.0 ? 5.0 / norme : 1.0;
    final double aNew = a + da * k;
    final double bNew = b + db * k;
    if (!aNew.isFinite || !bNew.isFinite) return null;
    final double deplacement = (aNew - a).abs() + (bNew - b).abs();
    a = aNew;
    b = bNew;
    if (deplacement < tolerance) break;
  }
  if (!a.isFinite || !b.isFinite || b <= 0.0) return null;
  return Platt(ordonnee: a, pente: b);
}

/// Ajuste la température β d'un Softmax par maximum de vraisemblance
/// conditionnelle, sur des courses dont on connaît le gagnant.
///
/// Chaque course est `(scores par partant, indice du gagnant)`. La
/// vraisemblance est `Σ_c [β·s_w − log Σⱼ exp(β·s_j)]`, strictement concave
/// en β : la recherche par Newton 1D est sûre, et la dérivée seconde est
/// exactement la variance du score sous le Softmax courant.
///
/// Rend `null` si le corpus est vide, s'il n'y a aucune variation de score
/// (β non identifiable), ou si β estimé sort de ]0 ; +∞[.
double? ajusterBetaSoftmax(
  List<(List<double>, int)> courses, {
  int iterationsMax = 200,
  double tolerance = 1e-12,
}) {
  // On écarte les courses inexploitables — jamais silencieusement : un corpus
  // qui devient vide est un REFUS, pas un β par défaut.
  final List<(List<double>, int)> valides = <(List<double>, int)>[
    for (final (List<double> s, int w) in courses)
      if (s.length >= 2 && w >= 0 && w < s.length) (s, w),
  ];
  if (valides.length < 2) return null;

  // Variation de score : sans elle, la vraisemblance est plate et β n'existe
  // pas. On mesure l'étendue plutôt que de la supposer.
  double smin = double.infinity, smax = -double.infinity;
  for (final (List<double> s, int _) in valides) {
    for (final double v in s) {
      if (v < smin) smin = v;
      if (v > smax) smax = v;
    }
  }
  if (!(smax - smin).isFinite || smax - smin < 1e-9) return null;

  double beta = kS82BetaFige; // départ : la valeur livrée de Fable
  for (int it = 0; it < iterationsMax; it++) {
    double g = 0.0, h = 0.0;
    for (final (List<double> s, int w) in valides) {
      double m = double.negativeInfinity;
      for (final double v in s) {
        if (v > m) m = v;
      }
      double somme = 0.0, sommeS = 0.0, sommeS2 = 0.0;
      for (final double v in s) {
        final double e = math.exp(beta * (v - m));
        somme += e;
        sommeS += e * v;
        sommeS2 += e * v * v;
      }
      if (somme <= 0.0) return null;
      final double moy = sommeS / somme;
      // ⚠️ NE PAS NOMMER CETTE VARIABLE `var` : c'est un MOT-CLÉ Dart, et
      //    `final double var = …` ne compile pas.
      final double variance = sommeS2 / somme - moy * moy;
      g += s[w] - moy;
      h += variance;
    }
    if (!h.isFinite || h <= 1e-14) return null;
    final double pas = g / h;
    final double betaNew = beta + pas;
    if (!betaNew.isFinite) return null;
    final double deplacement = (betaNew - beta).abs();
    beta = betaNew;
    if (deplacement < tolerance) break;
  }
  if (!beta.isFinite || beta <= 0.0) return null;
  return beta;
}

/// Ajuste l'exposant γ de la référence PMU
/// `qᵢ = (1/coteᵢ)^γ / Σⱼ (1/coteⱼ)^γ` par maximum de vraisemblance.
///
/// Même structure que [ajusterBetaSoftmax] : on travaille sur
/// `xᵢ = log(1/coteᵢ)` et la vraisemblance est `Σ_c [γ·x_w − log Σⱼ exp(γ·x_j)]`.
/// C'est la même famille exponentielle, donc la même concavité — mais ce sont
/// DEUX paramètres distincts, et on ne les confond jamais.
double? ajusterGammaPmu(
  List<(List<double>, int)> courses, {
  int iterationsMax = 200,
  double tolerance = 1e-12,
}) {
  final List<(List<double>, int)> valides = <(List<double>, int)>[];
  for (final (List<double> cotes, int w) in courses) {
    if (cotes.length < 2 || w < 0 || w >= cotes.length) continue;
    // Cotes admissibles seulement : une cote non finie ou <= 0 rend le
    // logarithme indéterminé, et on n'invente pas de remplacement.
    if (cotes.any((double c) => !c.isFinite || c <= 0.0)) continue;
    valides.add((cotes, w));
  }
  if (valides.length < 2) return null;
  final List<(List<double>, int)> enLog = <(List<double>, int)>[
    for (final (List<double> cotes, int w) in valides)
      (<double>[for (final double c in cotes) math.log(1.0 / c)], w),
  ];
  return ajusterBetaSoftmax(enLog,
      iterationsMax: iterationsMax, tolerance: tolerance);
}

// ═══════════════════════════════════════════════════════════════════════════
//  5. LA LIAISON ENTRE LES PONDÉRATIONS ET LEUR CALIBRATION
// ═══════════════════════════════════════════════════════════════════════════
//
//  Le §8.4 exige une « liaison entre les pondérations et leur calibration ».
//  Elle est ICI rendue IMPOSSIBLE À OUBLIER : l'objet de calibration porte
//  l'EMPREINTE des pondérations sous lesquelles il a été mesuré, et une
//  calibration dont l'empreinte ne correspond plus aux pondérations courantes
//  est déclarée PÉRIMÉE. On ne l'applique jamais en silence.
//
//  Pourquoi une empreinte et pas une date : les poids peuvent changer SANS
//  que la date change (une réestimation V6 peut échouer, un import de
//  sauvegarde peut restaurer d'autres poids). L'empreinte, elle, change dès
//  qu'un seul des 19 poids change. C'est la seule forme de liaison qui ne
//  puisse pas mentir.
//
//  `empreinte64Brut` est RÉUTILISÉE (`utils/elo_empreinte.dart`) : elle est
//  déterministe, ne dépend ni de `hashCode` ni de l'ordre d'itération d'une
//  Map, et ne peut pas lever.

/// Construit une empreinte stable à partir des poids effectifs, quel que soit
/// leur ordre d'insertion.
///
/// Les 19 clés sont TRIÉES avant concaténation : deux Maps identiques mais
/// construites dans un ordre différent rendent la MÊME empreinte. Sans ce
/// tri, la liaison dépendrait d'un détail d'implémentation.
String empreintePonderationsDe(Map<String, double> poids) {
  final List<String> cles = poids.keys.toList()..sort();
  final StringBuffer sb = StringBuffer();
  for (final String c in cles) {
    final double v = poids[c] ?? 0.0;
    // 12 décimales : au-delà, on distinguerait des bruits de projection qui
    // ne changent aucun calcul. En deçà, deux poids réellement différents
    // pourraient se confondre.
    sb.write(c);
    sb.write('=');
    sb.write(v.toStringAsFixed(12));
    sb.write(';');
  }
  return empreinte64Brut(sb.toString());
}

/// Un objet de calibration DATÉ, COHÉRENT, et LIGNE aux pondérations.
///
/// C'est la structure que le §8.4 désigne par « objet de calibration daté et
/// cohérent ». Toutes les grandeurs y sont FIGÉES : aucune n'est recalculée à
/// la lecture, donc un objet relu depuis le disque porte exactement ce qui a
/// été mesuré.
class ObjetCalibrationDate {
  const ObjetCalibrationDate({
    required this.versionSchema,
    required this.origine,
    required this.dateMesure,
    required this.empreintePonderations,
    required this.parametres,
    required this.ecartAvant,
    required this.ecartApres,
    required this.eceAvant,
    required this.eceApres,
    required this.nbCoursesAjustement,
    required this.nbCoursesEvaluation,
    required this.dateRupture,
    this.plattSurBetaPublie = true,
    this.ecartApresCandidat,
    this.gammaReestime = false,
    this.gammaCourses = 0,
  });

  /// Version du schéma de sérialisation. Une version inconnue est REFUSÉE à la
  /// lecture : on ne devine pas la forme d'un blob d'une autre époque.
  final int versionSchema;

  /// [kOrigineCalibrationInitiale] ou [kOrigineCalibrationReestimee].
  final String origine;

  /// Date à laquelle les paramètres ont été mesurés. C'est elle qui rend
  /// l'objet DATÉ, et c'est elle que le rythme mensuel compare.
  final DateTime dateMesure;

  /// Empreinte des pondérations sous lesquelles les paramètres ont été
  /// mesurés — la LIAISON du §8.4.
  final String empreintePonderations;

  /// Les paramètres produits (ou livrés, pour l'objet initial).
  final ParametresCalibration parametres;

  /// Écart prévu/observé du premier, MESURÉ sur la période d'AJUSTEMENT.
  final EcartPremier? ecartAvant;

  /// Écart prévu/observé du premier, MESURÉ sur la période d'ÉVALUATION
  /// INDÉPENDANTE, paramètres FIGÉS. C'est le seul écart qui vaille comme
  /// mesure de qualité : `ecartAvant` a servi à ajuster, il est optimiste
  /// par construction.
  final EcartPremier? ecartApres;

  /// ECE d'ajustement (avant / après recalage).
  final double? eceAvant;
  final double? eceApres;

  final int nbCoursesAjustement;
  final int nbCoursesEvaluation;

  /// ★ G.66 — LES PARAMÈTRES PLATT PUBLIÉS ONT-ILS ÉTÉ AJUSTÉS SUR LA
  ///     TEMPÉRATURE PUBLIÉE ?
  ///
  /// `true` : les sept recalages ont été ajustés sur des `H` RECALCULÉES à la
  ///          température β publiée dans [parametres] (ou, pour l'objet initial,
  ///          livrées par Fable à β = 0,0871, qui EST le β publié — §8.2 / D3).
  /// `false` : les recalages proviennent de paires établies à une AUTRE
  ///          température. Le fait est PUBLIÉ, jamais tu : c'est ce booléen qui
  ///          rend l'anomalie 3 mesurable dans un objet persisté.
  ///
  /// ⚠️ La production fournit toujours le recalculateur : un objet réestimé
  ///    persisté porte donc `true`. `false` n'est atteignable que par un
  ///    appelant qui n'a pas fourni de recalculateur — cas des corpus de
  ///    laboratoire — et il le DIT.
  final bool plattSurBetaPublie;

  /// ★ G.66 — L'ÉCART DU MODÈLE **CANDIDAT** SUR LA PÉRIODE INDÉPENDANTE.
  ///
  /// [ecartApres] mesure le modèle COURANT sur la période postérieure (c'est
  /// le déclencheur validé par Fable, inchangé) ; celui-ci mesure le CANDIDAT
  /// (Softmax à β̂ sur les scores figés) sur la MÊME période. Les deux écarts
  /// portent ainsi sur les mêmes observations, et la comparaison est lisible
  /// sans confondre déclenchement et évaluation.
  ///
  /// ⚠️ Aucune règle d'acceptation nouvelle n'en est déduite : la seule règle
  ///    d'acceptation reste le déclencheur validé.
  final EcartPremier? ecartApresCandidat;

  /// Date de rupture chronologique effectivement utilisée.
  final DateTime? dateRupture;

  /// ★★ G.70 — ANOMALIE 7 (D7-A) : PROVENANCE DE γ.
  ///
  /// `true` : γ a été RÉESTIMÉ sur les cotes authentiques de T₀ de la période
  ///          d'ajustement, par `ajusterGammaPmu()` — au moins
  ///          [gammaCourses] courses portaient des cotes admissibles.
  /// `false` : γ est la valeur LIVRÉE `kGammaPmuInitial` (1,018, arbitrage D2).
  ///          Ce n'est JAMAIS présenté comme une réestimation : c'est la
  ///          décision validée R-4.6, et c'est ce booléen qui la rend
  ///          mesurable dans un objet PERSISTÉ.
  ///
  /// ⚠️ Ambiguïté impossible : γ estimé par coïncidence à 1,018 porte
  ///    `gammaReestime = true` ET `gammaCourses > 0` ; le repli porte
  ///    `gammaReestime = false` ET `gammaCourses = 0`.
  final bool gammaReestime;

  /// ★★ G.70 — le nombre de COURSES d'ajustement qui ont effectivement porté
  ///    des cotes admissibles et dont γ a été estimé. Zéro ⇒ repli sur la
  ///    valeur livrée.
  final int gammaCourses;

  bool get estReestimee => origine == kOrigineCalibrationReestimee;
  /// La calibration est PÉRIMÉE si les pondérations courantes ne sont plus
  /// celles sous lesquelles elle a été mesurée. Cette propriété est la
  /// LIAISON du §8.4, interrogée à chaque usage.
  bool estPerimeePour(Map<String, double> ponderationsCourantes) =>
      empreintePonderationsDe(ponderationsCourantes) != empreintePonderations;

  /// L'échéance mensuelle est-elle atteinte depuis [maintenant] ?
  ///
  /// ⚠️ Le rythme est PROPOSÉ par Fable : cette méthode dit seulement « le
  ///    mois proposé est écoulé », jamais « il est temps au sens optimal ».
  bool echeanceMensuelleAtteinte(DateTime maintenant) =>
      maintenant.difference(dateMesure) >= kCadenceMensuelleProposee;

  /// Le déclencheur de D2 est-il armé sur l'évaluation INDÉPENDANTE ?
  bool get declencheurArme => ecartApres?.declencheurArme ?? false;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'versionSchema': versionSchema,
        'origine': origine,
        'dateMesure': dateMesure.toIso8601String(),
        'empreintePonderations': empreintePonderations,
        'parametres': parametres.toJson(),
        'ecartAvant': ecartAvant?.toJson(),
        'ecartApres': ecartApres?.toJson(),
        'eceAvant': eceAvant,
        'eceApres': eceApres,
        'nbCoursesAjustement': nbCoursesAjustement,
        'nbCoursesEvaluation': nbCoursesEvaluation,
        'dateRupture': dateRupture?.toIso8601String(),
        // ★ G.66 — deux champs AJOUTÉS, optionnels à la relecture : un blob
        //   persisté avant G.66 reste lisible et garde ses valeurs par défaut.
        //   Aucun changement de `kVersionSchemaCalibration` : la compatibilité
        //   des sauvegardes existantes est une protection, pas une commodité.
        'plattSurBetaPublie': plattSurBetaPublie,
        'ecartApresCandidat': ecartApresCandidat?.toJson(),
        // ★★ G.70 — deux champs AJOUTÉS, optionnels à la relecture : un blob
        //   persisté avant G.70 reste lisible et garde ses valeurs par défaut
        //   (repli déclaré, zéro course). Aucun changement de
        //   `kVersionSchemaCalibration` : la compatibilité des sauvegardes
        //   existantes reste une protection.
        'gammaReestime': gammaReestime,
        'gammaCourses': gammaCourses,
      };

  /// Reconstruit l'objet. Rend `null` si le schéma est inconnu, si un champ
  /// obligatoire manque, ou si les paramètres sont incohérents.
  ///
  /// ⚠️ On ne « répare » RIEN : un objet illisible est un refus, pas une
  ///    occasion de reprendre les valeurs d'usine en silence.
  static ObjetCalibrationDate? depuisJson(Object? brut) {
    if (brut is! Map) return null;
    // ★★ CONTRÔLE INDÉPENDANT 25/12/2026 — CONSTAT A05, occurrence équivalente.
    //    `v.toInt()` AVANT la validation acceptait une version DÉCIMALE
    //    (1.9 → 1) comme si elle valait le schéma courant. La valeur numérique
    //    EXACTE est confrontée au schéma attendu, sans conversion préalable.
    final Object? v = brut['versionSchema'];
    if (v is! num || !v.isFinite || v != kVersionSchemaCalibration) {
      return null;
    }
    final Object? origine = brut['origine'];
    if (origine is! String) return null;
    final DateTime? dateMesure =
        DateTime.tryParse('${brut['dateMesure'] ?? ''}');
    if (dateMesure == null) return null;
    final Object? empreinte = brut['empreintePonderations'];
    if (empreinte is! String || empreinte.isEmpty) return null;
    final ParametresCalibration? parametres =
        ParametresCalibration.depuisJson(brut['parametres']);
    if (parametres == null) return null;
    final Object? nbA = brut['nbCoursesAjustement'];
    final Object? nbE = brut['nbCoursesEvaluation'];
    if (nbA is! num || nbE is! num) return null;
    return ObjetCalibrationDate(
      versionSchema: kVersionSchemaCalibration,
      origine: origine,
      dateMesure: dateMesure,
      empreintePonderations: empreinte,
      parametres: parametres,
      ecartAvant: _ecartDepuisJson(brut['ecartAvant']),
      ecartApres: _ecartDepuisJson(brut['ecartApres']),
      eceAvant: (brut['eceAvant'] as num?)?.toDouble(),
      eceApres: (brut['eceApres'] as num?)?.toDouble(),
      nbCoursesAjustement: nbA.toInt(),
      nbCoursesEvaluation: nbE.toInt(),
      dateRupture: DateTime.tryParse('${brut['dateRupture'] ?? ''}'),
      // ★★ G.66 — POINT DE VIGILANCE : L'ABSENCE DU CHAMP NE CERTIFIE RIEN.
      //
      //   Un blob antérieur à G.66 n'a pas ce champ. Lui donner `true` était
      //   une CERTIFICATION GRATUITE : avant G.66, `recalibrer()` n'a JAMAIS
      //   recalculé les `H` à β̂, si bien qu'une calibration RÉESTIMÉE de cette
      //   époque porte, par construction, des paramètres Platt ajustés à
      //   `kS82BetaFige` (0,0871) alors que son β publié diffère — c'est
      //   exactement le défaut de l'anomalie 3.
      //
      //   La règle est donc DOUBLE, et elle repose sur une donnée DÉJÀ portée
      //   par l'objet, la provenance :
      //     · origine `initiale_fable` ⇒ `true`. Les sept recalages de Fable
      //       (§8.2 / D3) ont été ajustés à β = 0,0871, qui EST le β publié par
      //       cet objet : aucun écart de température n'existe.
      //     · origine `reestimee` ⇒ `false`. La cohérence n'est pas démontrée,
      //       donc elle n'est pas affirmée.
      //
      //   ⚠️ Aucune donnée n'est supprimée ni réécrite : l'objet reste lisible,
      //      et c'est `servirTableDecisionnelle` qui décide de ne pas le servir
      //      (repli sur la table livrée, mécanisme déjà en place).
      plattSurBetaPublie: brut['plattSurBetaPublie'] is bool
          ? brut['plattSurBetaPublie'] as bool
          : origine == kOrigineCalibrationInitiale,
      ecartApresCandidat: _ecartDepuisJson(brut['ecartApresCandidat']),
      // ★★ G.70 — POINT DE VIGILANCE, MÊME RÈGLE QUE G.66 CI-DESSUS : UN
      //   CHAMP ABSENT NE CERTIFIE RIEN. Un blob antérieur à G.70 n'a pas ces
      //   clés, et γ y était `kGammaPmuInitial` par construction — donc
      //   `gammaReestime: false` est ici l'EXACTE VÉRITÉ, pas une
      //   approximation : aucun objet persisté avant G.70 n'a jamais estimé γ.
      gammaReestime: brut['gammaReestime'] is bool
          ? brut['gammaReestime'] as bool
          : false,
      gammaCourses: brut['gammaCourses'] is num
          ? (brut['gammaCourses'] as num).toInt()
          : 0,
    );
  }

  static EcartPremier? _ecartDepuisJson(Object? brut) {
    if (brut is! Map) return null;
    final Object? n = brut['nbCourses'];
    final Object? prevu = brut['premierPrevuMoyen'];
    final Object? observe = brut['premierObserve'];
    final Object? et = brut['erreurType'];
    if (n is! num || prevu is! num || observe is! num || et is! num) {
      return null;
    }
    final double p = prevu.toDouble();
    final double o = observe.toDouble();
    final double e = et.toDouble();
    return EcartPremier(
      nbCourses: n.toInt(),
      premierPrevuMoyen: p,
      premierObserve: o,
      ecart: p - o,
      erreurType: e,
      seuil: kMultiplicateurSeuilEcart * e,
    );
  }

  @override
  String toString() => 'ObjetCalibrationDate($origine, '
      'date=$dateMesure, ajustement=$nbCoursesAjustement, '
      'évaluation=$nbCoursesEvaluation, déclencheur=$declencheurArme)';
}

// ═══════════════════════════════════════════════════════════════════════════
//  6. L'ORCHESTRATION — DÉCOUPAGE, AJUSTEMENT, ÉVALUATION INDÉPENDANTE
// ═══════════════════════════════════════════════════════════════════════════

/// Une course entrant dans une candidature de recalibration.
///
/// ⚠️ Ce que la recalibration lit ici est EXACTEMENT ce qu'elle a le droit de
///    lire : une date, des probabilités déjà produites par le modèle courant,
///    l'identité du gagnant, et les paires d'événements pour le recalage
///    Platt. Rien d'autre. Elle ne lit NI les 19 poids, NI θ, NI la formule S.
class CourseCalibrable {
  const CourseCalibrable({
    required this.date,
    required this.probabilites,
    required this.gagnant,
    this.scoresBruts = const <String, double>{},
    this.paires = const <String, PaireCalibration>{},
    this.nbPartants = 0,
    this.cotes = const <String, double>{},
  });

  /// ★★ G.70 — ANOMALIE 7 (D7-A) : LES COTES AUTHENTIQUES, TELLES QUE
  ///     CAPTURÉES À T₀ (`cotes_t0` de l'instantané).
  ///
  /// ── LE DÉFAUT QUE CE CHAMP FERME ─────────────────────────────────────────
  /// `ajusterGammaPmu()` existait depuis le §8.1 et n'avait **AUCUN**
  /// consommateur de production (`grep` mesuré : une seule occurrence hors
  /// définition, et c'était un test). `recalibrer()` écrivait en dur
  /// `const double gamma = kGammaPmuInitial` (1,018) avec le commentaire
  /// « les cotes ne sont pas portées par CourseCalibrable ». Or l'arbitrage D2
  /// prescrit : « γ mesuré : 1,018 (X1), 1,075 (X0). Valeur initiale 1,018,
  /// **ré-estimée avec β** ». γ n'était donc jamais réestimé.
  ///
  /// ── CE QUI EST EMPLOYÉ ────────────────────────────────────────────────────
  /// `cotes` porte `numéro → multiplicateur BRUT du Simple Gagnant`, tels que
  /// CONSERVÉS à T₀ (jamais un dividende d'après-course, jamais une cote
  /// recalculée). `ajusterGammaPmu` est RÉUTILISÉ tel quel — il ajuste déjà
  /// `Σ_c [γ·x_w − log Σⱼ exp(γ·x_j)]` sur `xᵢ = log(1/coteᵢ)`.
  ///
  /// ⚠️ VIDE (`{}`) ⇒ γ n'est **PAS** estimable : la course est ÉCARTÉE de
  ///    l'estimation de γ (jamais complétée par une cote inventée). Si aucune
  ///    course ne porte de cotes admissibles, `recalibrer()` REFUSE avec
  ///    `gammaNonEstimable` — motif qui existait déjà dans l'enum et n'était
  ///    jamais employé.
  ///
  /// ⚠️ Le champ est ADDITIF à valeur par défaut vide : toutes les fixtures
  ///    existantes compilent sans retouche, et un corpus sans cotes garde
  ///    exactement le comportement d'avant.
  final Map<String, double> cotes;

  /// Date de la course. Sert à la séparation chronologique, et à rien d'autre.
  final DateTime date;

  /// Probabilités de victoire par numéro de partant, telles que le MODÈLE
  /// COURANT les produit (Softmax à β courant, recalé par le Platt courant).
  ///
  /// ⚠️ C'est la grandeur SERVIE à la décision. Elle sert ici à DEUX choses :
  ///    l'évaluation indépendante (`observationPremier`, donc le déclencheur)
  ///    et la constitution des POINTS D'APPUI des recalages Platt, qui sont
  ///    estimés sur les probabilités effectivement servies.
  final Map<String, double> probabilites;

  /// ★★ ARBITRAGE DU 18/12/2026 (option A) — LES SCORES BRUTS V6, SUR
  ///     L'ÉCHELLE ABSOLUE VALIDÉE PAR FABLE :
  ///         `sᵢ = Σⱼ wⱼ · noteᵢⱼ`, `w` = 19 pondérations V6 PROJETÉES, Σw = 1.
  ///
  /// ── LE DÉFAUT QUE CE CHAMP FERME, ET IL ÉTAIT NUMÉRIQUE ──────────────────
  /// `recalibrer()` estimait β sur les LOGITS des probabilités fournies :
  ///     `xᵢ = logit(pᵢ) = β₀·sᵢ + c`  (identité du Softmax),
  ///     puis `ajusterBetaSoftmax` ajustait `softmax(β̂ · x)`, ce qui rend
  ///     `β̂ = β_vrai / β₀` — un facteur CORRECTIF RELATIF, pas une température
  ///     absolue. Ce β̂ était ensuite écrit dans `parametres.beta`, que la
  ///     décision (`probabilitesDecisionnelles`) applique DIRECTEMENT aux
  ///     scores bruts `s`. Un facteur relatif appliqué à la place d'une
  ///     température absolue : la température obtenue était fausse d'un
  ///     facteur ≈ 1/0,0871, soit ≈ 11,5.
  ///
  ///   ⚠️ Le défaut était LATENT tant que β était inerte (correctif `eb7a7c1`).
  ///      Le raccordement du déclenchement le rend ACTIF : il devait donc être
  ///      fermé AVANT de câbler quoi que ce soit.
  ///
  /// ── CE QUI EST EMPLOYÉ ───────────────────────────────────────────────────
  /// `ajusterBetaSoftmax` est RÉUTILISÉ tel quel — il ajuste déjà
  /// `Σ_c [β·s_w − log Σⱼ exp(β·s_j)]` sur des SCORES. Aucune conversion
  /// empirique, aucune seconde méthode d'estimation n'est introduite.
  ///
  /// ⚠️ Champ VIDE (`{}`) ⇒ β n'est PAS estimable et `recalibrer()` REFUSE
  ///    avec `betaNonEstimable` : on ne retombe jamais sur l'ancienne échelle
  ///    en silence. Un corpus de recalibration doit porter ses scores.
  final Map<String, double> scoresBruts;

  /// Numéro du cheval gagnant.
  final String gagnant;

  /// Paires (H, y) par événement calibré — sert au recalage Platt. Un
  /// événement absent n'est pas recalé : il garde ses paramètres livrés.
  final Map<String, PaireCalibration> paires;

  /// ★★ G.66 — ANOMALIE 3 : L'EFFECTIF RÉGLEMENTAIRE DE LA COURSE.
  ///
  /// ── LE DÉFAUT QUE CE CHAMP FERME, ET IL ÉTAIT NUMÉRIQUE ──────────────────
  /// `recalibrer()` estimait β̂ sur les SCORES BRUTS de la période d'ajustement,
  /// mais les sept `H` des paires Platt lui étaient FOURNIES, calculées par
  /// `construireCorpusRecalibration` à la température LIVRÉE `kS82BetaFige`
  /// (0,0871). Les paramètres Platt étaient donc ajustés sur des `H(β₀)`, puis
  /// publiés dans le même objet qu'un β̂ ≠ β₀. En production la décision
  /// applique `appliquerRecalage(platt, H(β̂))` : les deux moitiés de la même
  /// chaîne ne parlaient pas de la même température.
  ///
  /// ── CE QU'IL FAUT POUR RECALCULER, ET RIEN DE PLUS ───────────────────────
  /// Les `H` se recalculent à partir de : la distribution de victoire à β̂
  /// (déduite de [scoresBruts], donc DÉJÀ portée), les scores (DÉJÀ portés :
  /// `selectionIaParScore` est déterministe), et L'EFFECTIF RÉGLEMENTAIRE — le
  /// seul nombre qui manquait, parce qu'il commande les places payées et les
  /// combinatoires de `probabilitesPourPari`. Les issues `y` sont DÉJÀ portées
  /// par [paires] : elles ne dépendent pas de β et ne sont jamais recopiées.
  ///
  /// ⚠️ Les places officielles ne sont PAS dupliquées ici : l'issue de chaque
  ///    événement est déjà `paires[e].y`. Recopier l'arrivée créerait une
  ///    seconde source de vérité susceptible de diverger de la première.
  ///
  /// ⚠️ `0` ⇒ inconnu. Une course sans effectif réglementaire n'est JAMAIS
  ///    complétée par `scores.length` ici : c'est le constructeur de corpus qui
  ///    a le droit de replier sur la taille du champ, et il le fait déjà.
  final int nbPartants;

  bool get estExploitable =>
      probabilites.length >= 2 &&
      gagnant.isNotEmpty &&
      probabilites.containsKey(gagnant);

  /// L'observation « premier » de cette course : la plus forte probabilité, et
  /// si c'est bien ce cheval qui a gagné.
  ///
  /// ⚠️ Égalité de probabilités : on retient la PLUS PETITE clé numérique
  ///    (départage déterministe, jamais `hashCode`). Un départage arbitraire
  ///    rendrait la mesure dépendante de l'ordre d'itération.
  ObservationPremier? get observationPremier =>
      observationPremierPour(probabilites);

  /// ★ G.66 — la même observation, pour UNE distribution fournie.
  ///
  /// L'évaluation du modèle CANDIDAT (Softmax à β̂ sur les scores figés) doit
  /// porter sur les MÊMES courses que celle du modèle courant, avec la même
  /// règle de « premier ». Extraire la règle ici évite d'en écrire une seconde,
  /// qui pourrait départager autrement et rendre les deux écarts incomparables.
  ObservationPremier? observationPremierPour(Map<String, double> probs) {
    if (probs.length < 2 ||
        gagnant.isEmpty ||
        !probs.containsKey(gagnant)) {
      return null;
    }
    String? meilleur;
    double maxi = -double.infinity;
    final List<String> cles = probs.keys.toList()..sort();
    for (final String c in cles) {
      final double p = probs[c]!;
      if (p > maxi) {
        maxi = p;
        meilleur = c;
      }
    }
    if (meilleur == null) return null;
    return ObservationPremier(
      date: date,
      premierPrevu: maxi,
      premierGagnant: meilleur == gagnant,
    );
  }
}

/// ★★ G.66 — ANOMALIE 3 : LE RECALCUL DES SEPT PAIRES (H, y) À LA TEMPÉRATURE
///     RETENUE (β̂), fourni par le service qui possède `probabilitesPourPari`.
///
/// ── LE DÉFAUT QUE CE TYPE FERME ────────────────────────────────────────────
/// Les `H` des sept événements étaient calculées à `kS82BetaFige` = 0,0871 et
/// servaient à ajuster les paramètres Platt, tandis que l'objet publié portait
/// le β̂ estimé. « Ne jamais utiliser les probabilités calculées avec
/// β initial = 0,0871 pour ajuster les paramètres Platt destinés à un β
/// différent » : ce type est le seul moyen de recalculer les `H` à β̂ sans
/// déplacer l'ajustement Platt vers un second moteur.
///
/// ── CE QUE CE TYPE EST, ET CE QU'IL N'EST PAS ──────────────────────────────
/// · une fonction PURE et TYPÉE — aucun `dynamic` : le moteur reste pur et
///   garde sa liste EXACTE d'importateurs (R-13.1). `probabilitesPourPari`
///   n'est PAS importé ici ; c'est le service déjà autorisé qui l'apporte ;
/// · elle reçoit la distribution recalculée à β̂, les scores figés, les paires
///   déjà établies et l'effectif réglementaire ;
/// · elle CONSERVE le `y` établi (il ne dépend pas de β) et ne recalcule que
///   le `H` ; elle rend `null` plutôt qu'une paire inventée.
typedef RecalculateurPairesCalibrees = Map<String, PaireCalibration>? Function({
  required Map<String, double> probabilites,
  required Map<String, double> scores,
  required Map<String, PaireCalibration> pairesEtablies,
  required int nbPartants,
});

/// Pourquoi une recalibration n'a PAS été produite.
///
/// ⚠️ Un refus est une DONNÉE, pas une exception : le §8.4 exige que le
///    dernier état valide soit CONSERVÉ, ce qui suppose de savoir dire
///    pourquoi on ne l'a pas remplacé.
enum MotifRefusRecalibration {
  /// Moins de [kEffectifMinimalRecalibration] courses exploitables.
  effectifInsuffisant,

  /// Le découpage chronologique n'a pas pu être fait honnêtement (une seule
  /// date, dates illisibles, un côté trop petit).
  decoupageImpossible,

  /// β n'a pas pu être estimé (score constant, divergence, β ≤ 0).
  betaNonEstimable,

  /// γ n'a pas pu être estimé (cotes inadmissibles, divergence, γ ≤ 0).
  gammaNonEstimable,

  /// Aucun recalage Platt n'a pu être estimé.
  plattNonEstimable,

  /// L'évaluation indépendante n'a produit aucune observation.
  evaluationImpossible,

  /// ★ G.66 — les paires (H, y) n'ont pas pu être RECALCULÉES à la température
  /// retenue : aucune course d'ajustement ne porte l'effectif réglementaire
  /// nécessaire. Refuser est la seule issue honnête : ajuster un recalage
  /// Platt sur des `H(β₀)` pour publier un β̂ ≠ β₀ apparie deux grandeurs qui
  /// ne mesurent pas la même échelle.
  pairesNonRecalculables,
  ameliorationNonDemontree,
}

/// Le résultat d'une candidature : soit un objet daté, soit un refus motivé.
class ResultatRecalibration {
  const ResultatRecalibration.reussie(this.objet)
      : motif = null,
        detail = null;

  const ResultatRecalibration.refusee(this.motif, this.detail) : objet = null;

  final ObjetCalibrationDate? objet;
  final MotifRefusRecalibration? motif;
  final String? detail;

  bool get estReussie => objet != null && motif == null;

  @override
  String toString() => estReussie
      ? 'ResultatRecalibration.reussie($objet)'
      : 'ResultatRecalibration.refusee(${motif?.name}: $detail)';
}

/// Tente une recalibration complète sur [courses].
///
/// Les étapes, dans l'ordre, et AUCUNE ne peut être sautée :
///
///   ① FILTRE l'effectif : moins de 2 000 courses exploitables → REFUS.
///      (C'est un plancher de CALIBRATION, jamais une limite d'apprentissage.)
///   ② DÉCOUPE chronologiquement par la MÉDIANE DES DATES DISTINCTES, en
///      RÉUTILISANT `decouperParDateDeRupture` — le module déjà prouvé. Si le
///      découpage est refusé, la recalibration est refusée : on ne calibre pas
///      sur une partition douteuse.
///   ③ AJUSTE β, γ et les recalages Platt sur la SEULE période antérieure.
///   ④ ÉVALUE sur la période POSTÉRIEURE, paramètres FIGÉS — c'est le seul
///      écart qui vaille, et c'est lui qui porte le déclencheur.
///   ⑤ Produit l'objet DATÉ, porteur de l'EMPREINTE des pondérations.
///
/// PURE : aucune horloge n'est lue, aucune écriture n'est faite. [maintenant]
/// est fourni par l'appelant ; s'il est absent, la date de mesure est la
/// dernière date observée dans les données — jamais `DateTime.now()`.
/// [recalculateurPaires] : ★ G.66 — ANOMALIE 3. Fonction PURE et TYPÉE qui
/// recalcule les sept `H` à une température donnée, fournie par le seul module
/// autorisé à connaître `probabilitesPourPari`
/// (`service_recalibration_dynamique.dart`). Sans elle, les paires fournies
/// sont employées telles quelles et l'objet publié le DÉCLARE
/// (`plattSurBetaPublie = false`) : jamais en silence.
ResultatRecalibration recalibrer({
  required List<CourseCalibrable> courses,
  required Map<String, double> ponderations,
  DateTime? maintenant,
  RecalculateurPairesCalibrees? recalculateurPaires,
  double? betaReference,
}) {
  // ── ① effectif ───────────────────────────────────────────────────────────
  final List<CourseCalibrable> exploitables = <CourseCalibrable>[
    for (final CourseCalibrable c in courses)
      if (c.estExploitable) c,
  ];
  if (exploitables.length < kEffectifMinimalRecalibration) {
    return ResultatRecalibration.refusee(
      MotifRefusRecalibration.effectifInsuffisant,
      '${exploitables.length} course(s) exploitable(s) < '
          '$kEffectifMinimalRecalibration exigées par le §8.4',
    );
  }

  // ── ② découpage chronologique, par la médiane des dates distinctes ──────
  final List<ObservationDatee> datees = <ObservationDatee>[
    for (final CourseCalibrable c in exploitables)
      ObservationDatee(date: c.date, valeur: 0.0),
  ];
  final DecoupageTemporal decoupage = decouperParDateDeRupture(datees);
  if (!decoupage.estDisponible) {
    return ResultatRecalibration.refusee(
      MotifRefusRecalibration.decoupageImpossible,
      'découpage refusé : ${decoupage.motifIndisponibilite} '
          '(${decoupage.nbDatesDistinctes} date(s) distincte(s))',
    );
  }
  final DateTime rupture = decoupage.dateRupture!;
  // Même partition civile que PC11, y compris si c.date est UTC.
  bool avantRupture(CourseCalibrable c) =>
      DateTime(c.date.year, c.date.month, c.date.day).isBefore(rupture);

  // ⚠️ La partition est refaite ICI sur les COURSES, pas sur les valeurs : le
  //    module de découpage ne transporte que des `double`, il ne peut pas
  //    rendre les courses. La règle est la MÊME — strictement antérieure à la
  //    rupture d'un côté, à partir de la rupture de l'autre — et elle est
  //    vérifiée par le témoin ci-dessous plutôt que supposée.
  final List<CourseCalibrable> ajustement = <CourseCalibrable>[
    for (final CourseCalibrable c in exploitables)
      if (avantRupture(c)) c,
  ];
  final List<CourseCalibrable> evaluation = <CourseCalibrable>[
    for (final CourseCalibrable c in exploitables)
      if (!avantRupture(c)) c,
  ];
  // TÉMOIN DE NON-CHEVAUCHEMENT : la somme des deux parts est l'effectif
  // total, et aucune course n'est des deux côtés. Sans ce témoin, une règle
  // d'inégalité stricte fausse pourrait faire fuiter des courses sans que
  // rien ne le signale.
  if (ajustement.length + evaluation.length != exploitables.length ||
      ajustement.isEmpty ||
      evaluation.isEmpty) {
    return ResultatRecalibration.refusee(
      MotifRefusRecalibration.decoupageImpossible,
      'partition incohérente : ${ajustement.length} + ${evaluation.length} '
          '≠ ${exploitables.length}',
    );
  }

  // ── ③ AJUSTEMENT, sur la période antérieure SEULE ────────────────────────
  final ParametresCalibration initiaux = kParametresInitiaux;

  // ── ★★ β : ESTIMÉ SUR LA GRANDEUR DÉCISIONNELLE ELLE-MÊME ────────────────
  //
  //  ARBITRAGE DU 18/12/2026 (option A, décision définitive) :
  //
  //      « Estimer directement le coefficient β sur la grandeur décisionnelle
  //        validée par Fable : sᵢ = Σ wⱼ · noteᵢⱼ, avec les 19 pondérations V6
  //        projetées, de somme égale à 1. »
  //
  //  ── LE DÉFAUT QUE CE BLOC FERME, MESURÉ ET NUMÉRIQUE ────────────────────
  //  L'ancienne version reconstituait `xᵢ = logit(pᵢ) = log(pᵢ/(1−pᵢ))` depuis
  //  les probabilités fournies, puis `ajusterBetaSoftmax` ajustait
  //  `softmax(β̂·x)`. Deux erreurs s'y cumulaient :
  //
  //    ① L'IDENTITÉ INVOQUÉE ÉTAIT FAUSSE. Pour une distribution Softmax,
  //       `log pᵢ = β₀·sᵢ + c` — c'est le LOG de la probabilité, pas le LOGIT
  //       `log(pᵢ/(1−pᵢ))`. Le logit n'est PAS affine en `sᵢ` : écrire
  //       `logit(pᵢ) = β₀·sᵢ + c` est un contresens, et le commentaire qui
  //       l'affirmait (« C'est EXACTEMENT l'inverse du Softmax ») était faux.
  //    ② MÊME AVEC LA BONNE TRANSFORMATION, β̂ AURAIT ÉTÉ RELATIF. Ajuster une
  //       température sur `β₀·sᵢ` rend `β̂ = β_vrai / β₀`, c'est-à-dire un
  //       FACTEUR CORRECTIF, et non la température absolue que
  //       `probabilitesDecisionnelles` applique directement à `s`.
  //
  //  ── CE QUI EST FAIT MAINTENANT ──────────────────────────────────────────
  //  `scoresBruts` porte `sᵢ = Σⱼ wⱼ·noteᵢⱼ` — la grandeur sur laquelle, et sur
  //  elle seule, β a un sens. `ajusterBetaSoftmax` est RÉUTILISÉ tel quel : sa
  //  vraisemblance est déjà `Σ_c [β·s_w − log Σⱼ exp(β·s_j)]`, donc le β rendu
  //  est un coefficient ABSOLU, applicable sans conversion.
  //
  //  Aucune conversion empirique, aucune seconde méthode d'estimation, aucune
  //  formule nouvelle : le seul changement est la GRANDEUR passée à
  //  l'estimateur, qui est désormais celle que Fable a validée.
  //
  //  ⚠️ REFUS, JAMAIS REPLI : si `scoresBruts` est vide, β n'est pas estimable
  //     et la recalibration est refusée avec `betaNonEstimable`. Retomber en
  //     silence sur l'ancienne échelle rouvrirait exactement le défaut fermé.
  final List<(List<double>, int)> coursesBeta = <(List<double>, int)>[];
  int coursesSansScores = 0;
  for (final CourseCalibrable c in ajustement) {
    if (c.scoresBruts.isEmpty) {
      coursesSansScores++;
      continue;
    }
    final List<String> cles = c.scoresBruts.keys.toList()..sort();
    final List<double> s = <double>[];
    int w = -1;
    for (int i = 0; i < cles.length; i++) {
      final double v = c.scoresBruts[cles[i]]!;
      //   Une note non finie n'est PAS remplacée : la course est écartée de
      //   l'estimation (comptée ci-dessus par `coursesSansScores` si elle
      //   n'apporte plus rien). On ne fabrique aucun score.
      if (!v.isFinite) continue;
      s.add(v);
      if (cles[i] == c.gagnant) w = s.length - 1;
    }
    if (s.length >= 2 && w >= 0) {
      coursesBeta.add((s, w));
    } else {
      coursesSansScores++;
    }
  }
  if (coursesBeta.isEmpty) {
    return ResultatRecalibration.refusee(
      MotifRefusRecalibration.betaNonEstimable,
      'aucune course ne porte de score brut V6 exploitable '
          '($coursesSansScores sur ${ajustement.length} sans scores) : '
          'β ne peut pas être estimé sur l\'échelle absolue',
    );
  }
  final double? beta = ajusterBetaSoftmax(coursesBeta);
  if (beta == null) {
    return const ResultatRecalibration.refusee(
      MotifRefusRecalibration.betaNonEstimable,
      'β non identifiable sur la période d\'ajustement',
    );
  }

  // ── ★★ G.70 — ANOMALIE 7 (D7-A) : γ EST RÉESTIMÉ, PLUS « LIVRÉ » ────────
  //
  //  ── LE DÉFAUT QUE CE BLOC FERME, ET IL ÉTAIT MESURÉ ────────────────────
  //  `ajusterGammaPmu()` (l. 558) existait depuis le §8.1 et n'avait AUCUN
  //  consommateur de production : `grep` rendait une seule occurrence hors
  //  définition, et c'était un test (`recalibration_dynamique_test.dart`
  //  R-4.5). Cette ligne écrivait `const double gamma = kGammaPmuInitial`
  //  avec le commentaire « les cotes ne sont pas portées par
  //  CourseCalibrable ». `MotifRefusRecalibration.gammaNonEstimable` existait
  //  dans l'enum et n'était JAMAIS employé.
  //  Or l'arbitrage D2 prescrit : « γ mesuré : 1,018 (X1), 1,075 (X0).
  //  Valeur initiale 1,018, RÉ-ESTIMÉE AVEC β. »
  //
  //  ── CE QUI EST FAIT, SANS FORMULE NOUVELLE ──────────────────────────────
  //  `cotes` porte désormais les cotes AUTHENTIQUES capturées à T₀
  //  (`cotes_t0` de l'instantané, multiplicateur BRUT du Simple Gagnant).
  //  `ajusterGammaPmu` est RÉUTILISÉ tel quel : il travaille sur
  //  `xᵢ = log(1/coteᵢ)` et sa vraisemblance est déjà
  //  `Σ_c [γ·x_w − log Σⱼ exp(γ·x_j)]`, la même famille exponentielle que β
  //  mais un paramètre DISTINCT — on ne les confond jamais.
  //
  //  ── REPLI DÉCLARÉ, JAMAIS SILENCIEUX (décision validée R-4.6) ────────────
  //  Une course sans cotes admissibles est ÉCARTÉE de l'estimation (aucune
  //  cote n'est inventée, aucune n'est remplacée). Si aucune course
  //  d'ajustement ne porte de cotes exploitables, `ajusterGammaPmu` n'est pas
  //  appelé et γ reste la valeur LIVRÉE `kGammaPmuInitial` (1,018) — c'est la
  //  décision R-4.6 déjà validée : « γ reste la valeur LIVRÉE tant que les
  //  cotes ne sont pas fournies (jamais présenté comme réestimé) ».
  //  Le repli est PUBLIÉ, donc jamais silencieux : `gammaReestime` (false) et
  //  `gammaCourses` (0) sont écrits dans l'objet de calibration persisté et
  //  relus tels quels. Aucun consommateur ne peut confondre une γ réestimée
  //  et une γ livrée.
  //  Pourquoi ce n'est pas le défaut que G.66 a fermé pour Platt : γ est une
  //  échelle de MARCHÉ, β une échelle de SCORE ; les deux paramètres sont
  //  disjoints. Refuser la recalibration faute de cotes tuerait la
  //  réestimation de β et de Platt sur un corpus qui ne porte aujourd'hui
  //  aucune cote, sans rien protéger.
  final List<(List<double>, int)> coursesGamma = <(List<double>, int)>[];
  for (final CourseCalibrable c in ajustement) {
    if (c.cotes.length < 2 || c.cotes.length != c.scoresBruts.length ||
        !c.cotes.keys.toSet().containsAll(c.scoresBruts.keys)) {
      continue;
    }
    //   Ordre STABLE et reproductible : mêmes clés triées que pour β. Le rang
    //   du gagnant est cherché dans CET ordre, jamais dans l'ordre d'une Map.
    final List<String> cles = c.cotes.keys.toList()..sort();
    final List<double> s = <double>[];
    int w = -1;
    bool admissible = true;
    for (int i = 0; i < cles.length; i++) {
      final double v = c.cotes[cles[i]]!;
      //   Une cote non finie ou ≤ 0 rend le logarithme indéterminé : la course
      //   entière est écartée. On ne « répare » pas une cote.
      if (!v.isFinite || v <= 0.0) {
        admissible = false;
        break;
      }
      s.add(v);
      if (cles[i] == c.gagnant) w = s.length - 1;
    }
    if (!admissible || s.length < 2 || w < 0) {
      continue;
    }
    coursesGamma.add((s, w));
  }

  // ── ⚠️ INDISPONIBILITÉ DES COTES : CE QUI EST DÉCIDÉ, ET CE QUI EST DIT ──
  //
  //  DÉCISION VALIDÉE (elle EST déjà écrite dans le projet, ce n'est pas une
  //  décision nouvelle) : `recalibration_dynamique_test.dart` R-4.6 —
  //  « γ reste la valeur LIVRÉE tant que les cotes ne sont pas fournies
  //  (jamais présenté comme réestimé) ». Autrement dit :
  //
  //    · quand les cotes manquent, γ NE CHANGE PAS : il reste `kGammaPmuInitial`
  //      (1,018, valeur de Fable, arbitrage D2 « valeur initiale 1,018 ») ;
  //    · ce repli n'est JAMAIS présenté comme une réestimation : l'objet
  //      publié porte `gammaReestime = false` et `gammaCourses = 0` ;
  //    · AUCUNE cote n'est inventée, AUCUNE n'est remplacée, AUCUNE course
  //      sans cotes admissibles n'entre dans l'estimation.
  //
  //  ⚠️ Pourquoi AILLEURS que par un refus ? Le refus `gammaNonEstimable`
  //     existe dans l'enum, et la tentation est d'y retourner dès qu'une cote
  //     manque. Ce serait faux pour une raison MESURABLE : γ et β ne vivent
  //     pas sur la même échelle. γ paramètre la référence PMU
  //     `qᵢ = (1/coteᵢ)^γ / Σⱼ (1/coteⱼ)^γ` — il ne dépend pas de β, et β̂ ne
  //     dépend pas de γ. Refuser toute la recalibration parce que les cotes
  //     manquent supprimerait la réestimation de β et des sept recalages
  //     Platt sur un corpus qui, aujourd'hui, n'en porte pas encore —
  //     c'est-à-dire partout. Le repli DÉCLARÉ conserve les deux moitiés
  //     valides et rend l'absence mesurable dans l'objet persisté.
  final double? gammaEstime =
      coursesGamma.isEmpty ? null : ajusterGammaPmu(coursesGamma);
  final bool gammaReestime = gammaEstime != null;
  final double gamma = gammaEstime ?? kGammaPmuInitial;

  // ── ★★ G.66 — ANOMALIE 3 : LES `H` SONT RECALCULÉES À β̂ AVANT PLATT ──────
  //
  //  ── LE DÉFAUT QUE CE BLOC FERME, ET IL ÉTAIT NUMÉRIQUE ────────────────
  //  Les sept `H` étaient calculées par `construireCorpusRecalibration` à la
  //  température LIVRÉE `kS82BetaFige` (0,0871) — c'est la seule température
  //  connue du constructeur, qui ne sait pas encore quel β̂ sortira de
  //  l'estimation. Les paramètres Platt étaient donc ajustés sur des `H(β₀)`,
  //  puis publiés dans le même objet que le β̂ ≠ β₀. Or la décision applique
  //  `appliquerRecalage(platt, H(β̂))` : les deux moitiés de la même chaîne ne
  //  parlaient pas de la même température, et rien ne le signalait.
  //
  //  ── CE QUI EST FAIT, DANS CET ORDRE ET SANS SAUT ──────────────────────
  //   ① la distribution de victoire est RECALCULÉE à β̂ (`probabilitesVictoireEchelle`
  //      sur `scoresBruts`, la même fonction, la même échelle absolue) ;
  //   ② les sept `H` sont recalculés par le recalculateur TYPÉ fourni par le
  //      service qui possède `probabilitesPourPari` — donc par la MÊME chaîne
  //      mathématique, y compris la correction G.65 (`GrandeurH`) ;
  //   ③ les `y` ne sont PAS retouchés : ils ne dépendent pas de β ;
  //   ④ `ajusterPlatt` est appelée sur ces NOUVELLES paires.
  //
  //  ⚠️ « Ne jamais utiliser les probabilités calculées avec β initial = 0,0871
  //     pour ajuster les paramètres Platt destinés à un β différent » : si le
  //     recalculateur n'est pas fourni, `recalibrer` n'invente pas de paires et
  //     n'importe aucun module interdit (R-13.1). Elle emploie celles fournies
  //     et PUBLIE `plattSurBetaPublie = false`. Le fait est mesurable.
  bool plattSurBetaPublie = false;
  //  L'effectif réglementaire doit être connu pour recalculer : sans lui, les
  //  places payées et les combinatoires de `probabilitesPourPari` changeraient
  //  de sens. On refuse plutôt que de deviner (motif explicite).
  final Map<CourseCalibrable, Map<String, PaireCalibration>>
      pairesRecalculees = <CourseCalibrable, Map<String, PaireCalibration>>{};
  if (recalculateurPaires != null) {
    int sansEffectif = 0;
    for (final CourseCalibrable c in ajustement) {
      if (c.paires.isEmpty) continue; // rien à recalculer : rien à publier
      if (c.nbPartants <= 0 || c.scoresBruts.isEmpty) {
        sansEffectif++;
        continue;
      }
      final Map<String, double> probsBeta = probabilitesVictoireEchelle(
        c.scoresBruts,
        beta: beta,
      );
      if (probsBeta.length < 2) {
        sansEffectif++;
        continue;
      }
      final Map<String, PaireCalibration>? recalculees = recalculateurPaires(
        probabilites: probsBeta,
        scores: c.scoresBruts,
        pairesEtablies: c.paires,
        nbPartants: c.nbPartants,
      );
      if (recalculees == null) {
        sansEffectif++;
        continue;
      }
      pairesRecalculees[c] = recalculees;
    }
    if (pairesRecalculees.isEmpty) {
      return ResultatRecalibration.refusee(
        MotifRefusRecalibration.pairesNonRecalculables,
        'aucune course d\'ajustement n\'a pu voir ses sept H recalculées à β : '
            '$sansEffectif course(s) sans effectif réglementaire ou sans scores '
            'exploitables, ${ajustement.length} dans la période d\'ajustement',
      );
    }
    // La garantie porte sur les couples servis. Les autres sont
    // identifiés par événement et bloqués à chaque point d'application.
    plattSurBetaPublie = true;
  }

  // Platt : un recalage par événement, chacun sur ses propres paires.
  //
  // ⚠️ DÈS QUE LE RECALCULATEUR EST FOURNI, on n'emploie QUE les paires
  //    recalculées : mélanger, pour un même événement, des `H(β̂)` et des
  //    `H(β₀)` donnerait un ajustement portant sur deux grandeurs différentes
  //    mêlées — exactement ce que « ne jamais associer silencieusement des
  //    paramètres Platt incompatibles avec le β retenu » interdit. Une course
  //    écartée du recalcul est donc écartée de l'ajustement Platt aussi.
  final Set<String> horsDomaine = <String>{};
  final Map<String, Platt> platt = <String, Platt>{};
  for (final String e in kEvenementsCalibres) {
    final List<PaireCalibration> paires = <PaireCalibration>[
      for (final CourseCalibrable c in ajustement)
        if (recalculateurPaires != null)
          ...<PaireCalibration>[
            if (pairesRecalculees[c]?.containsKey(e) ?? false)
              pairesRecalculees[c]![e]!,
          ]
        else if (c.paires.containsKey(e))
          c.paires[e]!,
    ];
    final Platt? ajuste = ajusterPlatt(paires);
    if (ajuste == null && beta != initiaux.beta) horsDomaine.add(e);
    platt[e] = ajuste ?? initiaux.platt[e]!;
  }
  final bool aucunPlattEstime = kEvenementsCalibres.every(
    (String e) => identical(platt[e], initiaux.platt[e]),
  );
  if (aucunPlattEstime) {
    return const ResultatRecalibration.refusee(
      MotifRefusRecalibration.plattNonEstimable,
      'aucun événement n\'a fourni de paires exploitables',
    );
  }

  final ParametresCalibration parametres = ParametresCalibration(
    beta: beta,
    gamma: gamma,
    platt: platt,
    plattNonApplicables: Set<String>.unmodifiable(horsDomaine),
  );
  if (!parametres.estCoherent ||
      (recalculateurPaires != null && !parametres.betaDecisionnelValide)) {
    return const ResultatRecalibration.refusee(
      MotifRefusRecalibration.betaNonEstimable,
      'paramètres estimés incohérents',
    );
  }

  // ── ④ ÉVALUATION INDÉPENDANTE, paramètres FIGÉS ─────────────────────────
  // Pour une seconde estimation, la référence est le modèle applicable
  // au début du cycle. Conserver les probabilités fournies au premier cycle.
  ObservationPremier? reference(CourseCalibrable c) {
    final double? b = betaReference;
    if (b == null) return c.observationPremier;
    if (!b.isFinite || b <= 0.0 || b >= 1.0 || c.scoresBruts.length < 2) {
      return null;
    }
    return c.observationPremierPour(
        probabilitesVictoireEchelle(c.scoresBruts, beta: b));
  }

  final List<ObservationPremier> obsEval =
      evaluation.map(reference).whereType<ObservationPremier>().toList();
  final EcartPremier? ecartApres = ecartPremier(obsEval);
  if (ecartApres == null) {
    return const ResultatRecalibration.refusee(
      MotifRefusRecalibration.evaluationImpossible,
      'aucune observation sur la période d\'évaluation',
    );
  }
  final List<ObservationPremier> obsAjust =
      ajustement.map(reference).whereType<ObservationPremier>().toList();
  final EcartPremier? ecartAvant = ecartPremier(obsAjust);

  // ── ★★ G.66 — LE MODÈLE CANDIDAT EST ÉVALUÉ SUR LA MÊME PÉRIODE ─────────
  //
  //  `ecartApres` ci-dessus mesure le modèle COURANT — c'est le déclencheur
  //  validé par Fable, et il n'est pas touché. Ici on mesure le CANDIDAT
  //  (Softmax à β̂ sur les scores figés) sur EXACTEMENT les mêmes courses
  //  postérieures à la rupture. Les deux écarts sont ainsi lisibles côte à côte
  //  sans confondre le déclenchement et l'évaluation.
  //
  //  ⚠️ On n'en déduit AUCUNE règle d'acceptation nouvelle : la seule règle
  //     reste le déclencheur validé. Cette mesure est un ÉCLAIRAGE.
  //
  //  ⚠️ La règle du « premier » est celle de `observationPremierPour` — la même
  //     que celle du modèle courant — pour que les deux écarts soient
  //     comparables. Aucune seconde règle de départage n'est écrite ici.
  final List<ObservationPremier> obsEvalCandidat = <ObservationPremier>[];
  for (final CourseCalibrable c in evaluation) {
    // Une comparaison exige le même champ et les mêmes courses. Empêcher
    // une apparente amélioration due aux seules exclusions du candidat.
    if (recalculateurPaires != null &&
        (c.scoresBruts.length != c.probabilites.length ||
         !c.scoresBruts.keys.toSet().containsAll(c.probabilites.keys))) {
      return const ResultatRecalibration.refusee(
        MotifRefusRecalibration.evaluationImpossible,
        'champ incomplet ou différent sur la période indépendante',
      );
    }
    if (c.scoresBruts.isEmpty) continue;
    final Map<String, double> probsCandidat = probabilitesVictoireEchelle(
      c.scoresBruts,
      beta: beta,
    );
    final ObservationPremier? obs = c.observationPremierPour(probsCandidat);
    if (obs != null) obsEvalCandidat.add(obs);
  }
  if (recalculateurPaires != null &&
      (obsEval.length != evaluation.length || obsEvalCandidat.length != evaluation.length)) {
    return const ResultatRecalibration.refusee(
      MotifRefusRecalibration.evaluationImpossible,
      'observations non appariées entre modèle servi et candidat',
    );
  }
  final EcartPremier? ecartApresCandidat =
      obsEvalCandidat.isEmpty ? null : ecartPremier(obsEvalCandidat);

  // ── ⑤ l'objet daté ───────────────────────────────────────────────────────
  return ResultatRecalibration.reussie(
    ObjetCalibrationDate(
      versionSchema: kVersionSchemaCalibration,
      origine: kOrigineCalibrationReestimee,
      dateMesure: maintenant ?? _dateLaPlusRecente(exploitables),
      empreintePonderations: empreintePonderationsDe(ponderations),
      parametres: parametres,
      ecartAvant: ecartAvant,
      ecartApres: ecartApres,
      eceAvant: null,
      eceApres: null,
      nbCoursesAjustement: ajustement.length,
      nbCoursesEvaluation: evaluation.length,
      dateRupture: rupture,
      plattSurBetaPublie: plattSurBetaPublie,
      ecartApresCandidat: ecartApresCandidat,
      gammaReestime: gammaReestime,
      gammaCourses: coursesGamma.length,
    ),
  );
}

/// La date la plus récente des courses fournies. Sert de date de mesure quand
/// l'appelant n'en fournit pas — on n'appelle JAMAIS `DateTime.now()` ici : la
/// fonction reste pure et deux exécutions rendent le même objet.
DateTime _dateLaPlusRecente(List<CourseCalibrable> courses) {
  DateTime d = courses.first.date;
  for (final CourseCalibrable c in courses) {
    if (c.date.isAfter(d)) d = c.date;
  }
  return d;
}

// ═══════════════════════════════════════════════════════════════════════════
//  7. L'OBJET INITIAL — LA CALIBRATION LIVRÉE, DATÉE ET COHÉRENTE
// ═══════════════════════════════════════════════════════════════════════════
//
//  Le §8.4 exige un « objet de calibration daté et cohérent ». L'objet
//  initial existe donc AUSSI, avec sa propre date — celle de la livraison des
//  paramètres de Fable (16/12/2026, §8.2). Il porte le drapeau d'origine
//  `initiale_fable`, si bien qu'on peut TOUJOURS dire si les paramètres
//  servis sont ceux livrés ou ceux d'une recalibration.

/// Date de livraison des paramètres initiaux — celle du protocole §8.2.
final DateTime kDateCalibrationInitiale = DateTime.utc(2026, 12, 16);

/// L'objet de calibration INITIAL : β 0,0871, γ 1,018, les sept recalages.
///
/// ⚠️ C'est LUI que l'application sert au démarrage. La recalibration
///    dynamique ne le remplace pas : elle produit un objet DISTINCT et daté,
///    que le magasin persiste à côté, jamais à la place, tant que le
///    déclencheur n'est pas armé.
ObjetCalibrationDate objetCalibrationInitial({
  required Map<String, double> ponderations,
}) =>
    ObjetCalibrationDate(
      versionSchema: kVersionSchemaCalibration,
      origine: kOrigineCalibrationInitiale,
      dateMesure: kDateCalibrationInitiale,
      empreintePonderations: empreintePonderationsDe(ponderations),
      parametres: kParametresInitiaux,
      ecartAvant: null,
      ecartApres: null,
      eceAvant: null,
      eceApres: null,
      nbCoursesAjustement: 0,
      nbCoursesEvaluation: 0,
      dateRupture: null,
      // ⚠️ `true` : les sept recalages de Fable (§8.2 / D3) ont été ajustés à
      //    β = 0,0871, qui EST le β publié par cet objet. Aucun écart de
      //    température n'existe pour la calibration livrée.
      plattSurBetaPublie: true,
    );

/// Applique des [ParametresCalibration] à des scores BRUTS pondérés :
/// `pᵢ = exp(β·sᵢ) / Σⱼ exp(β·sⱼ)`.
///
/// ⚠️ ÉCHELLE : `s` doit être le score BRUT pondéré `Σₖ wₖ · noteᵢₖ`. Le
///    paramètre β veille à ce que le Score V6 `θ·(note/10)` ne soit jamais
///    passé ici par mégarde : ce n'est pas la même échelle, et appliquer ce β
///    à ce score-là donnerait des probabilités fausses.
///
/// RÉUTILISE `probabilitesVictoireEchelle` : on ne réécrit pas le Softmax.
Map<String, double> probabilitesVictoireCalibrees(
  Map<String, double> scoresBruts,
  ParametresCalibration parametres,
) =>
    probabilitesVictoireEchelle(scoresBruts, beta: parametres.beta);

/// Probabilités de la référence PMU : `qᵢ = (1/coteᵢ)^γ / Σⱼ (1/coteⱼ)^γ`.
///
/// Les cotes INADMISSIBLES (non finies, ≤ 0) sont ÉCARTÉES du calcul et la
/// course rend une table VIDE dès qu'il en manque une : on ne complète jamais
/// une cote manquante, la consigne l'interdit explicitement.
///
/// Rend une table vide si [cotes] est vide ou contient une cote inadmissible.
Map<String, double> probabilitesReferencePmu(
  Map<String, double> cotes,
  ParametresCalibration parametres,
) {
  if (cotes.isEmpty) return <String, double>{};
  if (cotes.values.any((double c) => !c.isFinite || c <= 0.0)) {
    return <String, double>{};
  }
  final double gamma = parametres.gamma;
  double somme = 0.0;
  final Map<String, double> brut = <String, double>{};
  cotes.forEach((String k, double c) {
    final double v = math.pow(1.0 / c, gamma).toDouble();
    brut[k] = v;
    somme += v;
  });
  if (somme <= 0.0 || !somme.isFinite) return <String, double>{};
  return <String, double>{
    for (final MapEntry<String, double> e in brut.entries) e.key: e.value / somme,
  };
}


/// Comparaison du gagnant réalisé, sur les mêmes courses et journées.
/// Les H et les recalages par pari ne sont jamais interprétés comme une
/// distribution de victoire. La précision des mises fait l'objet d'un bilan distinct.
class ComparaisonHorsAjustement {
  const ComparaisonHorsAjustement(
      this.courses, this.jours, this.gainLog, this.erreurParJour);
  final int courses;
  final int jours;
  final double gainLog;
  final double erreurParJour;

  bool get favorable => jours >= 2 && gainLog.isFinite &&
      erreurParJour.isFinite && gainLog > 2 * erreurParJour;
}

ComparaisonHorsAjustement? comparerDistributionsDatees({
  required List<CourseCalibrable> courses,
  required DateTime rupture,
  required double betaServi,
  required double betaCandidat,
  required int effectifAttendu,
}) {
  if (![betaServi, betaCandidat].every((v) => v.isFinite && v > 0 && v < 1)) {
    return null;
  }
  final parJour = <int, (int, double)>{};
  double total = 0.0;
  int n = 0;
  final frontiere = rupture.year * 10000 + rupture.month * 100 + rupture.day;
  for (final c in courses) {
    if (!c.estExploitable) continue;
    final j = c.date.year * 10000 + c.date.month * 100 + c.date.day;
    if (j < frontiere) continue;
    if (c.scoresBruts.length != c.probabilites.length ||
        !c.scoresBruts.keys.toSet().containsAll(c.probabilites.keys) ||
        c.scoresBruts.values.any((v) => !v.isFinite)) {
      return null;
    }
    final a = probabilitesVictoireEchelle(c.scoresBruts, beta: betaServi)[c.gagnant];
    final b = probabilitesVictoireEchelle(c.scoresBruts, beta: betaCandidat)[c.gagnant];
    if (a == null || b == null || !a.isFinite || !b.isFinite ||
        a <= 0 || b <= 0 || a > 1 || b > 1) {
      return null;
    }
    final gain = math.log(b) - math.log(a);
    final precedent = parJour[j] ?? (0, 0.0);
    parJour[j] = (precedent.$1 + 1, precedent.$2 + gain);
    total += gain;
    n++;
  }
  final jours = parJour.length;
  if (n != effectifAttendu || n == 0 || jours < 2) return null;
  final moyenne = total / n;
  double somme = 0.0;
  for (final jour in parJour.values) {
    final residu = jour.$2 - jour.$1 * moyenne;
    somme += residu * residu;
  }
  return ComparaisonHorsAjustement(n, jours, moyenne,
      math.sqrt(somme * jours / (jours - 1)) / n);
}
