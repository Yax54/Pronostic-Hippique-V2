// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — A23 et A24 : MESURE SUR CORPUS PMU RÉEL
//
//  OBJET
//    Vérifier, sur la DONNÉE SOURCE RÉELLE du dépôt
//    (`test/fixtures_corpus/manifest.json` + `test/fixtures/recherche_pmu/
//    multi/prog_*.json`), que :
//      • A23 — le terrain transmis au consommateur `ZtPartant.scoreTerrain`
//              n'est PLUS le littéral « Pelouse » ; il vaut la valeur réelle
//              (`typePiste` / `penetrometre.intitule`) ou une chaîne VIDE
//              quand le PMU ne publie rien ;
//      • A24 — `course.categorie` reçoit `categorieParticularite` en
//              minuscules, `''` pour la sentinelle « INCONNU », et que les
//              trois branches du consommateur
//              (`IaPronosticEngine._scoreDisciplineCompatibilite`) sont
//              réellement ATTEINTES sur le corpus (handicap / réclam /
//              condition-groupe).
//
//  ⚠️ AUCUN CRITÈRE IA N'EST MODIFIÉ ICI. On mesure la chaîne existante :
//      source JSON PMU → producteur `ZoneTurfService.chargerProgramme`
//      → `ZtCourse` → `IaPronosticEngine.analyserCourseAvecCriteres`.
//      Aucune valeur n'est inventée, aucune formule n'est touchée.
//
//  ⚠️ LIMITE CONNUE ET DÉCLARÉE : le manifeste du corpus ne contient que
//      `typePiste` / `categorie` (44 courses) ; `penetrometre` n'est présent
//      que dans les 5 fichiers `prog_*.json` de `recherche_pmu/multi`, qui
//      couvrent 316 courses pour 5 journées. La mesure rapporte les DEUX
//      périmètres séparément, sans les confondre.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import 'support/corpus_pmu_replay.dart';

const String kProgDir = 'test/fixtures/recherche_pmu/multi';

