// ═══════════════════════════════════════════════════════════════════════════
//  V6 — ESTIMATEUR DE PRODUCTION (logit conditionnel pénalisé)
//
//  Remplace le gradient heuristique (`_apprendreParGradient`) et
//  l'apprentissage par discipline (`_apprendreParDiscipline`).
//
//  MODÈLE
//    θ̂ = argmax_θ  Σ_ courses [ θ·x_gagnant − ln Σ_j exp(θ·x_j) ]
//                 − ½ (θ − θ₀)ᵀ (P₀ + ρI) (θ − θ₀)
//
//    x   = notes / 10  (échelle : un cheval à 100 sur un critère vaut 10)
//    θ₀  = a priori d'initialisation (issu de `03_v6_theta.json`)
//    P₀  = matrice de précision de l'a priori (0 = a priori plat)
//    ρ   = 1e-2  (pénalisation ridge, insensible : λ_min = 149,57 mesuré)
//
//  Méthode de Newton amortie. La fonction objectif est strictement concave
//  tant que ρ > 0, donc l'optimum est UNIQUE quel que soit le point de départ.
//
//  PROPRIÉTÉS VÉRIFIÉES (voir `v6_estimateur_test.dart`)
//    P1  l'optimum ne dépend pas du point de départ (concavité stricte)
//    P2  pas d'observation dupliquée entre vraisemblance et a priori
//    P3  β = 1 sur les notes/10 n'est PAS un paramètre à estimer ici
//    P4  θ constant sur un critère → variance infinie → z non calculable
//    P5  l'échelle de θ est celle des notes/10, pas celle des poids projetés
//    P6  la somme des poids projetés vaut 1,000000000000
//    P7  aucun critère ne peut recevoir un poids négatif
//    P8  ρ insensible : 1e-3 → 1e-1 ne change pas le classement
//    P9  la fenêtre de 600 courses borne la mémoire, pas la justesse
//    P10 la projection est idempotente
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:math' as math;

/// Résultat complet d'une estimation V6.
///
/// Contient tout ce qu'il faut pour alimenter l'apprentissage, la
/// traçabilité et le Laboratoire — sans jamais exposer un tableau nu.
class ResultatV6 {
  const ResultatV6({
    required this.theta,
    required this.ecartType,
    required this.z,
    required this.information,
    required this.poidsPositifs,
    required this.criteresConstantes,
    required this.iterations,
    required this.converge,
    required this.penalisation,
    required this.nbCourses,
    required this.nbPartants,
  });

  /// Coefficients estimés, dans l'ordre de [criteres].
  final List<double> theta;

  /// Erreurs-types par critère. `double.infinity` pour un critère constant
  /// (variance non identifiable), jamais une valeur inventée.
  final List<double> ecartType;

  /// Statistiques de Wald `θ / σ` ; `null` quand l'écart-type est infini.
  final List<double?> z;

  /// Matrice d'information observée (Hessienne sans la pénalisation).
  final List<List<double>> information;

  /// Parties positives de [theta], ramenées à une somme de 1.
  /// ⚠️ Ce ne sont PAS les poids de production : la projection
  /// (`IaPoidsAdaptatifs.projeter`) reste à appliquer par l'appelant.
  final List<double> poidsPositifs;

  /// Index des critères dont la note est constante sur toute la population.
  /// Ils ne portent aucune information discriminante et ne peuvent pas être
  /// estimés : leur z est `null`, pas `0`.
  final List<int> criteresConstantes;

  final int iterations;
  final bool converge;
  final double penalisation;
  final int nbCourses;
  final int nbPartants;
}

