// ═══════════════════════════════════════════════════════════════════════════
//  TG90 — n°68 : ÉTAT DU LABORATOIRE APRÈS REFUS DU MAGASIN
// ═══════════════════════════════════════════════════════════════════════════
//
//  SITE (classification du 24/12, #68)
//    simulation_screen.dart :: _SimulationScreenState._sauvegarderEtat
//      labo_ia_etat_v1
//
//  DÉFAUT MESURÉ AVANT CORRECTIF (commit TG84)
//  ────────────────────────────────────────────
//  L'état (discipline, multiplicateurs, critères actifs) est relu au démarrage
//  par `_restaurerEtat()` et PRÉ-REMPLIT le laboratoire. Le `setString` jetait
//  son booléen et le `catch (_) {}` avalait tout : un refus du magasin laissait
//  l'utilisateur redémarrer sur des coefficients DIFFÉRENTS de ceux qu'il avait
//  laissés, sans aucune trace.
//
//  CORRECTIF (TG84, revérifié ici au comportement)
//  ───────────────────────────────────────────────
//  Le booléen est collecté ; un refus est mémorisé dans
//  `derniereErreurEtatLabo` et signalé une fois à l'écran (SnackBar rouge).
//  Aucune suspension (ARB-40) : le labo reste pleinement utilisable.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/screens/simulation_screen.dart';

import 'support/store_refuseur.dart';

const String kEtatLabo = 'labo_ia_etat_v1';

Future<void> _pomper(WidgetTester tester, {int n = 8}) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
  await tester.binding.setSurfaceSize(null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur();
  });

  testWidgets(
      'TG90-a — n°68 : écriture refusée → l\'erreur est MÉMORISÉE et une '
      'SnackBar rouge apparaît',
      (WidgetTester tester) async {
    store.refuser(<String>[kEtatLabo]);
    await tester.binding.setSurfaceSize(const Size(900, 12000));

    await tester.pumpWidget(const MaterialApp(
      home: SimulationScreen(),
    ));
    await _pomper(tester);

    // Témoin : l'écran du laboratoire est bien monté.
    expect(find.text('Discipline'), findsOneWidget,
        reason: 'TÉMOIN : le laboratoire est affiché');

    // Geste réel : choisir une discipline → appelle `_sauvegarderEtat()`.
    await tester.tap(find.text('Plat'));
    await _pomper(tester, n: 10);

    final dynamic etat = tester.state(find.byType(SimulationScreen));
    final String? erreur = etat.derniereErreurEtatLabo as String?;

    // ignore: avoid_print
    print('[TG90-a] erreur=$erreur | '
        'surDisque=${store.contient(kEtatLabo)} | '
        'snackBar=${find.byType(SnackBar).evaluate().length}');

    expect(store.contient(kEtatLabo), isFalse,
        reason: 'TÉMOIN : le magasin a bien refusé l\'écriture');
    expect(erreur, isNotNull,
        reason: '★ LE DÉFAUT CORRIGÉ : le refus est MÉMORISÉ (plus de catch muet)');
    expect(erreur, contains(kEtatLabo),
        reason: 'le motif nomme la clé refusée');
    expect(find.byType(SnackBar), findsOneWidget,
        reason: '★ le refus est SIGNALÉ à l\'utilisateur');

    await _demonter(tester);
  });

  testWidgets(
      'TG90-b — n°68 : écriture acceptée → aucune erreur, état écrit sur le '
      'disque, redémarrage sur la BONNE discipline',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 12000));

    await tester.pumpWidget(const MaterialApp(
      home: SimulationScreen(),
    ));
    await _pomper(tester);

    await tester.tap(find.text('Plat'));
    await _pomper(tester, n: 10);

    final dynamic etat = tester.state(find.byType(SimulationScreen));
    final String? erreur = etat.derniereErreurEtatLabo as String?;
    final Object? brut = store.valeurs['flutter.$kEtatLabo'];

    // ignore: avoid_print
    print('[TG90-b] erreur=$erreur | surDisque=${store.contient(kEtatLabo)} '
        '| brut=$brut');

    expect(erreur, isNull, reason: 'TÉMOIN : aucun échec dans ce scénario');
    expect(store.contient(kEtatLabo), isTrue,
        reason: 'TÉMOIN : l\'état est écrit');
    expect('$brut', contains('Plat'),
        reason: 'TÉMOIN : l\'état écrit porte bien la discipline choisie');

    // REDÉMARRAGE RÉEL : cache du greffon vidé, écran reconstruit.
    simulerRedemarrage();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const MaterialApp(
      home: SimulationScreen(),
    ));
    await _pomper(tester, n: 12);

    final dynamic etat2 = tester.state(find.byType(SimulationScreen));
    final String disc = etat2.params.discipline as String;

    // ignore: avoid_print
    print('[TG90-b] apresRedemarrage discipline=$disc');

    expect(disc, 'Plat',
        reason: '★ la discipline choisie est bien celle retrouvée au '
            'redémarrage — cohérence RAM/disque démontrée');

    await _demonter(tester);
  });
}
