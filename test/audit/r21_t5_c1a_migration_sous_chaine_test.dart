// ════════════════════════════════════════════════════════════════════════════
// R21 tour 5 — §6 / C1a : SÉRIALISATION DE LA FILE — TEST DISCRIMINANT
//
// POURQUOI CE FICHIER EXISTE (historique de méthode)
//
//   Ma première version utilisait `Future.wait` sur des appels concurrents et
//   vérifiait qu'aucune entrée n'était perdue. MESURE : elle passait AUSSI
//   BIEN avec que SANS `_chaineFile`. Raison exacte : dans l'environnement
//   simulé, `SharedPreferences.setString` met le cache à jour de façon
//   SYNCHRONE, donc une réécriture tardive réinclut les ajouts intermédiaires
//   et la perte ne se produit jamais. Ce test-là ne prouvait rien, et je ne le
//   présente donc pas comme une preuve.
//
//   Ce fichier mesure la PROPRIÉTÉ RÉELLE que la chaîne doit garantir :
//   les sections critiques (lecture → écriture de la file) ne se CHEVAUCHENT
//   jamais. On l'observe avec une sonde de test qui suspend l'opération à
//   l'intérieur de sa section critique et compte combien d'opérations y sont
//   simultanément présentes.
//
//   TÉMOIN NÉGATIF : la même mesure est faite sur un chemin SANS chaîne
//   (`enfilerHorsChainePourMesure`). Il DOIT détecter un chevauchement, sinon
//   la mesure ne prouverait rien non plus.
//
// CE QUE CE TEST NE PROUVE PAS : l'atomicité face au Worker Kotlin (résidu C1b).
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

List<String> _lire(SharedPreferences p) {
  final String? brut = p.getString(kCleLogiqueFileNotifs);
  if (brut == null) return <String>[];
  return (jsonDecode(brut) as List)
      .cast<dynamic>()
      .map((e) => e.toString())
      .toList();
}

Set<int> _ids(List<String> entrees) => entrees
    .map((e) => EntreeNotifV2.decoder(e))
    .whereType<EntreeNotifV2>()
    .map((e) => e.id)
    .toSet();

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

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.racepredictor.predict/notifications'),
      (MethodCall call) async => null,
    );
  });

  tearDown(() {
    AlertService.instance.installerSondeSuspensionPourTest(null);
  });

  test('T0 — TÉMOIN NÉGATIF : sans la chaîne, les sections critiques SE '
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
            'sont simultanément entre la lecture et l\'écriture de la file. '
            'Si ce témoin ne détecte aucun chevauchement, l\'environnement ne '
            'produit pas la course et les tests suivants ne démontreraient '
            'rien. Mesure attendue : > 1.');
    // La perte d'entrée est mentionnée pour information, pas comme critère :
    // elle dépend du cache synchrone de l'implémentation simulée.
    // ignore: avoid_print
    print('TÉMOIN: chevauchement max=${c.max()} '
        'entrées conservées=${_lire(prefs).length}/5');
  });

  test('T1 — AVEC la chaîne, les sections critiques ne se chevauchent JAMAIS',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final c = _compteur();
    AlertService.instance.installerSondeSuspensionPourTest(c.sonde);

    await Future.wait<String?>(<Future<String?>>[
      for (int i = 10; i < 15; i++)
        AlertService.instance.enfilerNotifPourTest(_entree(i)),
    ]);

    expect(c.max(), 1,
        reason: 'SÉCURITÉ C1a : `_chaineFile` garantit qu\'UNE SEULE écriture '
            'de file est dans sa section critique à un instant donné. Un '
            'chevauchement > 1 signifierait que la chaîne ne sérialise pas.');
    expect(_ids(_lire(prefs)), <int>{10, 11, 12, 13, 14},
        reason: 'Et les cinq entrées sont bien toutes présentes.');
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

    expect(_ids(_lire(prefs)), containsAll(<int>[1, 2]),
        reason: 'La migration RÉÉCRIT la totalité de la liste fusionnée : '
            'hors chaîne, elle écraserait l\'entrée ajoutée pendant sa '
            'lecture.');
    expect(prefs.getString('flutter.hippique_pending_notifs'), isNull,
        reason: 'L\'ancienne clé n\'est supprimée qu\'APRÈS vérification.');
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

    expect(_ids(_lire(prefs)), containsAll(<int>[1, 2]),
        reason: 'La garantie doit être SYMÉTRIQUE.');
  });

  test('T4 — deux migrations concurrentes ne dupliquent rien', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'flutter.hippique_pending_notifs': jsonEncode(<String>[_entree(1)]),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    final Future<bool> m1 = AlertService.instance.migrerFilePourTest(prefs);
    final Future<bool> m2 = AlertService.instance.migrerFilePourTest(prefs);
    await Future.wait<bool>(<Future<bool>>[m1, m2]);

    expect(_lire(prefs).length, 1,
        reason: 'La déduplication par id+timestamp reste active.');
  });
}
