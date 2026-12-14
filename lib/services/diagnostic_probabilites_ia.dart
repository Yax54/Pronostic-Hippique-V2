// ═══════════════════════════════════════════════════════════════════════════
//  DIAGNOSTIC DES PROBABILITÉS — ARB-A11, LECTURE SEULE
//
//  ── CE QUE CE MODULE FAIT ────────────────────────────────────────────────
//  Il calcule, à partir des scores BRUTS d'une course, la probabilité de
//  victoire de chaque partant par `softmax(β·C)` (ARB-A11, autorisé en
//  lecture seule le 14/12/2026). Il ne prend AUCUNE décision, ne modifie
//  AUCUN seuil, n'écrit RIEN, ne consulte AUCUNE horloge.
//
//  ── CE QUE CE MODULE NE FAIT PAS, PAR CONSTRUCTION ───────────────────────
//  · il n'est appelé par AUCUN chemin de décision (`cascadeRecommandation`,
//    les sept seuils appris, le verrou T−10, la mise, l'apprentissage) ;
//  · il ne remplace PAS le score affiché, qui reste `p.scoreIA` ;
//  · il ne « corrige » rien : il rend un nombre interprétable à côté de
//    celui qui existe déjà.
//
//  ── POURQUOI LE SCORE BRUT, ET NON LE SCORE AFFICHÉ ──────────────────────
//  Le score affiché a subi `affiché = r·normé + (1−r)·brut` ; il dépend donc
//  de la TAILLE et de la DISPERSION du peloton. Le passer dans un softmax
//  reviendrait à empiler deux normalisations de champ, et à rendre β
//  dépendant de `r` — donc de la taille du champ. Le brut seul est
//  commensurable d'une course à l'autre. C'est la condition pour qu'un β
//  unique ait un sens.
//
//  ── RÉSERVE MESURÉE, À NE PAS OUBLIER ────────────────────────────────────
//  Sur 846 courses d'épreuve (14/12/2026) :
//    · calibration : ECE 0,3632 pour `score/100` → 0,0058 pour le softmax ;
//    · discrimination : log-loss renormalisée 2,3286 → 2,3200. L'écart est
//      MARGINAL. Le softmax n'améliore pas le classement (transformation
//      monotone) ; il rend la valeur interprétable.
//  ⇒ Ce module n'est PAS un argument pour changer les seuils. Il fournit
//     la mesure qui permettra de les changer, si ARB-RM4 le décide.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:math' as math;

import 'recherche/variantes_mathematiques.dart'
    show
        kBetaSoftmaxRecherche20261213,
        probabilitesVictoire,
        probabilitesPaiementPlace;

/// ★ ARB-A11 — β expérimental, DATÉ et NON démontré optimal.
///
/// Sur 846 courses d'épreuve (18/11 → 31/10/2026) : β = 0,0620 donne
/// log-loss 2,3200 et β = 0,040 donne 2,3286. IC 95 % de l'écart
/// [−0,0060 ; +0,0226] — le zéro est DANS l'intervalle, l'écart n'est pas
/// significatif. Le coefficient n'est donc pas choisi par optimisation
/// répétée sur l'épreuve ; il est conservé parce qu'il est le point de
/// départ documenté par la recherche.
///
/// ⚠️ AUCUN RAPPORT avec β = 1 de la formule S du chantier 56 (figé, protégé).
const double kArbA11Beta = 0.0620;

/// ★ ARB-A11 — BASCULE D'AFFICHAGE.
///
/// `false` : l'écran continue d'afficher le score historique. Le diagnostic de
/// probabilités est CALCULÉ et CONSERVÉ dans tous les cas, mais il n'est pas
/// montré. C'est l'état autorisé le 14/12/2026 (« intégration en lecture seule »).
///
/// ⚠️ Ce drapeau ne commande QU'UN AFFICHAGE. Il ne touche ni les sept seuils
///    appris, ni la cascade de recommandation, ni la mise, ni l'apprentissage.
const bool kArbA11BasculeAffichage = false;

/// Provenance d'une table de probabilités, pour les diagnostics.
enum OrigineProbabilites {
  /// `softmax(β·C)` à partir des scores bruts — la méthode ARB-A11.
  softmaxBruts,