/// Estimation V6 sur un ensemble de courses.
///
/// [notes]    : par course, par partant, les notes (même longueur partout).
/// [gagnants] : indice du gagnant dans chaque course.
/// [theta0]   : a priori. `null` → a priori plat (θ₀ = 0).
/// [precision0] : matrice P₀ de l'a priori. `null` → pas d'a priori.
/// [rho]      : pénalisation ridge.
/// [echelle]  : diviseur appliqué aux notes (10,0 → notes/10).
///
/// Lève [ArgumentError] si les entrées sont incohérentes. Ne devine jamais
/// une valeur manquante.
ResultatV6 estimerV6(
  List<List<List<double>>> notes,
  List<int> gagnants, {
  List<double>? theta0,
  List<List<double>>? precision0,
  double rho = 0.01,
  double echelle = 10.0,
  int iterationsMax = 200,
  double tolerance = 1e-12,
}) {
  if (notes.isEmpty) {
    throw ArgumentError('estimerV6 : aucune course fournie');
  }
  if (notes.length != gagnants.length) {
    throw ArgumentError(
        'estimerV6 : ${notes.length} courses pour ${gagnants.length} gagnants');
  }
  if (notes.first.isEmpty) throw ArgumentError('Course sans partant');
  final int k = notes.first.first.length;
  if ((theta0 != null && theta0.length != k) ||
      (precision0 != null && (precision0.length != k ||
          precision0.any((ligne) => ligne.length != k ||
              ligne.any((v) => !v.isFinite))))) {
    throw ArgumentError('Dimensions ou précision V6 invalides');
  }
  if (k == 0) throw ArgumentError('estimerV6 : vecteur de notes vide');
  for (int r = 0; r < notes.length; r++) {
    if (notes[r].isEmpty) {
      throw ArgumentError('estimerV6 : course $r sans partant');
    }
    for (final List<double> xi in notes[r]) {
      if (xi.length != k) {
        throw ArgumentError(
            'estimerV6 : course $r, vecteur de ${xi.length} notes au lieu de $k');
      }
    }
    if (gagnants[r] < 0 || gagnants[r] >= notes[r].length) {
      throw ArgumentError('estimerV6 : gagnant hors effectif course $r');
    }
  }
  if (!rho.isFinite || !echelle.isFinite || !tolerance.isFinite ||
      tolerance <= 0 || iterationsMax < 0 ||
      (theta0 != null && theta0.any((v) => !v.isFinite)) ||
      notes.any((c) => c.any((x) => x.any((v) => !v.isFinite)))) {
    throw ArgumentError('Entrées non finies ou paramètres de Newton invalides');
  }
  if (echelle <= 0) throw ArgumentError('estimerV6 : échelle doit être > 0');
  if (rho < 0) throw ArgumentError('estimerV6 : ρ ne peut pas être négatif');

  final int nPartants = notes.fold<int>(0, (int s, List<List<double>> c) => s + c.length);

  // ── 1. critères constants : variance nulle, θ non identifiable ───────────
  final List<int> constantes = <int>[];
  for (int a = 0; a < k; a++) {
    final double v0 = notes.first.first[a];
    bool constante = true;
    for (int r = 0; r < notes.length && constante; r++) {
      for (final List<double> xi in notes[r]) {
        if ((xi[a] - v0).abs() > 1e-9) {
          constante = false;
          break;
        }
      }
    }
    if (constante) constantes.add(a);
  }

  // ── 2. Newton amorti ────────────────────────────────────────────────────
  final List<double> th = <double>[
    for (int a = 0; a < k; a++) theta0 != null ? theta0[a] : 0.0,
  ];
  final List<double> thRef = List<double>.from(th);
  double objectif = _objectif(th, notes, gagnants, thRef, precision0, rho, echelle);
  double pasMax = double.infinity;
  bool pasAccepte = false;
  int it = 0;
  for (it = 1; it <= iterationsMax; it++) {
    final _Derivees d =
        _derivees(th, notes, gagnants, thRef, precision0, rho, echelle);
    final List<double> direction = _resoudre(d.hessienne, d.gradient);
    pasAccepte = false;
    if (!objectif.isFinite || direction.any((x) => !x.isFinite)) break;
    // Maximisation pénalisée. Un pas refusé ne peut modifier le dernier état.
    double alpha = 1.0;
    List<double>? candidat;
    double objCandidat = objectif;
    for (int h = 0; h < 40; h++) {
      candidat = <double>[for (int a = 0; a < k; a++) th[a] + alpha * direction[a]];
      objCandidat = _objectif(candidat, notes, gagnants, thRef, precision0, rho, echelle);
      if (objCandidat.isFinite && objCandidat >= objectif &&
          candidat.every((v) => v.isFinite)) {
        pasAccepte = true;
        break;
      }
      alpha *= 0.5;
    }
    if (!pasAccepte || candidat == null) break;
    pasMax = 0.0;
    for (int a = 0; a < k; a++) {
      pasMax = math.max(pasMax, (candidat[a] - th[a]).abs());
      th[a] = candidat[a];
    }
    objectif = objCandidat;
    if (pasMax < tolerance) break;
  }

  // ── 3. information observée, écarts-types, z ────────────────────────────
  final _Derivees finales =
      _derivees(th, notes, gagnants, thRef, precision0, rho, echelle);
  final List<List<double>> info = finales.hessienneSansPenalisation;
  final List<double> variances = _diagonaleInverse(info);
  final List<double> ecartType = <double>[];
  final List<double?> z = <double?>[];
  for (int a = 0; a < k; a++) {
    if (constantes.contains(a) || !variances[a].isFinite || variances[a] <= 1e-14) {
      ecartType.add(double.infinity);
      z.add(null);
    } else {
      final double s = math.sqrt(variances[a]);
      ecartType.add(s);
      z.add(s > 0 ? th[a] / s : null);
    }
  }

  return ResultatV6(
    theta: List<double>.unmodifiable(th),
    ecartType: List<double>.unmodifiable(ecartType),
    z: List<double?>.unmodifiable(z),
    information: info,
    poidsPositifs: poidsPositifsNormalises(th),
    criteresConstantes: List<int>.unmodifiable(constantes),
    iterations: it > iterationsMax ? iterationsMax : it,
    converge: pasAccepte && it <= iterationsMax &&
        pasMax < tolerance && pasMax < 1e-8 &&
        finales.gradient.every((v) => v.isFinite) &&
        info.every((ligne) => ligne.every((x) => x.isFinite)),
    penalisation: rho,
    nbCourses: notes.length,
    nbPartants: nPartants,
  );
}

