// ═══════════════════════════════════════════════════════════════════════════
//  M7-a — CAUSE DE LA 3ᵉ REQUÊTE « programme » : MESURE PAR CHEMIN EXACT
//
//  OBJET : le test de référence (`mecanismes_actualisation_mesure_test.dart`,
//          M7-a) compte `programme++` pour TOUTE URL qui n'est ni
//          `performances-detaillees` ni `participants`. Son assertion protégée
//          attend `programme == 2` pour deux cycles.
//
//          Une requête `/programme/.../pronostics` tombe donc dans le seau
//          « programme ». Si la cascade en émet une, le compteur affiche 3
//          alors que le rafraîchissement, lui, a bien été mutualisé.
//
//  MÉTHODE : on n'altère AUCUN compteur existant. On enregistre la liste
//            ordonnée des chemins réellement demandés, puis on la classe.
//
//  CE FICHIER N'IMPLÉMENTE AUCUNE FORMULE ET NE MODIFIE AUCUN MÉCANISME.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/data_refresh_service.dart';

import '../support/corpus_pmu_replay.dart';

/// Enregistre les chemins exacts, sans jamais modifier la réponse.
class _Trace {
  final List<String> chemins = <String>[];

  http.Client client(CorpusCourse c) {
    final interieur = clientPourCorpus(c);
    return MockClient((http.Request req) async {
      chemins.add(req.url.path);
      final r = await interieur.send(http.Request(req.method, req.url)
        ..headers.addAll(req.headers)
        ..bodyBytes = req.bodyBytes);
      return http.Response.fromStream(r);
    });
  }

  /// Classement par SEAU, avec la même règle que le compteur de référence…
  Map<String, int> parSeauDeReference() {
    var programme = 0, participants = 0, perfdet = 0, pronostics = 0;
    for (final p in chemins) {
      if (p.contains('performances-detaillees')) {
        perfdet++;
      } else if (p.contains('participants')) {
        participants++;
      } else if (p.contains('pronostics')) {
        pronostics++;
      } else {
        programme++; // ← règle du compteur de référence
      }
    }
    return <String, int>{
      'programme(strict)': programme,
      'participants': participants,
      'perfdet': perfdet,
      'pronostics': pronostics,
      'TOTAL SEAU programme DU TEST': programme + pronostics,
    };
  }

  /// Ce que M7-a compte réellement.
  int get ceQueCompteM7a =>
      chemins.where((p) => !p.contains('performances-detaillees') &&
              !p.contains('participants'))
          .length;

  /// Le nombre de cycles de rafraîchissement RÉELS = appels vers `/programme/<date>`
  /// sans suffixe /R../C..
  int get cyclesReels =>
      chemins.where((p) => RegExp(r'/programme/[^/]+$').hasMatch(p)).length;
}

Future<T> _avec<T>(http.Client c, Future<T> Function() corps) async {
  late T r;
  await http.runWithClient(() async {
    r = await corps();
  }, () => c);
  return r;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('M7-a : quelles URLs sont réellement émises sur deux cycles ?',
      () async {
    _reinitialiser();
    final c = (chargerManifeste()
          ..sort((a, b) => b.nParticipants.compareTo(a.nParticipants)))
        .first;
    final trace = _Trace();
    final client = trace.client(c);

    await _avec(client, () async {
      await DataRefreshServiceRef.refresh();
      await DataRefreshServiceRef.refresh();
    });

    // ignore: avoid_print
    print('[M7-a-CHEMINS] ${trace.chemins.length} requête(s) :');
    for (final p in trace.chemins) {
      // ignore: avoid_print
      print('[M7-a-CHEMINS]   $p');
    }
    trace.parSeauDeReference().forEach((k, v) {
      // ignore: avoid_print
      print('[M7-a-CHEMINS] $k = $v');
    });
    // ignore: avoid_print
    print('[M7-a-CHEMINS] cyclesReels (appels vers `/programme/<date>`) = '
        '${trace.cyclesReels}');

    // L'assertion protégée porte sur `ceQueCompteM7a`. On le MESURE.
    // ignore: avoid_print
    print('[M7-a-CHEMINS] ce que M7-a compte = ${trace.ceQueCompteM7a}');

    // ❗ Aucune assertion ici : ce fichier mesure, il ne juge pas.
  });
}

// ── Accès à la PRODUCTION, sans copie ni reproduction ──────────────────────
void _reinitialiser() =>
    DataRefreshService.instance.viderMemoirePourResetComplet();

class DataRefreshServiceRef {
  static Future<void> refresh() => DataRefreshService.instance.refresh();
}
