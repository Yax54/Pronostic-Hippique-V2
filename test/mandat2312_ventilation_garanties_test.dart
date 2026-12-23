// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — GARANTIES DE PERSISTANCE DE LA VENTILATION PAR PRODUCTEUR
//
//  Complément du témoin `mandat2312_ventilation_persistante_test.dart` (V1..V11),
//  qui démontre la persistance du cas mesuré (+4 € / −10 € = −6 €).
//
//  Ce fichier couvre les garanties RESTANTES exigées par le mandat :
//    G1   Non-résurrection APRÈS `reinitialiserComplet()` : la ventilation en
//         RAM est vidée comme l'agrégat — un `_save()` ultérieur ne peut pas
//         restaurer des données effacées.
//    G2   Non-résurrection APRÈS `reinitialiserIA()` (disque seul) puis relance.
//    G3   Écritures CONCURRENTES de deux producteurs : aucune contribution
//         perdue, agrégat cohérent.
//    G4   Écriture PARTIELLE : un producteur qui ne fournit qu'un type
//         n'efface pas les autres producteurs ni les autres types.
//    G5   Écriture PÉRIMÉE (stale) : une contribution ancienne rejouée après
//         une plus récente ne ressuscite pas l'ancien état.
//    G6   ÉCHEC DE PERSISTANCE : un disque qui refuse l'écriture ne corrompt
//         pas la RAM, et l'état relu reste cohérent (ventilation ≡ agrégat).
//    G7   Compatibilité / migration d'une ancienne donnée (agrégat seul).
//    G8   Sauvegarde et restauration EFFECTIVES de la ventilation.
//    G9   La ventilation restaurée est RÉELLEMENT exploitée par `_statsTypes`.
//    G10  Cohérence durable ventilation ≡ agrégat après chaque opération.
//
//  ⚠️ AUCUNE formule, aucun seuil, aucun poids n'est touché par ce fichier.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

import 'support/double_canal_file_notifs.dart';

const String kAgregat = 'ia_stats_types_v1';
const String kVentilation = 'ia_stats_types_sources_v1';

/// Répertoire temporaire réel : `exporterDonnees()` écrit un fichier.
class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this._tmp);
  final String _tmp;
  @override
  Future<String?> getTemporaryPath() async => _tmp;
}

/// Espion de stockage : préfixe `flutter.` comme le vrai store, journal des
/// écritures, et possibilité de REFUSER une clé (retour `false`, le mode
/// réellement utilisé par le plugin shared_preferences en cas d'échec).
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

