// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT EXHAUSTIF 23/12 — TG70 : `IaBadgesService._sauvegarder()`
//
//  FAMILLE : « _sauvegarder() de service rend void — booléen jeté »
//           (même famille que TG69 / pronostic_resultats_repository).
//
//  QUESTION TRANCHÉE PAR L'EXÉCUTION
//  ─────────────────────────────────
//  `_sauvegarder()` (ia_badges_service.dart:295-304) jette le booléen de
//  `sp.setString`. `debloquer()` rend `true` après `await _sauvegarder()`.
//  Si le magasin REFUSE (retour `false`, sans exception), le badge est-il :
//    • débloqué en RAM et annoncé débloqué (`true`) ;
//    • absent du disque, donc perdu au redémarrage — sans signalement ?
//
//  ⚠️ AUCUNE formule, aucun seuil, aucun poids n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_badges_service.dart';

import 'support/store_refuseur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final svc = IaBadgesService.instance;

  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur();
    svc.viderMemoirePourResetComplet();
  });

  tearDown(() {
    svc.viderMemoirePourResetComplet();
  });

  test('TG70 — debloquer() quand le magasin REFUSE l\'écriture : le badge est '
      'annoncé débloqué (true) mais absent du disque et perdu au redémarrage',
      () async {
    // Clé du service badges.
    store.refuser(<String>['ia_badges_v1']);

    final bool rendu = await svc.debloquer('premiere_analyse');

    final bool enRam = svc.instantaneDebloques.containsKey('premiere_analyse');
    final bool surDisque = store.contient('ia_badges_v1');

    // ignore: avoid_print
    print('[TG70] rendu=$rendu | enRam=$enRam | surDisque=$surDisque');

    // ★ 1. La RAM doit refléter le disque : le badge n'a PAS été persisté.
    expect(surDisque, isFalse,
        reason: 'le magasin a refusé : la clé n\'est PAS sur le disque');

    // ★ 2. `debloquer()` ne doit pas annoncer un succès non persisté.
    expect(rendu, isFalse,
        reason: '★ TG70 : un badge non persisté ne peut pas être annoncé '
            'débloqué (retour true = faux succès)');

    // ★ 3. Aucun badge fantôme en RAM.
    expect(enRam, isFalse,
        reason: '★ TG70 : la RAM ne doit pas prétendre le badge débloqué '
            'alors que le disque ne l\'a pas accepté');

    // ★ 4. Après redémarrage simulé, rien n'a ressuscité.
    svc.viderMemoirePourResetComplet();
    simulerRedemarrage();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('ia_badges_v1'), isNull,
        reason: '★ TG70 : la clé reste absente après redémarrage');
  });
}
