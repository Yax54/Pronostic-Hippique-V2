// ═══════════════════════════════════════════════════════════════════════════
//  MESURE D'IMPACT — HEURE DE DÉPART D'UNE COURSE PMU
//
//  OBJET : vérifier que `PmuCourse.heureDepart` représente l'INSTANT ABSOLU
//          du départ, et non une heure murale parisienne rangée dans un objet
//          marqué UTC.
//
//  POURQUOI CETTE DISTINCTION N'EST PAS COSMÉTIQUE (dépendances mesurées) :
//    • lib/providers/pmu_provider.dart:379
//        `if (c.heureDepart.isBefore(maintenant)) continue;`
//      → décide si l'on interroge la source pour une course ;
//    • lib/data/connaissances/_services/depot_pronostics_externes.dart:315
//        `if (acquisLe.isAfter(p.heureDepart!))`
//      → décide si la PREUVE « acquisition avant départ » est accordée.
//
//  MÉTHODE : aucune fonction de conversion n'est réutilisée pour calculer
//            l'attendu. L'attendu est l'instant absolu que l'on a soi-même
//            choisi (`dep`), et l'on compare la valeur produite à cet instant.
// ═══════════════════════════════════════════════════════════════════════════
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/pmu_models.dart';

/// Construit le JSON minimal accepté par [PmuCourse.fromJson].
Map<String, dynamic> _programmeJson(int tsMillisecondes) => <String, dynamic>{
      'numReunion': 3,
      'numOrdre': 5,
      'libelle': 'PRIX DE MESURE',
      'libelleCourt': 'PRIX MESURE',
      'heureDepart': tsMillisecondes,
      'distance': 2400,
      'discipline': 'TROT',
      'specialite': 'TROT',
      'montantPrix': 40000,
      'nombreDeclaresPartants': 12,
      'statut': 'PROGRAMME',
    };

void main() {
  group('I-1 — heureDepart est un INSTANT, pas une heure murale', () {
    test('hiver : l\'instant restitué est identique à l\'instant source', () {
      // 15h15 heure de Paris, en heure d'hiver (UTC+1) = 14h15 UTC.
      final DateTime dep = DateTime.utc(2026, 12, 5, 14, 15);
      final PmuCourse c =
          PmuCourse.fromJson(_programmeJson(dep.millisecondsSinceEpoch));

      final Duration ecart = c.heureDepart.difference(dep);
      expect(
        ecart,
        Duration.zero,
        reason: 'heureDepart doit être le MÊME instant absolu que celui publié '
            'par la source ; un écart non nul signifie que l\'heure murale '
            'parisienne a été rangée telle quelle dans un objet horodaté.',
      );
    });

    test('été : l\'instant restitué est identique à l\'instant source', () {
      // 15h15 heure de Paris, en heure d'été (UTC+2) = 13h15 UTC.
      final DateTime dep = DateTime.utc(2027, 7, 14, 13, 15);
      final PmuCourse c =
          PmuCourse.fromJson(_programmeJson(dep.millisecondsSinceEpoch));

      expect(c.heureDepart.difference(dep), Duration.zero,
          reason: 'même exigence en heure d\'été, où le décalage vaut UTC+2.');
    });

    test('le décalage observé ne dépend pas de la saison de la course', () {
      final DateTime hiver = DateTime.utc(2026, 12, 5, 14, 15);
      final DateTime ete = DateTime.utc(2027, 7, 14, 13, 15);
      final PmuCourse cHiver =
          PmuCourse.fromJson(_programmeJson(hiver.millisecondsSinceEpoch));
      final PmuCourse cEte =
          PmuCourse.fromJson(_programmeJson(ete.millisecondsSinceEpoch));

      // Si heureDepart est un instant, l'écart est nul dans les deux cas.
      // S'il porte l'heure murale, l'écart vaut +1 h en hiver et +2 h en été :
      // c'est précisément la signature du défaut.
      expect(cHiver.heureDepart.difference(hiver), Duration.zero);
      expect(cEte.heureDepart.difference(ete), Duration.zero);
    });
  });

  group('I-2 — conséquence opérationnelle mesurée', () {
    test('une course à venir dans 10 min est bien vue comme à venir', () {
      final DateTime maintenant = DateTime.now();
      final DateTime dep = maintenant.add(const Duration(minutes: 10));
      final PmuCourse c =
          PmuCourse.fromJson(_programmeJson(dep.millisecondsSinceEpoch));

      // Consommateur réel : pmu_provider.dart:379
      expect(c.heureDepart.isBefore(maintenant), isFalse,
          reason: 'la course part dans 10 minutes : elle ne doit pas être '
              'écartée comme déjà courue.');

      // Marge réelle annoncée, en minutes. Elle doit valoir ~10.
      final int marge = c.heureDepart.difference(maintenant).inMinutes;
      expect(marge, inInclusiveRange(9, 11),
          reason: 'la marge avant départ doit être celle de la réalité : '
              'toute valeur supérieure trahit un décalage de fuseau.');
    });

    test('une course partie il y a 90 min n\'est PAS vue comme à venir', () {
      final DateTime maintenant = DateTime.now();
      final DateTime dep = maintenant.subtract(const Duration(minutes: 90));
      final PmuCourse c =
          PmuCourse.fromJson(_programmeJson(dep.millisecondsSinceEpoch));

      expect(c.heureDepart.isBefore(maintenant), isTrue,
          reason: 'le départ a eu lieu il y a 90 minutes : la course est '
              'terminée. La voir « à venir » ferait interroger la source pour '
              'une course courue et accorderait à tort la preuve '
              '« acquisition avant départ ».');
    });
  });
}
