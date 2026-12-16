// ═══════════════════════════════════════════════════════════════════════════
//  §6 — SOFTMAX RECALÉ ET HARVILLE RECALÉ
//
//  Module PUR, sans état, sans horloge, sans écriture. Appelé par aucun
//  moteur, aucun écran, aucun seuil : aucun pronostic, aucun poids, aucune
//  décision n'est modifié. Les 19 critères, les seuils appris, la formule S
//  (β = 1, λ = 0) et les 18 coefficients externes désactivés sont intacts.
//
//  ── LES MESURES QUI FONDENT CE MODULE ─────────────────────────────────────
//
//  Script : `outils/73_s6_recalibration.py`, journal
//  `/home/user/logs_validation/s6_recal.log`. Corpus : 2 534 courses,
//  30 378 partants, `/home/user/recherche_math/corpus/extraits/jeu.json`.
//  Frontière apprentissage / épreuve : jour 48 (jamais déplacée, §17.4).
//
//    apprentissage (jour < 48) : 1 687 courses · 20 066 partants
//    épreuve      (jour ≥ 48) : 847 courses · 10 312 partants
//
//  ── 1. β DU SOFTMAX — LA VALEUR DOCUMENTÉE EST RÉFUTÉE PAR LA MESURE ─────
//
//  `kBetaSoftmaxRecherche20261213 = 0,0620` figure dans
//  `variantes_mathematiques.dart` et dans le §19 de la recherche. Mesuré :
//
//      β = 0,0620 → log-loss APPRENTISSAGE 2,557878 · ÉPREUVE 2,704876
//      β* = 0,025733 (ajusté sur l'apprentissage seul)
//                 → log-loss APPRENTISSAGE 2,253811 · ÉPREUVE 2,328298
//
//  Écart d'épreuve : 2,704876 − 2,328298 = **0,3766 par course**, en faveur
//  de β*. Le β documenté est donc ~2,4× trop grand. Il était estimé sur
//  1 687 courses (01/10 → 17/11/2026) — le même effectif d'apprentissage —
//  mais rien dans le corpus ne le reproduit : l'estimation retenue ici est
//  celle que le corpus ACTUEL donne, et l'ancienne valeur n'est donc pas
//  réaffirmée.
//
//  ★ ATTENTION — CE MODULE NE REMPLACE PAS `kBetaSoftmaxRecherche20261213`.
//    La constante documentée est laissée intacte (elle est citée par la
//    recherche et testée par VM-01 à VM-18). `kBetaMesure20261216` est une
//    SECONDE constante, datée, issue de cette mesure-ci. Le choix entre les
//    deux est un arbitrage, pas une conséquence de ce fichier.
//
//  ── 2. HARVILLE — JUSTE EN MOYENNE, FAUX EN FORME ───────────────────────
//
//  Harville exact à K places (K = 3 si ≥ 8 partants, sinon K = 2) :
//
//      prévu 0,2422 · observé 0,2423 · écart −0,0001 sur 30 378 partants
//
//  La moyenne est donc EXACTE. Mais la forme est fausse dans les deux sens :
//
//      [0,1 ; 0,2)  prévu 0,1490  observé 0,1602  écart −0,0113  (sous-estime)
//      [0,5 ; 0,6)  prévu 0,5433  observé 0,4814  écart +0,0619  (surestime)
//      [0,7 ; 0,8)  prévu 0,7388  observé 0,6259  écart +0,1129  (surestime)
//
//  Le biais documenté « trop optimiste pour les favoris » est donc CONFIRMÉ,
//  mais il est accompagné d'une sous-estimation symétrique des outsiders :
//  les probabilités sont trop ÉTALÉES. C'est une sur-confiance, pas un biais
//  de niveau.
//
//  ── 3. LA CORRECTION : UN LOGIT AFFINE (PLATT) ───────────────────────────
//
//      P_recalé = σ( a · logit(P) + b )
//
//  ajusted par Newton sur l'APPRENTISSAGE seul : a = 0,829657, b = −0,175974.
//  a < 1 CONTRACTE l'éventail — exactement ce qu'exige une sur-confiance.
//
//  ★ NE PAS DIRE « vers 0,5 » : MESURÉ, le point fixe de σ(a·logit(p)+b) est
//    p* ≈ 0,26, pas 0,5 — le biais n'est pas symétrique. La correction ABAISSE
//    les probabilités au-dessus de p* et NE RELÈVE que celles en dessous.
//    Ma première garde de test affirmait le contraire et a échoué : 0,26446
//    au lieu de « > 0,26487 ». C'est la mesure qui a tranché.
//
//      ECE (10 tranches) AVANT : apprentissage 0,0181 · épreuve 0,0242
//      ECE (10 tranches) APRÈS : apprentissage 0,0058 · épreuve 0,0134
//
//  L'amélioration est mesurée HORS ÉCHANTILLON (a et b n'ont jamais vu
//  l'épreuve). Les tranches d'épreuve recalibrées tiennent dans ±0,015
//  jusqu'à 0,4, et le résidu +0,061 en [0,4 ; 0,5) reste le point faible.
//
//  ── CE QUE CE MODULE NE FAIT PAS ──────────────────────────────────────────
//
//  Il ne branche rien. `probabilitesVictoire` et `probabilitesPaiementPlace` de
//  `variantes_mathematiques.dart` restent inchangées et toujours non appelées
//  par la production. Aucun seuil n'est réexprimé (c'est §7, et c'est un
//  arbitrage ARB-A11 non rendu).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:math' as math;

