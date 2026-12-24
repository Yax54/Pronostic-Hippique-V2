// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 (audit exhaustif) — TG69 : `PronosticResultatsRepository`
//
//  PRIORITÉ 1 — intégrité financière / résultats officiels / tickets / gains.
//
//  QUESTION TRANCHÉE PAR L'EXÉCUTION
//  ─────────────────────────────────
//  `_sauvegarder()` (pronostic_resultats_repository.dart:82-91) exécute
//  `await prefs.setString(...)` sans consulter le booléen, et `ajouterOuRemplacer()`
//  ne rend rien (`Future<void>`). Si le magasin REFUSE l'écriture (retour
//  `false`, SANS exception), le résultat est-il :
//     • ajouté en RAM, donc visible ;
//     • absent du disque, donc perdu au redémarrage ;
//     • sans aucun signalement à l'appelant ?
//
//  MONTAGE
//  ────────
//  Store en mémoire qui rend `false` (sans lever) pour la clé du repository.
//  On ajoute un résultat, on constate la RAM, puis on simule un redémarrage
//  (`viderMemoirePourResetComplet()` = mémoire vidée, disque intact, puis
//  `charger()`). Ce que le disque ne portait pas disparaît.
//
//  ⚠️ AUCUNE formule, aucun seuil, aucun poids, aucune règle IA n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/models/pronostic_resultat_utilisateur.dart';
import 'package:pronostic_hippique/services/pronostic_resultats_repository.dart';

/// Store en mémoire qui REFUSE (retour `false`, sans lever) les clés listées.
class _StoreRefuse extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final Set<String> refusees = <String>{};

  @override
  Future<bool> clear() async {
    valeurs.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    final String prefix = parameters.filter.prefix;
    return <String, Object>{
      for (final e in valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    if (refusees.contains(key)) return false;
    valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (refusees.contains(key)) return false;
    valeurs[key] = value;
    return true;
  }
}

PronosticResultatUtilisateur _item(String courseKey) =>
    PronosticResultatUtilisateur(
      courseKey: courseKey,
      dateCourse: DateTime(2026, 1, 1),
      typePari: 'Simple',
      predictionIA: const <String>['1', '2', '3'],
      arriveePMUComplete: const <String>['1', '2', '3'],
      gagnant: true,
      ordreExact: false,
      nbTrouves: 3,
      nbRequis: 3,
      source: 'programme',
      utilisableStatsUtilisateur: true,
      utilisableApprentissage: true,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final repo = PronosticResultatsRepository.instance;
  late _StoreRefuse store;

  setUp(() {
    store = _StoreRefuse();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    repo.viderMemoirePourResetComplet();
  });

  tearDown(() {
    repo.viderMemoirePourResetComplet();
  });

  test('TG69 — ajouterOuRemplacer() quand le magasin REFUSE l\'écriture '
      '(retour false, sans exception) : RAM remise à l\'état du disque, '
      'compteur de refus incrémenté, aucune donnée fantôme', () async {
    const String cle = PronosticResultatsRepository.storageKey;

    // Le magasin refuse l'écriture de la clé du repository.
    store.refusees.add('flutter.$cle');

    await repo.ajouterOuRemplacer(_item('R1C1_01012026'));

    // ignore: avoid_print
    print('[TG69] tous=${repo.tous.length} | '
        'nbRefuseesStockage=${repo.nbRefuseesStockage} | '
        'surDisque=${store.valeurs.containsKey('flutter.$cle')}');

    // ★ 1. La RAM ne doit PAS prétendre que la donnée est enregistrée :
    //      elle est remise à l'état d'avant la mutation, qui est celui du
    //      disque. (AVANT correction : tous=1 alors que surDisque=false.)
    expect(repo.tous, isEmpty,
        reason: '★ TG69 : après un refus d\'écriture, la RAM doit refléter le '
            'disque (aucun résultat fantôme)');

    // ★ 2. Le refus est COMPTÉ et OBSERVABLE — plus de silence.
    expect(repo.nbRefuseesStockage, 1,
        reason: '★ TG69 : un refus d\'écriture doit être compté');

    // ★ 3. Le disque reste vierge de la clé.
    expect(store.valeurs.containsKey('flutter.$cle'), isFalse,
        reason: 'le magasin a refusé : la clé n\'est PAS sur le disque');

    // ★ 4. Redémarrage simulé : la mémoire rechargée depuis le disque est
    //      coherente avec ce qu'elle annonçait (0).
    repo.viderMemoirePourResetComplet();
    SharedPreferences.resetStatic();
    await repo.charger();
    expect(repo.tous.length, 0,
        reason: '★ TG69 : la relecture confirme 0 — RAM et disque concordent');

    // ★ 5. Un second ajout, cette fois accepté, redevient possible et persiste.
    store.refusees.remove('flutter.$cle');
    await repo.ajouterOuRemplacer(_item('R2C1_01012026'));
    repo.viderMemoirePourResetComplet();
    SharedPreferences.resetStatic();
    await repo.charger();
    expect(repo.tous.length, 1,
        reason: '★ TG69 : après levée du refus, l\'écriture persiste');
  });
}
