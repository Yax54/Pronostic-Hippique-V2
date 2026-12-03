// ═══════════════════════════════════════════════════════════════════════════
//  VÉRIFICATION DU FUSEAU EUROPE/PARIS — HIVER, ÉTÉ, BASCULES, FRONTIÈRES
//
//  Ce test ne teste aucune formule métier : uniquement `lib/utils/fuseau_paris`.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/utils/fuseau_paris.dart';

void main() {
  group('décalage Paris', () {
    test('HIVER : UTC+1', () {
      expect(decalageParisDepuisUtc(DateTime.utc(2026, 11, 28, 12)),
          const Duration(hours: 1));
      expect(decalageParisDepuisUtc(DateTime.utc(2026, 1, 15, 12)),
          const Duration(hours: 1));
      expect(decalageParisDepuisUtc(DateTime.utc(2026, 12, 31, 23)),
          const Duration(hours: 1));
    });

    test('ÉTÉ : UTC+2', () {
      expect(decalageParisDepuisUtc(DateTime.utc(2026, 7, 14, 12)),
          const Duration(hours: 2));
      expect(decalageParisDepuisUtc(DateTime.utc(2026, 8, 15, 12)),
          const Duration(hours: 2));
    });

    test('BASCULE PRINTEMPS 2026 : dernier dimanche de mars = 29/03', () {
      // 29/03/2026 : passage à 01:00 UTC.
      expect(decalageParisDepuisUtc(DateTime.utc(2026, 3, 29, 0, 59)),
          const Duration(hours: 1),
          reason: 'une minute avant');
      expect(decalageParisDepuisUtc(DateTime.utc(2026, 3, 29, 1, 0)),
          const Duration(hours: 2),
          reason: 'à la bascule exacte');
      expect(decalageParisDepuisUtc(DateTime.utc(2026, 3, 29, 1, 1)),
          const Duration(hours: 2),
          reason: 'une minute après');
    });

    test('BASCULE AUTOMNE 2026 : dernier dimanche d\'octobre = 25/10', () {
      expect(decalageParisDepuisUtc(DateTime.utc(2026, 10, 25, 0, 59)),
          const Duration(hours: 2),
          reason: 'une minute avant');
      expect(decalageParisDepuisUtc(DateTime.utc(2026, 10, 25, 1, 0)),
          const Duration(hours: 1),
          reason: 'à la bascule exacte');
      expect(decalageParisDepuisUtc(DateTime.utc(2026, 10, 25, 1, 1)),
          const Duration(hours: 1),
          reason: 'une minute après');
    });
  });

  group('frontières de journée — le cas qui avait échoué', () {
    test('HIVER : minuit Paris = 23:00Z la veille → BON jour', () {
      // 28/11/2026 00:00 Paris = 27/11/2026 23:00Z
      final DateTime instant = DateTime.utc(2026, 11, 27, 23);
      expect(jourParisIso(instant), '2026-11-28',
          reason: 'c\'était le défaut mesuré : 27/11 avec .toLocal() en UTC');
    });

    test('ÉTÉ : minuit Paris = 22:00Z la veille → BON jour', () {
      // 14/07/2027 00:00 Paris = 13/07/2027 22:00Z
      final DateTime instant = DateTime.utc(2027, 7, 13, 22);
      expect(jourParisIso(instant), '2027-07-14',
          reason: 'un décalage constant de +1 h donnerait 13/07 : FAUX');
    });

    test('ÉTÉ : 23:00Z le 13/07 = 01:00 Paris le 14/07 → 14/07', () {
      expect(jourParisIso(DateTime.utc(2027, 7, 13, 23)), '2027-07-14');
    });

    test('HIVER : 12:00Z reste le même jour', () {
      expect(jourParisIso(DateTime.utc(2026, 11, 28, 12)), '2026-11-28');
    });

    test('passage d\'année : 31/12 23:30Z → 01/01 Paris', () {
      expect(jourParisIso(DateTime.utc(2026, 12, 31, 23, 30)), '2027-01-01');
    });
  });

  group('indépendance vis-à-vis du fuseau de l\'appareil', () {
    test('un DateTime local et son équivalent UTC donnent le même jour', () {
      final DateTime local = DateTime(2027, 7, 14, 10, 0);
      final DateTime utc = local.toUtc();
      expect(jourParisIso(local), jourParisIso(utc),
          reason: 'le résultat ne doit dépendre que de l\'instant absolu');
    });

    test('le résultat est stable quel que soit le point d\'entrée', () {
      final DateTime base = DateTime.utc(2027, 7, 13, 22);
      for (var h = 0; h < 24; h++) {
        final DateTime t = base.add(Duration(hours: h));
        expect(
            jourParisIso(t),
            jourParisIso(
                DateTime.utc(t.year, t.month, t.day, t.hour, t.minute)));
      }
    });
  });
}
