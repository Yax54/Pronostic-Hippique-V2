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
//  ── 1. β DU SOFTMAX — TROIS ÉCHELLES, UN SEUL DÉSACCORD APPARENT ─────────
//
//  ★★ ANNULATION DE MA CONCLUSION PRÉCÉDENTE ★★
//  J'avais écrit ici que « la valeur documentée est réfutée par la mesure ».
//  C'EST FAUX et je l'annule. Le désaccord 0,0871 / 0,086796 / 0,025733 n'est
//  pas une contradiction : c'est un CHANGEMENT D'ÉCHELLE du score, pas un
//  changement de modèle. Le β du Softmax est l'INVERSE de l'échelle du score
//  (β' = β · σ_brut / σ_candidat). Mesure du 16/12/2026 sur le corpus corrigé,
//  frontière jour 48 inchangée :
//
//    A. SCORE BRUT   C = Σ poidsᵢ · critèreᵢ
//       β* = 0,061981  ≈ 0,0620 documenté  →  la constante était JUSTE
//       log-loss épreuve à β = 0,0620 (sa propre échelle) : 2,319432
//    B. SCORE AFFICHÉ  scoreIA = r·normé + (1−r)·brut
//       β* = 0,025733  →  ma mesure d'hier ; CORRECTE SUR SON ÉCHELLE
//       log-loss épreuve à β* : 2,328298
//    C. SCORE V6   θ·(note/10)
//       β* = 1,000002  →  une IDENTITÉ, pas une estimation : le score V6 est
//       DÉJÀ un logit. Y appliquer un Softmax à β = 1 est la formule exacte du
//       modèle conditionnel de V6. Ce β n'est PAS un β de calibration.
//
//  Mesure de contrôle : `scoreIA` ≠ somme pondérée.
//      cours témoin : scoreIA = 88,03763964888243
//                     Σ poidsᵢ·critèreᵢ = 70,09409912220606
//  Donc l'écart 0,061981 → 0,025733 est ENTIÈREMENT attribuable à la
//  transformation d'affichage, et à rien d'autre.
//
//  Contre-épreuve d'attribution (dispersion intra-course qui, à β* fixé,
//  reproduit le log-loss cible) :
//      cible pour β = 0,086796 ............ 6,4155
//      dispersion mesurée, score brut ..... 8,9841
//      dispersion mesurée, score affiché .. 22,7987
//      dispersion mesurée, uniforme ....... 5,5739
//      dispersion mesurée, sans cotes ..... 8,3570
//
//  ★★ PREMIÈRE ANNULATION : « REPRODUIT PAR AUCUNE CONFIGURATION » EST FAUX ★★
//  J'avais écrit que 0,0871 était « HORS D'ATTEINTE » de ce moteur-ci. C'EST
//  FAUX, et deux contre-expertises indépendantes l'ont établi, puis je l'ai
//  reproduit moi-même le 16/12/2026 :
//
//      0,0870721978  config g41 : X1 **non filtré** (2 746 courses), constance
//                    **stockée**, θ estimé sur Xm/10, 5 plis (jour·5)//75,
//                    calibration β in-sample sur tout X1   →  0,0871 public ✓
//      0,086922      même chose avec la constance V-M3
//
//  La cause de mon échec est identifiée, et elle est instructive : ma recherche
//  précédente travaillait sur le corpus **filtré admissible** (2 585 courses)
//  avec la constance **V-M3**, alors que g41 travaille sur le corpus **non
//  filtré** (2 746) avec la constance **stockée**. Ce n'était pas la valeur qui
//  était inatteignable, c'était MON corpus de recherche qui n'était pas le bon.
//
//  ★ CE QUI RESTE VRAI : la dispersion 6,4155 qu'exigerait β = 0,086796 sur
//    MON corpus-ci n'est atteinte par aucune des 10 configurations testées
//    (brut · affiché · normalisé 100 · uniforme · sans cotes · n ≥ 6 ·
//    admissible · admissible+apprentissage). Cette mesure-là n'est pas annulée.
//
//  Ce que le corpus ACTUEL donne, sur l'échelle de ce module :
//
//      → SUR SCORE BRUT    : β = 0,061981  (arrondi documenté 0,0620)
//      → SUR SCORE AFFICHÉ : β = 0,025733
//      → SUR SCORE V6 θ·x  : β = 1 — ce n'est pas une calibration
//
//  ★ NE JAMAIS CONFONDRE les trois. Appliquer 0,0620 au score AFFICHÉ donne
//    un log-loss d'épreuve de 2,704876 : c'est la MÊME erreur que celle que
//    j'ai commise en comparant deux échelles différentes. Appliquer 0,0620 au
//    score brut donne 2,319432, soit MOINS que 2,328298 : à échelle égale, le
//    β documenté est LÉGÈREMENT MEILLEUR que le mien.
//
//  ★ NE JAMAIS CONFONDRE non plus β de calibration (0,061981 / 0,025733) avec
//    β = 1 de la formule S et du modèle V6 : celui-là est structurel (identité
//    du lien logistique), il n'a pas d'unité et ne s'ajuste pas.
//
//  ★ ATTENTION — CE MODULE NE REMPLACE PAS `kBetaSoftmaxRecherche20261213`.
//    La constante documentée est laissée intacte (elle est citée par la
//    recherche et testée par VM-01 à VM-18). `kBetaMesure20261216` (affiché)
//    et `kBetaScoreBrut20261216` (brut) sont des SECONDES constantes, datées,
//    chacune sur SON échelle. `probabilitesVictoireEchelle` exige β
//    explicitement : aucune échelle par défaut, donc aucune confusion possible.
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
/// ★ CE β S'APPLIQUE AU SCORE **AFFICHÉ** (`scoreIA`), et à lui seul.
///   Sur le score BRUT, la valeur correspondante est [kBetaScoreBrut20261216].
///   L'écart entre les deux est un simple changement d'échelle : β est
///   l'inverse de l'échelle du score. Voir l'en-tête du fichier.
///
/// Constante DATÉE : à réestimer si les poids, les critères ou le corpus
/// changent. Elle ne remplace pas `kBetaSoftmaxRecherche20261213` (0,0620),
/// laissée intacte : les deux vivent sur des échelles différentes.
const double kBetaMesure20261216 = 0.025733;

