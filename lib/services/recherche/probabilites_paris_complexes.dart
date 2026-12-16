// ═══════════════════════════════════════════════════════════════════════════
//  §3.6 — PROBABILITÉS DES PARIS COMPLEXES
//
//  Module PUR, sans état, sans horloge, sans écriture. Il n'est appelé par
//  aucun moteur, aucun écran, aucun seuil : il ne change donc AUCUN pronostic,
//  AUCUN poids, AUCUNE décision. Les 19 critères, les seuils appris, la
//  formule S (β = 1, λ = 0) et les 18 coefficients externes désactivés sont
//  intacts.
//
//  ── Ce que le module calcule ──────────────────────────────────────────────
//
//  La production ne connaît aujourd'hui que le score IA, lu comme une
//  probabilité (`score / 100`). §3.6 introduit les SIX grandeurs distinctes
//  qu'un pari complexe exige réellement, à partir des probabilités de victoire
//  `p` (somme 1 dans la course, cf. `probabilitesVictoire` de
//  `variantes_mathematiques.dart`) :
//
//    N1  P(ordre exact)      — un k-uplet ORDONNÉ précis (Tiercé dans l'ordre).
//    N2  P(désordre)         — un ENSEMBLE de k chevaux aux k premières places,
//                              dans n'importe quel ordre (Tiercé désordre,
//                              Quarté+ désordre, Quinté+ désordre).
//    N3  P(inclusion)        — un ENSEMBLE de k chevaux CONTIENT les k premiers
//                              (jeu « en désordre » à chevaux multiples).
//    N4  P(partielle)        — au moins m des k premiers figurent dans un
//                              ensemble joué (Bonus 4 sur 5, Bonus 3).
//    N5  P(combinaison PMU)  — union des N1/N2/N3 selon la règle de l'opérateur
//                              (ordre payant AUSSI le désordre, etc.).
//    N6  Effectif de jeux    — nombre de combinaisons distinctes qu'un
//                              ensemble de chevaux produit, pour le barème de
//                              mise (un multi = n combinaisons, pas une).
//
//  ── Le modèle ─────────────────────────────────────────────────────────────
//
//  Harville (1973), appliqué aux probabilités de victoire `p` :
//
//      P(h1 1er, h2 2e, …, hk k-ième)
//          = p[h1] · p[h2]/(1−p[h1]) · p[h3]/(1−p[h1]−p[h2]) · …
//
//  Chaque facteur est la probabilité conditionnelle du suivant, sachant les
//  précédents déjà classés. Le dénominateur `1 − Σ p[déjà classés]` est la
//  masse de probabilité encore disponible. Un dénominateur ≤ 0 signifie que
//  la somme des probabilités des chevaux déjà classés a atteint 1 : la suite
//  est alors IMPOSSIBLE, et la probabilité est exactement 0 — jamais un
//  quotient par zéro.
//
//  ── Ce que ce module NE fait PAS ──────────────────────────────────────────
//
//  Il ne corrige PAS le biais de Harville sur les favoris. `probabilitesPaiementPlace`
//  est mesuré trop optimiste (80,7 % prévus, 64,3 % payés, §7) et la correction
//  (facteur de Henery ou de Stern) relève de §6, pas d'ici. Le module rend donc
//  des probabilités de MODÈLE, ni calibrées ni décisionnelles : aucun seuil
//  n'est modifié, aucune mise n'est suggérée.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:math' as math;

/// Règle de l'opérateur pour un pari « désordre » : au-delà du désordre payé,
/// la combinaison dans l'ORDRE exact est-elle payée par la même catégorie ?
enum RegleOrdrePmu {
  /// L'ordre exact est payé par une catégorie SÉPARÉE (Tiercé ordre / désordre,
  /// Quarté+ ordre / désordre). Le désordre n'inclut alors PAS l'ordre.
  ordreSepare,

  /// L'ordre exact est compris dans le désordre payé (aucune catégorie
  /// « ordre » distincte). C'est la règle à retenir quand l'opérateur ne
  /// publie qu'un seul rapport de désordre.
  ordreInclus,
}