// ── objectif et dérivées ────────────────────────────────────────────────────

double _objectif(
  List<double> th,
  List<List<List<double>>> notes,
  List<int> gagnants,
  List<double> thRef,
  List<List<double>>? precision,
  double rho,
  double echelle,
) {
  final int k = th.length;
  double v = 0.0;
  for (int r = 0; r < notes.length; r++) {
    final List<List<double>> x = notes[r];
    double mx = double.negativeInfinity;
    final List<double> u = List<double>.filled(x.length, 0.0);
    for (int i = 0; i < x.length; i++) {
      double s = 0.0;
      for (int a = 0; a < k; a++) {
        s += th[a] * x[i][a] / echelle;
      }
      u[i] = s;
      if (s > mx) mx = s;
    }
    double se = 0.0;
    for (int i = 0; i < x.length; i++) {
      se += math.exp(u[i] - mx);
    }
    double ug = 0.0;
    for (int a = 0; a < k; a++) {
      ug += th[a] * x[gagnants[r]][a] / echelle;
    }
    v += ug - (mx + math.log(se));
  }
  // pénalisation ridge et a priori
  for (int a = 0; a < k; a++) {
    v -= 0.5 * rho * th[a] * th[a];
  }
  if (precision != null) {
    for (int a = 0; a < k; a++) {
      double s = 0.0;
      for (int b = 0; b < k; b++) {
        s += precision[a][b] * (th[b] - thRef[b]);
      }
      v -= 0.5 * (th[a] - thRef[a]) * s;
    }
  }
  return v;
}

class _Derivees {
  _Derivees(this.gradient, this.hessienne, this.hessienneSansPenalisation);
  final List<double> gradient;
  final List<List<double>> hessienne;
  final List<List<double>> hessienneSansPenalisation;
}

