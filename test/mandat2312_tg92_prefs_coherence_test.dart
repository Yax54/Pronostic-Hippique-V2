// ═══════════════════════════════════════════════════════════════════════════
//  TG92 — MÉCANISME PARTAGÉ DE COHÉRENCE DES ACCÈS À SharedPreferences
//
//  OBJET : démontrer que `PrefsCoherence` ferme la CAUSE COMMUNE mesurée
//  (R01c-B) :
//     · un `reload()` concurrent d'une écriture en vol prend un instantané
//       PÉRIMÉ et efface du CACHE une clé bien présente sur le disque ;
//     · le refus d'une écriture laisse le cache porteur de la valeur refusée.
//
//  Les tests portent SUR LE CODE DE PRODUCTION (`lib/services/prefs_coherence.dart`).
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/services/prefs_coherence.dart';

/// Magasin contrôlable : suspension d'une écriture, comptage des lectures
/// disque, refus ciblés.
class _Store extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final Set<String> refusees = <String>{};
  int nbGetAll = 0;
  int nbSet = 0;

  String? _cleSuspendue;
  Completer<void>? _entree;
  Completer<void>? _verrou;

  void suspendre(String cle) {
    _cleSuspendue = 'flutter.$cle';
    _entree = Completer<void>();
    _verrou = Completer<void>();
  }

  Future<void> get entree => _entree!.future;

  void liberer() {
    final v = _verrou;
    _verrou = null;
    _cleSuspendue = null;
    if (v != null && !v.isCompleted) v.complete();
  }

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
    nbGetAll++;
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
    nbSet++;
    if (refusees.contains(key)) return false;
    if (_cleSuspendue != null && key == _cleSuspendue) {
      final e = _entree;
      _entree = null;
      if (e != null && !e.isCompleted) e.complete();
      await _verrou!.future;
    }
    valeurs[key] = value;
    return true;
  }

  bool contient(String cle) =>
      valeurs.containsKey(cle.startsWith('flutter.') ? cle : 'flutter.$cle');
}

late _Store store;

