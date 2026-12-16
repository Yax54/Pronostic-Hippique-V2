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

// ═══════════════════════════════════════════════════════════════════════════
//  §8.2 — LES TROIS CALIBRATIONS PLATT RÉ-ESTIMÉES PAR ÉNUMÉRATION EXACTE
//         (Tiercé · Trio réel · Quarté+), le 16/12/2026
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── CE QUI A ÉTÉ REMPLACÉ, ET POURQUOI ────────────────────────────────────
//
//  La table de paramètres de Fable (dossier de décision D3) portait SEPT
//  lignes de recalage. Les quatre premières — SG, SP/G+P, CG, CP — avaient été
//  recalculées par énumération exacte (g41/g42) et sont EXACTES : elles ne sont
//  pas touchées ici, ni dans ce fichier, ni ailleurs.
//
//  Les TROIS dernières venaient d'une SIMULATION de Plackett-Luce à 3 000
//  tirages par course (`f30_calibration_seuils.py`, fonction `evenements`,
//  `rng.gumbel(size=(D, len(lp)))`, D = 3000) et n'avaient JAMAIS été
//  ré-estimées. Le dossier de décision les marquait explicitement
//  « f30, simulation, non recalculé » (rubrique 5) et prescrivait
//  « à ré-estimer par énumération exacte avant intégration » (rubrique 10).
//
//  Valeurs SIMULÉES (f30, 3 000 tirages) — conservées comme témoins :
//      Tiercé      a = −0,3182   b = 0,7657
//      Trio réel   a = −0,9219   b = 0,7639
//      Quarté+     a = −0,5743   b = 0,7663
//
//  ── PROTOCOLE : TROIS BLOCS CHRONOLOGIQUES DISJOINTS ──────────────────────
//
//  Script : `/home/user/s82/g45_platt_enumeration_exacte.py`,
//  journal `/home/user/s82/g45.log`, résultat `/home/user/s82/g45_platt_exact.json`.
//  Incertitudes : `/home/user/s82/g46_incertitude_platt.py`, journal `g46.log`.
//
//  Le protocole inverse (calibrer sur X1 puis appliquer à X0) aurait reproduit
//  exactement le défaut de temporalité remis en cause. Il est donc ÉCARTÉ.
//  Les 4 790 courses sont partitionnées en trois blocs, dans cet ordre :
//
//      A  jours globaux   0..60   →  2 044 courses (X0 entier)
//         usage : ESTIMATION DES POIDS V6 (θ, puis w = θ⁺ projeté)
//      B  jours globaux  61..101  →  1 439 courses (X1, 41 journées)
//         usage : AJUSTEMENT DU RECALAGE PLATT (a, b)
//      C  jours globaux 102..135  →  1 307 courses (X1, 34 journées)
//         usage : ÉVALUATION INDÉPENDANTE, paramètres FIGÉS
//
//  Aucune donnée de B ni de C n'entre dans θ — ni de C dans (a, b).
//  β = 0,0871 est FIGÉ (paramètre de Fable validé par l'utilisateur) : il n'est
//  estimé nulle part par g45, qui le déclare en constante.
//
//  ── ÉNUMÉRATION EXACTE, SANS LIMITE ARBITRAIRE DE PERMUTATIONS ────────────
//
//  L'événement « au moins m des k premières places appartiennent au jeu J »
//  est l'union DISJOINTE, sur r de m à min(|J|, k), sur R ⊆ J de taille r et
//  sur O ⊆ (hors J) de taille k − r, des événements « l'ensemble R ∪ O occupe
//  les k premières places ». Chacun est un N2 (somme des k! ordres exacts).
//  Les chevaux EXTÉRIEURS à la sélection IA entrent donc dans la somme : c'est
//  ce que le critère partiel autorise. Aucun plafond à 24 permutations.
//
//  Le miroir Python ↔ Dart de N4 est vérifié : `/home/user/s82/verif_miroir.py`,
//  journal `verif_miroir.log` — N4 Python = N4 Dart à 0e0 / 1,1e-16, et les deux
//  coïncident avec une énumération exhaustive indépendante sur tous les ordres
//  (5! = 120) à 4,4e-16. Coût mesuré : 4,0 s pour 1 439 courses (bloc B) et
//  3,7 s pour 1 307 courses (bloc C).
//
//  ── LES TROIS VALEURS RETENUES (ajustées sur B seule) ─────────────────────
//
//      Tiercé (≥ 2 des 3 premiers IA dans les 3 premiers)  a = −0,3068  b = 0,8357
//      Trio réel (les 3 premiers IA dans les 3 premiers)   a = −1,1422  b = 0,6894
//      Quarté+ (≥ 3 des 4 premiers IA dans les 4 premiers) a = −0,6003  b = 0,7444
//
//  ── ÉVALUATION INDÉPENDANTE SUR C (paramètres figés, jamais vus) ──────────
//
//      Tiercé      observé 45,98 % | Harville 55,58 % | recalé 48,03 %
//                  ECE 5 tranches  9,59 → 3,37 pt   log-loss 0,6832 → 0,6578
//      Trio réel   observé  6,73 % | Harville  9,39 % | recalé  6,03 %
//                  ECE 5 tranches  2,98 → 1,64 pt   log-loss 0,2372 → 0,2319
//      Quarté+     observé 33,59 % | Harville 45,84 % | recalé 34,26 %
//                  ECE 5 tranches 12,25 → 1,94 pt   log-loss 0,6151 → 0,5745
//
//  La surestimation d'Harville est donc CORRIGÉE dans les trois cas, hors
//  échantillon, sans qu'aucune valeur ait été choisie sur C.
//
//  ── INCERTITUDE (g46) ─────────────────────────────────────────────────────
//
//      Tiercé      a = −0,3068 ± 0,0595   b = 0,8357 ± 0,0720   (b−1)/SE = −2,3
//      Trio réel   a = −1,1422 ± 0,2631   b = 0,6894 ± 0,1187   (b−1)/SE = −2,6
//      Quarté+     a = −0,6003 ± 0,0594   b = 0,7444 ± 0,0619   (b−1)/SE = −4,1
//
//  Écart à b = 1 (pas de recalage) : significatif au seuil de 2 erreurs-types
//  pour les trois événements. Contrôles de stabilité (bornes du bloc B
//  déplacées) : b ∈ [0,79 ; 0,91] pour Tiercé, [0,69 ; 0,82] pour Trio réel,
//  [0,74 ; 0,80] pour Quarté+ — l'ordre de grandeur ne dépend pas des bornes.
//
//  ⚠️ Ces trois calibrations sont RÉTROSPECTIVES au sens du §7 : (a, b) est
//     estimé sur un bloc antérieur et évalué sur un bloc postérieur, ce qui est
//     la seule direction admissible, mais le corpus entier est déjà écoulé.
//     Elles ne constituent pas une validation prospective au sens strict.

