// ═══════════════════════════════════════════════════════════════════════════
//  VARIANTES MATHÉMATIQUES ISOLÉES — NON BRANCHÉES
//
//  Fonctions PURES issues de la recherche consignée dans
//  `docs/RECHERCHE_MATHEMATIQUE_CHANTIER56.md`. Aucune n'est appelée par le
//  moteur, la mémoire IA, l'apprentissage ou un écran : elles ne changent
//  aucun pronostic, aucun poids, aucun seuil. Leur branchement relève des
//  arbitrages listés au §16 de ce document.
//
//  Aucun état, aucune écriture, aucune dépendance à l'horloge.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:math' as math;

/// β estimé par maximum de vraisemblance sur 1 687 courses (01/10 → 17/11/2026),
/// poids par défaut. Constante DATÉE : à réestimer hors production si les
/// poids ou les critères changent (§3 du document).
const double kBetaSoftmaxRecherche20261213 = 0.0620;

/// Probabilité de victoire de chaque partant : `exp(β·C) / Σ exp(β·C)`.
///
/// Monotone en `C` (le classement est inchangé), somme à 1 dans la course,
/// invariante par translation des scores. Rend une table vide si [scoresBruts]
/// est vide.
Map<String, double> probabilitesVictoire(
  Map<String, double> scoresBruts, {
  double beta = kBetaSoftmaxRecherche20261213,
}) {
  if (scoresBruts.isEmpty) return <String, double>{};
  final double maxS = scoresBruts.values.reduce(math.max);
  double somme = 0.0;
  final Map<String, double> e = <String, double>{};
  scoresBruts.forEach((String k, double v) {
    final double x = math.exp(beta * (v - maxS));
    e[k] = x;
    somme += x;
  });
  return <String, double>{for (final String k in e.keys) k: e[k]! / somme};
}

/// Probabilité d'être dans les [nbPlaces] premiers (1, 2 ou 3), modèle de
/// Harville, à partir des probabilités de victoire [p] (somme 1).
///
/// ⚠️ Mesuré trop optimiste pour les favoris (80,7 % prévus, 64,3 % payés,
/// §7) : à corriger avant tout usage décisionnel.
List<double> probabilitesPaiementPlace(List<double> p, int nbPlaces) {
  final int n = p.length;
  final List<double> out = List<double>.filled(n, 0.0);
  if (nbPlaces < 1) return out;
  for (int i = 0; i < n; i++) {
    double v = p[i];
    if (nbPlaces >= 2) {
      for (int j = 0; j < n; j++) {
        if (j == i || p[j] >= 1.0) continue;
        v += p[j] * p[i] / (1.0 - p[j]);
      }
    }
    if (nbPlaces >= 3) {
      for (int j = 0; j < n; j++) {
        if (j == i || p[j] >= 1.0) continue;
        for (int l = 0; l < n; l++) {
          if (l == i || l == j) continue;
          final double reste = 1.0 - p[j] - p[l];
          if (reste <= 0.0) continue;
          v += p[j] * p[l] / (1.0 - p[j]) * p[i] / reste;
        }
      }
    }
    out[i] = v.clamp(0.0, 1.0);
  }
  return out;
}

/// Position rendue pour un incident (arrêté, disqualifié, tombé).
const int kPositionIncidentMusique = 99;

/// Variante V-M3 de la lecture de la musique (§6.1).
///
/// Différences avec `_parserMusique` : les suffixes d'obstacle `s`, `c`, `o`
/// sont lus ; `T` et `R` comptent comme incidents ; le jeton `0` (arrivé
/// au-delà de la 9ᵉ place) rend la position 10 au lieu d'être ignoré.
/// Les parenthèses d'année restent ignorées.
List<int> positionsMusiqueVariante(String musique) {
  if (musique.isEmpty) return <int>[];
  final RegExp jeton = RegExp(
    r'(\()|(\))|([AaTtRr][amhpsco])|([Dd][abmhpsco])|([Bb][amhpsco])|'
    r'(0[amhpsco])|(1\d[amhpsco]|[2-9]\d[amhpsco]|[1-9][amhpsco])',
  );
  bool dansParentheses = false;
  final List<int> out = <int>[];
  for (final RegExpMatch m in jeton.allMatches(musique)) {
    if (m.group(1) != null) {
      dansParentheses = true;
      continue;
    }
    if (m.group(2) != null) {
      dansParentheses = false;
      continue;
    }
    if (dansParentheses) continue;
    if (m.group(6) != null) {
      out.add(10);
    } else if (m.group(3) != null || m.group(4) != null || m.group(5) != null) {
      out.add(kPositionIncidentMusique);
    } else if (m.group(7) != null) {
      final String brut = m.group(7)!;
      out.add(int.parse(brut.substring(0, brut.length - 1)));
    }
  }
  return out;
}

