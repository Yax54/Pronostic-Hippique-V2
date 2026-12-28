// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §2.4 : CONTRE-ÉPREUVE DISCRIMINANTE DE L'AFFICHAGE
//  DE LA DISTANCE  (exécutable sur `a19be80` ET sur le code corrigé)
//
//  ── OBJET ────────────────────────────────────────────────────────────────
//  Ce fichier ne référence AUCUN symbole introduit par le correctif
//  (`distanceAffichee`, `formaterDistanceAffichage`) : il ne mesure que ce
//  que l'utilisateur VOIT. Il compile donc à l'identique sur la base
//  `a19be80` et sur le code corrigé — condition d'une contre-épreuve
//  COMPORTEMENTALE, et non d'une erreur de compilation (§7.2).
//
//  ── CE QU'IL EXIGE ───────────────────────────────────────────────────────
//    CE-1  ProgrammeScreen     : course à distance NUE « 2100 » ⇒ « 2100m »
//    CE-2  CourseDetailScreen  : idem
//    CE-3  showBetSheet        : idem
//    CE-4  FavoriButton        : idem (feuille de confirmation)
//    CE-5  ParisDetailScreen   : idem (chip « 📏 » et ligne « Distance »)
//    CE-6  HomeScreen          : course à distance « 2100m » ⇒ « 2100m »
//                               (jamais « 2100mm »)
//    CE-7  invariant           : la valeur BRUTE n'est jamais modifiée par
//                               l'affichage (modèle, toJson, favori persisté)
//
//  ── RÉSULTAT ATTENDU ────────────────────────────────────────────────────
//    • sur `a19be80`         : CE-1 … CE-6 ÉCHOUENT (c'est le défaut) ;
//    • sur le code corrigé   : les sept PASSENT.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/course_detail_screen.dart';
import 'package:pronostic_hippique/screens/home_screen.dart';
import 'package:pronostic_hippique/screens/paris_detail_screen.dart';
import 'package:pronostic_hippique/screens/programme_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/bet_bottom_sheet.dart';
import 'package:pronostic_hippique/widgets/favori_button.dart';

import 'support/double_canal_file_notifs.dart';

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