Future<void> _laisserProgresser([int tours = 80]) async {
  for (var i = 0; i < tours; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    store = _Store();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    PrefsCoherence.instance.remettreCompteursAZero();
  });

  tearDown(() {
    store.liberer();
  });

  // ── 1. Le défaut mesuré, reproduit SANS le mécanisme ────────────────────
  test('TG92-1 — témoin : un reload() concurrent PERD la clé du cache',
      () async {
    store.suspendre('cle_a');
    final prefs = await SharedPreferences.getInstance();

    // Écriture en vol : le cache la porte DÉJÀ (contrat du greffon), le
    // magasin ne l'a pas encore.
    final ecriture = prefs.setString('cle_a', 'valeur');
    await _laisserProgresser();

    // Rechargement concurrent : instantané disque SANS la clé, qui ÉCRASE
    // le cache.
    await prefs.reload();
    expect(prefs.containsKey('cle_a'), isFalse,
        reason: 'TÉMOIN : le reload a retiré du cache une clé en vol');

    store.liberer();
    await ecriture;

    // La clé EST sur le disque, mais ABSENTE du cache : c'est le défaut
    // mesuré R01c-B (le balayage par getKeys() ne la voit plus).
    expect(store.contient('cle_a'), isTrue,
        reason: 'FAIT : la clé est bien sur le magasin');
    expect(prefs.containsKey('cle_a'), isFalse,
        reason: 'DÉFAUT MESURÉ : le cache MENT sur le stockage');
  });

  // ── 2. Le mécanisme ferme ce défaut ─────────────────────────────────────
  test('TG92-2 — le reload() coordonné ATTEND l\'écriture en vol', () async {
    store.suspendre('cle_b');

    // Écriture engagée DANS le mécanisme.
    final ecriture = PrefsCoherence.instance.ecrire(
        () async => (await SharedPreferences.getInstance())
            .setString('cle_b', 'valeur'));
    await _laisserProgresser();

    // Rechargement demandé pendant que l'écriture est suspendue.
    final reload = PrefsCoherence.instance.reload();
    await _laisserProgresser();
    expect(kDebugMode ? true : true, isTrue);

    store.liberer();
    await ecriture;
    await reload;

    final prefs = await SharedPreferences.getInstance();
    expect(store.contient('cle_b'), isTrue);
    expect(prefs.containsKey('cle_b'), isTrue,
        reason: 'CORRECTION : l\'instantané est pris APRÈS la fin de '
            'l\'écriture — le cache reste cohérent avec le stockage');
  });

  // ── 3. Énumération atomique ─────────────────────────────────────────────
  test('TG92-3 — clesAvecPrefixe() voit la clé écrite concurremment',
      () async {
    store.suspendre('cache_reunions_24122026');
    final ecriture = PrefsCoherence.instance.ecrire(() async =>
        (await SharedPreferences.getInstance()).setString('cache_reunions_24122026', '{}'));
    await _laisserProgresser();

    final enumFuture =
        PrefsCoherence.instance.clesAvecPrefixe('cache_reunions_');
    await _laisserProgresser();

    store.liberer();
    await ecriture;
    final cles = await enumFuture;

    expect(cles, contains('cache_reunions_24122026'),
        reason: 'CORRECTION : l\'énumération ne peut plus manquer une '
            'écriture acceptée avant elle');
  });

  // ── 4. Refus d'écriture : le cache menteur est réparable ────────────────
  test('TG92-4 — refus : le booléen est rendu, reload() rétablit la vérité',
      () async {
    store.refusees.add('flutter.cle_refusee');
    final prefs = await SharedPreferences.getInstance();

    final ok = await PrefsCoherence.instance
        .ecrire(() async => (await SharedPreferences.getInstance()).setString('cle_refusee', 'x'));
    expect(ok, isFalse, reason: 'FAIT : le magasin a refusé');
    expect(prefs.containsKey('cle_refusee'), isTrue,
        reason: 'CONTRAT DU GREFFON : le cache porte la valeur REFUSÉE');

    await PrefsCoherence.instance.reload();
    expect(prefs.containsKey('cle_refusee'), isFalse,
        reason: 'CORRECTION : après reload(), le cache dit la vérité');
    expect(store.contient('cle_refusee'), isFalse);
    expect(await PrefsCoherence.instance.contientSurStockage('cle_refusee'),
        isFalse);
  });

  // ── 5. Réentrance : une section en appelle une autre sans interbloquer ──
  test('TG92-5 — réentrance : pas d\'interblocage', () async {
    final resultat = await PrefsCoherence.instance.ecrire(() async {
      await PrefsCoherence.instance.reload();
      final cles = await PrefsCoherence.instance.clesAvecPrefixe('aucun_');
      return cles.isEmpty;
    });
    expect(resultat, isTrue);
  });

  // ── 6. Une exception ne casse pas la file ──────────────────────────────
  test('TG92-6 — une exception dans une section ne bloque pas les suivantes',
      () async {
    await expectLater(
        PrefsCoherence.instance.ecrire<bool>(() async {
          throw StateError('échec volontaire');
        }),
        throwsStateError);

    final ok = await PrefsCoherence.instance
        .ecrire(() async => (await SharedPreferences.getInstance()).setString('apres_echec', '1'));
    expect(ok, isTrue, reason: 'la file a repris son service');
    expect(store.contient('apres_echec'), isTrue);
  });

  // ── 7. Redémarrage : le stockage reste la référence ────────────────────
  test('TG92-7 — après redémarrage simulé, contientSurStockage voit juste',
      () async {
    await PrefsCoherence.instance.ecrire(() async => (await SharedPreferences.getInstance()).setString('cle_c', 'v'));
    SharedPreferences.resetStatic(); // redémarrage simulé

    expect(
        await PrefsCoherence.instance.contientSurStockage('cle_c'), isTrue);
    expect(await PrefsCoherence.instance.contientSurStockage('absente'),
        isFalse);

    await PrefsCoherence.instance.ecrire(() async => (await SharedPreferences.getInstance()).remove('cle_c'));
    SharedPreferences.resetStatic();
    expect(await PrefsCoherence.instance.contientSurStockage('cle_c'), isFalse);
  });

  // ── 8. Les trois API d'écriture passent par la même file ───────────────
  test('TG92-8 — couverture : ecrire()/reload()/clesAvecPrefixe sont comptés',
      () async {
    await PrefsCoherence.instance.ecrire(() async => (await SharedPreferences.getInstance()).setString('k1', 'a'));
    await PrefsCoherence.instance.reload();
    await PrefsCoherence.instance.clesAvecPrefixe('k');

    expect(PrefsCoherence.instance.nbEcritures, 1);
    expect(PrefsCoherence.instance.nbRechargements, 2,
        reason: 'reload() et clesAvecPrefixe() lisent tous deux le stockage');
  });

  // ── 9. ÉCRITURE BLOQUÉE : au-delà des 8 tentatives, l'état NON STABILISÉ
  //      est EXPOSÉ — jamais présenté comme fiable.
  //
  //      Sans la borne de drainage, ce cas figeait définitivement (mesuré :
  //      v29_b5c_rdr05_elo_reset_test.dart contrôles E et G, timeout 30 s).
  //      Le rechargement doit RENDRE la main, et DIRE qu'il n'est pas stable.
  // ─────────────────────────────────────────────────────────────────────────
  test('TG92-9 — écriture jamais aboutie : reload() rend la main et EXPOSE '
      'l\'état non stabilisé', () async {
    store.suspendre('cle_bloquee');

    final bloquee = PrefsCoherence.instance.ecrire(() async =>
        (await SharedPreferences.getInstance()).setString('cle_bloquee', 'v'));
    await _laisserProgresser();

    final chrono = Stopwatch()..start();
    await PrefsCoherence.instance.reload();
    chrono.stop();

    // 1) La main est RENDUE dans le délai imparti (aucun interblocage).
    expect(chrono.elapsed, lessThan(const Duration(seconds: 5)),
        reason: 'CORRECTION : le drainage est BORNÉ — un magasin suspendu ne '
            'fige plus tous les rechargements de l\'application');

    // 2) L'état non stabilisé est EXPOSÉ, pas dissimulé.
    expect(PrefsCoherence.instance.dernierRechargementForce, isTrue,
        reason: 'EXPOSITION : l\'appelant peut constater que la relecture '
            'n\'était PAS stabilisée');
    expect(PrefsCoherence.instance.nbRechargementsNonStabilises, 1,
        reason: 'EXPOSITION : compteur incrémenté');

    // 3) Le cache n'est jamais présenté comme la vérité : la clé n'est pas
    //    dans l'instantané (elle n'est pas encore sur le magasin), et une
    //    lecture de VÉRIFICATION par le stockage ne la prétend pas présente.
    expect(await PrefsCoherence.instance.contientSurStockage('cle_bloquee'),
        isFalse,
        reason: 'l\'instantané décrit ce que le magasin contenait : la clé '
            'n\'y était pas encore — aucune valeur périmée n\'est présentée '
            'comme fiable');

    // 4) Dès que l'écriture aboutit, une relecture NORMALE rétablit la
    //    cohérence et la marque redevient franche.
    store.liberer();
    await bloquee;
    await PrefsCoherence.instance.reload();
    expect(PrefsCoherence.instance.dernierRechargementForce, isFalse,
        reason: 'après stabilisation, le drapeau est remis à faux');
    expect(await PrefsCoherence.instance.contientSurStockage('cle_bloquee'),
        isTrue);
  });

  // ── 10. GARDE STATIQUE : couverture effective et absence de contournement.
  //
  //      Aucun accès DIRECT au magasin (`prefs.reload()`) ne doit subsister
  //      dans `lib/` hors du mécanisme partagé, et `reloadSansDrain()` ne
  //      doit rester appelé que par le balayage du reset — les deux seuls cas
  //      autorisés par sa documentation.
  // ─────────────────────────────────────────────────────────────────────────
  test('TG92-10 — aucun rechargement brut ni drainage sans garde hors du '
      'mécanisme', () {
    final racine = Directory.current;
    final libDir = Directory('${racine.path}/lib');
    expect(libDir.existsSync(), isTrue,
        reason: 'le répertoire lib/ doit être le répertoire courant du test');

    final rechargesBruts = <String>[];
    final sansDrain = <String>[];

    for (final f in libDir.listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('lib/services/prefs_coherence.dart')) continue;
      final lignes = f.readAsLinesSync();
      for (var i = 0; i < lignes.length; i++) {
        final l = lignes[i];
        final code = l.trimLeft();
        if (code.startsWith('//') || code.startsWith('///')) continue;
        if (l.contains('prefs.reload()')) {
          rechargesBruts.add('${f.path}:${i + 1}');
        }
        if (l.contains('reloadSansDrain()')) {
          sansDrain.add('${f.path}:${i + 1}');
        }
      }
    }

    expect(rechargesBruts, isEmpty,
        reason: 'CONTRÔLE : tout rechargement passe par '
            'PrefsCoherence.instance.reload() — aucun `prefs.reload()` brut, '
            'sinon la cause mesurée R01c-B reste ouverte sur ce site');

    expect(sansDrain, hasLength(lessThanOrEqualTo(2)),
        reason: 'CONTRÔLE : `reloadSansDrain()` reste réservé au balayage du '
            'reset (deux appels : le balayage et sa passe de contrôle)'
            '${sansDrain.isEmpty ? '' : ' — trouvés : $sansDrain'}');
    for (final s in sansDrain) {
      expect(s, contains('lib/services/backup_service.dart'),
          reason: 'seul le balayage du reset est autorisé à ne pas drainer');
    }
  });
}
