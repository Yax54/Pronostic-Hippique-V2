// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 4 — A31 : DÉSACTIVATION D'UN RÉGLAGE **APRÈS** MISE EN FILE
//
//  TÉMOIN COMPORTEMENTAL DART — point 3 de la consigne
// ═══════════════════════════════════════════════════════════════════════════
//
//  CE QUI EST DÉMONTRÉ ICI
//    La file persistée garde ses entrées ; l'utilisateur coupe ensuite un
//    réglage par `AlertService.updateConfig`. Il faut prouver que :
//      D1  l'entrée déjà en file n'est PAS retirée par le changement de réglage
//          (aucune annulation rétroactive de ce qui a été mis en file) ;
//      D2  elle conserve intégralement son `src` (la provenance) et son
//          identité (`id`, `ts`) — le changement de config ne la réécrit pas ;
//      D3  le réglage coupé est bien persisté, donc relu par le Worker natif
//          par `AlertConfigNative.lire` — c'est LUI qui prononcera le refus ;
//      D4  couper un réglage n'en coupe AUCUN AUTRE (le voisin reste à sa
//          valeur) ;
//      D5  un réglage coupé puis remis laisse l'entrée intacte : rien n'est
//          perdu, la reprise est possible sans nouvelle règle de rattrapage ;
//      D6  aucune autre entrée de la file n'est touchée par le changement.
//
//  ⚠️ CE QUI N'EST PAS DÉMONTRÉ ICI, ET OÙ C'EST DÉMONTRÉ
//    Le REFUS d'émission lui-même (conservees++, l'entrée gardée, jamais
//    emises++) est du ressort de `HippiqueWorker.envoyerNotificationsPending
//    Flutter` — c'est Kotlin, vérifié structurellement par
//    `bloc3_lot4_a31_producteurs_natifs_test.dart` (N4–N10) et, pour le
//    lecteur du réglage, par le harnais JVM (H11, 231 assertions).
//    Ce fichier-ci ne fait que la moitié Dart de la chaîne : la file et la
//    préférence. Aucune assertion ne prétend mesurer une émission système.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/notif_file_v2.dart';

import 'support/double_canal_file_notifs.dart';
import 'support/store_refuseur.dart';

const String kCleConfig = 'alert_config_v2';
const String kCleConfigFlutter = 'flutter.$kCleConfig';

late StoreRefuseur store;

/// Configuration complète, réglages nommés explicitement.
String configJson({
  bool activerProgressionElo = true,
  bool activerDerniereChance = true,
  bool activerConseilIA = true,
}) =>
    json.encode(<String, dynamic>{
      'courseImminente': true,
      'courseCommence': true,
      'courseEnCours': false,
      'resultats': true,
      'rappelMise': true,
      'minutesAvant': 15,
      'vibrations': true,
      'sons': true,
      'scopeToutes': true,
      'scopeFavoris': false,
      'scopeSuivies': false,
      'activerConseilIA': activerConseilIA,
      'activerCoteChute': true,
      'activerDerniereChance': activerDerniereChance,
      'activerRappelQuotidien': false,
      'rappelHeure': 9,
      'rappelMinute': 0,
      'activerProgressionElo': activerProgressionElo,
    });

/// Le contenu de la file persistée, tel que le lit `HippiqueWorker`.
List<String> filePersistee() {
  final Object? brut = store.valeurs[kClePhysiqueFileNotifs];
  if (brut == null) return <String>[];
  final Object? d = jsonDecode(brut as String);
  if (d is! List) return <String>[];
  return d.map((e) => e.toString()).toList();
}

/// Installe le magasin avec la config voulue et fait relire le service.
Future<void> preparer({bool activerProgressionElo = true}) async {
  SharedPreferences.resetStatic();
  store = installerStoreRefuseur(initial: <String, Object>{
    kCleConfig: configJson(activerProgressionElo: activerProgressionElo),
  });
  installerDoubleCanalFileNotifs(null, refleterLeStockage: true);
  AlertService.instance.reinitialiserChaineFilePourTest();
  await AlertService.instance.recharger();
}

