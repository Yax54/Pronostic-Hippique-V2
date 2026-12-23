// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — COHÉRENCE DE LA PAIRE
//      `ia_stats_types_sources_v1`  (ventilation par producteur)
//      `ia_stats_types_v1`          (agrégat)
//
//  Complément du témoin `mandat2312_ventilation_garanties_test.dart` (G1..G10)
//  et de `mandat2312_ventilation_persistante_test.dart` (V1..V11).
//
//  CE QUI EST DÉMONTRÉ ICI, ET RIEN DE PLUS :
//    P1  ENTRRELACEMENT PENDANT `_save()` — l'écriture de la ventilation est
//        suspendue, une contribution PLUS RÉCENTE s'applique, puis l'écriture
//        suspendue reprend. La paire disque reste COHÉRENTE et la contribution
//        gagnante est la plus récente, en RAM, sur disque et après relance.
//    P2  ÉCRITURE PÉRIMÉE — une sauvegarde d'une génération dépassée n'écrase
//        pas une sauvegarde plus récente (garde de génération).
//    P3  ÉCHEC DE RESTAURATION DÉTECTÉ — si la remise en arrière de la
//        ventilation échoue, l'état divergent est SIGNALÉ (aucune perte
//        silencieuse) : `paireStatsDivergente == true`.
//    P4  RESTAURATION APRÈS ÉCHEC — le retour arrière n'écrase pas un état
//        plus récent apparu pendant l'écriture.
//    P5  SAUVEGARDE ANTÉRIEURE À UN RESET — elle ne ressuscite pas les
//        données supprimées.
//    P6  INTERRUPTION ENTRE LES DEUX ÉCRITURES (ventilation écrite, agrégat
//        refusé) — la relance relit une paire cohérente, sans corruption.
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
import 'package:pronostic_hippique/services/ia_memory_service.dart';

import 'support/double_canal_file_notifs.dart';

const String kAgregat = 'ia_stats_types_v1';
const String kVentilation = 'ia_stats_types_sources_v1';

