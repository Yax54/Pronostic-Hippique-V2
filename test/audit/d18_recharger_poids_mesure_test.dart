// MESURE D18 + MESURE §11 — `IaMemoryService` : recharger(), poids, projection JSON.
//
// OBJET 1 (D18, rapport n°19 §4.5) :
//   `recharger()` affecte `_poids = IaMemoryService.poidsInitiauxV6()` AVANT `_load()`.
//   Question : `_load()` restitue-t-il les poids appris, ou les poids par défaut
//   survivent-ils — auquel cas le prochain `_save()` écraserait le disque ?
//
// OBJET 2 (consigne §11) :
//   « Vérifier qu'une conversion JSON ne déclenche pas de projection, normalisation
//     ou modification involontaire des poids. »
//   `fromJson` peut appeler `clamp()` : il faut MESURER si les 19 valeurs
//   ressortent identiques à l'entrée, et quels champs annexes sont modifiés.
//
// CE QUE CE TEST N'AFFIRME PAS :
//   - il ne simule pas le chemin réel d'apprentissage (il n'y a pas de résultats) ;
//   - il mesure le couple (recharger + _save) isolément.
//
// Script CONSERVÉ dans le dépôt (règle §24 : conserver les scripts exécutés).

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';

/// Les 19 critères, avec des valeurs distinctes et NON symétriques.
/// Toutes sont dans [0,1] et la somme vaut volontairement ~0.83 (≠ 1.0)
/// pour qu'une renormalisation soit détectable.
const Map<String, double> _valeursApprises = <String, double>{
  'forme': 0.71,
  'gains': 0.02,
  'record': 0.93,
  'cote': 0.11,
  'constance': 0.44,
  'victoires': 0.55,
  'discipline': 0.66,
  'distSpec': 0.77,
  'jockey': 0.88,
  'repos': 0.19,
  'hippo': 0.21,
  'entraineur': 0.23,
  'elo': 0.25,
  'terrain': 0.27,
  'divergence': 0.29,
  'poidsRel': 0.31,
  'progression': 0.33,
  'mouvCote': 0.35,
  'placeDepart': 0.37,
};

