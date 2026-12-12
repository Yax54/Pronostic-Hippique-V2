// ═══════════════════════════════════════════════════════════════════════════
//  PC-09 (12/12/2026) — INTERVALLE DE WILSON POUR UNE PROPORTION
// ═══════════════════════════════════════════════════════════════════════════
//
//  À QUOI IL S'APPLIQUE : à une PROPORTION, c'est-à-dire `succes` réussites
//  parmi `effectif` essais binaires (une course est « meilleure » ou ne l'est
//  pas). Il dit dans quelle plage se trouve vraisemblablement la proportion
//  réelle, compte tenu du nombre de courses observées.
//
//  À QUOI IL NE S'APPLIQUE PAS : à une moyenne de rangs, à un ROI, à une
//  somme de gains, à un score. Ce ne sont pas des proportions d'essais
//  binaires ; leur appliquer cette formule produirait un intervalle faux.
//
//  POURQUOI WILSON ET NON « p ± 1,96·√(p(1−p)/n) » : cette dernière rend un
//  intervalle de largeur NULLE quand p vaut 0 ou 1 (« 3 sur 3 : 100 % ± 0 »),
//  ce qui affiche une certitude sur trois courses. Wilson reste dans [0 ; 1]
//  et garde une largeur honnête aux petits effectifs.
//
//  ⚠️ HYPOTHÈSE : essais indépendants. Des courses d'une même réunion ne le
//     sont pas tout à fait ; l'intervalle est donc un ordre de grandeur de
//     l'incertitude d'échantillonnage, pas une garantie.

import 'dart:math' as math;

/// Quantile bilatéral à 95 % de la loi normale.
const double kZ95 = 1.959963984540054;

class IntervalleProportion {
  const IntervalleProportion({
    required this.succes,
    required this.effectif,
    required this.bas,
    required this.haut,
  });

  final int succes;
  final int effectif;

  /// Bornes, dans [0 ; 1].
  final double bas;
  final double haut;

  double get proportion => succes / effectif;
  double get largeur => haut - bas;
}

/// Intervalle de Wilson de `succes / effectif`. `null` si la proportion
/// n'existe pas (effectif nul ou négatif) ou si les comptes sont incohérents
/// (`succes` négatif ou supérieur à `effectif`) : aucun intervalle n'est
/// alors inventé.
IntervalleProportion? intervalleWilson(int succes, int effectif,
    {double z = kZ95}) {
  if (effectif <= 0 || succes < 0 || succes > effectif) return null;
  if (!(z > 0) || !z.isFinite) return null;
  final double n = effectif.toDouble();
  final double p = succes / n;
  final double z2 = z * z;
  final double denom = 1 + z2 / n;
  final double centre = (p + z2 / (2 * n)) / denom;
  final double demi =
      z * math.sqrt(p * (1 - p) / n + z2 / (4 * n * n)) / denom;
  return IntervalleProportion(
    succes: succes,
    effectif: effectif,
    bas: math.max(0.0, centre - demi),
    haut: math.min(1.0, centre + demi),
  );
}