http.Client _clientProgrammeVide() => MockClient((http.Request r) async =>
    http.Response(
      jsonEncode(<String, Object?>{
        'programme': <String, Object?>{'reunions': <Object?>[]},
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    ));

http.Client _clientToutCourt() =>
    MockClient((http.Request r) async => http.Response('{}', 200));

ZtPartant _partant(int num) => ZtPartant(
      numero: '$num',
      nom: 'CHEVAL_$num',
      driver: 'DRIVER_$num',
      entraineur: 'ENTR_$num',
      proprietaire: 'PROP_$num',
      gains: '${num * 10000}',
      record: '1\'1${num % 10}"0',
      musique: '1a2a3a4a5a',
      cote: '4.0',
      ageSexe: '5 M',
      poids: 57.0 + num,
      placeDepartInt: num,
      joursRepos: 10 + num,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'JOCKEY_$num|15|40|12',
      statsHippodromeCsv: 'VINCENNES|20|45|15',
      statsEntraineurCsv: 'ENTR_$num|12|33|8',
      eloRating: 1500.0,
      eloNbCourses: 20,
      eloVariationMois: 5.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: num * 5000,
      scoreIA: 70.0 - num,
    );

ZtCourse _course({
  required String distance,
  int numCourse = 1,
  String nom = 'PRIX CE A49-C',
  String heure = '13:45',
  String dateStr = '',
  int? departEpochMs,
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: 'R1C$numCourse',
      nom: nom,
      heure: heure,
      distance: distance,
      prix: '',
      type: 'Trot Attelé',
      piste: '',
      categorie: '',
      isQuinte: false,
      pronosticZt: const <int>[],
      partants: <ZtPartant>[_partant(1), _partant(2)],
      dateStr: dateStr,
      departEpochMs: departEpochMs,
    );

ZtReunion _reunion({
  required List<ZtCourse> courses,
  String code = 'R1',
  String lieu = 'VINCENNES',
  String dateStr = '',
}) =>
    ZtReunion(
      code: code,
      lieu: lieu,
      discipline: 'Trot Attelé',
      dateStr: dateStr,
      courses: courses,
    );

List<String> _textes(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((Text t) => t.data ?? t.textSpan?.toPlainText() ?? '')
    .where((String s) => s.isNotEmpty)
    .toList();

bool _doublonUnite(WidgetTester tester) =>
    _textes(tester).any((String t) => RegExp(r'\d+\s*mm\b').hasMatch(t));

bool _rendu(WidgetTester tester, String attendu) =>
    _textes(tester).any((String t) => t == attendu);

Future<void> _pomper(WidgetTester tester, [int tours = 30]) async {
  for (int i = 0; i < tours; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _semerCacheLocal(List<ZtReunion> reunions) async {
  final String cle = 'cache_reunions_${_fmt(DateTime.now())}';
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': json.encode(<String, Object?>{
      'nbMisesAJour': 0,
      'calibrationScore': 50.0,
    }),
    'ia_seuils_v1': json.encode(<String, Object?>{}),
    'ia_precision_v2': json.encode(<String, Object?>{}),
    'ia_stats_labels_v1': json.encode(<String, Object?>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
    cle: json.encode(reunions
        .map((ZtReunion r) => <String, Object?>{
              'code': r.code,
              'lieu': r.lieu,
              'discipline': r.discipline,
              'dateStr': r.dateStr,
              'courses': r.courses.map((ZtCourse c) => c.toJson()).toList(),
            })
        .toList()),
    '${cle}_ts': DateTime.now().millisecondsSinceEpoch,
  });

  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await IaMemoryService.instance.recharger();
  await http.runWithClient(
      () => DataRefreshService.init(), _clientProgrammeVide);
  for (int i = 0; i < 60; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  await Future<void>.delayed(const Duration(milliseconds: 80));
  for (int i = 0; i < 60; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void _preparer() {
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ── CE-1 : ProgrammeScreen ─────────────────────────────────────────────
  testWidgets('CE-1 — ProgrammeScreen : distance NUE « 2100 » ⇒ « 2100m »',
      (WidgetTester tester) async {
    _preparer();
    final String jour = _fmt(DateTime.now());
    await tester.runAsync(() => _semerCacheLocal(<ZtReunion>[
          _reunion(dateStr: jour, courses: <ZtCourse>[
            _course(distance: '2100', dateStr: jour, nom: 'PRIX CE PROG'),
          ]),
        ]));

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 4000);
    addTearDown(tester.view.reset);

    await http.runWithClient(() async {
      await tester.pumpWidget(MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<DataRefreshService>.value(
              value: DataRefreshService.instance),
          ChangeNotifierProvider<NavigationNotifier>(
              create: (_) => NavigationNotifier()),
          ChangeNotifierProvider<PmuProvider>(create: (_) => PmuProvider()),
          ChangeNotifierProvider<AlertService>.value(
              value: AlertService.instance),
        ],
        child: const MaterialApp(home: ProgrammeScreen()),
      ));
      await _pomper(tester, 40);

      expect(_rendu(tester, '2100m'), isTrue,
          reason: '★ ProgrammeScreen doit rendre « 2100m » pour une distance '
              'NUE « 2100 » — textes : '
              '${_textes(tester).where((t) => t.contains('21')).toList()}');
      expect(_doublonUnite(tester), isFalse, reason: '★ aucun doublon');
    }, _clientProgrammeVide);

    CoteTrackerService.instance.arreter();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
  });

  // ── CE-2 : CourseDetailScreen ──────────────────────────────────────────
  testWidgets('CE-2 — CourseDetailScreen : distance NUE « 2100 » ⇒ « 2100m »',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _preparer();

    final ZtCourse course = _course(distance: '2100');
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 4000);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: CourseDetailScreen(
        course: course,
        reunion: _reunion(courses: <ZtCourse>[course]),
        lectureSeule: true,
      ),
    ));
    await _pomper(tester);

    expect(_rendu(tester, '2100m'), isTrue,
        reason: '★ CourseDetailScreen doit rendre « 2100m » — textes : '
            '${_textes(tester).where((t) => t.contains('21')).toList()}');
    expect(_rendu(tester, '2100'), isFalse,
        reason: '★ la valeur nue ne doit jamais être rendue seule');
    expect(_doublonUnite(tester), isFalse, reason: '★ aucun doublon');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ── CE-3 : showBetSheet ────────────────────────────────────────────────
  testWidgets('CE-3 — showBetSheet : distance NUE « 2100 » ⇒ « 2100m »',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _preparer();

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 5000);
    addTearDown(tester.view.reset);

    final ZtCourse course = _course(distance: '2100', heure: '13h50');
    final ZtReunion reunion = _reunion(courses: <ZtCourse>[course]);

    await http.runWithClient(() async {
      final PmuProvider pmu = PmuProvider();
      await tester.pumpWidget(MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<PmuProvider>.value(value: pmu),
          ChangeNotifierProvider<DataRefreshService>.value(
              value: DataRefreshService.instance),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (BuildContext ctx) => TextButton(
                onPressed: () => showBetSheet(
                  ctx,
                  reunion: reunion,
                  course: course,
                  alertService: AlertService.instance,
                  onBetPlaced: () {},
                ),
                child: const Text('OUVRIR'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('OUVRIR'));
      await _pomper(tester);

      expect(find.text('💰 Placer un pari'), findsOneWidget,
          reason: 'TÉMOIN : la feuille est ouverte');
      expect(_rendu(tester, '2100m'), isTrue,
          reason: '★ l\'en-tête doit rendre « 2100m » — textes : '
              '${_textes(tester).where((t) => t.contains('21')).toList()}');
      expect(_doublonUnite(tester), isFalse, reason: '★ aucun doublon');
    }, _clientToutCourt);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ── CE-4 : FavoriButton ────────────────────────────────────────────────
  testWidgets('CE-4 — FavoriButton : distance NUE « 2100 » ⇒ « 2100m »',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _preparer();

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 4000);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: FavoriButton(
            numR: 1,
            numC: 1,
            nomCourse: 'PRIX CE A49-C',
            hippodrome: 'VINCENNES',
            scoreIA: 70.0,
            heure: '13:45',
            distance: '2100',
            prix: '',
          ),
        ),
      ),
    ));
    await _pomper(tester);

    await tester.tap(find.byIcon(Icons.star_outline_rounded));
    await _pomper(tester);

    expect(find.text('2100m'), findsOneWidget,
        reason: '★ la feuille doit rendre « 2100m » — textes : '
            '${_textes(tester).where((t) => t.contains('21')).toList()}');
    expect(find.text('2100'), findsNothing,
        reason: '★ la valeur nue ne doit jamais être rendue seule');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ── CE-5 : ParisDetailScreen ───────────────────────────────────────────
  testWidgets('CE-5 — ParisDetailScreen : chip « 📏 » et ligne « Distance » '
      '⇒ « 2100m »', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _preparer();

    final DateTime maintenant = DateTime.now();
    final String jour = _fmt(maintenant);
    final int heureMs =
        maintenant.add(const Duration(hours: 3)).millisecondsSinceEpoch;

    final http.Client client = MockClient((http.Request request) async {
      const Map<String, String> entetes = <String, String>{
        'content-type': 'application/json'
      };
      final String p = request.url.path;
      if (p.contains('rapports-definitifs')) {
        return http.Response('[]', 200, headers: entetes);
      }
      if (p.contains('participants')) {
        return http.Response(
            jsonEncode(<String, Object?>{
              'participants': <Map<String, Object?>>[
                <String, Object?>{'numPmu': 7, 'nom': 'CHEVAL_7', 'cote': 2.5},
                <String, Object?>{'numPmu': 3, 'nom': 'CHEVAL_3', 'cote': 8.0},
              ],
            }),
            200,
            headers: entetes);
      }
      if (p.contains('programme')) {
        return http.Response(
            jsonEncode(<String, Object?>{
              'programme': <String, Object?>{
                'reunions': <Map<String, Object?>>[
                  <String, Object?>{
                    'numOfficiel': 1,
                    'statut': 'PROGRAMMEE',
                    'hippodrome': <String, Object?>{
                      'libelleLong': 'VINCENNES (FRANCE)',
                      'libelleCourt': 'VINCENNES',
                    },
                    'courses': <Map<String, Object?>>[
                      <String, Object?>{
                        'numOrdre': 1,
                        'libelle': 'PRIX CE PARIS',
                        'distance': 2100,
                        'montantPrix': 50000,
                        'discipline': 'TROT_ATTELE',
                        'nombreDeclaresPartants': 2,
                        'heureDepart': heureMs,
                        'dateStr': jour,
                        'paris': <Map<String, Object?>>[
                          <String, Object?>{'typePari': 'E_SIMPLE_GAGNANT'}
                        ],
                      },
                    ],
                  },
                ],
              },
            }),
            200,
            headers: entetes);
      }
      return http.Response('{}', 200, headers: entetes);
    });

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 3200);
    addTearDown(tester.view.reset);

    final TrackedCourse ticket = TrackedCourse(
      numReunion: 1,
      numCourse: 1,
      nomCourse: 'PRIX CE PARIS',
      hippodrome: 'VINCENNES',
      heureDepart: maintenant.add(const Duration(hours: 3)),
      jourProgramme: jour,
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: 10.0,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[7],
      numerosDansOrdre: const <int>[7],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      scoreIA: 70.0,
      cote: 2.5,
    );

    final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails d) {
      if (d.toString().contains('overflowed')) return;
      ancien?.call(d);
    };
    try {
      await http.runWithClient(() async {
        final PmuProvider pmu = PmuProvider();
        await tester.pumpWidget(MultiProvider(
          providers: <ChangeNotifierProvider<ChangeNotifier>>[
            ChangeNotifierProvider<PmuProvider>.value(value: pmu),
            ChangeNotifierProvider<NavigationNotifier>(
                create: (_) => NavigationNotifier()),
            ChangeNotifierProvider<DataRefreshService>.value(
                value: DataRefreshService.instance),
            ChangeNotifierProvider<AlertService>.value(
                value: AlertService.instance),
            ChangeNotifierProvider<IaMemoryService>.value(
                value: IaMemoryService.instance),
          ],
          child: MaterialApp(
            home: ParisDetailScreen(
              tracked: ticket,
              alertSvc: AlertService.instance,
            ),
          ),
        ));
        await _pomper(tester, 40);

        expect(_rendu(tester, '📏 2100m'), isTrue,
            reason: '★ la chip doit rendre « 📏 2100m » — textes : '
                '${_textes(tester).where((t) => t.contains('21')).toList()}');
        expect(_rendu(tester, '2100m'), isTrue,
            reason: '★ la ligne « Distance » doit rendre « 2100m »');
        expect(_doublonUnite(tester), isFalse, reason: '★ aucun doublon');
      }, () => client);
    } finally {
      FlutterError.onError = ancien;
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ── CE-6 : HomeScreen « Prochaines Courses » ───────────────────────────
  testWidgets('CE-6 — HomeScreen « Prochaines Courses » : « 2100m » reste '
      '« 2100m », jamais « 2100mm »', (WidgetTester tester) async {
    _preparer();
    final DateTime maintenant = DateTime.now();
    final String jour = _fmt(maintenant);
    final int depart =
        maintenant.add(const Duration(hours: 2)).millisecondsSinceEpoch;

    await tester.runAsync(() => _semerCacheLocal(<ZtReunion>[
          _reunion(dateStr: jour, courses: <ZtCourse>[
            _course(
              distance: '2100m',
              dateStr: jour,
              nom: 'PRIX CE ACCUEIL',
              departEpochMs: depart,
            ),
          ]),
        ]));

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 4000);
    addTearDown(tester.view.reset);

    final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails d) {
      if (d.toString().contains('overflowed')) return;
      ancien?.call(d);
    };
    try {
      await http.runWithClient(() async {
        await tester.pumpWidget(MultiProvider(
          providers: <ChangeNotifierProvider<ChangeNotifier>>[
            ChangeNotifierProvider<DataRefreshService>.value(
                value: DataRefreshService.instance),
            ChangeNotifierProvider<NavigationNotifier>(
                create: (_) => NavigationNotifier()),
            ChangeNotifierProvider<AlertService>.value(
                value: AlertService.instance),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ));
        await _pomper(tester, 40);

        final List<String> lignes = _textes(tester)
            .where((String t) => t.contains('•') && t.contains('🐴'))
            .toList();
        expect(lignes.any((String t) => t.startsWith('VINCENNES • 2100m • ')),
            isTrue,
            reason: '★ la ligne doit rendre « VINCENNES • 2100m • … » — '
                'lignes : $lignes');
        expect(_doublonUnite(tester), isFalse,
            reason: '★ surtout PAS « 2100mm »');
      }, _clientProgrammeVide);
    } finally {
      FlutterError.onError = ancien;
    }

    CoteTrackerService.instance.arreter();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
  });

  // ── CE-7 : invariant du brut ───────────────────────────────────────────
  testWidgets('CE-7 — invariant : l\'affichage ne modifie JAMAIS la valeur '
      'BRUTE (modèle, toJson, favori persisté)', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _preparer();

    final ZtCourse nue = _course(distance: '2100');
    expect(nue.distance, '2100',
        reason: '★ le modèle garde la valeur nue');
    expect(nue.toJson()['distance'], '2100',
        reason: '★ la sérialisation garde la valeur nue');

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 4000);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: FavoriButton(
            numR: 1,
            numC: 1,
            nomCourse: 'PRIX CE A49-C',
            hippodrome: 'VINCENNES',
            scoreIA: 70.0,
            heure: '13:45',
            distance: '2100',
            prix: '',
          ),
        ),
      ),
    ));
    await _pomper(tester);

    await tester.tap(find.byIcon(Icons.star_outline_rounded));
    await _pomper(tester);
    await tester.tap(find.text('Ajouter aux favoris'));
    await _pomper(tester);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final String? brut = prefs.getString(AlertService.favoritesKey);
    expect(brut, isNotNull, reason: '★ le favori est persisté');
    final List<dynamic> liste = jsonDecode(brut!) as List<dynamic>;
    final Map<String, dynamic> favori =
        Map<String, dynamic>.from(liste.first as Map);
    expect(favori['distance'], '2100',
        reason: '★ la DONNÉE PERSISTÉE reste la valeur BRUTE (favori : $favori)');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
