// ═══════════════════════════════════════════════════════════════════════════
//  PC-19 — PREUVES DU CROISEMENT 3 MODES × 4 RÉFÉRENCES
//
//  Ce qui est prouvé ici, et qui n'existait pas :
//    A. les 12 cases existent TOUJOURS (3 × 4), aucune n'est omise ;
//    B. le mode ① (IA seule) n'est JAMAIS lu sur une référence PMU — c'est
//       l'incompatibilité de nature que PC-19 devait empêcher ;
//    C. le mode ③ exige le résultat officiel : sans lui, motif explicite ;
//    D. une référence absente est signalée, jamais remplacée ;
//    E. le module reste hors apprentissage et sans écriture.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart' show ZtPartant;
import 'package:pronostic_hippique/services/laboratoire/matrice_trois_modes_quatre_references.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart'
    show EtatPronostic, ReferenceTemporelle;

String sansCommentaires(String src) => src
    .split('\n')
    .where((String l) => !l.trimLeft().startsWith('//'))
    .join('\n');

ZtPartant _p(String num) => ZtPartant(
      numero: num,
      nom: 'Cheval $num',
      driver: 'D',
      entraineur: 'E',
      proprietaire: 'P',
      gains: '',
      record: '',
      musique: '',
      cote: '',
      ageSexe: '',
    );

EtatPronostic _etat(ReferenceTemporelle ref, List<String> nums) => EtatPronostic(
      cleIdentite: 'R1C1_20260101',
      reference: ref,
      classement: <ZtPartant>[for (final String n in nums) _p(n)],
      instant: '2026-01-01T10:00:00',
    );

Map<ReferenceTemporelle, EtatPronostic?> _quatre({
  bool avecPmu = true,
}) =>
    <ReferenceTemporelle, EtatPronostic?>{
      ReferenceTemporelle.iaInitialeT0:
          _etat(ReferenceTemporelle.iaInitialeT0, <String>['3', '1', '7', '5']),
      ReferenceTemporelle.pmuT0: avecPmu
          ? _etat(ReferenceTemporelle.pmuT0, <String>['1', '3', '5', '7'])
          : null,
      ReferenceTemporelle.iaPmuT10:
          _etat(ReferenceTemporelle.iaPmuT10, <String>['3', '7', '1', '5']),
      ReferenceTemporelle.pmuT10: avecPmu
          ? _etat(ReferenceTemporelle.pmuT10, <String>['1', '5', '3', '7'])
          : null,
    };

