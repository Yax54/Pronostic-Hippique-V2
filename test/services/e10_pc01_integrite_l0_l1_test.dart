// É10 renforcée — PC-01 : intégrité des résultats officiels (L1) et des
// arrivées (L0). Contre-épreuves permanentes de K-3, E10-08/09/10/13, E10-R1
// et NA-05 (sondes S6 et S7 de l'expertise du 12/12/2026, devenues assertions).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/utils/entier_identite.dart';

String entreeL1(String r, String c,
        {String date = '10122026', String arr = '[[3],[1],[7]]'}) =>
    '{"numReunion":$r,"numCourse":$c,"date":"$date","arriveeGroupes":$arr,'
    '"arriveeDefinitive":true,"rapports":[]}';

String moisL1(Map<String, String> entrees, {int version = 1}) =>
    '{"version":$version,"entrees":{'
    '${entrees.entries.map((e) => '"${e.key}":${e.value}').join(',')}}}';

String encL0(Map<String, dynamic> p) =>
    base64Encode(gzip.encode(utf8.encode(jsonEncode(p))));
String texteL0(String b64) => utf8.decode(gzip.decode(base64Decode(b64)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repo = ResultatOfficielRepository.instance;
  final l0 = ArriveeOfficielleService.instance;
  final String cleL1 = ResultatOfficielRepository.cleStockageMois('2026-12');
  final String cleL0 = cleStockageMois('2026-12');
  final DateTime j10 = DateTime(2026, 12, 10);
  IdentiteCoursePmu id(int r, int c) =>
      IdentiteCoursePmu.construire(date: j10, numReunion: r, numCourse: c)!;

  Future<void> chargerL1(Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    repo.oublierChargementPourTest();
    repo.derniereErreur = null;
    await repo.charger();
  }

  Future<void> chargerL0(Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    l0.viderMemoireSeulement();
    await l0.charger();
  }

  Future<ResultatEcritureResultat> ecrireL1(int r, int c) => repo.enregistrer(
      entree: EntreeResultatOfficiel(
          identite: id(r, c),
          arriveeGroupes: const <List<int>>[<int>[7], <int>[8]],
          arriveeDefinitive: true,
          rapports: const <RapportPmu>[]));

  group('entier d\'identité strict', () {
    test('accepte les entiers exacts, refuse le reste', () {
      expect(entierIdentiteStrict(7), 7);
      expect(entierIdentiteStrict(7.0), 7);
      expect(entierIdentiteStrict(7.5), isNull);
      expect(entierIdentiteStrict(1e20), isNull);
      expect(entierIdentiteStrict(double.nan), isNull);
      expect(entierIdentiteStrict(double.infinity), isNull);
      expect(entierIdentiteStrict('7'), isNull);
      expect(entierIdentiteStrict(null), isNull);
      expect(entierIdentiteStrict(true), isNull);
    });

    test('E10-R1 — la précision perdue se voit sur le texte, pas après', () {
      expect(jsonDecode('{"reunion":7.0000000000000001}')['reunion'], 7.0,
          reason: 'le décodeur arrondit : la validation après décodage est aveugle');
      expect(identitePrecisionPerdue('{"reunion":7.0000000000000001}'), isTrue);
      expect(identitePrecisionPerdue('{"numCourse": 14.00000000000000009}'),
          isTrue);
      for (final ok in <String>['7', '7.0', '7.00', '1e1', '70e-1', '14']) {
        expect(identitePrecisionPerdue('{"reunion":$ok,"course":1}'), isFalse,
            reason: '$ok est un entier exact, format légitime');
      }
      // Fraction visible, hors capacité : refusés par la validation stricte.
      expect(identitePrecisionPerdue('{"reunion":7.5}'), isFalse);
      expect(identitePrecisionPerdue('{"reunion":1e20}'), isFalse);
      // Un autre champ n'est pas concerné.
      expect(identitePrecisionPerdue('{"dividende":7.0000000000000001}'),
          isFalse);
    });
  });

  group('L1 — une donnée officielle n\'est jamais servie sous une autre identité', () {
    test('K-3 — une entrée contradictoire n\'écrase pas une résolution légitime',
        () async {
      await chargerL1(<String, Object>{});
      expect((await ecrireL1(1, 1)).estEcrit, isTrue);
      final avant = repo.entreePourIdentite(id(1, 1))!;

      final rr = await repo.restaurerDepuisBackup(<String, dynamic>{
        'shards': <String, dynamic>{
          cleL1: moisL1(<String, String>{'R1C1_10122026': entreeL1('7', '14')}),
        },
      });
      expect(rr.succes, isTrue);
      expect(rr.entreesIsolees, 1);
      expect(rr.entreesAjoutees, 0);

      final apres = repo.entreePourIdentite(id(1, 1));
      expect(identical(apres, avant), isTrue,
          reason: 'la résolution légitime de R1C1 est intacte');
      expect(apres!.arriveeGroupes, <List<int>>[<int>[7], <int>[8]]);
      expect(repo.entreePourIdentite(id(7, 14)), isNull,
          reason: 'aucune réattribution automatique');
      expect(repo.toutesLesEntrees.length, 1);

      final String stocke =
          (await SharedPreferences.getInstance()).getString(cleL1)!;
      expect(stocke.contains(entreeL1('7', '14')), isTrue,
          reason: 'l\'entrée incohérente est conservée, texte intact');
      // Après redémarrage : même état.
      await chargerL1(<String, Object>{cleL1: stocke});
      expect(repo.entreePourIdentite(id(1, 1))!.arriveeGroupes,
          <List<int>>[<int>[7], <int>[8]]);
      expect(repo.nbEntreesIsolees, 1);
    });

    test('E10-08/09/10/R1 — isolement, diagnostic, texte d\'origine préservé',
        () async {
      final String contradictoire = entreeL1('7', '14');
      final String fraction = entreeL1('7.5', '2');
      final String sature = entreeL1('1e20', '3');
      final String imprecis = entreeL1('4.0000000000000001', '4');
      final String autreMois = entreeL1('5', '5', date: '10112026');
      final String saine = entreeL1('2.0', '2');
      await chargerL1(<String, Object>{
        cleL1: moisL1(<String, String>{
          'R1C1_10122026': contradictoire,
          'R7C2_10122026': fraction,
          'R9C3_10122026': sature,
          'R4C4_10122026': imprecis,
          'R5C5_10112026': autreMois,
          'R2C2_10122026': saine,
        }),
      });
      expect(repo.toutesLesEntrees.map((e) => e.identite.courseKey).toList(),
          <String>['R2C2_10122026'],
          reason: 'seule l\'entrée cohérente est servie (2.0 est un entier exact)');
      expect(repo.nbEntreesIsolees, 5);
      expect(repo.derniereErreur, contains('5 entrée(s) isolée(s)'));
      expect(repo.entreesIsolees.map((e) => e.motif).join('|'),
          allOf(contains('E10-08'), contains('E10-09'), contains('E10-10'),
              contains('E10-R1')));
      for (final e in repo.toutesLesEntrees) {
        expect(identical(repo.entreePourIdentite(e.identite), e), isTrue);
      }

      expect((await ecrireL1(6, 6)).estEcrit, isTrue);
      final String stocke =
          (await SharedPreferences.getInstance()).getString(cleL1)!;
      for (final String t in <String>[
        contradictoire, fraction, sature, imprecis, autreMois, saine,
      ]) {
        expect(stocke.contains(t), isTrue,
            reason: 'texte d\'origine réécrit à l\'identique : $t');
      }
      expect(stocke.contains('R6C6_10122026'), isTrue);
    });

    test('E10-13 — un mois illisible est protégé : refus, pas de faux succès',
        () async {
      final String futur =
          moisL1(<String, String>{'R2C2_10122026': entreeL1('2', '2')}, version: 2);
      await chargerL1(<String, Object>{cleL1: futur});
      expect(repo.moisProteges.keys, <String>['2026-12']);
      final w = await ecrireL1(5, 5);
      expect(w.statut, StatutEcritureResultat.echecEcriture);
      expect((await SharedPreferences.getInstance()).getString(cleL1), futur,
          reason: 'contenu d\'origine intact, octet pour octet');
    });

    test('une entrée légitime peut prendre la clé occupée par une incohérente',
        () async {
      final String contradictoire = entreeL1('7', '14');
      await chargerL1(<String, Object>{
        cleL1: moisL1(<String, String>{'R1C1_10122026': contradictoire}),
      });
      expect(repo.entreePourIdentite(id(1, 1)), isNull);
      expect((await ecrireL1(1, 1)).statut, StatutEcritureResultat.creee);
      final String stocke =
          (await SharedPreferences.getInstance()).getString(cleL1)!;
      expect(stocke.contains(contradictoire), isTrue);
      await chargerL1(<String, Object>{cleL1: stocke});
      expect(repo.entreePourIdentite(id(1, 1))!.arriveeGroupes,
          <List<int>>[<int>[7], <int>[8]]);
      expect(repo.nbEntreesIsolees, 1);
    });
  });

  group('L0 — NA-05 : lecture défectueuse ≠ stockage vide', () {
    final Map<String, dynamic> r2c2 = <String, dynamic>{
      'rangs': <List<int>>[<int>[4], <int>[5], <int>[6]],
      'declares': 8,
    };
    const nouvelle = EntreeArrivee(
        courseKey: 'R5C5_11122026',
        rangs: <List<int>>[<int>[1], <int>[2], <int>[3]],
        declares: 9);

    test('S5 — mois sain : format écrit inchangé', () async {
      await chargerL0(<String, Object>{
        cleL0: encL0(<String, dynamic>{
          'v': 1,
          'arrivees': <String, dynamic>{'R2C2_10122026': r2c2},
        }),
      });
      final r = await l0.enregistrerGroupe(<EntreeArrivee>[nouvelle]);
      expect(r.succes, isTrue);
      final String texte = texteL0(
          (await SharedPreferences.getInstance()).getString(cleL0)!);
      expect(
          texte,
          jsonEncode(<String, dynamic>{
            'v': 1,
            'arrivees': <String, dynamic>{
              'R2C2_10122026': r2c2,
              'R5C5_11122026': <String, dynamic>{
                'rangs': <List<int>>[<int>[1], <int>[2], <int>[3]],
                'declares': 9,
              },
            },
          }),
          reason: 'compatibilité ascendante : même texte qu\'avant correction');
    });

    test('S6 — mois d\'un format plus récent : jamais remplacé', () async {
      final String futur = encL0(<String, dynamic>{
        'v': 2,
        'arrivees': <String, dynamic>{
          'R2C2_10122026': r2c2,
          'R3C3_10122026': r2c2,
        },
      });
      await chargerL0(<String, Object>{cleL0: futur});
      expect(l0.moisProteges.keys, <String>['2026-12']);
      final r = await l0.enregistrerGroupe(<EntreeArrivee>[nouvelle]);
      expect(r.succes, isFalse, reason: 'aucun faux succès');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(cleL0), futur,
          reason: 'les deux résultats d\'origine sont intacts');
      expect(l0.clesEnAttente, contains('R5C5_11122026'),
          reason: 'l\'entrée nouvelle n\'est pas perdue : elle reste en file');
      expect(l0.arrivee('R5C5_11122026'), isNotNull);
    });

    test('S7 — une entrée illisible parmi des saines : conservée', () async {
      await chargerL0(<String, Object>{
        cleL0: encL0(<String, dynamic>{
          'v': 1,
          'arrivees': <String, dynamic>{
            'R2C2_10122026': r2c2,
            'R3C3_10122026': <String, dynamic>{'rangs': 'illisible'},
            'R4C4_10112026': r2c2,
          },
        }),
      });
      expect(l0.arrivee('R3C3_10122026'), isNull, reason: 'non servie');
      expect(l0.arrivee('R4C4_10112026'), isNull, reason: 'mois incohérent');
      expect(l0.nbEntreesRejeteesConservees, 2);
      expect((await l0.enregistrerGroupe(<EntreeArrivee>[nouvelle])).succes,
          isTrue);
      final String texte = texteL0(
          (await SharedPreferences.getInstance()).getString(cleL0)!);
      expect(texte.contains('"R3C3_10122026":{"rangs":"illisible"}'), isTrue,
          reason: 'entrée illisible réécrite à l\'identique');
      expect(texte.contains('"R4C4_10112026":${jsonEncode(r2c2)}'), isTrue);
      // Redémarrage : toujours là, toujours non servies, saines lisibles.
      await chargerL0(<String, Object>{
        cleL0: (await SharedPreferences.getInstance()).getString(cleL0)!,
      });
      expect(l0.arrivee('R2C2_10122026'), isNotNull);
      expect(l0.arrivee('R5C5_11122026'), isNotNull);
      expect(l0.nbEntreesRejeteesConservees, 2);
    });
  });
}