/// ⚠️ CONVENTION DE NOMMAGE — ELLE DIFFÈRE DE CELLE DU RESTE DU FICHIER.
///
/// f30, g41, g42 et g45 écrivent `logit(P) = a + b·logit(H)` : dans CES
/// scripts, **a est l'ordonnée** et **b la pente**. Dans ce module Dart, les
/// constantes historiques [kPlattA20261216] et [kPlattB20261216] nomment
/// `a` la PENTE et `b` l'ordonnée (`sigmoide(a·logit(p) + b)`).
///
/// Pour qu'aucune confusion ne soit possible, les trois constantes §8.2 sont
/// nommées `Ordonnee` / `Pente`, sans lettre. Les valeurs reportées ci-dessous
/// sont celles des scripts, dans leur convention.
///
/// Remplace la valeur SIMULÉE de f30 (a = −0,3182, b = 0,7657,
/// 3 000 tirages) : ordonnée = −0,3068, pente = 0,8357.
const double kPlattTierceOrdonnee20261216 = -0.3068431172;

/// Pente du recalage Platt du **Tiercé, critère de l'application**
/// (≥ 2 des 3 premiers IA dans les 3 premiers), estimée sur le bloc B.
/// Remplace la valeur SIMULÉE 0,7657.
const double kPlattTiercePente20261216 = 0.8356968202;

/// Ordonnée du recalage Platt du **Trio réel** (les 3 premiers IA dans les
/// 3 premiers), estimée sur le bloc B le 16/12/2026 par énumération exacte.
/// Remplace la valeur SIMULÉE de f30 (a = −0,9219).
const double kPlattTrioReelOrdonnee20261216 = -1.1422141426;

/// Pente du recalage Platt du **Trio réel**.
/// Remplace la valeur SIMULÉE 0,7639.
const double kPlattTrioReelPente20261216 = 0.6893536588;

/// Ordonnée du recalage Platt du **Quarté+, critère de l'application**
/// (≥ 3 des 4 premiers IA dans les 4 premiers), estimée sur le bloc B.
/// Remplace la valeur SIMULÉE de f30 (a = −0,5743).
const double kPlattQuartePlusOrdonnee20261216 = -0.6003149324;

