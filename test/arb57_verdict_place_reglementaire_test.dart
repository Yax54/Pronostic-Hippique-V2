// ═══════════════════════════════════════════════════════════════════════════
//  ARB-57 — LE VERDICT RÉGLEMENTAIRE EST CORRECT, PROSPECTIF ET ABSTENANT
//
//  Ce fichier vérifie trois propriétés, et une seule fois chacune :
//    · la RÈGLE est celle du PMU (2 places de 4 à 7 inscrits, 3 au-delà) ;
//    · la correction est PROSPECTIVE (aucun verdict nouveau avant la rupture) ;
//    · l'INDÉTERMINÉ n'est ni une réussite ni un échec, et ne compte pas.
//
//  Les valeurs de référence (2 places de 4 à 7, 3 à partir de 8) viennent du
//  règlement PMU du Simple Placé, repris par Fable 5.2 §11 et déjà encodées
//  dans `verdictPlaceAvecEffectifInconnu` (variante isolée, VM-12 à VM-14).
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/recherche/variantes_mathematiques.dart'
    show verdictPlaceAvecEffectifInconnu;
import 'package:pronostic_hippique/services/verdict_place_reglementaire.dart';

final DateTime _d = DateTime(2026, 12, 14, 12, 0);

void main() {
  group('A57-1 — le nombre de places payées est celui du règlement', () {
    test('2 places de 4 à 7 inscrits, 3 à partir de 8', () {
      expect(placesPayeesSimplePlace(4), 2);
      expect(placesPayeesSimplePlace(5), 2);
      expect(placesPayeesSimplePlace(6), 2);
      expect(placesPayeesSimplePlace(7), 2);
      expect(placesPayeesSimplePlace(8), 3);
      expect(placesPayeesSimplePlace(12), 3);
      expect(placesPayeesSimplePlace(20), 3);
    });

    test('moins de 4 inscrits : aucun verdict (pari non proposé)', () {
      expect(placesPayeesSimplePlace(3), isNull);
      expect(placesPayeesSimplePlace(1), isNull);
      expect(placesPayeesSimplePlace(0), isNull);
    });

    test('inscrits inconnus : aucun nombre de places deviné', () {
      expect(placesPayeesSimplePlace(null), isNull);
    });

    test('la règle coïncide EXACTEMENT avec la variante isolée de Fable', () {
      // Deux implémentations indépendantes, même règle : si l'une dérive,
      // ce test le dit. C'est la vérification de conformité demandée.
      for (int inscrits = 1; inscrits <= 20; inscrits++) {
        for (int rang = 0; rang <= 6; rang++) {
          final bool? attenduFable = verdictPlaceAvecEffectifInconnu(
            rang: rang == 0 ? null : rang,
            nbInscrits: inscrits,
            nbPartantsAnalyses: inscrits,
          );
          final VerdictPlaceReglementaire? mien = verdictPlace(
            rang: rang == 0 ? null : rang,
            nbInscrits: inscrits,
            nbPartantsAnalyses: inscrits,
            dateObservation: _d,
            dateRupture: _d.subtract(const Duration(days: 1)),
          );
          if (attenduFable == null) {
            expect(mien, VerdictPlaceReglementaire.indetermine,
                reason: 'inscrits=$inscrits rang=$rang : '
                    'Fable s\'abstient, je dois m\'abstenir');
          } else {
            expect(mien,
                attenduFable
                    ? VerdictPlaceReglementaire.paye
                    : VerdictPlaceReglementaire.nonPaye,
                reason: 'inscrits=$inscrits rang=$rang : divergence');
          }
        }
      }
    });
  });

  group('A57-2 — le défaut historique est bien un défaut', () {
    test('3e sur SIX inscrits : NON PAYÉ, alors que `rang <= 3` disait PAYÉ', () {
      final VerdictPlaceReglementaire v = verdictPlace(
        rang: 3,
        nbInscrits: 6,
        nbPartantsAnalyses: 6,
        dateObservation: _d,
        dateRupture: _d.subtract(const Duration(days: 1)),
      )!;
      expect(v, VerdictPlaceReglementaire.nonPaye);
      // La règle historique aurait accordé un succès : c'est exactement la
      // surestimation que la recherche a mesurée (§11).
      expect(3 <= 3, isTrue, reason: 'l\'ancienne règle rendait bien « vrai »');
    });

    test('3e sur HUIT inscrits : PAYÉ (et l\'ancienne règle avait raison)', () {
      final VerdictPlaceReglementaire v = verdictPlace(
        rang: 3,
        nbInscrits: 8,
        nbPartantsAnalyses: 8,
        dateObservation: _d,
        dateRupture: _d.subtract(const Duration(days: 1)),
      )!;
      expect(v, VerdictPlaceReglementaire.paye);
    });

    test('4e sur DOUZE inscrits : NON PAYÉ dans les deux règles', () {
      final VerdictPlaceReglementaire v = verdictPlace(
        rang: 4,
        nbInscrits: 12,
        nbPartantsAnalyses: 12,
        dateObservation: _d,
        dateRupture: _d.subtract(const Duration(days: 1)),
      )!;
      expect(v, VerdictPlaceReglementaire.nonPaye);
    });
  });

  group('A57-3 — la correction est PROSPECTIVE', () {
    test('rupture FIXÉE au 2026-12-14 et postérieure à tout le corpus', () {
      // ★ Activation décidée le 2026-12-14. Ce test ne fait pas « passer » un
      //   attendu : il vérifie la PROPRIÉTÉ qui rend l'activation sûre —
      //   aucune observation du corpus (apprentissage + épreuve, dernier jour
      //   observé le 11/12/2026) ne peut atteindre cette date, donc
      //   l'activation est un NO-OP STRICT sur l'historique.
      expect(kArb57DateRupture, isNotNull,
          reason: 'la correction est désormais ACTIVÉE (commit dédié)');
      expect(kArb57DateRupture, DateTime(2026, 12, 14));
      // Le dernier jour du corpus exploité est le 11/12/2026.
      expect(kArb57DateRupture!.isAfter(DateTime(2026, 12, 11)), isTrue,
          reason: 'la rupture doit être POSTÉRIEURE à tout l\'historique, '
              'sinon des observations passées changeraient de verdict');
    });

    test('observation ANTÉRIEURE à la rupture : aucun verdict nouveau '
        '(l\'historique est préservé)', () {
      // C'est la contrepartie de l'activation : tout le corpus existant est
      // antérieur, donc `verdictPlace` rend `null` pour lui et l'appelant
      // conserve sa règle historique. Aucune connaissance n'est recalculée.
      expect(
          verdictPlace(
            rang: 3,
            nbInscrits: 6,
            nbPartantsAnalyses: 6,
            dateObservation: DateTime(2026, 12, 11, 23, 59),
          ),
          isNull,
          reason: 'une observation antérieure à la rupture garde son verdict '
              'historique : aucun recalcul rétroactif');
    });

    test('observation ANTÉRIEURE à la rupture : aucun verdict nouveau', () {
      final DateTime rupture = _d;
      expect(
          verdictPlace(
            rang: 3,
            nbInscrits: 6,
            nbPartantsAnalyses: 6,
            dateObservation: rupture.subtract(const Duration(seconds: 1)),
            dateRupture: rupture,
          ),
          isNull,
          reason: 'la connaissance acquise avant la rupture n\'est jamais '
              'recalculée');
    });

    test('observation À la rupture ou après : verdict rendu', () {
      final DateTime rupture = _d;
      expect(
          verdictPlace(
            rang: 3,
            nbInscrits: 6,
            nbPartantsAnalyses: 6,
            dateObservation: rupture,
            dateRupture: rupture,
          ),
          VerdictPlaceReglementaire.nonPaye,
          reason: 'l\'égalité est admise, comme pour T−10 (ARB-51)');
      expect(
          verdictPlace(
            rang: 3,
            nbInscrits: 6,
            nbPartantsAnalyses: 6,
            dateObservation: rupture.add(const Duration(days: 1)),
            dateRupture: rupture,
          ),
          VerdictPlaceReglementaire.nonPaye);
    });
  });

  group('A57-4 — l\'abstention n\'est ni réussite ni échec', () {
    test('inscrits inconnus et moins de 8 partants : INDÉTERMINÉ', () {
      final VerdictPlaceReglementaire v = verdictPlace(
        rang: 2,
        nbInscrits: null,
        nbPartantsAnalyses: 7,
        dateObservation: _d,
        dateRupture: _d.subtract(const Duration(days: 1)),
      )!;
      expect(v, VerdictPlaceReglementaire.indetermine);
      expect(verdictComptabilisable(v), isFalse,
          reason: 'un indéterminé ne doit compter NI en réussite NI en échec');
      expect(verdictEstReussite(v), isFalse,
          reason: 'on n\'accorde pas une réussite par défaut');
    });

    test('inscrits inconnus mais 8 partants analysés : 3 places, verdict rendu',
        () {
      // La borne inférieure suffit : au moins 8 inscrits ⇒ 3 places.
      expect(
          verdictPlace(
            rang: 3,
            nbInscrits: null,
            nbPartantsAnalyses: 8,
            dateObservation: _d,
            dateRupture: _d.subtract(const Duration(days: 1)),
          ),
          VerdictPlaceReglementaire.paye);
      // Mais on ne suppose JAMAIS l'effectif le plus favorable : à 7 partants
      // analysés, il pourrait n'y avoir que 7 inscrits, donc 2 places.
      expect(
          verdictPlace(
            rang: 3,
            nbInscrits: null,
            nbPartantsAnalyses: 7,
            dateObservation: _d,
            dateRupture: _d.subtract(const Duration(days: 1)),
          ),
          VerdictPlaceReglementaire.indetermine);
    });

    test('absent de l\'arrivée : NON PAYÉ, pas indéterminé', () {
      expect(
          verdictPlace(
            rang: null,
            nbInscrits: 10,
            nbPartantsAnalyses: 10,
            dateObservation: _d,
            dateRupture: _d.subtract(const Duration(days: 1)),
          ),
          VerdictPlaceReglementaire.nonPaye);
      expect(
          verdictPlace(
            rang: 0,
            nbInscrits: 10,
            nbPartantsAnalyses: 10,
            dateObservation: _d,
            dateRupture: _d.subtract(const Duration(days: 1)),
          ),
          VerdictPlaceReglementaire.nonPaye);
    });

    test('comptabilisation : seuls payé et non payé comptent', () {
      expect(verdictComptabilisable(VerdictPlaceReglementaire.paye), isTrue);
      expect(verdictComptabilisable(VerdictPlaceReglementaire.nonPaye), isTrue);
      expect(
          verdictComptabilisable(VerdictPlaceReglementaire.indetermine), isFalse);
      expect(verdictComptabilisable(null), isFalse);
      expect(verdictEstReussite(VerdictPlaceReglementaire.paye), isTrue);
      expect(verdictEstReussite(VerdictPlaceReglementaire.nonPaye), isFalse);
      expect(
          verdictEstReussite(VerdictPlaceReglementaire.indetermine), isFalse);
    });
  });
}
