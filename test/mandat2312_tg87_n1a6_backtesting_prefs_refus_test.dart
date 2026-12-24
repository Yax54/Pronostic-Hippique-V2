// ═══════════════════════════════════════════════════════════════════════════
//  TG87 — n°1 à n°6 : paramètres de backtesting après REFUS du magasin
// ═══════════════════════════════════════════════════════════════════════════
//
//  SITES (classification du 24/12, #01 → #06)
//    ia_tab_backtesting.dart :: _IaTabBacktestingState._sauvegarderPrefs
//      bt_mise · bt_jours · bt_type · bt_confiance_min · bt_discipline
//      bt_hippodrome
//
//  DÉFAUT MESURÉ AVANT CORRECTIF (commit TG84)
//  ────────────────────────────────────────────
//  Ces six clés ne sont PAS décoratives : `_chargerPrefs()` les relit et elles
//  alimentent DIRECTEMENT le calcul du backtest
//  (`BacktestingService.lancer(mise:, typePari:, nbJours:, confianceMin:)`).
//  Les six `setXxx` jetaient leur booléen : un refus du magasin (false, SANS
//  exception) laissait l'utilisateur avec, à l'écran, des paramètres qui
//  n'étaient PAS ceux qu'il retrouverait au redémarrage — la simulation
//  suivante portait sur d'AUTRES paramètres, sans aucun signal.
//
//  CORRECTIF (TG84, revérifié ici au code)
//  ───────────────────────────────────────
//  Les six booléens sont collectés ; un refus est COMPTÉ
//  (`nbRefusPrefsLabo`) et MÉMORISÉ (`derniereErreurPrefsLabo`, nommant les
//  clés refusées). Aucune suspension (ARB-40) : le labo reste utilisable avec
//  ses valeurs en RAM.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/widgets/ia/ia_tab_backtesting.dart';

import 'support/store_refuseur.dart';

/// Une course résolue : c'est ce que `nbCoursesDisponibles` compte
/// (`p.resultatsReels && p.arriveeReelle != null`).
IaPronostic _course(String cle) => IaPronostic(
      courseKey: cle,
      nomCourse: 'PRIX $cle',
      hippodrome: 'VINCENNES',
      discipline: 'Trot Attelé',
      datePronostic: DateTime.now().subtract(const Duration(days: 2)),
      scoresIA: const <String, double>{'1': 90, '2': 80, '3': 70},
      scoresCriteres: const <String, ScoresCriteres>{},
      varianceScores: 12.0,
      arriveeReelle: const <int>[1, 2, 3],
      dateResultat: DateTime.now().subtract(const Duration(days: 2)),
      resultatsReels: true,
      scorePerformance: 50.0,
    );

/// Semis lu par `IaMemoryService.recharger()` (format liste de JSON).
Map<String, Object> _prefs(List<IaPronostic> pronostics) => <String, Object>{
      'ia_pronostics_v2':
          pronostics.map((IaPronostic p) => json.encode(p.toJson())).toList(),
    };

Future<void> _monter(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(900, 16000));
  await tester.pumpWidget(
    ChangeNotifierProvider<NavigationNotifier>.value(
      value: NavigationNotifier(),
      child: const MaterialApp(
        home: Scaffold(body: IaTabBacktesting()),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 400));
  await tester.binding.setSurfaceSize(null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() async {
    store = installerStoreRefuseur(initial: _prefs(<IaPronostic>[
      _course('R1C1_22122026'),
      _course('R1C2_22122026'),
    ]));
    await IaMemoryService.instance.recharger();
  });

  testWidgets(
      'TG87-a — n°1 à n°6 : les SIX clés refusées → refus COMPTÉ et '
      'MÉMORISÉ, aucun faux succès, aucun crash', (WidgetTester tester) async {
    store.refuser(<String>[
      'bt_mise',
      'bt_jours',
      'bt_type',
      'bt_confiance_min',
      'bt_discipline',
      'bt_hippodrome',
    ]);

    await _monter(tester);

    // Témoin : l'écran a bien trouvé les 2 courses résolues, donc la zone
    // « Paramètres » est construite et le chip 7j est atteignable.
    expect(find.text('7j'), findsOneWidget,
        reason: 'TÉMOIN : la zone Paramètres du backtesting est affichée');

    await tester.tap(find.text('7j'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    final dynamic etat = tester.state(find.byType(IaTabBacktesting));
    final int nbRefus = etat.nbRefusPrefsLabo as int;
    final String? erreur = etat.derniereErreurPrefsLabo as String?;

    // ignore: avoid_print
    print('[TG87-a] nbRefusPrefsLabo=$nbRefus | erreur=$erreur | '
        'bt_joursSurDisque=${store.contient('bt_jours')}');

    // ★ LE DÉFAUT CORRIGÉ : le refus n'est plus silencieux.
    expect(nbRefus, greaterThanOrEqualTo(1),
        reason: 'le refus des paramètres de backtest est COMPTÉ');
    expect(erreur, isNotNull,
        reason: 'une erreur de persistance est MÉMORISÉE');
    expect(erreur, contains('bt_jours'),
        reason: 'le motif nomme la clé refusée (bt_jours vient d\'être écrite)');
    expect(store.contient('bt_jours'), isFalse,
        reason: 'TÉMOIN : le magasin a bien refusé l\'écriture');

    // ARB-40 : aucune suspension — le labo reste affiché et utilisable.
    expect(find.text('7j'), findsOneWidget);

    await _demonter(tester);
  });

  testWidgets(
      'TG87-b — n°1 à n°6 : les six clés ACCEPTÉES → aucun refus compté et '
      'la valeur réelle est écrite', (WidgetTester tester) async {
    await _monter(tester);

    await tester.tap(find.text('7j'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    final dynamic etat = tester.state(find.byType(IaTabBacktesting));
    final int nbRefus = etat.nbRefusPrefsLabo as int;

    // ignore: avoid_print
    print('[TG87-b] nbRefusPrefsLabo=$nbRefus | '
        'bt_joursSurDisque=${store.contient('bt_jours')} '
        '| valeurs=${store.valeurs}');

    expect(nbRefus, 0,
        reason: 'TÉMOIN : aucune écriture refusée dans ce scénario');
    expect(etat.derniereErreurPrefsLabo, isNull);
    expect(store.contient('bt_jours'), isTrue,
        reason: 'TÉMOIN : le magasin a accepté l\'écriture');

    await _demonter(tester);
  });

  testWidgets(
      'TG87-c — n°1 à n°6 : une SEULE clé refusée suffit à signaler, sans '
      'empêcher les cinq autres d\'être écrites (aucune suspension)',
      (WidgetTester tester) async {
    // Seul le seuil de confiance est refusé.
    store.refuser(<String>['bt_confiance_min']);

    await _monter(tester);

    await tester.tap(find.text('7j'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    final dynamic etat = tester.state(find.byType(IaTabBacktesting));
    final String? erreur = etat.derniereErreurPrefsLabo as String?;

    // ignore: avoid_print
    print('[TG87-c] erreur=$erreur | '
        'bt_joursSurDisque=${store.contient('bt_jours')} '
        '| bt_confianceSurDisque=${store.contient('bt_confiance_min')}');

    expect(erreur, contains('bt_confiance_min'),
        reason: 'le motif NOMME la seule clé refusée');
    expect(erreur, isNot(contains('bt_jours')),
        reason: 'les clés acceptées ne sont pas déclarées en échec');
    expect(store.contient('bt_jours'), isTrue,
        reason: '★ ARB-40 : les cinq autres clés restent écrites');

    await _demonter(tester);
  });
}