/// Pente du recalage Platt du **Quarté+**.
/// Remplace la valeur SIMULÉE 0,7663.
const double kPlattQuartePlusPente20261216 = 0.7444428507;

/// Bloc A du protocole §8.2 : nombre de courses ayant servi à estimer les poids
/// V6 (jours globaux 0..60, X0 entier). Aucune course de B ni de C n'y entre.
const int kS82BlocA20261216 = 2044;

/// Bloc B : nombre de courses ayant servi à ajuster les trois recalages Platt
/// (jours globaux 61..101).
const int kS82BlocB20261216 = 1439;

/// Bloc C : nombre de courses de l'évaluation indépendante (jours 102..135),
/// paramètres figés.
const int kS82BlocC20261216 = 1307;

/// Température β **figée** du protocole §8.2 — paramètre de Fable validé par
/// l'utilisateur. Elle n'est estimée dans aucun des scripts g45/g46.
const double kS82BetaFige = 0.0871;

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

/// Recalibration de Platt pilotée par deux paramètres EXPLICITES :
/// `σ(pente · logit(p) + ordonnee)`.
///
/// ★ Existe pour que les calibrations §8.2 — dont l'ordonnée et la pente sont
///   nommées sans ambiguïté — ne puissent pas être injectées dans
///   [reclibrerPlatt], dont la convention de nommage est l'inverse.
double reclibrerPlattExplicite(
  double p, {
  required double pente,
  required double ordonnee,
}) =>
    sigmoide(pente * logitProba(p) + ordonnee);

/// Recalage Platt du **Tiercé, critère de l'application**, mesuré par
/// énumération exacte (§8.2). Voir [kPlattTierceOrdonnee20261216].
double recalageTierce20261216(double hHarville) => reclibrerPlattExplicite(
      hHarville,
      pente: kPlattTiercePente20261216,
      ordonnee: kPlattTierceOrdonnee20261216,
    );

/// Recalage Platt du **Trio réel**, mesuré par énumération exacte (§8.2).
double recalageTrioReel20261216(double hHarville) => reclibrerPlattExplicite(
      hHarville,
      pente: kPlattTrioReelPente20261216,
      ordonnee: kPlattTrioReelOrdonnee20261216,
    );

/// Recalage Platt du **Quarté+**, mesuré par énumération exacte (§8.2).
double recalageQuartePlus20261216(double hHarville) => reclibrerPlattExplicite(
      hHarville,
      pente: kPlattQuartePlusPente20261216,
      ordonnee: kPlattQuartePlusOrdonnee20261216,
    );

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

/// Les bornes des tranches ECE prescrites par Fable, en POURCENTAGE.
///
/// ⚠️ RECOPIÉES DE LA CONSIGNE (§12 / 5.4), sans arrondi ni regroupement :
///    `0 / 3 / 6 / 10 / 15 / 20 / 30 / 45 / 100 %`.
///
///    Neuf bornes ⇒ HUIT tranches : [0,3[ [3,6[ [6,10[ [10,15[ [15,20[
///    [20,30[ [30,45[ [45,100]. La dernière est FERMÉE à droite pour que
///    p = 1,0 soit comptée : une probabilité de 100 % existe légitimement.
///
///    Ces tranches ne sont PAS égales, et c'est le point : l'erreur de
///    calibration se concentre aux faibles probabilités, où les paris
///    complexes vivent. Des tranches uniformes diluent cette zone et
///    sous-estiment l'écart réel.
const List<double> kBornesTranchesEceFable = <double>[
  0.0,
  3.0,
  6.0,
  10.0,
  15.0,
  20.0,
  30.0,
  45.0,
  100.0,
];

/// Nombre de tranches dérivé des bornes : toujours `bornes.length - 1`.
int get kNombreTranchesEceFable => kBornesTranchesEceFable.length - 1;

/// Indice de la tranche de Fable contenant la probabilité [p] ∈ [0 ; 1].
///
/// Rend un indice TOUJOURS valide : `0 ≤ i < 8`. Une probabilité hors [0 ; 1]
/// est ramenée dans la première ou la dernière tranche plutôt que de lever —
/// un ECE ne doit pas planter un écran d'analyse.
int trancheEceFable(double p) {
  final double cent = p * 100.0;
  if (!cent.isFinite) return kNombreTranchesEceFable - 1;
  if (cent <= kBornesTranchesEceFable.first) return 0;
  if (cent >= kBornesTranchesEceFable.last) return kNombreTranchesEceFable - 1;
  for (int i = 0; i < kNombreTranchesEceFable; i++) {
    final double basse = kBornesTranchesEceFable[i];
    final double haute = kBornesTranchesEceFable[i + 1];
    if (cent >= basse && cent < haute) return i;
  }
  return kNombreTranchesEceFable - 1;
}

