// É10 renforcée — NA-19 (PC-08) : probabilités implicites du marché.
//
// Ce que ces tests établissent :
//   PM-01  Σ p_i = 1 après renormalisation, et p_i < 1/cote_i (le prélèvement
//          est retiré) ;
//   PM-02  cas calculé à la main ;
//   PM-03  champ incomplet, incohérent ou trop petit → aucune probabilité ;
//   PM-04  Harville, ordre exact : valeur à la main, facteurs > 1 ;
//   PM-05  Σ sur tous les ordres = 1 ; « tous dans les k premiers » = Σ des
//          ordres correspondants (énumération indépendante) ;
//   PM-06  bornes : k = effectif → 1 ; sélection plus grande que k → 0 ;
//   PM-07  monotonie : top 3 ≥ top 2 ≥ gagnant ;
//   PM-08  l'ancien calcul (1/cote ; p1 × 0,75·p2 × 0,55·p3) est contredit ;
//   PM-09  nombre de places payées au Simple Placé (règlement) ;
//   PM-10  libellés : inconnue, < 1 %, décimale, entier.
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/utils/probabilites_marche.dart';

/// Toutes les permutations de [k] éléments parmi [src] (énumération naïve,
/// indépendante de l'algorithme testé).
List<List<String>> arrangements(List<String> src, int k) {
  if (k == 0) return [<String>[]];
  final out = <List<String>>[];
  for (final x in src) {
    final reste = src.where((e) => e != x).toList();
    for (final suite in arrangements(reste, k - 1)) {
      out.add([x, ...suite]);
    }
  }
  return out;
}

