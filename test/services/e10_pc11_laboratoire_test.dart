// É10 renforcée / PC-11 — Laboratoire IA (NA-14, NA-15).
//
// NA-15 : TOP3 / TOP5 = part des n premiers du classement arrivés dans les n
//         premières places. L'ancienne définition (« au moins un cheval en
//         commun ») valait 100 % dans tous les cas ci-dessous.
// NA-14 : la référence « avant » est la même simulation à multiplicateurs
//         neutres. À réglage neutre, « avant » et « après » sont égaux, même
//         quand le classement enregistré à l'époque diffère du classement
//         recalculé avec les poids d'aujourd'hui.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/simulation_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/simulation_service.dart';

const List<String> kNumeros = <String>['1', '2', '3', '4', '5', '6'];

/// Un cheval dont TOUS les critères valent [v] : son score simulé vaut [v]
/// quels que soient les poids, tant que les multiplicateurs sont neutres.
ScoresCriteres uniforme(double v) => ScoresCriteres(
      forme: v, gains: v, record: v, cote: v, constance: v, victoires: v,
      discipline: v, distSpec: v, jockey: v, repos: v, hippo: v,
      entraineur: v, elo: v, terrain: v, divergence: v, poidsRel: v,
      progression: v, mouvCote: v, placeDepart: v,
    );

/// Tous les critères à [base], sauf la forme à [forme].
ScoresCriteres formeSeule(double forme, double base) => ScoresCriteres(
      forme: forme, gains: base, record: base, cote: base, constance: base,
      victoires: base, discipline: base, distSpec: base, jockey: base,
      repos: base, hippo: base, entraineur: base, elo: base, terrain: base,
      divergence: base, poidsRel: base, progression: base, mouvCote: base,
      placeDepart: base,
    );

/// Classement simulé neutre : 1, 2, 3, 4, 5, 6 (scores 90, 80, 70, 60, 50, 40).
/// Avec [formeDu6], le 6 garde 40 partout sauf en forme.
Map<String, ScoresCriteres> criteresOrdonnes({double formeDu6 = 40}) =>
    <String, ScoresCriteres>{
      for (var i = 0; i < kNumeros.length; i++)
        kNumeros[i]: i == 5 ? formeSeule(formeDu6, 40) : uniforme(90.0 - 10.0 * i),
    };

IaPronostic course(
  String cle,
  List<int> arrivee, {
  Map<String, double>? scoresEnregistres,
  Map<String, ScoresCriteres>? criteres,
}) {
  final date = DateTime.now().subtract(const Duration(days: 2));
  return IaPronostic(
    courseKey: cle,
    nomCourse: 'PRIX $cle',
    hippodrome: 'VINCENNES',
    discipline: 'Trot Attelé',
    datePronostic: date,
    scoresIA: scoresEnregistres ??
        const <String, double>{
          '1': 90, '2': 80, '3': 70, '4': 60, '5': 50, '6': 40,
        },
    scoresCriteres: criteres ?? criteresOrdonnes(),
    varianceScores: 12.0,
    confiancePredite: 70.0,
    typePariConseille: 'Simple Gagnant',
    favoriIaNom: 'CHEVAL_1',
    arriveeReelle: arrivee,
    dateResultat: date.add(const Duration(hours: 2)),
    resultatsReels: true,
    scorePerformance: 50.0,
  );
}

