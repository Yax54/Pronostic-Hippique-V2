// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — §4.2 : ÉCHEC DE RESTAURATION DE LA VENTILATION
//
//  OBJET
//  ─────
//  La paire `ia_stats_types_sources_v1` / `ia_stats_types_v1` dispose de DEUX
//  points de compensation, qui doivent se comporter de la même façon :
//    C1 (ligne ~4079) — l'AGRÉGAT est refusé : la ventilation est remise à sa
//        valeur d'avant (`ventilationAvant`). Le booléen `restauree` est
//        vérifié : en cas d'échec, `paireStatsDivergente` est posé.
//    C2 (ligne ~4031) — la GÉNÉRATION a été dépassée pendant l'écriture de la
//        ventilation : même retour arrière, MAIS le booléen n'est PAS vérifié.
//
//  QUESTION TRANCHÉE PAR L'EXÉCUTION
//  ─────────────────────────────────
//  Si le retour arrière de C2 échoue, la ventilation reste sur sa valeur
//  NOUVELLE face à un agrégat ANCIEN : la paire diverge. Est-ce détecté, ou
//  est-ce une perte silencieuse ?
//
//  MOYENS D'OBSERVATION — AUCUNE TEMPORISATION ALÉATOIRE
//  ──────────────────────────────────────────────────────
//  Suspension DÉTERMINISTE de la première écriture de ventilation (Completer),
//  refus ciblé de la SECONDE (le retour arrière), compteurs de succès/échecs.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:async';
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

