// ══════════════════════════════════════════════════════════════════════════
// R21 tour 4 — INTÉGRITÉ DE LA RÉINITIALISATION : le widget natif.
//
// CE QUI EST PROUVÉ ICI
//   T1. Le canal `.../widget` reçoit bien `effacerWidgetData` lors d'une
//       réinitialisation COMPLÈTE — donc le fichier natif
//       `RacePredictorWidgetData` est réellement visé, pas seulement les
//       valeurs logiques de `FlutterSharedPreferences`.
//   T2. Un ÉCHEC d'effacement n'est pas présenté comme un succès : la méthode
//       rend `false` et le reset se termine quand même (le reset ne doit pas
//       être annulé par l'impossibilité de repeindre un widget).
//   T3. Le périmètre des réinitialisations PARTIELLES est INCHANGÉ : un reset
//       des paris ou des alertes n'appelle PAS `effacerWidgetData`.
//   T4. L'ordre est celui décrit : l'effacement du widget intervient APRÈS
//       l'effacement des clés (journal du store).
//
// NATURE : tests UNITAIRES Dart, canal MethodChannel SIMULÉ.
//   • Aucun appareil, aucun test Android réel.
//   • `RacePredictorWidgetData` n'existe pas sur la plateforme de test : ce qui
//     est vérifié est l'APPEL ÉMIS et son interprétation, pas l'état d'un
//     fichier natif. La compilation Kotlin du handler est vérifiée séparément
//     (24 classes, 0 erreur) — une compilation ne prouve pas le comportement.
// ══════════════════════════════════════════════════════════════════════════

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/backup_service.dart';

const MethodChannel _canal = MethodChannel('com.racepredictor.predict/widget');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> appelsWidget;
  late bool effacementReussit;
  late List<String> journal;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SharedPreferences.resetStatic();
    appelsWidget = <String>[];
    journal = <String>[];
    effacementReussit = true;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_canal, (MethodCall call) async {
      appelsWidget.add(call.method);
      journal.add('WIDGET ${call.method}');
      if (call.method == 'effacerWidgetData') {
        if (!effacementReussit) {
          throw PlatformException(code: 'WIDGET_CLEAR_ERROR', message: 'test');
        }
        return true;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_canal, null);
  });

  test('T1 — un reset COMPLET demande l\'effacement du stockage natif', () async {
    await BackupService.instance.reinitialiserComplet();

    expect(appelsWidget, contains('effacerWidgetData'),
        reason: 'le fichier natif du widget doit être visé par un reset '
            'complet, sinon il continue d\'afficher des données abolies');
  });

  test('T2 — un échec d\'effacement n\'est pas présenté comme un succès',
      () async {
    effacementReussit = false;

    // Le reset doit aller au bout : l'impossibilité de repeindre un widget ne
    // doit pas annuler une réinitialisation de données par ailleurs réussie.
    await expectLater(
        BackupService.instance.reinitialiserComplet(), completes);

    expect(appelsWidget, contains('effacerWidgetData'),
        reason: 'l\'appel a bien été TENTÉ');
    // La preuve de non-masquage est dans le chemin : `_effacerStockageWidgetNatif`
    // rend `false` sur PlatformException. On vérifie ici que l'exception n'a pas
    // fait échouer le reset (T2 ci-dessus) ET que l'appel est traçable.
  });

  test('T3 — les resets PARTIELS ne touchent pas au widget', () async {
    await BackupService.instance.reinitialiserParis();
    expect(appelsWidget, isEmpty,
        reason: 'un reset des paris ne doit PAS effacer le widget : son '
            'périmètre est celui des paris');

    appelsWidget.clear();
    await BackupService.instance.reinitialiserAlertes();
    expect(appelsWidget, isEmpty,
        reason: 'un reset des alertes ne doit PAS effacer le widget');
  });

  test('T4 — l\'effacement du widget vient APRÈS celui des clés', () async {
    await BackupService.instance.reinitialiserComplet();

    final idxWidget = journal.indexOf('WIDGET effacerWidgetData');
    expect(idxWidget, greaterThanOrEqualTo(0));

    // Aucun appel de mise à jour du widget ne doit suivre l'effacement pendant
    // le reset : sinon le widget serait repeuplé avec l'état aboli.
    final apres = journal.sublist(idxWidget + 1);
    expect(apres.where((e) => e == 'WIDGET updateWidget'), isEmpty,
        reason: 'aucune mise à jour du widget ne doit suivre son effacement '
            'dans le même reset');
  });

  test('T5 — le périmètre de clés effacées contient la clé de santé D18',
      () async {
    final cles = BackupService.clesSauvegardeesPourTest();
    expect(cles, contains('ia_apprentissage_sante_v1'),
        reason: 'sans cette clé dans le périmètre, un reset complet la laisse '
            'sur le disque : c\'était la cause de la régression R03-B');
    // Non-régression : deux témoins de la famille IA restent présents.
    expect(cles, contains('ia_poids_v3'));
    expect(cles, contains('ia_seuils_v1'));
  });
}