Map<String, dynamic> _blobAppris() => <String, dynamic>{
      ..._valeursApprises,
      'nbMisesAJour': 123,
      'calibrationScore': 57.5,
      'nbJourneesAtypiquesParMois': <String, dynamic>{'2026-11': 1, '2026-12': 2},
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  /// Lit le blob `ia_poids_v3` tel qu'il est SUR DISQUE (par la même API que
  /// l'application : `getString` rend la valeur logique, le préfixe physique
  /// est géré par le greffon).
  Future<Map<String, dynamic>?> blobSurDisque() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('ia_poids_v3');
    if (raw == null) return null;
    try {
      final d = json.decode(raw);
      return d is Map<String, dynamic>
          ? d
          : <String, dynamic>{'__type__': '${d.runtimeType}'};
    } catch (e) {
      return <String, dynamic>{'__illisible__': true, '__brut__': raw};
    }
  }

  /// Déclencheur PUBLIC réel de `_save()`, sans effet de bord métier :
  /// `mettreAJourStatsTypes([])` recalcule des stats vides puis `await _save()`.
  Future<void> declencherSave() =>
      IaMemoryService.instance.mettreAJourStatsTypes(<Map<String, dynamic>>[]);

  // ════════════════════════════════════════════════════════════════════════
  //  H1 — blob VALIDE : les valeurs doivent ressortir IDENTIQUES (aucune projection)
  // ════════════════════════════════════════════════════════════════════════
  test('H1 : blob valide => recharger() restitue les valeurs SANS projection',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ia_poids_v3': json.encode(_blobAppris()),
    });

    final svc = IaMemoryService.instance;
    await svc.recharger();

    final obtenu = svc.poids.toJson();

    print('=== H1 : restitution sans projection ===');
    var identiques = 0;
    final ecarts = <String>[];
    _valeursApprises.forEach((cle, attendu) {
      final valeur = obtenu[cle];
      if (valeur == attendu) {
        identiques++;
      } else {
        ecarts.add('$cle : attendu=$attendu obtenu=$valeur');
      }
    });
    print('19 criteres identiques : $identiques / 19');
    if (ecarts.isNotEmpty) {
      print('ECARTS :');
      for (final e in ecarts) {
        print('  $e');
      }
    }
    print('nbMisesAJour attendu=123 obtenu=${obtenu['nbMisesAJour']}');
    print('calibrationScore attendu=57.5 obtenu=${obtenu['calibrationScore']}');
    print('compteur atypiques obtenu=${obtenu['nbJourneesAtypiquesParMois']}');

    // MESURE : aucun critère ne doit être projeté.
    expect(identiques, 19,
        reason: 'H1 : les 19 poids doivent ressortir IDENTIQUES au blob');
    // MESURE : les champs annexes doivent aussi survivre.
    expect(obtenu['nbMisesAJour'], 123,
        reason:
            'H1 : le compteur de mises à jour ne doit pas être réinitialisé');
    expect(obtenu['calibrationScore'], 57.5,
        reason: 'H1 : la calibration ne doit pas être ramenée au défaut');
  });

  // ════════════════════════════════════════════════════════════════════════
  //  H2 — blob ABSENT : table d'usine, et recharger() n'écrit pas
  // ════════════════════════════════════════════════════════════════════════
  test('H2 : blob absent => table d usine, et recharger() N ECRIT PAS',
      () async {
    final svc = IaMemoryService.instance;
    await svc.recharger();

    final obtenu = svc.poids.toJson();
    // `recharger()` pose `IaMemoryService.poidsInitiauxV6()`, PAS `defaut()`.
    // `effectif()` = defaut() puis clamp() = normaliser() = projeter() -> SOMME 1,00.
    final effectif = IaMemoryService.poidsInitiauxV6().toJson();
    final defaut = IaPoidsAdaptatifs.defaut().toJson();
    final blob = await blobSurDisque();

    print('=== H2 : blob absent ===');
    print('forme obtenu=${obtenu['forme']}');
    print('forme effectif()=${effectif['forme']} (ce que recharger() pose)');
    print(
        'forme defaut()  =${defaut['forme']} (reference BRUTE, non utilisee ici)');
    print('blob sur disque apres recharger() = $blob');

    expect(obtenu['forme'], effectif['forme'],
        reason: 'H2 : recharger() pose la table EFFECTIVE (Σ=1,00)');
    expect(blob, isNull,
        reason: 'H2 : recharger() seul ne doit créer aucun blob');
  });

  // ════════════════════════════════════════════════════════════════════════
  //  H3 — blob CORROMPU : que devient _poids, et le blob survit-il à recharger() ?
  // ════════════════════════════════════════════════════════════════════════
  test('H3 : blob corrompu => table d usine + anomalie tracee + blob INTACT',
      () async {
    const corrompu = '{"forme": 0.71, "gains":'; // JSON tronqué
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ia_poids_v3': corrompu,
    });

    final svc = IaMemoryService.instance;
    await svc.recharger();

    final obtenu = svc.poids.toJson();
    final effectif = IaMemoryService.poidsInitiauxV6().toJson();
    final blob = await blobSurDisque();

    print('=== H3 : blob corrompu, apres recharger() SEUL ===');
    print('forme obtenu=${obtenu['forme']} effectif()=${effectif['forme']}');
    print('anomalies tracees = ${svc.anomaliesRestaurationPoids}');
    print('blob disque illisible = ${blob?['__illisible__']}');
    print('blob disque brut = ${blob?['__brut__']}');

    expect(obtenu['forme'], effectif['forme'],
        reason: 'H3 : la table EFFECTIVE est utilisée faute de blob lisible');
    expect(svc.anomaliesRestaurationPoids, isNotEmpty,
        reason: 'H3 : une anomalie doit être TRACÉE');
    expect(blob?['__illisible__'], isTrue,
        reason: 'H3 : recharger() seul ne doit pas écraser le blob illisible');
  });

  // ════════════════════════════════════════════════════════════════════════
  //  H3b — blob CORROMPU puis _save() : écrasement silencieux ?
  //        C'EST LE CŒUR DE D18.
  // ════════════════════════════════════════════════════════════════════════
  test('H3b : blob corrompu puis _save() => MESURE de l ecrasement', () async {
    const corrompu = '{"forme": 0.71, "gains":';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ia_poids_v3': corrompu,
    });

    final svc = IaMemoryService.instance;
    await svc.recharger();

    final avant = await blobSurDisque();
    print('=== H3b ===');
    print('blob AVANT _save() = ${avant?['__brut__']}');

    await declencherSave();

    final apres = await blobSurDisque();
    print('blob APRES _save() = $apres');

    final ecrase = apres != null && apres['__illisible__'] != true;
    print('>>> BLOB ECRASE PAR LA TABLE PAR DEFAUT = $ecrase');
    if (ecrase) {
      print('>>> forme sur disque apres = ${apres['forme']}');
      print('>>> L ANOMALIE EST-ELLE ENCORE VISIBLE ? '
          '${svc.anomaliesRestaurationPoids}');
    }

    expect(apres, isNotNull,
        reason: 'H3b : le blob doit exister après _save()');
    // On consigne le fait sans faire échouer le test : c'est une MESURE.
    expect(ecrase, isTrue,
        reason: 'H3b : D18 attendu CONFIRMÉ — le blob corrompu est remplacé '
            'par la table par défaut au premier _save()');
  });

  // ════════════════════════════════════════════════════════════════════════
  //  H4 — D18 proprement dit : les poids APPRIS survivent-ils à recharger()+_save ?
  // ════════════════════════════════════════════════════════════════════════
  test('H4 : poids appris => recharger() puis _save() ne doit PAS les perdre',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ia_poids_v3': json.encode(_blobAppris()),
    });

    final svc = IaMemoryService.instance;
    await svc.recharger();
    await declencherSave();

    final apres = await blobSurDisque();
    print('=== H4 : poids appris, recharger() + _save() ===');
    print('blob apres = $apres');

    var perdus = 0;
    _valeursApprises.forEach((cle, attendu) {
      if (apres?[cle] != attendu) {
        perdus++;
        print('  PERDU $cle : attendu=$attendu obtenu=${apres?[cle]}');
      }
    });
    print('>>> nb criteres perdus = $perdus / 19');
    print('>>> nbMisesAJour apres = ${apres?['nbMisesAJour']}');

    expect(perdus, 0,
        reason: 'H4 : aucun poids appris ne doit être ramené au défaut');
  });
}
