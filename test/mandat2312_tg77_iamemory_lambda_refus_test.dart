// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT EXHAUSTIF 23/12 — TG77 : lambdas de `_ecrireProtege()`
//
//  FAMILLE : « écriture dont le booléen de retour est jeté »
//           (suite directe de TG73/TG75/TG76).
//
//  QUESTION TRANCHÉE PAR L'EXÉCUTION
//  ─────────────────────────────────
//  `_ecrireProtege((prefs) => prefs.setString(...))` : la lambda rend
//  `Future<bool>` là où `Future<void>` est attendu → le booléen est PERDU.
//  TG73 avait migré 2 sites (`_sauvegarderPremiumHistorique`,
//  `_sauvegarderPremiumDuJour`). Il en restait 6 :
//    L1232  setBool  _migrationSuiteIAClassiqueKey  (migration suite IA)
//    L3527  setBool  'ia_precision_migrated_v3'     (marqueur migration)
//    L5757  setBool  _marqueurArchiveV6Key          (marqueur d'archive V6)
//    L10097 remove   _premiumHistoriqueKey          (resetToutesEtoilesPremium)
//    L10098 remove   _premiumDuJourKey              (resetToutesEtoilesPremium)
//    L10227 setString premiumWidgetsSelectionKey    (figeage widget premium)
//  Un refus du magasin y était donc un succès silencieux.
//
//  ⚠️ AUCUNE formule, aucun poids, aucun seuil n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/ia_memory_service.dart';

import 'support/store_refuseur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String kPremiumHistorique = 'ia_premium_historique_v1';

  late StoreRefuseur store;

  setUp(() async {
    store = installerStoreRefuseur();
  });

  test('TG77 — resetToutesEtoilesPremium() quand le magasin REFUSE le retrait : '
      'le refus est COMPTÉ et OBSERVABLE (jamais un succès muet)', () async {
    store
      ..valeurs['flutter.$kPremiumHistorique'] = '{"2026-12-22":{"x":1}}'
      ..refuser(<String>[kPremiumHistorique]);

    await IaMemoryService.init();
    final mem = IaMemoryService.instance;

    final int avant = mem.nbRefuseesStockage;

    // Ne doit PAS lever (TG73 : un refus de magasin n'est jamais propagé).
    await mem.resetToutesEtoilesPremium();

    final bool encoreSurDisque = store.contient(kPremiumHistorique);
    final int apres = mem.nbRefuseesStockage;

    // ignore: avoid_print
    print('[TG77] encoreSurDisque=$encoreSurDisque | '
        'refuseesAvant=$avant | refuseesApres=$apres | '
        'erreur=${mem.derniereErreurEcriture}');

    // 1. Le magasin a refusé : la clé est toujours là (le retrait n'a pas eu lieu).
    expect(encoreSurDisque, isTrue,
        reason: '★ TG77 : un retrait refusé laisse la clé sur le disque');

    // ★ 2. Le refus est COMPTÉ (correctif TG77).
    expect(apres, greaterThan(avant),
        reason: '★ TG77 : un refus dans une lambda _ecrireProtege doit être compté');

    // ★ 3. Le refus est OBSERVABLE au diagnostic.
    expect(mem.derniereErreurEcriture, isNotNull,
        reason: '★ TG77 : le refus doit rester observable');
  });
}
