// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §5.4 : « PROCHAINES COURSES » DE L'ACCUEIL DOIT MONTRER
//  LA RÉUNION PARENTE RÉELLE DE CHAQUE COURSE — TÉMOINS PERMANENTS
//
//  ── LE DÉFAUT QUE CES TÉMOINS INTERDISENT DE RÉINTRODUIRE ────────────────
//
//  Avant correction, `_buildProchainesCourses` retrouvait la réunion d'une
//  course par son seul NUMÉRO :
//
//      _reunions.firstWhere((r) => r.courses.any((rc) => rc.numCourse == c.numCourse))
//
//  et, à défaut, fabriquait une réunion bidon `ZtReunion(code:'?', lieu:'?')`.
//
//  Deux réunions du même programme peuvent porter un `C1` (R1C1 et R2C1) :
//  la ligne de la R2C1 affichait alors le LIEU de la R1, et le toucher
//  poussait `CourseDetailScreen` avec la MAUVAISE réunion parente — donc les
//  partants, l'hippodrome et le pronostic d'une autre course.
//
//  ── CE QUE CES TÉMOINS EXIGENT ───────────────────────────────────────────
//
//   ① chaque ligne affiche le lieu et la distance de SA PROPRE réunion ;
//   ② toucher la ligne de la R2C1 pousse `CourseDetailScreen` avec
//      `reunion.code == 'R2'`, `reunion.lieu == 'DEAUVILLE'` et la course
//      `distance == '2100m'` — pas la R1 ;
//   ③ aucune réunion inventée (`code: '?'`) n'apparaît ;
//   ④ la R1C1 n'est pas déplacée par la présence de la R2C1.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune ligne de production n'est modifiée,
//     aucune assertion n'est affaiblie, aucun service n'est contourné : le
//     réseau PMU est substitué par `http.runWithClient` + `MockClient` et les
//     données traversent le chemin de PRODUCTION (`DataRefreshService.refresh`
//     → `ZoneTurfService.chargerProgramme` → `_reunions`).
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
import 'package:pronostic_hippique/screens/course_detail_screen.dart';
import 'package:pronostic_hippique/screens/home_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import 'support/double_canal_file_notifs.dart';

// ─────────────────────────────── Réseau simulé ─────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Deux réunions du MÊME programme, chacune avec un `C1` :
///   • R1 VINCENNES  C1 — distance 2850 m
///   • R2 DEAUVILLE  C1 — distance 2100 m
/// Les deux partent dans le futur (la fenêtre de l'accueil est « depuis
/// 30 minutes »).
String _corpsProgramme(DateTime maintenant) {
  final int ts = maintenant.add(const Duration(hours: 2)).millisecondsSinceEpoch;
  final String date = _fmt(maintenant);

  Map<String, Object?> reunion(int numOfficiel, String lieu, String nom,
          int distance) =>
      <String, Object?>{
        'numOfficiel': numOfficiel,
        'statut': 'PROGRAMMEE',
        'hippodrome': <String, Object?>{
          'libelleLong': '$lieu (FRANCE)',
          'libelleCourt': lieu,
        },
        'courses': <Map<String, Object?>>[
          <String, Object?>{
            'numOrdre': 1,
            'libelle': nom,
            'distance': distance,
            'montantPrix': 60000,
            'discipline': 'TROT_ATTELE',
            'nombreDeclaresPartants': 2,
            'heureDepart': ts,
            'dateStr': date,
            'paris': <Map<String, Object?>>[
              <String, Object?>{'typePari': 'E_SIMPLE_GAGNANT'}
            ],
          },
        ],
      };

  return jsonEncode(<String, Object?>{
    'programme': <String, Object?>{
      'reunions': <Map<String, Object?>>[
        reunion(1, 'VINCENNES', 'PRIX A48-Y VINCENNES', 2850),
        reunion(2, 'DEAUVILLE', 'PRIX A48-Y DEAUVILLE', 2100),
      ],
    },
  });
}

String _corpsPartants() => jsonEncode(<String, Object?>{
      'participants': <Map<String, Object?>>[
        <String, Object?>{'numPmu': 7, 'nom': 'CHEVAL_7', 'cote': 2.5},
        <String, Object?>{'numPmu': 3, 'nom': 'CHEVAL_3', 'cote': 8.0},
      ],
    });

