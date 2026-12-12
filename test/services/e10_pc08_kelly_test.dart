// É10 renforcée / PC-08 — Kelly (NA-10, NA-11).
//
// NA-10 : un score IA sur 100 n'est pas une probabilité. Sans probabilité
//         étalonnée, aucune mise n'est conseillée.
// NA-11 : la cote nette du Kelly de backtesting est celle OBSERVÉE sur les
//         paris gagnés, plus la constante 3,5 ; non calculable ⇒ null.
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/backtesting_service.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart';

void main() {
  group('PC-08 / NA-10 — GainCalculator.kellyFraction', () {
    test('K-01 sans probabilité étalonnée : 0, aucune mise conseillée', () {
      expect(GainCalculator.kellyFraction(cote: 4, probabiliteCalibree: null),
          0.0);
      expect(
          GainCalculator.miseConseilleeKelly(
              bankroll: 500, cote: 4, probabiliteCalibree: null),
          0.0);
    });

    test('K-02 un score sur 100 passé par erreur est refusé (hors ]0;1[)', () {
      expect(GainCalculator.kellyFraction(cote: 4, probabiliteCalibree: 85),
          0.0);
      expect(GainCalculator.kellyFraction(cote: 4, probabiliteCalibree: 1),
          0.0);
      expect(GainCalculator.kellyFraction(cote: 4, probabiliteCalibree: 0),
          0.0);
      expect(
          GainCalculator.kellyFraction(
              cote: 4, probabiliteCalibree: double.nan),
          0.0);
    });

    test('K-03 probabilité étalonnée : (b·p − q)/b ÷ 4', () {
      // p = 0,30 ; cote 4 ⇒ b = 3 ; (0,9 − 0,7)/3 = 0,0667 ; ÷4 = 0,016667.
      expect(GainCalculator.kellyFraction(cote: 4, probabiliteCalibree: 0.30),
          closeTo(0.2 / 3 / 4, 1e-12));
      // Espérance négative : p = 0,20 ; cote 4 ⇒ (0,6 − 0,8)/3 < 0 ⇒ 0.
      expect(GainCalculator.kellyFraction(cote: 4, probabiliteCalibree: 0.20),
          0.0);
      // Cote sans gain possible.
      expect(GainCalculator.kellyFraction(cote: 1, probabiliteCalibree: 0.9),
          0.0);
    });
  });

  group('PC-08 / NA-11 — StatTypePari.kellyFraction', () {
    StatTypePari serie(int gagnes, int perdus, double gainNetParGagne) {
      final s = StatTypePari();
      for (var i = 0; i < gagnes; i++) {
        s.ajouterPari(true, gainNetParGagne, 2);
      }
      for (var i = 0; i < perdus; i++) {
        s.ajouterPari(false, -2, 2);
      }
      return s;
    }

    test('K-04 moins de 5 paris : non calculable (null, pas 0)', () {
      expect(serie(2, 2, 7).kellyFraction(), isNull);
    });

    test('K-05 aucun pari gagné : cote nette inconnue ⇒ null', () {
      final s = serie(0, 10, 0);
      expect(s.coteNetteObservee, isNull);
      expect(s.kellyFraction(), isNull);
    });

    test('K-06 la cote nette est celle observée, pas une constante', () {
      // 3 gagnés sur 10, gain net 7 pour 2 misés ⇒ b = 3,5 ; p = 0,30.
      final a = serie(3, 7, 7);
      expect(a.coteNetteObservee, closeTo(3.5, 1e-12));
      expect(a.kellyFraction(), closeTo((0.3 * 3.5 - 0.7) / 3.5, 1e-12));
      // Même fréquence, gain net 4 pour 2 misés ⇒ b = 2 ; espérance < 0 ⇒ 0.
      final b = serie(3, 7, 4);
      expect(b.coteNetteObservee, closeTo(2.0, 1e-12));
      expect(b.kellyFraction(), 0.0);
    });

    test('K-07 plafond de 25 % conservé', () {
      // 9 gagnés sur 10, b = 5 ⇒ (4,5 − 0,1)/5 = 0,88 ⇒ plafonné à 0,25.
      expect(serie(9, 1, 10).kellyFraction(), 0.25);
    });
  });
}
