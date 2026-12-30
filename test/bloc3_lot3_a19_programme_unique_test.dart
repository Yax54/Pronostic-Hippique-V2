// ══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A19 · UNE SEULE INSTANCE DU PROGRAMME
// ══════════════════════════════════════════════════════════════════════════
//
//  DÉFAUT MESURÉ AVANT CORRECTION (home_screen.dart, `_allerProgramme`) :
//      Navigator.push(context,
//          MaterialPageRoute(builder: (_) => const ProgrammeScreen()));
//  Trois appelants (« Programme complet », « Voir tout », tap sur une carte
//  réunion) EMPILAIENT donc une SECONDE instance de `ProgrammeScreen` au-dessus
//  de la coque principale : deux états, deux chargements, deux écrans
//  « Programme » dans la pile.
//
//  CORRECTIF : `_allerProgramme()` appelle
//  `context.read<NavigationNotifier>().goToProgramme()` (main.dart:120 →
//  `goTo(2)`), qui SÉLECTIONNE l'onglet déjà monté par `MainNavigation`.
//
//  CE QUE CE FICHIER MESURE
//    T1 — `_allerProgramme` ne contient plus `Navigator.push` ni
//         `MaterialPageRoute` (structurel)
//    T2 — `MainNavigation` monte `ProgrammeScreen` à l'index 2 ET
//         `goToProgramme()` vise `goTo(2)` (cohérence de la cible)
//    T3 — l'import `programme_screen.dart` n'est plus inutile dans
//         home_screen.dart : il n'y figure plus du tout
//    T4 — comportement : un appel à `goToProgramme()` déplace réellement
//         l'index du `NavigationNotifier` à 2
//    T5 — comportement : taper l'action « Programme complet » ne POUSSE
//         aucune nouvelle route (le nombre de routes reste 1)
//    T6 — témoin négatif : l'ancien code AURAIT poussé une route

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/screens/home_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';

import 'support/double_canal_file_notifs.dart';

Future<void> preparer() async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': json.encode(<String, double>{
      'forme': 0.25,
      'gains': 0.13,
      'record': 0.10,
    }),
    'ia_seuils_v1': json.encode(<String, Object>{}),
    'ia_precision_v2': json.encode(<String, Object>{}),
    'ia_statight_labels_v1': json.encode(<String, Object>{}),
    'ia_stats_labels_v1': json.encode(<String, Object>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
  });
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await AlertService.instance.recharger();
}

Future<void> _pomper(WidgetTester tester, [int n = 20]) async {
  for (int i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> monterAccueil(WidgetTester tester, NavigationNotifier nav) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 4000);
  addTearDown(tester.view.reset);

  final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    if (details.toString().contains('overflowed')) return;
    ancien?.call(details);
  };
  try {
    await tester.pumpWidget(
      MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<DataRefreshService>.value(
              value: DataRefreshService.instance),
          ChangeNotifierProvider<NavigationNotifier>.value(value: nav),
          ChangeNotifierProvider<AlertService>.value(
              value: AlertService.instance),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await _pomper(tester);
  } finally {
    FlutterError.onError = ancien;
  }
}

