// A36 : exerce le vrai point d'entrée de production, jamais une copie
// du garde. Aucun consommateur ne doit être amorcé sans accord natif.
import 'dart:async';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/main.dart' as app;
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/amorcage_restauration.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';

const _canal = MethodChannel('com.racepredictor.predict/permissions');
const _refus =
    'Stockage indisponible. Fermez puis rouvrez l’application.';

void _sansConsommateur() {
  expect(AmorcageRestauration.instance.dernier, isNull);
  expect(PontElo.instance.depotPourSauvegarde, isNull);
  expect(ArriveeOfficielleService.instance.estCharge, isFalse);
  expect(DataRefreshService.instance.derniereTentative, isNull);
  expect(DataRefreshService.instance.reunions, isEmpty);
  expect(PmuProvider.surConservationConfirmee, isNull);
  expect(find.byType(app.PronosticHippiqueApp), findsNothing);
  expect(find.byType(app.MainNavigation), findsNothing);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messager =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const cas = <String, Object?>{
    'refus explicite false': false,
    'réponse nulle': null,
    'erreur native': 'erreur',
    'canal absent': 'absent',
  };
  for (final scenario in cas.entries) {
    testWidgets('A36/main — ${scenario.key}', (tester) async {
      expect(defaultTargetPlatform, TargetPlatform.android);
      addTearDown(() {
        messager.setMockMethodCallHandler(_canal, null);
      });
      var demandes = 0;
      if (scenario.value == 'absent') {
        // Une réponse binaire absente (pas une enveloppe succès null)
        // déclenche la vraie MissingPluginException du MethodChannel.
        messager.setMockMessageHandler(_canal.name, (message) async {
          final appel = const StandardMethodCodec().decodeMethodCall(message!);
          expect(appel.method, 'attendreMoteurGains');
          demandes++;
          return null;
        });
      } else {
        messager.setMockMethodCallHandler(_canal, (appel) async {
          expect(appel.method, 'attendreMoteurGains');
          demandes++;
          if (scenario.value == 'erreur') {
            throw PlatformException(code: 'PROPRIETAIRE_GAINS');
          }
          return scenario.value;
        });
      }
      _sansConsommateur();
      app.main();
      await tester.pumpAndSettle();
      expect(find.text(_refus), findsOneWidget);
      _sansConsommateur();
      expect(demandes, 1);
    });
  }

  testWidgets('A36/main — admission en attente, aucun amorçage',
      (tester) async {
    expect(defaultTargetPlatform, TargetPlatform.android);
    addTearDown(() {
      messager.setMockMethodCallHandler(_canal, null);
    });
    final retour = Completer<bool>();
    var demandes = 0;
    messager.setMockMethodCallHandler(_canal, (appel) async {
      expect(appel.method, 'attendreMoteurGains');
      demandes++;
      return retour.future;
    });
    app.main();
    try {
      await tester.pump();
      expect(demandes, 1);
      expect(find.text(_refus), findsNothing);
      _sansConsommateur();
    } finally {
      // Ne pas laisser un main() asynchrone en vol après le test.
      retour.complete(false);
      await tester.pumpAndSettle();
    }
    expect(find.text(_refus), findsOneWidget);
    _sansConsommateur();
  });
}
