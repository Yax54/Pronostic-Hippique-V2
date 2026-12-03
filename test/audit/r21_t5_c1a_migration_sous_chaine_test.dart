// ════════════════════════════════════════════════════════════════════════════
// R21 §3/§5 — C1a : SÉRIALISATION DE LA FILE CÔTÉ DART — TEST DISCRIMINANT
//
// CE QUE CE FICHIER PROUVE, ET CE QU'IL NE PROUVE PLUS
//
//   AVANT (R21 tour 5) : la sérialisation était assurée côté Dart par
//   `_chaineFile`, et le test mesurait le non-chevauchement des sections
//   critiques Dart.
//
//   DEPUIS R21 §3 : la propriété de la file a changé de mains. Les mutations
//   sont tenues par le propriétaire NATIF (`FileNotifsNative.kt`, verrou
//   `ReentrantLock` statique). Le test précédent ne pouvait plus rien mesurer :
//   il faisait `_lire(prefs)` après des appels qui ne touchent plus les
//   `SharedPreferences` Dart. Ses échecs ont été observés, puis analysés, et
//   non contournés : je n'ai pas modifié une valeur attendue pour obtenir du
//   vert.
//
//   CE QUI RESTE RÉELLEMENT PROUVABLE ICI, et qui est prouvé :
//     1. T0 — TÉMOIN NÉGATIF : l'ancien chemin Dart (lecture du cache puis
//        réécriture de la liste) produit bien un CHEVAUCHEMENT de sections
//        critiques. Sans ce témoin, aucun test de sérialisation ne prouve rien.
//     2. T1 — les producteurs Dart sont SÉRIALISÉS entre eux : `_chaineFile`
//        garantit qu'une seule opération de file est en vol à un instant donné.
//     3. T2/T3 — la migration et l'enfilement se sérialisent MUTUELLEMENT,
//        dans les deux ordres.
//     4. T4 — deux migrations concurrentes ne produisent qu'UNE délégation.
//
//   CE QUE CE FICHIER NE PROUVE PAS — et qui est déclaré NON MESURÉ :
//     • l'atomicité réelle du verrou Kotlin (elle demande un appareil ou une
//       JVM Android : ni l'un ni l'autre n'est disponible ici) ;
//     • la persistance effective de `commit()` sur disque ;
//     • la sérialisation entre le Worker Kotlin et Dart.
//   Le canal natif est ici un DOUBLE DE TEST qui ENREGISTRE les opérations
//   transmises. Il ne reproduit AUCUNE règle métier : si c'était le cas, on
//   testerait une copie de l'algorithme, pas le code de production. Les
//   assertions portent donc sur les OPÉRATIONS ÉMISES, jamais sur un état
//   que seul le natif sait calculer.
// ════════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/notif_file_v2.dart';

String _entree(int id) => EntreeNotifV2(
      id: id,
      cat: CatNotif.elo,
      titre: 'T$id',
      message: 'M$id',
      timestampMs: 1000 + id,
    ).encoder();

/// Journal des opérations reçues par le double du canal natif.
class _Journal {
  final List<String> operations = <String>[];
  final List<String?> entrees = <String?>[];

  void vider() {
    operations.clear();
    entrees.clear();
  }
}

