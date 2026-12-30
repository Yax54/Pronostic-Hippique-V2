// ═══════════════════════════════════════════════════════════════════════════
//  TG86-f — n°77 : CAPITAL DE DÉPART (onglet Progression) APRÈS REFUS
// ═══════════════════════════════════════════════════════════════════════════
//
//  DÉFAUT MESURÉ AVANT CORRECTIF
//  ──────────────────────────────
//  `_sauvegarderCapital()` jetait le booléen de `setDouble('bankroll_capital_v1')`.
//  Sur refus (`false`, SANS exception) : le dialogue se fermait ET le nouveau
//  capital devenait la base des calculs de ROI de la session, alors que le
//  disque portait encore l'ancien. Au redémarrage suivant tout revenait — sans
//  aucun signal, et les ratios affichés entre-temps étaient faux.
//
//  CORRECTIF (profile_progression_tab.dart, commit 415ead5)
//  ────────────────────────────────────────────────────────
//  `_sauvegarderCapital()` rend `Future<bool>`. Sur refus : retour à l'ancienne
//  valeur en RAM (`_capitalDepart = ancien`), dialogue LAISSÉ OUVERT,
//  SnackBar rouge, `derniereErreurCapital` renseignée. Pop uniquement si confirmé.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/widgets/profile/profile_progression_tab.dart';

import 'support/store_refuseur.dart';

const String _kCleCapital = 'bankroll_capital_v1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur();
  });

  Future<ProfileProgressionTabState> monter(WidgetTester tester) async {
    final PmuProvider provider = PmuProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<PmuProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: ProfileProgressionTab(provider: provider,
                predictionsFiltrees: provider.predictions),
          ),
        ),
      ),
    );
    return tester.state<ProfileProgressionTabState>(
        find.byType(ProfileProgressionTab));
  }

  testWidgets('TG86-f1 — capital refusé : la RAM revient à l\'ancienne valeur '
      'et le dialogue reste ouvert', (WidgetTester tester) async {
    store.refuser(<String>[_kCleCapital]);

    final ProfileProgressionTabState etat = await monter(tester);
    await tester.pump(const Duration(milliseconds: 100));

    // Ouvre le dialogue d'édition via l'icône crayon de la section Bankroll.
    expect(find.byIcon(Icons.edit), findsWidgets,
        reason: 'TÉMOIN : la section Bankroll est bien rendue');
    await tester.tap(find.byIcon(Icons.edit).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(AlertDialog), findsOneWidget,
        reason: 'TÉMOIN : le dialogue d\'édition est ouvert');

    // Saisit un nouveau capital puis valide.
    await tester.enterText(find.byType(TextField), '250');
    await tester.pump();
    await tester.tap(find.text('Valider'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // ignore: avoid_print
    print('[TG86-f1] dialogueOuvert=${find.byType(AlertDialog).evaluate().length} '
        '| surDisque=${store.contient(_kCleCapital)} '
        '| erreur=${etat.derniereErreurCapital}');

    expect(find.byType(AlertDialog), findsOneWidget,
        reason: '★ LE DÉFAUT CORRIGÉ : le dialogue n\'est PAS fermé — '
            'aucun faux succès');
    expect(store.contient(_kCleCapital), isFalse,
        reason: 'TÉMOIN : rien n\'a été écrit sur le disque');
    expect(etat.derniereErreurCapital, isNotNull,
        reason: 'le refus est mémorisé et signalé');
  });

  testWidgets('TG86-f2 — capital accepté : la clé est écrite et le dialogue '
      'se ferme', (WidgetTester tester) async {
    await monter(tester);
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byIcon(Icons.edit).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.enterText(find.byType(TextField), '250');
    await tester.pump();
    await tester.tap(find.text('Valider'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // ignore: avoid_print
    print('[TG86-f2] dialogueOuvert=${find.byType(AlertDialog).evaluate().length} '
        '| surDisque=${store.contient(_kCleCapital)} '
        '| valeurs=${store.valeurs}');

    expect(find.byType(AlertDialog), findsNothing,
        reason: 'TÉMOIN : succès confirmé ⇒ le dialogue se ferme');
    expect(store.contient(_kCleCapital), isTrue);
  });
}
