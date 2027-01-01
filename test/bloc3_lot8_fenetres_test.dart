// Harnais étendu de DTC1. Même producteur SQLite, puis gestes sur les deux lignes.
import 'bloc3_lot7_formats_test.dart' show sansDebordement;
import 'dart:io';
import 'package:pronostic_hippique/widgets/adaptation/cadre_adaptatif.dart';
import 'package:pronostic_hippique/widgets/adaptation/zoom_global.dart';
import 'package:pronostic_hippique/widgets/ia/fenetre_explication_aura.dart';
import 'bloc3_lot8_gestes_test.dart' show pincer;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/course_detail_screen.dart';
import 'package:pronostic_hippique/services/adaptateur_identite_t0.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/projection_pronostics_pmu.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/source_projections.dart';
import 'package:pronostic_hippique/widgets/ia/aura_cheval.dart';
import 'package:pronostic_hippique/widgets/ia/bloc_double_pronostic.dart';

// ─────────────────────────────── Fixtures ──────────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Six partants : les cinq premiers rangs sont réellement disponibles.
ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'DRIVER_$n',
      entraineur: 'ENTRAINEUR_$n',
      proprietaire: 'PROPRIETAIRE_$n',
      gains: '${10000 * n}',
      record: '1\'12"${n % 10}',
      musique: '1a2a3a1a5a',
      cote: '${2.5 + n}',
      ageSexe: 'H5',
      poids: 57.0,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0 + n * 12.0,
      eloNbCourses: 18,
      eloVariationMois: 3.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
      scoreIA: 90.0 - n * 7.0,
      rang: n,
    );

