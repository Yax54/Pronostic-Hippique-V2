// ═══════════════════════════════════════════════════════════════════════════
//  §12 / 5.4 — HARNAIS DES TRANCHES ECE DE FABLE
//
//  Les bornes de la consigne sont recopiées en LITTÉRAUX dans ce fichier :
//  0 / 3 / 6 / 10 / 15 / 20 / 30 / 45 / 100 %. Si le module en déplaçait une,
//  les tests frontières échoueraient.
//
//  Ce qui est mesuré :
//    · les huit tranches existent, avec les bonnes bornes ;
//    · chaque frontière tombe du bon côté (test à ±1e-9) ;
//    · une tranche vide est CONSERVÉE et déclarée vide, jamais supprimée ;
//    · l'ECE de Fable et l'ECE uniforme sont DEUX grandeurs distinctes,
//      calculées séparément, et leur écart est publié.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/recherche/calibration_probabilites.dart';

// ── BORNES DE LA CONSIGNE, RECOPIÉES ──────────────────────────────────────
const List<double> kRefBornes = <double>[
  0.0,
  3.0,
  6.0,
  10.0,
  15.0,
  20.0,
  30.0,
  45.0,
  100.0,
];

const double kEps = 1e-9;

void main() {
  group('E-1 — les bornes sont EXACTEMENT celles de la consigne', () {
    test('E-1.1 — neuf bornes, huit tranches, dans l\'ordre', () {
      expect(kBornesTranchesEceFable.length, kRefBornes.length);
      for (int i = 0; i < kRefBornes.length; i++) {
        expect(kBornesTranchesEceFable[i], kRefBornes[i], reason: 'borne $i');
      }
      expect(kNombreTranchesEceFable, 8);
      expect(kNombreTranchesEceFable,
          kBornesTranchesEceFable.length - 1);
    });

    test('E-1.2 — les bornes sont STRICTEMENT croissantes', () {
      for (int i = 1; i < kBornesTranchesEceFable.length; i++) {
        expect(kBornesTranchesEceFable[i],
            greaterThan(kBornesTranchesEceFable[i - 1]),
            reason: 'borne $i non croissante');
      }
    });
  });

  group('E-2 — chaque frontière tombe du bon côté', () {
    test('E-2.1 — les probabilités JUSTE SOUS une borne restent en dessous', () {
      // (probabilité, tranche attendue) — dérivées des bornes de la consigne.
      const List<(double, int)> cas = <(double, int)>[
        (0.0, 0),
        (0.0299999, 0),
        (0.03, 1),
        (0.0599999, 1),
        (0.06, 2),
        (0.0999999, 2),
        (0.10, 3),
        (0.1499999, 3),
        (0.15, 4),
        (0.1999999, 4),
        (0.20, 5),
        (0.2999999, 5),
        (0.30, 6),
        (0.4499999, 6),
        (0.45, 7),
        (1.0, 7),
      ];
      for (final (double p, int attendu) in cas) {
        expect(trancheEceFable(p), attendu,
            reason: 'p=$p devrait tomber dans la tranche $attendu');
      }
    });

    test('E-2.2 — témoin de frontière à ±1e-9 autour de chaque borne', () {
      for (int i = 1; i < kRefBornes.length - 1; i++) {
        final double borne = kRefBornes[i] / 100.0;
        // Juste en dessous : tranche i-1.
        expect(trancheEceFable(borne - kEps), i - 1,
            reason: 'borne ${kRefBornes[i]} % : juste en dessous');
        // Exactement : tranche i (borne incluse en bas).
        expect(trancheEceFable(borne), i,
            reason: 'borne ${kRefBornes[i]} % : exactement');
      }
    });

    test('E-2.3 — hors bornes : ramené, jamais levé', () {
      expect(trancheEceFable(-0.5), 0);
      expect(trancheEceFable(1.5), 7);
      expect(trancheEceFable(double.nan), 7);
      expect(trancheEceFable(double.infinity), 7);
    });
  });

  group('E-3 — les tranches vides sont CONSERVÉES', () {
    test('E-3.1 — un échantillon partiel produit huit tranches, dont des vides',
        () {
      final (double e, List<TrancheEce> t) =
          eceTranchesFable(<(double, int)>[(0.02, 0), (0.02, 1)]);
      expect(t.length, 8, reason: 'une tranche vide ne doit pas disparaître');
      expect(t[0].effectif, 2);
      expect(t[0].estVide, isFalse);
      // Les sept autres sont vides, et le DISENT.
      for (int i = 1; i < 8; i++) {
        expect(t[i].estVide, isTrue, reason: 'tranche $i');
        expect(t[i].effectif, 0);
        expect(t[i].prevuMoyen, isNull,
            reason: 'vide ⇒ inconnu, jamais 0');
        expect(t[i].observeMoyen, isNull);
        expect(t[i].ecart, isNull);
      }
      expect(e.isFinite, isTrue);
      expect(e, greaterThanOrEqualTo(0.0));
    });

    test('E-3.2 — échantillon vide : ECE 0 et huit tranches vides', () {
      final (double e, List<TrancheEce> t) =
          eceTranchesFable(const <(double, int)>[]);
      expect(e, 0.0);
      expect(t.length, 8);
      for (final TrancheEce x in t) {
        expect(x.estVide, isTrue);
      }
    });

    test('E-3.3 — les bornes des tranches sont celles du module', () {
      final (double _, List<TrancheEce> t) =
          eceTranchesFable(<(double, int)>[(0.5, 1)]);
      for (int i = 0; i < 8; i++) {
        expect(t[i].borneBassePourCent, kRefBornes[i]);
        expect(t[i].borneHautePourCent, kRefBornes[i + 1]);
      }
    });
  });

  group('E-4 — ECE de Fable et ECE uniforme sont DISTINCTES', () {
    test('E-4.1 — valeurs calculées hors du code testé', () {
      // Jeu de six observations : 3 dans [0,3[, 2 dans [15,20[, 1 dans [45,100[.
      // Calcul à la main (Σ n_t/N · |prévu − observé|) = 0.34 exactement.
      const List<(double, int)> paires = <(double, int)>[
        (0.02, 0),
        (0.02, 0),
        (0.02, 1),
        (0.15, 0),
        (0.15, 1),
        (0.60, 1),
      ];
      expect(eceFable(paires), closeTo(0.34, 1e-12));
      // L'ECE uniforme à 10 tranches donne, sur CE jeu, la même valeur : les
      // deux points tombent dans des tranches de même contenu. Ce n'est donc
      // PAS un témoin de discrimination — le témoin suit.
      expect(ece(paires), closeTo(0.34, 1e-12));
      expect(ecartEceUniformeVsFable(paires), closeTo(0.0, 1e-12));
    });

    test('E-4.2 — TÉMOIN : un jeu qui SÉPARE les deux découpages', () {
      // Trois probabilités proches de 0, la première à 0,02 et deux à 0,08.
      // Découpage uniforme : 0,02 → tranche 0 ; 0,08 → tranche 0 aussi (elles
      // sont diluées ensemble). Découpage de Fable : 0,02 → tranche 0 ;
      // 0,08 → tranche 2. Les deux ECE DIFFÈRENT donc.
      const List<(double, int)> paires = <(double, int)>[
        (0.02, 0),
        (0.08, 0),
        (0.08, 1),
      ];
      final double fable = eceFable(paires);
      final double uniforme = ece(paires);
      expect((fable - uniforme).abs(), greaterThan(1e-9),
          reason: 'les deux découpages doivent donner des résultats distincts '
              'sur un jeu qui les sépare ; mesuré fable=$fable '
              'uniforme=$uniforme');
      expect(ecartEceUniformeVsFable(paires), greaterThan(1e-9));
    });

    test('E-4.3 — l\'ECE de Fable ne dépasse jamais 1', () {
      final List<(double, int)> paires = <(double, int)>[
        for (int i = 0; i < 100; i++) (i / 100.0, i.isEven ? 1 : 0),
      ];
      final double e = eceFable(paires);
      expect(e, greaterThanOrEqualTo(0.0));
      expect(e, lessThanOrEqualTo(1.0));
    });
  });
}
