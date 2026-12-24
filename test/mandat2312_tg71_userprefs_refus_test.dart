// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT EXHAUSTIF 23/12 — TG71 : `IaUserPrefsService._sauvegarder()`
//
//  FAMILLE : « _sauvegarder() de service rend void — booléen jeté »
//           (comme TG69, TG70).
//
//  QUESTION TRANCHÉE PAR L'EXÉCUTION
//  ─────────────────────────────────
//  `_sauvegarder()` (ia_user_prefs_service.dart:171-177) jette le booléen de
//  `sp.setString`. `analyserDepuisParis()` mute `_prefs` puis l'appelle.
//  Si le magasin REFUSE (retour `false`, sans exception), les préférences
//  recalculées sont-elles annoncées en RAM alors qu'elles ne sont pas
//  persistées ?
//
//  ⚠️ AUCUNE formule, aucun seuil, aucun poids n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';

import 'support/store_refuseur.dart';

/// Faux TrackedCourse pour `analyserDepuisParis` (accès duck-typing, même
/// forme que `test/v23_b5c_reset_user_prefs_test.dart`).
class _FauxTracked {
  _FauxTracked(
      this.typePari, this.hippodrome, this.miseEngagee, this.heureDepart);
  final String typePari;
  final String hippodrome;
  final double miseEngagee;
  final DateTime heureDepart;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final svc = IaUserPrefsService.instance;
  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur();
    svc.viderMemoirePourResetComplet();
  });

  tearDown(() {
    svc.viderMemoirePourResetComplet();
  });

  test('TG71 — analyserDepuisParis() quand le magasin REFUSE l\'écriture : '
      'les préférences restaurées en RAM ne sont pas persistées et le refus '
      'est invisible', () async {
    // Le magasin refuse la clé des préférences utilisateur.
    store.refuser(<String>['ia_user_prefs_v1']);

    final int nbAvant = svc.prefs.misesUtilisees.length;
    final int typesAvant = svc.prefs.frequenceParType.length;

    // ★ Course FACTICE : sans elle la mutation serait invisible (0 → 0) et la
    //   contre-épreuve ne discriminerait pas. Avec elle, AVANT le correctif on
    //   mesurait misesApres=1 en RAM et surDisque=false (perte silencieuse) ;
    //   APRÈS le correctif la mémoire est restaurée à l'état disque.
    await svc.analyserDepuisParis(<dynamic>[
      _FauxTracked('Quinté+', 'VINCENNES-TG71', 12.5, DateTime(2026, 12, 23, 14)),
    ]);

    final bool surDisque = store.contient('ia_user_prefs_v1');
    final int nbApres = svc.prefs.misesUtilisees.length;
    final int typesApres = svc.prefs.frequenceParType.length;

    // ignore: avoid_print
    print('[TG71] misesAvant=$nbAvant | misesApres=$nbApres | '
        'typesAvant=$typesAvant | typesApres=$typesApres | '
        'surDisque=$surDisque | refusees=${svc.nbRefuseesStockage}');

    // 1. Le magasin a refusé : rien n'est sur le disque.
    expect(surDisque, isFalse);

    // ★ 2. RAM = disque : la mutation refusée n'est PAS laissée en mémoire.
    expect(nbApres, nbAvant,
        reason: '★ TG71 : la RAM doit être restaurée à l\'état du disque');
    expect(typesApres, typesAvant,
        reason: '★ TG71 : aucun type favori fantôme après refus');

    // ★ 3. Le refus doit être COMPTÉ et OBSERVABLE (ajouté par le correctif).
    expect(svc.nbRefuseesStockage, 1,
        reason: '★ TG71 : un refus d\'écriture doit être compté');

    // ★ 4. Après redémarrage simulé, la relecture du disque ne trompe pas.
    svc.viderMemoirePourResetComplet();
    simulerRedemarrage();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('ia_user_prefs_v1'), isNull,
        reason: '★ TG71 : la clé reste absente du disque');
  });
}