/// β du Softmax **mesuré** le 16/12/2026 sur 1 687 courses d'apprentissage
/// (jour < 48), par recherche ternaire sur le log-loss par course.
///
/// Constante DATÉE : à réestimer si les poids, les critères ou le corpus
/// changent. Elle ne remplace pas `kBetaSoftmaxRecherche20261213` (0,0620),
/// laissée intacte : le choix entre les deux est un arbitrage.
const double kBetaMesure20261216 = 0.025733;

/// Coefficient de pente du logit affiné (Platt), ajusté par Newton sur
/// l'apprentissage. **a < 1** : contraction vers 0,5 = correction de
/// sur-confiance.
const double kPlattA20261216 = 0.829657;

/// Ordonnée du logit affiné (Platt), ajustée sur l'apprentissage.
const double kPlattB20261216 = -0.175974;

/// Log-loss d'épreuve mesuré pour [kBetaMesure20261216] (par course).
const double kLogLossEpreuveBetaMesure = 2.328298;

/// Log-loss d'épreuve mesuré pour `kBetaSoftmaxRecherche20261213` = 0,0620.
/// L'écart avec la valeur ci-dessus est la preuve chiffrée de la réfutation.
const double kLogLossEpreuveBetaDocumente = 2.704876;

/// ECE d'épreuve avant recalibration.
const double kEceEpreuveAvant = 0.0242;

/// ECE d'épreuve après recalibration (hors échantillon).
const double kEceEpreuveApres = 0.0134;

/// Logit d'une probabilité, borné pour rester fini.
double logitProba(double p) {
  final double q = p.clamp(1e-12, 1.0 - 1e-12);
  return math.log(q / (1.0 - q));
}

/// Sigmoïde, numériquement stable sur toute la droite réelle.
double sigmoide(double x) {
  if (x >= 0.0) return 1.0 / (1.0 + math.exp(-x));
  final double e = math.exp(x);
  return e / (1.0 + e);
}

/// Recalibration de Platt : `σ(a·logit(p) + b)`.
///
/// Rend une probabilité dans ]0 ; 1[. Avec a < 1 l'éventail est CONTRACTÉ
/// vers le point fixe p* ≈ 0,26 (mesuré), qui n'est pas 0,5 : les probabilités
/// au-dessus de p* sont abaissées, celles en dessous relevées. Aucune valeur
/// n'est inventée hors de ]0 ; 1[ : les bornes sont garanties par la sigmoïde.
double reclibrerPlatt(
  double p, {
  double a = kPlattA20261216,
  double b = kPlattB20261216,
}) =>
    sigmoide(a * logitProba(p) + b);

/// Applique [reclibrerPlatt] à une table de probabilités par cheval.
Map<String, double> reclibrerTable(Map<String, double> p) => <String, double>{
      for (final MapEntry<String, double> e in p.entries)
        e.key: reclibrerPlatt(e.value),
    };

