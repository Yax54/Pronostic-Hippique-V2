// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT EXHAUSTIF 23/12 — TG76 : `IaMemoryService._save()`
//
//  FAMILLE : « écriture dont le booléen de retour est jeté ».
//
//  QUESTION TRANCHÉE PAR L'EXÉCUTION
//  ─────────────────────────────────
//  Dans le corps de `_ecrireProtege` (appelé par `_save()`), 13 écritures
//  (`setString`, `setStringList`, `remove`) étaient faites sans consommer le
//  booléen de retour : un refus du magasin (`false`, sans exception) était
//  totalement invisible. Le service annonçait implicitement une sauvegarde
//  réussie alors qu'une clé n'avait pas été écrite.
//
//  POLITIQUE RETENUE (différente de TG73/TG75, VOLONTAIREMENT) :
//    dans `_save()`, un refus sur UNE clé ne doit PAS empêcher d'écrire les
//    clés suivantes — `_save()` est une sauvegarde d'ensemble, le gel d'une
//    clé ne doit pas amputer l'apprentissage. On ne lève donc pas : on
//    COMPTE, on TRACE et on pose `_refusEcritureObserve` (resynchronisation
//    du cache). Le comportement d'écriture reste IDENTIQUE à l'identique.
//
//  ⚠️ AUCUNE formule, aucun poids, aucun seuil n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/ia_memory_service.dart';

import 'support/store_refuseur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String kPoids = 'ia_poids_v3';
  const String kJournal = 'ia_journal_v2';

  late StoreRefuseur store;

  setUp(() async {
    store = installerStoreRefuseur();
  });

  test('TG76 — _save() quand le magasin REFUSE ia_poids_v3 : '
      'le refus est COMPTÉ, et les autres clés sont QUAND MÊME écrites',
      () async {
    store.refuser(<String>[kPoids]);
    await IaMemoryService.init();
    final mem = IaMemoryService.instance;

    final int avant = mem.nbRefuseesStockage;

    // `annulerJourneeAtypique` : `_load()` puis ajout au journal puis `_save()`.
    // (sur un magasin vierge, `pronosticsJour` est vide → pas d'apprentissage V6)
    await mem.annulerJourneeAtypique(DateTime(2026, 12, 22));

    final bool poidsSurDisque = store.contient(kPoids);
    final bool journalSurDisque = store.contient(kJournal);
    final int apres = mem.nbRefuseesStockage;

    // ignore: avoid_print
    print('[TG76] poidsSurDisque=$poidsSurDisque | '
        'journalSurDisque=$journalSurDisque | '
        'refuseesAvant=$avant | refuseesApres=$apres');

    // 1. Le magasin a refusé : la clé de poids est bien ABSENTE du disque.
    expect(poidsSurDisque, isFalse,
        reason: '★ TG76 : la clé refusée ne doit pas être sur le disque');

    // ★ 2. Le refus est COMPTÉ (correctif TG76).
    expect(apres, greaterThan(avant),
        reason: '★ TG76 : un refus d\'écriture dans _save() doit être compté');

    // ★ 3. NON-BLOCAGE : les clés suivantes sont écrites malgré le refus.
    //    (le comportement d'écriture est préservé à l'identique)
    expect(journalSurDisque, isTrue,
        reason: '★ TG76 : un refus sur une clé ne doit pas amputer les autres');

    // 4. Le refus est observable au diagnostic.
    expect(mem.derniereErreurEcriture, isNotNull,
        reason: '★ TG76 : le refus doit rester observable');
  });
}
