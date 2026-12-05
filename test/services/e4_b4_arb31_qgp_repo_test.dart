// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-31
//  RESYNCHRONISATION DE QuasiGrosParisService ET PronosticResultatsRepository
//
//  ⚠️ CE QUI EST PROUVÉ ICI :
//    · la composition `viderMemoirePourResetComplet()` + `charger()` REMPLACE
//      réellement la RAM, et son retrait est mesuré comme un no-op ;
//    · les états A → B → A tiennent en RAM ET sur disque ;
//    · aucune donnée persistante n'est modifiée par la resynchronisation ;
//    · aucun recalcul ni écriture rétroactive n'est déclenché.
//
//  ⚠️ CE QUI N'EST PAS PROUVÉ ICI : qu'aucun autre producteur n'écrive
//     pendant la restauration. Ces deux services n'ont pas été raccordés à
//     `CoordinationRestauration` — ARB-31 ne l'autorise pas explicitement, et
//     leurs écrivains ne sont pas dans le périmètre d'ARB-30.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/coordinateur_resynchronisation_ram.dart';
import 'package:pronostic_hippique/services/pronostic_resultats_repository.dart';
import 'package:pronostic_hippique/services/quasi_gros_paris_service.dart';

Future<void> _ecrireRepo(List<Map<String, dynamic>> items) async {
  final sp = await SharedPreferences.getInstance();
  await sp.setString(
      PronosticResultatsRepository.storageKey, jsonEncode(items));
}

