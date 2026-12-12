// ═══════════════════════════════════════════════════════════════════════════
//  É10 renforcée — POINTS RÉSIDUELS (12/12/2026)
// ═══════════════════════════════════════════════════════════════════════════
//
//  SC — scellement des métadonnées de T₀ (ELO, cotes, entraîneur), hors
//       empreinte historique ;
//  EN — isolation temporelle des statistiques entraîneur (corpus interne) ;
//  EX — NA-16 : départage des ex æquo, identique à la production ;
//  FA — les faits PMU (jockey, hippodrome, terrain, cote) évoluent toujours.
// ignore_for_file: avoid_print
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';

final DateTime _t0 = DateTime(2026, 11, 22, 12, 0);

ZtPartant _p(
  int n, {
  int? faits,
  String? cote,
  String? statsEntraineur,
  String? entraineur,
  String? statsJockey,
}) {
  final int f = faits ?? n;
  return ZtPartant(
    numero: '$n',
    nom: 'CHEVAL_$n',
    driver: 'D$f',
    entraineur: entraineur ?? 'E$f',
    proprietaire: 'P$f',
    gains: '${1000 * f}',
    record: '1\'10"${f % 10}',
    musique: '1a2a3a${(f % 5) + 1}a',
    cote: cote ?? '${3.0 + f}',
    ageSexe: '5 M',
    poids: 57.0 + f,
    placeDepartInt: f,
    joursRepos: 10 + f,
    hippodromeActuel: 'VINCENNES',
    statsJockeyCsv: statsJockey ?? 'J$f|15|40|12',
    statsHippodromeCsv: 'V|20|45|15',
    statsEntraineurCsv: statsEntraineur ?? 'E$f|12|33|8',
    eloRating: 1500.0 + f * 12.0,
    eloNbCourses: 18,
    eloVariationMois: 3.0,
    statsTerrainCsv: 'bon|6|2|4',
    gainsDernierAn: f * 5000,
  );
}

ZtCourse _course(List<ZtPartant> partants) => ZtCourse(
      numCourse: 3,
      anchor: 'R1C3',
      nom: 'PRIX_RESIDUELS',
      heure: '14:15',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const <int>[1, 2, 3, 4, 5],
      partants: partants,
      dateStr: '22112026',
    );

List<ZtPartant> _champ({Map<int, ZtPartant> remplace = const {}}) =>
    <ZtPartant>[for (int n = 1; n <= 9; n++) remplace[n] ?? _p(n)];

InstantaneT0 _instantane(ZtCourse c) {
  final capture = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
  expect(capture.capturee, isTrue);
  return capture.instantane!;
}

ResultatControleT0 _controle(ZtCourse c, InstantaneT0 inst,
        {ModeControleT0 mode = ModeControleT0.actualisation}) =>
    IaPronosticEngine.controlerCourseT0(c, inst,
        mode: mode, instantReference: _t0);

double _ecartMax(Iterable<ScoreControleT0> scores) =>
    scores.fold<double>(0, (m, s) => s.differentiel.abs() > m ? s.differentiel.abs() : m);

