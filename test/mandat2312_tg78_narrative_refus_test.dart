// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT EXHAUSTIF 23/12 — TG78 : `IaNarrativeMemoryService`
//
//  FAMILLE : « écriture dont le booléen de retour est jeté »
//           (6 sites : 2 setString mémoire + 1 setString cache journalier
//            + 3 remove).
//
//  QUESTION TRANCHÉE PAR L'EXÉCUTION
//  ─────────────────────────────────
//  `prefs.setString(...)` / `prefs.remove(...)` rendent un booléen
//  (`false` = le magasin a REFUSÉ, SANS lever). Ce booléen était jeté aux
//  6 sites : la mémoire narrative (anti-répétition) et le cache journalier
//  annonçaient implicitement une écriture qui n'avait pas eu lieu.
//
//  POLITIQUE RETENUE (priorité 2, service SECONDAIRE) :
//  conformément à ARB-40, aucune suspension ni exception n'est imposée : la
//  narration ne doit jamais bloquer le flux. On COMPTE, on TRACE et on
//  MÉMORISE — le refus devient VISIBLE au lieu d'être muet.
//
//  ⚠️ AUCUNE formule, aucun poids, aucun seuil n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/ia_narrative_memory_service.dart';

import 'support/store_refuseur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String kKey = 'ia_narrative_memory_v1';

  late StoreRefuseur store;

  setUp(() async {
    store = installerStoreRefuseur();
  });

  test('TG78 — sauvegarderTemplate() quand le magasin REFUSE : '
      'le refus est COMPTÉ et OBSERVABLE (jamais un succès muet)', () async {
    store.refuser(<String>[kKey]);

    final svc = IaNarrativeMemoryService();
    final int avant = svc.nbRefuseesStockage;

    // Ne doit PAS lever : la narration est secondaire (contrat historique).
    await svc.sauvegarderTemplate('template_demo');

    final bool surDisque = store.contient(kKey);
    final int apres = svc.nbRefuseesStockage;

    // ignore: avoid_print
    print('[TG78] surDisque=$surDisque | refuseesAvant=$avant | '
        'refuseesApres=$apres | erreur=${svc.derniereErreurEcritureNarrative}');

    // 1. Le magasin a refusé : rien n'est sur le disque.
    expect(surDisque, isFalse,
        reason: '★ TG78 : la clé refusée ne doit pas être sur le disque');

    // ★ 2. Le refus est COMPTÉ (correctif TG78).
    expect(apres, greaterThan(avant),
        reason: '★ TG78 : un refus d\'écriture narratif doit être compté');

    // ★ 3. Le refus est OBSERVABLE au diagnostic.
    expect(svc.derniereErreurEcritureNarrative, isNotNull,
        reason: '★ TG78 : le refus doit rester observable');
  });

  test('TG78-b — reinitialiser() quand le magasin REFUSE le retrait : '
      'le refus est COMPTÉ et OBSERVABLE', () async {
    store
      ..valeurs['flutter.$kKey'] = '{"derniersTemplates":["x"]}'
      ..refuser(<String>[kKey]);

    final svc = IaNarrativeMemoryService();
    await svc.reinitialiser();

    // ignore: avoid_print
    print('[TG78-b] encoreSurDisque=${store.contient(kKey)} | '
        'refusees=${svc.nbRefuseesStockage}');

    expect(store.contient(kKey), isTrue,
        reason: '★ TG78-b : un retrait refusé laisse la clé sur le disque');
    expect(svc.nbRefuseesStockage, greaterThanOrEqualTo(1),
        reason: '★ TG78-b : un retrait refusé doit être compté');
    expect(svc.derniereErreurEcritureNarrative, isNotNull,
        reason: '★ TG78-b : le refus doit rester observable');
  });
}
