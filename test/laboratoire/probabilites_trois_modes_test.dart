// ═══════════════════════════════════════════════════════════════════════════
//  §11 — HARNAIS DU RACCORDEMENT DES TROIS MODES ET QUATRE RÉFÉRENCES
//
//  Principe de mesure : les valeurs de référence sont calculées HORS du code
//  testé (Softmax + Platt à la main), puis recopiées en littéraux. Deux
//  références portent des classements DIFFÉRENTS, donc deux probabilités
//  différentes : c'est le témoin de non-substitution.
//
//  Ce qui est mesuré :
//    · chaque case porte SA probabilité, calculée sur SON classement ;
//    · une case indisponible le DIT, et ne reçoit pas la valeur du voisin ;
//    · les modes ①② ne sont PAS lisibles sur une référence PMU seule ;
//    · le mode ③ exige le résultat officiel ;
//    · aucune grandeur n'est fusionnée avec la probabilité de marché.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/laboratoire/matrice_trois_modes_quatre_references.dart';
import 'package:pronostic_hippique/services/laboratoire/probabilites_trois_modes.dart';
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart'
    show EtatPronostic, ReferenceTemporelle;

const double kTol = 1e-12;

// ── VALEURS DE RÉFÉRENCE, CALCULÉES HORS DU CODE TESTÉ ─────────────────────
// T₀ : scores 100, 95, …, 65. TOP1 = n°1.
const double kRefT0Top1 = 0.19516504804333845;
// T−10 : scores {1:72, 2:74, 3:100, 4:76, 5:70, 6:71, 7:73, 8:75}. TOP1 = n°3.
const double kRefT10Top1 = 0.2225974831660584;

ZtPartant partant(String numero, double scoreIA, int rang) => ZtPartant(
      numero: numero,
      nom: 'C$numero',
      driver: 'D$numero',
      entraineur: 'E$numero',
      proprietaire: 'P$numero',
      gains: '10 000 €',
      record: "1'15\"0",
      musique: '1a 2a 3a',
      cote: '5.0',
      ageSexe: '5H',
      scoreIA: scoreIA,
      rang: rang,
    );

/// État T₀ : scores strictement décroissants, le n°1 domine.
EtatPronostic etatT0() {
  final List<ZtPartant> c = <ZtPartant>[
    for (int i = 1; i <= 8; i++) partant('$i', 100.0 - i * 5.0, i),
  ];
  return EtatPronostic(
    cleIdentite: 'K1',
    reference: ReferenceTemporelle.iaInitialeT0,
    classement: c,
    instant: 'T0',
  );
}

/// État T−10 : le n°3 domine massivement, le peloton est resserré.
/// ⚠️ Classement VOLONTAIREMENT différent de T₀ : c'est le témoin.
EtatPronostic etatT10() {
  final List<ZtPartant> c = <ZtPartant>[
    partant('3', 100.0, 1),
    partant('4', 76.0, 2),
    partant('8', 75.0, 3),
    partant('2', 74.0, 4),
    partant('7', 73.0, 5),
    partant('1', 72.0, 6),
    partant('6', 71.0, 7),
    partant('5', 70.0, 8),
  ];
  return EtatPronostic(
    cleIdentite: 'K1',
    reference: ReferenceTemporelle.iaPmuT10,
    classement: c,
    instant: 'T-10',
  );
}

EtatPronostic etatPmu(String numeroGagnant) {
  final List<ZtPartant> c = <ZtPartant>[
    for (int i = 1; i <= 8; i++)
      partant('$i', 50.0 + i, i),
  ];
  // Le classement PMU est celui fourni : on ne le recalcule pas.
  final List<ZtPartant> ordonne = <ZtPartant>[
    c.firstWhere((ZtPartant p) => p.numero == numeroGagnant),
    ...c.where((ZtPartant p) => p.numero != numeroGagnant),
  ];
  return EtatPronostic(
    cleIdentite: 'K1',
    reference: ReferenceTemporelle.pmuT0,
    classement: ordonne,
    instant: 'T0',
  );
}

Map<ReferenceTemporelle, EtatPronostic?> lesQuatre() =>
    <ReferenceTemporelle, EtatPronostic?>{
      ReferenceTemporelle.iaInitialeT0: etatT0(),
      ReferenceTemporelle.pmuT0: etatPmu('5'),
      ReferenceTemporelle.iaPmuT10: etatT10(),
      ReferenceTemporelle.pmuT10: etatPmu('6'),
    };