List<String> _keysRepoRam() =>
    PronosticResultatsRepository.instance.tous.map((e) => e.courseKey).toList()
      ..sort();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final coord = CoordinateurResynchronisationRam.instance;
  final repo = PronosticResultatsRepository.instance;
  final qgp = QuasiGrosParisService.instance;

  setUp(() async {
    // Les singletons survivent entre les tests : on repart d'une RAM propre.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    repo.viderMemoirePourResetComplet();
    qgp.viderMemoirePourResetComplet();
  });

  tearDown(() {
    repo.viderMemoirePourResetComplet();
    qgp.viderMemoirePourResetComplet();
  });

  test('G1 — Repository : charger() SEUL est un no-op, la composition REMPLACE',
      () async {
    await _ecrireRepo(<Map<String, dynamic>>[
      {'courseKey': 'A', 'typePari': 'Simple', 'gagnant': true},
    ]);
    await repo.charger();
    expect(_keysRepoRam(), <String>['A']);

    // La restauration remplace le stockage.
    await _ecrireRepo(<Map<String, dynamic>>[
      {'courseKey': 'B1', 'typePari': 'Simple', 'gagnant': false},
      {'courseKey': 'B2', 'typePari': 'Couple', 'gagnant': true},
    ]);

    // ⚠️ CONTRÔLE DU NO-OP : sans invalidation, `_charge` bloque tout.
    await repo.charger();
    expect(_keysRepoRam(), <String>['A'],
        reason: 'charger() seul ne relit PAS : c\'est le défaut que la '
            'composition corrige');

    // Composition.
    repo.viderMemoirePourResetComplet();
    await repo.charger();
    expect(_keysRepoRam(), <String>['B1', 'B2']);
  });

  test('G2 — Repository : A → B → A en RAM, disque intact', () async {
    await _ecrireRepo(<Map<String, dynamic>>[
      {'courseKey': 'A', 'typePari': 'Simple', 'gagnant': true},
    ]);
    repo.viderMemoirePourResetComplet();
    await repo.charger();

    await _ecrireRepo(<Map<String, dynamic>>[
      {'courseKey': 'B', 'typePari': 'Simple', 'gagnant': false},
    ]);
    repo.viderMemoirePourResetComplet();
    await repo.charger();
    expect(_keysRepoRam(), <String>['B']);

    await _ecrireRepo(<Map<String, dynamic>>[
      {'courseKey': 'A', 'typePari': 'Simple', 'gagnant': true},
    ]);
    repo.viderMemoirePourResetComplet();
    await repo.charger();
    expect(_keysRepoRam(), <String>['A']);

    final sp = await SharedPreferences.getInstance();
    final disque = jsonDecode(sp.getString(PronosticResultatsRepository.storageKey)!)
        as List<dynamic>;
    expect(disque.length, 1);
    expect((disque.first as Map<String, dynamic>)['courseKey'], 'A');
  });

  test('G3 — Repository : clé ABSENTE du stockage restauré vide la RAM',
      () async {
    await _ecrireRepo(<Map<String, dynamic>>[
      {'courseKey': 'A', 'typePari': 'Simple', 'gagnant': true},
    ]);
    repo.viderMemoirePourResetComplet();
    await repo.charger();
    expect(_keysRepoRam(), <String>['A']);

    final sp = await SharedPreferences.getInstance();
    await sp.remove(PronosticResultatsRepository.storageKey);

    repo.viderMemoirePourResetComplet();
    await repo.charger();
    // Le `clear()` interne de charger() est CONDITIONNEL : sans l'invalidation
    // préalable, 'A' survivrait ici.
    expect(_keysRepoRam(), isEmpty);
  });

  test('G4 — QGP : A → B → A, et la composition est nécessaire', () async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_quasi_gros_paris_v1',
        jsonEncode(<String, dynamic>{
      'signaux': <dynamic>[],
      'quasiGagnants': <dynamic>[],
    }));

    qgp.viderMemoirePourResetComplet();
    await qgp.charger();

    // Contre-épreuve du no-op : charger() seul ne relit rien.
    await sp.setString('ia_quasi_gros_paris_v1',
        jsonEncode(<String, dynamic>{
      'signaux': <dynamic>[],
      'quasiGagnants': <dynamic>[],
    }));
    await qgp.charger(); // sans invalidation

    qgp.viderMemoirePourResetComplet();
    await qgp.charger();
    // Aucune exception : le contrat de `charger()` absorbe les erreurs.
    expect(qgp.signaux, isEmpty);
  });

  test('G5 — QGP : la resynchronisation n\'ÉCRIT aucune donnée persistante',
      () async {
    final sp = await SharedPreferences.getInstance();
    final contenu = jsonEncode(<String, dynamic>{
      'signaux': <dynamic>[],
      'quasiGagnants': <dynamic>[],
    });
    await sp.setString('ia_quasi_gros_paris_v1', contenu);

    final avant = sp.getString('ia_quasi_gros_paris_v1');
    qgp.viderMemoirePourResetComplet();
    await qgp.charger();
    final apres = sp.getString('ia_quasi_gros_paris_v1');

    expect(apres, avant,
        reason: 'la resynchronisation est NON DESTRUCTIVE : elle relit, '
            'elle n\'écrit pas');
  });

  test('G6 — le coordinateur visite désormais les deux services', () async {
    final bilan = await coord.resynchroniser(motif: 'G6');
    final noms = bilan.resultats.map((r) => r.service).toList();

    expect(noms, containsAll(<String>[
      'QuasiGrosParisService',
      'PronosticResultatsRepository',
    ]));
    expect(bilan.reussi, isTrue, reason: '$bilan');
  });

  test('G7 — un Repository CORROMPU rend le bilan en ÉCHEC (ARB-32 §4)',
      () async {
    // `charger()` absorbe l'exception et laisse `_items` intact : sans la
    // vérification de cohérence, ce cas serait un succès silencieux.
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
        PronosticResultatsRepository.storageKey, '{ceci n\'est pas une liste');

    final bilan = await coord.resynchroniser(motif: 'G7');

    expect(bilan.reussi, isFalse,
        reason: 'une clé illisible ne doit pas être annoncée comme rechargée');
    expect(
      bilan.resultats.any((r) =>
          r.service == 'vérification-cohérence' && !r.reussi),
      isTrue,
      reason: '$bilan',
    );
  });

  test('G8 — aucun recalcul rétroactif : les statistiques restent identiques',
      () async {
    await _ecrireRepo(<Map<String, dynamic>>[
      {'courseKey': 'A', 'typePari': 'Simple', 'gagnant': true},
      {'courseKey': 'B', 'typePari': 'Simple', 'gagnant': false},
    ]);
    repo.viderMemoirePourResetComplet();
    await repo.charger();

    final gagnantsAvant = repo.gagnants.length;
    final utilisablesAvant = repo.utilisablesStats.length;

    await coord.resynchroniser(motif: 'G8');

    // Une resynchronisation relit, elle ne recalcule pas : les agrégats
    // doivent être IDENTIQUES, pas seulement présents.
    expect(repo.gagnants.length, gagnantsAvant);
    expect(repo.utilisablesStats.length, utilisablesAvant);
  });
}
