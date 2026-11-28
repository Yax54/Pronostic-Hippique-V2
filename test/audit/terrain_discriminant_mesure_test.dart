// ═══════════════════════════════════════════════════════════════════════════
//  POURQUOI `terrain` RESTE À 50 ALORS QUE LA DONNÉE EXISTE
//
//  MESURE PRÉALABLE (diagnostic_19_criteres_version_ref) :
//      terrain non vide : 251/452 partants (55,5 %)
//      score terrain    : moyenne 50.00 · écart-type 0.0000 · 1 valeur
//
//  ⇒ La donnée d'entrée EXISTE, mais le score est CONSTANT. Ce n'est pas une
//    neutralité légitime (absence de donnée) : c'est une rupture de liaison.
//
//  Ce fichier mesure LAQUELLE des deux causes possibles est la bonne :
//    (a) `course.piste` vide  → `scoreTerrain` sort immédiatement à 50 ;
//    (b) `course.piste` non vide mais clé incompatible avec le stockage.
//
//  ⚠️ AUCUNE FORMULE N'EST MODIFIÉE ICI. On mesure, on ne corrige pas.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';

import '../support/corpus_pmu_replay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('terrain — la donnée existe-t-elle, et pourquoi le score ne bouge pas',
      () async {
    final List<CorpusCourse> toutes = chargerManifeste();
    int partants = 0;
    int csvNonVide = 0;
    int pisteNonVide = 0;
    int csvEtPiste = 0;
    int scoreDifferencie = 0;
    final Map<String, int> pisteValeurs = <String, int>{};
    final List<String> exemples = <String>[];

    for (final CorpusCourse c in toutes) {
      purgerProducteur();
      late List<ZtReunion> reunions;
      try {
        reunions = await rejouerCourse(c);
      } catch (_) {
        continue;
      }
      for (final ZtReunion r in reunions) {
        for (final ZtCourse course in r.courses) {
          if (course.partants.length < 3) continue;
          pisteValeurs[course.piste] = (pisteValeurs[course.piste] ?? 0) + 1;
          for (final ZtPartant p in course.partants) {
            partants++;
            final bool csv = p.statsTerrainCsv.isNotEmpty;
            final bool pist = course.piste.isNotEmpty;
            if (csv) csvNonVide++;
            if (pist) pisteNonVide++;
            if (csv && pist) csvEtPiste++;
            final double s = p.scoreTerrain(course.piste);
            if (s != 50.0) scoreDifferencie++;
            if (csv && exemples.length < 6) {
              exemples.add('${c.key} piste="${course.piste}" '
                  'csv="${p.statsTerrainCsv}" -> score=${s.toStringAsFixed(2)}');
            }
          }
        }
      }
    }

    // ignore: avoid_print
    print('[TERRAIN] partants mesurés              : $partants');
    // ignore: avoid_print
    print('[TERRAIN] statsTerrainCsv non vide      : $csvNonVide'
        ' (${(100 * csvNonVide / partants).toStringAsFixed(1)} %)');
    // ignore: avoid_print
    print('[TERRAIN] course.piste non vide         : $pisteNonVide'
        ' (${(100 * pisteNonVide / partants).toStringAsFixed(1)} %)');
    // ignore: avoid_print
    print('[TERRAIN] LES DEUX renseignés            : $csvEtPiste'
        ' (${(100 * csvEtPiste / partants).toStringAsFixed(1)} %)');
    // ignore: avoid_print
    print('[TERRAIN] score DIFFÉRENT de 50          : $scoreDifferencie'
        ' (${(100 * scoreDifferencie / partants).toStringAsFixed(1)} %)');
    // ignore: avoid_print
    print('[TERRAIN] valeurs de course.piste rencontrées : $pisteValeurs');
    // ignore: avoid_print
    print('[TERRAIN] exemples :');
    for (final String e in exemples) {
      // ignore: avoid_print
      print('[TERRAIN]   $e');
    }

    expect(partants, greaterThan(0));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