/// β du Softmax **mesuré** sur le score **BRUT** `Σ poidsᵢ·critèreᵢ`,
/// même corpus, même frontière jour 48, même ajustement.
///
/// ★ 0,061981 ≈ 0,0620 = `kBetaSoftmaxRecherche20261213`. La constante
///   documentée est donc CONFIRMÉE, pas réfutée : elle était simplement
///   estimée sur l'échelle brute, alors que ma mesure précédente portait sur
///   le score affiché.
///
/// Log-loss d'épreuve à β = 0,0620 sur cette échelle : 2,319432 — soit MEILLEUR
/// que 2,328298 (β affiché sur l'échelle affichée). À échelle égale, la valeur
/// documentée l'emporte de 0,009466 par course.
const double kBetaScoreBrut20261216 = 0.061981;

/// β observé sur le score **V6** `θ·(note/10)` : 1,000002, soit 1.
///
/// ★ CE N'EST PAS UN β DE CALIBRATION, c'est une IDENTITÉ : le score V6 est
///   déjà un logit par construction (le modèle conditionnel de V6 pose
///   `P(j) = exp(θ·x_j) / Σ_k exp(θ·x_k)`). Il n'y a rien à ajuster, et il ne
///   faut jamais confondre ce β structurel avec un β de calibration ajusté.
const double kBetaScoreV620261216 = 1.000002;

/// Log-loss d'épreuve mesuré pour β = 0,0620 appliqué au score **BRUT**
/// (sa propre échelle). C'est la valeur à comparer à [kLogLossEpreuveBetaMesure].
const double kLogLossEpreuveBrutBetaDocumente = 2.319432;

/// Log-loss d'épreuve mesuré pour β = 0,0620 appliqué au score **AFFICHÉ**.
/// ★ C'est le chiffre d'une ERREUR D'ÉCHELLE, pas une réfutation : il est
///   conservé comme témoin de ce que produit un β appliqué à la mauvaise échelle.
const double kLogLossEpreuveBetaDocumente = 2.704876;

/// Dispersion intra-course du score brut (médiane mesurée) : 8,9841.
const double kDispersionBrut20261216 = 8.9841;

/// Dispersion intra-course du score affiché (médiane mesurée) : 22,7987.
const double kDispersionAffiche20261216 = 22.7987;