Future<T> _avecReseau<T>(
  Future<T> Function() action, {
  required DateTime maintenant,
}) {
  final String programme = _corpsProgramme(maintenant);
  final String partants = _corpsPartants();
  final MockClient client = MockClient((http.Request request) async {
    const Map<String, String> entetes = <String, String>{
      'content-type': 'application/json'
    };
    final String p = request.url.path;
    if (p.contains('rapports-definitifs')) {
      return http.Response('[]', 200, headers: entetes);
    }
    if (p.contains('participants')) {
      return http.Response(partants, 200, headers: entetes);
    }
    if (p.contains('programme')) {
      return http.Response(programme, 200, headers: entetes);
    }
    return http.Response('{}', 200, headers: entetes);
  });
  return http.runWithClient(action, () => client);
}

// ─────────────────────────────── Outils ────────────────────────────────────

/// Tous les textes réellement rendus par l'arbre.
List<String> _textes(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((Text t) => t.data ?? '')
    .where((String s) => s.isNotEmpty)
    .toList();

/// La ligne « Prochaines Courses » d'une course : son sous-titre porte
/// `'$lieu • ${course.distance}m • ${course.type} • N🐴'`.
/// Le sous-titre de la ligne « Prochaines Courses » se lit désormais
/// `'<lieu> • <distance normalisée> • <type> • N🐴'` — UNE SEULE unité.
/// Le défaut corrigé : l'accueil ajoutait un « m » littéral à `course.distance`
/// qui portait DÉJÀ l'unité (`'2100m'`) ⇒ `'2100mm'`. Les témoins EXIGENT
/// désormais le rendu correct et INTERDISENT le doublon.
bool _ligneRendue(WidgetTester tester, String lieu, String distance) =>
    _textes(tester).any((String t) =>
        t.startsWith('$lieu • $distance • ') && t.contains('🐴'));

/// Le texte EXACT de la ligne « Prochaines Courses » d'une course — le marqueur
/// `🐴` est propre à cette section (les autres cartes affichent le prix).
Finder _ligneTextuelle(String lieu, String distance) =>
    find.byWidgetPredicate((Widget w) =>
        w is Text &&
        (w.data ?? '').startsWith('$lieu • $distance • ') &&
        (w.data ?? '').contains('🐴'));

/// ★ Contre-épreuve d'affichage : aucune ligne ne doit porter deux unités.
bool _doublonUniteRendu(WidgetTester tester) => _textes(tester)
    .any((String t) => RegExp(r'\dmmm?|\d+mm\b').hasMatch(t));

Future<void> _preparer() async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': json.encode(<String, double>{
      'forme': 0.25,
      'gains': 0.13,
      'record': 0.10,
    }),
    'ia_seuils_v1': json.encode(<String, Object>{}),
    'ia_precision_v2': json.encode(<String, Object>{}),
    'ia_stats_labels_v1': json.encode(<String, Object>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
  });
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await AlertService.instance.recharger();
}

