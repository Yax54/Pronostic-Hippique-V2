import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/widgets/adaptation/cadre_adaptatif.dart';

Future<void> pincer(WidgetTester t,
    {Offset centre = const Offset(400, 300)}) async {
  final a = await t.startGesture(centre - const Offset(40, 0), pointer: 21);
  final b = await t.startGesture(centre + const Offset(40, 0), pointer: 22);
  await a.moveBy(const Offset(-40, 0));
  await b.moveBy(const Offset(40, 0));
  await t.pump();
  await b.up();
  await a.up();
  await t.pump();
}

void main() {
  testWidgets(
      'L8 pincement sur bouton, ancrage, toucher, déplacement et retour',
      (t) async {
    var clics = 0;
    final cible = find.byKey(const ValueKey('bouton'));
    await t.pumpWidget(MaterialApp(
        builder: cadreAdaptatif,
        home: Scaffold(
            body: Center(
                child: SizedBox(
                    width: 240,
                    height: 100,
                    child: ElevatedButton(
                        key: const ValueKey('bouton'),
                        onPressed: () => clics++,
                        child: const Text('Ouvrir')))))));
    await pincer(t);
    expect(clics, 0);
    expect(t.getTopLeft(cible), const Offset(160, 200));
    expect(t.getCenter(cible), const Offset(400, 300));
    await t.tap(cible);
    await t.pump();
    expect(clics, 1);
    final a = await t.startGesture(const Offset(100, 100));
    final b = await t.startGesture(const Offset(200, 100));
    await a.moveBy(const Offset(100, 80));
    await b.moveBy(const Offset(100, 80));
    await a.up();
    await b.up();
    await t.pump();
    expect(t.getCenter(cible), const Offset(500, 380));
    await t.tap(find.byKey(const ValueKey('zoom-retour')));
    await t.pump();
    expect(t.getTopLeft(cible), const Offset(280, 250));
    expect(find.byKey(const ValueKey('zoom-retour')), findsNothing);
  });
  testWidgets('L8 liste à un doigt, dialog et rotation', (t) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await t.pumpWidget(MaterialApp(
        builder: cadreAdaptatif,
        home: Scaffold(
            body: ListView.builder(
                controller: scroll,
                itemCount: 120,
                itemBuilder: (context, i) => ListTile(
                    title: Text('Entrée $i'),
                    onTap: () => showDialog<void>(
                        context: context,
                        builder: (_) =>
                            const AlertDialog(content: Text('Visible'))))))));
    await t.drag(find.byType(ListView), const Offset(0, -230));
    await t.pumpAndSettle();
    expect(scroll.offset, greaterThan(100));
    await t.tapAt(const Offset(200, 250));
    await t.pumpAndSettle();
    expect(find.text('Visible'), findsOneWidget);
    await pincer(t);
    expect(find.byKey(const ValueKey('zoom-retour')), findsOneWidget);
    t.view.physicalSize = const Size(1000, 1300);
    addTearDown(t.view.reset);
    await t.pump();
    expect(find.byKey(const ValueKey('zoom-retour')), findsNothing);
    expect(find.text('Visible'), findsOneWidget);
  });
}
