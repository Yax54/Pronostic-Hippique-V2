// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — §4.1 / §4.3 : CONTRE-ÉPREUVES G6 MANQUANTES
//
//  CE QUE CE FICHIER AJOUTE, ET RIEN DE PLUS
//  ─────────────────────────────────────────
//  Les six états du contrat G6 sont déjà couverts par les témoins existants :
//    · calcul conservé en RAM .............. G6 (garanties), IZ3 (RAM avant reprise)
//    · tentative de persistance refusée .... G6, P6, IZ3
//    · compensation réussie ................ G6, P6, IZ3
//    · compensation échouée ................ P3 (paireStatsDivergente == true)
//    · publication ultérieure réussie ...... IZ3 (reprise 7.0)
//    · redémarrage ......................... R4/R5/R6/R7, I4, IZ3
//
//  DEUX ENCHAÎNEMENTS NE SONT COUVERTS NULLE PART, et ce fichier les mesure :
//    G6-D  COMPENSATION ÉCHOUÉE → PUBLICATION ULTÉRIEURE RÉUSSIE.
//          La paire disque est de nouveau cohérente après la publication. Le
//          diagnostic `paireStatsDivergente` (consommé par
//          `BackupService.obtenirInfos`) doit-il rester levé ?
//    G6-E  COMPENSATION ÉCHOUÉE → REDÉMARRAGE.
//          Au chargement, la ventilation (autoritaire) répare l'agrégat : la
//          paire doit être réparée ET le diagnostic doit retomber de lui-même,
//          sans reset.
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
import 'package:pronostic_hippique/services/ia_memory_service.dart';

import 'support/double_canal_file_notifs.dart';

const String kAgregat = 'ia_stats_types_v1';
const String kVentilation = 'ia_stats_types_sources_v1';

/// Store contrôlable : refus global par clé, refus APRÈS N écritures réussies
/// (pour accepter l'écriture puis refuser la COMPENSATION), et compteurs.
class _Store extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final Set<String> refusees = <String>{};
  final Map<String, int> refuseApres = <String, int>{};
  final Map<String, int> ecritures = <String, int>{};

  /// ★ JOURNAL ORDONNÉ (Idempotence : un second rechargement n'écrit RIEN).
  final List<String> journal = <String>[];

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
    final int? seuil = refuseApres[key];
    if (seuil != null && (ecritures[key] ?? 0) >= seuil) return false;
    ecritures[key] = (ecritures[key] ?? 0) + 1;
    valeurs[key] = value;
    return true;
  }

  Object? lire(String cle) => valeurs['flutter.$cle'];
}

late _Store _store;