void main() {
  group('M-1 — chaque case porte la probabilité de SON classement', () {
    test('M-1.1 — T₀ et T−10 donnent des probabilités DIFFÉRENTES', () {
      final ProbabilitesTroisModes p = probabilitesTroisModes(
        cleIdentite: 'K1',
        quatreReferences: lesQuatre(),
        table: TableCalibrationDecisionnelle.livree(),
      );
      final double? t0 = p.probabiliteVictoire(
          ModePronostic.iaInitiale, ReferenceTemporelle.iaInitialeT0);
      final double? t10 = p.probabiliteVictoire(
          ModePronostic.iaPmu, ReferenceTemporelle.iaPmuT10);
      expect(t0, isNotNull);
      expect(t10, isNotNull);
      expect(t0!, closeTo(kRefT0Top1, kTol));
      expect(t10!, closeTo(kRefT10Top1, kTol));
      // ★ TÉMOIN DE NON-SUBSTITUTION : si le module recopiait la valeur d'une
      //   référence dans l'autre, ces deux nombres seraient égaux.
      expect((t0 - t10).abs(), greaterThan(1e-3));
    });

    test('M-1.2 — aucun recalcul concurrent : la valeur suit la table', () {
      // Avec une table dont le recalage Platt est l'IDENTITÉ (pente 1,
      // ordonnée 0), la valeur doit être exactement la probabilité brute
      // 0,1878358502659548. Ce témoin prouve que le module APPLIQUE la table
      // au lieu de recalculer sa propre probabilité.
      final Map<String, Platt> identite = <String, Platt>{
        for (final String e in kEvenementsCalibres)
          e: const Platt(ordonnee: 0.0, pente: 1.0),
      };
      final TableCalibrationDecisionnelle tableIdentite =
          TableCalibrationDecisionnelle(
        parametres: ParametresCalibration(
          beta: kParametresInitiaux.beta,
          gamma: kParametresInitiaux.gamma,
          platt: identite,
        ),
      );
      final ProbabilitesTroisModes p = probabilitesTroisModes(
        cleIdentite: 'K1',
        quatreReferences: lesQuatre(),
        table: tableIdentite,
      );
      expect(
        p.probabiliteVictoire(
            ModePronostic.iaInitiale, ReferenceTemporelle.iaInitialeT0)!,
        closeTo(0.1878358502659548, 1e-9),
      );
    });
  });

  group('M-2 — une case indisponible ne reçoit RIEN du voisin', () {
    test('M-2.1 — mode ① sur une référence PMU seule : indisponible', () {
      final ProbabilitesTroisModes p = probabilitesTroisModes(
        cleIdentite: 'K1',
        quatreReferences: lesQuatre(),
        table: TableCalibrationDecisionnelle.livree(),
      );
      for (final ReferenceTemporelle ref in <ReferenceTemporelle>[
        ReferenceTemporelle.pmuT0,
        ReferenceTemporelle.pmuT10,
      ]) {
        final ProbabilitesCase? c =
            p.caseDe(ModePronostic.iaInitiale, ref);
        expect(c, isNotNull, reason: '$ref');
        expect(c!.estDisponible, isFalse, reason: '$ref');
        expect(c.motifAbsence, MotifProbabiliteAbsente.caseIndisponible,
            reason: '$ref');
        expect(c.probabiliteVictoireTop1, isNull,
            reason: 'aucune valeur empruntée pour $ref');
      }
    });

    test('M-2.2 — mode ③ sans résultat officiel : indisponible', () {
      final ProbabilitesTroisModes p = probabilitesTroisModes(
        cleIdentite: 'K1',
        quatreReferences: lesQuatre(),
        table: TableCalibrationDecisionnelle.livree(),
      );
      // On ne fournit AUCUNE arrivée : le mode ③ doit être refusé partout.
      for (final ReferenceTemporelle ref in ReferenceTemporelle.values) {
        final ProbabilitesCase? c =
            p.caseDe(ModePronostic.iaPmuResultats, ref);
        expect(c, isNotNull, reason: '$ref');
        expect(c!.estDisponible, isFalse, reason: '$ref');
        expect(c.probabiliteVictoireTop1, isNull, reason: '$ref');
      }
    });

    test('M-2.3 — référence absente : motif caseIndisponible, pas de valeur', () {
      final Map<ReferenceTemporelle, EtatPronostic?> partiel =
          <ReferenceTemporelle, EtatPronostic?>{
        ReferenceTemporelle.iaInitialeT0: etatT0(),
        ReferenceTemporelle.pmuT0: null,
        ReferenceTemporelle.iaPmuT10: etatT10(),
        ReferenceTemporelle.pmuT10: null,
      };
      final ProbabilitesTroisModes p = probabilitesTroisModes(
        cleIdentite: 'K1',
        quatreReferences: partiel,
        table: TableCalibrationDecisionnelle.livree(),
      );
      for (final ReferenceTemporelle ref in <ReferenceTemporelle>[
        ReferenceTemporelle.pmuT0,
        ReferenceTemporelle.pmuT10,
      ]) {
        final ProbabilitesCase? c =
            p.caseDe(ModePronostic.iaInitiale, ref);
        expect(c!.estDisponible, isFalse);
        expect(c.probabiliteVictoireTop1, isNull);
      }
      // Les cases disponibles le RESTENT : on n'a rien cassé.
      expect(
        p.probabiliteVictoire(
            ModePronostic.iaInitiale, ReferenceTemporelle.iaInitialeT0),
        isNotNull,
      );
    });

    test('M-2.4 — effectif insuffisant : motif dédié', () {
      final EtatPronostic court = EtatPronostic(
        cleIdentite: 'K1',
        reference: ReferenceTemporelle.iaInitialeT0,
        classement: <ZtPartant>[partant('1', 90, 1), partant('2', 80, 2)],
        instant: 'T0',
      );
      final ProbabilitesTroisModes p = probabilitesTroisModes(
        cleIdentite: 'K1',
        quatreReferences: <ReferenceTemporelle, EtatPronostic?>{
          ReferenceTemporelle.iaInitialeT0: court,
          ReferenceTemporelle.pmuT0: null,
          ReferenceTemporelle.iaPmuT10: null,
          ReferenceTemporelle.pmuT10: null,
        },
        table: TableCalibrationDecisionnelle.livree(),
      );
      final ProbabilitesCase? c =
          p.caseDe(ModePronostic.iaInitiale, ReferenceTemporelle.iaInitialeT0);
      expect(c!.estDisponible, isFalse);
      expect(c.motifAbsence, MotifProbabiliteAbsente.effectifInsuffisant);
    });
  });

  group('M-3 — compatibilité V6 et indépendance des mesures', () {
    test('M-3.1 — la β employée est celle de l\'échelle affichée', () {
      final String src = File(
              'lib/services/laboratoire/probabilites_trois_modes.dart')
          .readAsStringSync();
      expect(src.contains('kBetaMesure20261216'), isTrue);
      // Le β de la formule S (1) et le β brut n'ont rien à faire ici.
      expect(src.contains('kBetaFormuleS'), isFalse);
      expect(src.contains('kBetaScoreBrut20261216'), isFalse);
    });

    test('M-3.2 — aucune fusion avec la probabilité de marché', () {
      final String src = File(
              'lib/services/laboratoire/probabilites_trois_modes.dart')
          .readAsStringSync();
      // Les deux grandeurs doivent rester séparées : aucun import du module
      // de marché dans ce fichier.
      expect(src.contains('probabilite_pari_marche'), isFalse);
      expect(src.contains('probabilitePariMarche'), isFalse);
    });

    test('M-3.3 — la matrice PC-19 reste la seule autorité sur les cases', () {
      final String src = File(
              'lib/services/laboratoire/probabilites_trois_modes.dart')
          .readAsStringSync();
      expect(src.contains('construireMatriceTroisModes'), isTrue,
          reason: 'le module doit déléguer l\'existence des cases à PC-19');
      // Et il ne doit PAS réimplémenter la règle d\'applicabilité.
      expect(src.contains('_modeApplicable'), isFalse);
    });

    test('M-3.4 — onze cases au plus, et les indisponibles sont COMPTÉES', () {
      final ProbabilitesTroisModes p = probabilitesTroisModes(
        cleIdentite: 'K1',
        quatreReferences: lesQuatre(),
        table: TableCalibrationDecisionnelle.livree(),
      );
      int dispo = 0;
      int indispo = 0;
      for (final ModePronostic m in ModePronostic.values) {
        for (final ReferenceTemporelle r in ReferenceTemporelle.values) {
          final ProbabilitesCase? c = p.caseDe(m, r);
          expect(c, isNotNull, reason: '$m/$r');
          if (c!.estDisponible) {
            dispo++;
          } else {
            indispo++;
            expect(c.motifAbsence, isNotNull, reason: '$m/$r sans motif');
          }
        }
      }
      expect(dispo + indispo, 12);
      // Modes ①② : 2 modes × 2 références IA = 4 cases disponibles.
      // Mode ③ : aucune, faute de résultat officiel.
      expect(dispo, 4);
      expect(indispo, 8);
    });
  });
}
