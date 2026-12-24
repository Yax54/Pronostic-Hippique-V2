// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT EXHAUSTIF 23/12 — TG79 : PORTÉE RÉELLE DES CORRECTIONS TG76-TG78
//
//  DÉFAUT DÉMONTRÉ PAR EXÉCUTION (sonde PORTEE-3)
//  ──────────────────────────────────────────────
//  Le greffon `shared_preferences` écrit le CACHE **AVANT** le magasin :
//    shared_preferences_legacy.dart l.183-185
//      _preferenceCache[key] = value;      // cache écrit d'abord
//      return _store.setValue(...);        // le magasin peut REFUSER (false)
//
//  Un refus laisse donc le cache porteur de la valeur REFUSÉE. Or, dans
//  `IaMemoryService._load()`, la resynchronisation du cache était placée
//  APRÈS la lecture des poids, pronostics, journal, rapports et bilans.
//
//  MESURE AVANT CORRECTIF :
//    [PORTEE3] apres refus: journalEnRam=1 | surDisque=false | refusees=1
//    [PORTEE3] cache greffon: journal=1 entrees
//    [PORTEE3] apres recharger(): journalEnRam=1 | surDisque=false
//    [PORTEE3] VERDICT: donnee refusee relue en RAM = true   ← DÉFAUT
//
//  Conséquence : une donnée JAMAIS persistée était relue comme si elle
//  l'avait été (divergence silencieuse RAM / disque, exploitation d'une
//  donnée non persistée).
//
//  CORRECTIF (TG79) : le bloc `if (_refusEcritureObserve) await
//  _resynchroniserCachePrefs(prefs);` est remonté EN TÊTE de `_load()`,
//  immédiatement après l'obtention de `prefs`, avant toute lecture.
//  ⚠️ Aucun getAll() supplémentaire sur le chemin nominal (le bloc reste
//     conditionné à `_refusEcritureObserve` — témoins V26-3 / V26-9).
//
//  ⚠️ AUCUNE formule, aucun poids, aucun seuil n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_memory_service.dart';

import 'support/store_refuseur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('TG79 — après un refus de ia_journal_v2, recharger() ne relit pas la '
      'donnée refusée depuis le cache du greffon', () async {
    final StoreRefuseur store = installerStoreRefuseur();
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;

    // Le magasin refuse la clé du journal.
    store.refuser(<String>['ia_journal_v2']);

    // `annulerJourneeAtypique` ajoute une entrée au journal puis `_save()`.
    await mem.annulerJourneeAtypique(DateTime(2026, 12, 22));

    final int journalEnRamApres = mem.journal.length;
    final bool surDisque = store.contient('ia_journal_v2');
    final int refusees = mem.nbRefuseesStockage;

    // ignore: avoid_print
    print('[TG79] apres refus: journalEnRam=$journalEnRamApres | '
        'surDisque=$surDisque | refusees=$refusees');

    // Témoin de non-vacuité : le refus a bien eu lieu, rien n'est sur le disque.
    expect(surDisque, isFalse,
        reason: '★ TG79 : le magasin a refusé, la clé ne doit pas être écrite');
    expect(refusees, greaterThanOrEqualTo(1),
        reason: '★ TG79 : le refus doit avoir été compté (TG76)');

    // Le cache du greffon, lui, porte bien la valeur refusée.
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final int journalEnCache =
        (prefs.getStringList('ia_journal_v2') ?? const <String>[]).length;
    expect(journalEnCache, greaterThan(0),
        reason: '★ TG79 : le cache du greffon porte la valeur refusée');

    // ★ LECTURE QUI A FAIT LE DÉFAUT : rechargement en session.
    await mem.recharger();

    final int journalRecharge = mem.journal.length;
    // ignore: avoid_print
    print('[TG79] apres recharger(): journalEnRam=$journalRecharge | '
        'surDisque=${store.contient('ia_journal_v2')}');

    // ★ ASSERTION DU CORRECTIF : le journal doit être VIDE, comme le disque.
    expect(journalRecharge, 0,
        reason: '★ TG79 : la RAM doit refléter le DISQUE (aucun journal), '
            'pas le cache pollué par le refus');
  });
}