/// Variante V-E1 de la note ELO (§6.2) : même pente que la formule actuelle
/// (1 point pour 8 points de rating), point neutre à la valeur initiale 1 500.
/// Un cheval sans note ([rating] ≤ 0) vaut 50.
double noteEloCentree(double rating) {
  if (rating <= 0) return 50.0;
  return (50.0 + (rating - 1500.0) / 8.0).clamp(0.0, 100.0);
}

/// Verdict « dans les places payées du Simple Placé » quand le nombre
/// d'inscrits peut manquer (§11).
///
/// - inscrits connus : 2 places de 4 à 7 inscrits, 3 à partir de 8 ;
/// - inscrits inconnus et au moins 8 partants analysés : 3 places (les
///   inscrits sont au moins aussi nombreux que les partants analysés) ;
/// - sinon `null` : aucun verdict, jamais de repli sur « rang ≤ 3 ».
///
/// [rang] nul = cheval absent de l'arrivée (perdant, sauf non-partant, que
/// l'appelant doit avoir écarté).
bool? verdictPlaceAvecEffectifInconnu({
  required int? rang,
  required int? nbInscrits,
  required int nbPartantsAnalyses,
}) {
  final int places;
  if (nbInscrits != null) {
    if (nbInscrits < 4) return null;
    places = nbInscrits >= 8 ? 3 : 2;
  } else if (nbPartantsAnalyses >= 8) {
    places = 3;
  } else {
    return null;
  }
  if (rang == null || rang <= 0) return false;
  return rang <= places;
}

/// Effectif de courses nécessaire pour établir, par comparaison appariée, un
/// écart [delta] de taux entre deux réglages qui diffèrent sur une part
/// [partDiscordante] des courses (80 % de puissance, 5 % bilatéral) : §13.
double effectifMinimalComparaison({
  required double partDiscordante,
  required double delta,
}) =>
    7.85 * partDiscordante / (delta * delta);

/// Variante V6 (§10.2) : coefficients du logit conditionnel pénalisé,
/// `argmax Σ [θ·x_gagnant − ln Σ_j exp(θ·x_j)] − (ρ/2)·‖θ‖²`.
///
/// [notes] : par course, par partant, le vecteur des notes (même longueur
/// partout). [gagnants] : indice du gagnant dans chaque course. Méthode de
/// Newton depuis zéro ; la fonction est concave, l'optimum est unique.
List<double> estimerCoefficientsParVraisemblance(
  List<List<List<double>>> notes,
  List<int> gagnants, {
  double rho = 0.01,
  int iterationsMax = 100,
}) {
  if (notes.isEmpty) return <double>[];
  final int k = notes.first.first.length;
  final List<double> theta = List<double>.filled(k, 0.0);
  for (int it = 0; it < iterationsMax; it++) {
    final List<double> g = <double>[for (int a = 0; a < k; a++) -rho * theta[a]];
    final List<List<double>> h = <List<double>>[
      for (int a = 0; a < k; a++)
        <double>[for (int b = 0; b < k; b++) a == b ? rho : 0.0],
    ];
    for (int r = 0; r < notes.length; r++) {
      final List<List<double>> x = notes[r];
      final List<double> u = <double>[
        for (final List<double> xi in x)
          <double>[for (int a = 0; a < k; a++) theta[a] * xi[a]]
              .fold<double>(0.0, (double s, double v) => s + v),
      ];
      final double mx = u.reduce(math.max);
      final List<double> e = <double>[for (final double v in u) math.exp(v - mx)];
      final double se = e.fold<double>(0.0, (double s, double v) => s + v);
      final List<double> moy = List<double>.filled(k, 0.0);
      for (int i = 0; i < x.length; i++) {
        final double pi = e[i] / se;
        for (int a = 0; a < k; a++) {
          moy[a] += pi * x[i][a];
          for (int b = 0; b < k; b++) {
            h[a][b] += pi * x[i][a] * x[i][b];
          }
        }
      }
      for (int a = 0; a < k; a++) {
        g[a] += x[gagnants[r]][a] - moy[a];
        for (int b = 0; b < k; b++) {
          h[a][b] -= moy[a] * moy[b];
        }
      }
    }
    final List<double> pas = _resoudre(h, g);
    double plusGrand = 0.0;
    for (int a = 0; a < k; a++) {
      theta[a] += pas[a];
      plusGrand = math.max(plusGrand, pas[a].abs());
    }
    if (plusGrand < 1e-9) break;
  }
  return theta;
}

/// Poids bruts tirés des coefficients : parties positives, ramenées à une
/// somme de 1. ⚠️ Ce ne sont PAS les poids de production : la projection
/// `IaPoidsAdaptatifs.projeter` (bornes, parts base/enrichie) reste à
/// appliquer par l'appelant.
List<double> poidsPositifsNormalises(List<double> coefficients) {
  final List<double> t = <double>[for (final double c in coefficients) c > 0 ? c : 0.0];
  final double s = t.fold<double>(0.0, (double a, double b) => a + b);
  if (s <= 0) return List<double>.filled(coefficients.length, 0.0);
  return <double>[for (final double v in t) v / s];
}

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
    x[i] = s / m[i][i];
  }
  return x;
}