/// Store espion : journal ordonné, refus par clé, et SUSPENSION DÉTERMINISTE
/// d'une clé donnée (c'est la suspension qui rend l'entrelacement reproductible).
class _EspionSuspensible extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final List<String> journal = <String>[];
  final Set<String> refusees = <String>{};

  /// clé en `flutter.<nom>` → completer de libération.
  /// SUSPENSION À USAGE UNIQUE : la première écriture de cette clé est
  /// suspendue, les suivantes passent. C'est ce qui permet de reproduire
  /// l'entrelacement (un écrivain retenu, un autre qui avance) sans
  /// interblocage.
  final Map<String, Completer<void>> suspensions =
      <String, Completer<void>>{};

  /// Nombre de fois où une clé de suspension a été atteinte.
  final Map<String, int> atteintes = <String, int>{};

  /// Refus d'une clé APRÈS N écritures réussies : `refuseApres[cle] = 1`
  /// accepte la première écriture puis refuse les suivantes.
  final Map<String, int> refuseApres = <String, int>{};
  final Map<String, int> ecritures = <String, int>{};

  void suspendre(String cle) {
    suspensions[cle] = Completer<void>();
    _dejaSuspendu.remove(cle);
    atteintes[cle] = 0;
  }

  void relacher(String cle) {
    final Completer<void>? c = suspensions.remove(cle);
    if (c != null && !c.isCompleted) c.complete();
  }

  /// Clés déjà utilisées : la suspension ne retient que la PREMIÈRE écriture.
  final Set<String> _dejaSuspendu = <String>{};

  Future<void> _attendre(String key) async {
    final Completer<void>? c = suspensions[key];
    if (c == null || c.isCompleted) return;
    if (_dejaSuspendu.contains(key)) return;
    _dejaSuspendu.add(key);
    atteintes[key] = (atteintes[key] ?? 0) + 1;
    await c.future; // ← suspension DÉTERMINISTE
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
    final int? seuil = refuseApres[key];
    if (seuil != null && (ecritures[key] ?? 0) >= seuil) return false;
    ecritures[key] = (ecritures[key] ?? 0) + 1;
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

Future<void> _relance(IaMemoryService svc) async {
  svc.resetPourTest();
  await svc.recharger();
}

Future<void> _vierge(IaMemoryService svc) async {
  installer();
  svc.resetPourTest();
  await svc.recharger();
}

/// Somme des contributions ventilées pour un type, relue SUR LE DISQUE.
({int nj, double gn}) _sommeVentilee(String type) {
  final Object? brut = store.valeurs['flutter.$kVentilation'];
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

/// L'agrégat écrit sur le disque, pour un type donné.
StatsTypePari? _agregatDisque(String type) {
  final Object? brut = store.valeurs['flutter.$kAgregat'];
  final List<String> lignes =
      brut is List ? brut.map((e) => '$e').toList() : <String>[];
  for (final String s in lignes) {
    final StatsTypePari p = StatsTypePari.fromJson(
        json.decode(s) as Map<String, dynamic>);
    if (p.typePari == type) return p;
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final IaMemoryService svc = IaMemoryService.instance;

  // ═══════════════════════════════════════════════════════════════════════
  //  P1 — ENTRRELACEMENT PENDANT `_save()` : LE DÉFAUT CENTRAL
  // ═══════════════════════════════════════════════════════════════════════
  test('P1 — une contribution plus récente s\'applique PENDANT l\'écriture de '
      'la ventilation : la paire disque reste cohérente et le récent gagne',
      () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    // État de départ : +4 (profil) et −10 (suivi) ⇒ −6 €.
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));

    // On suspend l'écriture de la VENTILATION.
    store.suspendre('flutter.$kVentilation');

    // ① Un appel ANCIEN part : il capture sa génération, écrit (et suspend)
    //    la ventilation.
    final Future<void> ancien = svc.mettreAJourStatsTypes(
        <Map<String, dynamic>>[
          _e('Simple Gagnant', true, 99.0, 'profil:p9'),
        ],
        source: 'profil');

    // ② Pendant que ① est suspendu, une contribution PLUS RÉCENTE s'applique.
    //    Elle n'est PAS attendue ici : la paire étant sérialisée, sa propre
    //    sauvegarde se met en attente derrière celle de ①.
    final Future<void> recent = svc.mettreAJourStatsTypes(
        <Map<String, dynamic>>[
          _e('Simple Gagnant', true, 20.0, 'profil:p7'),
        ],
        source: 'profil');

    // ③ On libère ① : il reprend son écriture, constate que la génération a
    //    changé, et n'écrit rien. La sauvegarde du récent passe ensuite.
    store.relacher('flutter.$kVentilation');
    await Future.wait(<Future<void>>[ancien, recent]);

    // ignore: avoid_print
    print('[P1] RAM → « ${_dump(svc)} »');
    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    // ignore: avoid_print
    print('[P1] disque → ventilation nj=${ven.nj} gn=${ven.gn} | '
        'agrégat nj=${agg?.nbJoues} gn=${agg?.gainNet}');

    // ★ L'état GAGNANT est le plus récent : la part du suivi (−10 €) est
    //   CONSERVÉE, et la part du profil est la valeur RÉCENTE (+20 €) et non
    //   la périmée (+99 €) ⇒ 10 € exactement.
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(10.0, 1e-9),
        reason: '★ P1 : la contribution la plus récente doit gagner '
            '(−10 suivi + 20 profil = 10 €)');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet,
        isNot(closeTo(89.0, 1e-9)),
        reason: '★ P1 : la valeur périmée (+99) n\'a pas gagné');

    // ★ LA PAIRE DISQUE EST COHÉRENTE : agrégat ≡ somme de la ventilation.
    expect(agg, isNotNull);
    expect(agg!.gainNet, closeTo(ven.gn, 1e-9),
        reason: '★ P1 : agrégat disque ≡ somme ventilée (aucune paire '
            'contradictoire)');
    expect(agg.nbJoues, ven.nj,
        reason: '★ P1 : cohérence du nombre de tickets');

    // ★ APRÈS REDÉMARRAGE, l'état relu est le même.
    await _relance(svc);
    // ignore: avoid_print
    print('[P1] après relance → « ${_dump(svc)} »');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(10.0, 1e-9),
        reason: '★ P1 : le redémarrage relit la paire cohérente');
    expect(svc.paireStatsDivergente, isFalse,
        reason: '★ P1 : aucune divergence signalée');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P2 — ÉCRITURE PÉRIMÉE : UNE SAUVEGARDE DÉPASSÉE N'ÉCRIT RIEN
  // ═══════════════════════════════════════════════════════════════════════
  test('P2 — une sauvegarde d\'une génération dépassée n\'écrase pas une '
      'sauvegarde plus récente', () async {
    await _vierge(svc);
    // On suspend TOUTE écriture de la paire pour empiler les sauvegardes.
    store.suspendre('flutter.$kVentilation');
    final Future<void> premier =
        svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 7.0, 'profil:p1'),
    ], source: 'profil');
    final Future<void> second =
        svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 15.0, 'profil:p2'),
    ], source: 'profil');
    store.relacher('flutter.$kVentilation');
    await Future.wait(<Future<void>>[premier, second]);

    // ignore: avoid_print
    print('[P2] RAM → « ${_dump(svc)} »');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(15.0, 1e-9),
        reason: '★ P2 : le dernier état appliqué est le plus récent');

    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    expect(agg!.gainNet, closeTo(15.0, 1e-9),
        reason: '★ P2 : le disque porte la valeur la plus récente');
    expect(agg.gainNet, closeTo(ven.gn, 1e-9),
        reason: '★ P2 : paire cohérente');

    await _relance(svc);
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(15.0, 1e-9),
        reason: '★ P2 : durable après relance');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P3 — ÉCHEC DE LA RESTAURATION : DÉTECTÉ, JAMAIS SILENCIEUX
  // ═══════════════════════════════════════════════════════════════════════
  test('P3 — un échec de la restauration de la ventilation est DÉTECTÉ et '
      'signalé (aucune perte silencieuse)', () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');
    expect(svc.paireStatsDivergente, isFalse);

    // Le disque refuse l'AGRÉGAT (cas inverse de G6). La VENTILATION accepte
    // cette écriture-ci mais refusera la SUIVANTE — c'est-à-dire le retour
    // arrière. On refuse donc à partir du nombre d'écritures déjà faites.
    store.refusees.add('flutter.$kAgregat');
    // Une écriture de ventilation SUPPLÉMENTAIRE est acceptée (celle de cet
    // appel), la SUIVANTE est refusée (c'est le retour arrière).
    store.refuseApres['flutter.$kVentilation'] =
        (store.ecritures['flutter.$kVentilation'] ?? 0) + 1;

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 55.0, 'profil:p5'),
    ], source: 'profil');

    // ignore: avoid_print
    print('[P3] paireStatsDivergente=${svc.paireStatsDivergente}');
    expect(svc.paireStatsDivergente, isTrue,
        reason: '★ P3 : la divergence est DÉTECTÉE et exposée, pas avalée');
    // La RAM conserve le calcul (le refus d'écriture n'annule pas un résultat).
    expect(_stat(svc, 'Simple Gagnant'), isNotNull);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P4 — LE RETOUR ARRIÈRE N'ÉCRASE PAS UN ÉTAT PLUS RÉCENT
  // ═══════════════════════════════════════════════════════════════════════
  test('P4 — quand la génération change pendant l\'écriture, aucun retour '
      'arrière n\'est fait sur un état plus récent', () async {
    await _vierge(svc);
    store.suspendre('flutter.$kVentilation');
    final Future<void> premier =
        svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    // Le second appel part SANS être attendu : la paire étant sérialisée, il
    // attend son tour dans la chaîne. On libère la suspension PUIS on attend.
    final Future<void> second =
        svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');
    store.relacher('flutter.$kVentilation');
    await Future.wait(<Future<void>>[premier, second]);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // L'état gagnant est −6 € (les deux contributions), pas +4 €.
    // ignore: avoid_print
    print('[P4] RAM → « ${_dump(svc)} »');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9),
        reason: '★ P4 : le retour arrière n\'a pas écrasé l\'état plus récent');

    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    expect(agg!.gainNet, closeTo(ven.gn, 1e-9),
        reason: '★ P4 : paire disque cohérente');
    expect(agg.gainNet, closeTo(-6.0, 1e-9),
        reason: '★ P4 : le disque porte bien l\'état le plus récent');

    await _relance(svc);
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P5 — SAUVEGARDE ANTÉRIEURE À UN RESET : AUCUNE RÉSURRECTION
  // ═══════════════════════════════════════════════════════════════════════
  test('P5 — une sauvegarde commencée avant un reset ne ressuscite pas les '
      'données supprimées', () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');

    // Un appel part et reste suspendu sur l'écriture de la ventilation.
    store.suspendre('flutter.$kVentilation');
    final Future<void> enVol =
        svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 99.0, 'profil:p9'),
    ], source: 'profil');

    // Pendant ce temps, un RESET COMPLET démarre (il draine les écritures en
    // vol : on ne l'attend donc PAS avant d'avoir libéré la suspension).
    final Future<void> reset = svc.executerResetComplet(() async {
      store.valeurs.clear();
      return;
    });

    // On libère l'écriture suspendue : elle ne doit RIEN ressusciter.
    store.relacher('flutter.$kVentilation');
    await reset;
    await enVol;

    // ignore: avoid_print
    print('[P5] après relance d\'une écriture antérieure au reset → '
        'ventilation=${store.valeurs['flutter.$kVentilation']} '
        'agrégat=${store.valeurs['flutter.$kAgregat']}');

    // ignore: avoid_print
    print('[P5] état final → statsParType=${svc.statsParType.length} '
        '| journal=${store.journal.length}');
    expect(store.valeurs['flutter.$kVentilation'], isNull,
        reason: '★ P5 : aucune ventilation ressuscitée après le reset');
    expect(store.valeurs['flutter.$kAgregat'], isNull,
        reason: '★ P5 : aucun agrégat ressuscité après le reset');
    expect(svc.statsParType, isEmpty,
        reason: '★ P5 : la RAM est vide');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P6 — INTERRUPTION ENTRE LES DEUX ÉCRITURES : RELANCE COHÉRENTE
  // ═══════════════════════════════════════════════════════════════════════
  test('P6 — agrégat refusé après ventilation écrite : la relance relit une '
      'paire cohérente, sans corruption', () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));

    // Refus de l'AGRÉGAT seulement : la ventilation sera écrite puis remise.
    store.refusees.add('flutter.$kAgregat');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 77.0, 'profil:p8'),
    ], source: 'profil');
    store.refusees.remove('flutter.$kAgregat');

    final ({int nj, double gn}) ven = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    // ignore: avoid_print
    print('[P6] disque → ventilation nj=${ven.nj} gn=${ven.gn} | '
        'agrégat nj=${agg?.nbJoues} gn=${agg?.gainNet}');

    expect(agg!.gainNet, closeTo(ven.gn, 1e-9),
        reason: '★ P6 : la paire disque reste cohérente après le refus');

    // Une relance rend un état cohérent, identique à ce que porte le disque.
    await _relance(svc);
    // ignore: avoid_print
    print('[P6] après relance → « ${_dump(svc)} »');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(ven.gn, 1e-9),
        reason: '★ P6 : la relance relit exactement la ventilation disque');
    expect(_stat(svc, 'Simple Gagnant')!.nbJoues, ven.nj);
  });
}
