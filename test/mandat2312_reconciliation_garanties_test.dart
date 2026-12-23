// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — GARANTIES DE LA RÉCONCILIATION AU CHARGEMENT
//
//  Complément de `mandat2312_temoin_financier_consolide_test.dart` (I1..I4) et
//  de `mandat2312_paire_atomique_test.dart` (P1..P6).
//
//  CE QUI EST DÉMONTRÉ ICI, ET RIEN DE PLUS :
//    R1  AUCUNE ÉCRITURE INUTILE — paire déjà cohérente ⇒ zéro écriture
//        (journal du store inchangé par le rechargement).
//    R2  AUCUN ÉCRASEMENT CONCURRENT — une contribution NOUVELLE arrive
//        pendant que la réparation est en vol : rien n'est perdu, la paire
//        reste cohérente.
//    R3  AUCUNE RÉSURRECTION APRÈS RÉINITIALISATION — un reset pendant une
//        réparation en vol ne laisse ressusciter ni ventilation ni agrégat.
//    R4  SIGNALEMENT EXPLICITE D'UN ÉCHEC — si l'écriture de l'agrégat est
//        refusée, l'agrégat périmé est RETIRÉ, la ventilation valide est
//        CONSERVÉE et l'échec est signalé (`agregatReconciliationEchouee`).
//    R5  AGRÉGAT PÉRIMÉ NON EXPLOITABLE — si la réparation ET le retrait
//        échouent, `paireStatsDivergente` est posé et `obtenirInfos()`
//        remonte l'anomalie au consommateur (aucun zéro trompeur silencieux).
//    R6  IDEMPOTENCE — un second redémarrage ne réécrit rien et relit le
//        même état.
//    R7  CONSERVATION DE LA VENTILATION VALIDE — dans tous les cas d'échec,
//        la source autoritaire est intacte.
//
//  ⚠️ AUCUNE formule, aucun seuil, aucun poids, aucune règle IA n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:async';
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

/// Store espion : journal ordonné, refus par clé, suspension déterministe.
class _EspionSuspensible extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final List<String> journal = <String>[];
  final Set<String> refusees = <String>{};
  /// Refus ciblés : écriture seule / retrait seul (le cas R4 exige que
  /// l'écriture échoue ALORS QUE le retrait réussit).
  final Set<String> refuseesEcriture = <String>{};
  final Set<String> refuseesRetrait = <String>{};
  final Map<String, Completer<void>> suspensions = <String, Completer<void>>{};
  final Set<String> _dejaSuspendu = <String>{};

  void suspendre(String cle) {
    suspensions[cle] = Completer<void>();
    _dejaSuspendu.remove(cle);
  }

  void relacher(String cle) {
    final Completer<void>? c = suspensions.remove(cle);
    if (c != null && !c.isCompleted) c.complete();
  }

  Future<void> _attendre(String key) async {
    final Completer<void>? c = suspensions[key];
    if (c == null || c.isCompleted) return;
    if (_dejaSuspendu.contains(key)) return;
    _dejaSuspendu.add(key);
    await c.future;
  }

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
    await _attendre(key);
    journal.add('REM $key');
    if (refusees.contains(key) || refuseesRetrait.contains(key)) return false;
    valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    await _attendre(key);
    journal.add('SET $key');
    if (refusees.contains(key) || refuseesEcriture.contains(key)) return false;
    valeurs[key] = value;
    return true;
  }
}

// ignore: library_private_types_in_public_api
late _EspionSuspensible store;

