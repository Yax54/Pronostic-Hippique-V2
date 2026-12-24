// ═══════════════════════════════════════════════════════════════════════════
//  TG86-e — n°66 : FICHE CHEVAL, « Suivre ce cheval » APRÈS REFUS DU MAGASIN
// ═══════════════════════════════════════════════════════════════════════════
//
//  DÉFAUT MESURÉ AVANT CORRECTIF
//  ──────────────────────────────
//  `setStringList('chevaux_suivis_v1', …)` jetait son booléen. Sur refus
//  (`false`, SANS exception), l'état mémoire était basculé ET la SnackBar
//  promettait « vous serez alerté à sa prochaine course » alors que la clé
//  n'était pas écrite : promesse FAUSSE, le cheval disparaissait au
//  rechargement suivant, sans aucun signal.
//
//  CORRECTIF (fiche_cheval_screen.dart, commit 415ead5)
//  ────────────────────────────────────────────────────
//  Le booléen est collecté. Sur refus : l'état mémoire n'est PAS basculé
//  (cohérence RAM/disque), une SnackBar rouge est affichée,
//  `derniereErreurSuivi` est renseignée, et l'icône reste « non suivi ».
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/screens/fiche_cheval_screen.dart';

import 'support/store_refuseur.dart';

const String _kCleSuivis = 'chevaux_suivis_v1';

ZtPartant _partant() => ZtPartant(
      numero: '7',
      nom: 'IDEAL DU MOULIN',
      driver: 'D. Thomain',
      entraineur: 'P. Allaire',
      proprietaire: 'Ecurie',
      gains: '',
      record: '',
      musique: '1a2a3a',
      cote: '5.0',
      ageSexe: 'H7',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur();
  });

  testWidgets('TG86-e1 — suivi refusé : l\'icône ne bascule PAS et un '
      'signalement rouge apparaît', (WidgetTester tester) async {
    store.refuser(<String>[_kCleSuivis]);

    await tester.pumpWidget(MaterialApp(
      home: FicheChevalScreen(partant: _partant()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // État initial : non suivi (cloche barrée).
    expect(find.byIcon(Icons.notifications_none), findsOneWidget,
        reason: 'TÉMOIN : au départ le cheval n\'est pas suivi');

    await tester.tap(find.byIcon(Icons.notifications_none));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // ignore: avoid_print
    print('[TG86-e1] iconeActive=${find.byIcon(Icons.notifications_active).evaluate().length} '
        '| iconeInactive=${find.byIcon(Icons.notifications_none).evaluate().length} '
        '| surDisque=${store.contient(_kCleSuivis)}');

    expect(find.byIcon(Icons.notifications_none), findsOneWidget,
        reason: '★ LE DÉFAUT CORRIGÉ : l\'état mémoire n\'est PAS basculé — '
            'aucune incohérence RAM/disque');
    expect(find.byIcon(Icons.notifications_active), findsNothing);
    expect(store.contient(_kCleSuivis), isFalse,
        reason: 'TÉMOIN : rien n\'a été écrit sur le disque');
    expect(find.byType(SnackBar), findsOneWidget,
        reason: 'le refus est SIGNALÉ à l\'utilisateur');
  });

  testWidgets('TG86-e2 — suivi accepté : l\'icône bascule ET la clé est '
      'écrite sur le disque', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: FicheChevalScreen(partant: _partant()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byIcon(Icons.notifications_none));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // ignore: avoid_print
    print('[TG86-e2] iconeActive=${find.byIcon(Icons.notifications_active).evaluate().length} '
        '| surDisque=${store.contient(_kCleSuivis)} '
        '| valeurs=${store.valeurs}');

    expect(find.byIcon(Icons.notifications_active), findsOneWidget);
    expect(store.contient(_kCleSuivis), isTrue,
        reason: 'TÉMOIN : l\'écriture a bien été acceptée');
  });
}
