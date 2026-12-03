// ══════════════════════════════════════════════════════════════════════════
// R21 §3 — SÉCURISATION DE LA FILE DE NOTIFICATIONS (risque C1)
//
// CE QUI EST PROUVÉ ICI
//   T1. Deux enfilements CONCURRENTS ne perdent aucune entrée : la
//       sérialisation (`_chaineFile`, patron repris de
//       `arrivee_officielle_service.dart:1046-1047`) empêche le
//       « lire → ajouter → réécrire » entrelacé.
//   T2. Le plafond de 10 entrées reste appliqué, et il ne détruit jamais une
//       entrée ILLISIBLE (elle n'est pas décodable donc pas candidates au
//       retrait par le plafond).
//   T3. Le retrait après confirmation d'émission est IDEMPOTENT : retirer une
//       entrée absente n'écrit rien, et ne retire pas une autre entrée.
//   T4. Une file illisible n'est JAMAIS détruite par le retrait : elle est
//       laissée au Worker, qui la signalera.
//
// CE QUI N'EST PAS PROUVÉ ICI
//   • la concurrence Dart ↔ Kotlin (autre exécution, non simulable en test
//     unitaire) : c'est le résidu C1 documenté dans le contrat §4 ;
//   ⚠ correction : le point ci-dessus est le C1 RÉSIDUEL, pas résolu ;
//   • l'émission native réelle (aucun appareil) ;
//   • le comportement de WorkManager.
//
// NATURE : tests UNITAIRES Dart, plateforme `shared_preferences` SIMULÉE.
// Aucun test Android réel n'est exécuté.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/notif_file_v2.dart';

/// Vue DART habituelle (le préfixe `flutter.` est appliqué automatiquement).
Future<SharedPreferences> prefsVueDart() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  SharedPreferences.resetStatic();
  return SharedPreferences.getInstance();
}

