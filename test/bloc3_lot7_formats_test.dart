import 'dart:io';
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;
import 'package:pronostic_hippique/widgets/ia/ia_bubble_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/main.dart';
import 'package:pronostic_hippique/screens/widget_setup_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'e10_na19_bet_sheet_widget_test.dart' as guichet;

Future<void> sansDebordement(Future<void> Function() action) async {
  final erreurs = <String>{};
  final initial = FlutterError.onError!;
  FlutterError.onError = (d) {
    final message = d.exceptionAsString();
    if (!message.contains('overflowed by')) {
      initial(d);
      return;
    }
    final src = RegExp(r'lib/[^\s]+\.dart:\d+:\d+').firstMatch(d.toString());
    erreurs.add('${src?.group(0)} $message');
  };
  try {
    await action();
  } finally {
    FlutterError.onError = initial;
  }
  expect(erreurs, isEmpty, reason: erreurs.join('\n'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final sdk = Platform.environment['FLUTTER_ROOT'];
    if (sdk != null) {
      final fichier =
          File('$sdk/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');
      if (fichier.existsSync()) {
        await (FontLoader('Roboto')
              ..addFont(Future.value(
                  ByteData.sublistView(fichier.readAsBytesSync()))))
            .load();
      }
    }
  });
  for (final (w, h, s) in <(int, int, double)>[
    (320, 568, 1),
    (568, 320, 1.3),
    (360, 720, 2),
    (1024, 700, 1.3),
    (280, 500, 1.5)
  ]) {
    testWidgets('L7 application montée ${w}x$h ×$s', (t) async {
      final j = DateTime.now();
      final date =
          '${j.year}${j.month.toString().padLeft(2, '0')}${j.day.toString().padLeft(2, '0')}';
      SharedPreferences.setMockInitialValues({'auto_recreer_$date': true});
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(w.toDouble(), h.toDouble());
      addTearDown(t.view.reset);
      t.platformDispatcher.textScaleFactorTestValue = s;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await sansDebordement(() async {
        await t.pumpWidget(const PronosticHippiqueApp());
        expect(find.byType(MainNavigation), findsOneWidget);
        expect(
            t
                .widget<IndexedStack>(find.byType(IndexedStack).first)
                .children
                .length,
            11);
        final nav =
            t.element(find.byType(MainNavigation)).read<NavigationNotifier>();
        for (var i = 0; i < 11; i++) {
          nav.goTo(i);
          await t.pump();
          await t.pump(const Duration(milliseconds: 220));
          expect(
              t.widget<IndexedStack>(find.byType(IndexedStack).first).index, i);
        }
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 15));
      });
    });
  }
  testWidgets('L7 aide du widget, grand texte', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.reset);
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await sansDebordement(() async {
      await t.pumpWidget(const MaterialApp(home: WidgetSetupScreen()));
      expect(find.byType(WidgetSetupScreen), findsOneWidget);
    });
  });
  testWidgets('L7 feuille réelle de pari et calculateur à 320 dp', (t) async {
    await guichet.ouvrirCalculateur(t, guichet.course(), largeur: 320);
    expect(guichet.gDebordements.toSet(), isEmpty);
  });

  testWidgets('L7 bulle prioritaire démontée avant neuf secondes', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(
        const MaterialApp(home: IaBubbleOverlay(child: SizedBox())));
    IaBubbleOverlayState.afficher('Contrôle', type: 'badge');
    await t.pump();
    expect(find.text('Contrôle'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 10));
    expect(t.takeException(), isNull);
  });
  testWidgets('L7 séparation verticale, densité 2, clavier puis rotation',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(1800, 1400);
    t.view.displayFeatures = const [
      DisplayFeature(
          bounds: Rect.fromLTWH(400, 0, 20, 700),
          type: DisplayFeatureType.hinge,
          state: DisplayFeatureState.postureFlat)
    ];
    addTearDown(t.view.reset);
    await sansDebordement(() async {
      await t.pumpWidget(const PronosticHippiqueApp());
      final e = t.element(find.byType(MainNavigation));
      expect(MediaQuery.sizeOf(e).width, 480);
      expect(t.getTopLeft(find.byType(MainNavigation)).dx, 420);
      e.read<NavigationNotifier>().goTo(2);
      t.view.viewInsets = const FakeViewPadding(bottom: 480);
      await t.pump();
      expect(MediaQuery.viewInsetsOf(e).bottom, 240);
      t.view.resetViewInsets();
      t.view.resetDisplayFeatures();
      t.view.physicalSize = const Size(1400, 900);
      await t.pump();
      expect(e.read<NavigationNotifier>().index, 2);
      expect(MediaQuery.sizeOf(e), const Size(700, 450));
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 15));
    });
  });
}
