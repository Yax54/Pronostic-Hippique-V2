// ═══════════════════════════════════════════════════════════════════════════
//  TG102 — LABORATOIRE IA : le filtre « Obstacle » ne doit EXCLURE aucune
//          des trois disciplines réelles d'obstacle
//
//  DÉFAUT MESURÉ (audit du 24/12, famille « catégorie silencieusement
//  exclue », BLOC 2) :
//    `SimulationService._matchDisc` comparait le libellé du pronostic à
//    « haies » / « steeple » / « obstacle ». Or `ZoneTurfService.
//    _pmuDisciplineToZt` (l.3227) produit les libellés « Haies »,
//    « Steeple Chase » et « Cross » — il n'émet JAMAIS le mot « obstacle ».
//    « Cross » n'était donc reconnu par AUCUNE des trois branches :
//    choisir le filtre « Obstacle » dans le Laboratoire écartait
//    silencieusement TOUTES les courses de cross-country.
//
//  CLASSIFICATION MÉTIER (rappel de la consigne) :
//    Galop = Plat ∪ Obstacle ; Obstacle = Haies ∪ Steeple-chase ∪ Cross ;
//    Trot = Attelé ∪ Monté.
//
//  Ce fichier mesure le filtre par le SERVICE RÉEL (`simuler`), pas par une
//  reconstitution : c'est le consommateur qui est témoin.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/simulation_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/simulation_service.dart';

const List<String> kNumeros = <String>['1', '2', '3', '4', '5', '6'];

ScoresCriteres _uniforme(double v) => ScoresCriteres(
      forme: v, gains: v, record: v, cote: v, constance: v, victoires: v,
      discipline: v, distSpec: v, jockey: v, repos: v, hippo: v,
      entraineur: v, elo: v, terrain: v, divergence: v, poidsRel: v,
      progression: v, mouvCote: v, placeDepart: v,
    );

IaPronostic _course(String cle, String discipline) {
  final DateTime date = DateTime.now().subtract(const Duration(days: 2));
  return IaPronostic(
    courseKey: cle,
    nomCourse: 'PRIX $cle',
    hippodrome: 'AUTEUIL',
    discipline: discipline,
    datePronostic: date,
    scoresIA: const <String, double>{
      '1': 90, '2': 80, '3': 70, '4': 60, '5': 50, '6': 40,
    },
    scoresCriteres: <String, ScoresCriteres>{
      for (int i = 0; i < kNumeros.length; i++)
        kNumeros[i]: _uniforme(90.0 - 10.0 * i),
    },
    varianceScores: 12.0,
    confiancePredite: 70.0,
    typePariConseille: 'Simple Gagnant',
    favoriIaNom: 'CHEVAL_1',
    arriveeReelle: const <int>[1, 2, 3, 4, 5],
    dateResultat: date.add(const Duration(hours: 2)),
    resultatsReels: true,
    scorePerformance: 50.0,
  );
}

Map<String, Object> _prefs(List<IaPronostic> pronostics) => <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode(<String, dynamic>{
        'forme': 0.25, 'gains': 0.13, 'record': 0.10, 'cote': 0.08,
        'constance': 0.09, 'victoires': 0.04, 'discipline': 0.02,
        'distSpec': 0.08, 'jockey': 0.07, 'repos': 0.03, 'hippo': 0.04,
        'entraineur': 0.04, 'elo': 0.05, 'terrain': 0.05, 'divergence': 0.04,
        'poidsRel': 0.03, 'progression': 0.03, 'mouvCote': 0.06,
        'placeDepart': 0.03, 'nbMisesAJour': 0, 'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode(<String, dynamic>{}),
      'ia_pronostics_v2_gz': base64Encode(GZipCodec().encode(utf8
          .encode(json.encode(pronostics.map((p) => p.toJson()).toList())))),
    };

Future<int> _nbCoursesVues(
  String filtre, {
  required List<IaPronostic> pronostics,
}) async {
  SharedPreferences.setMockInitialValues(_prefs(pronostics));
  await IaMemoryService.instance.recharger();
  final SimulationResultat r = SimulationService.instance
      .simuler(SimulationParams(discipline: filtre));
  return r.apres.nbCourses;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Les SIX libellés réellement produits par `_pmuDisciplineToZt`.
  final List<IaPronostic> corpus = <IaPronostic>[
    _course('R1C1_10122026', 'Plat'),
    _course('R1C2_10122026', 'Haies'),
    _course('R1C3_10122026', 'Steeple Chase'),
    _course('R1C4_10122026', 'Cross'),
    _course('R1C5_10122026', 'Attelé'),
    _course('R1C6_10122026', 'Monté'),
  ];

  test('TG102-a — filtre « Obstacle » : Haies ET Steeple Chase ET Cross', () async {
    final int n = await _nbCoursesVues('Obstacle', pronostics: corpus);
    // ignore: avoid_print
    print('[TG102-a] filtre Obstacle -> nbCourses=$n (attendu 3)');
    expect(n, 3,
        reason: '★ les trois disciplines d\'obstacle doivent être retenues');
  });

  test('TG102-b — filtre « Toutes » : les six libellés sont vus', () async {
    final int n = await _nbCoursesVues('Toutes', pronostics: corpus);
    // ignore: avoid_print
    print('[TG102-b] filtre Toutes -> nbCourses=$n (attendu 6)');
    expect(n, 6);
  });

  test('TG102-c — filtre « Plat » : le seul Plat', () async {
    final int n = await _nbCoursesVues('Plat', pronostics: corpus);
    // ignore: avoid_print
    print('[TG102-c] filtre Plat -> nbCourses=$n (attendu 1)');
    expect(n, 1);
  });

  test('TG102-d — filtre « Trot » : Attelé et Monté, sans obstacle', () async {
    final int n = await _nbCoursesVues('Trot', pronostics: corpus);
    // ignore: avoid_print
    print('[TG102-d] filtre Trot -> nbCourses=$n (attendu 2)');
    expect(n, 2);
  });

  test('TG102-e — le cross-country SEUL est vu par « Obstacle »', () async {
    final int n = await _nbCoursesVues('Obstacle',
        pronostics: <IaPronostic>[_course('R1C1_10122026', 'Cross')]);
    // ignore: avoid_print
    print('[TG102-e] Obstacle sur un seul Cross -> nbCourses=$n (attendu 1)');
    expect(n, 1,
        reason: '★ c\'était le cas ÉCARTÉ SILENCIEUSEMENT avant le correctif');
  });

  test('TG102-f — le cross-country SEUL n\'est PAS un plat', () async {
    final int n = await _nbCoursesVues('Plat',
        pronostics: <IaPronostic>[_course('R1C1_10122026', 'Cross')]);
    // ignore: avoid_print
    print('[TG102-f] Plat sur un seul Cross -> nbCourses=$n (attendu 0)');
    expect(n, 0);
  });
}