_Derivees _derivees(
  List<double> th,
  List<List<List<double>>> notes,
  List<int> gagnants,
  List<double> thRef,
  List<List<double>>? precision,
  double rho,
  double echelle,
) {
  final int k = th.length;
  final List<double> g = List<double>.filled(k, 0.0);
  final List<List<double>> h = <List<double>>[
    for (int a = 0; a < k; a++) List<double>.filled(k, 0.0),
  ];
  final List<double> xbar = List<double>.filled(k, 0.0);
  for (int r = 0; r < notes.length; r++) {
    final List<List<double>> x = notes[r];
    final List<double> u = List<double>.filled(x.length, 0.0);
    double mx = double.negativeInfinity;
    for (int i = 0; i < x.length; i++) {
      double s = 0.0;
      for (int a = 0; a < k; a++) {
        s += th[a] * x[i][a] / echelle;
      }
      u[i] = s;
      if (s > mx) mx = s;
    }
    double se = 0.0;
    for (int i = 0; i < x.length; i++) {
      se += math.exp(u[i] - mx);
    }
    // espérance de x sous le modèle
    for (int a = 0; a < k; a++) {
      xbar[a] = 0.0;
    }
    for (int i = 0; i < x.length; i++) {
      final double pi = math.exp(u[i] - mx) / se;
      for (int a = 0; a < k; a++) {
        xbar[a] += pi * x[i][a] / echelle;
      }
    }
    for (int a = 0; a < k; a++) {
      g[a] += x[gagnants[r]][a] / echelle - xbar[a];
      for (int b = 0; b < k; b++) {
        h[a][b] -= xbar[a] * xbar[b];
      }
    }
    // E[x x']
    for (int i = 0; i < x.length; i++) {
      final double pi = math.exp(u[i] - mx) / se;
      for (int a = 0; a < k; a++) {
        final double xa = x[i][a] / echelle;
        for (int b = 0; b < k; b++) {
          h[a][b] += pi * xa * x[i][b] / echelle;
        }
      }
    }
  }
  final List<List<double>> hSans = <List<double>>[
    for (int a = 0; a < k; a++) List<double>.from(h[a]),
  ];
  final List<List<double>> hAvec = <List<double>>[
    for (int a = 0; a < k; a++) List<double>.from(h[a]),
  ];
  for (int a = 0; a < k; a++) {
    g[a] -= rho * th[a];
    hAvec[a][a] += rho;
  }
  if (precision != null) {
    for (int a = 0; a < k; a++) {
      double s = 0.0;
      for (int b = 0; b < k; b++) {
        s += precision[a][b] * (th[b] - thRef[b]);
      }
      g[a] -= s;
      for (int b = 0; b < k; b++) {
        hAvec[a][b] += precision[a][b];
      }
    }
  }
  return _Derivees(g, hAvec, hSans);
}

