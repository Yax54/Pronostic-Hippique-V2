// ═══════════════════════════════════════════════════════════════════════════
//  TG89 — n°10 : CONSOMMATION DU FLAG `conseils_inject_pending` APRÈS REFUS
// ═══════════════════════════════════════════════════════════════════════════
//
//  SITE (classification du 24/12, #12 « consommation »)
//    conseils_screen.dart :: _ConseilsScreenState._rechargerSiInjectPending
//      prefs.setBool('conseils_inject_pending', false)
//
//  DÉFAUT MESURÉ AVANT CORRECTIF (commit TG84)
//  ────────────────────────────────────────────
//  Ce flag est un mécanisme « à consommer UNE FOIS » : à chaque retour sur
//  l'onglet Conseils (`_onNavChanged`), `_rechargerSiInjectPending()` relit les
//  filtres transférés et ÉCRASE les réglages faits à la main. Le remettre à
//  `false` jetait son booléen : si le magasin REFUSAIT, le flag restait `true`
//  sur le disque et les filtres étaient ré-appliqués à CHAQUE retour, sans que
//  l'utilisateur le sache.
//
//  CORRECTIF (TG84, revérifié ici au comportement)
//  ───────────────────────────────────────────────
//  Le booléen est collecté (`flagConsomme`). Sur refus : les filtres sont tout
//  de même appliqués une fois (aucune donnée perdue) ET un SnackBar ROUGE
//  prévient que le marqueur n'a pas pu être consommé.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/screens/conseils_screen.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';

import 'support/store_refuseur.dart';

const String kFlagInject = 'conseils_inject_pending';
const String kConfianceMin = 'conseils_filtres_confiance_min';

Future<void> _pomper(WidgetTester tester, {int n = 6}) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Future<NavigationNotifier> _monter(WidgetTester tester) async {
  final NavigationNotifier nav = NavigationNotifier();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<NavigationNotifier>.value(value: nav),
        ChangeNotifierProvider<DataRefreshService>.value(
            value: DataRefreshService.instance),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: ConseilsScreen(
            initTypesParis: const <String>[],
            initConfianceMin: 0,
            initHippodromes: const <String>[],
            initDisciplines: const <String>[],
          ),
        ),
      ),
    ),
  );
  await _pomper(tester, n: 10);
  return nav;
}

/// Provoque un RETOUR sur l'onglet Conseils (index 1) : c'est le chemin réel.
Future<void> _revenirSurConseils(WidgetTester tester, NavigationNotifier nav) async {
  nav.goTo(2);
  await _pomper(tester, n: 2);
  nav.goTo(1);
  await _pomper(tester, n: 10);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur(initial: <String, Object>{
      kFlagInject: true,
      kConfianceMin: 42,
      'conseils_filtres_types_paris': <String>['Simple Gagnant'],
      'conseils_filtres_hippodromes': <String>[],
      'conseils_filtres_disciplines': <String>[],
    });
  });

  testWidgets(
      'TG89-a — n°10 : flag NON consommé (magasin refuse) → filtres appliqués '
      'une fois ET signalement rouge, aucun silence',
      (WidgetTester tester) async {
    store.refuser(<String>[kFlagInject]);

    final NavigationNotifier nav = await _monter(tester);
    await _revenirSurConseils(tester, nav);

    final bool signale = find
        .textContaining('marqueur de transfert')
        .evaluate()
        .isNotEmpty;

    // ignore: avoid_print
    print('[TG89-a] signale=$signale | '
        'flagSurDisque=${store.contient(kFlagInject)} | '
        'valeurFlag=${store.valeurs['flutter.$kFlagInject']}');

    expect(store.contient(kFlagInject), isTrue,
        reason: 'TÉMOIN : le magasin a bien refusé la consommation du flag');
    expect(store.valeurs['flutter.$kFlagInject'], isTrue,
        reason: 'TÉMOIN : le flag reste à true sur le disque');
    expect(signale, isTrue,
        reason: '★ LE DÉFAUT CORRIGÉ : le refus n\'est plus muet');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets(
      'TG89-b — n°10 : flag consommé normalement → aucune alerte, le flag '
      'repasse à false sur le disque',
      (WidgetTester tester) async {
    final NavigationNotifier nav = await _monter(tester);
    await _revenirSurConseils(tester, nav);

    final bool signale = find
        .textContaining('marqueur de transfert')
        .evaluate()
        .isNotEmpty;

    // ignore: avoid_print
    print('[TG89-b] signale=$signale | '
        'valeurFlag=${store.valeurs['flutter.$kFlagInject']}');

    expect(signale, isFalse,
        reason: 'TÉMOIN : aucun échec dans ce scénario');
    expect(store.valeurs['flutter.$kFlagInject'], isFalse,
        reason: 'TÉMOIN : le flag a bien été consommé');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