Map<String, dynamic> _copie(InstantaneT0 a) =>
    jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    EloService.instance.viderMemoirePourResetComplet();
    await IaMemoryService.instance.recharger();
  });
  tearDown(() => EloService.instance.viderMemoirePourResetComplet());

  group('SC — scellement des métadonnées de T₀', () {
    test('SC-01 — une capture est scellée ; l\'aller-retour reste intègre',
        () {
      final inst = _instantane(_course(_champ()));
      expect(inst.porteDesMetadonnees, isTrue);
      expect(inst.scellementMeta, isNotNull);
      expect(inst.metadonneesIntegres, isTrue);
      final relu = InstantaneT0.fromJson(_copie(inst));
      expect(relu.metadonneesIntegres, isTrue);
      expect(relu.scellementMeta, inst.scellementMeta);
      // L'empreinte historique ne dépend ni des métadonnées ni du scellement.
      final j = _copie(inst)
        ..remove('elo_t0')
        ..remove('cotes_t0')
        ..remove('entraineurs_t0')
        ..remove('scellement_meta');
      final ancien = InstantaneT0.fromJson(j);
      expect(ancien.calculerEmpreinte(), inst.calculerEmpreinte());
      expect(ancien.integre(), isTrue);
      expect(ancien.metadonneesIntegres, isNull,
          reason: 'historique : rien à vérifier, rien d\'affirmé');
      expect(jsonEncode(ancien.toJson()), jsonEncode(j),
          reason: 'un instantané historique se resérialise à l\'identique');
    });

    test('SC-02 — une cote altérée DE MÊME NOTE est détectée', () {
      // Cote 150 : la note du critère cote est au plancher, comme pour 200.
      final c = _course(_champ(remplace: {8: _p(8, cote: '150')}));
      final inst = _instantane(c);
      expect(IaPronosticEngine.cotesT0Coherentes(inst), isTrue);

      final j = _copie(inst);
      final List<dynamic> v = (j['cotes_t0'] as Map)['valeurs'] as List<dynamic>;
      final Map<dynamic, dynamic> cote8 =
          v.firstWhere((e) => (e as Map)['numero'] == '8') as Map;
      expect(cote8['cote'], '150');
      cote8['cote'] = '200';
      final altere = InstantaneT0.fromJson(j);
      // L'empreinte historique ne voit rien, la note non plus…
      expect(altere.integre(), isTrue);
      final note = inst.bruts.firstWhere((b) => b.numero == '8').criteres.cote;
      expect(note, 10.0, reason: 'témoin : note plancher pour 150 et pour 200');
      // … le scellement, si.
      expect(altere.metadonneesIntegres, isFalse);
      expect(IaPronosticEngine.cotesT0Coherentes(altere), isFalse);
    });

    test('SC-03 — un ELO altéré sans effet sur la note est détecté et écarté',
        () async {
      final c = _course(_champ());
      final inst = _instantane(c);
      final j = _copie(inst);
      // `nb_courses` n'entre pas dans la note ELO : la cohérence avec le
      // critère figé ne le voit pas.
      ((j['elo_t0'] as List).first as Map)['nb_courses'] = 999;
      final altere = InstantaneT0.fromJson(j);
      expect(altere.integre(), isTrue);
      expect(altere.metadonneesIntegres, isFalse);
      final res = _controle(c, altere);
      expect(res.eloFige, isFalse);
      expect(res.motifEloNonFige, kMotifMetaT0NonScellees);
      expect(res.entraineurFige, isFalse);
      expect(res.motifEntraineurNonFige, kMotifMetaT0NonScellees);
    });

    test('SC-04 — scellement retiré, de version inconnue, ou d\'un autre '
        'instantané : métadonnées non authentiques', () {
      final c = _course(_champ());
      final inst = _instantane(c);

      final j1 = _copie(inst)..remove('scellement_meta');
      expect(InstantaneT0.fromJson(j1).metadonneesIntegres, isFalse);

      final j2 = _copie(inst);
      (j2['scellement_meta'] as Map)['version'] = 'meta-v9';
      expect(InstantaneT0.fromJson(j2).scellementMeta, isNull);
      expect(InstantaneT0.fromJson(j2).metadonneesIntegres, isFalse);

      // Métadonnées et scellement d'une AUTRE course, greffés ici.
      final autre = _instantane(
          _course(_champ(remplace: {1: _p(1, cote: '2.2')})));
      expect(autre.empreinte, isNot(inst.empreinte));
      final j3 = _copie(inst);
      final ja = _copie(autre);
      for (final k in <String>[
        'elo_t0',
        'cotes_t0',
        'entraineurs_t0',
        'scellement_meta',
      ]) {
        j3[k] = ja[k];
      }
      final greffe = InstantaneT0.fromJson(j3);
      expect(greffe.integre(), isTrue);
      expect(greffe.metadonneesIntegres, isFalse,
          reason: 'le scellement est lié à l\'empreinte de son instantané');
    });

    test('SC-05 — trois instants distincts pour les cotes, aucun inventé', () {
      final inst = _instantane(_course(_champ()));
      final Map<String, dynamic> cotes =
          (inst.toJson()['cotes_t0'] as Map).cast<String, dynamic>();
      expect(cotes['instant_calcul'], _t0.toUtc().toIso8601String());
      expect(cotes.containsKey('instant_acquisition'), isTrue);
      expect(cotes['instant_acquisition'], isNull);
      expect(cotes.containsKey('instant_publication_source'), isTrue);
      expect(cotes['instant_publication_source'], isNull);
    });
  });

  group('EN — statistiques entraîneur : celles de T₀', () {
    test('EN-01 — le corpus interne évolue, le différentiel reste nul', () {
      final inst = _instantane(_course(_champ()));
      // À t, MÊMES entraîneurs, mais le corpus interne a évolué.
      final cT = _course(<ZtPartant>[
        for (int n = 1; n <= 9; n++)
          _p(n, statsEntraineur: 'E$n|22|48|35|40|5'),
      ]);
      final res = _controle(cT, inst);
      expect(res.entraineurFige, isTrue);
      expect(res.entraineursChanges, isEmpty);
      final double ecart = _ecartMax(res.scores);
      print('EN-01 ecart max |C(t) - B|, corpus evolue, entraineur fige = '
          '$ecart');
      expect(ecart, lessThanOrEqualTo(kToleranceRejeuT0));
    });

    test('EN-02 — TÉMOIN : sans valeur conservée, l\'évolution entre', () {
      final inst = _instantane(_course(_champ()));
      final j = _copie(inst)
        ..remove('entraineurs_t0')
        ..remove('elo_t0')
        ..remove('cotes_t0')
        ..remove('scellement_meta');
      final ancien = InstantaneT0.fromJson(j);
      final cT = _course(<ZtPartant>[
        for (int n = 1; n <= 9; n++)
          _p(n, statsEntraineur: 'E$n|22|48|35|40|5'),
      ]);
      final res = _controle(cT, ancien);
      expect(res.motifEntraineurNonFige, kMotifEntraineurT0NonConserve);
      final double ecart = _ecartMax(res.scores);
      print('EN-02 ecart max |C(t) - B|, instantane historique = $ecart');
      expect(ecart, greaterThan(kToleranceRejeuT0));
    });

    test('EN-03 — changement d\'entraîneur annoncé par le PMU : fait admis',
        () {
      final inst = _instantane(_course(_champ()));
      final cT = _course(_champ(remplace: {
        4: _p(4, entraineur: 'NOUVEL_ENTRAINEUR',
            statsEntraineur: 'NOUVEL_ENTRAINEUR|22|48|35|40|5'),
      }));
      final res = _controle(cT, inst);
      expect(res.entraineurFige, isTrue);
      expect(res.entraineursChanges, <String>['4']);
      final s4 = res.scores.firstWhere((s) => s.numero == '4');
      expect(s4.differentiel.abs(), greaterThan(kToleranceRejeuT0),
          reason: 'le nouvel entraîneur est un fait de la course');
      for (final s in res.scores.where((s) => s.numero != '4')) {
        expect(s.differentiel.abs(), lessThanOrEqualTo(kToleranceRejeuT0));
      }
    });

    test('EN-04 — rejeu reproductible malgré l\'évolution du corpus', () {
      final inst = _instantane(_course(_champ()));
      final cT = _course(<ZtPartant>[
        for (int n = 1; n <= 9; n++)
          _p(n, statsEntraineur: 'E$n|22|48|35|40|5'),
      ]);
      final res = _controle(cT, inst, mode: ModeControleT0.rejeu);
      expect(res.ecartRejeuCriteres, lessThanOrEqualTo(kToleranceRejeuT0));
      expect(res.ecartRejeuBruts, lessThanOrEqualTo(kToleranceRejeuT0));
    });
  });

  group('FA — les faits PMU évoluent toujours', () {
    test('FA-01 — statistiques jockey et cote modifiées : différentiel non nul',
        () {
      final inst = _instantane(_course(_champ()));
      final cJ = _course(_champ(remplace: {
        5: _p(5, statsJockey: 'J5|35|70|12'),
      }));
      final rJ = _controle(cJ, inst);
      expect(rJ.scores.firstWhere((s) => s.numero == '5').differentiel.abs(),
          greaterThan(kToleranceRejeuT0),
          reason: 'les statistiques jockey viennent du PMU : non figées');
      final cC = _course(_champ(remplace: {6: _p(6, cote: '2.1')}));
      final rC = _controle(cC, inst);
      expect(rC.scores.firstWhere((s) => s.numero == '6').differentiel.abs(),
          greaterThan(kToleranceRejeuT0));
      expect(rC.cotesConsommees!['6'], '2.1');
    });
  });

  group('EX — NA-16 : départage des ex æquo', () {
    // 12 partants ; les n° 2, 6 et 10 ont exactement les mêmes faits.
    ZtCourse exAequo() => _course(<ZtPartant>[
          for (int n = 1; n <= 12; n++)
            _p(n, faits: (n == 2 || n == 10) ? 6 : n),
        ]);

    List<String> ordreT0(InstantaneT0 inst) => (List.of(inst.normalises)
          ..sort((a, b) => a.rangInitial.compareTo(b.rangInitial)))
        .map((e) => e.numero)
        .toList();

    test('EX-01 — scores strictement égaux : même classement qu\'à T₀', () {
      final c = exAequo();
      final inst = _instantane(c);
      final b2 = inst.bruts.firstWhere((b) => b.numero == '2').scoreBrut;
      final b6 = inst.bruts.firstWhere((b) => b.numero == '6').scoreBrut;
      final b10 = inst.bruts.firstWhere((b) => b.numero == '10').scoreBrut;
      expect(b2, b6, reason: 'témoin : égalité EXACTE');
      expect(b2, b10, reason: 'témoin : égalité EXACTE');
      final t0 = ordreT0(inst);
      print('EX-01 classement T0       = $t0');
      for (final mode in ModeControleT0.values) {
        final res = _controle(c, inst, mode: mode);
        print('EX-01 classement ${mode.name} = ${res.classement}');
        expect(res.classement, t0,
            reason: 'le contrôle doit départager comme la production');
      }
      // Production : ex æquo dans l'ordre du programme (2, 6, 10).
      final List<String> trio =
          t0.where((n) => n == '2' || n == '6' || n == '10').toList();
      expect(trio, <String>['2', '6', '10']);
    });

    test('EX-02 — reproductible : dix calculs, un seul classement', () {
      final c = exAequo();
      final inst = _instantane(c);
      final Set<String> vus = <String>{
        for (int i = 0; i < 10; i++) _controle(c, inst).classement.join(','),
        for (int i = 0; i < 10; i++)
          ordreT0(_instantane(exAequo())).join(','),
      };
      expect(vus.length, 1);
    });

    test('EX-03 — sans ex æquo, le classement est inchangé par la correction',
        () {
      final c = _course(_champ());
      final inst = _instantane(c);
      expect(_controle(c, inst).classement, ordreT0(inst));
    });

    test('EX-04 — scores voisins de 1e-9 : aucun seuil, l\'ordre des scores '
        'fait foi', () {
      // Deux partants aux faits identiques SAUF une cote à peine différente.
      final c = _course(<ZtPartant>[
        for (int n = 1; n <= 9; n++)
          n == 9
              ? _p(9, faits: 4, cote: '7.000000001')
              : _p(n),
      ]);
      final inst = _instantane(c);
      final b4 = inst.bruts.firstWhere((b) => b.numero == '4').scoreBrut;
      final b9 = inst.bruts.firstWhere((b) => b.numero == '9').scoreBrut;
      print('EX-04 brut n4=$b4 n9=$b9 ecart=${(b4 - b9).abs()}');
      expect(b4, isNot(b9), reason: 'témoin : proches mais différents');
      expect((b4 - b9).abs(), lessThan(1e-6));
      final t0 = ordreT0(inst);
      final res = _controle(c, inst);
      expect(res.classement, t0);
      // Le mieux noté des deux est devant, dans les deux classements.
      final String devant = b4 > b9 ? '4' : '9';
      final String derriere = b4 > b9 ? '9' : '4';
      expect(t0.indexOf(devant), lessThan(t0.indexOf(derriere)));
    });
  });
}