/// Met en file une notification de provenance `progressionElo` — par le
/// CHEMIN DE PRODUCTION (`enfilerNotifPourTest` emprunte le corps unique).
Future<String> mettreEnFileElo() async {
  final EntreeNotifV2 e = EntreeNotifV2(
    id: 4242,
    cat: CatNotif.depart10,
    titre: '📈 Cheval en forme : Test',
    message: 'progression ELO',
    timestampMs: 1700000000000,
    src: ProvenanceNotif.progressionElo,
  );
  final String encodee = e.encoder();
  final String? rendu = await AlertService.instance.enfilerNotifPourTest(encodee);
  expect(rendu, encodee, reason: 'TÉMOIN : la mise en file doit réussir');
  return encodee;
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

  test('D1 — couper le réglage APRÈS la mise en file ne retire PAS l\'entrée',
      () async {
    await preparer(activerProgressionElo: true);
    final String entree = await mettreEnFileElo();

    expect(filePersistee(), <String>[entree],
        reason: 'TÉMOIN : l\'entrée est bien dans la file avant le changement');

    // L'utilisateur coupe le réglage APRÈS la mise en file.
    final bool ok = await AlertService.instance
        .updateConfig(AlertService.instance.config.copyWith(
      activerProgressionElo: false,
    ));
    expect(ok, isTrue, reason: 'TÉMOIN : le changement de config est accepté');

    final List<String> apres = filePersistee();
    expect(apres.length, 1,
        reason: '★ la file garde son entrée : aucune annulation rétroactive');
    expect(apres.single, entree,
        reason: '★ l\'entrée est IDENTIQUE, au caractère près');

    // ignore: avoid_print
    print('[A31/D1] fileAvant=1 fileApres=${apres.length} '
        'entreeInchangee=${apres.single == entree}');
  });

  test('D2 — l\'entrée conserve son `src` et son identité après le changement',
      () async {
    await preparer(activerProgressionElo: true);
    final String entree = await mettreEnFileElo();
    expect(filePersistee().single, entree,
        reason: 'TÉMOIN : l\'entrée est bien en file avant le changement');

    await AlertService.instance.updateConfig(
      AlertService.instance.config.copyWith(activerProgressionElo: false),
    );

    expect(filePersistee().single, entree,
        reason: '★ l\'entrée n\'a pas été réécrite par le changement');
    final EntreeNotifV2? relue = EntreeNotifV2.decoder(filePersistee().single);
    expect(relue, isNotNull);
    expect(relue!.src, ProvenanceNotif.progressionElo,
        reason: '★ la provenance survit au changement de configuration');
    expect(relue.id, 4242, reason: 'identité : id inchangé');
    expect(relue.timestampMs, 1700000000000, reason: 'identité : ts inchangé');
    expect(relue.titre, '📈 Cheval en forme : Test');
  });

  test('D3 — le réglage coupé est PERSISTÉ, donc relu par le Worker natif',
      () async {
    await preparer(activerProgressionElo: true);
    await mettreEnFileElo();
    await AlertService.instance.updateConfig(
      AlertService.instance.config.copyWith(activerProgressionElo: false),
    );

    // Le Worker lit la clé PHYSIQUE `flutter.alert_config_v2` — c'est celle-ci
    // que `AlertConfigNative.lire` interroge (CLE_PHYSIQUE).
    final Object? surDisque = store.valeurs[kCleConfigFlutter];
    expect(surDisque, isNotNull,
        reason: 'TÉMOIN : la config est écrite sur la clé physique attendue');
    final Map<String, dynamic> j =
        json.decode(surDisque as String) as Map<String, dynamic>;
    expect(j['activerProgressionElo'], isFalse,
        reason: '★ le réglage coupé est bien ce que le natif lira');

    // ignore: avoid_print
    print('[A31/D3] disqueActiverProgressionElo=${j['activerProgressionElo']}');
  });

  test('D4 — couper un réglage n\'en coupe AUCUN AUTRE (voisins intacts)',
      () async {
    await preparer(activerProgressionElo: true);
    await AlertService.instance.updateConfig(
      AlertService.instance.config.copyWith(activerProgressionElo: false),
    );

    final Map<String, dynamic> j = json
        .decode(store.valeurs[kCleConfigFlutter] as String) as Map<String, dynamic>;
    expect(j['activerProgressionElo'], isFalse);
    expect(j['activerDerniereChance'], isTrue,
        reason: 'le voisin direct reste à sa valeur');
    expect(j['activerConseilIA'], isTrue);
    expect(j['activerCoteChute'], isTrue);
    expect(j['courseImminente'], isTrue);
    expect(j['resultats'], isTrue);
    expect(j['rappelMise'], isTrue);
    // Et le service le relit pareil : RAM == disque.
    expect(AlertService.instance.config.activerDerniereChance, isTrue);
    expect(AlertService.instance.config.activerProgressionElo, isFalse);
  });

  test('D5 — couper puis remettre laisse l\'entrée intacte : reprise possible '
      'sans nouvelle règle', () async {
    await preparer(activerProgressionElo: true);
    final String entree = await mettreEnFileElo();

    await AlertService.instance.updateConfig(
      AlertService.instance.config.copyWith(activerProgressionElo: false),
    );
    expect(filePersistee(), <String>[entree],
        reason: 'retirée ? non — elle est là');

    await AlertService.instance.updateConfig(
      AlertService.instance.config.copyWith(activerProgressionElo: true),
    );

    final List<String> apres = filePersistee();
    expect(apres, <String>[entree],
        reason: '★ toujours la même entrée, non dupliquée, non modifiée');
    // Aucun compteur d'échec, aucune date limite n'a été écrit pour elle.
    final Map<String, Object> cles = store.valeurs;
    final Iterable<String> suspectes = cles.keys.where((k) =>
        k.contains('rattrapage') || k.contains('tentative') || k.contains('retry'));
    expect(suspectes, isEmpty,
        reason: '★ aucune clé de rattrapage/tentative n\'est créée');
  });

  test('D6 — le changement de config ne touche aucune AUTRE entrée de la file',
      () async {
    await preparer(activerProgressionElo: true);

    // Deux entrées : une ELO, une d'une autre provenance.
    final EntreeNotifV2 elo = EntreeNotifV2(
      id: 1,
      cat: CatNotif.depart10,
      titre: 'ELO',
      message: 'm1',
      timestampMs: 1700000000001,
      src: ProvenanceNotif.progressionElo,
    );
    final EntreeNotifV2 autre = EntreeNotifV2(
      id: 2,
      cat: CatNotif.depart10,
      titre: 'AUTRE',
      message: 'm2',
      timestampMs: 1700000000002,
      src: ProvenanceNotif.courseCommence,
    );
    await AlertService.instance.enfilerNotifPourTest(elo.encoder());
    await AlertService.instance.enfilerNotifPourTest(autre.encoder());
    expect(filePersistee().length, 2);

    await AlertService.instance.updateConfig(
      AlertService.instance.config.copyWith(activerProgressionElo: false),
    );

    final List<String> apres = filePersistee();
    expect(apres.length, 2, reason: '★ les deux entrées survivent');
    expect(apres, contains(elo.encoder()));
    expect(apres, contains(autre.encoder()));
  });
}
