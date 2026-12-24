// ═══════════════════════════════════════════════════════════════════════════
//  TG96 — POINT DE VIGILANCE 1 : COHÉRENCE DE LA CONFIRMATION DU MANIFESTE
//
//  ── LE DÉFAUT MESURÉ (avant correctif) ────────────────────────────────────
//  `_ecrireShardMois()` rendait le booléen de l'écriture du SHARD et jetait
//  celui de `_ecrireManifeste()` appelé juste après. `persisterEnAttente()` ne
//  consultait donc que les shards : après un refus du manifeste, il réarmait
//  `dernierArchivageConfirme = true` et `cyclesEchecConsecutifs = 0`, EFFAÇANT
//  le signal d'échec que `_ecrireManifeste()` venait d'écrire.
//    mesure avant correctif : [TG86-i1] securise=true |
//      dernierArchivageConfirme=true | cyclesEchec=0 | manifesteSurDisque=false
//
//  ── LE CORRECTIF (n°96) ───────────────────────────────────────────────────
//  L'issue du manifeste est conservée (`_manifesteConfirme`) et la condition de
//  confirmation de `persisterEnAttente()` l'exige SIMULTANÉMENT à celle des
//  shards. Le stockage des archives n'est pas modifié d'un octet : une seule
//  condition est ajoutée là où une déjà existait.
//
//  ── CE QUE CES TÉMOINS EXIGENT ────────────────────────────────────────────
//  S1 — manifeste REFUSÉ : le shard est écrit (aucune perte), le refus reste
//       signalé — `dernierArchivageConfirme` NE PEUT PLUS être `true` alors
//       que la dernière écriture est le manifeste refusé.
//  S2 — manifeste ACCEPTÉ : la confirmation est bien réarmée (contre-épreuve).
//  S3 — refus puis acceptation : le signal d'échec se dissipe quand le
//       magasin accepte de nouveau (pas d'échec « collant »).
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/ia_archive_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';

import 'support/store_refuseur.dart';

IaPronostic _pronostic(String courseKey) => IaPronostic(
      courseKey: courseKey,
      nomCourse: 'PRIX $courseKey',
      hippodrome: 'VINCENNES',
      discipline: 'Trot Attelé',
      datePronostic: DateTime(2026, 12, 24, 11),
      scoresIA: const <String, double>{'1': 80.0, '2': 72.0},
    );

bool _unShardEcrit(StoreRefuseur store) =>
    store.valeurs.keys.any((String k) =>
        k.startsWith('flutter.ia_archive_v1_') &&
        !k.endsWith('ia_archive_v1_manifest'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() async {
    store = installerStoreRefuseur();
    await IaArchiveService.instance.reinitialiserMemoirePourTest();
  });

  test('TG96-S1 — manifeste REFUSÉ : le shard est écrit mais la confirmation '
      'd\'archivage n\'est PAS réarmée', () async {
    store.refuser(<String>[kIaArchiveManifestKey]);

    final IaArchiveService svc = IaArchiveService.instance;
    final bool ok = await svc.securiser(_pronostic('R1C1_TG96'));

    // ignore: avoid_print
    print('[TG96-S1] securise=$ok | '
        'dernierArchivageConfirme=${svc.dernierArchivageConfirme} | '
        'cyclesEchec=${svc.cyclesEchecConsecutifs} | '
        'manifesteConfirme=${svc.manifesteConfirme} | '
        'unShardEcrit=${_unShardEcrit(store)} | '
        'manifesteSurDisque=${store.contient(kIaArchiveManifestKey)}');
    // ignore: avoid_print
    print('[TG96-S1-bis] erreur=${svc.derniereErreurArchive}');

    // 1. AUCUNE PERTE : le shard du mois est bien écrit.
    expect(_unShardEcrit(store), isTrue,
        reason: 'TÉMOIN : le shard est écrit (aucune donnée perdue)');
    // 2. LE MAGASIN A REFUSÉ le manifeste.
    expect(store.contient(kIaArchiveManifestKey), isFalse,
        reason: 'TÉMOIN : le manifeste est refusé par le magasin');
    // 3. ★ LE DÉFAUT CORRIGÉ : la confirmation n'est plus réarmée.
    expect(svc.manifesteConfirme, isFalse,
        reason: '★ n°96 : l\'issue du manifeste est conservée, plus jetée');
    expect(svc.dernierArchivageConfirme, isFalse,
        reason: '★ n°96 : la confirmation d\'archivage suit le manifeste');
    expect(svc.derniereErreurArchive, isNotNull,
        reason: '★ le refus reste signalé');
    expect(svc.derniereErreurArchive, contains('manifeste'),
        reason: 'le motif nomme le manifeste');
  });

  test('TG96-S2 — manifeste ACCEPTÉ : la confirmation est réarmée '
      '(contre-épreuve)', () async {
    final IaArchiveService svc = IaArchiveService.instance;
    await svc.securiser(_pronostic('R1C2_TG96'));

    // ignore: avoid_print
    print('[TG96-S2] dernierArchivageConfirme=${svc.dernierArchivageConfirme} '
        '| cyclesEchec=${svc.cyclesEchecConsecutifs} '
        '| manifesteConfirme=${svc.manifesteConfirme} '
        '| manifesteSurDisque=${store.contient(kIaArchiveManifestKey)}');

    expect(store.contient(kIaArchiveManifestKey), isTrue,
        reason: 'TÉMOIN : le manifeste est écrit');
    expect(svc.manifesteConfirme, isTrue);
    expect(svc.dernierArchivageConfirme, isTrue,
        reason: '★ la confirmation est bien réarmée quand tout est confirmé');
    expect(svc.cyclesEchecConsecutifs, 0);
  });

  test('TG96-S3 — refus puis acceptation : le signal d\'échec se dissipe '
      '(pas d\'échec collant)', () async {
    store.refuser(<String>[kIaArchiveManifestKey]);
    final IaArchiveService svc = IaArchiveService.instance;
    await svc.securiser(_pronostic('R1C3_TG96'));
    final bool apresRefus = svc.dernierArchivageConfirme;

    // Le magasin redevient capable d'écrire le manifeste.
    store.accepter(<String>[kIaArchiveManifestKey]);
    await svc.securiser(_pronostic('R1C4_TG96'));

    // ignore: avoid_print
    print('[TG96-S3] apresRefus=$apresRefus | '
        'apresAcceptation=${svc.dernierArchivageConfirme} | '
        'manifesteConfirme=${svc.manifesteConfirme} | '
        'manifesteSurDisque=${store.contient(kIaArchiveManifestKey)}');

    expect(apresRefus, isFalse,
        reason: 'TÉMOIN : le refus est bien enregistré');
    expect(svc.dernierArchivageConfirme, isTrue,
        reason: '★ n°96 : le signal se dissipe quand le magasin accepte');
    expect(svc.manifesteConfirme, isTrue);
  });
}
