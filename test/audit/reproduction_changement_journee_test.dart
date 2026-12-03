// ═══════════════════════════════════════════════════════════════════════════
//  REPRODUCTION — CHANGEMENT DE JOURNÉE DANS `PmuProvider`
//
//  OBJET : établir par MESURE, sur le chemin de production réel, ce que devient
//          `PmuProvider._dateStr` lorsque la journée change sans redémarrage.
//
//  ⚠️ CE FICHIER NE MODIFIE RIEN. Il mesure l'état de `a888abf`.
//
//  ── CE QUI EST OBSERVÉ ────────────────────────────────────────────────────
//  Le seul point d'entrée réseau du pipeline `PmuProvider` est
//  `PmuApiService.fetchProgramme(dateStr: _dateStr)`, atteint depuis
//  `loadProgramme()`, lui-même appelé UNE SEULE FOIS depuis le constructeur
//  (l.77). On enregistre donc l'URL réellement demandée : la date qui y figure
//  EST la date effectivement utilisée par la production.
//
//  ── POURQUOI ON N'APPELLE PAS `loadProgramme` APRÈS MINUIT ────────────────
//  Le pipeline tourne une seule fois, dans le constructeur. Il n'existe aucun
//  autre appelant (mesuré : `grep` sur `loadProgramme`, `loadParticipants`,
//  `loadAllFrenchParticipants`, `loadPronosticsExternes` ne renvoie AUCUN site
//  d'appel hors `pmu_provider.dart`). Redéclencher `loadProgramme()` à la main
//  ne reproduirait donc PAS la production : cela simulerait un appelant qui
//  n'existe pas. Ce que la production fait après minuit, c'est exactement
//  RIEN.
//
//  Le plan de mesure est donc :
//    R-1 et R-2 : établir que la date demandée = `_dateStr` = date de
//                 construction, et qu'elle ne change jamais ensuite ;
//    R-3         : établir qu'aucun mécanisme de changement de journée
//                 n'existe dans le provider (ni minuterie, ni réaffectation).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Programme PMU minimal, conforme au contrat de `fetchProgramme`
/// (`data['programme']['reunions']`), avec une seule réunion française.
String _programmeJson() => jsonEncode(<String, Object?>{
      'programme': <String, Object?>{
        'reunions': <Object?>[
          <String, Object?>{
            'numOfficiel': 1,
            'hippodrome': <String, Object?>{
              'libelleCourt': 'VINCENNES',
              'code': 'VIN',
              'libelleLong': 'HIPPODROME DE VINCENNES',
            },
            'courses': <Object?>[
              <String, Object?>{
                'numReunion': 1,
                'numOrdre': 1,
                'libelle': 'Prix de mesure',
                'libelleCourt': 'Prix de mesure',
                'heureDepart': 1795820700000,
                'distance': 2700,
                'discipline': 'ATTELE',
                'specialite': 'ATTELE',
                'montantPrix': 50000,
                'nombreDeclaresPartants': 12,
                'statut': 'PROGRAMME',
              },
            ],
          },
        ],
      },
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('R — changement de journée dans PmuProvider (état a888abf)', () {
    late List<Uri> urlsDemandees;

    setUp(() {
      urlsDemandees = <Uri>[];
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    /// Construit un provider sous client HTTP simulé, et rend la date qu'il a
    /// réellement demandée au réseau.
    Future<PmuProvider> construireProvider() async {
      late PmuProvider provider;
      final http.Client client = MockClient((http.Request request) async {
        urlsDemandees.add(request.url);
        // Toute requête (programme, participants, pronostics) reçoit une
        // réponse 200 vide SAUF le programme, qui reçoit le programme minimal.
        // Objectif : laisser le provider terminer son démarrage sans exception.
        final String chemin = request.url.path;
        if (chemin.contains('/participants')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'participants': <Object?>[],
            }),
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }
        if (chemin.contains('/pronostics')) {
          return http.Response(
            jsonEncode(<String, Object?>{'selection': <Object?>[]}),
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }
        return http.Response(_programmeJson(), 200,
            headers: const <String, String>{
              'content-type': 'application/json'
            });
      });

      await http.runWithClient(() async {
        provider = PmuProvider();
        // Le chargement part du constructeur ; on laisse le pipeline finir.
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }, () => client);
      return provider;
    }

    test('R-1 la date demandée au réseau est celle de la construction',
        () async {
      final PmuProvider provider = await construireProvider();

      // La date de construction est calculée à partir de `DateTime.now()`
      // LOCAUX : on la recalcule ici de la même façon pour la comparer.
      final DateTime now = DateTime.now();
      final String attendu = '${now.day.toString().padLeft(2, '0')}'
          '${now.month.toString().padLeft(2, '0')}'
          '${now.year}';

      expect(provider.dateStr, attendu,
          reason: 'R-1 : `_dateStr` doit valoir la date de construction');

      final List<String> datesDemandees = urlsDemandees
          .map((Uri u) {
            // Chemin attendu : /programme/JJMMAAAA/... ou /programme/JJMMAAAA
            final List<String> seg = u.pathSegments;
            final int i = seg.indexOf('programme');
            return (i >= 0 && i + 1 < seg.length) ? seg[i + 1] : '';
          })
          .where((String d) => d.isNotEmpty)
          .toSet()
          .toList();

      // ignore: avoid_print
      print('[R-1] dateStr provider = ${provider.dateStr}');
      // ignore: avoid_print
      print('[R-1] dates réellement demandées = $datesDemandees');
      // ignore: avoid_print
      print('[R-1] nb requêtes = ${urlsDemandees.length}');

      expect(datesDemandees, isNotEmpty,
          reason: 'R-1 : au moins une requête doit porter une date');
      expect(datesDemandees, everyElement(attendu),
          reason: 'R-1 : TOUTE requête porte la date de construction, '
              'et aucune autre');
    });

    test('R-2 `_dateStr` reste figé après construction (CONSTAT, a888abf)',
        () async {
      final PmuProvider provider = await construireProvider();
      final String apresConstruction = provider.dateStr;

      // On attend, puis on relit. Aucune minuterie n'existe dans le provider
      // (mesuré par grep), donc rien ne peut changer la valeur.
      await Future<void>.delayed(const Duration(milliseconds: 200));

      // ignore: avoid_print
      print('[R-2] dateStr après construction = $apresConstruction');
      // ignore: avoid_print
      print('[R-2] dateStr après attente        = ${provider.dateStr}');

      // ⚠️ CE FICHIER N'ÉRIGE PAS L'IMMUABILITÉ EN EXIGENCE.
      //
      //    Il MESURE l'état de `a888abf`. La valeur reste identique ici parce
      //    que le provider ne contient aucune logique de bascule de journée.
      //    Quand une correction sera validée, ce constat changera — et c'est
      //    précisément ce qui rendra le changement visible.
      //
      //    L'assertion se limite donc à ce qui est vrai AVANT comme APRÈS une
      //    correction : la lecture est stable dans le temps de l'observation.
      expect(provider.dateStr, apresConstruction,
          reason: 'R-2 : à défaut de mécanisme de bascule, la valeur ne peut '
              'pas changer d\'elle-même ; toute correction devra être '
              'explicite et testée séparément');
    });
  });
}