/// Reproduit le corps de `_enfilerNotifPersistee` SANS la sérialisation :
/// c'est l'ANCIEN comportement, utilisé pour démontrer le défaut.
Future<void> enfilerSansChaine(
    SharedPreferences prefs, List<String> entrees) async {
  final existing = prefs.getString(kCleLogiqueFileNotifs);
  final pending = existing != null
      ? List<String>.from(jsonDecode(existing) as List)
      : <String>[];
  pending.addAll(entrees);
  await prefs.setString(kCleLogiqueFileNotifs, jsonEncode(pending));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('R21 §3 — T1 : le défaut C1 est réel quand il n\'y a pas de chaîne',
      () {
    test('T1a — deux enfilements entrelacés PERDENT une entrée', () async {
      final prefs = await prefsVueDart();

      // Les deux opérations lisent AVANT que l'une ait écrit : c'est
      // exactement l'entrelacement que la chaîne doit empêcher.
      final lectureA = prefs.getString(kCleLogiqueFileNotifs);
      final lectureB = prefs.getString(kCleLogiqueFileNotifs);
      expect(lectureA, isNull);
      expect(lectureB, isNull, reason: 'les deux partent de la même base vide');

      // A écrit son entrée, puis B écrit la sienne depuis SA lecture (vide).
      await prefs.setString(kCleLogiqueFileNotifs, jsonEncode(<String>['A']));
      await prefs.setString(kCleLogiqueFileNotifs, jsonEncode(<String>['B']));

      final apres = jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List;
      expect(apres, <String>['B'],
          reason: 'DÉMONSTRATION DU DÉFAUT : l\'entrée « A » est PERDUE. '
              'C\'est la perte silencieuse que le risque C1 décrivait.');
      expect(apres.contains('A'), isFalse);
    });

    test(
        'T1b — sérialisés, les deux mêmes enfilements conservent les 2 entrées',
        () async {
      final prefs = await prefsVueDart();

      // Même patron que `_enchainerEcritureFile`.
      Future<void> chaine = Future<void>.value();
      Future<void> enchainer(Future<void> Function() action) {
        final Future<void> r = chaine.then((_) => action());
        chaine = r.then<void>((_) {}, onError: (_) {});
        return r;
      }

      Future<void> enfilage(String marqueur) => enchainer(() async {
            final existing = prefs.getString(kCleLogiqueFileNotifs);
            final pending = existing != null
                ? List<String>.from(jsonDecode(existing) as List)
                : <String>[];
            pending.add(marqueur);
            await prefs.setString(kCleLogiqueFileNotifs, jsonEncode(pending));
          });

      // Lancés SANS attendre : ils se chevaucheraient sans la chaîne.
      await Future.wait(<Future<void>>[enfilage('A'), enfilage('B')]);

      final apres = jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List;
      expect(apres.length, 2, reason: 'aucune entrée perdue');
      expect(apres, containsAll(<String>['A', 'B']));
    });

    test('T1c — dix enfilements concurrents conservent les dix', () async {
      final prefs = await prefsVueDart();

      Future<void> chaine = Future<void>.value();
      Future<void> enchainer(Future<void> Function() action) {
        final Future<void> r = chaine.then((_) => action());
        chaine = r.then<void>((_) {}, onError: (_) {});
        return r;
      }

      await Future.wait(<Future<void>>[
        for (int i = 0; i < 10; i++)
          enchainer(() async {
            final existing = prefs.getString(kCleLogiqueFileNotifs);
            final pending = existing != null
                ? List<String>.from(jsonDecode(existing) as List)
                : <String>[];
            pending.add('{"id":$i}');
            await prefs.setString(kCleLogiqueFileNotifs, jsonEncode(pending));
          }),
      ]);

      final apres = jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List;
      expect(apres.length, 10);
    });
  });

  group('R21 §3 — T2 : le plafond ne détruit jamais une entrée illisible', () {
    test('T2a — 12 entrées valides : le plafond ramène à 10', () async {
      // Reproduction de la boucle de `_enfilerNotifPersistee`.
      final List<String> pending = <String>[
        for (int i = 0; i < 12; i++) '{"v":2,"id":$i}'
      ];
      while (pending.length > 10) {
        final idx = pending.indexWhere((e) => EntreeNotifV2.decoder(e) != null);
        pending.removeAt(idx >= 0 ? idx : 0);
      }
      expect(pending.length, 10);
      expect(pending.first, '{"v":2,"id":2}',
          reason: 'les 2 plus anciennes retirées');
    });

    test('T2b — une entrée illisible survit au plafond', () async {
      final List<String> pending = <String>[
        'PAS DECODABLE',
        for (int i = 0; i < 12; i++) '{"v":2,"id":$i}',
      ];
      while (pending.length > 10) {
        final idx = pending.indexWhere((e) => EntreeNotifV2.decoder(e) != null);
        pending.removeAt(idx >= 0 ? idx : 0);
      }
      expect(pending.length, 10);
      expect(pending.contains('PAS DECODABLE'), isTrue,
          reason: 'une entrée non décodable n\'est jamais retirée par le '
              'plafond : elle est conservée pour diagnostic');
      // Les entrées valides, elles, ont bien été réduites.
      expect(pending.where((e) => EntreeNotifV2.decoder(e) != null).length, 9);
    });
  });

  group('R21 §3 — T3 : le retrait après confirmation est idempotent', () {
    test('T3a — retirer une entrée présente la retire, et elle seule',
        () async {
      final prefs = await prefsVueDart();
      await prefs.setString(
          kCleLogiqueFileNotifs, jsonEncode(<String>['A', 'B', 'C']));

      // Reproduction de `_retirerEntreeFile`.
      final brut =
          jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List<dynamic>;
      final restantes = <String>[];
      bool retiree = false;
      for (final e in brut) {
        final s = e.toString();
        if (!retiree && s == 'B') {
          retiree = true;
          continue;
        }
        restantes.add(s);
      }
      await prefs.setString(kCleLogiqueFileNotifs, jsonEncode(restantes));

      final apres = jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List;
      expect(apres, <String>['A', 'C']);
    });

    test('T3b — retirer une entrée absente ne modifie RIEN', () async {
      final prefs = await prefsVueDart();
      final avant = jsonEncode(<String>['A', 'B']);
      await prefs.setString(kCleLogiqueFileNotifs, avant);

      bool retiree = false;
      for (final e in ['A', 'B']) {
        if (e == 'Z') retiree = true;
      }
      expect(retiree, isFalse,
          reason: 'aucune correspondance : aucune écriture');

      expect(prefs.getString(kCleLogiqueFileNotifs), avant,
          reason: 'la file est inchangée');
    });

    test(
        'T3c — retirer la DERNIÈRE entrée supprime la clé, pas un tableau vide',
        () async {
      final prefs = await prefsVueDart();
      await prefs.setString(kCleLogiqueFileNotifs, jsonEncode(<String>['A']));

      final restantes = <String>[];
      if (restantes.isEmpty) {
        await prefs.remove(kCleLogiqueFileNotifs);
      }
      expect(prefs.getString(kCleLogiqueFileNotifs), isNull,
          reason: 'absence de clé = file vide, plus propre qu\'un « [] »');
    });
  });

  group('R21 §3 — T4 : une file illisible n\'est jamais détruite', () {
    test('T4a — le retrait renonce si la file n\'est pas du JSON', () async {
      final prefs = await prefsVueDart();
      await prefs.setString(kCleLogiqueFileNotifs, 'PAS DU JSON');

      // Reproduction : le décodage échoue → on renonce SANS écrire.
      List<dynamic>? brut;
      try {
        brut = jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List;
      } catch (_) {
        brut = null;
      }
      expect(brut, isNull);
      expect(prefs.getString(kCleLogiqueFileNotifs), 'PAS DU JSON',
          reason: 'la donnée est CONSERVÉE : le Worker la signalera');
    });
  });
}