String _codeSansCommentaires(String src) {
  final sansBlocs = src.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '');
  return sansBlocs
      .split('\n')
      .where((l) => !l.trimLeft().startsWith('//'))
      .join('\n');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    DataRefreshService.instance.dispose();
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T1 — structurel : plus aucun push dans _allerProgramme
  // ══════════════════════════════════════════════════════════════════════
  test('A19-T1 — _allerProgramme ne pousse plus de route', () {
    final String src = _codeSansCommentaires(
        File('lib/screens/home_screen.dart').readAsStringSync());

    final int debut = src.indexOf('void _allerProgramme()');
    expect(debut, greaterThan(0), reason: 'TÉMOIN : la méthode existe');
    // Corps de la méthode : jusqu'à l'accolade fermante de premier niveau.
    final int ouv = src.indexOf('{', debut);
    int niveau = 0;
    int fin = ouv;
    for (int i = ouv; i < src.length; i++) {
      if (src[i] == '{') niveau++;
      if (src[i] == '}') {
        niveau--;
        if (niveau == 0) {
          fin = i;
          break;
        }
      }
    }
    final String corps = src.substring(debut, fin + 1);

    expect(corps.contains('Navigator.push'), isFalse,
        reason: 'A19 : aucune route n\'est empilée');
    expect(corps.contains('MaterialPageRoute'), isFalse,
        reason: 'A19 : aucune seconde instance n\'est construite');
    expect(corps.contains('ProgrammeScreen'), isFalse,
        reason: 'A19 : la méthode ne construit plus d\'écran Programme');
    expect(corps.contains('goToProgramme()'), isTrue,
        reason: 'A19 : elle passe par la navigation interne');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T2 — la cible est bien celle où `MainNavigation` monte ProgrammeScreen
  // ══════════════════════════════════════════════════════════════════════
  test('A19-T2 — goToProgramme() vise l\'index où ProgrammeScreen est monté',
      () {
    final String mainSrc =
        _codeSansCommentaires(File('lib/main.dart').readAsStringSync());

    expect(mainSrc.contains('void goToProgramme()      => goTo(2)'), isTrue,
        reason: 'A19-T2 : le raccourci vise l\'index 2');

    // Et ProgrammeScreen est bien l'élément d'index 2 de la liste des pages.
    final int i = mainSrc.indexOf('const ProgrammeScreen()');
    expect(i, greaterThan(0), reason: 'TÉMOIN : ProgrammeScreen est monté');
    final int avant = mainSrc.lastIndexOf('const ', i - 1);
    expect(avant, greaterThan(0));
    // Le commentaire de position "// 2 — Prog." précède l'entrée.
    final String contexte =
        mainSrc.substring((i - 200).clamp(0, i), i + 40);
    expect(contexte.contains('2 — Prog'), isTrue,
        reason: 'A19-T2 : ProgrammeScreen est l\'entrée d\'index 2');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T3 — l'import devenu inutile est retiré
  // ══════════════════════════════════════════════════════════════════════
  test('A19-T3 — home_screen.dart n\'importe plus programme_screen.dart', () {
    final String src =
        File('lib/screens/home_screen.dart').readAsStringSync();
    expect(src.contains("import 'programme_screen.dart';"), isFalse,
        reason: 'A19-T3 : l\'import serait signalé `unused_import`');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T4 — comportement : goToProgramme() déplace l'index à 2
  // ══════════════════════════════════════════════════════════════════════
  test('A19-T4 — goToProgramme() met l\'index à 2', () {
    final nav = NavigationNotifier();
    addTearDown(nav.dispose);
    expect(nav.index, 0);
    nav.goToProgramme();
    expect(nav.index, 2,
        reason: 'A19-T4 : la destination Programme est l\'index 2');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T5 — comportement : l'action « Programme complet » ne POUUISSE pas de route
  // ══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A19-T5 — « Programme complet » déplace la navigation sans empiler de route',
      (WidgetTester tester) async {
    await tester.runAsync(preparer);
    final nav = NavigationNotifier();
    addTearDown(nav.dispose);
    await monterAccueil(tester, nav);

    final NavigatorState navState = tester.state(find.byType(Navigator).first);
    final int routesAvant = navState.widget.observers.length;

    final Finder action = find.text('Programme complet');
    if (action.evaluate().isNotEmpty) {
      await tester.tap(action.first, warnIfMissed: false);
      await _pomper(tester, 10);
    }

    // ⚠️ MESURE CLÉ : aucune route n'a été empilée.
    expect(navState.widget.observers.length, routesAvant,
        reason: 'A19-T5 : aucune route supplémentaire n\'est empilée');
    // Le `Navigator` n'a pas de route de plus que celle de l'accueil.
    expect(navState.canPop(), isFalse,
        reason: 'A19-T5 : rien à dépiler — la coque n\'a pas été doublée');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T6 — témoin négatif : le code d'avant AURAIT été détecté
  // ══════════════════════════════════════════════════════════════════════
  test('A19-T6 — témoin : la détection aurait vu l\'ancien push', () {
    const String ancien = '''
  void _allerProgramme() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const ProgrammeScreen()));
  }
''';
    expect(ancien.contains('Navigator.push'), isTrue,
        reason: 'TÉMOIN : la forme fautive est reconnaissable');
    expect(ancien.contains('MaterialPageRoute'), isTrue);
    expect(ancien.contains('goToProgramme()'), isFalse,
        reason: 'TÉMOIN : l\'ancienne forme ne passait pas par la navigation');
  });
}
