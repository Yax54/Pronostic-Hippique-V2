// ════════════════════════════════════════════════════════════════════════════
//  DOUBLE DU CANAL NATIF DE LA FILE DE NOTIFICATIONS — utilité de test
//
//  ── POURQUOI CE FICHIER EXISTE ────────────────────────────────────────────
//  Depuis `c5c9bb2`/`aecbfca`, `AlertService._load()` appelle
//  `_migrerFileNotificationsSiBesoin()`, qui traverse la chaîne
//  `_chaineFile` puis `FileNotifsDart.migrer()` — c'est-à-dire un
//  `invokeMethod` sur `com.racepredictor.predict/file_notifs`.
//
//  MESURÉ (sondes A→G, supprimées après mesure) :
//    • `AlertService.instance.recharger()` NE REND JAMAIS la main sous
//      `testWidgets`, alors qu'il rend en 1 s sous `test()`.
//    • Le blocage est reproductible au PREMIER test du fichier, sans aucun
//      autre test exécuté avant : ce n'est PAS une contamination entre zones
//      de tests successifs (contrairement au cas documenté dans
//      `a6_mes_paris_ecran_reel_test.dart`).
//    • Réduction minimale : `await FileNotifsDart.migrer()` seul bloque.
//    • Un `.timeout(Duration(seconds: 3))` posé sur cet appel NE SE DÉCLENCHE
//      PAS : la zone `FakeAsync` de `testWidgets` n'avance aucun `Timer`, donc
//      rien ne peut borner l'attente depuis l'intérieur du test.
//    • Avec un handler de canal installé, l'appel rend immédiatement.
//
//  CAUSE : le canal n'a pas de handler dans l'environnement de test. La
//  réponse du `MethodChannel` est acheminée par le VRAI event loop de la
//  boucle de messages de la plateforme, qui ne tourne pas pendant un
//  `testWidgets` (FakeAsync ne pompe que les microtâches et les timers
//  simulés). La `Future` reste donc suspendue indéfiniment.
//
//  ── CE QUE CE DOUBLE EST, ET CE QU'IL N'EST PAS ───────────────────────────
//  Il reproduit uniquement le CONTRAT du canal, tel qu'il est défini par
//  `lib/services/file_notifs_native.dart` (méthodes et forme des réponses
//  lues par `_appeler`). Il n'exécute AUCUNE règle de la production Kotlin :
//  ni plafond, ni péremption, ni fusion de migration, ni verrou.
//
//  CONSÉQUENCE ASSUMÉE : toute assertion portant sur l'ÉTAT de la file
//  (contenu, plafond, déduplication) reste NON MESURÉE par ces fichiers. Ce
//  double sert à rendre la main aux tests qui, eux, vérifient autre chose
//  (« Mes Paris », profil, restauration, gains PMU). Les règles de la file
//  sont prouvées séparément : `tool/harnais_jvm/` (JVM, 111 assertions) et
//  les tests dédiés `test/audit/r21_t*.dart` (opérations émises).
//
//  ── FIDÉLITÉ ──────────────────────────────────────────────────────────────
//  Forme de réponse attendue par `_appeler` (`file_notifs_native.dart:133-148`) :
//      { 'ok': bool, 'entrees': List, 'motif': String }
//  Toute méthode inconnue rend cette même forme avec `ok: false`, ce qui est
//  exactement le comportement que `_appeler` traite comme « non effectué ».
// ════════════════════════════════════════════════════════════════════════════

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Canal réel utilisé par la production.
const MethodChannel canalFileNotifs =
    MethodChannel('com.racepredictor.predict/file_notifs');

/// Journal des méthodes reçues, pour les tests qui veulent vérifier
/// l'ÉMISSION (et non l'effet, qui appartient au natif).
final List<String> appelsCanalFileNotifs = <String>[];

/// Installe le double et garantit son retrait en fin de test.
///
/// À appeler dans le CORPS de chaque `testWidgets`/`test` concerné, jamais
/// dans un `setUp()` enregistré : un handler posé hors de la zone du test
/// n'est pas visible de la zone `FakeAsync` (même contrainte que celle
/// documentée dans `a6_mes_paris_ecran_reel_test.dart:9-27`).
void installerDoubleCanalFileNotifs(WidgetTester? tester) {
  appelsCanalFileNotifs.clear();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(canalFileNotifs, (MethodCall call) async {
    appelsCanalFileNotifs.add(call.method);
    // Aucune règle métier n'est rejouée ici : on rend le contrat minimal
    // « opération acceptée sur une file vide ». L'état de la file n'est pas
    // ce que ces fichiers mesurent.
    return <String, Object>{
      'ok': true,
      'entrees': <String>[],
      'motif': call.method == 'migrer' ? 'rien a migrer' : '',
    };
  });

  void retirer() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canalFileNotifs, null);
  }

  if (tester != null) {
    addTearDown(retirer);
  } else {
    addTearDown(retirer);
  }
}