void _installerStore() {
  _store = _Store();
  SharedPreferencesStorePlatform.instance = _store;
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

StatsTypePari? _stat(String type) {
  for (final StatsTypePari s in IaMemoryService.instance.statsParType) {
    if (s.typePari == type) return s;
  }
  return null;
}

/// Somme des contributions ventilées SUR LE DISQUE, pour un type.
({int nj, double gn}) _sommeVentilee(String type) {
  final Object? brut = _store.lire(kVentilation);
  if (brut is! String) return (nj: 0, gn: 0.0);
  final Map<String, dynamic> racine =
      json.decode(brut) as Map<String, dynamic>;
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

/// L'agrégat écrit sur le disque, pour un type.
StatsTypePari? _agregatDisque(String type) {
  final Object? brut = _store.lire(kAgregat);
  final List<String> lignes =
      brut is List ? brut.map((e) => '$e').toList() : <String>[];
  for (final String s in lignes) {
    final StatsTypePari p =
        StatsTypePari.fromJson(json.decode(s) as Map<String, dynamic>);
    if (p.typePari == type) return p;
  }
  return null;
}

Future<void> _vierge() async {
  _installerStore();
  IaMemoryService.instance.resetPourTest();
  await IaMemoryService.instance.recharger();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final IaMemoryService svc = IaMemoryService.instance;

  // ═══════════════════════════════════════════════════════════════════════
  //  G6-D — COMPENSATION ÉCHOUÉE → PUBLICATION ULTÉRIEURE RÉUSSIE
  // ═══════════════════════════════════════════════════════════════════════
  test('G6-D — après une compensation ÉCHOUÉE, une publication ultérieure '
      'RÉUSSIE rend la paire disque cohérente et le diagnostic tombe', () async {
    await _vierge();

    // État de départ cohérent : +4.0 (profil).
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:g6d0'),
    ], source: 'profil');
    expect(_stat('Simple Gagnant')!.gainNet, closeTo(4.0, 1e-9));
    expect(svc.paireStatsDivergente, isFalse);

    // ── 1. COMPENSATION ÉCHOUÉE ──────────────────────────────────────────
    //   L'agrégat est refusé ; la ventilation accepte sa PREMIÈRE écriture
    //   (celle de l'appel) puis refuse la SUIVANTE (la compensation).
    _store.refusees.add('flutter.$kAgregat');
    _store.refuseApres['flutter.$kVentilation'] =
        (_store.ecritures['flutter.$kVentilation'] ?? 0) + 1;

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 55.0, 'profil:g6d1'),
    ], source: 'profil');

    // ignore: avoid_print
    print('[G6-D] après compensation échouée → '
        'divergente=${svc.paireStatsDivergente} | '
        'ventilation=${_sommeVentilee('Simple Gagnant')} | '
        'agrégat=${_agregatDisque('Simple Gagnant')?.gainNet}');

    expect(svc.paireStatsDivergente, isTrue,
        reason: 'la compensation a échoué : la divergence est SIGNALÉE '
            '(contrat G6 — aucune perte silencieuse)');

    // ── 2. PUBLICATION ULTÉRIEURE RÉUSSIE ───────────────────────────────
    _store.refusees.clear();
    _store.refuseApres.clear();

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 6.0, 'profil:g6d2'),
    ], source: 'profil');

    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    // ignore: avoid_print
    print('[G6-D] après publication réussie → '
        'divergente=${svc.paireStatsDivergente} | '
        'ventilation nj=${ven.nj} gn=${ven.gn} | '
        'agrégat nj=${agg?.nbJoues} gn=${agg?.gainNet}');

    // Le disque est DE NOUVEAU une paire cohérente (contrat de publication :
    // la ventilation entière est réécrite, l'agrégat est sa somme exacte).
    expect(agg, isNotNull);
    expect(agg!.gainNet, closeTo(ven.gn, 1e-9),
        reason: 'la publication réussie réécrit la VENTILATION ENTIÈRE : '
            'l\'agrégat disque est sa somme exacte');
    expect(agg.nbJoues, ven.nj);

    // ★ L'ÉTAT UNIQUE QUE CE TÉMOIN MESURE : le diagnostic de divergence.
    //   La paire disque étant cohérente, un consommateur (BackupService
    //   .obtenirInfos → anomalies) ne doit pas continuer à annoncer
    //   « paire DIVERGENTE — nbStatsTypes peut refléter un état périmé ».
    expect(svc.paireStatsDivergente, isFalse,
        reason: '★ G6-D : la divergence est RÉPARÉE par la publication '
            'réussie ; un diagnostic collant annoncerait une anomalie '
            'inexistante à chaque ouverture de l\'écran de sauvegarde');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G6-E — COMPENSATION ÉCHOUÉE → REDÉMARRAGE (réparation par le chargement)
  // ═══════════════════════════════════════════════════════════════════════
  test('G6-E — après une compensation ÉCHOUÉE, un redémarrage répare la paire '
      'et le diagnostic tombe sans reset', () async {
    await _vierge();

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:g6e0'),
    ], source: 'profil');

    _store.refusees.add('flutter.$kAgregat');
    _store.refuseApres['flutter.$kVentilation'] =
        (_store.ecritures['flutter.$kVentilation'] ?? 0) + 1;

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 55.0, 'profil:g6e1'),
    ], source: 'profil');
    expect(svc.paireStatsDivergente, isTrue);

    // La RAM conserve le calcul (refus de persistance ≠ annulation).
    expect(_stat('Simple Gagnant'), isNotNull);

    // ── Redémarrage : rien n'est refusé, la ventilation est autoritaire ──
    _store.refusees.clear();
    _store.refuseApres.clear();
    svc.resetPourTest();       // simulateur de redémarrage (remet les drapeaux)
    await svc.recharger();

    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    // ignore: avoid_print
    print('[G6-E] après redémarrage → '
        'divergente=${svc.paireStatsDivergente} | '
        'ventilation nj=${ven.nj} gn=${ven.gn} | '
        'agrégat nj=${agg?.nbJoues} gn=${agg?.gainNet} | '
        'RAM=${_stat('Simple Gagnant')?.gainNet}');

    expect(agg, isNotNull);
    expect(agg!.gainNet, closeTo(ven.gn, 1e-9),
        reason: 'le chargement répare l\'agrégat depuis la ventilation');
    expect(_stat('Simple Gagnant')!.gainNet, closeTo(ven.gn, 1e-9),
        reason: 'la RAM relue est exactement la ventilation autoritaire');
    expect(svc.paireStatsDivergente, isFalse,
        reason: 'un redémarrage remet le diagnostic à zéro (état de PROCESSUS)');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G6-F — VENTILATION VALIDE + AGRÉGAT ABSENT  ⇒ l'agrégat est reconstruit
  // ═══════════════════════════════════════════════════════════════════════
  test('G6-F — ventilation valide et agrégat ABSENT : la relecture reconstruit '
      'l\'agrégat depuis la ventilation, sans rien inventer', () async {
    await _vierge();
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:g6f0'),
    ], source: 'profil');

    // On supprime l'agrégat du stockage, la ventilation valide reste.
    _store.valeurs.remove('flutter.$kAgregat');
    SharedPreferences.resetStatic();

    svc.resetPourTest();
    await svc.recharger();

    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    // ignore: avoid_print
    print('[G6-F] après relecture → ventilation nj=${ven.nj} gn=${ven.gn} | '
        'agrégat=${agg?.gainNet} | RAM=${_stat('Simple Gagnant')?.gainNet}');

    expect(ven.gn, closeTo(4.0, 1e-9),
        reason: 'la ventilation valide est conservée');
    expect(agg, isNotNull,
        reason: 'l\'agrégat absent est reconstruit depuis la ventilation');
    expect(agg!.gainNet, closeTo(4.0, 1e-9));
    expect(_stat('Simple Gagnant')!.gainNet, closeTo(4.0, 1e-9));
    expect(svc.paireStatsDivergente, isFalse);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G6-G — VENTILATION INVALIDE + AGRÉGAT HISTORIQUE VALIDE ⇒ héritage
  //         LEGITIME préservé (chemin de récupération non cassé par la
  //         correction G6-E).
  // ═══════════════════════════════════════════════════════════════════════
  test('G6-G — ventilation ILLISIBLE et agrégat historique valide : '
      'l\'héritage légitime reste le chemin de récupération', () async {
    await _vierge();

    // Agrégat historique valide : 2 tickets, +4 €.
    _store.valeurs['flutter.$kAgregat'] = <String>[
      json.encode(<String, dynamic>{
        'tp': 'Simple Gagnant', 'nj': 2, 'ng': 1, 'np': 1, 'gn': 4.0,
      }),
    ];
    // Ventilation ILLISIBLE (JSON tronqué).
    _store.valeurs['flutter.$kVentilation'] = '{"v":1,"sources":{';
    SharedPreferences.resetStatic();

    svc.resetPourTest();
    await svc.recharger();

    final StatsTypePari? ram = _stat('Simple Gagnant');
    // ignore: avoid_print
    print('[G6-G] après relecture (ventilation illisible) → '
        'RAM=${ram?.gainNet} nj=${ram?.nbJoues} | '
        'divergente=${svc.paireStatsDivergente}');

    expect(ram, isNotNull,
        reason: 'la ventilation illisible NE DOIT PAS faire perdre l\'agrégat '
            'historique : le chemin de récupération légitime est préservé');
    expect(ram!.gainNet, closeTo(4.0, 1e-9));
    expect(ram.nbJoues, 2,
        reason: 'la resynthèse reprend exactement nj/ng/np/gn sans invention');
    expect(svc.paireStatsDivergente, isFalse);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G6-H — RÉPARATION RÉUSSIE APRÈS INCIDENT ⇒ l'indicateur retombe et
  //         DEUX rechargements successifs sont IDEMPOTENTS.
  // ═══════════════════════════════════════════════════════════════════════
  test('G6-H — réparation réussie après incident, puis deux rechargements '
      'successifs IDEMPOTENTS (aucune écriture au second)', () async {
    await _vierge();
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:g6h0'),
    ], source: 'profil');

    // Incident : compensation échouée ⇒ divergence posée.
    _store.refusees.add('flutter.$kAgregat');
    _store.refuseApres['flutter.$kVentilation'] =
        (_store.ecritures['flutter.$kVentilation'] ?? 0) + 1;
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 55.0, 'profil:g6h1'),
    ], source: 'profil');
    expect(svc.paireStatsDivergente, isTrue);

    // Redémarrage 1 : la réparation réussit ⇒ cohérence établie.
    _store.refusees.clear();
    _store.refuseApres.clear();
    svc.resetPourTest();
    await svc.recharger();

    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    // ignore: avoid_print
    print('[G6-H] redémarrage 1 → vent=${ven.gn} agrégat=${agg?.gainNet} '
        'RAM=${_stat('Simple Gagnant')?.gainNet} divergent='
        '${svc.paireStatsDivergente}');

    expect(agg!.gainNet, closeTo(55.0, 1e-9),
        reason: '★ G6-E corrigé : la ventilation autoritaire 55.0 l\'emporte, '
            'et l\'agrégat périmé 4.0 ne reprend pas la priorité');
    expect(ven.gn, closeTo(55.0, 1e-9));
    expect(_stat('Simple Gagnant')!.gainNet, closeTo(55.0, 1e-9),
        reason: 'RAM = 55.0 pour le même périmètre');
    expect(svc.paireStatsDivergente, isFalse,
        reason: '★ G6-D corrigé : la réparation réussie remet l\'indicateur à '
            'false (divergence ACTUELLE, pas historique)');

    // Redémarrage 2 : IDEMPOTENCE — aucune écriture ne doit avoir lieu.
    _store.journal.clear();
    svc.resetPourTest();
    await svc.recharger();
    // ignore: avoid_print
    print('[G6-H] redémarrage 2 → journal=${_store.journal} | '
        'agrégat=${_agregatDisque('Simple Gagnant')?.gainNet}');

    expect(_store.journal, isEmpty,
        reason: '★ G6-H : paire déjà cohérente ⇒ aucune écriture au second '
            'rechargement (idempotence)');
    expect(_agregatDisque('Simple Gagnant')!.gainNet, closeTo(55.0, 1e-9));
    expect(_stat('Simple Gagnant')!.gainNet, closeTo(55.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G6-I — RÉPARATION EN ÉCHEC (écriture refusée) : l'indicateur ne peut
  //         PAS être remis à false — la cohérence n'est pas démontrée.
  // ═══════════════════════════════════════════════════════════════════════
  test('G6-I — écriture de réparation refusée : l\'indicateur reste actif '
      '(cohérence non démontrée ⇒ aucune remise à false abusive)', () async {
    await _vierge();
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:g6i0'),
    ], source: 'profil');

    // Paire disque divergente : agrégat ≠ ventilation.
    final Object? agrAncien = _store.valeurs['flutter.$kAgregat'];
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:g6i1'),
    ], source: 'suivi_ia');
    _store.valeurs['flutter.$kAgregat'] = agrAncien!;
    SharedPreferences.resetStatic();

    // L'écriture ET le retrait de l'agrégat sont refusés (double échec).
    _store.refusees.add('flutter.$kAgregat');
    svc.resetPourTest();
    await svc.recharger();

    // ignore: avoid_print
    print('[G6-I] double échec → divergent=${svc.paireStatsDivergente} '
        'echec=${svc.agregatReconciliationEchouee} | '
        'vent=${_sommeVentilee('Simple Gagnant').gn} | '
        'RAM=${_stat('Simple Gagnant')?.gainNet}');

    expect(svc.paireStatsDivergente, isTrue,
        reason: '★ G6-I : la cohérence n\'est PAS établie (ni réparation ni '
            'retrait) ⇒ l\'indicateur reste actif');
    expect(svc.agregatReconciliationEchouee, isTrue);
    expect(_stat('Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9),
        reason: 'la ventilation autoritaire reste la référence RAM');
  });
}