/// Normalise une distribution de probabilités de victoire en une table
/// strictement exploitable : somme à 1, aucune valeur négative.
///
/// Rend la table normalisée. Une table vide rend une table vide. Une somme
/// nulle (données inexploitables) est traitée comme une distribution UNIFORME
/// plutôt que par un quotient par zéro : mieux vaut une table neutre qu'un NaN
/// qui contaminerait tous les calculs aval.
Map<String, double> normaliserProbabilites(Map<String, double> p) {
  if (p.isEmpty) return <String, double>{};
  double somme = 0.0;
  p.forEach((String _, double v) {
    if (v.isFinite && v > 0.0) somme += v;
  });
  if (somme <= 0.0) {
    final double u = 1.0 / p.length;
    return <String, double>{for (final String k in p.keys) k: u};
  }
  return <String, double>{
    for (final MapEntry<String, double> e in p.entries)
      e.key: (e.value.isFinite && e.value > 0.0) ? e.value / somme : 0.0,
  };
}

/// N1 — Probabilité d'un ORDRE EXACT : les chevaux de [ordre] occupent les
/// places 1, 2, …, k dans cet ordre précis.
///
/// [ordre] peut contenir moins de chevaux que de places payées (on demande
/// alors le préfixe). Un cheval répété, ou absent de [p], rend 0.0 : un ordre
/// impossible n'a pas de probabilité inventée.
double probabiliteOrdreExact(List<double> p, List<int> ordre) {
  if (p.isEmpty || ordre.isEmpty) return 0.0;
  final int n = p.length;
  final Set<int> vus = <int>{};
  for (final int h in ordre) {
    if (h < 0 || h >= n) return 0.0;
    if (!vus.add(h)) return 0.0; // cheval répété : ordre impossible
  }
  double reste = 1.0;
  double proba = 1.0;
  for (final int h in ordre) {
    if (reste <= 0.0) return 0.0; // plus aucune masse disponible
    proba *= p[h] / reste;
    reste -= p[h];
  }
  if (!proba.isFinite || proba < 0.0) return 0.0;
  return proba;
}

/// N2 — Probabilité de DÉSORDRE : l'ENSEMBLE [combinaison] occupe les
/// `combinaison.length` premières places, dans un ordre quelconque.
///
/// Somme des N1 sur toutes les permutations de l'ensemble. Pour k chevaux,
/// k! termes — borné ici à k ≤ 5 (120 permutations), ce qui couvre le Quinté+.
/// Au-delà, on rend 0.0 plutôt que de faire exploser le coût sans le dire.
double probabiliteDesordre(List<double> p, List<int> combinaison) {
  final int k = combinaison.length;
  if (p.isEmpty || k == 0 || k > 5) return 0.0;
  final Set<int> uniques = combinaison.toSet();
  if (uniques.length != k) return 0.0; // doublon : ensemble invalide
  for (final int h in combinaison) {
    if (h < 0 || h >= p.length) return 0.0;
  }
  double total = 0.0;
  for (final List<int> perm in _permutations(combinaison)) {
    total += probabiliteOrdreExact(p, perm);
  }
  return total.clamp(0.0, 1.0);
}

/// N3 — Probabilité d'INCLUSION : les `nbPremieres` premières places sont
/// occupées par des chevaux de l'ensemble [joues] (jeu « en désordre » à
/// chevaux multiples).
///
/// C'est la somme des N2 sur tous les sous-ensembles de [joues] de taille
/// `nbPremieres`. Un ensemble joué de m chevaux pour k places donne C(m, k)
/// combinaisons désordre distinctes — voir [nombreCombinaisonsN6].
double probabiliteInclusion(
  List<double> p,
  List<int> joues, {
  required int nbPremieres,
}) {
  if (p.isEmpty || nbPremieres <= 0) return 0.0;
  final List<int> uniques = joues.toSet().toList()..sort();
  if (uniques.length < nbPremieres) return 0.0;
  for (final int h in uniques) {
    if (h < 0 || h >= p.length) return 0.0;
  }
  double total = 0.0;
  for (final List<int> sous in _sousEnsembles(uniques, nbPremieres)) {
    total += probabiliteDesordre(p, sous);
  }
  return total.clamp(0.0, 1.0);
}