/// Une course À VENIR (départ dans 2 h) à SIX partants, identité authentique.
ZtCourse _courseAVenir(DateTime maintenant) {
  final DateTime depart = maintenant.add(const Duration(hours: 2));
  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX DETAIL TOP5',
    heure: '${depart.hour.toString().padLeft(2, '0')}'
        ':${depart.minute.toString().padLeft(2, '0')}',
    distance: '2850',
    prix: '60000',
    type: 'Attelé',
    piste: 'Grande piste',
    categorie: 'D',
    isQuinte: true,
    isQuarte: false,
    pronosticZt: const <int>[1, 2, 3],
    partants: List<ZtPartant>.generate(6, (int i) => _p(i + 1)),
    dateStr: _fmt(maintenant),
    nombreDeclaresPartants: 6,
    offreParisPmu: const <String>['E_QUINTE_PLUS'],
    departEpochMs: depart.millisecondsSinceEpoch,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const Timeout delai = Timeout(Duration(seconds: 180));
  final List<Uri> urls = <Uri>[];

  testWidgets(
      'L8 — le détail de course rend les DIX pastilles de la projection '
      'sur les deux lignes (contrôle positif)', (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _courseAVenir(maintenant);
    final ZtReunion r = ZtReunion(
      code: 'R1',
      lieu: 'VINCENNES',
      discipline: 'Attelé',
      dateStr: c.dateStr,
      courses: <ZtCourse>[c],
    );

    ProjectionPronostics? ref;
    await tester.runAsync(() async {
      sqfliteFfiInit();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      SourceProjections.instance.invaliderTout();
      await IaMemoryService.instance.recharger();
      await PontElo.instance.fermer();
      PontElo.instance.utiliserFabrique(databaseFactoryFfi);
      final Directory racine =
          Directory.systemTemp.createTempSync('bloc3_detail_top5_');
      addTearDown(() {
        if (racine.existsSync()) racine.deleteSync(recursive: true);
      });
      final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
      expect(ok, isTrue, reason: 'HARNAIS : dépôt de test du détail ouvert');
      final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;
      final ResultatRaccordementT0 t0 =
          await RaccordementCycleT0(depot: depot).capturerSiAbsent(
        c,
        partantsProduits: IaPronosticEngine.analyserCourse(c),
        instantReference: maintenant,
      );
      expect(t0.issue, IssueRaccordementT0.captureEcrite,
          reason: 'HARNAIS : capture T₀ réellement écrite : $t0');
      final String cle =
          resoudreIdentiteT0(course: c, reunion: r).identite!.cleIdentite;
      ref = await ProjectionPronosticsService(depot: depot)
          .projeter(cleIdentite: cle, nombreAffiche: 5);
    });

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(360, 710);
    addTearDown(tester.view.reset);

    await sansDebordement(() async {
      await tester.pumpWidget(MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<PmuProvider>(create: (_) => PmuProvider()),
          ChangeNotifierProvider<DataRefreshService>.value(
              value: DataRefreshService.instance),
        ],
        child: MaterialApp(
          builder: cadreAdaptatif,
          navigatorObservers: [ObservateurZoom()],
          home: CourseDetailScreen(course: c, reunion: r, lectureSeule: true),
        ),
      ));
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      await tester.scrollUntilVisible(find.byType(BlocDoublePronostic), 130,
          scrollable: find
              .descendant(
                  of: find.byType(CourseDetailScreen),
                  matching: find.byWidgetPredicate((w) =>
                      w is Scrollable && w.axisDirection == AxisDirection.down))
              .last);
      //   ★ La lecture de la projection est une I/O SQLite réelle : sous
      //     `testWidgets` (zone FakeAsync) elle n'avance que si la main est
      //     rendue au VRAI asynchrone. Boucle BORNÉE.
      for (var i = 0;
          i < 120 && find.byType(PastilleNumeroAura).evaluate().length < 10;
          i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }

      final List<BlocDoublePronostic> blocs = tester
          .widgetList<BlocDoublePronostic>(find.byType(BlocDoublePronostic))
          .toList(growable: false);
      expect(blocs, hasLength(1),
          reason: 'TÉMOIN : le bloc des deux pronostics du détail est monté');
      expect(blocs.single.nombreAffiche, 5,
          reason: '★ le détail de course demande CINQ rangs (déjà ainsi avant '
              'TOP5 : contrôle positif)');

      final List<PastilleNumeroAura> past = tester
          .widgetList<PastilleNumeroAura>(find.descendant(
              of: find.byType(BlocDoublePronostic),
              matching: find.byType(PastilleNumeroAura)))
          .toList(growable: false);
      final List<String> refIa = ref!.ligneInitiale.selection
          .map((PartantPronostic p) => p.numero)
          .toList(growable: false);
      final List<String> refPmu = ref!.lignePmu.selection
          .map((PartantPronostic p) => p.numero)
          .toList(growable: false);
      debugPrint('[MESURE TOP5 DETAIL] pastilles=${past.length} '
          'IA=${past.take(5).map((PastilleNumeroAura p) => p.numero).toList()} '
          'PMU=${past.skip(5).map((PastilleNumeroAura p) => p.numero).toList()} '
          'refIA=$refIa refPMU=$refPmu urls=${urls.length}');

      expect(past, hasLength(10),
          reason: '★ dix pastilles rendues : cinq par ligne (mesuré : '
              '${past.length})');
      expect(refIa, hasLength(5),
          reason: '★ la projection offre cinq rangs IA');
      expect(refPmu, hasLength(5),
          reason: '★ la projection offre cinq rangs IA + PMU');
      expect(
          past.take(5).map((PastilleNumeroAura p) => p.numero).toList(), refIa,
          reason: '★ les cinq numéros de la ligne IA, dans l\'ordre de la '
              'projection de production');
      expect(
          past.skip(5).map((PastilleNumeroAura p) => p.numero).toList(), refPmu,
          reason:
              '★ les cinq numéros de la ligne IA + PMU, dans l\'ordre de la '
              'projection de production');
      expect(
          past.take(5).every((PastilleNumeroAura p) => p.aura == Aura.aucune),
          isTrue,
          reason: '★ §17 : la ligne IA ne porte aucune aura');

      for (final i in [3, 4, 8, 9]) {
        final pastille = find
            .descendant(
                of: find.byType(BlocDoublePronostic),
                matching: find.byType(PastilleNumeroAura))
            .at(i);
        await Scrollable.ensureVisible(tester.element(pastille), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(pastille);
        for (var j = 0;
            j < 100 && find.byType(FenetreExplicationAura).evaluate().isEmpty;
            j++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump(const Duration(milliseconds: 20));
        }
        await tester.pumpAndSettle();
        final fen = find.byType(FenetreExplicationAura);
        expect(fen, findsOneWidget, reason: 'ligne et rang index $i');
        expect(tester.widget<FenetreExplicationAura>(fen).cleIdentite,
            resoudreIdentiteT0(course: c, reunion: r).identite!.cleIdentite);
        await pincer(tester, centre: const Offset(180, 355));
        expect(find.byKey(const ValueKey('zoom-retour')), findsOneWidget);
        Navigator.of(tester.element(fen)).pop();
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('zoom-retour')), findsNothing);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(() => PontElo.instance.fermer());
    });
  }, timeout: delai);
}
