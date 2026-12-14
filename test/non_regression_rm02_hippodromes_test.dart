// Non-régression RM-02 — exclusion à tort de Caen et du Croisé-Laroche.
//
// Constat mesuré (corpus de recherche, 10 réunions, `pays` porté par la RÉUNION) :
//   HIPPODROME DU CROISE LAROCHE -> pays.code = FRA (FRANCE)  [7 réunions, 54 courses]
//   HIPPODROME DE CAEN           -> pays.code = FRA (FRANCE)  [3 réunions, 26 courses]
// Ces deux hippodromes sont français : le filtre `_estHippodromeFrancais` doit
// les LAISSER PASSER, et continuer d'écarter les hippodromes réellement étrangers.
//
// Le filtre est privé : il est exercé par son véritable chemin de production,
// `ZoneTurfService.chargerProgramme`, au moyen du MÊME mécanisme d'injection
// que `test/support/corpus_pmu_replay.dart` (`http.runWithClient`).
//
// Observable retenu : la réunion est-elle RETENUE dans la liste rendue par
// `chargerProgramme` (1) ou ÉCARTÉE par le filtre (0) ? C'est exactement l'effet
// de `_estHippodromeFrancais`, sans dépendre du chargement des partants.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

/// Programme PMU de forme identique à celle du rejeu de corpus validé
/// (`programmeReconstruit`) : horodatages en epoch millisecondes, une course,
/// une offre E_SIMPLE_GAGNANT.
Map<String, dynamic> _programmePmu({
  required String libelleLong,
  required String libelleCourt,
  required DateTime depart,
}) {
  final int ts = depart.millisecondsSinceEpoch;
  return <String, dynamic>{
    'programme': <String, dynamic>{
      'date': '${depart.day.toString().padLeft(2, '0')}'
          '${depart.month.toString().padLeft(2, '0')}'
          '${depart.year}',
      'reunions': <Map<String, dynamic>>[
        <String, dynamic>{
          'numOfficiel': 1,
          'dateReunion': ts,
          'hippodrome': <String, dynamic>{
            'libelleCourt': libelleCourt,
            'libelleLong': libelleLong,
          },
          'pays': <String, dynamic>{'code': 'FRA', 'libelle': 'FRANCE'},
          'courses': <Map<String, dynamic>>[
            <String, dynamic>{
              'numOrdre': 1,
              'numReunion': 1,
              'libelle': 'PRIX DE TEST RM-02',
              'distance': 2000,
              'montantPrix': 40000,
              'discipline': 'ATTELE',
              'specialite': 'TROT',
              'heureDepart': ts,
              'paris': <Map<String, dynamic>>[
                <String, dynamic>{'typePari': 'E_SIMPLE_GAGNANT'},
              ],
            },
          ],
        },
      ],
    },
  };
}

/// Exerce le filtre par le chemin de production.
/// Rend `true` si la réunion de cet hippodrome est RETENUE.
Future<bool> _reunionRetenue({
  required String libelleLong,
  required String libelleCourt,
}) async {
  // Date figée : aucune dépendance à l'horloge du jour.
  final DateTime depart = DateTime(2026, 12, 13, 13, 30);
  final String corps = jsonEncode(_programmePmu(
    libelleLong: libelleLong,
    libelleCourt: libelleCourt,
    depart: depart,
  ));

  final http.Client client = MockClient((http.Request req) async {
    final String p = req.url.path;
    // Aucun partant n'est nécessaire pour observer le filtre : on rejoue la
    // réponse authentique « rien de publié » (404), comme le rejeu de corpus
    // le fait pour les courses sans historique.
    if (p.contains('participants') || p.contains('performances-detaillees')) {
      return http.Response('', 404);
    }
    return http.Response(corps, 200,
        headers: <String, String>{'content-type': 'application/json'});
  });

  ZoneTurfService.viderCachePourResetComplet();

  late List<ZtReunion> reunions;
  await http.runWithClient(() async {
    reunions = await ZoneTurfService.chargerProgramme(
      forceRefresh: true,
      date: depart,
    );
  }, () => client);

  return reunions.isNotEmpty;
}

void main() {
  group('RM-02 — le filtre des hippodromes français', () {
    test('laisse passer le Croisé-Laroche (pays PMU = FRA)', () async {
      final bool retenue = await _reunionRetenue(
        libelleLong: 'HIPPODROME DU CROISE LAROCHE',
        libelleCourt: 'LE CROISE-LAROCHE',
      );
      expect(retenue, isTrue,
          reason: 'Le Croisé-Laroche est français (pays.code = FRA) : '
              'il ne doit plus être écarté par la liste noire.');
    });

    test('laisse passer Caen (pays PMU = FRA)', () async {
      final bool retenue = await _reunionRetenue(
        libelleLong: 'HIPPODROME DE CAEN',
        libelleCourt: 'CAEN',
      );
      expect(retenue, isTrue,
          reason: 'Caen est français (pays.code = FRA) : '
              'il ne doit plus être écarté par la liste noire.');
    });

    test('écarte toujours un hippodrome réellement étranger', () async {
      final bool retenue = await _reunionRetenue(
        libelleLong: 'SANTA ANITA PARK USA',
        libelleCourt: 'SANTA ANITA',
      );
      expect(retenue, isFalse,
          reason: 'Les hippodromes étrangers doivent rester écartés : '
              'aucune régression du filtrage.');
    });

    test('laisse passer un hippodrome français ordinaire', () async {
      final bool retenue = await _reunionRetenue(
        libelleLong: 'HIPPODROME DE VINCENNES',
        libelleCourt: 'VINCENNES',
      );
      expect(retenue, isTrue);
    });
  });
}