void installer() {
  store = _EspionSuspensible();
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
  //  R1 — AUCUNE ÉCRITURE INUTILE LORSQUE LA PAIRE EST DÉJÀ COHÉRENTE
  // ═══════════════════════════════════════════════════════════════════════
  test('R1 — paire déjà cohérente : le rechargement n\'écrit RIEN', () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');

    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    expect(agg, isNotNull);
    expect(agg!.gainNet, closeTo(ven.gn, 1e-9),
        reason: 'la paire écrite par une contribution légitime est cohérente');

    // Rechargement : la comparaison champ à champ doit conclure « cohérent ».
    store.journal.clear();
    svc.resetPourTest();
    await svc.recharger();

    // ignore: avoid_print
    print('[R1] journal après rechargement d\'une paire cohérente → '
        '${store.journal}');

    expect(store.journal, isEmpty,
        reason: '★ R1 : AUCUNE écriture inutile quand la paire est cohérente');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R2 — AUCUN ÉCRASEMENT CONCURRENT PENDANT LA RÉPARATION
  // ═══════════════════════════════════════════════════════════════════════
  test('R2 — une contribution NOUVELLE pendant la réparation n\'est jamais '
      'écrasée', () async {
    await _paireDivergente(svc);
    expect(_sommeVentilee('Simple Gagnant').gn, closeTo(-6.0, 1e-9));
    expect(_agregatDisque('Simple Gagnant')!.gainNet, closeTo(4.0, 1e-9));

    // La réparation au chargement est suspendue sur l'écriture de l'agrégat.
    store.suspendre('flutter.$kAgregat');
    final Future<void> rechargement = svc.recharger();

    // Une contribution NOUVELLE part pendant ce temps.
    final Future<void> contribution =
        svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 12.0, 'analyse:a1'),
    ], source: 'analyse_journee');

    store.relacher('flutter.$kAgregat');
    await rechargement;
    await contribution;

    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    // ignore: avoid_print
    print('[R2] après concurrence → ventilation nj=${ven.nj} gn=${ven.gn} | '
        'agrégat nj=${agg?.nbJoues} gn=${agg?.gainNet}');

    // 4 (profil) − 10 (suivi) + 12 (analyse) = 6 € sur 3 contributions.
    expect(ven.gn, closeTo(6.0, 1e-9),
        reason: '★ R2 : la contribution nouvelle est bien dans la ventilation');
    expect(ven.nj, 3);
    expect(agg, isNotNull);
    expect(agg!.gainNet, closeTo(ven.gn, 1e-9),
        reason: '★ R2 : l\'agrégat disque reste égal à la somme ventilée');
    expect(agg.nbJoues, ven.nj);
    expect(agg.gainNet, closeTo(6.0, 1e-9),
        reason: '★ R2 : AUCUN écrasement de la contribution la plus récente');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R3 — AUCUNE RÉSURRECTION APRÈS RÉINITIALISATION
  // ═══════════════════════════════════════════════════════════════════════
  test('R3 — un reset pendant une réparation en vol ne ressuscite RIEN',
      () async {
    await _paireDivergente(svc);

    store.suspendre('flutter.$kAgregat');
    final Future<void> rechargement = svc.recharger();

    final Future<void> reset = svc.executerResetComplet(() async {
      store.valeurs.clear();
      return;
    });

    store.relacher('flutter.$kAgregat');
    await reset;
    await rechargement;

    // ignore: avoid_print
    print('[R3] après reset concurrent → ventilation='
        '${store.valeurs['flutter.$kVentilation']} '
        'agrégat=${store.valeurs['flutter.$kAgregat']}');

    expect(store.valeurs['flutter.$kAgregat'], isNull,
        reason: '★ R3 : AUCUNE résurrection de l\'agrégat après le reset');
    expect(store.valeurs['flutter.$kVentilation'], isNull,
        reason: '★ R3 : aucune ventilation ressuscitée après le reset');
    expect(svc.statsParType, isEmpty, reason: '★ R3 : la RAM est vide');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R4 — SIGNALEMENT EXPLICITE D'UN ÉCHEC DE RÉPARATION
  // ═══════════════════════════════════════════════════════════════════════
  test('R4 — écriture de l\'agrégat refusée : agrégat périmé RETIRÉ, '
      'ventilation CONSERVÉE, échec SIGNALÉ', () async {
    await _paireDivergente(svc);

    store.refuseesEcriture.add('flutter.$kAgregat'); // l'écriture échoue, le retrait non
    svc.resetPourTest();
    await svc.recharger();

    // ignore: avoid_print
    print('[R4] après échec de réparation → agrégat disque='
        '${store.valeurs['flutter.$kAgregat']} | '
        'ventilation=${_sommeVentilee('Simple Gagnant')} | '
        'echec=${svc.agregatReconciliationEchouee} | '
        'divergent=${svc.paireStatsDivergente}');

    expect(svc.agregatReconciliationEchouee, isTrue,
        reason: '★ R4 : l\'échec est SIGNALÉ, jamais silencieux');
    expect(store.valeurs['flutter.$kAgregat'], isNull,
        reason: '★ R4 : l\'agrégat PÉRIMÉ est retiré (non exploitable)');
    expect(_sommeVentilee('Simple Gagnant').gn, closeTo(-6.0, 1e-9),
        reason: '★ R4 : la ventilation valide est CONSERVÉE');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9),
        reason: '★ R4 : la mémoire reste juste (ventilation autoritaire)');

    // Le consommateur doit voir l'anomalie dans l'info de sauvegarde.
    final BackupInfo info = await BackupService.instance.obtenirInfos();
    // ignore: avoid_print
    print('[R4] obtenirInfos → nbStatsTypes=${info.nbStatsTypes} '
        'anomalies=${info.anomaliesLecture}');
    expect(info.aAnomalieLecture, isTrue,
        reason: '★ R4 : l\'anomalie remonte jusqu\'au consommateur');
    // ★★ MANDAT 23/12 (suite) — §4.3 : l'assertion historique attendait ici
    //    `nbStatsTypes == 0` après le retrait de l'agrégat périmé. C'ÉTAIT LE
    //    FAUX ZÉRO que le §4.3 interdit : 0 se lisait comme « aucune
    //    statistique » alors que la VENTILATION valide porte 1 type. Le
    //    consommateur doit désormais servir la source autoritaire, ou déclarer
    //    l'indisponibilité — jamais un zéro fictif.
    expect(info.nbStatsTypes, isNot(0),
        reason: '★ R4 : jamais de faux zéro sur un agrégat périmé');
    expect(info.nbStatsTypes, svc.statsParType.length,
        reason: '★ R4 : nbStatsTypes est servi depuis la VENTILATION '
            'autoritaire, pas depuis un agrégat retiré');
    expect(info.nbStatsTypes, 1,
        reason: '★ R4 : la ventilation valide porte exactement 1 type');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R5 — AGRÉGAT PÉRIMÉ NON EXPLOITABLE (réparation ET retrait en échec)
  // ═══════════════════════════════════════════════════════════════════════
  test('R5 — réparation ET retrait impossibles : paire DIVERGENTE signalée, '
      'agrégat périmé signalé au consommateur', () async {
    await _paireDivergente(svc);

    // L'écriture ET le retrait de l'agrégat échouent.
    store.refusees.add('flutter.$kAgregat');
    svc.resetPourTest();
    await svc.recharger();

    // ignore: avoid_print
    print('[R5] après double échec → divergent='
        '${svc.paireStatsDivergente} echec='
        '${svc.agregatReconciliationEchouee} | agrégat disque='
        '${store.valeurs['flutter.$kAgregat'] != null}');

    expect(svc.agregatReconciliationEchouee, isTrue);
    expect(svc.paireStatsDivergente, isTrue,
        reason: '★ R5 : la divergence est explicitement POSÉE');
    expect(_sommeVentilee('Simple Gagnant').gn, closeTo(-6.0, 1e-9),
        reason: '★ R5 : la ventilation valide est CONSERVÉE');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9),
        reason: '★ R5 : la mémoire reste juste');

    final BackupInfo info = await BackupService.instance.obtenirInfos();
    // ignore: avoid_print
    print('[R5] obtenirInfos → anomalies=${info.anomaliesLecture}');
    expect(info.aAnomalieLecture, isTrue,
        reason: '★ R5 : « paire DIVERGENTE » est remonté au consommateur — '
            'le périmé n\'est pas présenté comme sain');
    expect(
        info.anomaliesLecture.any((a) => a.contains('DIVERGENTE')), isTrue,
        reason: '★ R5 : le libellé de divergence est bien celui remonté');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R6 — IDEMPOTENCE : un second redémarrage ne réécrit RIEN
  // ═══════════════════════════════════════════════════════════════════════
  test('R6 — après réparation, un second redémarrage n\'écrit RIEN et relit '
      'le même état', () async {
    await _paireDivergente(svc);
    svc.resetPourTest();
    await svc.recharger();

    expect(_agregatDisque('Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9),
        reason: 'la première reprise a réparé l\'agrégat');

    store.journal.clear();
    svc.resetPourTest();
    await svc.recharger();

    // ignore: avoid_print
    print('[R6] second redémarrage → journal=${store.journal} | '
        'agrégat=${_agregatDisque('Simple Gagnant')?.gainNet}');

    expect(store.journal, isEmpty,
        reason: '★ R6 : IDEMPOTENCE — aucune écriture au second redémarrage');
    expect(_agregatDisque('Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R7 — CONSERVATION DE LA VENTILATION VALIDE DANS TOUS LES CAS D'ÉCHEC
  // ═══════════════════════════════════════════════════════════════════════
  test('R7 — la ventilation valide est intacte octet pour octet après tous '
      'les cas d\'échec', () async {
    await _paireDivergente(svc);
    final Object? venAvant = store.valeurs['flutter.$kVentilation'];

    store.refuseesEcriture.add('flutter.$kAgregat');
    svc.resetPourTest();
    await svc.recharger();

    expect(store.valeurs['flutter.$kVentilation'], equals(venAvant),
        reason: '★ R7 : la source autoritaire n\'est JAMAIS modifiée par la '
            'réconciliation ni par son échec');

    // Et un redémarrage supplémentaire relit toujours le bon état.
    svc.resetPourTest();
    await svc.recharger();
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));
    expect(_sommeVentilee('Simple Gagnant').gn, closeTo(-6.0, 1e-9));
  });
}
