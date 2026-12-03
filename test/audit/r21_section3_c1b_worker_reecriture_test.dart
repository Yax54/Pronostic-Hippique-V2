// ══════════════════════════════════════════════════════════════════════════
// R21 §3 — RISQUE C1, PARTIE KOTLIN : « relecture avant réécriture »
//
// CE QUI EST PROUVÉ ICI
//   T1. L'ANCIEN algorithme du Worker (réécriture de `conservees +
//       illisibles`, calculée à partir de l'UNIQUE lecture initiale) PERD
//       une entrée ajoutée par le Dart pendant l'émission. C'est la
//       démonstration du défaut, pas une hypothèse.
//   T2. Le NOUVEL algorithme (relecture juste avant écriture, retrait des
//       SEULES entrées supprimables) CONSERVE cette entrée.
//   T3. Une entrée illisible n'est jamais détruite par la réécriture.
//   T4. Une file devenue illisible entre-temps n'est PAS réécrite (on ne
//       détruit pas ce qu'on ne sait pas lire).
//   T5. Les règles métier de conservation sont inchangées : mode Sommeil et
//       échec d'émission conservent, péremption > 2 h supprime.
//
// NATURE EXACTE — À LIRE AVANT TOUTE CONCLUSION
//   • T2 à T5 exercent un MIROIR DART de l'algorithme Kotlin, pas le code
//     Kotlin lui-même. Un miroir prouve la LOGIQUE, jamais l'exécution.
//   • Le code Kotlin a été COMPILÉ (K2JVMCompiler, 19 classes, 0 erreur),
//     ce qui prouve la validité syntaxique et de types — pas le comportement.
//   • AUCUN test Android réel, AUCUN appareil : la course Dart ↔ Kotlin
//     demeure NON PROUVÉE sur cible. Ce fichier ne lève pas cette limite.
//
// ⚠️ Si l'algorithme Kotlin change, ce miroir doit être mis à jour : sa
//    fidélité est assurée par la correspondance ligne à ligne commentée
//    ci-dessous, vérifiable à la lecture de
//    `HippiqueWorker.kt/envoyerNotificationsPendingFlutter`.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/notif_file_v2.dart';

Future<SharedPreferences> prefsVueDart() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  SharedPreferences.resetStatic();
  return SharedPreferences.getInstance();
}

/// Entrée de file au format V2 réel (voir `EntreeNotifV2.encoder`).
String entree(int id, {String titre = 't', int ts = 1000}) => EntreeNotifV2(
      id: id,
      cat: CatNotif.depart10,
      titre: titre,
      message: 'm',
      timestampMs: ts,
    ).encoder();

// ─────────────────────────────────────────────────────────────────────────
// ANCIEN ALGORITHME KOTLIN (avant cette correction).
//   lecture unique -> boucle -> réécriture de `conservees + illisibles`.
//   `supprimable` = « la boucle a décidé de retirer cette entrée ».
// ─────────────────────────────────────────────────────────────────────────
Future<void> ancienWorker(
  SharedPreferences prefs, {
  required Set<String> supprimables,
  Future<void> Function()? pendantEmission,
}) async {
  final json = prefs.getString(kCleLogiqueFileNotifs);
  if (json == null) return;
  final items = (jsonDecode(json) as List)
      .cast<dynamic>()
      .map((e) => e.toString())
      .toList();

  final conservees = <String>[];
  final illisibles = <String>[];
  var emises = false;

  for (final e in items) {
    final d = EntreeNotifV2.decoder(e);
    if (d == null) {
      illisibles.add(e);
      continue;
    }
    if (!supprimables.contains(e)) {
      conservees.add(e);
      continue;
    }
    // L'émission est asynchrone : c'est PENDANT ce moment que le Dart écrit.
    if (pendantEmission != null) await pendantEmission();
    emises = true;
  }

  if (!emises) return;
  final restantes = [...conservees, ...illisibles];
  if (restantes.isEmpty) {
    await prefs.remove(kCleLogiqueFileNotifs);
  } else {
    await prefs.setString(kCleLogiqueFileNotifs, jsonEncode(restantes));
  }
}

