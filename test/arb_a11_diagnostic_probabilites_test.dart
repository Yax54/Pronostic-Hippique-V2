// ═══════════════════════════════════════════════════════════════════════════
//  ARB-A11 — DIAGNOSTIC DES PROBABILITÉS : LECTURE SEULE, VÉRIFIÉ
//
//  Les valeurs attendues viennent du calcul Python INDÉPENDANT
//  `recherche_math/scripts/71_arb_a11_calibration.py` et
//  `72_arb_a11_baseline.py`, journaux `resultats/71_*.log` et `72_*.log`.
//  Elles ne sont PAS recopiées du code Dart : c'est la conformité Dart↔Python
//  qui est ainsi prouvée, exigence explicite de la consigne (§3).
//
//  Mesures de référence sur 846 courses d'épreuve (jour ≥ 48, frontière
//  17/11/2026 → 18/11/2026, jamais déplacée) :
//    · softmax β = 0,0620 : ECE 0,0058 · Brier 0,07261 · log-loss/cheval 0,1906
//    · score/100          : ECE 0,3632 · Brier 0,24376 · somme 5,42 par course
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/diagnostic_probabilites_ia.dart';
import 'package:pronostic_hippique/services/recherche/variantes_mathematiques.dart'
    show kBetaSoftmaxRecherche20261213;

