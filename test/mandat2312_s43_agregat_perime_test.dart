// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — §4.3 : AGRÉGAT PÉRIMÉ IMPOSSIBLE À RÉPARER
//
//  CE QUI EST MESURÉ ICI, ET RIEN DE PLUS
//  ───────────────────────────────────────
//    T1  ventilation valide + agrégat périmé + RÉPARATION REFUSÉE (retrait OK)
//        ⇒ le consommateur ne sert PAS la valeur périmée et ne sert PAS 0 :
//          `nbStatsTypes` est le comptage depuis la VENTILATION autoritaire.
//    T2  RÉPARATION REFUSÉE + SUPPRESSION REFUSÉE ⇒ divergence signalée,
//        pas de faux zéro, pas de valeur périmée présentée comme valide.
//    T3  aucune source fiable (agrégat périmé, ventilation illisible)
//        ⇒ la donnée est déclarée INDISPONIBLE (`null`), jamais 0.
//    T4  réparation ultérieure RÉUSSIE ⇒ `agregatReconciliationEchouee` ET
//        `paireStatsDivergente` retombent (état courant, pas historique).
//    T5  reset ⇒ indicateurs remis à zéro, aucun résidu.
//    T6  rechargements successifs ⇒ idempotence (aucune écriture au 2ᵉ).
//    T7  consommateurs réels : `statsParType` (écran IA) reste la source
//        autoritaire ; `obtenirInfos().nbStatsTypes` n'est pas la valeur périmée.
//    T8  absence de faux zéro dans l'état périmé-retiré.
//
//  ⚠️ AUCUNE formule, aucun seuil, aucun poids, aucune règle IA n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

import 'support/double_canal_file_notifs.dart';

const String kAgregat = 'ia_stats_types_v1';
const String kVentilation = 'ia_stats_types_sources_v1';

class _Store extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final List<String> journal = <String>[];
  final Set<String> refusees = <String>{};
  final Set<String> refuseesEcriture = <String>{};
  final Set<String> refuseesRetrait = <String>{};

  @override
  Future<bool> clear() async {
    journal.add('CLEAR');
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
    journal.add('REM $key');
    if (refusees.contains(key) || refuseesRetrait.contains(key)) return false;
    valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    journal.add('SET $key');
    if (refusees.contains(key)) return false;
    if (refuseesEcriture.contains(key)) return false;
    valeurs[key] = value;
    return true;
  }
}

// ignore: library_private_types_in_public_api
late _Store store;

void installer() {
  store = _Store();
  SharedPreferencesStorePlatform.instance = store;
  SharedPreferences.resetStatic();
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
}

Map<String, dynamic> _e(String type, bool ok, double gain, String cle) =>
    <String, dynamic>{
      'typePari': type,
      'isCorrect': ok,
      'gainNet': gain,
      'cleIdentite': cle,
    };

Future<void> _vierge(IaMemoryService svc) async {
  installer();
  svc.resetPourTest();
  await svc.recharger();
}

StatsTypePari? _stat(IaMemoryService svc, String type) {
  for (final StatsTypePari s in svc.statsParType) {
    if (s.typePari == type) return s;
  }
  return null;
}

