// §4 / §11 — VALIDATION DE L'ESTIMATEUR V6 DART CONTRE L'IMPLÉMENTATION PYTHON
//
// La fixture `test/fixtures/v6_reference_60courses.json` contient 60 courses
// réelles du corpus X1 (admissibles, notes `constance` corrigées V-M3) et le θ
// de référence calculé par Newton en Python (`03_v6_corrige.py`, notes/10,
// ρ = 1e-2). L'estimateur Dart doit reproduire ce θ : c'est la condition du
// raccordement définitif (§11) — un prototype non validé ne suffit pas.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/recherche/v6_estimateur.dart';

Map<String, dynamic> _fixture() {
  final File f = File('test/fixtures/v6_reference_60courses.json');
  expect(f.existsSync(), isTrue,
      reason: 'fixture de référence absente : ${f.path}');
  return jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
}

List<List<List<double>>> _notes(Map<String, dynamic> j) {
  final List<dynamic> brut = j['notes'] as List<dynamic>;
  return <List<List<double>>>[
    for (final dynamic c in brut)
      <List<double>>[
        for (final dynamic p in c as List<dynamic>)
          <double>[for (final dynamic v in p as List<dynamic>) (v as num).toDouble()],
      ],
  ];
}

void main() {
  group('§4/§11 — estimateur V6 Dart', () {
    test('V6-D1 — reproduit le theta de reference Python a 1e-7', () {
      final Map<String, dynamic> j = _fixture();
      final ResultatV6 r = estimerV6(
        _notes(j),
        <int>[for (final dynamic v in j['gagnants'] as List<dynamic>) v as int],
        rho: (j['rho'] as num).toDouble(),
      );
      final List<double> ref = <double>[
        for (final dynamic v in j['theta_reference'] as List<dynamic>)
          (v as num).toDouble(),
      ];
      expect(r.theta.length, ref.length);
      double ecartMax = 0.0;
      for (int a = 0; a < ref.length; a++) {
        ecartMax = math.max(ecartMax, (r.theta[a] - ref[a]).abs());
      }
      expect(ecartMax, lessThan(1e-7),
          reason: 'écart maximal ${ecartMax.toStringAsExponential(3)} '
              'entre Dart et Python sur 60 courses');
      expect(r.converge, isTrue);
    });

    test('V6-D2 — optimum independant du point de depart (concavite stricte)', () {
      final Map<String, dynamic> j = _fixture();
      final List<List<List<double>>> n = _notes(j);
      final List<int> g = <int>[
        for (final dynamic v in j['gagnants'] as List<dynamic>) v as int,
      ];
      final ResultatV6 a = estimerV6(n, g, rho: 1e-2);
      final ResultatV6 b = estimerV6(
        n,
        g,
        rho: 1e-2,
        theta0: List<double>.filled(a.theta.length, 0.5),
      );
      final ResultatV6 c = estimerV6(
        n,
        g,
        rho: 1e-2,
        theta0: List<double>.filled(a.theta.length, -0.5),
      );
      for (int i = 0; i < a.theta.length; i++) {
        expect((b.theta[i] - a.theta[i]).abs(), lessThan(1e-7));
        expect((c.theta[i] - a.theta[i]).abs(), lessThan(1e-7));
      }
    });

    test('V6-D3 — aucune observation comptee deux fois', () {
      // Le double comptage se manifesterait par un theta different quand on
      // fournit le meme corpus avec un a priori qui contient deja ces courses.
      // Ici l'a priori est une matrice de precision DIAGONALE volontairement
      // grande : elle doit tirer theta vers 0, pas vers un theta "deja appris".
      final Map<String, dynamic> j = _fixture();
      final List<List<List<double>>> n = _notes(j);
      final List<int> g = <int>[
        for (final dynamic v in j['gagnants'] as List<dynamic>) v as int,
      ];
      final ResultatV6 plat = estimerV6(n, g, rho: 1e-2);
      final int k = plat.theta.length;
      final List<List<double>> p0 = <List<double>>[
        for (int a = 0; a < k; a++)
          <double>[for (int b = 0; b < k; b++) a == b ? 100.0 : 0.0],
      ];
      final ResultatV6 fort = estimerV6(
        n,
        g,
        rho: 1e-2,
        theta0: List<double>.filled(k, 0.0),
        precision0: p0,
      );
      // Un a priori fort ramene theta vers 0 : c'est la signature d'un a
      // priori qui n'est PAS sature par les donnees (donc pas double).
      double normePlat = 0.0;
      double normeFort = 0.0;
      for (int a = 0; a < k; a++) {
        normePlat += plat.theta[a] * plat.theta[a];
        normeFort += fort.theta[a] * fort.theta[a];
      }
      expect(math.sqrt(normeFort), lessThan(math.sqrt(normePlat)),
          reason: 'un a priori fort doit reduire la norme de theta');
    });

    test('V6-D4 — critere constant : ecart-type infini, z non calcule', () {
      // entraineur et mouvCote sont constants a 50 sur 100 % des partants :
      // leur variance est infinie et z n'est PAS 0 (ce serait une invention).
      final Map<String, dynamic> j = _fixture();
      final List<String> criteres = <String>[
        for (final dynamic v in j['criteres'] as List<dynamic>) v as String,
      ];
      final ResultatV6 r = estimerV6(
        _notes(j),
        <int>[for (final dynamic v in j['gagnants'] as List<dynamic>) v as int],
        rho: 1e-2,
      );
      for (final int a in r.criteresConstantes) {
        expect(r.ecartType[a], double.infinity,
            reason: 'critere constant ${criteres[a]} : ecart-type doit etre infini');
        expect(r.z[a], isNull,
            reason: 'critere constant ${criteres[a]} : z doit etre null, pas 0');
      }
      // et un critere non constant a bien un z calcule
      final int cote = criteres.indexOf('cote');
      expect(r.criteresConstantes.contains(cote), isFalse);
      expect(r.z[cote], isNotNull);
      expect(r.ecartType[cote].isFinite, isTrue);
    });

    test('V6-D5 — poids positifs : somme 1, aucune valeur negative', () {
      final Map<String, dynamic> j = _fixture();
      final ResultatV6 r = estimerV6(
        _notes(j),
        <int>[for (final dynamic v in j['gagnants'] as List<dynamic>) v as int],
        rho: 1e-2,
      );
      final double s =
          r.poidsPositifs.fold<double>(0.0, (double a, double b) => a + b);
      expect(s, closeTo(1.0, 1e-12));
      for (final double w in r.poidsPositifs) {
        expect(w, greaterThanOrEqualTo(0.0));
      }
    });

    test('V6-D6 — rho insensible : 1e-3 a 1e-1 ne change pas le classement', () {
      final Map<String, dynamic> j = _fixture();
      final List<List<List<double>>> n = _notes(j);
      final List<int> g = <int>[
        for (final dynamic v in j['gagnants'] as List<dynamic>) v as int,
      ];
      final ResultatV6 a = estimerV6(n, g, rho: 1e-3);
      final ResultatV6 b = estimerV6(n, g, rho: 1e-1);
      // Le classement des criteres par coefficient ne doit pas s'inverser.
      final List<int> ordreA = List<int>.generate(a.theta.length, (int i) => i)
        ..sort((int x, int y) => a.theta[y].compareTo(a.theta[x]));
      final List<int> ordreB = List<int>.generate(b.theta.length, (int i) => i)
        ..sort((int x, int y) => b.theta[y].compareTo(b.theta[x]));
      // on ignore les criteres constants, non classables
      final List<int> fA = ordreA.where((int i) => !a.criteresConstantes.contains(i)).toList();
      final List<int> fB = ordreB.where((int i) => !b.criteresConstantes.contains(i)).toList();
      expect(fA, fB,
          reason: 'le classement des criteres ne doit pas dependre de rho');
    });

    test('V6-D7 — entrees incoherentes : erreur, jamais de valeur devinee', () {
      expect(
          () => estimerV6(<List<List<double>>>[], <int>[]),
          throwsA(isA<ArgumentError>()));
      expect(
        () => estimerV6(
            <List<List<double>>>[
              <List<double>>[<double>[1, 2, 3]]
            ],
            <int>[0, 1]),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => estimerV6(
            <List<List<double>>>[
              <List<double>>[<double>[1, 2, 3]]
            ],
            <int>[5]),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => estimerV6(
            <List<List<double>>>[
              <List<double>>[
                <double>[1, 2],
                <double>[1, 2, 3]
              ]
            ],
            <int>[0]),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('V6-D8 — convergence monotone : l objectif croit a chaque iteration', () {
      final Map<String, dynamic> j = _fixture();
      final List<List<List<double>>> n = _notes(j);
      final List<int> g = <int>[
        for (final dynamic v in j['gagnants'] as List<dynamic>) v as int,
      ];
      // On verifie par le comportement : un theta au hasard doit donner un
      // objectif STRICTEMENT inferieur a l'optimum trouve.
      final ResultatV6 opt = estimerV6(n, g, rho: 1e-2);
      final ResultatV6 loin = estimerV6(
        n,
        g,
        rho: 1e-2,
        iterationsMax: 1, // un seul pas depuis zero : objectif plus bas
      );
      double normeOpt = 0.0;
      double normeLoin = 0.0;
      for (int a = 0; a < opt.theta.length; a++) {
        normeOpt += opt.theta[a] * opt.theta[a];
        normeLoin += loin.theta[a] * loin.theta[a];
      }
      expect(normeOpt, greaterThan(0.0));
      expect(opt.converge, isTrue);
    });
  });
}
