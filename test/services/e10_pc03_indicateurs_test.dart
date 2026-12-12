// É10 renforcée — PC-03 : indicateurs de classement (NA-01, NA-09, NA-15).
// La sonde S1 de l'expertise du 12/12/2026 devient une assertion.
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show inMemoryDatabasePath;
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';

List<ZtPartant> champ(List<int> l) => <ZtPartant>[
      for (final int n in l)
        ZtPartant(
            numero: '$n', nom: 'C$n', driver: '', entraineur: '',
            proprietaire: '', gains: '', record: '', musique: '', cote: '',
            ageSexe: ''),
    ];

void main() {
  final st =
      StatistiquesComparatives(depot: DepotSqlite(chemin: inMemoryDatabasePath));
  final List<List<int>> complete = <List<int>>[
    for (int i = 1; i <= 10; i++) <int>[i],
  ];
  final exact = champ(<int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
  final inverse = champ(<int>[10, 9, 8, 7, 6, 5, 4, 3, 2, 1]);

  test('NA-01 — arrivée complète : exact = 1, inversé = 0, à chaque profondeur',
      () {
    for (final int k in StatistiquesComparatives.kProfondeursPari) {
      expect(st.indicateurTopN(complete, k)(exact), 1.0, reason: 'k=$k exact');
      expect(st.indicateurTopN(complete, k)(inverse), 0.0,
          reason: 'k=$k inversé : aucun des $k premiers du pronostic n\'est '
              'dans les $k premières places');
      // L'ancienne définition, conservée sous son vrai nom, ne les sépare pas.
      expect(st.indicateurPresenceArrivee(complete, k)(inverse), 1.0);
    }
  });

  test('TOP1 = réussite du premier cheval, y compris favori arrivé 2ᵉ', () {
    final favori2e = champ(<int>[2, 1, 3, 4, 5, 6, 7, 8, 9, 10]);
    expect(st.indicateurTopN(complete, 1)(favori2e), 0.0);
    expect(st.indicateurPremierCheval(complete)(favori2e), 0.0);
    expect(st.indicateurTopN(complete, 2)(favori2e), 1.0,
        reason: 'sans ordre : 2 et 1 sont bien les deux premiers arrivés');
  });

  test('TOP n est une réussite SANS ordre ; l\'ordre exact est un autre indicateur',
      () {
    final desordre = champ(<int>[3, 1, 2, 4, 5, 6, 7, 8, 9, 10]);
    expect(st.indicateurTopN(complete, 3)(desordre), 1.0);
    expect(st.indicateurOrdreExact(complete, 3)(desordre), 0.0);
    expect(st.indicateurOrdreExact(complete, 3)(exact), 1.0);
    expect(st.indicateurOrdreExact(complete, 5)(inverse), 0.0);
    expect(st.indicateurTopN(complete, 3)(champ(<int>[1, 9, 2, 3])),
        closeTo(2 / 3, 1e-12));
  });

  test('ex æquo à la limite : le groupe entier est dans les n premiers', () {
    final List<List<int>> arr = <List<int>>[
      <int>[1], <int>[2], <int>[3, 4], <int>[5],
    ];
    expect(st.indicateurTopN(arr, 3)(champ(<int>[1, 2, 4, 3, 5])), 1.0);
    expect(st.indicateurTopN(arr, 3)(champ(<int>[1, 2, 5, 3, 4])),
        closeTo(2 / 3, 1e-12));
    expect(st.indicateurOrdreExact(arr, 3)(champ(<int>[1, 2, 4])), 1.0);
    expect(st.indicateurOrdreExact(arr, 4)(champ(<int>[1, 2, 4, 3])), 1.0);
    expect(st.indicateurOrdreExact(arr, 4)(champ(<int>[1, 2, 4, 4])), 0.0);
  });

  test('indisponible reste indisponible : jamais de zéro fabriqué', () {
    final List<List<int>> vainqueurSeul = <List<int>>[<int>[3]];
    expect(st.indicateurTopN(vainqueurSeul, 3)(champ(<int>[3, 7, 1])), isNull);
    expect(st.indicateurTopN(vainqueurSeul, 1)(champ(<int>[3, 7, 1])), 1.0);
    expect(st.indicateurTopN(const <List<int>>[], 3)(exact), isNull);
    expect(st.indicateurOrdreExact(vainqueurSeul, 3)(exact), isNull);
    expect(st.indicateurRangMoyenCensure(const <List<int>>[], 3)(exact), isNull);
  });

  test('NA-09 — rang moyen : un non-classé ne vaut plus 99', () {
    final List<List<int>> arr = <List<int>>[<int>[3], <int>[7], <int>[1]];
    final prono = champ(<int>[3, 5, 7, 1, 9, 11, 13, 15]); // champ de 8
    expect(st.indicateurRangMoyen(arr, 3, nonClasse: 99)(prono),
        closeTo(34.0, 1e-12), reason: 'définition historique inchangée');
    // 3 classés sur 8 : un non-classé vaut (3 + 1 + 8) / 2 = 6.
    expect(st.indicateurRangMoyenCensure(arr, 3)(prono),
        closeTo((1 + 6 + 2) / 3, 1e-12));
    expect(st.indicateurRangMoyenCensure(arr, 3)(champ(<int>[3, 7, 1])),
        closeTo(2.0, 1e-12));
  });
}
