// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §2.4 : TÉMOINS DISCRIMINANTS DE L'AFFICHAGE DE LA DISTANCE
//
//  ── LE DÉFAUT QUE CES TÉMOINS INTERDISENT DE RÉINTRODUIRE ────────────────
//
//  Le champ `ZtCourse.distance` porte DÉJÀ son unité quand il vient du
//  programme PMU (`zone_turf_service.dart:989` : `distance: '${distanceM}m'`),
//  mais la valeur NUE (`'2100'`) existe aussi (cache local, fixtures, objets
//  construits à la main). Deux défauts en découlaient :
//    • un écran qui AJOUTAIT un « m » littéral rendait `'2100mm'`
//      (home_screen « Prochaines Courses » / « Conseil IA », conseils_screen,
//      races_screen — corrigés par `a2fb336`) ;
//    • un écran qui affichait le champ brut rendait `'2100'` sans unité sur
//      les valeurs nues (programme_screen, bet_bottom_sheet, course_detail,
//      favori_button, paris_detail) — corrigés ici, à l'AFFICHAGE seulement.
//
//  ── CE QUE CES TÉMOINS EXIGENT ────────────────────────────────────────────
//    A49-C-1  l'autorité commune `ZtCourse.formaterDistanceAffichage` /
//             `distanceAffichee` : `'2100'` → `'2100m'`, `'2100m'` →
//             `'2100m'`, jamais `'2100mm'`, vide/`?` → `'?'` ; et le champ
//             BRUT `distance` reste `'2100'` (modèle, `toJson`).
//    A49-C-2  `CourseDetailScreen` réel … A49-C-8 `ParisDetailScreen` réel :
//             le widget MONTÉ rend exactement `'2100m'`, aucune occurrence de
//             `\d+mm` dans l'arbre, et la course n'est pas mutée.
//    A49-C-9  persistance : `FavoriButton` → `AlertService` écrit la valeur
//             BRUTE `'2100'` dans `hippique_favorites_v1` (l'affichage est
//             normalisé, la donnée ne l'est pas).
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune assertion existante n'est modifiée,
//     aucun test supprimé, aucun skip ajouté. Aucune ligne de production n'est
//     touchée par ce fichier.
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

// ─────────────────────────────── Outils ────────────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Client de test : programme VIDE et WELL-FORMED. Il évite le HTTP 400 que
/// `flutter_test` rend à toute requête réelle (défaut de harnais, pas de
/// production).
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