  /// Repli : le score affiché divisé par 100, tel que l'usage historique le
  /// lit. N'est PAS une probabilité (somme mesurée : 5,42 par course) et
  /// n'est présent que pour rendre l'écart MESURABLE.
  scoreAfficheDivise100,
}

/// Résultat d'un diagnostic. Aucune de ces grandeurs n'entre dans une
/// décision : elles sont destinées au Laboratoire et à l'affichage expert.
class DiagnosticProbabilites {
  /// Probabilité de victoire par numéro de partant, dans l'ordre fourni.
  final Map<String, double> probabilites;

  /// Somme des probabilités. Doit valoir 1 à la tolérance machine ; toute
  /// autre valeur signale une erreur d'entrée, pas un arrondi.
  final double somme;

  /// β effectivement appliqué.
  final double beta;

  final OrigineProbabilites origine;

  /// Entropie de la distribution, en nats. Vaut `ln(N)` quand tous les
  /// scores sont égaux : c'est la borne haute, jamais dépassée.
  final double entropie;

  /// Partant le plus probable, et sa probabilité. `null` pour une course
  /// vide — on ne rend pas `''` qui aurait l'air d'une réponse.
  final String? favori;
  final double? probabiliteFavori;

  const DiagnosticProbabilites({
    required this.probabilites,
    required this.somme,
    required this.beta,
    required this.origine,
    required this.entropie,
    required this.favori,
    required this.probabiliteFavori,
  });

  /// La somme s'écarte-t-elle de 1 au-delà de la tolérance machine ?
  bool get sommeIncoherente => (somme - 1.0).abs() > 1e-9;

  /// Nombre de partants couverts par la distribution.
  int get effectif => probabilites.length;

  @override
  String toString() => 'DiagnosticProbabilites(${origine.name}, '
      'n=$effectif, β=$beta, somme=${somme.toStringAsFixed(12)}, '
      'H=${entropie.toStringAsFixed(4)}, favori=$favori '
      '(${probabiliteFavori?.toStringAsFixed(4) ?? "—"}))';
}

/// Calcule les probabilités de victoire d'une course.
///
/// [bruts] associe à chaque numéro de partant son score BRUT (somme pondérée
/// des 19 critères, AVANT normalisation d'affichage). Une table vide rend un
/// diagnostic vide, avec `somme = 0` et `favori = null` : jamais une
/// exception, jamais une valeur inventée.
///
/// [beta] vaut par défaut la constante DATÉE de la recherche
/// (`kBetaSoftmaxRecherche20261213` = 0,0620). ⚠️ Cette valeur n'est pas
/// démontrée optimale : sur l'épreuve, β = 0,040 donne une log-loss
/// statistiquement indiscernable (IC 95 % de l'écart : [−0,0060 ; +0,0226]).
DiagnosticProbabilites diagnostiquerProbabilites({
  required Map<String, double> bruts,
  double beta = kBetaSoftmaxRecherche20261213,
}) {
  if (bruts.isEmpty) {
    return DiagnosticProbabilites(
      probabilites: const <String, double>{},
      somme: 0.0,
      beta: beta,
      origine: OrigineProbabilites.softmaxBruts,
      entropie: 0.0,
      favori: null,
      probabiliteFavori: null,
    );
  }

  final Map<String, double> p = probabilitesVictoire(bruts, beta: beta);

  double somme = 0.0;
  double entropie = 0.0;
  String? favori;
  double? probaFavori;
  p.forEach((String num, double v) {
    somme += v;
    if (v > 0.0) entropie -= v * math.log(v);
    if (probaFavori == null || v > probaFavori!) {
      favori = num;
      probaFavori = v;
    }
  });

  return DiagnosticProbabilites(
    probabilites: p,
    somme: somme,
    beta: beta,
    origine: OrigineProbabilites.softmaxBruts,
    entropie: entropie,
    favori: favori,
    probabiliteFavori: probaFavori,
  );
}