/// Une tranche ECE de Fable, avec ses effectifs et son écart.
///
/// ⚠️ Une tranche VIDE est CONSERVÉE et déclarée vide : la supprimer ferait
///    disparaître une zone où l'on n'a simplement rien observé, et donnerait
///    l'illusion d'une calibration mesurée sur toute l'échelle.
class TrancheEce {
  const TrancheEce({
    required this.borneBassePourCent,
    required this.borneHautePourCent,
    required this.effectif,
    required this.sommePrevu,
    required this.sommeObserve,
  });

  final double borneBassePourCent;
  final double borneHautePourCent;
  final int effectif;

  /// Somme des probabilités prévues (fractions, pas pourcentages).
  final double sommePrevu;

  /// Somme des issues observées (0 ou 1).
  final double sommeObserve;

  bool get estVide => effectif == 0;

  /// Probabilité moyenne prévue, ou `null` si la tranche est vide — jamais 0.
  double? get prevuMoyen => effectif == 0 ? null : sommePrevu / effectif;

  /// Fréquence observée moyenne, ou `null` si la tranche est vide.
  double? get observeMoyen => effectif == 0 ? null : sommeObserve / effectif;

  /// Écart de calibration de la tranche, ou `null` si elle est vide.
  double? get ecart {
    final double? a = prevuMoyen;
    final double? b = observeMoyen;
    if (a == null || b == null) return null;
    return (a - b).abs();
  }

  @override
  String toString() => 'TrancheEce([${borneBassePourCent.toStringAsFixed(0)} ; '
      '${borneHautePourCent.toStringAsFixed(0)}[, n=$effectif'
      '${estVide ? ", vide" : ", ecart=${ecart!.toStringAsFixed(4)}"})';
}

/// ECE avec les tranches de Fable, accompagné du DÉTAIL par tranche.
///
/// Le détail n'est pas décoratif : un ECE global de 0,02 peut cacher une
/// tranche à 0,15 et une autre à 0,00. Publier les deux empêche de présenter
/// un chiffre agrégé favorable comme une preuve de bonne calibration.
///
/// Rend `(ece, tranches)`. Un échantillon vide rend `0.0` et huit tranches
/// vides — c'est la convention de [ece], conservée.
(double, List<TrancheEce>) eceTranchesFable(List<(double, int)> paires) {
  final int n = kNombreTranchesEceFable;
  final List<double> somme = List<double>.filled(n, 0.0);
  final List<double> obs = List<double>.filled(n, 0.0);
  final List<int> cnt = List<int>.filled(n, 0);
  for (final (double p, int y) in paires) {
    final int k = trancheEceFable(p);
    somme[k] += p;
    obs[k] += y;
    cnt[k] += 1;
  }
  final List<TrancheEce> tranches = <TrancheEce>[
    for (int k = 0; k < n; k++)
      TrancheEce(
        borneBassePourCent: kBornesTranchesEceFable[k],
        borneHautePourCent: kBornesTranchesEceFable[k + 1],
        effectif: cnt[k],
        sommePrevu: somme[k],
        sommeObserve: obs[k],
      ),
  ];
  if (paires.isEmpty) return (0.0, tranches);
  double e = 0.0;
  final int total = paires.length;
  for (int k = 0; k < n; k++) {
    if (cnt[k] == 0) continue;
    e += cnt[k] / total * ((somme[k] / cnt[k]) - (obs[k] / cnt[k])).abs();
  }
  return (e, tranches);
}

/// ECE seul, avec les tranches de Fable.
double eceFable(List<(double, int)> paires) => eceTranchesFable(paires).$1;

/// Écart entre l'ECE uniforme (10 tranches égales) et l'ECE de Fable.
///
/// Cet écart est une MESURE, pas un choix : il quantifie ce que le découpage
/// change. Le publier permet de vérifier qu'un chiffre historique n'a pas été
/// silencieusement remplacé par un autre découpage.
double ecartEceUniformeVsFable(List<(double, int)> paires) =>
    (ece(paires) - eceFable(paires)).abs();

/// ECE (Expected Calibration Error) à [nbTranches] tranches égales.
///
/// Σ (n_t / N) · |prévu_t − observé_t|. C'est la grandeur qui a servi à
/// mesurer 0,0242 → 0,0134.
double ece(List<(double, int)> paires, {int nbTranches = 10}) {  if (paires.isEmpty) return 0.0;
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