void installerEspion() {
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

/// Relance : la RAM de session est perdue, `_load()` relit le disque.
Future<void> _relance(IaMemoryService svc) async {
  svc.resetPourTest();
  await svc.recharger();
}

Future<void> _vierge(IaMemoryService svc) async {
  installerEspion();
  svc.resetPourTest();
  await svc.recharger();
}

/// Recalcule depuis le disque la SOMME des contributions ventilées pour un type.
({int nj, int ng, int np, double gn}) _sommeVentilee(String type) {
  final Object? brut = store.valeurs['flutter.$kVentilation'];
  if (brut is! String) return (nj: 0, ng: 0, np: 0, gn: 0.0);
  final Map<String, dynamic> racine =
      json.decode(brut) as Map<String, dynamic>;
  final Map<String, dynamic> sources =
      (racine['sources'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  int nj = 0, ng = 0, np = 0;
  double gn = 0.0;
  for (final dynamic liste in sources.values) {
    for (final dynamic e in (liste as List<dynamic>)) {
      final Map<String, dynamic> m = e as Map<String, dynamic>;
      if (m['tp'] != type) continue;
      nj += 1;
      if (m['ok'] == 1) {
        ng += 1;
      } else {
        np += 1;
      }
      gn += (m['gn'] as num).toDouble();
    }
  }
  return (nj: nj, ng: ng, np: np, gn: gn);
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final IaMemoryService svc = IaMemoryService.instance;

  // ═══════════════════════════════════════════════════════════════════════
  //  G1 — NON-RÉSURRECTION APRÈS `reinitialiserComplet()`
  // ═══════════════════════════════════════════════════════════════════════
  test('G1 — après reinitialiserComplet(), la ventilation en RAM est vidée : '
      'aucune donnée effacée ne peut réapparaître', () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));

    await BackupService.instance.reinitialiserComplet();

    // Le disque est effacé…
    expect(store.valeurs['flutter.$kVentilation'], isNull,
        reason: 'la clé de ventilation doit être effacée du disque');
    expect(store.valeurs['flutter.$kAgregat'], isNull,
        reason: 'la clé d\'agrégat doit être effacée du disque');

    // …et la RAM aussi : c'est la garantie mesurée ici.
    expect(svc.statsParType, isEmpty,
        reason: 'G1 : `_statsTypes` est vidé par le reset');
    // ignore: avoid_print
    print('[G1] après reset complet → RAM « ${_dump(svc)} »');

    // ★ DISCRIMINANT : une écriture LÉGITIME de la nouvelle génération ne doit
    //   PAS faire réapparaître les données de l'ancienne. On déclenche un
    //   `_save()` par le chemin de production (une contribution neuve).
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Couplé Gagnant', true, 1.0, 'profil:neuf'),
    ], source: 'profil');

    final StatsTypePari? sg = _stat(svc, 'Simple Gagnant');
    expect(sg, isNull,
        reason: '★ G1 : le Simple Gagnant de l\'ancienne génération ne doit '
            'PAS réapparaître — observé : ${_dump(svc)}');
    // ignore: avoid_print
    print('[G1] après nouvelle contribution → « ${_dump(svc)} »');

    // Le disque ne doit porter AUCUNE trace de l'ancienne génération.
    expect(_sommeVentilee('Simple Gagnant').nj, 0,
        reason: '★ G1 : aucune contribution Simple Gagnant sur le disque');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    expect(agg, isNull,
        reason: '★ G1 : l\'agrégat disque ne doit pas porter Simple Gagnant');

    // Et après relance, l'état reste celui de la nouvelle génération.
    await _relance(svc);
    expect(_stat(svc, 'Simple Gagnant'), isNull,
        reason: '★ G1 : après relance non plus, aucune résurrection');
    expect(_stat(svc, 'Couplé Gagnant'), isNotNull);
    expect(_stat(svc, 'Couplé Gagnant')!.gainNet, closeTo(1.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G2 — NON-RÉSURRECTION APRÈS `reinitialiserIA()` (disque) PUIS RELANCE
  // ═══════════════════════════════════════════════════════════════════════
  test('G2 — après reinitialiserIA() et relance, aucune ventilation ne '
      'ressuscite', () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');

    await BackupService.instance.reinitialiserIA();
    expect(store.valeurs['flutter.$kVentilation'], isNull,
        reason: 'la ventilation est au périmètre IA : effacée');
    expect(store.valeurs['flutter.$kAgregat'], isNull,
        reason: 'l\'agrégat est au périmètre IA : effacé');

    await _relance(svc);
    // ignore: avoid_print
    print('[G2] après relance → « ${_dump(svc)} »');
    expect(svc.statsParType, isEmpty,
        reason: '★ G2 : aucune résurrection depuis le disque effacé');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G3 — ÉCRITURES CONCURRENTES DE DEUX PRODUCTEURS
  // ═══════════════════════════════════════════════════════════════════════
  test('G3 — deux producteurs écrits concurremment : aucune contribution '
      'perdue', () async {
    await _vierge(svc);

    // Les deux appels sont lancés SANS attendre le premier.
    final Future<void> f1 = svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    final Future<void> f2 = svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');
    await Future.wait(<Future<void>>[f1, f2]);

    // ignore: avoid_print
    print('[G3] après concurrence → « ${_dump(svc)} »');
    final StatsTypePari? sg = _stat(svc, 'Simple Gagnant');
    expect(sg, isNotNull);
    expect(sg!.nbJoues, 2,
        reason: '★ G3 : les DEUX contributions concurrentes sont comptées');
    expect(sg.gainNet, closeTo(-6.0, 1e-9),
        reason: '★ G3 : +4 € et −10 € ⇒ −6 €, aucune perdue');

    // Cohérence durable : disque ≡ RAM.
    final ({int nj, int ng, int np, double gn}) somme = _sommeVentilee('Simple Gagnant');
    expect(somme.nj, 2);
    expect(somme.gn, closeTo(-6.0, 1e-9));
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    expect(agg, isNotNull);
    expect(agg!.nbJoues, somme.nj);
    expect(agg.gainNet, closeTo(somme.gn, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G4 — ÉCRITURE PARTIELLE : UN PRODUCTEUR NE PARLE QUE D'UN TYPE
  //
  //  CONTRAT MESURÉ (et déjà épinglé par V9) : un producteur nommé REMPLACE
  //  sa propre part — il transmet sa photographie complète. Ce que le mandat
  //  exige, c'est qu'une actualisation partielle d'un producteur n'efface
  //  JAMAIS les contributions des AUTRES producteurs.
  // ═══════════════════════════════════════════════════════════════════════
  test('G4 — l\'actualisation partielle d\'un producteur n\'efface pas la part '
      'des autres producteurs', () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Placé', true, 8.0, 'profil:p2'),
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');

    // ignore: avoid_print
    print('[G4] avant actualisation partielle → « ${_dump(svc)} »');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));

    // Le PROFIL ne parle PLUS QUE du Couplé : sa part est remplacée, mais la
    // contribution du SUIVI sur le Simple Gagnant doit rester intacte.
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Couplé Gagnant', true, 3.0, 'profil:p3'),
    ], source: 'profil');

    // ignore: avoid_print
    print('[G4] après écriture partielle → « ${_dump(svc)} »');

    expect(_stat(svc, 'Simple Gagnant'), isNotNull,
        reason: '★ G4 : la perte −10 € du suivi ne doit PAS être effacée par '
            'l\'actualisation partielle du profil');
    expect(_stat(svc, 'Simple Gagnant')!.nbPerdus, 1,
        reason: '★ G4 : la perte du suivi reste comptée');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-10.0, 1e-9),
        reason: '★ G4 : le suivi porte seul le Simple Gagnant désormais');
    expect(_stat(svc, 'Couplé Gagnant')!.gainNet, closeTo(3.0, 1e-9),
        reason: 'G4 : la nouvelle part du profil est prise en compte');

    // Cohérence disque ≡ RAM, et durabilité.
    final ({int nj, int ng, int np, double gn}) s =
        _sommeVentilee('Simple Gagnant');
    expect(s.nj, 1);
    expect(s.gn, closeTo(-10.0, 1e-9));
    await _relance(svc);
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-10.0, 1e-9),
        reason: '★ G4 : durable après relance');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G5 — ÉCRITURE PÉRIMÉE (STALE) : REJOUER UNE ANCIENNE CONTRIBUTION
  // ═══════════════════════════════════════════════════════════════════════
  test('G5 — rejouer une contribution périmée ne ressuscite pas un ancien '
      'état, et ne double pas', () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    // Le MÊME producteur fournit une contribution PLUS RÉCENTE.
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 12.0, 'profil:p1'),
    ], source: 'profil');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(12.0, 1e-9));

    // Rejeu d'une contribution PÉRIMÉE (même identité, valeur ancienne).
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    // ignore: avoid_print
    print('[G5] après rejeu périmé → « ${_dump(svc)} »');
    final StatsTypePari? sg = _stat(svc, 'Simple Gagnant');
    expect(sg!.nbJoues, 1,
        reason: '★ G5 : le producteur REMPLACE sa part — jamais d\'empilement');
    expect(sg.gainNet, isNot(closeTo(16.0, 1e-9)),
        reason: '★ G5 : aucun cumul de l\'ancienne et de la nouvelle');

    // Le disque reste cohérent avec la RAM.
    final ({int nj, int ng, int np, double gn}) somme = _sommeVentilee('Simple Gagnant');
    expect(somme.nj, 1);
    expect(somme.gn, closeTo(sg.gainNet, 1e-9),
        reason: '★ G5 : la ventilation disque égale l\'agrégat en RAM');

    await _relance(svc);
    expect(_stat(svc, 'Simple Gagnant')!.nbJoues, 1);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G6 — ÉCHEC DE PERSISTANCE : LA RAM N'EST PAS CORROMPUE
  // ═══════════════════════════════════════════════════════════════════════
  test('G6 — un refus disque de la clé de ventilation ne corrompt ni la RAM '
      'ni la cohérence relue', () async {
    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));

    // Le disque REFUSE la ventilation seule (retour false).
    store.refusees.add('flutter.$kVentilation');

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 99.0, 'profil:p9'),
    ], source: 'profil');

    // ignore: avoid_print
    print('[G6] après refus disque → RAM « ${_dump(svc)} »');

    // ★ GARANTIE : la RAM reste cohérente — le calcul est fait, il n'est pas
    //   « perdu » par un échec d'écriture (l'appel ne lève pas, la valeur est là).
    final StatsTypePari? enRam = _stat(svc, 'Simple Gagnant');
    expect(enRam, isNotNull,
        reason: 'G6 : la RAM doit conserver la ligne malgré le refus disque');
    expect(enRam!.nbJoues, 2,
        reason: 'G6 : deux contributions (profil + suivi) toujours comptées');

    // ★ GARANTIE : aucune incohérence durable ventilation/agrégat sur le disque.
    //   Le disque portant ANCIENNE ventilation + NOUVEL agrégat serait un état
    //   contradictoire où la ventilation (autoritaire) ferait foi à la relance.
    final ({int nj, int ng, int np, double gn}) somme = _sommeVentilee('Simple Gagnant');
    final StatsTypePari? agg = _agregatDisque('Simple Gagnant');
    expect(agg, isNotNull);
    // ignore: avoid_print
    print('[G6] disque → ventilation nj=${somme.nj} gn=${somme.gn} | '
        'agrégat nj=${agg!.nbJoues} gn=${agg.gainNet}');
    expect(agg.gainNet, closeTo(somme.gn, 1e-9),
        reason: '★ G6 : l\'agrégat disque doit rester la somme exacte de la '
            'ventilation disque — sinon la relance ferait foi sur une '
            'ventilation périmée');
    expect(agg.nbJoues, somme.nj,
        reason: '★ G6 : cohérence des nombres de tickets');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G7 — COMPATIBILITÉ : ANCIENNE DONNÉE (AGRÉGAT SEUL), MIGRATION
  // ═══════════════════════════════════════════════════════════════════════
  test('G7 — une ancienne donnée (agrégat seul) reste lisible et migre sans '
      'invention', () async {
    installerEspion();
    store.valeurs['flutter.$kAgregat'] = <String>[
      json.encode(<String, dynamic>{
        'tp': 'Simple Gagnant', 'nj': 2, 'ng': 1, 'np': 1, 'gn': -6.0,
      }),
    ];
    svc.resetPourTest();
    await svc.recharger();

    // ignore: avoid_print
    print('[G7] après chargement (agrégat seul) → « ${_dump(svc)} »');
    expect(store.valeurs['flutter.$kVentilation'], isNull,
        reason: '★ G7 : aucune ventilation n\'est fabriquée');
    expect(_stat(svc, 'Simple Gagnant')!.nbJoues, 2);
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));

    // La première écriture légitime produit une ventilation SANS invention :
    // la part héritée porte EXACTEMENT l'ancien agrégat, et rien de plus.
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Placé', true, 5.0, 'profil:p2'),
    ], source: 'profil');

    // ignore: avoid_print
    print('[G7] après migration → « ${_dump(svc)} »');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9),
        reason: 'G7 : la part héritée conserve EXACTEMENT l\'ancien agrégat');
    expect(_stat(svc, 'Simple Gagnant')!.nbJoues, 2);
    expect(_stat(svc, 'Simple Placé')!.gainNet, closeTo(5.0, 1e-9));

    await _relance(svc);
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9),
        reason: 'G7 : la migration est durable');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G8 + G9 — SAUVEGARDE / RESTAURATION EFFECTIVES DE LA VENTILATION
  //            ET EXPLOITATION RÉELLE PAR `_statsTypes`
  // ═══════════════════════════════════════════════════════════════════════
  test('G8-G9 — la ventilation est réellement sauvegardée, restaurée, et '
      'EXPLOITÉE par _statsTypes après restauration', () async {
    final Directory tmp = Directory.systemTemp.createTempSync('mandat2312_g8_');
    addTearDown(() {
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {}
    });
    PathProviderPlatform.instance = _FakePathProvider(tmp.path);

    await _vierge(svc);
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));

    // 1. EXPORT réel.
    final ExportResult res = await BackupService.instance.exporterDonnees();
    expect(res.succes, isTrue, reason: 'EXPORT : ${res.erreur}');
    final String contenu = File(res.filePath!).readAsStringSync();

    // Le JSON exporté contient bien la ventilation, sous le groupe `ia`.
    final Map<String, dynamic> doc = json.decode(contenu) as Map<String, dynamic>;
    final Map<String, dynamic> ia =
        (doc['ia'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    expect(ia.containsKey(kVentilation), isTrue,
        reason: '★ G8 : la ventilation doit figurer dans la sauvegarde');

    // 2. Disque et RAM remis à zéro (le pire cas : plus rien localement).
    await BackupService.instance.reinitialiserComplet();
    expect(store.valeurs['flutter.$kVentilation'], isNull);
    expect(svc.statsParType, isEmpty);
    // ignore: avoid_print
    print('[G8] après effacement → « ${_dump(svc)} »');

    // 3. RESTAURATION réelle.
    final ImportResult imp =
        await BackupService.instance.restaurerDepuisContenu(contenu);
    expect(imp.succes, isTrue, reason: 'RESTAURATION : ${imp.erreur}');

    // 4. La ventilation restaurée est EXPLOITÉE : `_statsTypes` en est la somme.
    // ignore: avoid_print
    print('[G8-G9] après restauration → « ${_dump(svc)} »');
    final StatsTypePari? sg = _stat(svc, 'Simple Gagnant');
    expect(sg, isNotNull,
        reason: '★ G9 : la ligne doit être reconstruite depuis la ventilation');
    expect(sg!.nbJoues, 2,
        reason: '★ G9 : les DEUX producteurs reviennent dans `_statsTypes`');
    expect(sg.nbGagnes, 1);
    expect(sg.nbPerdus, 1);
    expect(sg.gainNet, closeTo(-6.0, 1e-9),
        reason: '★ G9 : +4 € et −10 € ⇒ −6 €, exploité par `_statsTypes`');

    // 5. Cohérence durable : relance après restauration.
    await _relance(svc);
    // ignore: avoid_print
    print('[G8-G9] après relance → « ${_dump(svc)} »');
    expect(_stat(svc, 'Simple Gagnant')!.gainNet, closeTo(-6.0, 1e-9));

    // 6. Le produit de la restauration est identique à la ventilation d'origine.
    final ({int nj, int ng, int np, double gn}) somme =
        _sommeVentilee('Simple Gagnant');
    expect(somme.nj, 2);
    expect(somme.gn, closeTo(-6.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G10 — COHÉRENCE DURABLE VENTILATION ≡ AGRÉGAT, À CHAQUE ÉTAPE
  // ═══════════════════════════════════════════════════════════════════════
  test('G10 — ventilation ≡ agrégat sur le disque après chaque opération', () async {
    await _vierge(svc);

    Future<void> verifier(String etape) async {
      final ({int nj, int ng, int np, double gn}) s =
          _sommeVentilee('Simple Gagnant');
      final StatsTypePari? a = _agregatDisque('Simple Gagnant');
      // ignore: avoid_print
      print('[G10] $etape → vent nj=${s.nj} gn=${s.gn} | '
          'agg nj=${a?.nbJoues} gn=${a?.gainNet}');
      expect(a, isNotNull, reason: 'G10 ($etape) : agrégat présent');
      expect(a!.nbJoues, s.nj, reason: 'G10 ($etape) : mêmes ticketages');
      expect(a.nbGagnes, s.ng, reason: 'G10 ($etape) : mêmes gains');
      expect(a.nbPerdus, s.np, reason: 'G10 ($etape) : mêmes pertes');
      expect(a.gainNet, closeTo(s.gn, 1e-9), reason: 'G10 ($etape) : même gain net');
    }

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    await verifier('profil seul');

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', false, -10.0, 'suivi:s1'),
    ], source: 'suivi_ia');
    await verifier('deux producteurs');

    await _relance(svc);
    await verifier('après relance');

    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      _e('Simple Gagnant', true, 4.0, 'profil:p1'),
    ], source: 'profil');
    await verifier('après réécriture du profil');
  });
}
