// ═══════════════════════════════════════════════════════════════════════════
//  TG88 — n°7 à n°12 : TRANSFERT labo IA → écran Conseils APRÈS REFUS
// ═══════════════════════════════════════════════════════════════════════════
//
//  SITES (classification du 24/12, #07 → #11 + #12 côté lecture)
//    ia_tab_backtesting.dart :: _buildBoutonAppliquerConseils
//      conseils_filtres_types_paris · conseils_filtres_hippodromes
//      conseils_filtres_disciplines · conseils_filtres_confiance_min
//      conseils_inject_pending
//
//  DÉFAUT MESURÉ AVANT CORRECTIF (commit TG84)
//  ────────────────────────────────────────────
//  La transmission labo → Conseils passe ENTIÈREMENT par ces cinq clés.
//  Les cinq `setXxx` jetaient leur booléen et le dialogue « Filtres
//  appliqués » s'affichait inconditionnellement : sur un refus du magasin
//  (false, SANS exception), l'application annonçait « N critères transférés »
//  alors que RIEN n'était transféré, et si `conseils_inject_pending` était
//  refusé, les filtres n'étaient JAMAIS relus par l'écran Conseils.
//
//  CORRECTIF (TG84, revérifié ici au comportement)
//  ───────────────────────────────────────────────
//  Les cinq booléens sont collectés ; l'annonce n'a lieu QUE si les cinq sont
//  confirmés (`transfertOk`). Sur refus : SnackBar rouge « Les filtres n'ont
//  PAS pu être transmis… », aucune promesse de transfert.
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

const List<String> kClesTransfert = <String>[
  'conseils_filtres_types_paris',
  'conseils_filtres_hippodromes',
  'conseils_filtres_disciplines',
  'conseils_filtres_confiance_min',
  'conseils_inject_pending',
];

IaPronostic _course(String cle) => IaPronostic(
      courseKey: cle,
      nomCourse: 'PRIX $cle',
      hippodrome: 'VINCENNES',
      discipline: 'Trot Attelé',
      datePronostic: DateTime.now().subtract(const Duration(days: 2)),
      scoresIA: const <String, double>{'1': 90, '2': 80, '3': 70},
      scoresCriteres: const <String, ScoresCriteres>{},
      varianceScores: 12.0,
      confiancePredite: 80.0,
      typePariConseille: 'Simple Gagnant',
      favoriIaNom: 'CHEVAL_1',
      arriveeReelle: const <int>[1, 2, 3],
      dateResultat: DateTime.now().subtract(const Duration(days: 2)),
      resultatsReels: true,
      scorePerformance: 50.0,
    );

Map<String, Object> _prefs(List<IaPronostic> pronostics) => <String, Object>{
      'ia_pronostics_v2':
          pronostics.map((IaPronostic p) => json.encode(p.toJson())).toList(),
    };

Future<void> _pomper(WidgetTester tester, {int n = 8}) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 30));
  }
}

/// Monte l'onglet, lance le backtest réel et rend la main quand le bouton
/// « Appliquer vers Conseils IA » est présent.
Future<void> _monterEtSimuler(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(1000, 20000));
  await tester.pumpWidget(
    ChangeNotifierProvider<NavigationNotifier>.value(
      value: NavigationNotifier(),
      child: const MaterialApp(
        home: Scaffold(body: IaTabBacktesting()),
      ),
    ),
  );
  await _pomper(tester);

  // Le backtest réel : c'est le seul chemin qui fait apparaître le bouton.
  final Finder simuler = find.text('Simuler');
  expect(simuler, findsOneWidget, reason: 'TÉMOIN : bouton Simuler présent');
  await tester.ensureVisible(simuler);
  await tester.tap(simuler);
  await _pomper(tester, n: 30);
  await tester.pump(const Duration(seconds: 1));
  await _pomper(tester, n: 20);

  expect(find.text('Appliquer vers Conseils IA'), findsWidgets,
      reason: 'TÉMOIN : le résultat du backtest est affiché');
}

