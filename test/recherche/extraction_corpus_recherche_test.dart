// ═══════════════════════════════════════════════════════════════════════════
//  OUTIL DE RECHERCHE (PC-14) — EXTRACTION, HORS PRODUCTION, EN LECTURE SEULE
//
//  Rejoue, dans l'ordre chronologique, des réponses PMU authentiques rendues
//  temporellement admissibles (cote de référence d'avant course, aucun champ
//  d'après course) dans le PRODUCTEUR réel (`ZoneTurfService.chargerProgramme`)
//  puis dans le MOTEUR réel (`IaPronosticEngine.analyserCourseAvecCriteres`),
//  et écrit, par course, les 19 critères, les poids effectifs, le score affiché
//  et le rang. L'ELO est alimenté par le service réel, course après course,
//  APRÈS l'analyse de la course (aucune information postérieure n'est lue).
//
//  Aucune écriture en production : préférences simulées, aucun apprentissage,
//  aucun second moteur. Inactif sans la variable RECHERCHE_CORPUS.
//
//  Lancement :
//    RECHERCHE_CORPUS=/home/user/recherche_math/corpus \
//      flutter test test/recherche/extraction_corpus_recherche_test.dart
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, double> _map(ScoresCriteres s) => <String, double>{
      'forme': s.forme,
      'gains': s.gains,
      'record': s.record,
      'cote': s.cote,
      'constance': s.constance,
      'victoires': s.victoires,
      'discipline': s.discipline,
      'distSpec': s.distSpec,
      'jockey': s.jockey,
      'repos': s.repos,
      'hippo': s.hippo,
      'entraineur': s.entraineur,
      'elo': s.elo,
      'terrain': s.terrain,
      'divergence': s.divergence,
      'poidsRel': s.poidsRel,
      'progression': s.progression,
      'mouvCote': s.mouvCote,
      'placeDepart': s.placeDepart,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final String? racine = Platform.environment['RECHERCHE_CORPUS'];

  test('extraction chronologique des 19 critères sur le corpus de recherche',
      () async {
    if (racine == null || racine.isEmpty) {
      // ignore: avoid_print
      print('RECHERCHE_CORPUS absent : extraction non lancée.');
      return;
    }
    final String adm = '$racine/admissible';
    final List<dynamic> manifeste =
        jsonDecode(File('$adm/manifest.json').readAsStringSync())
            as List<dynamic>;
    final Map<String, dynamic> arrivees =
        jsonDecode(File('$racine/arrivees.json').readAsStringSync())
            as Map<String, dynamic>;

    // Dates distinctes, ordre chronologique.
    DateTime dateDe(String d) => DateTime.utc(int.parse(d.substring(4, 8)),
        int.parse(d.substring(2, 4)), int.parse(d.substring(0, 2)));
    final List<String> dates = <String>{
      for (final dynamic m in manifeste) (m as Map<String, dynamic>)['date'] as String
    }.toList()
      ..sort((String a, String b) => dateDe(a).compareTo(dateDe(b)));
    final String? limite = Platform.environment['RECHERCHE_MAX_JOURS'];
    final int maxJours = limite == null ? dates.length : int.parse(limite);

    SharedPreferences.setMockInitialValues(<String, Object>{});
    await EloService.init();

    final IOSink sortie =
        File('$racine/extraits/criteres.jsonl').openWrite();
    final Map<String, int> etatsElo = <String, int>{};
    int nCourses = 0, nPartants = 0, nJours = 0;

    final DateTime maintenant = DateTime.now().toUtc();
    final DateTime aujourdhui =
        DateTime.utc(maintenant.year, maintenant.month, maintenant.day);

    for (final String d in dates.take(maxJours)) {
      // Décalage en jours ENTIERS : la course est rejouée « aujourd'hui », de
      // sorte que les durées calculées par le producteur avec l'horloge
      // (jours de repos) soient celles du jour de la course.
      final int decalageMs = aujourdhui.difference(dateDe(d)).inMilliseconds;
      final Map<String, dynamic> prog =
          jsonDecode(File('$adm/prog_$d.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final dynamic r
          in (prog['programme'] as Map<String, dynamic>)['reunions']
              as List<dynamic>) {
        final Map<String, dynamic> rm = r as Map<String, dynamic>;
        if (rm['dateReunion'] is int) {
          rm['dateReunion'] = (rm['dateReunion'] as int) + decalageMs;
        }
        for (final dynamic c in rm['courses'] as List<dynamic>) {
          final Map<String, dynamic> cm = c as Map<String, dynamic>;
          if (cm['heureDepart'] is int) {
            cm['heureDepart'] = (cm['heureDepart'] as int) + decalageMs;
          }
        }
      }
      final RegExp reRC = RegExp(r'/R(\d+)/C(\d+)/');
      final http.Client client = MockClient((http.Request req) async {
        final String p = req.url.path;
        final Match? m = reRC.firstMatch(p);
        const Map<String, String> h = <String, String>{
          'content-type': 'application/json; charset=utf-8'
        };
        if (m == null) {
          if (p.endsWith('/programme/$d')) {
            return http.Response.bytes(utf8.encode(jsonEncode(prog)), 200,
                headers: h);
          }
          return http.Response('', 404);
        }
        final String cle = '${d}_R${m.group(1)}C${m.group(2)}';
        if (p.contains('performances-detaillees')) {
          final File f = File('$adm/${cle}_perfdet.json');
          if (!f.existsSync()) return http.Response('', 404);
          final Map<String, dynamic> perf =
              jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
          if (perf.isEmpty) return http.Response('', 404);
          for (final dynamic hp
              in perf['participants'] as List<dynamic>? ?? <dynamic>[]) {
            for (final dynamic cc in (hp as Map<String, dynamic>)['coursesCourues']
                    as List<dynamic>? ??
                <dynamic>[]) {
              final Map<String, dynamic> ccm = cc as Map<String, dynamic>;
              if (ccm['date'] is int) {
                ccm['date'] = (ccm['date'] as int) + decalageMs;
              }
            }
          }
          return http.Response.bytes(utf8.encode(jsonEncode(perf)), 200,
              headers: h);
        }
        if (p.endsWith('/participants')) {
          final File f = File('$adm/${cle}_participants.json');
          if (!f.existsSync()) return http.Response('', 404);
          return http.Response.bytes(f.readAsBytesSync(), 200, headers: h);
        }
        return http.Response('', 404);
      });

      ZoneTurfService.viderCachePourResetComplet();
      late List<ZtReunion> reunions;
      await http.runWithClient(() async {
        reunions = await ZoneTurfService.chargerProgramme(
            forceRefresh: true, date: dateDe(d).toLocal());
      }, () => client);

      final List<(String, ZtCourse)> courses = <(String, ZtCourse)>[
        for (final ZtReunion r in reunions)
          for (final ZtCourse c in r.courses) (r.code, c),
      ]..sort(((String, ZtCourse) a, (String, ZtCourse) b) =>
          (a.$2.departEpochMs ?? 0).compareTo(b.$2.departEpochMs ?? 0));

      for (final (String code, ZtCourse course) in courses) {
        if (course.partants.isEmpty) continue;
        final String cle = '${d}_${code}C${course.numCourse}';
        final (List<ZtPartant> classes, Map<String, ScoresCriteres> crit) =
            IaPronosticEngine.analyserCourseAvecCriteres(course);
        final Map<String, double> poids = IaMemoryService.instance.poids
            .poidsEffectifsPourDiscipline(course.type);
        sortie.writeln(jsonEncode(<String, dynamic>{
          'key': cle,
          'type': course.type,
          'distance': course.distance,
          'categorie': course.categorie,
          'piste': course.piste,
          'poids': poids,
          'partants': <Map<String, dynamic>>[
            for (final ZtPartant p in classes)
              <String, dynamic>{
                'num': p.numero,
                'nom': p.nom,
                'cote': p.cote,
                'musique': p.musique,
                'record': p.record,
                'gains': p.gains,
                'poidsKg': p.poids,
                'placeDepart': p.placeDepartInt,
                'joursRepos': p.joursRepos,
                'statsJockey': p.statsJockeyCsv,
                'statsHippo': p.statsHippodromeCsv,
                'statsEntr': p.statsEntraineurCsv,
                'eloRating': p.eloRating,
                'eloNb': p.eloNbCourses,
                'musDist': p.musiqueDistanceSpecifique,
                'scoreIA': p.scoreIA,
                'rang': p.rang,
                'crit': _map(crit[p.numero]!),
              },
          ],
        }));
        nCourses++;
        nPartants += classes.length;

        // ELO : mis à jour APRÈS l'analyse, par le service réel.
        final Map<String, dynamic>? arr =
            arrivees[cle] as Map<String, dynamic>?;
        if (arr != null) {
          final List<int> plat = <int>[
            for (final dynamic g in arr['ordreArrivee'] as List<dynamic>)
              for (final dynamic n in g as List<dynamic>) (n as num).toInt(),
          ];
          if (plat.isNotEmpty) {
            final EtatPersistanceElo etat =
                await EloService.instance.mettreAJourApresArrivee(
              arrivee: plat,
              partants: course.partants,
              discipline: course.type,
              courseKey: '${code}C${course.numCourse}_$d',
            );
            etatsElo[etat.name] = (etatsElo[etat.name] ?? 0) + 1;
          }
        }
      }
      nJours++;
      // ignore: avoid_print
      print('JOUR $d : cumul courses=$nCourses partants=$nPartants '
          'elo=$etatsElo');
    }
    await sortie.flush();
    await sortie.close();
    // ignore: avoid_print
    print('FIN jours=$nJours courses=$nCourses partants=$nPartants '
        'elo=$etatsElo');
    expect(nCourses, greaterThan(0));
  }, timeout: const Timeout(Duration(hours: 3)));
}