/// N4 — Probabilité PARTIELLE : au moins [minimumRequis] des
/// `nbPremieres` premières places sont occupées par des chevaux de [joues].
///
/// C'est la grandeur du Bonus 4 sur 5 (au moins 4 des 5 premiers) et du
/// Bonus 3 (au moins 3 des 4 premiers) — et, pour §8.2, du critère Tiercé de
/// l'application (au moins 2 des 3 premiers) et du critère Quarté+ (au moins
/// 3 des 4 premiers).
///
/// ★★ §8.2 (17/12/2026) — DÉFAUT DE FORMULE CORRIGÉ, MESURÉ ★★
///
/// La version précédente calculait
///
///     Σ_r  N3(r) × P(les k−r places restantes hors de [joues])
///
/// c'est-à-dire le produit de deux probabilités de Harville **traitées comme
/// indépendantes**. ELLES NE LE SONT PAS : sous Harville, la probabilité des
/// places suivantes est CONDITIONNELLE aux chevaux déjà classés (le
/// dénominateur est la masse encore disponible `1 − Σ p[déjà classés]`).
///
/// MESURE de l'écart (`/home/user/s82/verif_n4b.py`, énumération exhaustive
/// de tous les k-uplets ordonnés, comparée à la formule) :
///
///     p = [0,40 ; 0,25 ; 0,18 ; 0,10 ; 0,07], joués = {0,1,2}, k = 3, m = 2
///        formule précédente : 0,46445136622042915
///        énumération exacte : 0,9339404601068537
///     p = [0,50 ; 0,30 ; 0,20], joués = {0}, k = 2, m = 1
///        formule précédente : 0,25
///        énumération exacte : 0,8392857142857143
///
/// Écart relatif ≈ 2× : la grandeur était fausse, pas imprécise.
///
/// ── LA FORMULE EXACTE, MAINTENANT EMPLOYÉE ───────────────────────────────
///
/// L'événement « au moins m des k premières places sont occupées par des
/// chevaux de [joues] » est l'union DISJOINTE, sur r de m à min(|joues|, k),
/// sur R ⊆ [joues] de taille r et sur O ⊆ hors-joués de taille k − r, des
/// événements « l'ENSEMBLE R ∪ O occupe les k premières places ». Chacun de
/// ces événements est un N2 (`probabiliteDesordre`), qui somme déjà les k!
/// ordres exacts — donc AUCUNE hypothèse d'indépendance n'est faite.
///
/// Aucune restriction à 24 permutations : le nombre de termes est
/// Σ_r C(|joues|, r) · C(|hors|, k − r), et CHAQUE terme somme les k!
/// permutations de son ensemble. Pour k = 4 et 4 chevaux joués sur 18
/// partants : 57 ensembles × 24 permutations = 1 368 ordres exacts, ce qui
/// inclut bien les chevaux EXTÉRIEURS à la sélection (c'est le cas dès que
/// r < k, et c'est précisément ce que le critère partiel autorise).
///
/// Vérifié contre l'énumération exhaustive de TOUS les k-uplets ordonnés sur
/// 7 configurations : écart maximal 6,7·10⁻¹⁶ (erreur d'arrondi seule).
double probabilitePartielle(
  List<double> p,
  List<int> joues, {
  required int nbPremieres,
  required int minimumRequis,
}) {
  if (p.isEmpty || nbPremieres <= 0 || minimumRequis <= 0) return 0.0;
  if (minimumRequis > nbPremieres) return 0.0;
  final List<int> uniques = joues.toSet().toList()..sort();
  final int m = uniques.length;
  if (m < minimumRequis) return 0.0;
  for (final int h in uniques) {
    if (h < 0 || h >= p.length) return 0.0;
  }
  final Set<int> dansJoues = uniques.toSet();
  final List<int> hors = <int>[
    for (int i = 0; i < p.length; i++)
      if (!dansJoues.contains(i)) i,
  ];
  final int plafond = math.min(m, nbPremieres);
  double total = 0.0;
  for (int r = minimumRequis; r <= plafond; r++) {
    final int reste = nbPremieres - r;
    if (reste > hors.length) continue; // aucun ensemble admissible
    for (final List<int> dans in _sousEnsembles(uniques, r)) {
      if (reste == 0) {
        total += probabiliteDesordre(p, dans);
        continue;
      }
      for (final List<int> dehors in _sousEnsembles(hors, reste)) {
        total += probabiliteDesordre(p, <int>[...dans, ...dehors]);
      }
    }
  }
  return total.clamp(0.0, 1.0);
}

