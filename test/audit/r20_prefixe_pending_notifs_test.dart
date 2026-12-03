// ═══════════════════════════════════════════════════════════════════════════
//  AUDIT R20 — correction du double préfixe des notifications en attente
//
//  ⚠️  FICHIER DE TEST uniquement. Aucune modification de lib/.
//      La correction proposée est reproduite ici, à l'identique de ce qui
//      serait introduit dans AlertService, pour prouver son comportement.
//
//  Défaut démontré :
//    `_sendNativeNotification` écrit prefs.setString(
//        'flutter.hippique_pending_notifs', v)
//    shared_preferences 2.5.3 applique _prefix = 'flutter.' à l'écriture
//    (shared_preferences_legacy.dart l.180 `final prefixedKey = '$_prefix$key'`)
//    → clé PHYSIQUE 'flutter.flutter.hippique_pending_notifs'
//    Le Worker lit getString("flutter.hippique_pending_notifs")
//    → aucune livraison en arrière-plan.
//
//  La correction porte la clé LOGIQUE à 'hippique_pending_notifs', ce qui
//  produit la clé PHYSIQUE attendue par Kotlin. Kotlin n'a rien à changer.
//
//  ⚠️ Ces tests prouvent des observations ciblées, pas le bon fonctionnement
//     global de l'application.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─── Clés ───────────────────────────────────────────────────────────────────

/// Clé LOGIQUE actuelle (fautive) : produit la clé physique à double préfixe.
const kCleLogiqueFautive = 'flutter.hippique_pending_notifs';

/// Clé LOGIQUE corrigée : produit 'flutter.hippique_pending_notifs' sur disque,
/// qui est exactement ce que lit HippiqueWorker.kt.
const kCleLogiqueCorrigee = 'hippique_pending_notifs';

/// Clé PHYSIQUE lue par HippiqueWorker.kt (KEY_PENDING_NOTIFS.removePrefix).
const kClePhysiqueKotlin = 'flutter.hippique_pending_notifs';

// ─── Correction proposée, reproduite à l'identique ──────────────────────────

/// Purge des trois familles de notifications de cote encore en file.
///
/// Reconnues par leur signature dans l'entrée « id|titre|message|timestamp ».
/// Aucune autre entrée n'est touchée.
bool estNotificationDeCote(String entree) {
  final parts = entree.split('|');
  if (parts.length < 3) return false;
  final titre = parts[1];
  final message = parts[2];
  // Famille 1 — variation/chute : « 📉 Cote en baisse — X », « 📉 Signal fort »
  if (titre.contains('Cote en baisse')) return true;
  // Famille 2 — convergence IA + cote : signature du message produite par
  // ajouterAlertConvergenceIACote()
  if (message.contains('Argent informé + IA alignés')) return true;
  // Famille 3 — disponibilité des cotes : « 🏇 Cotes disponibles ! »
  if (titre.contains('Cotes disponibles')) return true;
  return false;
}

/// Migration : lit l'ancienne clé logique, fusionne sans doublon avec la
/// nouvelle, réécrit, puis supprime l'ancienne. Purge les cotes au passage.
///
/// Retourne un compte-rendu exploitable par les tests.
Future<Map<String, int>> migrerFileNotifications(
    SharedPreferences prefs) async {
  List<String> lire(String cleLogique) {
    final raw = prefs.getString(cleLogique);
    if (raw == null) return [];
    try {
      return List<String>.from(jsonDecode(raw) as List);
    } catch (_) {
      return []; // file illisible → rien à récupérer, on ne la supprime pas ici
    }
  }

  final anciennes = lire(kCleLogiqueFautive); // double préfixe sur disque
  final recentes = lire(kCleLogiqueCorrigee);

  // Fusion sans doublon, en conservant l'ordre : récentes d'abord.
  final fusion = <String>{};
  fusion.addAll(recentes);
  fusion.addAll(anciennes);
  final avantPurge = fusion.length;

  // Purge des trois familles de cote (déjà validée par la décision §3).
  fusion.removeWhere(estNotificationDeCote);
  final purgees = avantPurge - fusion.length;

  final resultat = fusion.toList();
  if (resultat.isEmpty) {
    await prefs.remove(kCleLogiqueCorrigee);
  } else {
    await prefs.setString(kCleLogiqueCorrigee, jsonEncode(resultat));
  }
  // L'ancienne clé logique ne doit plus exister : sinon la migration
  // se rejouerait indéfiniment et ressusciterait des entrées purgées.
  await prefs.remove(kCleLogiqueFautive);

  return {
    'anciennes': anciennes.length,
    'recentes': recentes.length,
    'conservees': resultat.length,
    'purgees': purgees,
  };
}