/// Course dont la DISTANCE est le seul paramètre d'intérêt.
/// [distance] est passée TELLE QUELLE : c'est elle qu'on interroge.
ZtCourse _course({
  required String distance,
  int numCourse = 1,
  String nom = 'PRIX A49-C',
  String heure = '13:45',
  String dateStr = '',
  int? departEpochMs,
  String prix = '',
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: 'R1C$numCourse',
      nom: nom,
      heure: heure,
      distance: distance,
      prix: prix,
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

/// Tous les textes réellement rendus par l'arbre.
List<String> _textes(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((Text t) => t.data ?? t.textSpan?.toPlainText() ?? '')
    .where((String s) => s.isNotEmpty)
    .toList();

/// Aucune unité doublée nulle part (`'2100mm'`).
bool _doublonUnite(WidgetTester tester) => _textes(tester)
    .any((String t) => RegExp(r'\d+\s*mm\b').hasMatch(t));

/// Une valeur de distance rendue EXACTEMENT telle quelle, comme texte entier.
bool _distanceExacte(WidgetTester tester, String attendu) =>
    _textes(tester).any((String t) => t == attendu);

Future<void> _pomper(WidgetTester tester, [int tours = 30]) async {
  for (int i = 0; i < tours; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// Sème le CACHE LOCAL du jour puis le relit par le chemin de PRODUCTION
/// (`DataRefreshService.init()` → `_chargerCacheLocal()` → `ZtCourse.fromJson`).
/// C'est ce chemin qui porte la distance NUE dans le JSON.
Future<void> _semerCacheLocal(List<ZtReunion> reunions,
    {WidgetTester? tester}) async {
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
  if (tester != null) {
    // En `testWidgets`, la zone est FakeAsync : `Future.delayed` n'avance que
    // par `pump`. Le harnais doit donc pomper, pas attendre.
    await _pomper(tester, 60);
  } else {
    for (int i = 0; i < 60; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    await Future<void>.delayed(const Duration(milliseconds: 80));
    for (int i = 0; i < 60; i++) {
      await Future<void>.delayed(Duration.zero);
    }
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

  // ═══════════════════════════════════════════════════════════════════════
  //  A49-C-1 — L'AUTORITÉ COMMUNE
  // ═══════════════════════════════════════════════════════════════════════
  test('A49-C-1 — autorité commune : une seule unité, jamais deux, jamais '
      'aucune ; le champ BRUT reste intact', () {
    // Table de vérité de l'autorité.
    expect(ZtCourse.formaterDistanceAffichage('2100'), '2100m',
        reason: '★ une valeur nue reçoit son unité');
    expect(ZtCourse.formaterDistanceAffichage('2100m'), '2100m',
        reason: '★ une valeur déjà suffixée est rendue TELLE QUELLE');
    expect(ZtCourse.formaterDistanceAffichage('2100M'), '2100M',
        reason: '★ le suffixe majuscule est reconnu (aucun doublon)');
    expect(ZtCourse.formaterDistanceAffichage(''), '?',
        reason: '★ aucune unité inventée sur une valeur vide');
    expect(ZtCourse.formaterDistanceAffichage('?'), '?',
        reason: '★ la sentinelle d\'absence reste une sentinelle');
    expect(ZtCourse.formaterDistanceAffichage(' 2850 '), '2850m',
        reason: '★ les espaces sont ignorés');

    for (final String brut in <String>['2100', '2100m', '2100M', '2850']) {
      final String rendu = ZtCourse.formaterDistanceAffichage(brut);
      expect(rendu.endsWith('mm'), isFalse,
          reason: '★ « $brut » ne rend JAMAIS une unité doublée');
    }

    // Le getter d'instance est bien raccordé à la même autorité.
    final ZtCourse nue = _course(distance: '2100');
    expect(nue.distanceAffichee, ZtCourse.formaterDistanceAffichage('2100'),
        reason: '★ `distanceAffichee` délègue à l\'autorité commune');
    expect(nue.distanceAffichee, '2100m');

    // ★ LE CHAMP BRUT N'EST PAS MODIFIÉ PAR L'AFFICHAGE.
    expect(nue.distance, '2100',
        reason: '★ le champ brut garde sa valeur NUE');
    expect(nue.toJson()['distance'], '2100',
        reason: '★ la sérialisation persiste la valeur BRUTE, pas le rendu');

    final ZtCourse avecUnite = _course(distance: '2100m');
    expect(avecUnite.distanceAffichee, '2100m');
    expect(avecUnite.distance, '2100m',
        reason: '★ la valeur déjà suffixée n\'est pas ré-écrite');
    expect(avecUnite.toJson()['distance'], '2100m');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A49-C-2 / A49-C-3 — `CourseDetailScreen` (site corrigé : _infoItem)
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A49-C-2 — CourseDetailScreen : une distance NUE « 2100 » '
      's\'affiche « 2100m »', (WidgetTester tester) async {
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

    expect(_distanceExacte(tester, '2100m'), isTrue,
        reason: '★ le widget MONTÉ rend « 2100m » (textes : '
            '${_textes(tester).where((t) => t.contains('21')).toList()})');
    expect(_distanceExacte(tester, '2100'), isFalse,
        reason: '★ la valeur nue n\'est jamais rendue seule');
    expect(_doublonUnite(tester), isFalse,
        reason: '★ aucune unité doublée');
    expect(course.distance, '2100',
        reason: '★ le modèle n\'est pas muté par l\'affichage');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('A49-C-3 — CourseDetailScreen : « 2100m » reste « 2100m »',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _preparer();

    final ZtCourse course = _course(distance: '2100m');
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

    expect(_distanceExacte(tester, '2100m'), isTrue,
        reason: '★ la valeur déjà unitée reste « 2100m »');
    expect(_doublonUnite(tester), isFalse,
        reason: '★ surtout pas « 2100mm »');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A49-C-4 — `FavoriButton` (feuille de confirmation) + PERSISTANCE BRUTE
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A49-C-4 — FavoriButton : la feuille affiche « 2100m » mais '
      'PERSISTE la valeur brute « 2100 »', (WidgetTester tester) async {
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
            nomCourse: 'PRIX A49-C',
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

    // Ouvrir la feuille de confirmation par un appui RÉEL sur l'étoile.
    final Finder etoile = find.byIcon(Icons.star_outline_rounded);
    expect(etoile, findsOneWidget,
        reason: 'TÉMOIN : l\'étoile non-favorite est montée');
    await tester.tap(etoile);
    await _pomper(tester);

    expect(find.text('2100m'), findsOneWidget,
        reason: '★ la feuille affiche « 2100m » pour une source nue '
            '(textes : ${_textes(tester).where((t) => t.contains('21')).toList()})');
    expect(find.text('2100'), findsNothing,
        reason: '★ la valeur nue n\'est pas rendue seule');
    expect(_doublonUnite(tester), isFalse,
        reason: '★ aucune unité doublée');

    // Confirmer : l'écriture persistée doit porter la valeur BRUTE.
    final Finder confirmer = find.text('Ajouter aux favoris');
    expect(confirmer, findsOneWidget,
        reason: 'TÉMOIN : le bouton de confirmation est présent');
    await tester.tap(confirmer);
    await _pomper(tester);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final String? brut = prefs.getString(AlertService.favoritesKey);
    expect(brut, isNotNull,
        reason: '★ le favori a bien été persisté');
    final List<dynamic> liste = jsonDecode(brut!) as List<dynamic>;
    expect(liste, isNotEmpty,
        reason: '★ la liste persistée n\'est pas vide');
    final Map<String, dynamic> favori =
        Map<String, dynamic>.from(liste.first as Map);
    expect(favori['distance'], '2100',
        reason: '★ LA DONNÉE PERSISTÉE garde la valeur BRUTE « 2100 » — '
            'l\'affichage normalisé ne contamine jamais le stockage '
            '(favori : $favori)');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A49-C-5 — `BetBottomSheet` (en-tête)
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A49-C-5 — showBetSheet : une distance NUE « 2100 » s\'affiche '
      '« 2100m » dans l\'en-tête', (WidgetTester tester) async {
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
          reason: 'TÉMOIN : la vraie feuille de pari est ouverte');
      expect(_distanceExacte(tester, '2100m'), isTrue,
          reason: '★ l\'en-tête rend « 2100m » (textes : '
              '${_textes(tester).where((t) => t.contains('21')).toList()})');
      expect(_distanceExacte(tester, '2100'), isFalse,
          reason: '★ la valeur nue n\'est jamais rendue seule');
      expect(_doublonUnite(tester), isFalse,
          reason: '★ aucune unité doublée');
      expect(course.distance, '2100',
          reason: '★ le modèle n\'est pas muté par l\'affichage');
    }, _clientToutCourt);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A49-C-6 — `ProgrammeScreen` (distance NUE issue du CACHE LOCAL)
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A49-C-6 — ProgrammeScreen : une distance NUE du cache local '
      '« 2100 » s\'affiche « 2100m »', (WidgetTester tester) async {
    _preparer();
    final String jour = _fmt(DateTime.now());

    // ⚠️ `tester.runAsync` : `DataRefreshService.init()` arme un
    //    `Timer.periodic(15 min)` (production). Créé dans la zone FakeAsync du
    //    test, il ferait échouer `!timersPending` à la fin du corps du test —
    //    ce serait un défaut de HARNAIS, pas de production. Hors zone, il est
    //    un timer réel que le cadre de test ne réclame pas.
    await tester.runAsync(() => _semerCacheLocal(<ZtReunion>[
      _reunion(
        dateStr: jour,
        courses: <ZtCourse>[
          _course(distance: '2100', dateStr: jour, nom: 'PRIX A49-C PROG'),
        ],
      ),
    ]));

    // TÉMOIN : la course en RAM porte bien la valeur NUE.
    final ZtCourse enRam = DataRefreshService.instance.reunions
        .expand((ZtReunion r) => r.courses)
        .firstWhere((ZtCourse c) => c.nom == 'PRIX A49-C PROG');
    expect(enRam.distance, '2100',
        reason: 'HARNAIS : le cache local rend la distance NUE « 2100 »');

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

      expect(_distanceExacte(tester, '2100m'), isTrue,
          reason: '★ l\'écran rend « 2100m » (textes : '
              '${_textes(tester).where((t) => t.contains('21')).toList()})');
      expect(_distanceExacte(tester, '2100'), isFalse,
          reason: '★ la valeur nue n\'est jamais rendue seule');
      expect(_doublonUnite(tester), isFalse,
          reason: '★ aucune unité doublée');

      // ★ LE BRUT N'EST PAS MODIFIÉ PAR L'AFFICHAGE.
      expect(enRam.distance, '2100',
          reason: '★ la course en RAM garde sa valeur brute');
      expect(enRam.toJson()['distance'], '2100',
          reason: '★ la sérialisation garde la valeur brute');
    }, _clientProgrammeVide);

    CoteTrackerService.instance.arreter();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A49-C-7 — `HomeScreen` « Prochaines Courses » (ligne de course)
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A49-C-7 — HomeScreen « Prochaines Courses » : une distance NUE '
      '« 2100 » s\'affiche « 2100m » et JAMAIS « 2100mm »',
      (WidgetTester tester) async {
    _preparer();
    final DateTime maintenant = DateTime.now();
    final String jour = _fmt(maintenant);
    final int depart = maintenant
        .add(const Duration(hours: 2))
        .millisecondsSinceEpoch;

    await tester.runAsync(() => _semerCacheLocal(<ZtReunion>[
      _reunion(
        dateStr: jour,
        courses: <ZtCourse>[
          _course(
            distance: '2100',
            dateStr: jour,
            nom: 'PRIX A49-C ACCUEIL',
            departEpochMs: depart,
          ),
        ],
      ),
    ]));

    final ZtCourse enRam = DataRefreshService.instance.reunions
        .expand((ZtReunion r) => r.courses)
        .firstWhere((ZtCourse c) => c.nom == 'PRIX A49-C ACCUEIL');
    expect(enRam.distance, '2100',
        reason: 'HARNAIS : le cache local rend la distance NUE « 2100 »');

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

        // ★ La ligne de « Prochaines Courses » : '<lieu> • 2100m • …🐴'.
        final List<String> lignes = _textes(tester)
            .where((String t) => t.contains('•') && t.contains('🐴'))
            .toList();
        expect(lignes.any((String t) => t.startsWith('VINCENNES • 2100m • ')),
            isTrue,
            reason: '★ la ligne rend « VINCENNES • 2100m • … » — lignes : '
                '$lignes');
        expect(_doublonUnite(tester), isFalse,
            reason: '★ surtout PAS « 2100mm »');
        expect(enRam.distance, '2100',
            reason: '★ la course en RAM garde sa valeur brute');
      }, _clientProgrammeVide);
    } finally {
      FlutterError.onError = ancien;
    }

    CoteTrackerService.instance.arreter();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A49-C-8 — `ParisDetailScreen` : les DEUX affichages de distance
  //            (chip « 📏 » et ligne « Distance » de l'onglet Informations)
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A49-C-8 — ParisDetailScreen : les deux affichages de distance '
      'rendent « 2100m », sans unité doublée', (WidgetTester tester) async {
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
                        'libelle': 'PRIX A49-C PARIS',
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
      nomCourse: 'PRIX A49-C PARIS',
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

        // ★ Chips d'identité de course : « 📏 2100m ».
        expect(_distanceExacte(tester, '📏 2100m'), isTrue,
            reason: '★ la chip d\'identité rend « 📏 2100m » (textes : '
                '${_textes(tester).where((t) => t.contains('21')).toList()})');
        // ★ Ligne « Distance » de l'onglet Informations.
        expect(_distanceExacte(tester, '2100m'), isTrue,
            reason: '★ la ligne « Distance » rend « 2100m »');
        expect(_doublonUnite(tester), isFalse,
            reason: '★ aucune unité doublée');
      }, () => client);
    } finally {
      FlutterError.onError = ancien;
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