/// Diagonale de l'inverse d'une matrice symétrique définie positive.
/// Utilise une élimination de Gauss-Jordan sur [info | I] ; les critères
/// constants produisent une ligne nulle, donc une variance infinie.
///
/// ★★ DÉFAUT CORRIGÉ (chantier 56, mesuré) — σ = 1,0 N'ÉTAIT PAS UNE
///    INCERTITUDE, C'ÉTAIT LA DIAGONALE DE L'IDENTITÉ.
///    La version précédente, sur un pivot nul, exécutait `continue` SANS
///    marquer la ligne. Or le membre droit `[info | I]` contient la matrice
///    identité : pour toute colonne non éliminée, `m[i][n + i]` restait à
///    **1.0**. La variance publiée valait donc 1,0 ⇒ σ = sqrt(1,0) = 1,0
///    EXACTEMENT, et `z = θ / 1,0 = θ` — un Wald d'apparence parfaitement
///    valide pour un coefficient **non identifiable**.
///    MESURE (corpus colinéaire, 19 colonnes affines du numéro de cheval) :
///      rang de I(θ̂) = 1/19 ⇒ MATRICE SINGULIÈRE
///      σ == 1,0 exactement sur 18/19 critères, σ = 15,9 sur le 1er,
///      0 infini — alors que la réponse correcte est ∞ sur les 19.
///    TÉMOIN (corpus bien conditionné, rang 19/19) : σ fini 19/19,
///      JAMAIS 1,0 exact, σ ≈ 0,042. Le défaut ne se manifeste donc que
///      lorsque l'information est effectivement déficiente — c'est-à-dire
///      précisément dans le cas où σ doit valoir ∞.
///    CORRECTIF : les colonnes dont le pivot est NUL sont des directions
///    non identifiables. On ne les « saute » plus en laissant 1,0 sur la
///    diagonale — on leu affecte une variance INFINIE, que l'appelant
///    convertit en σ = ∞ et z = null (jamais 0). Les autres coordonnées,
///    elles, restent estimables par pivotement : leur variance est celle que
///    l'élimination a réellement produite.
///
///    PORTÉE EXACTE DU CORRECTIF — MESURÉE, PAS ÉLARGIE.
///    Le seuil reste ABSOLU (1e-300), comme la référence numpy : la fixture
///    officielle a `lambda_min = -1,49e-14` pour une information ≈ 10², soit
///    1,5e-16 RELATIF — numpy l'inverse et publie 16 σ finis
///    (0,059 … 0,419), que Dart reproduit à 5e-13 relatif. Un seuil RELATIF
///    a été essayé puis REJETÉ : il déclarait cette fixture singulière et
///    rendait σ infini sur 19/19, en désaccord avec la référence.
///    Premier correctif essayé puis REJETÉ lui aussi : renvoyer l'infini sur
///    les n positions dès qu'UN pivot est nul. Trop brutal — sur la fixture,
///    il annulait `cote` (σ = 0,1146 attendu) alors que seul un autre
///    critère était concerné. On ne touche donc QUE les coordonnées dont le
///    pivot est nul.
List<double> _diagonaleInverse(List<List<double>> a) {
  final int n = a.length;
  final List<List<double>> m = <List<double>>[
    for (int i = 0; i < n; i++)
      <double>[...a[i], for (int j = 0; j < n; j++) i == j ? 1.0 : 0.0],
  ];
  // Colonnes dont le pivot s'est révélé nul ⇒ variance infinie.
  final Set<int> nonIdentifiables = <int>{};
  for (int c = 0; c < n; c++) {
    int piv = c;
    for (int r = c + 1; r < n; r++) {
      if (m[r][c].abs() > m[piv][c].abs()) piv = r;
    }
    if (m[piv][c].abs() < 1e-300) {
      // Direction non identifiable : on la MARQUE. Sans ce marquage, la
      // diagonale de la matrice identité (membre droit) restait à 1,0 et
      // produisait σ = 1,0 exactement — mesuré sur 18/19 critères d'un
      // corpus colinéaire.
      nonIdentifiables.add(c);
      continue;
    }
    final List<double> tmp = m[c];
    m[c] = m[piv];
    m[piv] = tmp;
    final double p = m[c][c];
    for (int j = 0; j < 2 * n; j++) {
      m[c][j] /= p;
    }
    for (int r = 0; r < n; r++) {
      if (r == c) continue;
      final double f = m[r][c];
      if (f == 0.0) continue;
      for (int j = 0; j < 2 * n; j++) {
        m[r][j] -= f * m[c][j];
      }
    }
  }
  final List<double> diag = <double>[];
  for (int i = 0; i < n; i++) {
    diag.add(nonIdentifiables.contains(i) ? double.infinity : m[i][n + i]);
  }
  return diag;
}

/// Poids bruts tirés des coefficients : parties positives, somme 1.
/// ⚠️ À projeter ensuite par `IaPoidsAdaptatifs.projeter`.
List<double> poidsPositifsNormalises(List<double> coefficients) {
  final List<double> t = <double>[
    for (final double c in coefficients) c > 0 ? c : 0.0,
  ];
  final double s = t.fold<double>(0.0, (double a, double b) => a + b);
  if (s <= 0) return List<double>.filled(coefficients.length, 0.0);
  return <double>[for (final double v in t) v / s];
}

/// Résolution d'un système linéaire par Gauss avec pivot partiel.
List<double> _resoudre(List<List<double>> a, List<double> b) {
  final int n = b.length;
  final List<List<double>> m = <List<double>>[
    for (int i = 0; i < n; i++) <double>[...a[i], b[i]],
  ];
  for (int c = 0; c < n; c++) {
    int piv = c;
    for (int r = c + 1; r < n; r++) {
      if (m[r][c].abs() > m[piv][c].abs()) piv = r;
    }
    if (m[piv][c].abs() < 1e-300) continue;
    final List<double> tmp = m[c];
    m[c] = m[piv];
    m[piv] = tmp;
    for (int r = c + 1; r < n; r++) {
      final double f = m[r][c] / m[c][c];
      for (int j = c; j <= n; j++) {
        m[r][j] -= f * m[c][j];
      }
    }
  }
  final List<double> x = List<double>.filled(n, 0.0);
  for (int i = n - 1; i >= 0; i--) {
    double s = m[i][n];
    for (int j = i + 1; j < n; j++) {
      s -= m[i][j] * x[j];
    }
    x[i] = m[i][i].abs() < 1e-300 ? 0.0 : s / m[i][i];
  }
  return x;
}
