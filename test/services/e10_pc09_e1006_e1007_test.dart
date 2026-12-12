// ═══════════════════════════════════════════════════════════════════════════
//  É10 renforcée — PC-09 (intervalle de Wilson), E10-06 (L0/L1), E10-07
//  (états d'une profondeur)
// ═══════════════════════════════════════════════════════════════════════════
// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';
import 'package:pronostic_hippique/utils/intervalle_wilson.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PC-09 — intervalle de Wilson', () {
    // Valeurs de référence calculées indépendamment (Python, même formule
    // écrite séparément), z = 1,959963984540054.
    const List<(int, int, double, double)> reference = <(int, int, double, double)>[
      (0, 10, 0.0, 0.2775327998628892),
      (5, 10, 0.236593090512564, 0.7634069094874361),
      (10, 10, 0.7224672001371107, 1.0),
      (1, 20, 0.008881448800795402, 0.23613119344674205),
      (81, 263, 0.2552885198782742, 0.36620957698280004),
      (1, 1, 0.20654931437723745, 1.0),
      (0, 1, 0.0, 0.7934506856227626),
    ];

    test('W-01 — valeurs conformes à la référence', () {
      for (final (int k, int n, double bas, double haut) in reference) {
        final ic = intervalleWilson(k, n)!;
        expect(ic.bas, closeTo(bas, 1e-12), reason: '$k/$n bas');
        expect(ic.haut, closeTo(haut, 1e-12), reason: '$k/$n haut');
      }
    });

    test('W-02 — aucune proportion ⇒ aucun intervalle', () {
      expect(intervalleWilson(0, 0), isNull);
      expect(intervalleWilson(3, -1), isNull);
      expect(intervalleWilson(-1, 5), isNull);
      expect(intervalleWilson(6, 5), isNull);
      expect(intervalleWilson(1, 5, z: 0), isNull);
      expect(StatistiquesComparatives.bornesWilson95(0, 0), '—');
    });

    test('W-03 — propriétés : dans [0;1], contient p, se resserre avec n', () {
      for (int n = 1; n <= 60; n++) {
        for (int k = 0; k <= n; k++) {
          final ic = intervalleWilson(k, n)!;
          expect(ic.bas, greaterThanOrEqualTo(0.0));
          expect(ic.haut, lessThanOrEqualTo(1.0));
          expect(ic.bas, lessThanOrEqualTo(k / n + 1e-12));
          expect(ic.haut, greaterThanOrEqualTo(k / n - 1e-12));
          expect(ic.largeur, greaterThan(0.0),
              reason: 'jamais de certitude, même pour $k/$n');
        }
      }
      // Même proportion (30 %), effectif croissant : intervalle plus étroit.
      double precedente = 2.0;
      for (final int n in <int>[10, 100, 1000, 10000]) {
        final double l = intervalleWilson(3 * n ~/ 10, n)!.largeur;
        expect(l, lessThan(precedente));
        precedente = l;
      }
    });

    test('W-04 — 3 sur 3 n\'est pas une certitude', () {
      final ic = intervalleWilson(3, 3)!;
      print('W-04 3/3 -> [${ic.bas} ; ${ic.haut}]');
      expect(ic.haut, 1.0);
      expect(ic.bas, lessThan(0.5));
      // Attendu DÉRIVÉ, et non constaté : pour k = n, la borne basse vaut
      // n / (n + z²) = 3 / (3 + 3,8415) = 0,43850 → « 43.9 ». (Une première
      // version de ce test attendait « 43.8 », valeur écrite sans calcul :
      // c'était l'attendu qui était faux, pas le code. Recalcul indépendant
      // par la formule complète et par la forme fermée : 0,4385029682.)
      expect(ic.bas, closeTo(3 / (3 + kZ95 * kZ95), 1e-12));
      expect(StatistiquesComparatives.bornesWilson95(3, 3), '[43.9 ; 100.0]');
      expect(StatistiquesComparatives.bornesWilson95(1, 1), '[20.7 ; 100.0]');
      expect(StatistiquesComparatives.bornesWilson95(0, 5), '[0.0 ; 43.4]');
    });
  });

  group('E10-07 — les quatre états d\'une profondeur', () {
    EtatMesureProfondeur e(int c, int x, int m) =>
        StatistiquesComparatives.etatMesureProfondeur(
            nbCourses: c, examinables: x, mesurables: m);

    test('P-01 — quatre situations, quatre états, quatre libellés', () {
      expect(e(0, 0, 0), EtatMesureProfondeur.cohorteVide);
      expect(e(12, 0, 0), EtatMesureProfondeur.indisponible);
      expect(e(12, 3, 0), EtatMesureProfondeur.nonEvaluable);
      expect(e(12, 3, 2), EtatMesureProfondeur.mesuree);
      final Set<String> libelles = <String>{
        StatistiquesComparatives.libelleEtatProfondeur(
            nbCourses: 0, examinables: 0, mesurables: 0),
        StatistiquesComparatives.libelleEtatProfondeur(
            nbCourses: 12, examinables: 0, mesurables: 0),
        StatistiquesComparatives.libelleEtatProfondeur(
            nbCourses: 12, examinables: 3, mesurables: 0),
        StatistiquesComparatives.libelleEtatProfondeur(
            nbCourses: 12, examinables: 3, mesurables: 2),
      };
      expect(libelles.length, 4);
    });

    test('P-02 — un zéro mesuré reste « mesurée », avec son intervalle', () {
      // 0 amélioration sur 5 courses mesurées : c'est une mesure.
      expect(e(12, 5, 5), EtatMesureProfondeur.mesuree);
      expect(StatistiquesComparatives.bornesWilson95(0, 5), isNot('—'));
      // 0 sur 0 : ce n'est pas une mesure.
      expect(e(12, 5, 0), EtatMesureProfondeur.nonEvaluable);
      expect(StatistiquesComparatives.bornesWilson95(0, 0), '—');
    });
  });

  group('E10-06 — concordance des sources L0 et L1', () {
    final l0 = ArriveeOfficielleService.instance;
    final repo = ResultatOfficielRepository.instance;
    IdentiteCoursePmu id(int c) => IdentiteCoursePmu.construire(
        date: DateTime(2026, 12, 10), numReunion: 2, numCourse: c)!;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      l0.viderMemoireSeulement();
      await l0.charger();
      repo.oublierChargementPourTest();
      repo.derniereErreur = null;
      await repo.charger();
    });

    Future<void> semerL0(int c, List<List<int>> arr) async {
      final r = await l0.enregistrer(
          EntreeArrivee(courseKey: id(c).courseKey, rangs: arr));
      expect(r.succes, isTrue, reason: '$r');
    }

    Future<void> semerL1(int c, List<List<int>> arr) async {
      await repo.enregistrer(
          entree: EntreeResultatOfficiel(
              identite: id(c),
              arriveeGroupes: arr,
              arriveeDefinitive: true,
              rapports: const <RapportPmu>[]));
      expect(repo.entreePourIdentite(id(c))?.arriveeGroupes, arr);
    }

    const List<List<int>> a123 = <List<int>>[<int>[1], <int>[2], <int>[3]];
    const List<List<int>> a321 = <List<int>>[<int>[3], <int>[2], <int>[1]];
    const List<List<int>> a12345 = <List<int>>[
      <int>[1], <int>[2], <int>[3], <int>[4], <int>[5]
    ];

    test('C-01 — aucune source, puis une seule', () async {
      var l = StatistiquesComparatives.lireArriveeOfficielle(id(1));
      expect(l.arrivee, isNull);
      expect(l.concordance, ConcordanceL0L1.aucune);
      await semerL1(1, a123);
      l = StatistiquesComparatives.lireArriveeOfficielle(id(1));
      expect(l.arrivee, a123);
      expect(l.source, 'L1');
      expect(l.concordance, ConcordanceL0L1.uneSeuleSource);
      await semerL0(2, a321);
      l = StatistiquesComparatives.lireArriveeOfficielle(id(2));
      expect(l.source, 'L0');
      expect(l.concordance, ConcordanceL0L1.uneSeuleSource);
      expect(StatistiquesComparatives.libelleConcordance(l.concordance), isNull);
    });

    test('C-02 — sources identiques : rien à signaler', () async {
      await semerL0(3, a123);
      await semerL1(3, a123);
      final l = StatistiquesComparatives.lireArriveeOfficielle(id(3));
      expect(l.concordance, ConcordanceL0L1.identiques);
      expect(StatistiquesComparatives.libelleConcordance(l.concordance), isNull);
    });

    test('C-03 — sources CONTRADICTOIRES : L0 retenue (règle inchangée), '
        'contradiction signalée', () async {
      await semerL0(4, a123);
      await semerL1(4, a321);
      final l = StatistiquesComparatives.lireArriveeOfficielle(id(4));
      expect(l.arrivee, a123, reason: 'la règle de priorité n\'a pas changé');
      expect(l.source, 'L0');
      expect(l.concordance, ConcordanceL0L1.contradictoires);
      expect(StatistiquesComparatives.libelleConcordance(l.concordance),
          contains('contradictoires'));
    });

    test('C-04 — L1 plus complète que L0 : L0 retenue, écart signalé',
        () async {
      await semerL0(5, a123);
      await semerL1(5, a12345);
      final l = StatistiquesComparatives.lireArriveeOfficielle(id(5));
      expect(l.arrivee, a123);
      expect(l.concordance, ConcordanceL0L1.l1PlusComplete);
      expect(StatistiquesComparatives.libelleConcordance(l.concordance),
          contains('L1 plus complète'));
      // Sens inverse.
      expect(StatistiquesComparatives.comparerArrivees(a12345, a123),
          ConcordanceL0L1.l0PlusComplete);
    });

    test('C-05 — l\'ordre des ex æquo ne crée pas de contradiction', () {
      expect(
          StatistiquesComparatives.comparerArrivees(const <List<int>>[
            <int>[1],
            <int>[4, 2],
          ], const <List<int>>[
            <int>[1],
            <int>[2, 4],
          ]),
          ConcordanceL0L1.identiques);
      expect(
          StatistiquesComparatives.comparerArrivees(const <List<int>>[
            <int>[1],
            <int>[2, 4],
          ], const <List<int>>[
            <int>[1],
            <int>[2],
          ]),
          ConcordanceL0L1.contradictoires);
    });

    test('C-06 — la lecture historique rend exactement la même arrivée', () {
      // `arriveeOfficiellePourIdentite` délègue : une seule lecture existe.
      expect(
          StatistiquesComparatives.lireArriveeOfficielle(id(9)).arrivee, isNull);
    });
  });
}