/// Store espion : suspension déterministe + refus CIBLÉS par clé
/// (`refuseApres` : accepte N écritures puis refuse) + compteurs.
class _Store extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final List<String> journal = <String>[];
  final Set<String> refusees = <String>{};
  final Map<String, int> refuseApres = <String, int>{};
  final Map<String, int> ecritures = <String, int>{};

  /// ★ REFUS DÉTERMINISTE DU RETOUR ARRIÈRE : toute écriture dont la valeur
  ///   est IDENTIQUE à la valeur déjà présente (aucun changement réel) est
  ///   refusée. C'est exactement ce que fait une compensation
  ///   (`write(ventilationAvant)` alors que le disque porte déjà l'ancienne
  ///   valeur… ou, ici, opérationnellement : « le magasin refuse d'écrire ce
  ///   contenu »).
  final Set<String> refuseValeurIdentique = <String>{};
  final Map<String, Completer<void>> suspensions = <String, Completer<void>>{};
  final Set<String> _dejaSuspendu = <String>{};

  /// ★ PORTE D'ENTRÉE : complétée dès que l'écriture est ATTEINTE et retenue.
  ///   C'est elle qui rend l'entrelacement C2 DÉTERMINISTE : on n'ordonne pas
  ///   par une temporisation, on attend que l'écriture soit réellement en vol.
  final Map<String, Completer<void>> portesEntree = <String, Completer<void>>{};

  void suspendre(String cle) {
    suspensions[cle] = Completer<void>();
    _dejaSuspendu.remove(cle);
    portesEntree.putIfAbsent(cle, () => Completer<void>());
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
    final Completer<void>? e = portesEntree[key];
    if (e != null && !e.isCompleted) e.complete();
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
    if (refusees.contains(key)) return false;
    valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    await _attendre(key);
    journal.add('SET $key');
    if (refusees.contains(key)) return false;
    if (refuseValeurIdentique.contains(key) &&
        valeurs[key] != null &&
        valeurs[key].toString() == value.toString()) {
      return false;
    }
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
  //  S1 — §4.2 : ÉCHEC DU RETOUR ARRIÈRE APRÈS GÉNÉRATION DÉPASSÉE
  //       (chemin C2). La ventilation reste sur sa valeur NEUVE, l'agrégat
  //       reste ANCIEN : la paire diverge. Est-ce DÉTECTÉ ?
  // ═══════════════════════════════════════════════════════════════════════
  test('S1 — génération dépassée pendant l\'écriture de la ventilation, puis '
      'retour arrière REFUSÉ : la divergence doit être DÉTECTÉE', () async {
    await _vierge();

    // État de départ cohérent : +4.0 (profil).
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:s1-0'),
    ], source: 'profil');
    expect(_stat('Simple Gagnant')!.gainNet, closeTo(4.0, 1e-9));

    // ① La PREMIÈRE écriture de ventilation est acceptée, la SECONDE (le
    //    retour arrière) est REFUSÉE.
    _store.refuseApres['flutter.$kVentilation'] =
        (_store.ecritures['flutter.$kVentilation'] ?? 0) + 1;

    // ② On suspend cette première écriture.
    _store.suspendre('flutter.$kVentilation');

    final Future<void> ancien =
        svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 55.0, 'profil:s1-1'),
    ], source: 'profil');

    // ③ Pendant la suspension, une contribution PLUS RÉCENTE s'applique :
    //    elle incrémente la génération. (Elle n'est pas attendue : sa propre
    //    sauvegarde se met en file derrière celle de ②.)
    final Future<void> recent =
        svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 7.0, 'profil:s1-2'),
    ], source: 'profil');

    // ④ On libère : ② écrit sa ventilation (acceptée), constate que la
    //    génération a changé, tente le retour arrière (REFUSÉ), puis rend la
    //    main. ③ publie ensuite sa paire complète et cohérente.
    _store.relacher('flutter.$kVentilation');
    await Future.wait(<Future<void>>[ancien, recent]);

    // ignore: avoid_print
    print('[S1] divergent=${svc.paireStatsDivergente} | '
        'ventilation=${_sommeVentilee('Simple Gagnant')} | '
        'agrégat=${_agregatDisque('Simple Gagnant')?.gainNet} | '
        'RAM=${_stat('Simple Gagnant')?.gainNet} | '
        'journal=${_store.journal}');

    // ★ L'ÉTAT FINAL DOIT ÊTRE COHÉRENT : la publication de ③ (génération la
    //   plus récente) réécrit la ventilation ENTIÈRE et l'agrégat.
    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    expect(agg, isNotNull);
    expect(agg!.gainNet, closeTo(ven.gn, 1e-9),
        reason: '★ S1 : la dernière publication rétablit une paire cohérente');

    // Le calcul en RAM est le plus récent : 4.0 (départ, incluse dans la
    // reconstruction) + ... → on se contente de vérifier qu'il est cohérent
    // avec la ventilation disque (contrat G6 : la publication réussie écrit
    // l'état RAM complet).
    expect(_stat('Simple Gagnant')!.gainNet, closeTo(ven.gn, 1e-9),
        reason: '★ S1 : RAM ≡ ventilation disque');

    // ★ AUCUNE DIVERGENCE NE SUBSISTE : l'indicateur doit être cohérent avec
    //   l'état réellement présent sur le disque.
    expect(svc.paireStatsDivergente, isFalse,
        reason: '★ S1 : la paire disque est cohérente ⇒ aucune divergence '
            'signalée');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S2 — §4.2 : ÉCHEC DU RETOUR ARRIÈRE SEUL (sans publication ultérieure)
  //       Le chemin C2 échoue et AUCUNE publication plus récente ne vient
  //       réparer : la paire disque reste divergente — elle doit être
  //       DÉTECTÉE, jamais silencieuse.
  // ═══════════════════════════════════════════════════════════════════════
  test('S2 — §4.2 chemin C2 : génération dépassée PENDANT l\'écriture de la '
      'ventilation, retour arrière REFUSÉ ⇒ la divergence est DÉTECTÉE',
      () async {
    await _vierge();

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:s2-0'),
    ], source: 'profil');

    // ★ REFUS COMPTÉ : la prochaine écriture de ventilation (celle de p1) est
    //   acceptée, TOUTES les suivantes sont refusées — donc le retour arrière
    //   ET la publication de p2.
    _store.refuseApres['flutter.$kVentilation'] =
        (_store.ecritures['flutter.$kVentilation'] ?? 0) + 1;

    _store.suspendre('flutter.$kVentilation');

    final Future<void> p1 =
        svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 55.0, 'profil:s2-1'),
    ], source: 'profil');

    // ★ ORDONNANCEMENT DÉTERMINISTE : on attend que p1 soit RÉELLEMENT retenu
    //   dans son écriture de ventilation (porte d'entrée), puis on lance p2.
    //   C'est la SEULE façon d'atteindre le chemin C2 : p2 doit incrémenter la
    //   génération PENDANT que p1 est déjà entré dans sa section.
    await _store.portesEntree['flutter.$kVentilation']!
        .future
        .timeout(const Duration(seconds: 20),
            onTimeout: () => throw StateError(
                'BLOQUÉ : p1 n\'est jamais entré dans son écriture'));

    final Future<void> p2 =
        svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 7.0, 'profil:s2-2'),
    ], source: 'profil');

    // On laisse p2 appliquer son état (incrément de génération) puis on
    // libère p1 : il constatera la génération dépassée et tentera le retour
    // arrière — REFUSÉ.
    for (int i = 0; i < 50; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    _store.relacher('flutter.$kVentilation');

    await Future.wait(<Future<void>>[p1, p2]);

    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    // ignore: avoid_print
    print('[S2] divergent=${svc.paireStatsDivergente} | '
        'ventilation=${ven.gn} | agrégat=${agg?.gainNet} | '
        'RAM=${_stat('Simple Gagnant')?.gainNet}');

    // Contrat G6 : la RAM conserve le calcul le plus récent.
    expect(_stat('Simple Gagnant'), isNotNull);
    expect(_stat('Simple Gagnant')!.gainNet, closeTo(7.0, 1e-9),
        reason: 'la RAM porte le dernier calcul (G6)');

    // ★ L'ÉTAT MESURÉ : le retour arrière a été REFUSÉ (refus compté), donc la
    //   ventilation disque porte encore 55.0 (p1) face à un agrégat resté 4.0.
    //   La paire Diverge — et cela DOIT être signalé.
    final bool divergenceReelle = agg == null ||
        (agg.gainNet - ven.gn).abs() > 1e-9 ||
        agg.nbJoues != ven.nj;
    // ignore: avoid_print
    print('[S2] divergenceReelle=$divergenceReelle | '
        'indicateur=${svc.paireStatsDivergente}');

    expect(divergenceReelle, isTrue,
        reason: '★ S2 : le scénario a bien laissé la paire disque divergente '
            '(ventilation 55.0 vs agrégat 4.0)');
    expect(svc.paireStatsDivergente, isTrue,
        reason: '★ S2 — DÉFAUT §4.2 : le chemin C2 ignore le booléen du retour '
            'arrière ; une divergence disque durable resterait SILENCIEUSE');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S3 — §4.2 : LE CHEMIN C1 (agrégat refusé) SIGNALE DÉJÀ L'ÉCHEC
  //       Contre-épreuve de symétrie : P3 existant. On vérifie ici que le
  //       signalement de C1 reste intact après les corrections G6-D/G6-E.
  // ═══════════════════════════════════════════════════════════════════════
  test('S3 — symétrie C1 : agrégat refusé + retour arrière refusé ⇒ '
      'divergence signalée (comportement P3 préservé)', () async {
    await _vierge();

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:s3-0'),
    ], source: 'profil');

    _store.refusees.add('flutter.$kAgregat');
    _store.refuseApres['flutter.$kVentilation'] =
        (_store.ecritures['flutter.$kVentilation'] ?? 0) + 1;

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 55.0, 'profil:s3-1'),
    ], source: 'profil');

    // ignore: avoid_print
    print('[S3] divergent=${svc.paireStatsDivergente} | '
        'RAM=${_stat('Simple Gagnant')?.gainNet}');

    expect(svc.paireStatsDivergente, isTrue,
        reason: '★ S3 : C1 signale l\'échec du retour arrière (P3 préservé)');
    expect(_stat('Simple Gagnant')!, isNotNull,
        reason: 'la RAM conserve le calcul');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S4 — §4.2 : APRÈS UN ÉCHEC DE RESTAURATION, UN REDÉMARRAGE RÉPARE
  //       La ventilation (autoritaire) est relue, l'agrégat périmé est
  //       reconstruit : la divergence ne survit pas au redémarrage.
  // ═══════════════════════════════════════════════════════════════════════
  test('S4 — après un échec de restauration (C1), un redémarrage répare et '
      'la RAM relue suit la ventilation autoritaire', () async {
    await _vierge();

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:s4-0'),
    ], source: 'profil');

    _store.refusees.add('flutter.$kAgregat');
    _store.refuseApres['flutter.$kVentilation'] =
        (_store.ecritures['flutter.$kVentilation'] ?? 0) + 1;

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 55.0, 'profil:s4-1'),
    ], source: 'profil');

    expect(svc.paireStatsDivergente, isTrue);

    // Redémarrage : plus aucun refus.
    _store.refusees.clear();
    _store.refuseApres.clear();
    svc.resetPourTest();
    await svc.recharger();

    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    // ignore: avoid_print
    print('[S4] après redémarrage → vent=${ven.gn} agrégat=${agg?.gainNet} '
        'RAM=${_stat('Simple Gagnant')?.gainNet} divergent='
        '${svc.paireStatsDivergente}');

    expect(agg!.gainNet, closeTo(ven.gn, 1e-9),
        reason: '★ S4 : la ventilation autoritaire est reconstruite sur disque');
    expect(_stat('Simple Gagnant')!.gainNet, closeTo(ven.gn, 1e-9),
        reason: '★ S4 : RAM ≡ ventilation disque');
    expect(svc.paireStatsDivergente, isFalse,
        reason: '★ S4 : le redémarrage remet le diagnostic à zéro');
  });
}