void main() {
  group('A11-1 — le diagnostic n\'entre dans aucune décision', () {
    test('la bascule d\'affichage est DÉSACTIVÉE', () {
      expect(kArbA11BasculeAffichage, isFalse,
          reason: 'l\'autorisation porte sur la LECTURE SEULE : '
              'l\'affichage historique doit rester celui de production');
    });

    test('β est celui de la recherche, et il est DISTINCT de β = 1', () {
      expect(kArbA11Beta, 0.0620);
      expect(kArbA11Beta, kBetaSoftmaxRecherche20261213);
      expect(kArbA11Beta, isNot(1.0),
          reason: 'β = 1 est celui de la formule S du chantier 56, figé et '
              'protégé ; les confondre serait une faute');
    });

    test('aucun fichier de décision ne lit le diagnostic', () {
      // Preuve statique EXÉCUTABLE : on lit réellement les sources.
      final List<String> interdits = <String>[
        'lib/services/recommandation_pari_service.dart',
        'lib/services/ia_memory_service.dart',
        'lib/services/apprentissage_ia_service.dart',
      ];
      final List<String> fautifs = <String>[];
      for (final String f in interdits) {
        final File file = File(f);
        if (!file.existsSync()) continue;
        if (file.readAsStringSync().contains('diagnostic_probabilites_ia')) {
          fautifs.add(f);
        }
      }
      expect(fautifs, isEmpty,
          reason: 'le diagnostic est en LECTURE SEULE : aucun service de '
              'décision ne doit l\'importer.\n${fautifs.join("\n")}');
    });
  });

  group('A11-2 — conformité Dart ↔ Python sur les valeurs mesurées', () {
    // Les cinq scores de `variantes_mathematiques_test.dart` VM-01, dont les
    // probabilités ont été calculées indépendamment en Python/numpy.
    final Map<String, double> s = <String, double>{
      '1': 62.0, '2': 55.5, '3': 48.0, '4': 71.25, '5': 40.0,
    };

    test('les probabilités reproduisent la référence Python à 1e-10', () {
      final DiagnosticProbabilites d =
          diagnostiquerProbabilites(bruts: s, beta: 0.0620);
      expect(d.probabilites['1'], closeTo(0.242824216356, 1e-10));
      expect(d.probabilites['2'], closeTo(0.162282361799, 1e-10));
      expect(d.probabilites['3'], closeTo(0.101935248399, 1e-10));
      expect(d.probabilites['4'], closeTo(0.430883517297, 1e-10));
      expect(d.probabilites['5'], closeTo(0.062074656148, 1e-10));
    });

    test('la somme vaut 1 à la tolérance machine', () {
      final DiagnosticProbabilites d = diagnostiquerProbabilites(bruts: s);
      expect(d.somme, closeTo(1.0, 1e-12));
      expect(d.sommeIncoherente, isFalse);
    });

    test('le favori est le score maximal, sa probabilité est la plus haute',
        () {
      final DiagnosticProbabilites d = diagnostiquerProbabilites(bruts: s);
      expect(d.favori, '4');
      expect(d.probabiliteFavori, closeTo(0.430883517297, 1e-10));
    });

    test('entropie bornée par ln(N), atteinte à scores égaux', () {
      final DiagnosticProbabilites egal = diagnostiquerProbabilites(
        bruts: <String, double>{for (int i = 0; i < 8; i++) '$i': 60.0},
      );
      expect(egal.entropie, closeTo(math.log(8), 1e-12));
      final DiagnosticProbabilites inegal = diagnostiquerProbabilites(bruts: s);
      expect(inegal.entropie, lessThan(math.log(5)));
      expect(inegal.entropie, greaterThan(0.0));
    });
  });

  group('A11-3 — robustesse numérique', () {
    test('aucune valeur non finie, y compris à β = 500', () {
      final Map<String, double> s = <String, double>{
        '1': 62.0, '2': 55.5, '3': 48.0, '4': 71.25, '5': 40.0,
      };
      for (final double b in <double>[-0.062, 0.0, 1e-9, 0.062, 5.0, 500.0]) {
        final DiagnosticProbabilites d =
            diagnostiquerProbabilites(bruts: s, beta: b);
        for (final double v in d.probabilites.values) {
          expect(v.isNaN, isFalse, reason: 'β = $b : NaN interdit');
          expect(v.isInfinite, isFalse, reason: 'β = $b : infini interdit');
          expect(v, inInclusiveRange(0.0, 1.0), reason: 'β = $b');
        }
        expect(d.somme, closeTo(1.0, 1e-9), reason: 'β = $b : somme à 1');
      }
    });

    test('invariance par translation du score', () {
      final Map<String, double> a = <String, double>{
        '1': 62.0, '2': 55.5, '3': 48.0,
      };
      final Map<String, double> b = <String, double>{
        '1': 62.0 + 17.0, '2': 55.5 + 17.0, '3': 48.0 + 17.0,
      };
      final DiagnosticProbabilites da = diagnostiquerProbabilites(bruts: a);
      final DiagnosticProbabilites db = diagnostiquerProbabilites(bruts: b);
      for (final String k in a.keys) {
        expect(db.probabilites[k], closeTo(da.probabilites[k]!, 1e-12));
      }
    });

    test('score très grand : le maximum reçoit une probabilité finie', () {
      final DiagnosticProbabilites d = diagnostiquerProbabilites(
        bruts: <String, double>{'1': 1e9, '2': -1e9},
      );
      expect(d.probabilites['1']!.isFinite, isTrue);
      expect(d.probabilites['1'], closeTo(1.0, 1e-9));
      expect(d.probabilites['2'], closeTo(0.0, 1e-9));
    });

    test('course vide : diagnostic vide, jamais d\'exception', () {
      final DiagnosticProbabilites d =
          diagnostiquerProbabilites(bruts: <String, double>{});
      expect(d.effectif, 0);
      expect(d.somme, 0.0);
      expect(d.favori, isNull);
      expect(d.probabiliteFavori, isNull);
      // ⚠️ On rend un diagnostic EXPLICITEMENT vide, pas une chaîne qui
      //    aurait l'air d'une réponse.
      expect(d.sommeIncoherente, isTrue,
          reason: 'une somme de 0 sur une course vide EST incohérente : '
              'on ne la fait pas passer pour une distribution');
    });

    test('un seul partant : probabilité 1', () {
      final DiagnosticProbabilites d = diagnostiquerProbabilites(
        bruts: <String, double>{'7': 42.0},
      );
      expect(d.probabilites['7'], closeTo(1.0, 1e-12));
      expect(d.favori, '7');
    });
  });

  group('A11-4 — le biais de champ est corrigé, mesuré', () {
    test('à scores égaux, la probabilité décroît strictement avec N', () {
      double p(int n) => diagnostiquerProbabilites(
            bruts: <String, double>{
              for (int i = 0; i < n; i++) '$i': 60.0,
            },
          ).probabilites['0']!;
      expect(p(6), closeTo(1 / 6, 1e-12));
      expect(p(14), closeTo(1 / 14, 1e-12));
      expect(p(18), closeTo(1 / 18, 1e-12));
      expect(p(6) > p(14) && p(14) > p(18), isTrue,
          reason: 'le score/100, lui, prédit 0,575 / 0,599 / 0,563 quelle que '
              'soit la taille du champ : il en est incapable par construction');
    });

    test('un score identique dans deux champs donne des probabilités '
        'DIFFÉRENTES', () {
      // Le score brut de 60 est le même ; la probabilité ne l'est pas.
      final DiagnosticProbabilites petit = diagnostiquerProbabilites(
        bruts: <String, double>{'1': 60.0, '2': 50.0, '3': 40.0},
      );
      final DiagnosticProbabilites grand = diagnostiquerProbabilites(
        bruts: <String, double>{
          '1': 60.0, '2': 50.0, '3': 40.0, '4': 40.0, '5': 40.0,
          '6': 40.0, '7': 40.0, '8': 40.0, '9': 40.0, '10': 40.0,
        },
      );
      expect(petit.probabilites['1'], greaterThan(grand.probabilites['1']!));
    });
  });

  group('A11-5 — la lecture historique n\'est pas une probabilité', () {
    test('la somme vaut le score moyen divisé par cent, pas 1', () {
      // Reproduit le défaut mesuré : somme 5,42 par course sur l'épreuve.
      final Map<String, double> affiches = <String, double>{
        '1': 88.0, '2': 79.5, '3': 57.8, '4': 91.2, '5': 65.0,
      };
      final DiagnosticProbabilites h =
          diagnostiquerLectureHistorique(scoresAffiches: affiches);
      final double sommeAttendue =
          affiches.values.reduce((double a, double b) => a + b) / 100.0;
      expect(h.somme, closeTo(sommeAttendue, 1e-12));
      expect(h.somme, greaterThan(1.0),
          reason: 'une somme supérieure à 1 EST le défaut mesuré : '
              'ce n\'est pas une distribution de probabilité');
      expect(h.origine, OrigineProbabilites.scoreAfficheDivise100);
      expect(h.sommeIncoherente, isTrue);
    });

    test('l\'écart de lecture est calculable et signé', () {
      final Map<String, double> bruts = <String, double>{
        '1': 88.0, '2': 79.5, '3': 57.8,
      };
      final DiagnosticProbabilites soft =
          diagnostiquerProbabilites(bruts: bruts);
      final DiagnosticProbabilites hist =
          diagnostiquerLectureHistorique(scoresAffiches: bruts);
      final double? e = ecartDeLecture(
          softmax: soft, historique: hist, numero: '1');
      expect(e, isNotNull);
      // La lecture historique surestime le favori : écart positif.
      expect(e!, greaterThan(0.0),
          reason: 'mesuré sur l\'épreuve : +0,6721 pour le 1er sélectionné');
    });

    test('aucun écart calculé pour un partant absent d\'une des deux tables',
        () {
      final DiagnosticProbabilites soft = diagnostiquerProbabilites(
        bruts: <String, double>{'1': 60.0, '2': 50.0},
      );
      final DiagnosticProbabilites hist =
          diagnostiquerLectureHistorique(scoresAffiches: <String, double>{
        '1': 80.0,
      });
      expect(
          ecartDeLecture(softmax: soft, historique: hist, numero: '2'), isNull,
          reason: 'on ne compare pas une absence à un nombre');
    });
  });
}