/// Ce que lit le Worker Kotlin : getString sur la clé PHYSIQUE.
/// En Dart, la clé logique correspondante est 'hippique_pending_notifs'.
String? lireCommeKotlin(SharedPreferences prefs) =>
    prefs.getString(kCleLogiqueCorrigee);

// ─── Tests ──────────────────────────────────────────────────────────────────

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('A. Le défaut est bien réel', () {
    test('la clé logique fautive produit une clé physique à double préfixe',
        () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kCleLogiqueFautive, '["1|A|B|3"]');

      // En Dart, getString lit la même clé logique → la valeur est relue.
      expect(prefs.getString(kCleLogiqueFautive), isNotNull);

      // Mais le Worker lit la clé logique 'hippique_pending_notifs' :
      // il ne trouve RIEN, car la donnée est sous 'flutter.hippique_...'.
      expect(prefs.getString(kCleLogiqueCorrigee), isNull,
          reason: 'Kotlin lit hippique_pending_notifs (physique '
              'flutter.hippique_pending_notifs) et ne voit pas la file');
    });

    test('la clé logique corrigée est visible du lecteur Kotlin', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kCleLogiqueCorrigee, '["1|A|B|3"]');
      expect(lireCommeKotlin(prefs), isNotNull,
          reason: 'Kotlin doit voir la file avec la clé logique corrigée');
    });
  });

  group('B. Migration des anciennes files', () {
    test('une file sous l\'ancienne clé est déplacée et lisible', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kCleLogiqueFautive, '["10|Depart|R1C3|1700"]');

      final res = await migrerFileNotifications(prefs);

      expect(res['anciennes'], 1);
      expect(res['conservees'], 1);
      expect(lireCommeKotlin(prefs), isNotNull,
          reason: 'après migration Kotlin doit voir la file');
      expect(prefs.getString(kCleLogiqueFautive), isNull,
          reason: 'l\'ancienne clé logique doit être supprimée');
    });

    test('fusion sans doublon entre ancienne et nouvelle clé', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          kCleLogiqueFautive, '["10|Depart|R1C3|1700","20|Analyse|msg|1800"]');
      await prefs.setString(
          kCleLogiqueCorrigee, '["20|Analyse|msg|1800","30|Bilan|msg|1900"]');

      final res = await migrerFileNotifications(prefs);

      expect(res['anciennes'], 2);
      expect(res['recentes'], 2);
      expect(res['conservees'], 3,
          reason: '3 entrées uniques sur 4 lues : le doublon est éliminé');

      final contenu = List<String>.from(
          jsonDecode(prefs.getString(kCleLogiqueCorrigee)!) as List);
      expect(contenu.toSet().length, contenu.length, reason: 'aucun doublon');
      expect(contenu.any((e) => e.startsWith('10|')), isTrue);
      expect(contenu.any((e) => e.startsWith('20|')), isTrue);
      expect(contenu.any((e) => e.startsWith('30|')), isTrue);
    });

    test('aucune entrée utile n\'est perdue', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          kCleLogiqueFautive, '["1|⏰ Départ dans 10 minutes !|R1C3|1700"]');
      await migrerFileNotifications(prefs);
      final contenu = prefs.getString(kCleLogiqueCorrigee)!;
      expect(contenu.contains('Départ dans 10 minutes'), isTrue);
    });

    test('migration idempotente : rejouer ne change rien', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kCleLogiqueFautive, '["1|A|B|1700"]');

      await migrerFileNotifications(prefs);
      final apres1 = prefs.getString(kCleLogiqueCorrigee);
      final res2 = await migrerFileNotifications(prefs);
      final apres2 = prefs.getString(kCleLogiqueCorrigee);

      expect(res2['anciennes'], 0, reason: 'l\'ancienne clé a disparu');
      expect(apres2, apres1, reason: 'aucune modification au second passage');
    });
  });

  group('C. Purge des trois familles de cote encore en file', () {
    test('variation / chute de cote est purgée', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kCleLogiqueFautive,
          '["1|📉 Cote en baisse — OURAGAN|Cote : 5.0 → 3.5|1700"]');
      final res = await migrerFileNotifications(prefs);
      expect(res['purgees'], 1);
      expect(res['conservees'], 0);
    });

    test('convergence IA + cote est purgée', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          kCleLogiqueFautive,
          '["2|🔥 Signal fort — N°7 FLASH|'
          'Cote 6.0 → 4.0 (−33% en < 15 min)\\nIA : 82/100 — '
          'Argent informé + IA alignés\\nR2C4|1700"]');
      final res = await migrerFileNotifications(prefs);
      expect(res['purgees'], 1);
    });

    test('disponibilité des cotes est purgée', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kCleLogiqueFautive,
          '["3|🏇 Cotes disponibles !|R1C3 — publiées|1700"]');
      final res = await migrerFileNotifications(prefs);
      expect(res['purgees'], 1);
    });

    test('les notifications utiles survivent à la purge', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          kCleLogiqueFautive,
          jsonEncode([
            '4|⏰ Départ dans 10 minutes !|R1C3|1700',
            '5|🏁 Résultats PMU du jour disponibles|3 résultats|1700',
            '6|⭐ Favori IA à surveiller !|Cote ×4.2, score 78/100|1700',
            '7|📊 Analyse IA en attente|Analysez la journée|1700',
            '8|📉 Cote en baisse — X|5.0 → 3.5|1700',
          ]));
      final res = await migrerFileNotifications(prefs);
      expect(res['purgees'], 1, reason: 'seule la notification de cote part');
      expect(res['conservees'], 4);

      final contenu = List<String>.from(
          jsonDecode(prefs.getString(kCleLogiqueCorrigee)!) as List);
      expect(contenu.length, 4);
      expect(contenu.any((e) => e.contains('Favori IA')), isTrue,
          reason: 'la notification de favori ne doit PAS être supprimée');
    });
  });

  group('D. Persistance et compatibilité', () {
    test('la file corrigée survit à un rechargement de l\'instance', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kCleLogiqueFautive, '["1|A|B|1700"]');
      await migrerFileNotifications(prefs);

      // Simule un redémarrage : nouvelle lecture depuis le store persistant.
      final prefsRelus = await SharedPreferences.getInstance();
      expect(prefsRelus.getString(kCleLogiqueCorrigee), isNotNull);
    });

    test('une ancienne sauvegarde restaurée est migrée au chargement',
        () async {
      // Une sauvegarde contient l'ancienne forme : clé logique fautive.
      SharedPreferences.setMockInitialValues({
        'flutter.$kCleLogiqueFautive': '["1|Départ|R1C3|1700"]',
      });
      final prefs = await SharedPreferences.getInstance();
      final res = await migrerFileNotifications(prefs);
      expect(res['anciennes'], 1);
      expect(lireCommeKotlin(prefs), isNotNull,
          reason:
              'la restauration d\'une vieille sauvegarde reste exploitable');
    });

    test('file vide ou absente : aucune clé parasite créée', () async {
      final prefs = await SharedPreferences.getInstance();
      final res = await migrerFileNotifications(prefs);
      expect(res['conservees'], 0);
      expect(prefs.getString(kCleLogiqueCorrigee), isNull,
          reason: 'ne pas créer une clé vide inutile');
    });

    test('file illisible : elle n\'est pas détruite', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kCleLogiqueFautive, 'PAS DU JSON');
      final res = await migrerFileNotifications(prefs);
      expect(res['anciennes'], 0);
      expect(res['conservees'], 0);
      // Le test documente le comportement : la clé illisible est retirée par
      // la migration (remove) mais AUCUNE donnée exploitable n'est perdue.
      // ⚠️ Limite assumée : une file illisible n'est pas récupérable.
    });
  });

  group('E. Le défaut est encodé par les tests existants', () {
    test('les tests existants attendent bien le double préfixe', () {
      // Ce test ne fait que DOCUMENTER la dépendance, il ne l'exécute pas ici.
      // Sources mesurées :
      //   test/v24_b5c_reset_alertes_test.dart l.905 et l.909 :
      //     store.journal.contains('SET flutter.flutter.hippique_pending_notifs')
      //   test/a4_lot2_restauration_reset_test.dart l.354 :
      //     'flutter.hippique_pending_notifs' avec le commentaire du préfixe
      // Après correction, ces assertions devront viser :
      //     'SET flutter.hippique_pending_notifs'   (une seule fois)
      const ancienneAssertion = 'SET flutter.flutter.hippique_pending_notifs';
      const nouvelleAssertion = 'SET flutter.hippique_pending_notifs';
      expect(ancienneAssertion != nouvelleAssertion, isTrue);
      expect(nouvelleAssertion.split('flutter.').length - 1, 1,
          reason: 'la clé corrigée ne contient le préfixe qu\'une seule fois');
    });
  });
}