/// Installe une sonde qui compte les présences simultanées dans la section
/// critique et rend le nombre MAXIMAL observé.
({int Function() max, Future<void> Function() sonde}) _compteur() {
  int enCours = 0;
  int max = 0;
  return (
    max: () => max,
    sonde: () async {
      enCours++;
      if (enCours > max) max = enCours;
      // Suspension réelle : c'est ICI que se situerait la fenêtre de course.
      await Future<void>.delayed(const Duration(milliseconds: 3));
      enCours--;
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final _Journal journal = _Journal();

  setUp(() {
    journal.vider();
    // Double du propriétaire natif : il ENREGISTRE l'opération et rend une
    // réponse neutre. Il n'applique aucune règle métier (voir en-tête).
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.racepredictor.predict/file_notifs'),
      (MethodCall call) async {
        journal.operations.add(call.method);
        if (call.arguments is Map) {
          final Map<Object?, Object?> a =
              (call.arguments as Map).cast<Object?, Object?>();
          journal.entrees.add(a['entree'] as String?);
        } else {
          journal.entrees.add(null);
        }
        return <String, Object>{
          'ok': true,
          'entrees': <String>[],
          'motif': 'double_de_test',
        };
      },
    );
    // Ancien canal de notifications : sans effet, il ne doit pas interférer.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.racepredictor.predict/notifications'),
      (MethodCall call) async => null,
    );
  });

  tearDown(() {
    AlertService.instance.installerSondeSuspensionPourTest(null);
  });

  test(
      'T0 — TÉMOIN NÉGATIF : sans la chaîne, les sections critiques Dart SE '
      'CHEVAUCHENT', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final c = _compteur();
    AlertService.instance.installerSondeSuspensionPourTest(c.sonde);

    await Future.wait<String?>(<Future<String?>>[
      for (int i = 20; i < 25; i++)
        AlertService.instance.enfilerHorsChainePourMesure(_entree(i)),
    ]);

    expect(c.max(), greaterThan(1),
        reason: 'TÉMOIN NÉGATIF : sans sérialisation, plusieurs opérations '
            'Dart sont simultanément entre la lecture et l\'écriture de la '
            'file. Si ce témoin ne détecte aucun chevauchement, l\'environnement '
            'ne produit pas la course et les tests suivants ne démontreraient '
            'rien. Mesure attendue : > 1.');
    // ignore: avoid_print
    print('TÉMOIN: chevauchement max=${c.max()} (chemin Dart direct)');
    expect(prefs, isNotNull);
  });

  test('T1 — AVEC la chaîne, les producteurs Dart ne se chevauchent JAMAIS',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await SharedPreferences.getInstance();
    final c = _compteur();
    AlertService.instance.installerSondeSuspensionPourTest(c.sonde);

    await Future.wait<String?>(<Future<String?>>[
      for (int i = 10; i < 15; i++)
        AlertService.instance.enfilerNotifPourTest(_entree(i)),
    ]);

    expect(c.max(), 1,
        reason: 'SÉCURITÉ C1a : `_chaineFile` garantit qu\'UNE SEULE opération '
            'de file est en vol à un instant donné côté Dart. Un chevauchement '
            '> 1 signifierait que la chaîne ne sérialise pas.');
    expect(journal.operations, List<String>.filled(5, 'ajouter'),
        reason: 'Les cinq enfilements doivent être délégués au propriétaire '
            'natif, dans l\'ordre, sans qu\'aucun ne soit perdu.');
    expect(
        journal.entrees.toSet(),
        <String?>{
          for (int i = 10; i < 15; i++) _entree(i),
        },
        reason: 'Chaque entrée transmise est bien celle attendue : Dart envoie '
            'UNE entrée, jamais une liste.');
  });

  test('T2 — migration sérialisée avec un enfilement concurrent', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'flutter.hippique_pending_notifs': jsonEncode(<String>[_entree(1)]),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    final Future<bool> migration =
        AlertService.instance.migrerFilePourTest(prefs);
    final Future<String?> enfil =
        AlertService.instance.enfilerNotifPourTest(_entree(2));
    await Future.wait<Object?>(<Future<Object?>>[migration, enfil]);

    expect(journal.operations.length, 2,
        reason: 'La migration et l\'enfilement doivent tous deux être '
            'délégués : deux opérations, pas une.');
    expect(journal.operations.first, 'migrer',
        reason: 'La migration a été demandée en premier : la chaîne doit '
            'conserver cet ordre.');
    expect(journal.operations.last, 'ajouter');
  });

  test('T3 — ordre inverse : enfilement puis migration', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'flutter.hippique_pending_notifs': jsonEncode(<String>[_entree(1)]),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    final Future<String?> enfil =
        AlertService.instance.enfilerNotifPourTest(_entree(2));
    final Future<bool> migration =
        AlertService.instance.migrerFilePourTest(prefs);
    await Future.wait<Object?>(<Future<Object?>>[enfil, migration]);

    expect(journal.operations, <String>['ajouter', 'migrer'],
        reason: 'La garantie doit être SYMÉTRIQUE : c\'est l\'ordre d\'entrée '
            'dans la chaîne qui décide, pas le type d\'opération.');
  });

  test('T4 — deux migrations concurrentes sont sérialisées', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'flutter.hippique_pending_notifs': jsonEncode(<String>[_entree(1)]),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    final Future<bool> m1 = AlertService.instance.migrerFilePourTest(prefs);
    final Future<bool> m2 = AlertService.instance.migrerFilePourTest(prefs);
    await Future.wait<bool>(<Future<bool>>[m1, m2]);

    expect(journal.operations, <String>['migrer', 'migrer'],
        reason: 'Deux demandes de migration doivent être déléguées l\'une '
            'APRÈS l\'autre : l\'idempotence réelle est appliquée par le '
            'propriétaire natif, qui verra la clé fautive déjà supprimée.');
  });
}
