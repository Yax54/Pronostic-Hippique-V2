// ════════════════════════════════════════════════════════════════════════════
// R21 tour 6 — §2 : LE MODE SOMMEIL REVIENT A SON ETAT INITIAL APRES UN RESET
//
// PROPRIETE TESTEE
//
//   Après une réinitialisation COMPLETE, le mode Sommeil est INACTIF — sur le
//   disque ET dans le cache RAM qui porte réellement la décision d'émission.
//
// POURQUOI LE CACHE RAM COMPTE AUTANT QUE LE DISQUE
//
//   `_sendNativeNotification` lit `_plageSommeilCache` de façon SYNCHRONE
//   (porte rendue synchrone au tour 4 pour ne pas rouvrir R-13). Effacer la
//   clé sans remettre ce cache à `inactive` laisse donc une plage abolie
//   continuer de retenir des notifications après le reset.
//
// DISCRIMINANCE
//
//   Sans la remise à `inactive` ajoutée au tour 6, T2 et T3 ÉCHOUENT. C'est
//   vérifié en neutralisant la ligne, pas supposé.
//
// NATURE : test Dart du VRAI code de production (`AlertService.instance`).
// Aucun test Android réel n'est exécuté ici.
// ════════════════════════════════════════════════════════════════════════════
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/mode_sommeil.dart';

/// Plage ACTIVE en permanence : de 00:00 à 23:59, tous les jours.
/// Construite avec les champs déjà définis par le module — aucune invention.
String _plageToujoursActive() => jsonEncode(<String, dynamic>{
      'actif': true,
      'heureDebut': 0,
      'minuteDebut': 0,
      'heureFin': 23,
      'minuteFin': 59,
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.racepredictor.predict/notifications'),
      (MethodCall call) async => null,
    );
  });

  test('T1 — la clé alerte_sommeil_v1 est DANS le périmètre de reset complet',
      () {
    final List<String> cles = BackupService.clesSauvegardeesPourTest();
    expect(cles, contains('alerte_sommeil_v1'),
        reason: 'Mesure : la clé doit figurer dans le périmètre réellement '
            'effacé, sans quoi un reset « complet » la laisserait en place.');
  });

  test('T2 — après un reset COMPLET, la plage effective est INACTIVE',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'alerte_sommeil_v1': _plageToujoursActive(),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    // Le cache est alimenté par `_load()`, appelé au démarrage de l'app.
    // On le déclenche ici par le chemin public de production.
    await AlertService.instance.recharger();

    // État de départ vérifié : le mode Sommeil est bien ACTIF avant le reset.
    expect(AlertService.instance.plageSommeilPourDiagnostic().actif, isTrue,
        reason:
            'Précondition : la plage doit avoir été chargée et être active, '
            'sinon le test ne prouverait rien.');

    await BackupService.instance.reinitialiserComplet();

    // (a) le disque est vierge
    expect(prefs.getString('alerte_sommeil_v1'), isNull,
        reason: 'Le disque ne doit plus porter la plage.');

    // (b) LE CACHE RAM AUSSI — c'est la garantie réellement opérante.
    expect(AlertService.instance.plageSommeilPourDiagnostic().actif, isFalse,
        reason: 'SÉCURITÉ (§2) : la décision d\'émission lit CE cache de façon '
            'synchrone. S\'il conserve l\'ancienne plage, des notifications '
            'restent retenues après le reset, alors que l\'utilisateur vient '
            'de réinitialiser ce réglage.');
  });

  test('T3 — la plage effective EST EXACTEMENT l\'état par défaut du module',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'alerte_sommeil_v1': _plageToujoursActive(),
    });
    await SharedPreferences.getInstance();
    await AlertService.instance.recharger();
    await BackupService.instance.reinitialiserComplet();

    final PlageSommeil effective =
        AlertService.instance.plageSommeilPourDiagnostic();
    // Aucune valeur nouvelle n'est inventée : on compare au défaut DÉJÀ
    // défini par `mode_sommeil.dart` (22h00 → 07h00, actif=false), qui est
    // aussi celui appliqué par Kotlin quand la clé est absente.
    expect(effective.actif, PlageSommeil.inactive.actif);
    expect(effective.heureDebut, PlageSommeil.inactive.heureDebut);
    expect(effective.minuteDebut, PlageSommeil.inactive.minuteDebut);
    expect(effective.heureFin, PlageSommeil.inactive.heureFin);
    expect(effective.minuteFin, PlageSommeil.inactive.minuteFin);
  });

  test('T4 — un reset PARTIEL de l\'apprentissage IA PRÉSERVE la plage',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'alerte_sommeil_v1': _plageToujoursActive(),
      'ia_poids_v3': jsonEncode(<String, dynamic>{'x': 1}),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await AlertService.instance.recharger();
    final String? avant = prefs.getString('alerte_sommeil_v1');

    await BackupService.instance.reinitialiserIA();

    expect(prefs.getString('alerte_sommeil_v1'), avant,
        reason: '§2 : une réinitialisation limitée à l\'apprentissage IA ne '
            'concerne PAS les paramètres de notification. Le réglage doit '
            'survivre à l\'identique.');
    expect(AlertService.instance.plageSommeilPourDiagnostic().actif, isTrue,
        reason: 'Et le cache RAM ne doit pas non plus avoir été touché par un '
            'reset partiel qui ne le concerne pas.');
  });
}
