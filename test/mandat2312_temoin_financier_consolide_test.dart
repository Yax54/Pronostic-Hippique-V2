// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — TÉMOIN CONSOLIDÉ (BLOCS 1 et 2)
//
//  §1  DERNIÈRE RÉSERVE DE PERSISTANCE — la paire
//      `ia_stats_types_sources_v1` (ventilation) / `ia_stats_types_v1`
//      (agrégat) repose sur deux écritures non transactionnelles.
//      INTERRUPTION BRUTALE ENTRE LES DEUX ÉCRITURES :
//        I1  la ventilation porte le NEUF, l'agrégat l'ANCIEN (état exact
//            laissé par une coupure entre les deux `await`).
//        I2  la reprise ne perd RIEN (la ventilation est autoritaire).
//        I3  la reprise ne laisse AUCUNE donnée incohérente exploitable :
//            les consommateurs de l'agrégat (BackupService.nbStatsTypes)
//            doivent lire un état réparé.
//        I4  la paire est RÉPARÉE à la reprise (ou au plus tard à la
//            première sauvegarde légitime) : ventilation ≡ agrégat.
//
//  §3  TÉMOIN FINANCIER CONSOLIDÉ — chaîne complète, du ticket réel au
//      chiffre affiché. Cas de référence : 20 € de mises, 14 € de retour
//      brut, −6 € nets, −30 % de ROI, à périmètre et période identiques.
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

/// Espion de stockage minimal : lecture/écriture par clé, refus par clé.
class _Espion extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final List<String> journal = <String>[];
  final Set<String> refusees = <String>{};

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
    if (refusees.contains(key)) return false;
    valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    journal.add('SET $key');
    if (refusees.contains(key)) return false;
    valeurs[key] = value;
    return true;
  }
}

// ignore: library_private_types_in_public_api
late _Espion store;

