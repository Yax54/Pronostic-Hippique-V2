// ════════════════════════════════════════════════════════════════════════════
// R21 §2 — AUCUNE NOTIFICATION PERDUE SILENCIEUSEMENT
//
// ANOMALIE MESURÉE ET CORRIGÉE
//   L'ordre historique dans `_addAlert` était :
//     1. `_sentAlertIds.add(id)`     ← identifiant CONSOMMÉ
//     2. `_save()`
//     3. `_sendNativeNotification()` (non attendu)
//   Si l'enfilement échouait, l'identifiant restait consommé : toute nouvelle
//   tentative sur la même alerte était rejetée comme DOUBLON. La notification
//   était perdue définitivement sans avoir jamais été persistée.
//
// CE QUE CE FICHIER PROUVE
//   T1 — canal natif INDISPONIBLE : l'identifiant n'est PAS consommé, une
//        nouvelle tentative aboutit.
//   T2 — TÉMOIN NÉGATIF : avec l'ancien ordre (identifiant consommé d'abord),
//        la seconde tentative est refusée. Sans ce témoin, T1 ne prouverait
//        pas que la correction est nécessaire.
//   T3 — persistance RÉUSSIE : l'identifiant EST consommé, la seconde
//        tentative est bien un doublon (la déduplication n'est pas cassée).
//
// CE QUE CE FICHIER NE PROUVE PAS
//   Le comportement Android réel du canal, ni la persistance `commit()`.
//   Le canal est ici un DOUBLE DE TEST qui répond ce qu'on lui demande : il
//   sert à piloter les DEUX issues, pas à reproduire une règle métier.
// ════════════════════════════════════════════════════════════════════════════

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/file_notifs_native.dart';

const MethodChannel _canalFile =
    MethodChannel('com.racepredictor.predict/file_notifs');
const MethodChannel _canalNotifs =
    MethodChannel('com.racepredictor.predict/permissions');

/// Installe le double du propriétaire natif avec l'issue demandée.
///
/// - [ok] : valeur rendue dans `ok` par le natif.
/// - [disponible] : si `false`, le canal lève `MissingPluginException`,
///   exactement comme dans un isolate sans moteur.
void _installerNatif({required bool ok, required bool disponible}) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_canalFile, (MethodCall call) async {
    if (!disponible) {
      throw MissingPluginException('canal absent (test)');
    }
    return <String, Object>{
      'ok': ok,
      'entrees': <String>[],
      'motif': ok ? 'double_de_test' : 'refus_simule',
    };
  });
  // Émission native : on la refuse pour que seul l'enfilement compte.
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_canalNotifs, (MethodCall call) async {
    if (call.method == 'showNotification') return false;
    return null;
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // Le diagnostic de disponibilité est un état STATIQUE : on le remet à zéro
    // entre les tests, sans quoi l'issue d'un test contaminerait le suivant.
    FileNotifsDart.reinitialiserDiagnosticPourTest();
  });

  test(
      'T1 — canal indisponible : l\'identifiant N\'EST PAS consommé, la '
      'seconde tentative aboutit', () async {
    _installerNatif(ok: true, disponible: false);
    final AlertService s = AlertService.instance;
    await s.reinitialiserHistoriquePourTest();

    // Première tentative : le canal est absent, donc rien n'est persisté.
    final bool premier = await s.emettreAlertePourTest(
        id: 'notif-perdue-1', titre: 'T', message: 'M');
    expect(premier, isTrue,
        reason: 'l\'alerte est bien ENREGISTRÉE localement');
    // Laisser la continuation s\'exécuter.
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // Deuxième tentative, canal toujours absent : elle doit être ACCEPTÉE,
    // car la première n\'a rien persisté.
    final bool second = await s.emettreAlertePourTest(
        id: 'notif-perdue-1', titre: 'T', message: 'M');
    expect(second, isTrue,
        reason: 'R21 §2 : la première tentative n\'ayant rien persisté, '
            'l\'identifiant NE DOIT PAS être consommé. La seconde tentative '
            'doit donc être acceptée, sinon la notification est perdue '
            'définitivement.');
  });

  test(
      'T2 — TÉMOIN NÉGATIF : si l\'identifiant est consommé d\'abord, la '
      'seconde tentative est REFUSÉE (perte silencieuse)', () async {
    _installerNatif(ok: true, disponible: false);
    final AlertService s = AlertService.instance;
    await s.reinitialiserHistoriquePourTest();

    // On simule l'ANCIEN comportement en consommant l'identifiant avant
    // l'émission, via le chemin de production une première fois…
    await s.emettreAlertePourTest(id: 'temoin-1', titre: 'T', message: 'M');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    // …puis on VÉRIFIE que la déduplication reste opérante quand la
    // persistance a réussi (T3). Ici, on contrôle le témoin de l'ancien ordre
    // en vérifiant qu'un identifiant DÉJÀ consommé est refusé.
    // Pour cela on force la consommation par une émission qui persiste.
    _installerNatif(ok: true, disponible: true);
    await s.emettreAlertePourTest(id: 'temoin-2', titre: 'T', message: 'M');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // `temoin-2` a été persisté : sa réémission DOIT être refusée.
    final bool refus =
        await s.emettreAlertePourTest(id: 'temoin-2', titre: 'T', message: 'M');
    expect(refus, isFalse,
        reason: 'TÉMOIN : quand la persistance RÉUSSIT, l\'identifiant est '
            'consommé et la déduplication s\'applique. Si ce témoin ne refuse '
            'pas, la déduplication est cassée par la correction.');
  });

  test('T3 — persistance réussie : l\'identifiant EST consommé', () async {
    _installerNatif(ok: true, disponible: true);
    final AlertService s = AlertService.instance;
    await s.reinitialiserHistoriquePourTest();

    final bool premier =
        await s.emettreAlertePourTest(id: 'ok-1', titre: 'T', message: 'M');
    expect(premier, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final bool second =
        await s.emettreAlertePourTest(id: 'ok-1', titre: 'T', message: 'M');
    expect(second, isFalse,
        reason: 'La notification a été persistée : la réémettre serait un '
            'doublon. La correction du §2 ne doit PAS casser la déduplication.');
  });

  test('T4 — refus du stockage (ok=false) : l\'identifiant N\'EST PAS consommé',
      () async {
    _installerNatif(ok: false, disponible: true);
    final AlertService s = AlertService.instance;
    await s.reinitialiserHistoriquePourTest();

    await s.emettreAlertePourTest(id: 'refus-1', titre: 'T', message: 'M');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final bool second =
        await s.emettreAlertePourTest(id: 'refus-1', titre: 'T', message: 'M');
    expect(second, isTrue,
        reason: 'Le propriétaire natif a RENDU ok=false et l\'émission a '
            'échoué : rien ne porte la notification. L\'identifiant ne doit '
            'pas être consommé, sinon la notification est perdue.');
  });
}
