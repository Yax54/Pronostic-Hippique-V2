// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — A45 + A05/A29/A35 : TÉMOINS DE DATATION ET D'IDENTITÉ
//
//  Chaque test porte sur la RÈGLE, pas sur l'implémentation :
//    • une date inconnue ne permet JAMAIS d'attribuer une donnée à une course ;
//    • une date connue DIFFÉRENTE interdit le rapprochement ;
//    • `R1C1` ne peut jamais désigner `R1C10` (collision de préfixe) ;
//    • les deux formats réellement présents (`JJMMAAAA` et `AAAA-MM-JJ`) sont
//      lus, les dates invalides sont rejetées, les années bissextiles sont
//      correctement départagées.
// ═══════════════════════════════════════════════════════════════════════════
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/utils/date_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A45 — jjmmaaaaDepuisDateStr : formats acceptés', () {
    test('les deux formats réellement présents sont lus', () {
      // ISO — écrit par bet_bottom_sheet dans UserPrediction.dateStr
      expect(jjmmaaaaDepuisDateStr('2026-04-23'), '23042026');
      // JJMMAAAA — écrit par TrackedCourse.key et par d'anciens enregistrements
      expect(jjmmaaaaDepuisDateStr('23042026'), '23042026');
    });

    test('les espaces autour de la date ne la corrompent pas', () {
      expect(jjmmaaaaDepuisDateStr(' 2026-04-23 '), '23042026');
    });

    test('une date absente ou vide rend null — jamais une date inventée', () {
      expect(jjmmaaaaDepuisDateStr(null), isNull);
      expect(jjmmaaaaDepuisDateStr(''), isNull);
      expect(jjmmaaaaDepuisDateStr('   '), isNull);
    });

    test('les formats non reconnus rendent null', () {
      for (final s in <String>[
        '23/04/2026', // format français à séparateurs
        '2026_04_23',
        '2304202', // 7 chiffres
        '230420261', // 9 chiffres
        'abcdefgh',
        '2026-13-01',
        '2026-00-10',
      ]) {
        expect(jjmmaaaaDepuisDateStr(s), isNull, reason: 'entrée « $s »');
      }
    });

    test('les dates calendairement impossibles sont rejetées', () {
      expect(jjmmaaaaDepuisDateStr('31022026'), isNull); // 31 février
      expect(jjmmaaaaDepuisDateStr('32012026'), isNull); // 32 janvier
      expect(jjmmaaaaDepuisDateStr('00012026'), isNull); // jour 0
      expect(jjmmaaaaDepuisDateStr('2026-02-30'), isNull);
    });

    test('années bissextiles : 29/02 accepté en 2024, refusé en 2025', () {
      expect(jjmmaaaaDepuisDateStr('29022024'), '29022024');
      expect(jjmmaaaaDepuisDateStr('2024-02-29'), '29022024');
      expect(jjmmaaaaDepuisDateStr('29022025'), isNull); // non bissextile
      expect(jjmmaaaaDepuisDateStr('29022026'), isNull);
    });

    test('changement de jour : jour/mois inversés ne passent pas pour valides', () {
      // 04/23 n'existe pas comme jour/mois → le mois 23 est refusé
      expect(jjmmaaaaDepuisDateStr('2026-23-04'), isNull);
      // En revanche une date valide du 4 janvier reste le 4 janvier
      expect(jjmmaaaaDepuisDateStr('2026-01-04'), '04012026');
    });
  });

  group('A05/A29 — cleCourseDatee et IdentiteCourse', () {
    test('la clé datée est construite dans le format canonique', () {
      expect(cleCourseDatee(1, 5, '2026-04-23'), 'R1C5_23042026');
      expect(cleCourseDatee(1, 5, '23042026'), 'R1C5_23042026');
    });

    test('sans date, aucune clé n\'est fabriquée', () {
      expect(cleCourseDatee(1, 5, null), isNull);
      expect(cleCourseDatee(1, 5, ''), isNull);
      expect(cleCourseDatee(1, 5, 'pas une date'), isNull);
    });

    test('R1C1 n\'est jamais égal à R1C10 (collision de préfixe)', () {
      final a = identiteDepuisCourseKey('R1C1_23042026')!;
      final b = identiteDepuisCourseKey('R1C10_23042026')!;
      expect(identitesCompatibles(a, b), isFalse,
          reason: 'le numéro de course est comparé, pas un préfixe');
    });

    test('deux jours différents interdisent le rapprochement', () {
      final hier = identiteDepuisCourseKey('R1C5_22042026')!;
      final aujourdhui = identiteDepuisCourseKey('R1C5_23042026')!;
      expect(identitesCompatibles(hier, aujourdhui), isFalse,
          reason: 'A05 : la même clé R1C5 ne relie pas deux journées');
    });

    test('le même jour est reconnu, y compris à travers un suffixe', () {
      final base = identiteDepuisCourseKey('R1C5_23042026')!;
      final avecSuffixe =
          identiteDepuisCourseKey('R1C5_23042026_1745000000000')!;
      expect(identitesCompatibles(base, avecSuffixe), isTrue);
    });

    test('un jour inconnu ne fait écarter AUCUNE donnée légitime', () {
      final connue = identiteDepuisCourseKey('R1C5_23042026')!;
      final sansDate = IdentiteCourse(numReunion: 1, numCourse: 5, jour: null);
      // Comportement historique préservé : on ne peut pas PROUVER le conflit.
      expect(identitesCompatibles(sansDate, connue), isTrue);
      expect(identitesCompatibles(connue, sansDate), isTrue);
      // En revanche `memeQue` exige une preuve des deux côtés.
      expect(sansDate.memeQue(connue), isFalse);
    });

    test('un numéro de réunion différent reste écarté même sans date', () {
      const a = IdentiteCourse(numReunion: 1, numCourse: 5, jour: null);
      const b = IdentiteCourse(numReunion: 2, numCourse: 5, jour: null);
      expect(identitesCompatibles(a, b), isFalse);
    });

    test('les deux formats de clé (JJMMAAAA et ISO) donnent le même jour', () {
      final a = identiteDepuisCourseKey('R1C1_23042026')!;
      final b = identiteDepuisCourseKey('R1C1_2026-04-23')!;
      expect(a.jour, '23042026');
      expect(b.jour, '23042026');
      expect(identitesCompatibles(a, b), isTrue);
    });

    test('une clé sans numéros exploitables rend null (aucune invention)', () {
      expect(identiteDepuisCourseKey('KEY_PERSONNALISEE'), isNull);
      expect(identiteDepuisCourseKey('R1C1_31022026'), isNotNull,
          reason: 'la clé reste lisible — seul le jour devient inconnu');
      expect(identiteDepuisCourseKey('R1C1_31022026')!.jour, isNull);
      expect(identiteDepuisCourseKey('RXC1_23042026'), isNull);
    });

    test('une date invalide dans la clé laisse le jour inconnu, sans jeter', () {
      final id = identiteDepuisCourseKey('R3C7_32012026')!;
      expect(id.jour, isNull);
      expect(id.numReunion, 3);
      expect(id.numCourse, 7);
    });
  });

  group('A47 — la date inconnue ne produit pas de clé datée', () {
    test('aucun jour inventé pour une course sans date', () {
      // Un jour inconnu (jour null) ne peut pas produire de clé datée via
      // cleCourseDatee : c'est ce qui interdit de forger R1C5_01012000.
      expect(cleCourseDatee(1, 5, null), isNull);
    });
  });
}
