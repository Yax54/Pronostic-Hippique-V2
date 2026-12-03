// ═══════════════════════════════════════════════════════════════════════════
//  EXPÉRIENCE — CRITÈRE TERRAIN ALIMENTÉ PAR LE PROGRAMME PMU AUTHENTIQUE
//
//  POURQUOI CET INSTRUMENT EXISTE
//  ──────────────────────────────
//  Le harnais `corpus_pmu_replay.dart` sert à la racine (`/programme/{date}`)
//  une réponse *reconstruite* qui ne contient QUE les clés lues par
//  `chargerProgramme`, et **pas** `penetrometre`. Mesure préalable :
//  `programmeReconstruit` n'émet jamais `penetrometre`, et 13 des 44 entrées
//  du manifeste ont `typePiste: null`.
//
//  Conséquence mesurée : le critère Terrain rendait 50.0 sur 100 % des courses
//  du corpus. Ce résultat ne prouvait RIEN sur la production : il pouvait être
//  — soit un plafond d'acquisition réel (le PMU ne publie pas l'état),
//  — soit un artefact de MON harnais.
//
//  Cet instrument tranche, sur données authentiques :
//    • source   : `test/fixtures/recherche_pmu/multi/prog_20112026.json`,
//                 réponse BRUTE de l'endpoint programme PMU (aucune clé
//                 ajoutée, aucune valeur modifiée) ;
//    • appariement : (date, numR, numC). Mesure préalable : les 22 courses du
//                 corpus du 20/11/2026 sont TOUTES présentes dans ce fichier.
//    • les participants et les historiques restent ceux du corpus (inchangés).
//
//  CE QUI EST REMPLACÉ, ET RIEN DE PLUS : pour la course appariée, les champs
//  `penetrometre`, `typePiste`, `distance`, `discipline`, `specialite`,
//  `categorieParticularite`, `heureDepart` et `libelle` sont pris dans le
//  programme réel. Aucun champ n'est inventé ; aucun participant n'est touché.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL N'EST MODIFIÉ. Cet instrument
//     ne fait que MESURER ce que le consommateur `scoreTerrain` produit quand
//     la donnée d'entrée est réellement celle du PMU.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import '../support/corpus_pmu_replay.dart';

const String kProgDir = 'test/fixtures/recherche_pmu/multi';

/// Indexe `"numR|numC" -> course` du programme BRUT d'une date.
Map<String, Map<String, dynamic>> indexProgrammeReel(String date) {
  final File f = File('$kProgDir/prog_$date.json');
  if (!f.existsSync()) return <String, Map<String, dynamic>>{};
  final dynamic brut = jsonDecode(f.readAsStringSync());
  final Map<String, Map<String, dynamic>> index =
      <String, Map<String, dynamic>>{};
  final dynamic programme = (brut as Map<String, dynamic>)['programme'];
  final dynamic reunions = (programme as Map<String, dynamic>)['reunions'];
  for (final dynamic r in (reunions as List<dynamic>)) {
    final Map<String, dynamic> rm = r as Map<String, dynamic>;
    final Object? nR = rm['numOfficiel'];
    for (final dynamic c in (rm['courses'] as List<dynamic>)) {
      final Map<String, dynamic> cm = c as Map<String, dynamic>;
      index['$nR|${cm['numOrdre']}'] = cm;
    }
  }
  return index;
}

/// Programme reconstruit, mais dont les champs de COURSE proviennent du
/// programme PMU réel quand la course y est appariée.
Map<String, dynamic> programmeAuthentique(
  CorpusCourse c,
  Map<String, dynamic>? reel,
) {
  final Map<String, dynamic> base = programmeReconstruit(c);
  if (reel == null) return base;
  final Map<String, dynamic> reunion =
      ((base['programme'] as Map<String, dynamic>)['reunions']
          as List<dynamic>)[0] as Map<String, dynamic>;
  final Map<String, dynamic> course =
      (reunion['courses'] as List<dynamic>)[0] as Map<String, dynamic>;
  for (final String cle in <String>[
    'penetrometre',
    'typePiste',
    'distance',
    'discipline',
    'specialite',
    'categorieParticularite',
    'heureDepart',
    'libelle',
  ]) {
    if (reel.containsKey(cle)) {
      course[cle] = reel[cle];
    }
  }
  return base;
}

