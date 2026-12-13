// É10 renforcée — verdict du Simple Placé (règlement, l. 1251-1258, 1270-1273).
//   VP-01  2 places de 4 à 7 inscrits, 3 places à partir de 8 ;
//   VP-02  les non-partants comptent parmi les inscrits ;
//   VP-03  dead-heat : rangs 1, 1, 3 ; les chevaux CLASSÉS aux places payées ;
//   VP-04  cheval absent de l'arrivée : jamais placé ;
//   VP-05  nombre d'inscrits manquant : borné par les chevaux classés.
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/verdict_simple_place.dart';

void main() {
  bool place(int n, List<int> a, int inscrits, {List<List<int>>? g}) =>
      estClassePlaceSimplePlace(
          numero: n, arrivee: a, groupes: g, nbInscrits: inscrits);

  test('VP-01 — 2 places de 4 à 7 inscrits, 3 à partir de 8', () {
    const a7 = [4, 2, 7, 1, 3, 5, 6];
    expect(place(4, a7, 7), isTrue);
    expect(place(2, a7, 7), isTrue);
    expect(place(7, a7, 7), isFalse, reason: '3e sur 7 inscrits : non payé');
    const a8 = [4, 2, 7, 1, 3, 5, 6, 8];
    expect(place(7, a8, 8), isTrue, reason: '3e sur 8 inscrits : payé');
    expect(place(1, a8, 8), isFalse);
    for (final n in [4, 5, 6, 7]) {
      expect(place(7, a7.take(n).toList(), n), isFalse, reason: '$n inscrits');
    }
  });

  test('VP-02 — un non-partant reste un inscrit', () {
    // 7 chevaux classés, 8 inscrits : trois places.
    expect(place(7, const [4, 2, 7, 1, 3, 5, 6], 8), isTrue);
  });

  test('VP-03 — dead-heat', () {
    // Deux premiers ex æquo, 8 inscrits : rangs 1, 1, 3, 4…
    const g = [
      [4, 2],
      [7],
      [1],
      [3],
      [5],
      [6],
      [8]
    ];
    const a = [4, 2, 7, 1, 3, 5, 6, 8];
    expect(rangOfficielDansArrivee(numero: 2, arrivee: a, groupes: g), 1);
    expect(rangOfficielDansArrivee(numero: 7, arrivee: a, groupes: g), 3);
    expect(rangOfficielDansArrivee(numero: 1, arrivee: a, groupes: g), 4);
    expect(place(7, a, 8, g: g), isTrue);
    expect(place(1, a, 8, g: g), isFalse);
    // Troisièmes ex æquo, 8 inscrits : les deux sont classés troisièmes.
    const g3 = [
      [4],
      [2],
      [7, 1],
      [3],
      [5],
      [6],
      [8]
    ];
    expect(place(7, a, 8, g: g3), isTrue);
    expect(place(1, a, 8, g: g3), isTrue,
        reason: 'la liste plate le rangerait 4e ; les groupes disent 3e');
    expect(place(3, a, 8, g: g3), isFalse);
    // 7 inscrits, deuxièmes ex æquo : les deux sont payés, le suivant non.
    const g7 = [
      [4],
      [2, 7],
      [1],
      [3],
      [5],
      [6]
    ];
    const a7 = [4, 2, 7, 1, 3, 5, 6];
    expect(place(7, a7, 7, g: g7), isTrue);
    expect(place(1, a7, 7, g: g7), isFalse);
  });

  test('VP-04 — cheval absent de l\'arrivée', () {
    expect(place(9, const [4, 2, 7], 10), isFalse);
    expect(rangOfficielDansArrivee(numero: 9, arrivee: const [4, 2, 7]), isNull);
    expect(place(9, const [], 10), isFalse);
  });

  test('VP-05 — inscrits manquants : borne par les chevaux classés', () {
    // Inscrits inconnus (0) mais 9 chevaux classés : au moins 9 inscrits.
    expect(place(7, const [4, 2, 7, 1, 3, 5, 6, 8, 9], 0), isTrue);
    // Inscrits inconnus et 5 classés : on ne peut affirmer que 2 places.
    expect(place(7, const [4, 2, 7, 1, 3], 0), isFalse);
  });
}