/// Softmax à β mesuré : `exp(β·C) / Σ exp(β·C)`.
///
/// Soustrait le maximum avant l'exponentielle : aucune saturation pour les
/// grands écarts de score, aucune somme nulle, rend une table vide si
/// l'entrée est vide.
Map<String, double> probabilitesVictoireBetaMesure(
  Map<String, double> scoresBruts,
) {
  if (scoresBruts.isEmpty) return <String, double>{};
  final double m = scoresBruts.values.reduce(math.max);
  double somme = 0.0;
  final Map<String, double> e = <String, double>{};
  scoresBruts.forEach((String k, double v) {
    final double x = math.exp(kBetaMesure20261216 * (v - m));
    e[k] = x;
    somme += x;
  });
  return <String, double>{
    for (final MapEntry<String, double> en in e.entries)
      en.key: somme > 0.0 ? en.value / somme : 1.0 / e.length,
  };
}

/// Probabilité de paiement (dans les [nbPlaces] premiers) par Harville **exact
/// à K places**, puis recalibrée par Platt.
///
/// Harville exact : somme sur les places 1 à K des probabilités d'ordre,
/// chaque dénominateur étant la masse encore disponible. Le cas `p[j] >= 1`
/// est écarté (une place déjà certaine ne libère aucune masse pour la suite).
///
/// Sans recalibration, la moyenne est juste (0,2422 prévu / 0,2423 observé)
/// mais la forme est fausse : +0,113 de surestimation en [0,7 ; 0,8). La
/// recalibration de Platt, ajustée hors échantillon, ramène l'ECE d'épreuve
/// de 0,0242 à 0,0134.
List<double> probabilitesPaiementHarvilleRecale(
  List<double> p,
  int nbPlaces, {
  bool recalibrer = true,
}) {
  final int n = p.length;
  final List<double> out = List<double>.filled(n, 0.0);
  if (n == 0 || nbPlaces < 1) return out;
  final int K = nbPlaces > 3 ? 3 : nbPlaces; // au-delà de 3 : non mesuré
  for (int i = 0; i < n; i++) {
    double v = 0.0;
    // ── place 1 ──
    v += p[i];
    // ── place 2 : un prédécesseur j ──
    if (K >= 2) {
      for (int j = 0; j < n; j++) {
        if (j == i) continue;
        final double reste = 1.0 - p[j];
        if (p[j] >= 1.0 || reste <= 0.0) continue;
        v += p[j] * (p[i] / reste);
      }
    }
    // ── place 3 : deux prédécesseurs j, l (j ≠ l) ──
    if (K >= 3) {
      for (int j = 0; j < n; j++) {
        if (j == i) continue;
        for (int l = 0; l < n; l++) {
          if (l == i || l == j) continue;
          final double r1 = 1.0 - p[j];
          if (p[j] >= 1.0 || r1 <= 0.0) continue;
          final double r2 = r1 - p[l];
          if (r2 <= 0.0) continue;
          v += p[j] * (p[l] / r1) * (p[i] / r2);
        }
      }
    }
    final double borne = v.clamp(0.0, 1.0);
    out[i] = recalibrer ? reclibrerPlatt(borne) : borne;
  }
  return out;
}

/// ECE (Expected Calibration Error) à [nbTranches] tranches égales.
///
/// Σ (n_t / N) · |prévu_t − observé_t|. C'est la grandeur qui a servi à
/// mesurer 0,0242 → 0,0134.
double ece(List<(double, int)> paires, {int nbTranches = 10}) {
  if (paires.isEmpty) return 0.0;
  final List<double> somme = List<double>.filled(nbTranches, 0.0);
  final List<int> obs = List<int>.filled(nbTranches, 0);
  final List<int> cnt = List<int>.filled(nbTranches, 0);
  for (final (double p, int y) in paires) {
    int k = (p * nbTranches).floor();
    if (k < 0) k = 0;
    if (k >= nbTranches) k = nbTranches - 1;
    somme[k] += p;
    obs[k] += y;
    cnt[k] += 1;
  }
  double e = 0.0;
  final int N = paires.length;
  for (int k = 0; k < nbTranches; k++) {
    if (cnt[k] == 0) continue;
    e += cnt[k] / N * ((somme[k] / cnt[k]) - (obs[k] / cnt[k])).abs();
  }
  return e;
}
