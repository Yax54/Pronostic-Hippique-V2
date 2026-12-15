// ═══════════════════════════════════════════════════════════════════════════
//  PC-11 ③ — TÉMOINS DU DÉCOUPAGE SÉLECTION / INDÉPENDANTE
//
//  Ce que ces témoins prouvent, et rien de plus :
//    ① le découpage est CHRONOLOGIQUE (aucune journée coupée en deux) ;
//    ② aucune observation du jour de rupture n'entre dans la sélection ;
//    ③ un découpage impossible est REFUSÉ avec son motif, jamais remplacé ;
//    ④ la lecture de date refuse les dates calendaires inexistantes ;
//    ⑤ le découpage est DÉTERMINISTE.
//
//  Aucun contrôle statistique n'est vérifié ici : `controlerSurapprentissage`
//  est déjà prouvé par `test/pc11_inference_raccordee_test.dart`. Ce fichier ne
//  concerne QUE le découpage, qui était le maillon manquant.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/laboratoire/decoupage_selection_pc11.dart';

void main() {
  group('PC-11 ③ — découpage chronologique', () {
    test('① la rupture est la médiane des JOURNÉES, pas des observations', () {
      // 3 journées. La journée du 15 contient 100 observations, les deux
      // autres une seule chacune. Un découpage « moitié des lignes » placerait
      // la rupture dans le 15 ; le découpage par journées la place au 14.
      final List<ObservationDatee> obs = <ObservationDatee>[
        ObservationDatee(date: DateTime(2026, 1, 10), valeur: 1),
        ObservationDatee(date: DateTime(2026, 1, 14), valeur: 1),
        for (int i = 0; i < 100; i++)
          ObservationDatee(date: DateTime(2026, 1, 15), valeur: 2),
      ];
      final DecoupageTemporal d =
          decouperParDateDeRupture(obs, effectifMinimal: 1);

      expect(d.estDisponible, isTrue);
      expect(d.dateRupture, DateTime(2026, 1, 14),
          reason: 'une journée fournie ne doit pas déplacer la frontière');
      // Rupture = 14 janvier. La sélection est STRICTEMENT antérieure : seul
      // le 10. Le 14 (jour de rupture) va à l'indépendante, par la règle ②.
      expect(d.nbSelection, 1, reason: 'le 10 est le seul jour strictement avant');
      expect(d.nbIndependante, 101, reason: 'le 14 n\'est PAS dans la sélection');
    });

    test('② aucune observation du JOUR DE RUPTURE n\'entre dans la sélection', () {
      final List<ObservationDatee> obs = <ObservationDatee>[
        for (int j = 1; j <= 6; j++)
          for (int k = 0; k < 40; k++)
            ObservationDatee(date: DateTime(2026, 3, j), valeur: j.toDouble()),
      ];
      final DecoupageTemporal d = decouperParDateDeRupture(obs);
      expect(d.estDisponible, isTrue);

      // Rupture = 4ᵉ journée sur 6 = le 4 mars. La sélection ne doit contenir
      // QUE des valeurs des 1, 2 et 3 mars : jamais 4.0.
      expect(d.dateRupture, DateTime(2026, 3, 4));
      expect(d.selection.contains(4.0), isFalse,
          reason: 'le jour de rupture est exclu de la sélection');
      expect(d.selection.every((double v) => v < 4.0), isTrue);
      expect(d.independante.every((double v) => v >= 4.0), isTrue);
      expect(d.nbSelection, 120);
      expect(d.nbIndependante, 120);
    });

    test('③ un découpage impossible est REFUSÉ avec son motif', () {
      // Une seule journée : couper reviendrait à séparer des courses du même
      // jour, donc à laisser fuiter l'information de cette journée.
      final uneSeule = decouperParDateDeRupture(<ObservationDatee>[
        for (int k = 0; k < 100; k++)
          ObservationDatee(date: DateTime(2026, 5, 2), valeur: 1),
      ]);
      expect(uneSeule.estDisponible, isFalse);
      expect(uneSeule.motifIndisponibilite, kMotifDecoupageUneSeuleDate);
      expect(uneSeule.nbDatesDistinctes, 1);

      // Aucune observation.
      expect(decouperParDateDeRupture(const <ObservationDatee>[])
          .motifIndisponibilite, kMotifDecoupageAucuneObservation);

      // Effectif insuffisant d'un côté : refus, PAS de découpage de secours.
      final desequilibre = decouperParDateDeRupture(<ObservationDatee>[
        for (int j = 1; j <= 5; j++) ObservationDatee(date: DateTime(2026, 6, j), valeur: 1),
      ], effectifMinimal: 30);
      expect(desequilibre.estDisponible, isFalse);
      expect(desequilibre.motifIndisponibilite,
          kMotifDecoupageEffectifInsuffisant);

      // Une seule date illisible suffit à refuser : elle n'est ni écartée ni
      // remplacée en silence.
      final avecNa = decouperParDateDeRupture(<ObservationDatee>[
        for (int j = 1; j <= 5; j++)
          ObservationDatee(date: DateTime(2026, 6, j), valeur: 1),
        const ObservationDatee(date: null, valeur: 1),
      ], effectifMinimal: 1);
      expect(avecNa.motifIndisponibilite, kMotifDecoupageDateIllisible);
    });

    test('④ lecture de date : refuse les dates calendaires inexistantes', () {
      expect(dateDepuisCleIdentite('R1C1_15032026'), DateTime(2026, 3, 15));
      expect(dateDepuisCleIdentite('R2C3_01012026_1735000'), DateTime(2026, 1, 1),
          reason: 'suffixe de millisecondes toléré');
      // 31/02 et 29/02 non bissextile n'existent pas : aucune date fabriquée.
      expect(dateDepuisCleIdentite('R1C1_31022026'), isNull);
      expect(dateDepuisCleIdentite('R1C1_29022026'), isNull, reason: '2026 non bissextile');
      expect(dateDepuisCleIdentite('R1C1_29022024'), DateTime(2024, 2, 29),
          reason: '2024 est bissextile');
      expect(dateDepuisCleIdentite('R1C1_00000000'), isNull);
      expect(dateDepuisCleIdentite('sans_date'), isNull);
    });

    test('⑤ le découpage est DÉTERMINISTE', () {
      final List<ObservationDatee> obs = <ObservationDatee>[
        for (int j = 1; j <= 8; j++)
          for (int k = 0; k < 20; k++)
            ObservationDatee(date: DateTime(2026, 7, j), valeur: (j * k % 7).toDouble()),
      ];
      final DecoupageTemporal a = decouperParDateDeRupture(obs);
      final DecoupageTemporal b = decouperParDateDeRupture(obs);
      expect(a.dateRupture, b.dateRupture);
      expect(a.selection, b.selection);
      expect(a.independante, b.independante);
    });
  });
}