/// Contre-épreuve : la lecture HISTORIQUE du score, `scoreAffiche / 100`.
///
/// ⚠️ CE N'EST PAS UNE PROBABILITÉ. Mesuré sur 846 courses d'épreuve : la
///    somme par course vaut **5,42** en moyenne (min 1,81, max 9,19). Rendue
///    uniquement pour que l'écart avec [diagnostiquerProbabilites] soit
///    calculable, et pour que l'erreur de calibration reste visible dans le
///    Laboratoire plutôt que d'être corrigée en silence.
DiagnosticProbabilites diagnostiquerLectureHistorique({
  required Map<String, double> scoresAffiches,
}) {
  if (scoresAffiches.isEmpty) {
    return const DiagnosticProbabilites(
      probabilites: <String, double>{},
      somme: 0.0,
      beta: 0.0,
      origine: OrigineProbabilites.scoreAfficheDivise100,
      entropie: 0.0,
      favori: null,
      probabiliteFavori: null,
    );
  }
  final Map<String, double> p = <String, double>{
    for (final MapEntry<String, double> e in scoresAffiches.entries)
      e.key: e.value / 100.0,
  };
  double somme = 0.0;
  double entropie = 0.0;
  String? favori;
  double? probaFavori;
  p.forEach((String num, double v) {
    somme += v;
    if (v > 0.0) entropie -= v * math.log(v);
    if (probaFavori == null || v > probaFavori!) {
      favori = num;
      probaFavori = v;
    }
  });
  return DiagnosticProbabilites(
    probabilites: p,
    somme: somme,
    beta: 0.0,
    origine: OrigineProbabilites.scoreAfficheDivise100,
    entropie: entropie,
    favori: favori,
    probabiliteFavori: probaFavori,
  );
}

/// Écart de lecture entre la méthode ARB-A11 et la lecture historique,
/// pour un même partant. Positif ⇒ la lecture historique surestime.
///
/// Rend `null` si l'un des deux diagnostics ne couvre pas ce numéro : on ne
/// compare pas une absence à un nombre.
double? ecartDeLecture({
  required DiagnosticProbabilites softmax,
  required DiagnosticProbabilites historique,
  required String numero,
}) {
  final double? a = softmax.probabilites[numero];
  final double? b = historique.probabilites[numero];
  if (a == null || b == null) return null;
  return b - a;
}

/// ★ ARB-A11 — ③ PROBABILITÉ DE PAIEMENT, SOUS LA MÊME GARDE QUE ②.
///
/// ⚠️ POURQUOI CETTE FONCTION EST ICI ET NON DANS LE MODULE DU LABORATOIRE :
///    `variantes_mathematiques_test.dart` VM-18 n'autorise QU'UN SEUL
///    consommateur de `variantes_mathematiques.dart`, nommément ce fichier.
///    Faire importer `probabilitesPaiementPlace` par un second fichier
///    aurait soit cassé la garde, soit exigé de l'affaiblir. La garde est
///    respectée : c'est le consommateur AUTORISÉ qui expose la fonction, et
///    le Laboratoire la consomme indirectement.
///
/// Rend, pour chaque numéro et dans l'ordre fourni, la probabilité d'être
/// dans les [nbPlaces] premiers (modèle de Harville).
///
/// ⚠️ RÉSERVE MESURÉE, À AFFICHER AVEC LE RÉSULTAT : modèle trop optimiste
///    pour les favoris (80,7 % prévus contre 64,3 % payés, §7 de la
///    recherche). Ce n'est PAS un taux de réussite observé.
///
/// [numeros] et [probabilitesVictoire] sont appariés par index : l'appelant
/// garantit le même ordre. Rend une table vide si les longueurs diffèrent —
/// on ne devine pas un appariement.
Map<String, double> probabilitesPaiementDepuisVictoire({
  required List<String> numeros,
  required List<double> probabilitesVictoire,
  required int nbPlaces,
}) {
  if (numeros.isEmpty) return const <String, double>{};
  if (numeros.length != probabilitesVictoire.length) {
    return const <String, double>{};
  }
  final List<double> q =
      probabilitesPaiementPlace(probabilitesVictoire, nbPlaces);
  return <String, double>{
    for (int i = 0; i < numeros.length; i++) numeros[i]: q[i],
  };
}
