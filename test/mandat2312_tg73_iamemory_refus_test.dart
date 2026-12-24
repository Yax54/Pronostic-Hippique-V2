// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT EXHAUSTIF 23/12 — TG73 : `IaMemoryService._ecrireProtege()`
//
//  FAMILLE : « écriture dont le booléen de retour est jeté »
//           (après TG69, TG70, TG71, TG72).
//
//  QUESTION TRANCHÉE PAR L'EXÉCUTION
//  ─────────────────────────────────
//  `_ecrireProtege((prefs) => prefs.setString(...))` : la lambda rend
//  `Future<bool>` là où `Future<void>` est attendu → le booléen est PERDU.
//  `_executerEcriture` rend alors `ResultatEcriture.ecrite` même quand le
//  magasin a REFUSÉ (`setString` → `false`, sans lever). Le service annonce
//  donc une écriture réussie alors que rien n'est sur le disque.
//
//  ⚠️ AUCUNE formule, aucun poids, aucun seuil n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';

import 'support/store_refuseur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String kPremiumHistorique = 'ia_premium_historique_v1';

  late StoreRefuseur store;

  setUp(() async {
    store = installerStoreRefuseur();
  });

  test('TG73 — enregistrerPronosticsPremiumDuJour() quand le magasin REFUSE : '
      'le refus est COMPTÉ et OBSERVABLE, et n\'est jamais un succès muet',
      () async {
    store.refuser(<String>[kPremiumHistorique]);
    await IaMemoryService.init();
    final mem = IaMemoryService.instance;

    final now = DateTime.now();
    final jour = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';

    // L'appel ne doit PAS lever : un refus de magasin n'est pas une exception
    // réelle à propager jusque dans l'écran appelant.
    await mem.enregistrerPronosticsPremiumDuJour(<PremiumPronosticDuJour>[
      PremiumPronosticDuJour(
        courseKey: 'R1C1_$jour',
        typePari: 'Quinté+',
        numeros: const <String>['1', '2', '3', '4', '5'],
        sourceWidget: 'conseilJour',
      ),
    ]);

    final bool surDisque = store.contient(kPremiumHistorique);
    final int nbRefus = mem.nbRefuseesStockage;
    final Object? err = mem.derniereErreurEcriture;

    // ignore: avoid_print
    print('[TG73] surDisque=$surDisque | refusees=$nbRefus | erreur=$err');

    // 1. Le magasin a refusé : rien n'est sur le disque.
    expect(surDisque, isFalse,
        reason: '★ TG73 : la clé ne doit pas être présente sur le disque');

    // ★ 2. Le refus est COMPTÉ (ajouté par le correctif).
    expect(nbRefus, greaterThanOrEqualTo(1),
        reason: '★ TG73 : un refus d\'écriture doit être compté');

    // ★ 3. Le refus est MÉMORISÉ (observable au diagnostic).
    expect(err, isNotNull,
        reason: '★ TG73 : le refus doit rester observable');

    // ★ 4. Après redémarrage simulé, la clé reste absente du disque.
    simulerRedemarrage();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(kPremiumHistorique), isNull,
        reason: '★ TG73 : la clé reste absente du disque');
  });
}
