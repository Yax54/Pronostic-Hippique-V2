// ═══════════════════════════════════════════════════════════════════════════
//  M7-a — EXPÉRIENCE CONTRÔLÉE DE CAUSALITÉ
//
//  QUESTION POSÉE PAR L'UTILISATEUR :
//    « démontre que la tâche asynchrone identifiée était bien responsable de
//      l'instabilité et que sa correction ne perturbe pas les mécanismes
//      d'actualisation. »
//
//  PROTOCOLE (aucune modification de production, aucun test protégé touché) :
//
//    SÉRIE A — on reproduit EXACTEMENT la séquence qui instabilise : un
//      scénario « programme vide » (comme M4-b) puis immédiatement M7-a,
//      SANS drain. On répète N fois.
//
//    SÉRIE B — même séquence, mais on attend `attendreTachesEnVol()` entre les
//      deux. Cette méthode EXISTE DÉJÀ en production (ajoutée pour ce
//      défaut) ; on ne fait que l'APPELER.
//
//    PRÉDICTION DE LA CAUSALITÉ : si la tâche en vol est bien la cause,
//      alors A produit parfois/stabilirement 3 et B produit toujours 2.
//
//    PRÉDICTION DE NON-PERTURBATION : en SÉRIE C (M7-a isolé, avec drain),
//      on doit obtenir 2 — donc le drain ne change pas le comportement
//      nominal des mécanismes d'actualisation.
//
//  ⚠️ ON NE MODIFIE PAS `mecanismes_actualisation_mesure_test.dart` :
//     son assertion `expect(compteur.programme, 2)` reste intacte.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';

import '../support/corpus_pmu_replay.dart';

/// Même règle de comptage que le test de référence, pour être comparable.
class _Compteur {
  int programme = 0;

  http.Client client(CorpusCourse c) {
    final interieur = clientPourCorpus(c);
    return MockClient((http.Request req) async {
      final p = req.url.path;
      if (!p.contains('performances-detaillees') && !p.contains('participants')) {
        programme++;
      }
      final r = await interieur.send(http.Request(req.method, req.url)
        ..headers.addAll(req.headers)
        ..bodyBytes = req.bodyBytes);
      return http.Response.fromStream(r);
    });
  }
}

Future<T> _avec<T>(http.Client c, Future<T> Function() corps) async {
  late T r;
  await http.runWithClient(() async {
    r = await corps();
  }, () => c);
  return r;
}

CorpusCourse _course() => (chargerManifeste()
      ..sort((a, b) => b.nParticipants.compareTo(a.nParticipants)))
    .first;

/// Un scénario « journée sans course » : programme vide, aucun partant.
/// C'est ce que fait M4-b juste avant M7-a dans le fichier de référence.
http.Client _vide() => MockClient((http.Request req) async => http.Response(
      jsonEncode(<String, Object?>{
        'programme': <String, Object?>{'reunions': <Object?>[]},
      }),
      200,
      headers: <String, String>{'content-type': 'application/json'},
    ));

/// Deux cycles inchangés, exactement comme M7-a.
Future<int> _deuxCycles() async {
  DataRefreshService.instance.viderMemoirePourResetComplet();
  CoteTrackerService.instance.reinitialiserCompteurPourTest();
  final c = _course();
  final compteur = _Compteur();
  await _avec(compteur.client(c), () async {
    await DataRefreshService.instance.refresh();
    await DataRefreshService.instance.refresh();
  });
  return compteur.programme;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('M7-a — SÉRIE A : séquence couplée SANS drain', () async {
    final mesures = <int>[];
    for (var i = 0; i < 5; i++) {
      // Scénario « programme vide » : engage la cascade puis la laisse filer.
      DataRefreshService.instance.viderMemoirePourResetComplet();
      await _avec(_vide(), () => DataRefreshService.instance.refresh());

      final enVol = DataRefreshService.instance.nbTachesEnVol;
      final p = await _deuxCycles();
      mesures.add(p);
      // ignore: avoid_print
      print('[SÉRIE A] essai ${i + 1} : tachesEnVolAvant=$enVol programme=$p');
    }
    // ignore: avoid_print
    print('[SÉRIE A] RÉSULTATS = $mesures');
  }, timeout: const Timeout(Duration(minutes: 4)));

  test('M7-a — SÉRIE B : séquence couplée AVEC drain', () async {
    final mesures = <int>[];
    for (var i = 0; i < 5; i++) {
      DataRefreshService.instance.viderMemoirePourResetComplet();
      await _avec(_vide(), () => DataRefreshService.instance.refresh());

      // ★ LE SEUL AJOUT : on attend la fin du travail déjà engagé.
      await DataRefreshService.instance.attendreTachesEnVol();
      final enVol = DataRefreshService.instance.nbTachesEnVol;

      final p = await _deuxCycles();
      mesures.add(p);
      // ignore: avoid_print
      print('[SÉRIE B] essai ${i + 1} : tachesEnVolApresDrain=$enVol '
          'programme=$p');
    }
    // ignore: avoid_print
    print('[SÉRIE B] RÉSULTATS = $mesures');
  }, timeout: const Timeout(Duration(minutes: 4)));

  test('M7-a — SÉRIE D : avec drain, quels CHEMINS exactement ?', () async {
    DataRefreshService.instance.viderMemoirePourResetComplet();
    await _avec(_vide(), () => DataRefreshService.instance.refresh());
    await DataRefreshService.instance.attendreTachesEnVol();

    DataRefreshService.instance.viderMemoirePourResetComplet();
    CoteTrackerService.instance.reinitialiserCompteurPourTest();
    final c = _course();
    final chemins = <String>[];
    final interieur = clientPourCorpus(c);
    final client = MockClient((http.Request req) async {
      chemins.add(req.url.path);
      final r = await interieur.send(http.Request(req.method, req.url)
        ..headers.addAll(req.headers)
        ..bodyBytes = req.bodyBytes);
      return http.Response.fromStream(r);
    });
    await _avec(client, () async {
      await DataRefreshService.instance.refresh();
      await DataRefreshService.instance.refresh();
    });
    // ignore: avoid_print
    print('[SÉRIE D] ${chemins.length} requête(s) :');
    for (final p in chemins) {
      // ignore: avoid_print
      print('[SÉRIE D]   $p');
    }
    final seau = chemins
        .where((p) => !p.contains('performances-detaillees') &&
            !p.contains('participants'))
        .length;
    // ignore: avoid_print
    print('[SÉRIE D] seau programme = $seau');
  }, timeout: const Timeout(Duration(minutes: 4)));
}