({int nj, double gn}) _sommeVentilee(String type) {
  final Object? brut = store.valeurs['flutter.$kVentilation'];
  if (brut is! String) return (nj: 0, gn: 0.0);
  final Map<String, dynamic> racine = json.decode(brut) as Map<String, dynamic>;
  final Map<String, dynamic> sources =
      (racine['sources'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  int nj = 0;
  double gn = 0.0;
  for (final dynamic liste in sources.values) {
    for (final dynamic e in (liste as List<dynamic>)) {
      final Map<String, dynamic> m = e as Map<String, dynamic>;
      if (m['tp'] != type) continue;
      nj += 1;
      gn += (m['gn'] as num).toDouble();
    }
  }
  return (nj: nj, gn: gn);
}

StatsTypePari? _agregatDisque(String type) {
  final Object? brut = store.valeurs['flutter.$kAgregat'];
  final List<String> lignes =
      brut is List ? brut.map((e) => '$e').toList() : <String>[];
  for (final String s in lignes) {
    final StatsTypePari p =
        StatsTypePari.fromJson(json.decode(s) as Map<String, dynamic>);
    if (p.typePari == type) return p;
  }
  return null;
}

/// Prépare une PAIRE DIVERGENTE : ventilation valide à −6 €, agrégat à +4 €.
Future<void> _paireDivergente(IaMemoryService svc) async {
  await _vierge(svc);
  await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
    _e('Simple Gagnant', true, 4.0, 'profil:p1'),
  ], source: 'profil');
  final Object? agrAncien = store.valeurs['flutter.$kAgregat'];
  await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
    _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
  ], source: 'suivi_ia');
  store.valeurs['flutter.$kAgregat'] = agrAncien!;
  SharedPreferences.resetStatic();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final IaMemoryService svc = IaMemoryService.instance;

  // ═══════════════════════════════════════════════════════════════════════
  //  T1 — VENTILATION VALIDE, AGRÉGAT PÉRIMÉ, RÉPARATION REFUSÉE (retrait OK)
  // ═══════════════════════════════════════════════════════════════════════
  test('T1 — réparation refusée (retrait OK) : nbStatsTypes vient de la '
      'VENTILATION autoritaire, jamais de la valeur périmée ni de 0',
      () async {
    await _paireDivergente(svc);
    store.refuseesEcriture.add('flutter.$kAgregat');
    svc.resetPourTest();
    await svc.recharger();

    final BackupInfo info = await BackupService.instance.obtenirInfos();
    // ignore: avoid_print
    print('[T1] nbStatsTypes=${info.nbStatsTypes} | statsParType='
        '${svc.statsParType.length} | anomalies=${info.anomaliesLecture}');

    expect(info.nbStatsTypes, 1,
        reason: '★ T1 : comptage servi depuis la ventilation (1 type)');
    expect(info.nbStatsTypes, isNot(0),
        reason: '★ T1 : aucun faux zéro');
    expect(info.nbStatsTypes, svc.statsParType.length,
        reason: '★ T1 : cohérent avec la source autoritaire');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9),
        reason: '★ T1 : la RAM reste la ventilation autoritaire (−6 €)');
    expect(info.aAnomalieLecture, isTrue,
        reason: '★ T1 : l\'anomalie reste remontée');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T2 — RÉPARATION REFUSÉE + SUPPRESSION REFUSÉE
  // ═══════════════════════════════════════════════════════════════════════
  test('T2 — réparation ET suppression refusées : divergence signalée, '
      'ni valeur périmée ni faux zéro servis', () async {
    await _paireDivergente(svc);
    store.refusees.add('flutter.$kAgregat');
    svc.resetPourTest();
    await svc.recharger();

    expect(svc.paireStatsDivergente, isTrue,
        reason: '★ T2 : divergence explicitement POSÉE');
    expect(svc.agregatReconciliationEchouee, isTrue);

    final BackupInfo info = await BackupService.instance.obtenirInfos();
    // ignore: avoid_print
    print('[T2] nbStatsTypes=${info.nbStatsTypes} divergent='
        '${svc.paireStatsDivergente} echec=${svc.agregatReconciliationEchouee} '
        '| agrégat disque=${_agregatDisque('Simple Gagnant')?.gainNet}');

    expect(info.nbStatsTypes, 1,
        reason: '★ T2 : servi depuis la ventilation, PAS depuis l\'agrégat '
            'périmé');
    expect(info.nbStatsTypes, isNot(0),
        reason: '★ T2 : aucun faux zéro');
    expect(
        info.anomaliesLecture.any((a) => a.contains('PÉRIMÉ')), isTrue,
        reason: '★ T2 : l\'anomalie « agrégat PÉRIMÉ » est remontée');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9),
        reason: '★ T2 : la mémoire reste juste');
    // L'agrégat périmé est toujours sur le disque (suppression refusée) —
    // il n'est simplement plus servi comme une valeur valide.
    expect(_agregatDisque('Simple Gagnant')!.gainNet, closeTo(4.0, 1e-9),
        reason: '★ T2 : la valeur périmée existe sur disque mais n\'est pas '
            'présentée comme valide');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T3 — AUCUNE SOURCE FIABLE ⇒ INDISPONIBLE (null), jamais 0
  // ═══════════════════════════════════════════════════════════════════════
  test('T3 — agrégat périmé ET aucune ventilation valide : la donnée est '
      'déclarée INDISPONIBLE (null), pas remplacée par un zéro', () async {
    await _paireDivergente(svc);
    // Divergence posée en session (réparation + suppression refusées).
    store.refusees.add('flutter.$kAgregat');
    svc.resetPourTest();
    await svc.recharger();
    expect(svc.paireStatsDivergente, isTrue);

    // ⚠️ Le cas « aucune source fiable » est un état de SESSION : l'agrégat a
    //    été identifié PÉRIMÉ (réparation et retrait refusés) et la ventilation
    //    devient ensuite illisible. On relit donc par `recharger()` SANS reset
    //    de simulation (qui, comme un redémarrage, repart d'indicateurs nuls).
    store.valeurs['flutter.$kVentilation'] = '{"v":1,"sources":{';
    store.refusees.clear();
    await svc.recharger();

    // ignore: avoid_print
    print('[T3] ventilationValide=${svc.statsDepuisVentilationValide} | '
        'divergent=${svc.paireStatsDivergente}');
    expect(svc.statsDepuisVentilationValide, isFalse,
        reason: '★ T3 : aucune ventilation exploitable');

    final BackupInfo info = await BackupService.instance.obtenirInfos();
    // ignore: avoid_print
    print('[T3] nbStatsTypes=${info.nbStatsTypes} anomalies='
        '${info.anomaliesLecture}');
    expect(info.nbStatsTypes, isNull,
        reason: '★ T3 : donnée INDISPONIBLE (null), jamais un zéro fictif');
    expect(
        info.anomaliesLecture.any((a) => a.contains('INDISPONIBLE')), isTrue,
        reason: '★ T3 : l\'indisponibilité est motivée au consommateur');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T4 — RÉPARATION ULTÉRIEURE RÉUSSIE ⇒ indicateurs obsolètes disparus
  // ═══════════════════════════════════════════════════════════════════════
  test('T4 — après une réparation RÉUSSIE, agregatReconciliationEchouee et '
      'paireStatsDivergente retombent (état courant, pas historique)', () async {
    await _paireDivergente(svc);
    store.refuseesEcriture.add('flutter.$kAgregat');
    svc.resetPourTest();
    await svc.recharger();

    expect(svc.agregatReconciliationEchouee, isTrue,
        reason: 'première tentative : échec signalé');
    expect(store.valeurs['flutter.$kAgregat'], isNull,
        reason: 'agrégat périmé retiré');

    // Réparation suivante : plus aucun refus ⇒ l'écriture réussit.
    store.refuseesEcriture.clear();
    svc.resetPourTest();
    await svc.recharger();

    // ignore: avoid_print
    print('[T4] après réparation → divergent=${svc.paireStatsDivergente} '
        'echec=${svc.agregatReconciliationEchouee} | agrégat='
        '${_agregatDisque('Simple Gagnant')?.gainNet}');

    expect(svc.agregatReconciliationEchouee, isFalse,
        reason: '★ T4 : l\'échec est OBSOLÈTE après une réparation vérifiée');
    expect(svc.paireStatsDivergente, isFalse,
        reason: '★ T4 : plus aucune divergence');
    expect(_agregatDisque('Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9),
        reason: '★ T4 : agrégat réparé depuis la ventilation');

    final BackupInfo info = await BackupService.instance.obtenirInfos();
    expect(info.aAnomalieLecture, isFalse,
        reason: '★ T4 : plus aucune anomalie au consommateur');
    expect(info.nbStatsTypes, 1);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T5 — RESET ⇒ aucun résidu d'indicateur
  // ═══════════════════════════════════════════════════════════════════════
  test('T5 — un reset efface les indicateurs et l\'état de source autoritaire',
      () async {
    await _paireDivergente(svc);
    store.refusees.add('flutter.$kAgregat');
    svc.resetPourTest();
    await svc.recharger();
    expect(svc.paireStatsDivergente, isTrue);

    svc.resetPourTest();
    expect(svc.paireStatsDivergente, isFalse);
    expect(svc.agregatReconciliationEchouee, isFalse);
    expect(svc.statsDepuisVentilationValide, isFalse,
        reason: '★ T5 : aucune source autoritaire après reset');

    // Une base vierge ne doit pas produire d'anomalie ni de faux null.
    store.valeurs.clear();
    store.refusees.clear();
    SharedPreferences.resetStatic();
    svc.resetPourTest();
    await svc.recharger();

    final BackupInfo info = await BackupService.instance.obtenirInfos();
    expect(info.nbStatsTypes, 0,
        reason: '★ T5 : base réellement vide ⇒ 0 est le VRAI zéro');
    expect(info.aAnomalieLecture, isFalse,
        reason: '★ T5 : aucun résidu d\'anomalie après reset');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T6 — RECHARGEMENTS SUCCESSIFS ⇒ idempotence
  // ═══════════════════════════════════════════════════════════════════════
  test('T6 — après réparation, des rechargements successifs n\'écrivent RIEN',
      () async {
    await _paireDivergente(svc);
    store.refuseesEcriture.add('flutter.$kAgregat');
    svc.resetPourTest();
    await svc.recharger();
    store.refuseesEcriture.clear();
    svc.resetPourTest();
    await svc.recharger();
    expect(_agregatDisque('Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));

    store.journal.clear();
    svc.resetPourTest();
    await svc.recharger();
    // ignore: avoid_print
    print('[T6] second rechargement → journal=${store.journal}');
    expect(store.journal, isEmpty,
        reason: '★ T6 : IDEMPOTENCE — aucune écriture quand la paire est juste');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T7 — CONSOMMATEURS RÉELS : l'écran IA lit la source autoritaire
  // ═══════════════════════════════════════════════════════════════════════
  test('T7 — dans l\'état périmé, statsParType (écran IA) reste la source '
      'autoritaire, distincte de l\'agrégat disque', () async {
    await _paireDivergente(svc);
    store.refusees.add('flutter.$kAgregat');
    svc.resetPourTest();
    await svc.recharger();

    final StatsTypePari? ram = _stat(svc, 'Simple Gagnant');
    final StatsTypePari? disque = _agregatDisque('Simple Gagnant');
    // ignore: avoid_print
    print('[T7] RAM=${ram?.gainNet} | agrégat disque=${disque?.gainNet}');

    expect(ram, isNotNull);
    expect(ram!.gainNet, closeTo(-6.0, 1e-9),
        reason: '★ T7 : l\'écran lit statsParType (ventilation autoritaire)');
    expect(disque, isNotNull);
    expect(disque!.gainNet, closeTo(4.0, 1e-9),
        reason: '★ T7 : l\'agrégat disque périmé existe toujours (retrait '
            'refusé) — il n\'est simplement plus servi');
    expect(ram.gainNet, isNot(closeTo(disque.gainNet, 1e-9)),
        reason: '★ T7 : le consommateur ne confond pas les deux sources');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T8 — ABSENCE DE FAUX ZÉRO DANS L'ÉTAT PÉRIMÉ-RETIRÉ
  // ═══════════════════════════════════════════════════════════════════════
  test('T8 — agrégat périmé retiré : nbStatsTypes n\'est jamais 0',
      () async {
    await _paireDivergente(svc);
    store.refuseesEcriture.add('flutter.$kAgregat');
    svc.resetPourTest();
    await svc.recharger();

    expect(store.valeurs['flutter.$kAgregat'], isNull,
        reason: 'l\'agrégat périmé a bien été retiré');
    expect(_sommeVentilee('Simple Gagnant').nj, 2,
        reason: 'la ventilation valide porte 2 contributions');

    final BackupInfo info = await BackupService.instance.obtenirInfos();
    // ignore: avoid_print
    print('[T8] après retrait → nbStatsTypes=${info.nbStatsTypes}');
    expect(info.nbStatsTypes, isNotNull,
        reason: '★ T8 : une ventilation valide existe ⇒ la donnée est servie');
    expect(info.nbStatsTypes, isNot(0),
        reason: '★ T8 : jamais de faux zéro quand un type existe réellement');
    expect(info.nbStatsTypes, 1);
  });
}
