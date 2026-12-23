// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — INSTRUCTION DU SILENCE DU BOOLÉEN DANS `transaction_globale`
//
//  QUESTION TRANCHÉE PAR L'EXÉCUTION
//  ─────────────────────────────────
//  `TransactionGlobale.annuler()` réécrit SharedPreferences via
//  `_magasin.ecrire()`, qui ne rend rien (`Future<void>`) : le booléen de
//  `prefs.setString` / `setStringList` / `setInt` … est JETÉ.
//
//  Si le support refuse une écriture SANS lever d'exception (`return false`),
//  le retour arrière annonce-t-il `reussie: true` alors que l'état n'est PAS
//  celui de l'instantané ?
//
//  MONTAGE
//  ────────
//  Store `_StoreRefuse` en mémoire : tout `getAll`/`setValue` réussit SAUF une
//  clé choisie, refusée par retour `false` (aucune exception). L'instantané est
//  capturé quand la clé porte une valeur connue ; ensuite la clé est modifiée
//  puis `annuler()` est rejoué.
//
//  ⚠️ AUCUNE formule, aucun seuil, aucun poids, aucune règle IA n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/transaction_globale.dart';

/// Store en mémoire qui REFUSE (retour `false`, sans exception) l'écriture
/// d'une clé désignée.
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
      for (final MapEntry<String, Object> e in valeurs.entries)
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

const String kCleTest = 'tg67_cle_test';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;
  late _StoreRefuse store;

  setUpAll(() {
    sqfliteFfiInit();
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
  });

  tearDownAll(() {
    PontElo.instance.fermer();
  });

  setUp(() async {
    store = _StoreRefuse();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    racine = await Directory.systemTemp.createTemp('tg67_');
    final dossierBase = '${racine.path}/base';
    await Directory(dossierBase).create(recursive: true);
    depot = DepotSqlite(
      chemin: '$dossierBase/pronostic.db',
      fabrique: databaseFactoryFfi,
    );
    await depot.ouvrir();

  });

  tearDown(() async {
    await depot.fermer();
    if (await racine.exists()) await racine.delete(recursive: true);
  });

  test('TG67 — annuler() avec un support qui REFUSE l\'écriture (retour false, '
      'sans exception) : le retour arrière ne doit PAS annoncer reussie:true '
      'en laissant la clé à sa valeur modifiée', () async {
    // 1. État de départ.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kCleTest, 'VALEUR_INSTANTANE');

    final tg = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    await Directory('${racine.path}/temp').create(recursive: true);

    // 2. Instantané capturé avec la valeur de départ.
    final instantane = await tg.capturer(
      nom: 'tg67',
      supports: const <String>{'prefs_complet'},
    );

    // 3. La clé change (la transaction « a écrit »).
    await prefs.setString(kCleTest, 'VALEUR_MODIFIEE');
    expect(prefs.getString(kCleTest), 'VALEUR_MODIFIEE');

    // 4. Le support refuse désormais l'écriture de CETTE clé (retour false).
    store.refusees.add('flutter.$kCleTest');

    // 5. Retour arrière.
    final ResultatAnnulation res = await tg.annuler(instantane);

    // ignore: avoid_print
    print('[TG67] reussie=${res.reussie} | erreur=${res.erreur} | '
        'prefsEcrites=${res.prefsEcrites} | '
        'valeur disque=${store.valeurs['flutter.$kCleTest']}');

    // ★ L'ASSERTION QUI MESURE LE DÉFAUT :
    //   la clé n'a PAS été rétablie ; un `reussie: true` serait donc un FAUX
    //   SUCCÈS — exactement le comportement qu'ARB-39/ARB-43 interdisent.
    final bool cleeRetablie =
        store.valeurs['flutter.$kCleTest'] == 'VALEUR_INSTANTANE';
    expect(cleeRetablie, isFalse,
        reason: 'le support a refusé : la clé reste modifiée');

    expect(res.reussie, isFalse,
        reason: '★ TG67 : un retour arrière dont une écriture a été REFUSÉE '
            'ne peut pas annoncer reussie:true (faux succès)');
  });
}
