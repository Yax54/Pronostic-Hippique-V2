import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'package:pronostic_hippique/main.dart';
import 'package:pronostic_hippique/services/widget_service.dart';
import 'package:pronostic_hippique/services/source_projections.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/adaptateur_identite_t0.dart';
import 'package:pronostic_hippique/screens/course_detail_screen.dart';
import 'package:pronostic_hippique/screens/widget_setup_screen.dart';
import 'bloc3_lot7_formats_test.dart' show sansDebordement;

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
  const canal = MethodChannel('com.racepredictor.predict/widget');
  const lien = MethodChannel('com.racepredictor.predict/deep_link');
  final messager =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final dr = DataRefreshService.instance;
  final c = _courseAVenir(DateTime.now());
  final r = ZtReunion(
      code: 'R1',
      lieu: 'VINCENNES',
      discipline: 'Attelé',
      dateStr: c.dateStr,
      courses: [c]);
  final cle = resoudreIdentiteT0(course: c, reunion: r).identite!.cleIdentite;
  final envois = <Map<String, String>>[];
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    envois.clear();
    messager.setMockMethodCallHandler(canal, (appel) async {
      if (appel.method == 'updateWidget') {
        envois.add(Map<String, String>.from(appel.arguments as Map));
        return true;
      }
      if (appel.method == 'getWidgetCount') return 2;
      if (appel.method == 'lireWidgetData') {
        return envois.isEmpty ? {} : envois.last;
      }
      return null;
    });
  });
  tearDown(() {
    messager.setMockMethodCallHandler(canal, null);
    dr.reunions.clear();
  });
  test(
      'L9 refus des doublons, des homonymes et du type historique sans identité',
      () async {
    expect(WidgetService.resoudreCible([r, r], cle), isNull);
    expect(WidgetService.resoudreCible([r], 'R1C1'), isNull);
    final autre = r.copyWith(
        dateStr: '01012020', courses: [c.copyWith(dateStr: '01012020')]);
    expect(WidgetService.resoudreCible([autre], cle), isNull);
    expect(WidgetService.resoudreCible([autre, r], cle)?.course, same(c));
    await expectLater(
        WidgetService.updateFromOpportunities(['R1C1']), throwsArgumentError);
    expect(envois, isEmpty);
  });
  testWidgets('L9 deux instances et publication manuelle depuis le programme',
      (t) async {
    dr.reunions.add(r);
    await t.pumpWidget(const MaterialApp(home: WidgetSetupScreen()));
    await t.pumpAndSettle();
    expect(find.textContaining('Widgets installés — 2'), findsOneWidget);
    await t.tap(find.text('Actualiser depuis le programme chargé'));
    await t.pumpAndSettle();
    expect(envois.single['widget_cle'], cle);
    expect(find.textContaining('dernière écriture'), findsOneWidget);
  });
  testWidgets(
      'L9 consommation native simulée, aucune course voisine, reprise et invalidation',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1024, 1000);
    addTearDown(t.view.reset);
    Future<void> tap(String id) async {
      await messager.handlePlatformMessage(
          lien.name,
          lien.codec.encodeMethodCall(MethodCall(
              'openCourse', {'tab': 'widget_course', 'courseKey': id})),
          (_) {});
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
    }

    await sansDebordement(() async {
      await t.pumpWidget(const PronosticHippiqueApp());
      await t.pump();
      final nav =
          t.element(find.byType(MainNavigation)).read<NavigationNotifier>();
      await tap('ci_0000000000000000');
      expect(nav.index, 2);
      expect(find.byType(CourseDetailScreen), findsNothing);
      dr.reunions.add(r);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      expect(envois.last['widget_cle'], cle);
      final nb = envois.length;
      SourceProjections.instance.invalider(cle);
      await t.pump();
      expect(envois.length, greaterThan(nb));
      await tap(cle);
      final fiche =
          t.widget<CourseDetailScreen>(find.byType(CourseDetailScreen));
      expect(fiche.course, same(c));
      expect(fiche.lectureSeule, isTrue);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 15));
      final fin = envois.length;
      SourceProjections.instance.invalider(cle);
      await t.pump();
      expect(envois, hasLength(fin));
    });
  });
}
