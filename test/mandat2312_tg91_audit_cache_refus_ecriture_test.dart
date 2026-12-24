// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT 24/12 — TG91 : `IaAuditCacheService.writeCache()` — RÉSIDU L176
//
//  FAMILLE : « booléen de SharedPreferences.setString jeté ».
//
//  QUESTION TRANCHÉE PAR L'EXÉCUTION
//  ─────────────────────────────────
//  `writeCache()` écrivait `await prefs.setString(_key, jsonEncode(data));`
//  en JETANT le booléen (ia_audit_cache_service.dart:176). L'inventaire v2 le
//  classait à tort « CONSOMMÉ ». Si le magasin REFUSE (retour `false`, SANS
//  exception) :
//    • le champ d'onglet venait d'être calculé (recalcul complet) ;
//    • RIEN n'est écrit sur le disque ;
//    • l'écran affiche pourtant le résultat comme mis en cache ;
//    • le prochain affichage relance le même recalcul — sans aucun signal.
//
//  ⚠️ AUCUNE formule, aucun seuil, aucun poids n'est touché. Le cache d'audit
//     n'est qu'une performance.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/ia_audit_cache_service.dart';

import 'support/store_refuseur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String kCle = 'ia_audit_cache_v1';

  late StoreRefuseur store;
  late IaAuditCacheService cache;

  setUp(() {
    store = installerStoreRefuseur();
    cache = IaAuditCacheService();
  });

  test('TG91 — writeCache() quand le magasin REFUSE : le refus est compté et '
      'signalé, la clé n\'est PAS sur le disque (aucun faux succès silencieux)',
      () async {
    store.refuser(<String>[kCle]);

    await cache.writeCache(
      nbPronosticsAvecResultat: 12,
      empreinteCohorte: 'empreinte-test',
      auditUtiliteGlobal: <String, dynamic>{'nbCourses': 12},
      auditCriteresVivants: null,
      auditCorrelations: null,
      auditParDiscipline: null,
    );

    final bool surDisque = store.contient(kCle);
    final int nbRefus = cache.nbRefusEcriture;
    final Object? err = cache.derniereErreurEcriture;

    // ignore: avoid_print
    print('[TG91] surDisque=$surDisque | nbRefusEcriture=$nbRefus | '
        'derniereErreur=${err != null}');

    // ★ 1. Le magasin a refusé : la clé ne doit pas être sur le disque.
    expect(surDisque, isFalse,
        reason: 'le magasin a refusé : la clé n\'est PAS sur le disque');

    // ★ 2. Le refus ne doit plus être muet : compté.
    expect(nbRefus, 1,
        reason: '★ TG91 : un refus d\'écriture du cache d\'audit doit être '
            'COMPTÉ (avant correctif : 0, refus muet)');

    // ★ 3. Et mémorisé, pour être observable par un diagnostic.
    expect(err, isNotNull,
        reason: '★ TG91 : la dernière erreur d\'écriture doit être conservée');

    // ★ 4. PIÈGE G6-E (mesuré) : `SharedPreferences` garde un CACHE STATIQUE,
    //      donc dans la même session `readCache()` relit la valeur refusée.
    //      C'est seulement APRÈS un redémarrage (cache statique vidé) que la
    //      lecture doit ne rien trouver — c'est la conséquence réelle du refus.
    simulerRedemarrage();
    final dynamic relu = await cache.readCache();
    expect(relu, isNull,
        reason: 'rien n\'a été écrit : après redémarrage, la lecture ne doit '
            'rien trouver (sinon le refus aurait été un faux succès durable)');
  });

  test('TG91-b — writeCache() quand le magasin ACCEPTE : la clé est écrite, '
      'aucun refus compté, le champ est relu (témoin négatif)', () async {
    // Aucun refus : le magasin accepte.
    await cache.writeCache(
      nbPronosticsAvecResultat: 12,
      empreinteCohorte: 'empreinte-test',
      auditUtiliteGlobal: <String, dynamic>{'nbCourses': 12},
      auditCriteresVivants: null,
      auditCorrelations: null,
      auditParDiscipline: null,
    );

    // ignore: avoid_print
    print('[TG91-b] surDisque=${store.contient(kCle)} | '
        'nbRefusEcriture=${cache.nbRefusEcriture} | '
        'derniereErreur=${cache.derniereErreurEcriture}');

    expect(store.contient(kCle), isTrue,
        reason: 'le magasin a accepté : la clé doit être écrite');
    expect(cache.nbRefusEcriture, 0,
        reason: 'aucun refus : le compteur doit rester à zéro');
    expect(cache.derniereErreurEcriture, isNull,
        reason: 'aucune erreur : le champ doit être remis à null');

    final dynamic relu = await cache.readCache();
    expect(relu, isNotNull,
        reason: 'le cache écrit doit être relisible');
  });
}
