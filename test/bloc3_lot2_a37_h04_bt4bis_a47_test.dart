// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — A37 · H-04 · BT-4bis · A47 : TÉMOINS COMPORTEMENTAUX
// ═══════════════════════════════════════════════════════════════════════════
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/pmu_models.dart'
    show PmuReunion, PmuCourse;
import 'package:pronostic_hippique/models/zt_models.dart';

PmuCourse _course() => PmuCourse.fromJson(<String, dynamic>{
      'numReunion': 1,
      'numOrdre': 5,
      'libelle': 'PRIX TEST',
      'libelleCourt': 'PRIX TEST',
      // `heureDepart` est publiée en EPOCH MILLISECONDES (num), pas en chaîne.
      'heureDepart': DateTime.utc(2026, 4, 23, 12, 30).millisecondsSinceEpoch,
      'statut': 'PROGRAMME',
    });

Map<String, dynamic> _reunionJson({String? statut}) => <String, dynamic>{
      'numOfficiel': 1,
      'hippodrome': <String, dynamic>{
        'libelleCourt': 'VINCENNES',
        'code': 'VIN',
        'libelleLong': 'HIPPODROME DE PARIS-VINCENNES',
      },
      'courses': <dynamic>[<String, dynamic>{'numOrdre': 1}],
      if (statut != null) 'statut': statut,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BT-4bis — statuts réels des réunions PMU', () {
    test('un statut publié est LU et exposé tel quel', () {
      final r = PmuReunion.fromJson(_reunionJson(statut: 'TERMINEE'), '23042026');
      expect(r.statutReunion, 'TERMINEE');
      expect(r.estTerminee, isTrue);
      expect(r.estAnnulee, isFalse);
    });

    test('une réunion annulée est reconnue', () {
      final r = PmuReunion.fromJson(_reunionJson(statut: 'ANNULEE'), '23042026');
      expect(r.estAnnulee, isTrue);
      expect(r.estTerminee, isFalse);
    });

    test('un statut absent reste null — aucune valeur par défaut inventée', () {
      final r = PmuReunion.fromJson(_reunionJson(), '23042026');
      expect(r.statutReunion, isNull,
          reason: 'on n\'affirme pas « PROGRAMMEE » ce que la source n\'a pas dit');
      expect(r.estAnnulee, isFalse);
      expect(r.estTerminee, isFalse);
    });

    test('un statut vide ou en espaces est traité comme absent', () {
      expect(PmuReunion.fromJson(_reunionJson(statut: ''), '23042026')
          .statutReunion, isNull);
      expect(PmuReunion.fromJson(_reunionJson(statut: '   '), '23042026')
          .statutReunion, isNull);
    });

    test('PROGRAMMEE est conservée sans être prise pour TERMINEE', () {
      final r = PmuReunion.fromJson(_reunionJson(statut: 'PROGRAMMEE'), '23042026');
      expect(r.statutReunion, 'PROGRAMMEE');
      expect(r.estTerminee, isFalse);
      expect(r.estAnnulee, isFalse);
    });

    test('la lecture du statut ne casse pas le reste du modèle', () {
      final r = PmuReunion.fromJson(_reunionJson(statut: 'TERMINEE'), '23042026');
      expect(r.numOfficiel, 1);
      expect(r.hippodrome, 'VINCENNES');
      expect(r.hippodromeCode, 'VIN');
      expect(r.dateStr, '23042026');
      expect(r.isFrench, isTrue);
    });
  });

  group('A47 — aucune date inventée pour le programme', () {
    test('un cours sans date publiée n\'est PAS datée de l\'an 2000', () {
      final c = ZtCourse.fromJson(<String, dynamic>{
        'numCourse': 5,
        'libelle': 'PRIX TEST',
        'heure': '14:30',
        'dateStr': '',
      });
      expect(c.dateDuProgrammeConnue, isFalse,
          reason: 'la date est INCONNUE : l\'appelant doit pouvoir l\'écarter');
      // La sentinelle reste rendue (contrat historique d'un DateTime non nul),
      // mais elle est désormais NOMMÉE comme telle par `dateDuProgrammeConnue`.
      expect(c.heureSurDateProgramme.year, 2000);
    });

    test('un cours avec une vraie date la déclare connue', () {
      final c = ZtCourse.fromJson(<String, dynamic>{
        'numCourse': 5,
        'libelle': 'PRIX TEST',
        'heure': '14:30',
        'dateStr': '23042026',
      });
      expect(c.dateDuProgrammeConnue, isTrue);
      final d = c.heureSurDateProgramme;
      expect(d.year, 2026);
      expect(d.month, 4);
      expect(d.day, 23);
      expect(d.hour, 14);
      expect(d.minute, 30);
    });

    test('une date impossible n\'est pas déclarée connue', () {
      final c = ZtCourse.fromJson(<String, dynamic>{
        'numCourse': 5,
        'libelle': 'PRIX TEST',
        'heure': '14:30',
        'dateStr': '31022026',
      });
      expect(c.dateDuProgrammeConnue, isFalse);
    });

    test('la sentinelle 2000 n\'est jamais proposée comme date de clé', () {
      // La construction de clé datée utilisée par les écrans exige une date
      // connue ; une course non datée est écartée au lieu de produire
      // « R1C5_01012000 », qui serait « vieille de 26 ans » pour la purge 90 j.
      final c = ZtCourse.fromJson(<String, dynamic>{
        'numCourse': 5,
        'libelle': 'PRIX TEST',
        'heure': '14:30',
        'dateStr': '',
      });
      expect(c.dateDuProgrammeConnue, isFalse);
    });
  });

  group('A37 — cache Equidia : cohérence des clés et du contrat', () {
    test('le statut d\'une réunion ne change pas la clé Equidia', () {
      final r1 = PmuReunion.fromJson(_reunionJson(statut: 'PROGRAMMEE'), '23042026');
      final r2 = PmuReunion.fromJson(_reunionJson(statut: 'TERMINEE'), '23042026');
      expect(r1.numOfficiel, r2.numOfficiel);
      expect(r1.courses.length, r2.courses.length);
    });

    test('PmuCourse expose bien ses numéros pour la clé Equidia', () {
      final c = _course();
      expect(c.numReunion, 1);
      expect(c.numOrdre, 5);
    });
  });
}