/// Appuie sur le bouton puis confirme le dialogue (ordre : CONFIRMER, ÉCRIRE).
Future<void> _appuyerEtConfirmer(WidgetTester tester) async {
  //  ⚠️ MESURÉ : le libellé « Appliquer vers Conseils IA » existe DEUX fois —
  //  le titre du bandeau ET le `label` du bouton. `find.text(...)` en trouve
  //  donc 2. Le bouton est `ElevatedButton.icon` (sous-classe privée, non
  //  reconnue par `find.byType(ElevatedButton)`). On vise donc l'ICÔNE du
  //  bouton, qui est unique.
  final Finder bouton = find.byIcon(Icons.arrow_forward);
  expect(bouton, findsOneWidget, reason: 'TÉMOIN : bouton de transfert');
  await tester.ensureVisible(bouton);
  await tester.tap(bouton);
  await _pomper(tester);

  final Finder confirmer = find.text('Appliquer');
  expect(confirmer, findsOneWidget,
      reason: 'TÉMOIN : le dialogue de confirmation est ouvert');
  await tester.tap(confirmer);
  await _pomper(tester, n: 20);
  await tester.pump(const Duration(seconds: 1));
  await _pomper(tester, n: 20);
}

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
  await tester.binding.setSurfaceSize(null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() async {
    store = installerStoreRefuseur(initial: _prefs(<IaPronostic>[
      _course('R1C1_22122026'),
      _course('R1C2_22122026'),
      _course('R1C3_22122026'),
    ]));
    await IaMemoryService.instance.recharger();
  });

  testWidgets(
      'TG88-a — n°7 à n°11 : les CINQ clés refusées → AUCUNE annonce de '
      'transfert, SnackBar d\'échec explicite',
      (WidgetTester tester) async {
    store.refuser(kClesTransfert);

    await _monterEtSimuler(tester);
    await _appuyerEtConfirmer(tester);

    final bool refusNettementDit = find
        .textContaining('n\'ont PAS pu être transmis')
        .evaluate()
        .isNotEmpty;
    final bool fauxSucces = find
        .textContaining('Filtres appliqués')
        .evaluate()
        .isNotEmpty;

    // ignore: avoid_print
    print('[TG88-a] refusNettementDit=$refusNettementDit | '
        'fauxSucces=$fauxSucces | '
        'surDisque=${store.contient('conseils_inject_pending')}');

    expect(store.contient('conseils_inject_pending'), isFalse,
        reason: 'TÉMOIN : le magasin a bien refusé les cinq écritures');
    expect(refusNettementDit, isTrue,
        reason: '★ LE DÉFAUT CORRIGÉ : l\'échec est explicitement annoncé');
    expect(fauxSucces, isFalse,
        reason: '★ aucune annonce de transfert sur un refus');

    await _demonter(tester);
  });

  testWidgets(
      'TG88-b — n°7 à n°11 : les cinq clés ACCEPTÉES → le transfert a lieu '
      'et le flag d\'inject est posé sur le disque',
      (WidgetTester tester) async {
    await _monterEtSimuler(tester);
    await _appuyerEtConfirmer(tester);

    // ignore: avoid_print
    print('[TG88-b] injectSurDisque=${store.contient('conseils_inject_pending')} '
        '| valeurs=${store.valeurs.keys.where((String k) => k.contains('conseils')).toList()}');

    expect(store.contient('conseils_inject_pending'), isTrue,
        reason: 'TÉMOIN : le flag d\'inject est écrit');
    expect(store.contient('conseils_filtres_confiance_min'), isTrue,
        reason: 'TÉMOIN : le seuil de confiance est écrit');

    await _demonter(tester);
  });

  testWidgets(
      'TG88-c — n°7 à n°11 : SEUL le flag d\'inject est refusé → le transfert '
      'n\'est PAS annoncé (les filtres ne seraient jamais relus)',
      (WidgetTester tester) async {
    store.refuser(<String>['conseils_inject_pending']);

    await _monterEtSimuler(tester);
    await _appuyerEtConfirmer(tester);

    final bool refusNettementDit = find
        .textContaining('n\'ont PAS pu être transmis')
        .evaluate()
        .isNotEmpty;
    final bool fauxSucces = find
        .textContaining('Filtres appliqués')
        .evaluate()
        .isNotEmpty;

    // ignore: avoid_print
    print('[TG88-c] refusNettementDit=$refusNettementDit | '
        'fauxSucces=$fauxSucces | '
        'injectSurDisque=${store.contient('conseils_inject_pending')} | '
        'filtresSurDisque=${store.contient('conseils_filtres_confiance_min')}');

    expect(store.contient('conseils_inject_pending'), isFalse,
        reason: 'TÉMOIN : le flag d\'inject a été refusé');
    expect(refusNettementDit, isTrue,
        reason: '★ un refus du seul flag suffit à annoncer l\'échec ; '
            'sans flag, les filtres ne sont jamais relus par Conseils');
    expect(fauxSucces, isFalse,
        reason: '★ aucun faux succès');

    await _demonter(tester);
  });
}
