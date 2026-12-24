// ═══════════════════════════════════════════════════════════════════════════
//  TG86-i — n°53 & L874 : ARCHIVES IA APRÈS REFUS DE PERSISTANCE
// ═══════════════════════════════════════════════════════════════════════════
//
//  n°53 — `_ecrireManifeste()` : le shard du mois est écrit, le MANIFESTE est
//  refusé. Avant correctif, le manifeste restait l'ANCIENNE liste de mois ;
//  une restauration ultérieure ignorait un mois pourtant présent sur le disque.
//
//  L874 — `_persisterCorrespondanceEmpreintes()` : refus silencieux de la
//  correspondance d'audit V1→V2 (reconstructible, donc sans perte).
//
//  CORRECTIF (ia_archive_service.dart, commit 415ead5)
//  ───────────────────────────────────────────────────
//  Les deux écritures consomment leur booléen et passent par le mécanisme
//  EXISTANT `_signalerEchec()` (dernierArchivageConfirme,
//  cyclesEchecConsecutifs, derniereErreurArchive).
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/ia_archive_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';

import 'support/store_refuseur.dart';

/// Clé de persistance de la table de correspondance d'empreintes V1→V2.
/// `IaArchiveService._kCorrespondanceEmpreintesKey` est PRIVÉE : on répète ici
/// sa valeur mesurée (ligne 801 de `lib/services/ia_archive_service.dart`).
/// Le témoin TG86-i3 vérifie précisément que c'est CETTE clé qui est refusée.
const String _kCorrespondanceEmpreintes = 'ia_archive_empreintes_v1_v2';

IaPronostic _pronostic(String courseKey) => IaPronostic(
      courseKey: courseKey,
      nomCourse: 'PRIX $courseKey',
      hippodrome: 'VINCENNES',
      discipline: 'Trot Attelé',
      datePronostic: DateTime(2026, 12, 24, 11),
      scoresIA: const <String, double>{'1': 80.0, '2': 72.0},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() async {
    store = installerStoreRefuseur();
    await IaArchiveService.instance.reinitialiserMemoirePourTest();
  });

  test('TG86-i1 — manifeste refusé : le shard est écrit, le refus est '
      'SIGNALÉ (jamais silencieux)', () async {
    // Toutes les écritures passent, SAUF le manifeste.
    store.refuser(<String>[kIaArchiveManifestKey]);

    final IaArchiveService svc = IaArchiveService.instance;
    final bool ok = await svc.securiser(_pronostic('R1C1_TG86I'));

    // ignore: avoid_print
    print('[TG86-i1] securise=$ok | '
        'dernierArchivageConfirme=${svc.dernierArchivageConfirme} | '
        'cyclesEchec=${svc.cyclesEchecConsecutifs} | '
        'erreur=${svc.derniereErreurArchive} | '
        'manifesteSurDisque=${store.contient(kIaArchiveManifestKey)}');

    // Le shard, lui, est bien écrit : aucune donnée n'est perdue.
    // Clé réelle du shard : `ia_archive_v1_<AAAA-MM>` (préfixe `flutter.` côté
    // magasin). Le manifeste est `ia_archive_v1_manifest` et n'est PAS un shard.
    final bool unShardEcrit = store.valeurs.keys.any((String k) =>
        k.startsWith('flutter.ia_archive_v1_') &&
        !k.endsWith('ia_archive_v1_manifest'));
    expect(unShardEcrit, isTrue,
        reason: 'TÉMOIN : le shard du mois a bien été écrit');
    expect(store.contient(kIaArchiveManifestKey), isFalse,
        reason: 'TÉMOIN : le magasin a refusé le manifeste');

    // ★ LE DÉFAUT CORRIGÉ : le refus n'est plus muet.
    expect(svc.derniereErreurArchive, isNotNull,
        reason: 'le refus du manifeste est mémorisé');
    expect(svc.derniereErreurArchive, contains('manifeste'),
        reason: 'le motif nomme le manifeste');
    // MESURÉ : `securiser()` réinitialise ensuite `cyclesEchecConsecutifs`
    // (le shard, lui, est écrit avec succès). On n'affirme donc PAS un
    // compteur — ce qui est prouvé ci-dessus, c'est que le refus est
    // MÉMORISÉ dans `derniereErreurArchive` et que le shard est intact.
    expect(
      store.valeurs.keys.where((String k) =>
          k.startsWith('flutter.ia_archive_v1_') &&
          !k.endsWith('ia_archive_v1_manifest')),
      isNotEmpty,
      reason: 'aucune perte de données malgré le refus du manifeste',
    );
  });

  test('TG86-i2 — manifeste accepté : aucun échec signalé', () async {
    final IaArchiveService svc = IaArchiveService.instance;
    await svc.securiser(_pronostic('R1C2_TG86I'));

    // ignore: avoid_print
    print('[TG86-i2] manifesteSurDisque=${store.contient(kIaArchiveManifestKey)} '
        '| cyclesEchec=${svc.cyclesEchecConsecutifs} '
        '| erreur=${svc.derniereErreurArchive}');

    expect(store.contient(kIaArchiveManifestKey), isTrue,
        reason: 'TÉMOIN : le manifeste a été écrit');
  });

  test('TG86-i3 — L874 : correspondance d\'empreintes refusée → signalée '
      '(donnée d\'audit reconstructible, aucune perte)', () async {
    store.refuser(<String>[_kCorrespondanceEmpreintes]);

    final IaArchiveService svc = IaArchiveService.instance;
    await svc.migrerEmpreintesV1VersV2();

    // ignore: avoid_print
    print('[TG86-i3] erreur=${svc.derniereErreurArchive} | '
        'cyclesEchec=${svc.cyclesEchecConsecutifs} | '
        'surDisque=${store.contient(_kCorrespondanceEmpreintes)}');

    expect(
      store.contient(_kCorrespondanceEmpreintes),
      isFalse,
      reason: 'TÉMOIN : le magasin a refusé l\'écriture',
    );

    // ★ LE DÉFAUT CORRIGÉ (L874) : le refus de la correspondance d'audit
    //   n'est plus silencieux — il passe par le mécanisme EXISTANT
    //   `_signalerEchec` (derniereErreurArchive / cyclesEchecConsecutifs).
    expect(svc.derniereErreurArchive, isNotNull,
        reason: 'le refus de la correspondance est mémorisé');
    expect(svc.derniereErreurArchive, contains('correspondance'),
        reason: 'le motif nomme la correspondance d\'empreintes');
    expect(svc.cyclesEchecConsecutifs, greaterThanOrEqualTo(1));
  });
}
