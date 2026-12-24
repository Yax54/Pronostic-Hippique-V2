// ═══════════════════════════════════════════════════════════════════════════
//  TG86-g — n°76 : MODE SOMMEIL APRÈS REFUS DU MAGASIN
// ═══════════════════════════════════════════════════════════════════════════
//
//  DÉFAUT MESURÉ AVANT CORRECTIF (commit 415ead5)
//  ──────────────────────────────────────────────
//  `setString('alerte_sommeil_v1', …)` jetait son booléen et
//  `invaliderPlageSommeil()` était appelée inconditionnellement. Sur refus :
//  l'interrupteur restait « Actif » à l'écran alors que le disque ne portait
//  rien — la porte d'émission relisait l'ancienne plage.
//
//  DÉFAUT RÉSIDUEL DÉMONTRÉ ICI
//  ─────────────────────────────
//  Le correctif de 415ead5 réaligne par `_charger()`, MAIS `_charger()`
//  commence par `if (raw == null) return;` : quand la clé est ABSENTE du
//  disque (cas d'une première activation), l'état mémoire n'est PAS réaligné
//  et `_actif` reste `true` — l'affichage continue de mentir.
//
//  CORRECTIF (ce lot, profile/alert_settings_widgets.dart)
//  ──────────────────────────────────────────────────────
//  `_charger()` réinitialise aux valeurs par défaut quand la clé est absente
//  ou illisible : la RAM redevient alors réellement identique au disque.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/widgets/paris/alert_settings_widgets.dart';

import 'support/store_refuseur.dart';

const String _kCleSommeil = 'alerte_sommeil_v1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur();
  });

  testWidgets('TG86-g1 — activation du mode sommeil REFUSÉE avec clé absente '
      'du disque : l\'interrupteur revient à « inactif » (RAM = disque)',
      (WidgetTester tester) async {
    store.refuser(<String>[_kCleSommeil]);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AlertSettingsTab(alertSvc: AlertService.instance)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Le Switch du mode sommeil est le premier de l'onglet.
    final Finder sw = find.byType(Switch);
    expect(sw, findsWidgets, reason: 'TÉMOIN : le widget est bien rendu');
    expect(tester.widget<Switch>(sw.first).value, isFalse,
        reason: 'TÉMOIN : au départ, mode sommeil inactif');

    await tester.tap(sw.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final bool valeurAffichee = tester.widget<Switch>(find.byType(Switch).first).value;
    // ignore: avoid_print
    print('[TG86-g1] valeurAffichee=$valeurAffichee | '
        'surDisque=${store.contient(_kCleSommeil)}');

    expect(store.contient(_kCleSommeil), isFalse,
        reason: 'TÉMOIN : le magasin a refusé, rien n\'est écrit');
    expect(valeurAffichee, isFalse,
        reason: '★ DÉFAUT RÉSIDUEL CORRIGÉ : l\'interrupteur ne peut pas '
            'rester « actif » alors que le disque ne porte rien');
  });

  testWidgets('TG86-g2 — activation acceptée : la clé est écrite et '
      'l\'interrupteur reste actif', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AlertSettingsTab(alertSvc: AlertService.instance)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final bool valeurAffichee = tester.widget<Switch>(find.byType(Switch).first).value;
    // ignore: avoid_print
    print('[TG86-g2] valeurAffichee=$valeurAffichee | '
        'surDisque=${store.contient(_kCleSommeil)}');

    expect(valeurAffichee, isTrue);
    expect(store.contient(_kCleSommeil), isTrue);
  });
}
