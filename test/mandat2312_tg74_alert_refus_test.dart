// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT EXHAUSTIF 23/12 — TG74 : `AlertService` (9 sites non consommés)
//
//  FAMILLE : « écriture dont le booléen de retour est jeté »
//           (TG69 → TG73).
//
//  QUESTION TRANCHÉE PAR L'EXÉCUTION
//  ─────────────────────────────────
//  `AlertService._ecrireProtege()` rend un `bool` fiable (false sur exception
//  ou reset), mais les écritures des favoris (`hippique_favorites_v1`) et des
//  notifications Conseil IA (`conseil_ia_notifies_v1` + `_date` +
//  `conseil_ia_resume_date`) JETAIENT le booléen de `setString` /
//  `setStringList`. Un magasin qui REFUSE (false, sans lever) était donc
//  indiscernable d'un succès.
//
//  ⚠️ AUCUNE formule, aucun seuil, aucun poids n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';

import 'support/store_refuseur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String kFavorites = 'hippique_favorites_v1';

  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur();
  });

  test('TG74 — ajouterFavoriPourWorker() quand le magasin REFUSE : le refus '
      'devient visible (booléen false + erreur mémorisée)', () async {
    store.refuser(<String>[kFavorites]);

    final svc = AlertService.instance;
    await svc.ajouterFavoriPourWorker(
      numR: 1,
      numC: 1,
      nomCourse: 'TG74 course',
      hippodrome: 'VINCENNES-TG74',
      scoreIA: 80.0,
      heure: '14:00',
    );

    final bool surDisque = store.contient(kFavorites);

    // ignore: avoid_print
    print('[TG74] surDisque=$surDisque | '
        'erreur=${svc.derniereErreurEcriture}');

    // 1. Le magasin a refusé : rien n'est sur le disque.
    expect(surDisque, isFalse,
        reason: '★ TG74 : la clé ne doit pas être présente sur le disque');

    // ★ 2. Le refus est MÉMORISÉ (observable au diagnostic).
    //     Sans le correctif, l'action ne levait pas → `_executerEcriture`
    //     rendait `true` et `derniereErreurEcriture` restait nul.
    expect(svc.derniereErreurEcriture, isNotNull,
        reason: '★ TG74 : le refus doit être mémorisé');

    // ★ 3. Après redémarrage simulé, la clé reste absente du disque.
    simulerRedemarrage();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(kFavorites), isNull,
        reason: '★ TG74 : la clé reste absente du disque');
  });
}
