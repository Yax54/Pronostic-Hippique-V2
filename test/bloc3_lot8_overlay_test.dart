import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/widgets/adaptation/cadre_adaptatif.dart';
import 'package:pronostic_hippique/widgets/adaptation/zoom_global.dart';
import 'bloc3_lot8_gestes_test.dart' show pincer;

void main() {
  final retour = find.byKey(const ValueKey('zoom-retour'));
  testWidgets('L8 geste de recadrage réservé et clavier', (t) async {
    var appels = 0;
    await t.pumpWidget(MaterialApp(
        builder: cadreAdaptatif,
        home: Scaffold(
            body: Center(
                child: ZoneGesteLocal(
                    child: GestureDetector(
                        onScaleUpdate: (d) => appels++,
                        child: Container(
                            width: 200, height: 200, color: Colors.green)))))));
    await pincer(t);
    expect(appels, greaterThan(0));
    expect(retour, findsNothing);
    await pincer(t, centre: const Offset(110, 120));
    expect(retour, findsOneWidget);
    t.view.viewInsets = const FakeViewPadding(bottom: 250);
    addTearDown(t.view.reset);
    await t.pump();
    expect(retour, findsNothing);
  });
  testWidgets('L8 feuille modale, retour de route et contacts annulés',
      (t) async {
    await t.pumpWidget(MaterialApp(
        builder: cadreAdaptatif,
        navigatorObservers: [ObservateurZoom()],
        home: Scaffold(
            body: Builder(
                builder: (c) => Center(
                    child: TextButton(
                        onPressed: () => showModalBottomSheet<void>(
                            context: c,
                            builder: (_) => const SizedBox(
                                height: 260,
                                child: Center(child: Text('Feuille')))),
                        child: const Text('Ouvrir')))))));
    await t.pumpAndSettle();
    final a = await t.startGesture(const Offset(320, 300));
    final b = await t.startGesture(const Offset(480, 300));
    await b.cancel();
    await a.cancel();
    await t.pump();
    await pincer(t);
    expect(retour, findsOneWidget);
    await t.tap(find.text('Ouvrir'));
    await t.pumpAndSettle();
    expect(retour, findsNothing);
    expect(find.text('Feuille'), findsOneWidget);
    await pincer(t, centre: const Offset(400, 470));
    expect(retour, findsOneWidget);
    Navigator.of(t.element(find.text('Feuille'))).pop();
    await t.pumpAndSettle();
    expect(retour, findsNothing);
    expect(find.text('Ouvrir'), findsOneWidget);
  });

  testWidgets(
      'L8 bords, zoom plafonné, défilement à un doigt agrandi et bouton mobile',
      (t) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final liste = find.byType(ListView);
    await t.pumpWidget(MaterialApp(
        builder: cadreAdaptatif,
        home: Scaffold(
            body: ListView.builder(
                controller: scroll,
                itemCount: 200,
                itemBuilder: (_, i) =>
                    SizedBox(height: 50, child: Text('Ligne $i'))))));
    await pincer(t);
    await pincer(t);
    await pincer(t);
    expect(t.getTopLeft(liste), const Offset(-1200, -900));
    await t.dragFrom(const Offset(300, 450), const Offset(0, -240));
    await t.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    expect(t.getTopLeft(liste), const Offset(-1200, -900));
    final a = await t.startGesture(const Offset(380, 260));
    final b = await t.startGesture(const Offset(420, 260));
    await a.moveBy(const Offset(1800, 1200));
    await b.moveBy(const Offset(1800, 1200));
    await t.pump();
    expect(t.getTopLeft(liste), Offset.zero);
    await a.moveBy(const Offset(-3400, -2500));
    await b.moveBy(const Offset(-3400, -2500));
    await a.up();
    await b.up();
    await t.pump();
    expect(t.getBottomRight(liste), const Offset(800, 600));
    await t.longPress(retour);
    await t.pumpAndSettle();
    expect(t.getCenter(retour).dx, lessThan(400));
    await t.tap(retour);
    await t.pump();
    expect(t.getTopLeft(liste), Offset.zero);
    expect(scroll.offset, greaterThan(0));
  });
}
