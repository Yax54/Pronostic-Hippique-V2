// ═══════════════════════════════════════════════════════════════════════════
//  ARB-57 — LE VERDICT RÉGLEMENTAIRE EST CORRECT, PROSPECTIF ET ABSTENANT
//
//  Ce fichier vérifie trois propriétés, et une seule fois chacune :
//    · la RÈGLE est celle du PMU (2 places de 4 à 7 inscrits, 3 au-delà) ;
//    · la correction s'APPLIQUE DÈS LE PREMIER PRONOSTIC (installation neuve,
//      aucune date de rupture — mécanisme de migration supprimé le 14/12/2026) ;
//    · l'INDÉTERMINÉ n'est ni une réussite ni un échec, et ne compte pas.
//
//  Les valeurs de référence (2 places de 4 à 7, 3 à partir de 8) viennent du
//  règlement PMU du Simple Placé, repris par Fable 5.2 §11 et déjà encodées
//  dans `verdictPlaceAvecEffectifInconnu` (variante isolée, VM-12 à VM-14).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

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
          final VerdictPlaceReglementaire mien = verdictPlace(
            rang: rang == 0 ? null : rang,
            nbInscrits: inscrits,
            nbPartantsAnalyses: inscrits,
            dateObservation: _d,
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
      );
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
      );
      expect(v, VerdictPlaceReglementaire.paye);
    });

    test('4e sur DOUZE inscrits : NON PAYÉ dans les deux règles', () {
      final VerdictPlaceReglementaire v = verdictPlace(
        rang: 4,
        nbInscrits: 12,
        nbPartantsAnalyses: 12,
        dateObservation: _d,
      );
      expect(v, VerdictPlaceReglementaire.nonPaye);
    });
  });

  group('A57-3 — la correction s\'APPLIQUE DÈS LE PREMIER PRONOSTIC', () {
    test('aucune date de rupture : le verdict est rendu immédiatement', () {
      // ★ Rectification du 14/12/2026 : `kArb57DateRupture` a été SUPPRIMÉE.
      //   L'installation repart neuve ; il n'existe aucun historique antérieur
      //   à préserver, donc aucune date de bascule n'a d'objet. Une ancienne
      //   date de rupture ne doit pas non plus être remplacée par une autre.
      //   Ce test vérifie que le verdict est rendu SANS condition de date.
      final v = verdictPlace(
        rang: 3,
        nbInscrits: 6,
        nbPartantsAnalyses: 6,
        dateObservation: DateTime(2026, 12, 11, 23, 59, 59),
      );
      expect(v, VerdictPlaceReglementaire.nonPaye,
          reason: '3ᵉ sur 6 inscrits : 2 places payées ⇒ non payé, '
              'quel que soit le jour de l\'observation');

      // Et une observation très ancienne est jugée de la même façon : plus
      // aucune borne temporelle ne retarde la règle corrigée.
      final ancien = verdictPlace(
        rang: 3,
        nbInscrits: 6,
        nbPartantsAnalyses: 6,
        dateObservation: DateTime(2020, 1, 1),
      );
      expect(ancien, VerdictPlaceReglementaire.nonPaye);
    });

    test('le module reste PUR : aucune horloge, aucune écriture', () {
      // ★ La garde porte sur le CODE, jamais sur les commentaires : le fichier
      //   contient des commentaires de rectification qui NOMMENT ce qui a été
      //   supprimé. Une garde textuelle brute confondrait le commentaire et le
      //   symbole, donc on retire les commentaires `//` avant d'inspecter.
      final src = _sansCommentaires(
        File('lib/services/verdict_place_reglementaire.dart').readAsStringSync(),
      );
      expect(src.contains('DateTime.now'), isFalse,
          reason: 'le module ne lit pas l\'horloge');
      expect(src.contains('kArb57DateRupture'), isFalse,
          reason: 'la date de rupture a été définitivement supprimée');
      expect(src.contains('dateRupture'), isFalse,
          reason: 'aucun paramètre de bascule temporelle ne subsiste');
    });
  });

  group('A57-4 — l\'abstention n\'est ni réussite ni échec', () {
    test('inscrits inconnus et moins de 8 partants : INDÉTERMINÉ', () {
      final VerdictPlaceReglementaire v = verdictPlace(
        rang: 2,
        nbInscrits: null,
        nbPartantsAnalyses: 7,
        dateObservation: _d,
      );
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
              ),
          VerdictPlaceReglementaire.nonPaye);
      expect(
          verdictPlace(
            rang: 0,
            nbInscrits: 10,
            nbPartantsAnalyses: 10,
            dateObservation: _d,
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

/// Retire les commentaires `//` d'un source Dart, pour que les gardes
/// structurelles portent sur le CODE et non sur les commentaires explicatifs.
String _sansCommentaires(String src) => src
    .split('\n')
    .map((l) {
      final i = l.indexOf('//');
      return i >= 0 ? l.substring(0, i) : l;
    })
    .join('\n');