void main() {
  // Champ de 5 chevaux, Σ (1/c) = 0,5 + 0,25 + 0,2 + 0,125 + 0,1 = 1,175.
  const cotes = <String, double?>{
    '1': 2.0,
    '2': 4.0,
    '3': 5.0,
    '4': 8.0,
    '5': 10.0,
  };

  test('PM-01 — la somme vaut 1 et chaque probabilité est sous 1/cote', () {
    final l = lireChampMarche(cotes);
    expect(l.exploitable, isTrue);
    final c = l.champ!;
    expect(c.sommeInverses, closeTo(1.175, 1e-12));
    var somme = 0.0;
    for (final n in c.numeros) {
      final p = c.gagnant(n)!;
      somme += p;
      expect(p, lessThan(1.0 / cotes[n]!),
          reason: 'sans renormalisation la probabilité est surestimée');
    }
    expect(somme, closeTo(1.0, 1e-12));
    expect(c.tauxRetourImplicite, closeTo(1 / 1.175, 1e-12));
    expect(c.prelevementImplicite, closeTo(1 - 1 / 1.175, 1e-12));
  });

  test('PM-02 — valeurs calculées à la main', () {
    final c = lireChampMarche(cotes).champ!;
    expect(c.gagnant('1'), closeTo(0.5 / 1.175, 1e-12)); // 0,42553…
    expect(c.gagnant('5'), closeTo(0.1 / 1.175, 1e-12)); // 0,08510…
    expect(c.gagnant('9'), isNull, reason: 'cheval hors champ');
  });

  test('PM-03 — champ inexploitable : aucune probabilité, motif déclaré', () {
    expect(lireChampMarche({'1': 2.0}).motif,
        MotifChampMarche.effectifInsuffisant);
    expect(lireChampMarche({'1': 2.0, '2': null, '3': 4.0}).motif,
        MotifChampMarche.champIncomplet);
    expect(lireChampMarche({'1': 2.0, '2': 1.0}).motif,
        MotifChampMarche.champIncomplet,
        reason: 'une cote de 1 ou moins n\'est pas une cote');
    expect(lireChampMarche({'1': 2.0, '2': double.nan}).motif,
        MotifChampMarche.champIncomplet);
    // Σ (1/c) = 0,2 + 0,1 = 0,3 < 1 : pas un marché complet.
    final l = lireChampMarche({'1': 5.0, '2': 10.0});
    expect(l.motif, MotifChampMarche.cotesIncoherentes);
    expect(l.champ, isNull);
  });

  test('PM-04 — Harville, ordre exact : à la main, facteurs supérieurs à 1',
      () {
    final c = lireChampMarche(cotes).champ!;
    final p1 = 0.5 / 1.175, p2 = 0.25 / 1.175, p3 = 0.2 / 1.175;
    final attendu = p1 * (p2 / (1 - p1)) * (p3 / (1 - p1 - p2));
    expect(c.ordreExact(['1', '2', '3']), closeTo(attendu, 1e-12));
    // Les facteurs appliqués à p2 et p3 valent 1/(1−p1) et 1/(1−p1−p2) : > 1.
    expect(1 / (1 - p1), greaterThan(1.0));
    expect(1 / (1 - p1 - p2), greaterThan(1.0));
    expect(c.ordreExact(['1', '1']), isNull, reason: 'numéro répété');
    expect(c.ordreExact(['1', '9']), isNull, reason: 'numéro inconnu');
    expect(c.ordreExact([]), isNull);
  });

  test('PM-05 — cohérence avec une énumération indépendante', () {
    final c = lireChampMarche(cotes).champ!;
    final nums = c.numeros.toList();

    // Σ sur tous les ordres complets = 1.
    var total = 0.0;
    for (final o in arrangements(nums, 5)) {
      total += c.ordreExact(o)!;
    }
    expect(total, closeTo(1.0, 1e-9));

    // « 1, 2 et 3 dans les trois premiers » = Σ des 6 ordres.
    var s3 = 0.0;
    for (final o in arrangements(['1', '2', '3'], 3)) {
      s3 += c.ordreExact(o)!;
    }
    expect(c.tousDansLesPremiers(['1', '2', '3'], 3), closeTo(s3, 1e-12));

    // « le 4 dans les trois premiers » = Σ des triplets ordonnés contenant 4.
    var place = 0.0;
    for (final o in arrangements(nums, 3)) {
      if (o.contains('4')) place += c.ordreExact(o)!;
    }
    expect(c.tousDansLesPremiers(['4'], 3), closeTo(place, 1e-12));

    // « 2 et 5 dans les trois premiers » (Couplé Placé).
    var cp = 0.0;
    for (final o in arrangements(nums, 3)) {
      if (o.contains('2') && o.contains('5')) cp += c.ordreExact(o)!;
    }
    expect(c.tousDansLesPremiers(['2', '5'], 3), closeTo(cp, 1e-12));

    // k = 1 : le gagnant.
    expect(c.tousDansLesPremiers(['3'], 1), closeTo(c.gagnant('3')!, 1e-12));
  });

  test('PM-06 — bornes', () {
    final c = lireChampMarche(cotes).champ!;
    expect(c.tousDansLesPremiers(['1', '2'], 5), closeTo(1.0, 1e-9),
        reason: 'tous les chevaux sont dans les 5 premiers d\'un champ de 5');
    expect(c.tousDansLesPremiers(['1', '2'], 9), closeTo(1.0, 1e-9),
        reason: 'k borné à l\'effectif');
    expect(c.tousDansLesPremiers(['1', '2', '3'], 2), 0.0,
        reason: 'trois chevaux ne tiennent pas dans deux places');
    expect(c.tousDansLesPremiers(['1'], 0), isNull);
    expect(c.tousDansLesPremiers(['1', '1'], 3), isNull);
    expect(c.tousDansLesPremiers(['9'], 3), isNull);
  });

  test('PM-07 — monotonie : top 3 ≥ top 2 ≥ gagnant', () {
    final c = lireChampMarche(cotes).champ!;
    for (final n in c.numeros) {
      final g = c.gagnant(n)!;
      final t2 = c.tousDansLesPremiers([n], 2)!;
      final t3 = c.tousDansLesPremiers([n], 3)!;
      expect(t2, greaterThan(g));
      expect(t3, greaterThan(t2));
      expect(t3, lessThanOrEqualTo(1.0));
    }
    // Σ des probabilités de place à k rangs = k (chaque rang a un occupant).
    var s = 0.0;
    for (final n in c.numeros) {
      s += c.tousDansLesPremiers([n], 3)!;
    }
    expect(s, closeTo(3.0, 1e-9));
  });

  test('PM-08 — l\'ancien calcul est contredit par le modèle publié', () {
    final c = lireChampMarche(cotes).champ!;
    // Ancien tiercé : p1 × 0,75·p2 × 0,55·p3 sur les 1/cote bruts, présenté
    // comme la probabilité de réussite du tiercé.
    const ancien = 0.5 * (0.25 * 0.75) * (0.2 * 0.55); // 0,0103125
    final ordre = c.ordreExact(['1', '2', '3'])!;
    final desordre = c.tousDansLesPremiers(['1', '2', '3'], 3)!;
    expect(ordre, greaterThan(ancien),
        reason: 'Harville multiplie par des facteurs > 1, l\'ancien code par '
            '0,75 et 0,55');
    expect(desordre, greaterThan(ordre));
    // Ancien simple gagnant : 1/cote = 0,5 pour le favori ; renormalisé 0,4255.
    expect(c.gagnant('1')!, lessThan(0.5));
  });

  test('PM-09 — places payées au Simple Placé', () {
    for (final n in [4, 5, 6, 7]) {
      expect(placesPayeesSimplePlace(n), 2, reason: '$n inscrits');
    }
    for (final n in [8, 9, 16, 20]) {
      expect(placesPayeesSimplePlace(n), 3, reason: '$n inscrits');
    }
  });

  test('PM-10 — libellés', () {
    expect(libelleProbabiliteMarche(null), 'probabilité inconnue');
    expect(libelleProbabiliteMarche(double.nan), 'probabilité inconnue');
    expect(libelleProbabiliteMarche(1.2), 'probabilité inconnue',
        reason: 'une valeur hors [0 ; 1] n\'est pas une fraction');
    expect(libelleProbabiliteMarche(0.004), 'marché < 1 %');
    expect(libelleProbabiliteMarche(0.0), 'marché < 1 %');
    expect(libelleProbabiliteMarche(0.0851), 'marché ≈ 8,5 %');
    expect(libelleProbabiliteMarche(0.4255), 'marché ≈ 43 %');
  });
}