/// Dispersion qu'il faudrait pour que β = 0,086796 soit le bon coefficient
/// **sur le corpus filtré admissible de ce module**.
///
/// ★ NON ATTEINTE par les 10 configurations testées sur ce corpus-là.
///   ⚠️ Cela ne signifie PAS que β = 0,086796 est inatteignable : la valeur
///   0,087072 (g41) est reproduite sur le corpus X1 **non filtré** avec la
///   constance **stockée**. Voir l'en-tête du fichier.
const double kDispersionCibleBetaChatGpt = 6.4155;

/// β du Softmax **reproduit** sur la configuration de g41 : corpus X1 **non
/// filtré** (2 746 courses), constance stockée, θ estimé sur `Xm/10`, 5 plis
/// `(jour·5)//75`, calibration in-sample sur tout X1.
///
/// ★ 0,087072198 ≈ 0,0871 publié par g41. Comme `kBetaSoftmaxRecherche20261213`
///   (0,0620), c'est un β de score **brut** ; la différence entre les deux vient
///   des pondérations (défauts ↔ V6 appris), non de l'échelle.
///
/// ⚠️ PROTOCOLE DE VALIDATION : cette estimation est **in-sample sur X1** et
///   ses scores de plis sont entraînés sur des courses postérieures. Elle est
///   donc rétrospective, pas prospective. Voir la contre-expertise n° 2.
const double kBetaScoreBrutG41Reproduit20261216 = 0.087072198;

/// Coefficient de pente du logit affiné (Platt), ajusté par Newton sur
/// l'apprentissage. **a < 1** : contraction vers 0,5 = correction de
/// sur-confiance.
const double kPlattA20261216 = 0.829657;

/// Ordonnée du logit affiné (Platt), ajustée sur l'apprentissage.
const double kPlattB20261216 = -0.175974;

/// Log-loss d'épreuve mesuré pour [kBetaMesure20261216] (score affiché).
const double kLogLossEpreuveBetaMesure = 2.328298;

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

/// Softmax à β EXPLICITE : `exp(β·C) / Σ exp(β·C)`.
///
/// ★ β EST OBLIGATOIRE ET SANS VALEUR PAR DÉFAUT. C'est délibéré : le β
///   correct dépend de l'ÉCHELLE de `scores`. Passer [kBetaMesure20261216]
///   (0,025733) à des scores bruts, ou [kBetaScoreBrut20261216] (0,061981) à
///   des scores affichés, change le log-loss d'épreuve de 2,32 à 2,70. Rendre
///   le paramètre obligatoire supprime la possibilité de cette confusion.
///
///   — échelle affichée (`scoreIA`)            → [kBetaMesure20261216]
///   — échelle brute (`Σ poidsᵢ·critèreᵢ`)      → [kBetaScoreBrut20261216]
///   — score V6 (`θ·(note/10)`)                → [kBetaScoreV620261216]
///
/// Soustrait le maximum avant l'exponentielle : aucune saturation pour les
/// grands écarts de score, aucune somme nulle, rend une table vide si
/// l'entrée est vide.
Map<String, double> probabilitesVictoireEchelle(
  Map<String, double> scoresBruts, {
  required double beta,
}) {
  if (scoresBruts.isEmpty) return <String, double>{};
  final double m = scoresBruts.values.reduce(math.max);
  double somme = 0.0;
  final Map<String, double> e = <String, double>{};
  scoresBruts.forEach((String k, double v) {
    final double x = math.exp(beta * (v - m));
    e[k] = x;
    somme += x;
  });
  return <String, double>{
    for (final MapEntry<String, double> en in e.entries)
      en.key: somme > 0.0 ? en.value / somme : 1.0 / e.length,
  };
}

/// Softmax à β mesuré sur l'échelle **AFFICHÉE** — raccourci nommé de
/// [probabilitesVictoireEchelle] avec [kBetaMesure20261216].
///
/// ⚠️ N'ACCEPTE QUE DES SCORES AFFICHÉS (`scoreIA`). Pour des scores bruts,
///    utiliser [probabilitesVictoireBrut].
Map<String, double> probabilitesVictoireBetaMesure(
  Map<String, double> scoresAffiches,
) =>
    probabilitesVictoireEchelle(
      scoresAffiches,
      beta: kBetaMesure20261216,
    );

/// Softmax à β mesuré sur l'échelle **BRUTE** — raccourci nommé de
/// [probabilitesVictoireEchelle] avec [kBetaScoreBrut20261216].
Map<String, double> probabilitesVictoireBrut(
  Map<String, double> scoresBruts,
) =>
    probabilitesVictoireEchelle(
      scoresBruts,
      beta: kBetaScoreBrut20261216,
    );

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
