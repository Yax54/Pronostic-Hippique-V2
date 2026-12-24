// ═══════════════════════════════════════════════════════════════════════════
//  TG86-h — n°61 : PURGE DE L'ANCIENNE CLÉ `elo_ratings_v1` APRÈS MIGRATION
// ═══════════════════════════════════════════════════════════════════════════
//
//  REMPLACE L'ASSERTION FAIBLE `TG85-n61` (qui ne vérifiait que la présence du
//  refus dans le harnais, sans jamais exécuter la migration).
//
//  DÉFAUT MESURÉ AVANT CORRECTIF
//  ──────────────────────────────
//  `prefs.remove('elo_ratings_v1')` jetait son booléen. Sur refus, la clé v1
//  restait sur le disque : chaque démarrage re-faisait la migration (entrées
//  `NOM|` reconstruites) sans que rien ne le signale.
//
//  CORRECTIF (elo_service.dart, commit 415ead5)
//  ────────────────────────────────────────────
//  Le booléen est collecté → `nbEchecsPurgeV1` + `derniereErreurEcriture`.
//  Aucune perte : les ELO migrés sont déjà en mémoire, la migration est
//  idempotente.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/elo_service.dart';

import 'support/store_refuseur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur();
  });

  test('TG86-h1 — retrait de la clé v1 REFUSÉ : le refus est compté et la '
      'clé reste sur le disque (migration rejouable, aucune perte)', () async {
    store.valeurs['flutter.elo_ratings_v1'] = json.encode(<String, dynamic>{
      'CHEVAL_TG86': <String, dynamic>{
        'nom': 'CHEVAL_TG86',
        'rating': 1550.0,
        'nb': 12,
        'var': 3.0,
      },
    });
    store.refuser(<String>['elo_ratings_v1']);

    EloService.instance.viderMemoirePourResetComplet();
    // `_charger()` est gardé par `_charge` : on force une relecture réelle.
    await EloService.instance.rechargerDepuisStockage();

    final int echecs = EloService.instance.nbEchecsPurgeV1;
    // ignore: avoid_print
    print('[TG86-h1] nbEchecsPurgeV1=$echecs | '
        'erreur=${EloService.instance.derniereErreurEcriture} | '
        'cleV1SurDisque=${store.contient('elo_ratings_v1')} | '
        'rating=${EloService.instance.getScore('CHEVAL_TG86')}');

    expect(store.contient('elo_ratings_v1'), isTrue,
        reason: 'TÉMOIN : le magasin a bien refusé le retrait');
    expect(echecs, greaterThanOrEqualTo(1),
        reason: '★ LE DÉFAUT CORRIGÉ : le refus n\'est plus silencieux');
    expect(EloService.instance.derniereErreurEcriture, isNotNull);
  });

  test('TG86-h2 — retrait ACCEPTÉ : la clé v1 disparaît du disque et le '
      'compteur d\'échecs N\'AUGMENTE PAS', () async {
    final int avant = EloService.instance.nbEchecsPurgeV1;
    store.valeurs['flutter.elo_ratings_v1'] = json.encode(<String, dynamic>{
      'CHEVAL_TG86B': <String, dynamic>{
        'nom': 'CHEVAL_TG86B',
        'rating': 1550.0,
        'nb': 12,
        'var': 3.0,
      },
    });

    EloService.instance.viderMemoirePourResetComplet();
    // `_charger()` est gardé par `_charge` : on force une relecture réelle.
    await EloService.instance.rechargerDepuisStockage();

    // ignore: avoid_print
    print('[TG86-h2] nbEchecsPurgeV1=${EloService.instance.nbEchecsPurgeV1} | '
        'cleV1SurDisque=${store.contient('elo_ratings_v1')} | '
        'rating=${EloService.instance.getScore('CHEVAL_TG86B')}');

    expect(store.contient('elo_ratings_v1'), isFalse,
        reason: 'TÉMOIN : la purge a eu lieu');
    expect(EloService.instance.nbEchecsPurgeV1, avant,
        reason: 'aucun refus : le compteur ne bouge pas');
  });
}