void main() {
  group('A. Les 12 cases existent toujours', () {
    test('A1 — 3 modes × 4 références, aucune case omise', () {
      final MatriceTroisModes m = construireMatriceTroisModes(
        cleIdentite: 'R1C1_20260101',
        quatreReferences: _quatre(),
        arriveePayee: <String>['3', '1'],
        nbInscrits: 7,
        nbPlacesPayees: 2,
      );
      expect(m.cases.length, 3);
      for (final ModePronostic mode in ModePronostic.values) {
        expect(m.cases[mode]!.length, 4,
            reason: 'le mode ${mode.numerotation} doit couvrir 4 références');
        for (final ReferenceTemporelle ref in ReferenceTemporelle.values) {
          expect(m.caseDe(mode, ref), isNotNull,
              reason: 'case absente : ${mode.numerotation} × ${ref.name}');
        }
      }
    });

    test('A2 — les trois modes sont bien ceux de la consigne', () {
      expect(ModePronostic.values.length, 3);
      expect(ModePronostic.modesDePronostic.length, 2,
          reason: 'seuls ① et ② sont des pronostics ; ③ évalue');
      expect(ModePronostic.iaInitiale.introduitLeResultat, isFalse);
      expect(ModePronostic.iaPmu.introduitLeResultat, isFalse);
      expect(ModePronostic.iaPmuResultats.introduitLeResultat, isTrue,
          reason: 'le mode ③ introduit la vérité d\'après-course');
    });
  });

  group('B. Le mode ① n\'est JAMAIS lu sur une référence PMU', () {
    test('B1 — ① × PMU T₀ est indisponible, pour un motif de NATURE', () {
      final MatriceTroisModes m = construireMatriceTroisModes(
        cleIdentite: 'k',
        quatreReferences: _quatre(),
        arriveePayee: <String>['3', '1'],
        nbInscrits: 7,
        nbPlacesPayees: 2,
      );
      final CaseMatrice c =
          m.caseDe(ModePronostic.iaInitiale, ReferenceTemporelle.pmuT0)!;
      expect(c.estDisponible, isFalse);
      expect(c.motifIndisponibilite, kMotifModeNonApplicable,
          reason: 'rattacher l\'IA au classement PMU inventerait un auteur');
    });

    test('B2 — ① est disponible sur les DEUX références du moteur', () {
      final MatriceTroisModes m = construireMatriceTroisModes(
        cleIdentite: 'k',
        quatreReferences: _quatre(),
        arriveePayee: const <String>[],
        nbInscrits: 7,
      );
      expect(
          m.caseDe(ModePronostic.iaInitiale, ReferenceTemporelle.iaInitialeT0)!
              .estDisponible,
          isTrue);
      expect(
          m.caseDe(ModePronostic.iaInitiale, ReferenceTemporelle.iaPmuT10)!
              .estDisponible,
          isTrue);
    });

    test('B3 — ② est aussi refusé sur PMU seul, pour la même raison', () {
      final MatriceTroisModes m = construireMatriceTroisModes(
        cleIdentite: 'k',
        quatreReferences: _quatre(),
        arriveePayee: const <String>[],
      );
      expect(
          m.caseDe(ModePronostic.iaPmu, ReferenceTemporelle.pmuT10)!
              .motifIndisponibilite,
          kMotifModeNonApplicable);
    });

    test('B4 — ③ (évaluation) accepte les QUATRE références', () {
      final MatriceTroisModes m = construireMatriceTroisModes(
        cleIdentite: 'k',
        quatreReferences: _quatre(),
        arriveePayee: <String>['3', '1'],
        nbInscrits: 7,
        nbPlacesPayees: 2,
      );
      for (final ReferenceTemporelle ref in ReferenceTemporelle.values) {
        expect(m.caseDe(ModePronostic.iaPmuResultats, ref)!.estEvaluee, isTrue,
            reason: 'évaluer un classement ne présuppose pas son auteur');
      }
    });
  });

  group('C. Le mode ③ exige le résultat officiel', () {
    test('C1 — sans arrivée, motif dédié et aucun chiffre inventé', () {
      final MatriceTroisModes m = construireMatriceTroisModes(
        cleIdentite: 'k',
        quatreReferences: _quatre(),
        arriveePayee: const <String>[],
        nbInscrits: 7,
      );
      final CaseMatrice c =
          m.caseDe(ModePronostic.iaPmuResultats, ReferenceTemporelle.iaInitialeT0)!;
      expect(c.estDisponible, isFalse);
      expect(c.motifIndisponibilite, kMotifResultatRequis);
      expect(c.payesDansTop3, isNull);
    });

    test('C2 — avec arrivée, le paiement du TOP 3 est MESURÉ', () {
      final MatriceTroisModes m = construireMatriceTroisModes(
        cleIdentite: 'k',
        quatreReferences: _quatre(),
        arriveePayee: <String>['3', '1'],
        nbInscrits: 7,
        nbPlacesPayees: 2,
      );
      // TOP 3 de IA initiale T₀ = [3, 1, 7] ; payés = 3 et 1 → 2.
      final CaseMatrice c =
          m.caseDe(ModePronostic.iaPmuResultats, ReferenceTemporelle.iaInitialeT0)!;
      expect(c.payesDansTop3, 2);
      // TOP 3 de PMU T₀ = [1, 3, 5] ; payés = 1 et 3 → 2.
      expect(
          m.caseDe(ModePronostic.iaPmuResultats, ReferenceTemporelle.pmuT0)!
              .payesDansTop3,
          2);
    });

    test('C3 — un rang 3 sur 5 n\'est pas payé si 2 places seulement', () {
      final MatriceTroisModes m = construireMatriceTroisModes(
        cleIdentite: 'k',
        quatreReferences: <ReferenceTemporelle, EtatPronostic?>{
          ReferenceTemporelle.iaInitialeT0:
              _etat(ReferenceTemporelle.iaInitialeT0, <String>['3', '4', '5']),
        },
        arriveePayee: <String>['3', '4'],
        nbInscrits: 5,
        nbPlacesPayees: 2,
      );
      final CaseMatrice c =
          m.caseDe(ModePronostic.iaPmuResultats, ReferenceTemporelle.iaInitialeT0)!;
      expect(c.payesDansTop3, 2);
      expect(m.nbPlacesPayees, 2, reason: 'cadrer sur « rang ≤ 3 » serait faux');
    });
  });

  group('D. Référence absente : signalée, jamais remplacée', () {
    test('D1 — PMU non conservé ⇒ motif, et aucune substitution par T₀', () {
      final MatriceTroisModes m = construireMatriceTroisModes(
        cleIdentite: 'k',
        quatreReferences: _quatre(avecPmu: false),
        arriveePayee: <String>['3', '1'],
      );
      final CaseMatrice c =
          m.caseDe(ModePronostic.iaPmuResultats, ReferenceTemporelle.pmuT10)!;
      expect(c.estDisponible, isFalse);
      expect(c.motifIndisponibilite, kMotifReferenceAbsente);
    });

    test('D2 — le nombre de cases disponibles est calculé, pas déclaré', () {
      final MatriceTroisModes m = construireMatriceTroisModes(
        cleIdentite: 'k',
        quatreReferences: _quatre(),
        arriveePayee: <String>['3', '1'],
        nbInscrits: 7,
        nbPlacesPayees: 2,
      );
      // ① : 2 (IA T0, IA+PMU T−10). ② : 2. ③ : 4. Total 8.
      expect(m.nbCasesDisponibles, 8);
    });
  });

  group('E. Séparation et lecture seule', () {
    test('E1 — aucun import d\'apprentissage', () {
      final String src = sansCommentaires(File(
              'lib/services/laboratoire/matrice_trois_modes_quatre_references.dart')
          .readAsStringSync());
      for (final String interdit in <String>[
        'IaMemoryService',
        'mettreAJourDepuisDeltas',
        'poidsReussite',
        'descente',
      ]) {
        expect(src.contains(interdit), isFalse, reason: interdit);
      }
    });

    test('E2 — aucune écriture', () {
      final String src = sansCommentaires(File(
              'lib/services/laboratoire/matrice_trois_modes_quatre_references.dart')
          .readAsStringSync());
      for (final String interdit in <String>[
        'SharedPreferences',
        'INSERT INTO',
        'UPDATE ',
        'DELETE FROM',
        'DateTime.now',
      ]) {
        expect(src.contains(interdit), isFalse, reason: interdit);
      }
    });
  });
}