void installer() {
  store = _Espion();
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

StatsTypePari? _stat(IaMemoryService svc, String type) {
  for (final StatsTypePari s in svc.statsParType) {
    if (s.typePari == type) return s;
  }
  return null;
}

String _dump(IaMemoryService svc) => svc.statsParType
    .map((s) => '${s.typePari}:nj=${s.nbJoues},ng=${s.nbGagnes},'
        'np=${s.nbPerdus},gn=${s.gainNet}')
    .join(' | ');

Future<void> _vierge(IaMemoryService svc) async {
  installer();
  svc.resetPourTest();
  await svc.recharger();
}

/// Somme des contributions ventilées pour un type, relue SUR LE DISQUE.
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

/// L'agrégat écrit sur le disque, pour un type donné.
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

int _nbLignesAgregatDisque() {
  final Object? brut = store.valeurs['flutter.$kAgregat'];
  return brut is List ? brut.length : 0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final IaMemoryService svc = IaMemoryService.instance;

  // ═════════════════════════════════════════════════════════════════════════
  //  §1 — INTERRUPTION BRUTALE ENTRE LES DEUX ÉCRITURES
  // ═════════════════════════════════════════════════════════════════════════
  test('I1 — état exact laissé par une coupure entre les deux écritures : '
      'ventilation NEUVE, agrégat ANCIEN', () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    final Object? agrAncien = store.valeurs['flutter.$kAgregat'];

    // Seconde contribution : la paire est écrite normalement…
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');
    final Object? venNeuve = store.valeurs['flutter.$kVentilation'];

    // …puis on reconstitue la COUPURE : la ventilation est celle de l'état
    // neuf, l'agrégat reste celui de l'état ancien (la seconde écriture n'a
    // jamais eu lieu).
    store.valeurs['flutter.$kVentilation'] = venNeuve!;
    store.valeurs['flutter.$kAgregat'] = agrAncien!;
    SharedPreferences.resetStatic();

    // ignore: avoid_print
    print('[I1] disque coupé → ventilation '
        '${_sommeVentilee('Simple Gagnant')} | '
        'agrégat ${_agregatDisque('Simple Gagnant')?.gainNet}');

    expect(_sommeVentilee('Simple Gagnant').gn, closeTo(-6.0, 1e-9),
        reason: 'la ventilation porte bien l\'état NEUF');
    expect(_agregatDisque('Simple Gagnant')!.gainNet, closeTo(4.0, 1e-9),
        reason: 'l\'agrégat porte bien l\'état ANCIEN');
  });

  test('I2 — la reprise ne perd RIEN : la ventilation est autoritaire', () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    final Object? agrAncien = store.valeurs['flutter.$kAgregat'];
    // Second producteur : deux contributions distinctes (−10 et +8).
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
      _e('Simple Gagnant', true, 8.0, 'suivi:s2'),
    ], source: 'suivi_ia');
    final Object? venNeuve = store.valeurs['flutter.$kVentilation'];

    // Coupure : agrégat figé à l'état ancien.
    store.valeurs['flutter.$kAgregat'] = agrAncien!;
    SharedPreferences.resetStatic();

    // Reprise (redémarrage).
    svc.resetPourTest();
    await svc.recharger();

    // ignore: avoid_print
    print('[I2] après reprise → « ${_dump(svc)} »');
    final StatsTypePari? sg = _stat(svc, 'Simple Gagnant');
    expect(sg, isNotNull);
    // 4 (profil p1) − 10 (profil-plus) + 8 (profil p2) = 2 €
    expect(sg!.gainNet, closeTo(2.0, 1e-9),
        reason: '★ aucune perte silencieuse : la ventilation est autoritaire');
    expect(sg.nbJoues, 3);
    expect(venNeuve, isNotNull);
  });

  test('I3 — la reprise ne laisse AUCUNE donnée incohérente exploitable par '
      'un consommateur de l\'agrégat (BackupService.nbStatsTypes)', () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    final Object? agrAncien = store.valeurs['flutter.$kAgregat'];

    // Deux NOUVEAUX types apparaissent dans la ventilation, portés par deux
    // producteurs DISTINCTS (⚠️ un producteur nommé remplace sa propre part :
    // trois appels « profil » ne laisseraient qu'un seul type).
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Placé', true, 6.0, 'suivi:sp1'),
    ], source: 'suivi_ia');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Couplé Gagnant', true, 9.0, 'analyse:cg1'),
    ], source: 'analyse_journee');

    store.valeurs['flutter.$kAgregat'] = agrAncien!;
    SharedPreferences.resetStatic();

    svc.resetPourTest();
    await svc.recharger();

    final int nbTypesMemoire = svc.statsParType.length;
    final BackupInfo info = await BackupService.instance.obtenirInfos();
    // ignore: avoid_print
    print('[I3] nbStatsTypes(agrégat)=${info.nbStatsTypes} vs '
        'statsParType=$nbTypesMemoire | '
        'lignes disque=${_nbLignesAgregatDisque()}');

    expect(nbTypesMemoire, 3, reason: 'la mémoire lit bien les 3 types');
    expect(info.nbStatsTypes, nbTypesMemoire,
        reason: '★ aucun consommateur de l\'agrégat ne doit exploiter un '
            'état périmé après la reprise');
  });

  test('I4 — la paire est RÉPARÉE à la reprise : ventilation ≡ agrégat',
      () async {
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

    svc.resetPourTest();
    await svc.recharger();

    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    // ignore: avoid_print
    print('[I4] après reprise → ventilation nj=${ven.nj} gn=${ven.gn} | '
        'agrégat nj=${agg?.nbJoues} gn=${agg?.gainNet}');

    expect(agg, isNotNull);
    expect(agg!.gainNet, closeTo(ven.gn, 1e-9),
        reason: '★ la reprise doit réparer l\'agrégat (paire cohérente)');
    expect(agg.nbJoues, ven.nj);
  });
}