http.Client clientAvecProgrammeReel(
  CorpusCourse c,
  Map<String, dynamic>? reel,
) {
  final Map<String, dynamic> parts = jsonDecode(
          File('$kCorpusDir/${c.key}_participants.json').readAsStringSync())
      as Map<String, dynamic>;
  final Map<String, dynamic> perf =
      jsonDecode(File('$kCorpusDir/${c.key}_perfdet.json').readAsStringSync())
          as Map<String, dynamic>;
  return MockClient((http.Request req) async {
    final String p = req.url.path;
    if (p.contains('performances-detaillees')) {
      if (perf.isEmpty) return http.Response('', 404);
      return http.Response(json.encode(perf), 200,
          headers: <String, String>{'content-type': 'application/json'});
    }
    if (p.contains('participants')) {
      return http.Response(json.encode(parts), 200,
          headers: <String, String>{'content-type': 'application/json'});
    }
    return http.Response(json.encode(programmeAuthentique(c, reel)), 200,
        headers: <String, String>{'content-type': 'application/json'});
  });
}

Map<String, int> _incr(Map<String, int> m, String k) =>
    m..[k] = (m[k] ?? 0) + 1;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('T1 — le programme PMU réel alimente-t-il le critère Terrain ?',
      () async {
    final List<CorpusCourse> corpus = chargerManifeste();
    int coursesAppariees = 0;
    int coursesAvecPenetro = 0;
    int coursesAvecTypePisteSeul = 0;
    int coursesSansAucuneDonnee = 0;
    int partants = 0;
    int partantsAvecStatsTerrain = 0;
    int partantsScoreNonNeutre = 0;
    final Map<String, int> repartitionPiste = <String, int>{};
    final Map<String, int> repartitionScore = <String, int>{};
    final List<String> lignes = <String>[];

    for (final CorpusCourse c in corpus) {
      if (c.date != '20112026') continue;
      final Map<String, dynamic>? reel =
          indexProgrammeReel(c.date)['${c.numR}|${c.numC}'];
      if (reel == null) continue;
      coursesAppariees++;
      final bool aPenetro = reel['penetrometre'] != null;
      final bool aType = reel['typePiste'] is String &&
          (reel['typePiste'] as String).trim().isNotEmpty;
      if (aPenetro) {
        coursesAvecPenetro++;
      } else if (aType) {
        coursesAvecTypePisteSeul++;
      }

      late List<ZtReunion> reunions;
      await http.runWithClient(() async {
        reunions = await ZoneTurfService.chargerProgramme(
          forceRefresh: true,
          date: c.dateReelle,
        );
      }, () => clientAvecProgrammeReel(c, reel));

      ZtCourse? course;
      for (final ZtReunion r in reunions) {
        for (final ZtCourse cc in r.courses) {
          if (cc.numCourse == c.numC) course = cc;
        }
      }
      if (course == null) continue;
      _incr(repartitionPiste, course.piste);
      if (course.piste.isEmpty) coursesSansAucuneDonnee++;

      int nonNeutres = 0;
      int avecStats = 0;
      for (final ZtPartant p in course.partants) {
        partants++;
        if (p.statsTerrainCsv.isNotEmpty) {
          partantsAvecStatsTerrain++;
          avecStats++;
        }
        final double sc = p.scoreTerrain(course.piste);
        if ((sc - 50.0).abs() > 1e-9) {
          partantsScoreNonNeutre++;
          nonNeutres++;
        }
        _incr(repartitionScore, sc.toStringAsFixed(2));
      }
      lignes.add('  ${c.key.padRight(16)} '
          '${c.discipline.padRight(13)} '
          'piste="${course.piste}" '
          'statsTerrain=$avecStats/${course.partants.length} '
          'nonNeutres=$nonNeutres');
    }

    // ignore: avoid_print
    print('── T1 : TERRAIN ALIMENTÉ PAR LE PROGRAMME PMU RÉEL ──────────────');
    // ignore: avoid_print
    print('  courses corpus 20112026 appariées : $coursesAppariees');
    // ignore: avoid_print
    print('  dont pénétromètre authentique    : $coursesAvecPenetro');
    // ignore: avoid_print
    print('  dont typePiste seul              : $coursesAvecTypePisteSeul');
    // ignore: avoid_print
    print('  sans AUCUNE donnée de terrain    : $coursesSansAucuneDonnee');
    // ignore: avoid_print
    print('  partants                         : $partants');
    // ignore: avoid_print
    print('  partants avec statsTerrainCsv    : $partantsAvecStatsTerrain');
    // ignore: avoid_print
    print('  partants scoreTerrain != 50.0    : $partantsScoreNonNeutre');
    // ignore: avoid_print
    print('  répartition course.piste  : $repartitionPiste');
    // ignore: avoid_print
    print('  répartition scoreTerrain  : $repartitionScore');
    for (final String l in lignes) {
      // ignore: avoid_print
      print(l);
    }

    expect(coursesAppariees, greaterThan(0),
        reason: 'Aucune course appariée : la mesure ne prouverait rien.');
  }, timeout: const Timeout(Duration(minutes: 8)));

  test('T2 — cas individuels nommés des scores Terrain non neutres', () async {
    final List<CorpusCourse> corpus = chargerManifeste();
    final List<String> details = <String>[];

    for (final CorpusCourse c in corpus) {
      if (c.date != '20112026') continue;
      final Map<String, dynamic>? reel =
          indexProgrammeReel(c.date)['${c.numR}|${c.numC}'];
      if (reel == null) continue;

      late List<ZtReunion> reunions;
      await http.runWithClient(() async {
        reunions = await ZoneTurfService.chargerProgramme(
          forceRefresh: true,
          date: c.dateReelle,
        );
      }, () => clientAvecProgrammeReel(c, reel));

      ZtCourse? course;
      for (final ZtReunion r in reunions) {
        for (final ZtCourse cc in r.courses) {
          if (cc.numCourse == c.numC) course = cc;
        }
      }
      if (course == null) continue;
      if (course.piste.isEmpty) continue;

      for (final ZtPartant p in course.partants) {
        final double sc = p.scoreTerrain(course.piste);
        if ((sc - 50.0).abs() < 1e-9) continue;
        details.add('  ${c.key} piste="${course.piste}" '
            'n°${p.numero} ${p.nom.padRight(22)} '
            'score=${sc.toStringAsFixed(2)} csv="${p.statsTerrainCsv}"');
      }
    }

    // ignore: avoid_print
    print('── T2 : CAS INDIVIDUELS (scoreTerrain != 50.0) ──────────────────');
    // ignore: avoid_print
    print('  total : ${details.length}');
    for (final String d in details) {
      // ignore: avoid_print
      print(d);
    }
    expect(details, isNotEmpty);
  }, timeout: const Timeout(Duration(minutes: 8)));

  test('T3 — couverture de statsTerrainCsv par discipline (44 courses)',
      () async {
    final List<CorpusCourse> corpus = chargerManifeste();
    final Map<String, List<int>> parDisc = <String, List<int>>{};

    for (final CorpusCourse c in corpus) {
      late List<ZtReunion> reunions;
      await http.runWithClient(() async {
        reunions = await ZoneTurfService.chargerProgramme(
          forceRefresh: true,
          date: c.dateReelle,
        );
      }, () => clientPourCorpus(c));
      for (final ZtReunion r in reunions) {
        for (final ZtCourse cc in r.courses) {
          if (cc.numCourse != c.numC) continue;
          final List<int> acc =
              parDisc.putIfAbsent(c.discipline, () => <int>[0, 0]);
          for (final ZtPartant p in cc.partants) {
            acc[0]++;
            if (p.statsTerrainCsv.isNotEmpty) acc[1]++;
          }
        }
      }
    }

    int totalP = 0;
    int totalAvec = 0;
    // ignore: avoid_print
    print('── T3 : COUVERTURE statsTerrainCsv PAR DISCIPLINE ───────────────');
    final List<String> cles = parDisc.keys.toList()..sort();
    for (final String d in cles) {
      final List<int> a = parDisc[d]!;
      totalP += a[0];
      totalAvec += a[1];
      final String pct =
          a[0] == 0 ? '  n/a' : (100.0 * a[1] / a[0]).toStringAsFixed(1);
      // ignore: avoid_print
      print('  ${d.padRight(14)} ${a[1].toString().padLeft(4)}'
          ' / ${a[0].toString().padLeft(4)} paliers = $pct %');
    }
    // ignore: avoid_print
    print('  ${'TOTAL'.padRight(14)} ${totalAvec.toString().padLeft(4)}'
        ' / ${totalP.toString().padLeft(4)} = '
        '${(100.0 * totalAvec / totalP).toStringAsFixed(1)} %');
    expect(totalP, greaterThan(0));
  }, timeout: const Timeout(Duration(minutes: 8)));
}