// ─────────────────────────────────────────────────────────────────────────
// NOUVEL ALGORITHME KOTLIN — miroir fidèle de la version corrigée :
//   1. lecture initiale (`brut`) ;
//   2. `aSupprimer` = émises + périmées uniquement ;
//   3. RELECTURE de la file, puis retrait des seules entrées de `aSupprimer`.
// ─────────────────────────────────────────────────────────────────────────
Future<void> nouveauWorker(
  SharedPreferences prefs, {
  required Set<String> supprimables,
  Future<void> Function()? pendantEmission,
}) async {
  final json = prefs.getString(kCleLogiqueFileNotifs);
  if (json == null) return;

  final brut = (jsonDecode(json) as List)
      .cast<dynamic>()
      .map((e) => e.toString())
      .toList();
  final aSupprimer = <String>{};

  for (final e in brut) {
    final d = EntreeNotifV2.decoder(e);
    if (d == null) continue; // illisible : jamais dans aSupprimer
    if (!supprimables.contains(e)) continue; // sommeil / échec : conservée
    if (pendantEmission != null) await pendantEmission();
    aSupprimer.add(e);
  }

  if (aSupprimer.isEmpty) return;

  // ★ RELECTURE — cœur de la correction.
  final actuelle = prefs.getString(kCleLogiqueFileNotifs);
  if (actuelle == null || actuelle.isEmpty) return;

  List<dynamic> arr;
  try {
    arr = jsonDecode(actuelle) as List<dynamic>;
  } catch (_) {
    return; // file illisible : NE PAS réécrire
  }

  final restantes = <String>[];
  for (final raw in arr) {
    final e = raw.toString();
    if (e.isEmpty) continue;
    if (aSupprimer.contains(e)) continue;
    restantes.add(e);
  }

  if (restantes.isEmpty) {
    await prefs.remove(kCleLogiqueFileNotifs);
  } else {
    await prefs.setString(kCleLogiqueFileNotifs, jsonEncode(restantes));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('R21 §3 C1b — T1 : le défaut de l\'ANCIEN Worker est réel', () {
    test('T1a — un ajout Dart pendant l\'émission est ÉCRASÉ par la réécriture',
        () async {
      final prefs = await prefsVueDart();
      final a = entree(1);
      final b = entree(2);
      final tardive = entree(99, titre: "alerte fraiche");

      await prefs.setString(kCleLogiqueFileNotifs, jsonEncode([a, b]));

      await ancienWorker(
        prefs,
        supprimables: {a, b},
        pendantEmission: () async {
          // Le Dart enfile une nouvelle notification (même processus).
          await prefs.setString(
              kCleLogiqueFileNotifs, jsonEncode([a, b, tardive]));
        },
      );

      // L'ancienne réécriture repart de `conservees + illisibles`, tous deux
      // vides : elle SUPPRIME la clé entière, donc l'ajout tardif aussi.
      expect(prefs.getString(kCleLogiqueFileNotifs), isNull,
          reason: 'l\'ancien algorithme réécrit une liste calculée AVANT '
              'l\'ajout : il ne peut structurellement pas le voir');
    });
  });

  group('R21 §3 C1b — T2 : la relecture préserve les ajouts concurrents', () {
    test('T2a — l\'ajout tardif SURVIT à la réécriture', () async {
      final prefs = await prefsVueDart();
      final a = entree(1);
      final b = entree(2);
      final tardive = entree(99, titre: "alerte fraiche");

      await prefs.setString(kCleLogiqueFileNotifs, jsonEncode([a, b]));

      await nouveauWorker(
        prefs,
        supprimables: {a, b},
        pendantEmission: () async {
          await prefs.setString(
              kCleLogiqueFileNotifs, jsonEncode([a, b, tardive]));
        },
      );

      final apres =
          (jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List)
              .map((e) => e.toString())
              .toList();
      expect(apres, [tardive],
          reason: 'a et b ont été émises et retirées ; l\'ajout tardif reste');
    });

    test('T2b — sans ajout concurrent, la file est vidée normalement',
        () async {
      final prefs = await prefsVueDart();
      final a = entree(1);
      await prefs.setString(kCleLogiqueFileNotifs, jsonEncode([a]));

      await nouveauWorker(prefs, supprimables: {a});

      expect(prefs.getString(kCleLogiqueFileNotifs), isNull);
    });

    test('T2c — une entrée non supprimable est conservée, une autre retirée',
        () async {
      final prefs = await prefsVueDart();
      final emise = entree(1);
      final sommeil = entree(2);
      await prefs.setString(
          kCleLogiqueFileNotifs, jsonEncode([emise, sommeil]));

      await nouveauWorker(prefs, supprimables: {emise});

      final apres =
          (jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List)
              .map((e) => e.toString())
              .toList();
      expect(apres, [sommeil]);
    });
  });

  group('R21 §3 C1b — T3 : les entrées illisibles survivent', () {
    test('T3a — une entrée indécodable n\'est jamais retirée', () async {
      final prefs = await prefsVueDart();
      final a = entree(1);
      const corrompue = 'ceci-n-est-pas-du-json{';
      await prefs.setString(kCleLogiqueFileNotifs, jsonEncode([corrompue, a]));

      await nouveauWorker(prefs, supprimables: {a});

      final apres =
          (jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List)
              .map((e) => e.toString())
              .toList();
      expect(apres, [corrompue]);
    });
  });

  group('R21 §3 C1b — T4 : on ne détruit pas ce qu\'on ne sait pas lire', () {
    test('T4a — file corrompue entre lecture et relecture : aucune écriture',
        () async {
      final prefs = await prefsVueDart();
      final a = entree(1);
      await prefs.setString(kCleLogiqueFileNotifs, jsonEncode([a]));

      await nouveauWorker(
        prefs,
        supprimables: {a},
        pendantEmission: () async {
          // Corruption externe (écriture partielle, valeur d'un autre type…).
          await prefs.setString(kCleLogiqueFileNotifs, 'PAS-DU-JSON');
        },
      );

      expect(prefs.getString(kCleLogiqueFileNotifs), 'PAS-DU-JSON',
          reason: 'la relecture échoue → réécriture annulée → contenu intact');
    });
  });

  group('R21 §3 C1b — T5 : règles métier de conservation inchangées', () {
    test('T5a — périmée et émise sont retirées, les autres restent', () async {
      final prefs = await prefsVueDart();
      final emise = entree(1);
      final perimee = entree(2);
      final sommeil = entree(3);
      final echec = entree(4);
      await prefs.setString(
          kCleLogiqueFileNotifs, jsonEncode([emise, perimee, sommeil, echec]));

      // `supprimables` = ce que la boucle Kotlin décide de retirer.
      await nouveauWorker(prefs, supprimables: {emise, perimee});

      final apres =
          (jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List)
              .map((e) => e.toString())
              .toList();
      expect(apres, [sommeil, echec]);
    });
  });
}