Map<String, Object> prefs(List<IaPronostic> pronostics) => <String, Object>{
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SimulationResultat> simuler(
    List<IaPronostic> pronostics, [
    SimulationParams params = const SimulationParams(),
  ]) async {
    SharedPreferences.setMockInitialValues(prefs(pronostics));
    await IaMemoryService.instance.recharger();
    expect(IaMemoryService.instance.pronostics.length, pronostics.length,
        reason: 'témoin : les pronostics de test sont bien en mémoire');
    return SimulationService.instance.simuler(params);
  }

  group('PC-11 / NA-15 — TOP3 et TOP5 du Laboratoire', () {
    test('L-01 — part des n premiers dans les n premières places', () async {
      // Classement simulé : 1, 2, 3, 4, 5, 6.
      final r = await simuler(<IaPronostic>[
        course('R1C1_10122026', <int>[1, 2, 3, 4, 5]), // top3 3/3, top5 5/5
        course('R1C2_10122026', <int>[1, 2, 6, 3, 4]), // top3 2/3, top5 4/5
        course('R1C3_10122026', <int>[1, 6, 5, 4, 2]), // top3 1/3, top5 4/5
      ]);
      expect(r.apres.nbCourses, 3);
      // Ancienne définition : 100 % et 100 % (un cheval commun suffisait).
      expect(r.apres.top3, closeTo((3 + 2 + 1) / 9 * 100, 1e-9));
      expect(r.apres.top5, closeTo((5 + 4 + 4) / 15 * 100, 1e-9));
      expect(r.apres.top1, closeTo(100, 1e-9));
    });

    test('L-02 — l\'ordre n\'est pas exigé à l\'intérieur des n places',
        () async {
      final r = await simuler(<IaPronostic>[
        course('R1C1_10122026', <int>[3, 1, 2, 5, 4]),
      ]);
      expect(r.apres.top3, closeTo(100, 1e-9));
      expect(r.apres.top5, closeTo(100, 1e-9));
      expect(r.apres.top1, closeTo(0, 1e-9), reason: 'le favori n\'a pas gagné');
    });

    test('L-03 — une arrivée trop courte n\'entre pas dans la mesure',
        () async {
      // Trois places publiées seulement : le TOP5 n'est pas mesurable sur
      // cette course et ne doit pas tirer la moyenne vers le bas.
      final r = await simuler(<IaPronostic>[
        course('R1C1_10122026', <int>[1, 2, 3]),
        course('R1C2_10122026', <int>[1, 2, 6, 3, 4]),
      ]);
      expect(r.apres.top3, closeTo((3 + 2) / 6 * 100, 1e-9));
      expect(r.apres.top5, closeTo(4 / 5 * 100, 1e-9),
          reason: 'seule la seconde course est mesurée à cinq places');
      // Aucune course mesurable : 0, sans division par zéro.
      final vide = await simuler(<IaPronostic>[
        course('R1C1_10122026', <int>[1, 2]),
      ]);
      expect(vide.apres.top3, 0);
      expect(vide.apres.top5, 0);
    });
  });

  group('PC-11 / NA-14 — référence à multiplicateurs neutres', () {
    // Les scores ENREGISTRÉS à l'époque classent 6, 5, 4, 3, 2, 1 : l'inverse
    // du classement recalculé aujourd'hui. Avec l'ancienne référence, « avant »
    // (scores enregistrés) et « après » (recalcul) différaient déjà au neutre.
    const inverses = <String, double>{
      '1': 40, '2': 50, '3': 60, '4': 70, '5': 80, '6': 90,
    };
    List<IaPronostic> jeu({double formeDu6 = 40}) => <IaPronostic>[
          course('R1C1_10122026', <int>[1, 2, 3, 4, 5],
              scoresEnregistres: inverses,
              criteres: criteresOrdonnes(formeDu6: formeDu6)),
          course('R1C2_10122026', <int>[1, 2, 6, 3, 4],
              scoresEnregistres: inverses,
              criteres: criteresOrdonnes(formeDu6: formeDu6)),
        ];

    void egaux(SimBloc a, SimBloc b) {
      expect(a.nbCourses, b.nbCourses);
      expect(a.nbCoursesRoi, b.nbCoursesRoi);
      expect(a.top1, b.top1);
      expect(a.top3, b.top3);
      expect(a.top5, b.top5);
      expect(a.roi, b.roi);
      expect(a.gainNet, b.gainNet);
      expect(a.outsiders, b.outsiders);
    }

    test('L-04 — réglage neutre : « avant » = « après », sur les 3 périodes',
        () async {
      final r = await simuler(jeu());
      egaux(r.avant, r.apres);
      egaux(r.avant30j, r.apres30j);
      egaux(r.avant7j, r.apres7j);
      // La référence est bien le recalcul (1 en tête), pas les scores
      // enregistrés (6 en tête, qui donneraient top1 = 0).
      expect(r.avant.top1, closeTo(100, 1e-9));
      expect(r.avant.nbCourses, 2);
    });

    test('L-05 — un multiplicateur explicite à 1,00 est neutre', () async {
      final r = await simuler(
          jeu(),
          const SimulationParams(
              multiplicateurs: <String, double>{'f': 1.0, 'c': 1.0}));
      egaux(r.avant, r.apres);
    });

    test('L-06 — un curseur déplacé ne change que « après »', () async {
      // Le 6 a une forme de 100 et tout le reste à 40. Au neutre il est
      // dernier ; en ne gardant que la forme, il passe premier.
      final List<IaPronostic> j = jeu(formeDu6: 100);
      final neutre = await simuler(j);
      expect(neutre.apres.top1, closeTo(100, 1e-9),
          reason: 'témoin : au neutre le 6 reste derrière le 1');

      final seuleForme = <String, double>{
        for (final k in kCleCourtVersLong.keys) k: k == 'f' ? 1.0 : 0.0,
      };
      final r = await simuler(j, SimulationParams(multiplicateurs: seuleForme));
      egaux(r.avant, neutre.avant);
      expect(r.avant.top1, closeTo(100, 1e-9));
      expect(r.apres.top1, closeTo(0, 1e-9),
          reason: 'le 6 est passé favori et n\'a gagné aucune course');
      // Valeurs calculées à la main. Classement simulé : 6, 1, 2, 3, 4, 5.
      //   course 1 (1-2-3-4-5) : TOP3 2/3, TOP5 4/5 ;
      //   course 2 (1-2-6-3-4) : TOP3 3/3, TOP5 5/5.
      // Au neutre (1, 2, 3, 4, 5, 6) : 3/3 et 2/3, puis 5/5 et 4/5. Les
      // moyennes sont donc égales ici : le curseur déplace les chevaux d'une
      // course à l'autre sans changer le total. Seul le TOP1 le révèle.
      expect(r.apres.top3, closeTo((2 + 3) / 6 * 100, 1e-9));
      expect(r.apres.top5, closeTo((4 + 5) / 10 * 100, 1e-9));
      expect(r.avant.top3, closeTo((3 + 2) / 6 * 100, 1e-9));
      expect(r.avant.top5, closeTo((5 + 4) / 10 * 100, 1e-9));
    });
  });
}