/// N5 — Probabilité d'une COMBINAISON PMU, selon la règle de l'opérateur.
///
/// - [combinaison] porte l'ENSEMBLE joué ;
/// - [ordreJoue] porte l'ordre exact joué (facultatif) ;
/// - quand [regle] vaut [RegleOrdrePmu.ordreInclus], l'ordre exact est déjà
///   compté dans le désordre : on ne l'ajoute donc PAS une seconde fois.
///
/// La fonction rend la probabilité de GAGNER la catégorie désordre demandée,
/// jamais une somme de catégories distinctes (un même ticket ne peut pas être
/// payé deux fois — cf. `arbitre_variante_pmu`).
double probabiliteCombinaisonPmu(
  List<double> p, {
  required List<int> combinaison,
  List<int>? ordreJoue,
  RegleOrdrePmu regle = RegleOrdrePmu.ordreSepare,
}) {
  final double desordre = probabiliteDesordre(p, combinaison);
  if (ordreJoue == null || regle == RegleOrdrePmu.ordreInclus) return desordre;
  // Ordre séparé : la catégorie « ordre » est une probabilité À PART, que
  // l'appelant lira via `probabiliteOrdreExact`. On ne l'additionne pas ici :
  // l'exiger serait compter deux fois le même ticket.
  return desordre;
}

/// N6 — Nombre de COMBINAISONS distinctes qu'un ensemble de [nbChevaux]
/// chevaux produit sur [nbPlaces] places.
///
/// - désordre : C(n, k) — l'ordre ne compte pas ;
/// - ordre    : n!/(n−k)! — l'ordre compte.
///
/// C'est le multiplicateur du barème de mise : jouer 6 chevaux au Quinté+
/// désordre coûte C(6,5) = 6 combinaisons, pas une.
int nombreCombinaisonsN6(
  int nbChevaux,
  int nbPlaces, {
  bool ordre = false,
}) {
  if (nbChevaux < 0 || nbPlaces < 0 || nbPlaces > nbChevaux) return 0;
  if (nbPlaces == 0) return 1;
  if (ordre) {
    int r = 1;
    for (int i = 0; i < nbPlaces; i++) {
      r *= nbChevaux - i;
    }
    return r;
  }
  final int k = math.min(nbPlaces, nbChevaux - nbPlaces);
  int r = 1;
  for (int i = 0; i < k; i++) {
    r = r * (nbChevaux - i) ~/ (i + 1);
  }
  return r;
}

/// Contrôle de cohérence : la somme des N2 sur TOUS les sous-ensembles de
/// taille [k] doit valoir exactement 1 (l'un d'eux est nécessairement le
/// classement réel). Rend l'écart à 1.
///
/// Sert de garde : un écart notable signalerait une erreur de formule, pas une
/// propriété du modèle.
double ecartNormalisationDesordre(List<double> p, int k) {
  if (p.isEmpty || k <= 0 || k > p.length || k > 5) return double.nan;
  final List<int> tous = <int>[for (int i = 0; i < p.length; i++) i];
  double total = 0.0;
  for (final List<int> sous in _sousEnsembles(tous, k)) {
    total += probabiliteDesordre(p, sous);
  }
  return (total - 1.0).abs();
}

// ── Utilitaires ──────────────────────────────────────────────────────────────

// ⚠️ §8.2 (17/12/2026) — `_probaResteHorsJoues` A ÉTÉ SUPPRIMÉE. Elle ne
//    servait qu'à la formule PAR PRODUIT de N4, laquelle était fausse (voir
//    l'en-tête de `probabilitePartielle`). La conserver aurait laissé une
//    fonction privée sans appelant, et surtout une formule fausse à portée.

/// Sous-ensembles de taille [k] d'une liste triée, en ordre lexicographique.
List<List<int>> _sousEnsembles(List<int> source, int k) {
  if (k <= 0) return <List<int>>[<int>[]];
  if (source.length < k) return <List<int>>[];
  final List<List<int>> out = <List<int>>[];
  void rec(int debut, List<int> courant) {
    if (courant.length == k) {
      out.add(List<int>.from(courant));
      return;
    }
    for (int i = debut; i < source.length; i++) {
      courant.add(source[i]);
      rec(i + 1, courant);
      courant.removeLast();
    }
  }

  rec(0, <int>[]);
  return out;
}

/// Permutations d'une liste (k! termes, k ≤ 5).
List<List<int>> _permutations(List<int> source) {
  final List<List<int>> out = <List<int>>[];
  void rec(List<int> courant, List<int> reste) {
    if (reste.isEmpty) {
      out.add(List<int>.from(courant));
      return;
    }
    for (int i = 0; i < reste.length; i++) {
      courant.add(reste[i]);
      rec(courant, <int>[...reste.sublist(0, i), ...reste.sublist(i + 1)]);
      courant.removeLast();
    }
  }

  rec(<int>[], source);
  return out;
}
