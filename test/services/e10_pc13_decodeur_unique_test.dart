// É10 renforcée — PC-13 : décodeur unique (NA-17) et valeurs indisponibles
// (E10-03).
//
//   DU-01  contenus valides  : même classement qu'avant (rejeu identique) ;
//   DU-02  contenus altérés  : illisibles, avec un motif — plus de classement
//                              partiel, plus de rang replié sur 0,0 ;
//   DU-03  un vrai zéro mesuré reste un zéro ;
//   DU-04  garde structurelle : le décodeur maison n'existe plus.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/statistiques_comparatives.dart';

LectureClassement lire(String contenu) =>
    StatistiquesComparatives.lireClassementDepuisContenu(contenu);

void main() {
  group('PC-13 — lecture du classement d\'une actualisation', () {
    test('DU-01 — contenus valides : classement dans l\'ordre des rangs', () {
      // Forme écrite par la production (`act-v1`) : les autres champs sont
      // présents et ne sont pas lus ici.
      final l = lire('{"version":"act-v1","champ_evolue":false,"scores":['
          '{"numero":"7","brut_t0":61.2,"brut_t":63.0,"differentiel":1.8,'
          '"terme_lambda":0.0,"score_s":63.0,"score_normalise":88.1,"rang":2},'
          '{"numero":"3","brut_t0":70.5,"brut_t":70.5,"differentiel":0.0,'
          '"terme_lambda":0.0,"score_s":70.5,"score_normalise":95.0,"rang":1},'
          '{"numero":"12","brut_t0":40.0,"brut_t":39.0,"differentiel":-1.0,'
          '"terme_lambda":0.0,"score_s":39.0,"score_normalise":51.3,"rang":3}'
          ']}');
      expect(l.motifIllisible, isNull);
      expect(l.numeros, <String>['3', '7', '12']);
      // Espaces, ordre des champs, échappement : toujours le même résultat.
      expect(lire('{ "scores" : [ { "rang" : 1 , "numero" : "\\u0033" } ] }')
          .numeros, <String>['3']);
      // Un champ sans partant est lisible et vide : ce n'est pas une erreur.
      final vide = lire('{"scores":[]}');
      expect(vide.motifIllisible, isNull);
      expect(vide.numeros, isEmpty);
    });

    test('DU-02 — contenus altérés : illisibles, jamais servis amputés', () {
      // Chacun de ces contenus rendait, avant correction, un classement
      // partiel ou tronqué (journaux/E10_PC13_SONDE_DECODEUR_AVANT.log).
      const alteres = <String, String>{
        'rang illisible 1-2':
            '{"scores":[{"numero":"3","rang":1-2},{"numero":"1","rang":2}]}',
        'rang illisible 1e2e3':
            '{"scores":[{"numero":"3","rang":1e2e3},{"numero":"1","rang":2}]}',
        'tronqué au milieu':
            '{"scores":[{"numero":"3","rang":1},{"numero":"1","ra',
        'tronqué après le premier': '{"scores":[{"numero":"3","rang":1},',
        'virgule en trop': '{"scores":[{"numero":"3","rang":1},]}',
        'texte après la fin': '{"scores":[{"numero":"3","rang":1}]} reste',
        'littéral tronqué':
            '{"champ_evolue":tru,"scores":[{"numero":"3","rang":1}]}',
        'vide': '',
        'pas du JSON': 'bonjour',
        'pas un objet': '[1,2,3]',
        'sans scores': '{"numeros":["3"]}',
        // Lisibles comme JSON, mais classement incomplet ou incohérent.
        'rang à virgule':
            '{"scores":[{"numero":"3","rang":1.0},{"numero":"1","rang":2}]}',
        'rang en texte':
            '{"scores":[{"numero":"3","rang":"1"},{"numero":"1","rang":2}]}',
        'rang absent': '{"scores":[{"numero":"3"},{"numero":"1","rang":2}]}',
        'numéro absent': '{"scores":[{"rang":1},{"numero":"1","rang":2}]}',
        'numéro répété':
            '{"scores":[{"numero":"3","rang":1},{"numero":"3","rang":2}]}',
        'score non objet': '{"scores":[7,{"numero":"1","rang":2}]}',
      };
      for (final e in alteres.entries) {
        final l = lire(e.value);
        expect(l.motifIllisible, isNotNull, reason: e.key);
        expect(l.motifIllisible, isNotEmpty, reason: e.key);
        expect(l.numeros, isEmpty,
            reason: '${e.key} : aucun classement partiel ne doit être rendu');
      }
    });

    test('DU-03 — un vrai zéro mesuré reste un zéro', () {
      // Rang 0 et valeurs nulles sont des valeurs, pas des absences.
      final l = lire('{"scores":[{"numero":"5","rang":0,"differentiel":0.0},'
          '{"numero":"2","rang":1,"differentiel":0}]}');
      expect(l.motifIllisible, isNull);
      expect(l.numeros, <String>['5', '2']);
    });

    test('DU-04 — garde structurelle : un seul décodeur pour ce contenu', () {
      final String src =
          File('lib/services/statistiques_comparatives.dart').readAsStringSync();
      for (final String vestige in <String>[
        '_JsonLite',
        'class _Decoder',
        'double.tryParse(brut) ?? 0.0',
      ]) {
        expect(src.contains(vestige), isFalse, reason: vestige);
      }
      expect(src.contains('jsonDecode(contenuBrut)'), isTrue);
      // E10-03 : plus de repli numérique à zéro dans la lecture d'un état B.
      final String proj =
          File('lib/services/projection_pronostics_pmu.dart').readAsStringSync();
      expect(RegExp(r"_double\(m\['[a-z_]+'\]\) \?\? 0\.0").hasMatch(proj),
          isFalse);
      expect(proj.contains('_brutDe(a, s.numero) ?? 0.0'), isFalse);
    });
  });
}