Future<void> _monterAccueil(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 4000);
  addTearDown(tester.view.reset);

  final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    // Les débordements de rendu préexistants ne concernent pas ce témoin.
    if (details.toString().contains('overflowed')) return;
    ancien?.call(details);
  };
  try {
    await tester.pumpWidget(
      MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<DataRefreshService>.value(
              value: DataRefreshService.instance),
          ChangeNotifierProvider<NavigationNotifier>(
              create: (_) => NavigationNotifier()),
          ChangeNotifierProvider<AlertService>.value(
              value: AlertService.instance),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    CoteTrackerService.instance.arreter();
    DataRefreshService.instance.dispose();
  });

  testWidgets(
      'A48-Y-1 — deux réunions du même programme portent chacune un C1 : '
      'chaque ligne de « Prochaines Courses » montre SA réunion',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    await _preparer();

    await _avecReseau(() async {
      await _monterAccueil(tester);

      // Le cycle de rafraîchissement alimente `_reunions` par le chemin de
      // PRODUCTION (réseau → ZoneTurfService → DataRefreshService).
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      final List<String> lieux =
          DataRefreshService.instance.reunions.map((r) => r.code).toList();
      expect(lieux, <String>['R1', 'R2'],
          reason: 'TÉMOIN : les deux réunions sont bien chargées');

      // ★ ① La R1C1 montre VINCENNES, la R2C1 montre DEAUVILLE.
      expect(_ligneRendue(tester, 'DEAUVILLE', '2100m'), isTrue,
          reason: '★ la R2C1 affiche le lieu de SA réunion (DEAUVILLE) — '
              'textes rendus : ${_textes(tester).where((t) => t.contains("•")).toList()}');
      expect(_ligneRendue(tester, 'VINCENNES', '2850m'), isTrue,
          reason: '★ la R1C1 affiche le lieu de SA réunion (VINCENNES)');

      // ★ Le défaut mesuré : la R2C1 empruntait le lieu de la R1.
      expect(_ligneRendue(tester, 'VINCENNES', '2100m'), isFalse,
          reason: '★ JAMAIS le lieu de la R1 sur la course de la R2');
      expect(_ligneRendue(tester, 'DEAUVILLE', '2850m'), isFalse,
          reason: '★ JAMAIS le lieu de la R2 sur la course de la R1');

      // ★ ②-bis AFFICHAGE DE LA DISTANCE : une seule unité, jamais deux.
      expect(_doublonUniteRendu(tester), isFalse,
          reason: '★ AUCUN doublon d\'unité (« 2100mm », « 2850mm ») : '
              '${_textes(tester).where((t) => t.contains("m •")).toList()}');
      expect(_textes(tester).any((String t) => t.contains('2850mm')), isFalse,
          reason: '★ « 2850mm » interdit');
      expect(_textes(tester).any((String t) => t.contains('2100mm')), isFalse,
          reason: '★ « 2100mm » interdit');

      // ★ ③ Aucune réunion inventée : le `?` de `ZtReunion(code:'?')` ne
      //    doit pas apparaître comme lieu.
      expect(
          _textes(tester).any((String t) => t.startsWith('? • ')), isFalse,
          reason: '★ aucune réunion fabriquée « ? » dans les prochaines courses');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    }, maintenant: maintenant);
  });

  testWidgets(
      'A48-Y-2 — toucher la ligne de la R2C1 ouvre la course avec SA réunion '
      'parente (R2 / DEAUVILLE), jamais la R1',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    await _preparer();

    await _avecReseau(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      // La ligne à toucher : celle dont le sous-titre porte DEAUVILLE/2100m.
      final Finder cible = _ligneTextuelle('DEAUVILLE', '2100m');
      expect(cible, findsOneWidget,
          reason: 'TÉMOIN : la ligne de la R2C1 doit être rendue pour être '
              'touchée');

      await tester.tap(cible, warnIfMissed: false);
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(find.byType(CourseDetailScreen), findsOneWidget,
          reason: '★ le toucher pousse bien l\'écran de la course');

      // ★ ② La réunion parente transmise est celle de la COURSE touchée.
      final CourseDetailScreen ecran =
          tester.widget<CourseDetailScreen>(find.byType(CourseDetailScreen));
      expect(ecran.reunion.code, 'R2',
          reason: '★ la réunion parente est R2 — pas la R1 qui porte aussi un C1');
      expect(ecran.reunion.lieu, 'DEAUVILLE',
          reason: '★ le lieu transmis est celui de la R2');
      expect(ecran.course.numCourse, 1);
      expect(ecran.course.distance, '2100m',
          reason: '★ la course transmise est bien la R2C1 (2100 m)');

      // L'en-tête de l'écran poussé le dit aussi, à l'écran.
      expect(
          _textes(tester).any((String t) => t.contains('DEAUVILLE • C1 •')),
          isTrue,
          reason: '★ l\'en-tête affiche DEAUVILLE • C1 • …');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    }, maintenant: maintenant);
  });

  testWidgets(
      'A48-Y-3 — la R1C1 conserve sa propre réunion quand une R2C1 existe',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    await _preparer();

    await _avecReseau(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      final Finder cible = _ligneTextuelle('VINCENNES', '2850m');
      expect(cible, findsOneWidget,
          reason: 'TÉMOIN : la ligne de la R1C1 doit être rendue');

      await tester.tap(cible, warnIfMissed: false);
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      final CourseDetailScreen ecran =
          tester.widget<CourseDetailScreen>(find.byType(CourseDetailScreen));
      expect(ecran.reunion.code, 'R1');
      expect(ecran.reunion.lieu, 'VINCENNES');
      expect(ecran.course.distance, '2850m');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    }, maintenant: maintenant);
  });
}