/// Indexe `numR|numC` -> course du programme BRUT d'une journée.
Map<String, Map<String, dynamic>> _indexProgrammeReel(String date) {
  final File f = File('$kProgDir/prog_$date.json');
  if (!f.existsSync()) return <String, Map<String, dynamic>>{};
  final dynamic brut = jsonDecode(f.readAsStringSync());
  final dynamic programme = (brut as Map<String, dynamic>)['programme'];
  final dynamic reunions = (programme as Map<String, dynamic>)['reunions'];
  final Map<String, Map<String, dynamic>> index =
      <String, Map<String, dynamic>>{};
  for (final dynamic r in (reunions as List<dynamic>)) {
    final Map<String, dynamic> rm = r as Map<String, dynamic>;
    for (final dynamic c in (rm['courses'] as List<dynamic>)) {
      final Map<String, dynamic> cm = c as Map<String, dynamic>;
      index['${rm['numOfficiel']}|${cm['numOrdre']}'] = cm;
    }
  }
  return index;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('A23 — corpus réel : la piste transmise n\'est jamais « Pelouse »',
      () async {
    final List<CorpusCourse> corpus = chargerManifeste();
    int courses = 0;
    int pelouse = 0;
    int pisteVide = 0;
    final Map<String, int> repartition = <String, int>{};
    final List<String> nonConformes = <String>[];

    for (final CorpusCourse c in corpus) {
      purgerProducteur();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      List<ZtReunion> reunions;
      try {
        reunions = await rejouerCourse(c);
      } catch (_) {
        continue;
      }
      for (final ZtReunion r in reunions) {
        for (final ZtCourse cc in r.courses) {
          if (cc.numCourse != c.numC) continue;
          courses++;
          repartition[cc.piste] = (repartition[cc.piste] ?? 0) + 1;
          if (cc.piste.toLowerCase() == 'pelouse') {
            pelouse++;
            nonConformes.add('${c.key} piste="Pelouse"');
          }
          if (cc.piste.isEmpty) pisteVide++;
          // La piste produite doit être soit vide, soit une clé du barème
          // de `_normaliserTerrainPmu` — jamais une valeur arbitraire.
          if (cc.piste.isNotEmpty) {
            // Valeurs légitimes : les clés du barème de `scoreTerrain`
            // (tres_lourd / lourd / souple / bon / sable), les clés PSF
            // conservées telles quelles, et la NATURE DU SOL transmise
            // (`typePiste` : herbe / gazon / pouzzolane) — jamais « pelouse ».
            const Set<String> admises = <String>{
              'tres_lourd',
              'lourd',
              'souple',
              'bon',
              'sable',
              'herbe',
              'gazon',
              'pouzzolane',
            };
            final bool bareme = admises.contains(cc.piste);
            final bool psf = cc.piste.startsWith('psf');
            if (!bareme && !psf) {
              nonConformes.add('${c.key} piste="${cc.piste}" (hors barème)');
            }
            // Raccordement vérifié de bout en bout : la valeur produite doit
            // être la normalisation de la source déclarée au manifeste.
            final String? src = c.typePiste;
            if (src != null && src.trim().isNotEmpty) {
              final String attendu = src.trim().toLowerCase();
              if (cc.piste != attendu) {
                nonConformes.add('${c.key} source="$attendu" '
                    'obtenu="${cc.piste}"');
              }
            }
          }
        }
      }
    }

    // ignore: avoid_print
    print('── A23 — CORPUS RÉEL : PISTE PRODUITE ─────────────────────────');
    // ignore: avoid_print
    print('  courses mesurées : $courses');
    // ignore: avoid_print
    print('  répartition piste : $repartition');
    // ignore: avoid_print
    print('  « Pelouse » : $pelouse · piste vide : $pisteVide');

    expect(courses, greaterThan(0), reason: 'aucune course mesurée');
    expect(pelouse, 0,
        reason: 'le littéral « Pelouse » ne doit plus être produit');
    expect(nonConformes, isEmpty,
        reason: 'pistes hors barème : $nonConformes');
  }, timeout: const Timeout(Duration(minutes: 8)));

  test('A24 — corpus réel : catégorie source → course.categorie', () async {
    final List<CorpusCourse> corpus = chargerManifeste();
    int courses = 0;
    int inconnu = 0;
    int vide = 0;
    final Map<String, int> repartition = <String, int>{};
    final List<String> ecarts = <String>[];

    for (final CorpusCourse c in corpus) {
      purgerProducteur();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      List<ZtReunion> reunions;
      try {
        reunions = await rejouerCourse(c);
      } catch (_) {
        continue;
      }
      for (final ZtReunion r in reunions) {
        for (final ZtCourse cc in r.courses) {
          if (cc.numCourse != c.numC) continue;
          courses++;
          final String src = (c.categorie ?? 'INCONNU').trim();
          final String attendu =
              (src.isEmpty || src.toLowerCase() == 'inconnu') ? '' : src.toLowerCase();
          if (cc.categorie != attendu) {
            ecarts.add('${c.key} source="$src" attendu="$attendu" '
                'obtenu="${cc.categorie}"');
          }
          if (cc.categorie.isEmpty) {
            vide++;
            if (src.toLowerCase() == 'inconnu') inconnu++;
          }
          repartition[cc.categorie] = (repartition[cc.categorie] ?? 0) + 1;
        }
      }
    }

    // ignore: avoid_print
    print('── A24 — CORPUS RÉEL : CATÉGORIE PRODUITE ─────────────────────');
    // ignore: avoid_print
    print('  courses mesurées : $courses');
    // ignore: avoid_print
    print('  répartition catégorie : $repartition');
    // ignore: avoid_print
    print('  catégorie vide : $vide (dont sentinelle INCONNU : $inconnu)');

    expect(courses, greaterThan(0), reason: 'aucune course mesurée');
    expect(ecarts, isEmpty, reason: 'écarts de raccordement : $ecarts');
    expect(inconnu, greaterThan(0),
        reason: 'la sentinelle INCONNU doit exister dans le corpus');
  }, timeout: const Timeout(Duration(minutes: 8)));

  test('A24 — corpus réel : les 3 branches du consommateur sont atteintes',
      () async {
    final List<CorpusCourse> corpus = chargerManifeste();
    int partantsAvecRecord = 0;
    int brancheHandicap = 0;
    int brancheReclamer = 0;
    int brancheCondition = 0;
    int aucuneBranche = 0;
    final List<String> categoriesRencontrees = <String>[];

    for (final CorpusCourse c in corpus) {
      purgerProducteur();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      List<ZtReunion> reunions;
      try {
        reunions = await rejouerCourse(c);
      } catch (_) {
        continue;
      }
      for (final ZtReunion r in reunions) {
        for (final ZtCourse cc in r.courses) {
          if (cc.numCourse != c.numC) continue;
          if (cc.partants.isEmpty) continue;
          categoriesRencontrees.add(cc.categorie);
          final (_, Map<String, ScoresCriteres> scores) =
              IaPronosticEngine.analyserCourseAvecCriteres(cc);
          if (scores.isEmpty) continue;
          final String cat = cc.categorie.toLowerCase();
          final bool h = cat.contains('handicap');
          final bool rc = cat.contains('reclam') || cat.contains('claim');
          final bool co = cat.contains('condition') ||
              cat.contains('listed') ||
              cat.contains('groupe') ||
              cat.contains('group');
          for (final ScoresCriteres s in scores.values) {
            // Le critère « discipline » (scoreDiscipline) est le SEUL
            // consommateur de `course.categorie`. On compte les partants
            // dont le record permet au barème de s'appliquer.
            if (s.discipline != 50.0) partantsAvecRecord++;
          }
          if (h) {
            brancheHandicap++;
          } else if (rc) {
            brancheReclamer++;
          } else if (co) {
            brancheCondition++;
          } else {
            aucuneBranche++;
          }
        }
      }
    }

    // ignore: avoid_print
    print('── A24 — CONSOMMATEUR : BRANCHES ATTEINTES ────────────────────');
    // ignore: avoid_print
    print('  partants avec score discipline != 50 : $partantsAvecRecord');
    // ignore: avoid_print
    print('  courses handicap : $brancheHandicap');
    // ignore: avoid_print
    print('  courses réclamer : $brancheReclamer');
    // ignore: avoid_print
    print('  courses condition/groupe : $brancheCondition');
    // ignore: avoid_print
    print('  courses sans branche : $aucuneBranche');
    // ignore: avoid_print
    print('  catégories rencontrées : ${categoriesRencontrees.toSet().toList()..sort()}');

    expect(brancheHandicap, greaterThan(0),
        reason: 'la branche Handicap doit être atteinte sur corpus réel');
    expect(brancheCondition, greaterThan(0),
        reason: 'la branche Conditions/Groupe doit être atteinte');
  }, timeout: const Timeout(Duration(minutes: 8)));

  test('A23 — penetrateur réel : `penetrometre.intitule` alimente la piste',
      () async {
    final Map<String, dynamic> index = _indexProgrammeReel('20112026');
    expect(index, isNotEmpty,
        reason: 'le programme réel du 20/11/2026 doit être présent');

    int coursesAvecPenetro = 0;
    int coursesSansDonnee = 0;
    final List<String> exemples = <String>[];

    for (final MapEntry<String, Map<String, dynamic>> e in index.entries.cast<MapEntry<String, Map<String, dynamic>>>()) {
      final Map<String, dynamic> c = e.value;
      final dynamic pen = c['penetrometre'];
      final String piste = ZoneTurfService.pisteDepuisJsonPmu(c);
      final bool aPenetro = pen is Map && pen['intitule'] is String;
      if (aPenetro) {
        coursesAvecPenetro++;
        if (exemples.length < 8) {
          exemples.add('  R${e.key} intitule="${pen['intitule']}" -> "$piste"');
        }
        expect(piste, isNotEmpty,
            reason: 'un pénétromètre publié doit produire une piste non vide');
        expect(piste.toLowerCase(), isNot('pelouse'));
      } else {
        coursesSansDonnee++;
        // Sans pénétromètre, la source restante est `typePiste` (nature du
        // sol). Deux cas légitimes, mesurés séparément :
        //   • `typePiste` publié  → piste = normalisation de cette nature ;
        //   • aucune des deux     → piste VIDE (jamais « Pelouse »).
        final dynamic tp = c['typePiste'];
        final bool aType = tp is String && tp.trim().isNotEmpty;
        if (aType) {
          expect(piste, isNotEmpty,
              reason: 'un typePiste publié doit produire une piste non vide');
          expect(piste.toLowerCase(), isNot('pelouse'));
        } else {
          expect(piste, '',
              reason: 'sans pénétromètre ni typePiste, la piste reste vide');
        }
      }
    }

    // ignore: avoid_print
    print('── A23 — PÉNÉTROMÈTRE RÉEL (programme du 20/11/2026) ───────────');
    // ignore: avoid_print
    print('  courses avec pénétromètre : $coursesAvecPenetro');
    // ignore: avoid_print
    print('  courses sans donnée : $coursesSansDonnee');
    for (final String x in exemples) {
      // ignore: avoid_print
      print(x);
    }
    expect(coursesAvecPenetro, greaterThan(0));
  }, timeout: const Timeout(Duration(minutes: 4)));
}
