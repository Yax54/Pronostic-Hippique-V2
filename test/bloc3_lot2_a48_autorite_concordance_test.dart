// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — A48 : AUTORITÉ CENTRALISÉE DE CONCORDANCE
//  `verifierCleMemoireIa` — TÉMOINS UNITAIRE DE LA RÈGLE
//
//  Ce fichier porte sur la RÈGLE de l'autorité d'identité de la mémoire IA :
//  jour officiel du PROGRAMME + numéro de réunion + numéro de course.
//  `iaMemKey` n'est qu'une clé STOCKÉE : elle n'est exploitable que si elle
//  CONCORDE. Aucune assertion ici ne dépend d'un état global ni d'un réseau.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/utils/date_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A48 — clé historique CONCORDANTE (conservée telle quelle)', () {
    test('même jour + mêmes numéros ⇒ clé historique retenue à l\'identique', () {
      final CleMemoireIa d = verifierCleMemoireIa(
        iaMemKey: 'R1C1_27122026',
        numReunion: 1,
        numCourse: 1,
        jourProgramme: '27122026',
        ecriture: true,
      );
      expect(d.statut, StatutCleMemoireIa.historiqueConcordante);
      expect(d.cle, 'R1C1_27122026');
      expect(d.cleHistoriqueEcartee, isNull);
    });

    test('un suffixe légitime (_ia, horodatage) est PRÉSERVÉ, jamais réécrit',
        () {
      expect(
        verifierCleMemoireIa(
          iaMemKey: 'R1C1_27122026_ia',
          numReunion: 1,
          numCourse: 1,
          jourProgramme: '27122026',
          ecriture: true,
        ).cle,
        'R1C1_27122026_ia',
      );
      expect(
        verifierCleMemoireIa(
          iaMemKey: 'R1C1_27122026_1745000000000',
          numReunion: 1,
          numCourse: 1,
          jourProgramme: '27122026',
          ecriture: false,
        ).cle,
        'R1C1_27122026_1745000000000',
      );
    });

    test('le jour du programme peut être fourni en ISO', () {
      expect(
        verifierCleMemoireIa(
          iaMemKey: 'R1C1_27122026',
          numReunion: 1,
          numCourse: 1,
          jourProgramme: '2026-12-27',
          ecriture: true,
        ).statut,
        StatutCleMemoireIa.historiqueConcordante,
      );
    });
  });

  group('A48 — clé historique CONTRADICTOIRE (jamais une preuve d\'identité)',
      () {
    test('jour du DÉPART (J+1) au lieu du jour du programme ⇒ écartée', () {
      final CleMemoireIa d = verifierCleMemoireIa(
        iaMemKey: 'R1C1_28122026',
        numReunion: 1,
        numCourse: 1,
        jourProgramme: '27122026',
        ecriture: true,
      );
      expect(d.statut, StatutCleMemoireIa.historiqueContradictoire);
      expect(d.cle, 'R1C1_27122026',
          reason: 'la clé canonique est construite depuis la SEULE identité '
              'officielle');
      expect(d.cleHistoriqueEcartee, 'R1C1_28122026');
    });

    test('autre numéro de réunion ⇒ écartée', () {
      final CleMemoireIa d = verifierCleMemoireIa(
        iaMemKey: 'R2C1_27122026',
        numReunion: 1,
        numCourse: 1,
        jourProgramme: '27122026',
        ecriture: true,
      );
      expect(d.statut, StatutCleMemoireIa.historiqueContradictoire);
      expect(d.cle, 'R1C1_27122026');
    });

    test('autre numéro de course ⇒ écartée', () {
      final CleMemoireIa d = verifierCleMemoireIa(
        iaMemKey: 'R1C5_27122026',
        numReunion: 1,
        numCourse: 1,
        jourProgramme: '27122026',
        ecriture: true,
      );
      expect(d.statut, StatutCleMemoireIa.historiqueContradictoire);
      expect(d.cle, 'R1C1_27122026');
    });

    test('au numéro près : R1C1 ne désigne JAMAIS R1C10', () {
      final CleMemoireIa d = verifierCleMemoireIa(
        iaMemKey: 'R1C10_27122026',
        numReunion: 1,
        numCourse: 1,
        jourProgramme: '27122026',
        ecriture: true,
      );
      expect(d.statut, StatutCleMemoireIa.historiqueContradictoire);
      expect(d.cle, 'R1C1_27122026');
    });

    test('clé non parsable ⇒ écartée, jamais utilisée', () {
      for (final String cle in <String>[
        'KEY_PERSONNALISEE',
        'R1C1',
        'R1C1_31022026', // date inexistante
        'R1C1_',
      ]) {
        final CleMemoireIa d = verifierCleMemoireIa(
          iaMemKey: cle,
          numReunion: 1,
          numCourse: 1,
          jourProgramme: '27122026',
          ecriture: true,
        );
        expect(d.statut, StatutCleMemoireIa.historiqueContradictoire,
            reason: 'clé « $cle »');
        expect(d.cle, 'R1C1_27122026', reason: 'clé « $cle »');
      }
    });
  });

  group('A48 — clé ABSENTE, identité officielle DÉMONTRÉE', () {
    test('clé canonique rendue, exactement R{nR}C{nC}_JJMMAAAA', () {
      final CleMemoireIa d = verifierCleMemoireIa(
        iaMemKey: null,
        numReunion: 3,
        numCourse: 7,
        jourProgramme: '23042026',
        ecriture: true,
      );
      expect(d.statut, StatutCleMemoireIa.canonique);
      expect(d.cle, 'R3C7_23042026');
      expect(d.cleHistoriqueEcartee, isNull);
    });

    test('clé vide ou blanche traitée comme absente', () {
      for (final String? cle in <String?>[null, '', '   ']) {
        final CleMemoireIa d = verifierCleMemoireIa(
          iaMemKey: cle,
          numReunion: 1,
          numCourse: 2,
          jourProgramme: '01012027',
          ecriture: true,
        );
        expect(d.statut, StatutCleMemoireIa.canonique, reason: 'clé « $cle »');
        expect(d.cle, 'R1C2_01012027');
      }
    });
  });

  group('A48 — identité officielle INDÉTERMINÉE (état conservé)', () {
    test('jour du programme absent ⇒ AUCUNE clé, en écriture', () {
      final CleMemoireIa d = verifierCleMemoireIa(
        iaMemKey: 'R1C1_27122026',
        numReunion: 1,
        numCourse: 1,
        jourProgramme: null,
        ecriture: true,
      );
      expect(d.statut, StatutCleMemoireIa.indeterminee);
      expect(d.cle, isNull,
          reason: '★ aucune écriture erronée n\'est possible');
      expect(d.cleHistoriqueEcartee, 'R1C1_27122026');
    });

    test('jour du programme calendairement invalide ⇒ AUCUNE clé, en écriture',
        () {
      for (final String j in <String>['31022026', '32012026', '']) {
        final CleMemoireIa d = verifierCleMemoireIa(
          iaMemKey: null,
          numReunion: 1,
          numCourse: 1,
          jourProgramme: j,
          ecriture: true,
        );
        expect(d.cle, isNull, reason: 'jour « $j »');
        expect(d.statut, StatutCleMemoireIa.indeterminee);
      }
    });

    test('★ RECTIFIÉ A48-R — en LECTURE, le jour inconnu n\'autorise AUCUNE '
        'exception : la clé historique est ÉCARTÉE et aucune clé n\'est rendue',
        () {
      //  TÉMOIN PRÉCÉDEMMENT FAUX : il validait `jourNonDemonstreEnLecture`,
      //  exception métier introduite sans autorisation. Elle est SUPPRIMÉE.
      //  Règle unique, identique en lecture et en écriture : la concordance
      //  du JOUR doit être DÉMONTRÉE, sans quoi l'état reste indéterminé.
      final CleMemoireIa d = verifierCleMemoireIa(
        iaMemKey: 'R1C1_27122026',
        numReunion: 1,
        numCourse: 1,
        jourProgramme: null,
        ecriture: false,
      );
      expect(d.statut, StatutCleMemoireIa.indeterminee);
      expect(d.cle, isNull,
          reason: '★ identité non démontrée ⇒ aucune lecture, aucune '
              'supposition de jour');
      expect(d.cleHistoriqueEcartee, 'R1C1_27122026',
          reason: 'la clé historique est écartée SANS être supprimée');
    });

    test('en LECTURE, des numéros contradictoires restent refusés même sans '
        'jour de programme', () {
      final CleMemoireIa d = verifierCleMemoireIa(
        iaMemKey: 'R2C1_27122026',
        numReunion: 1,
        numCourse: 1,
        jourProgramme: null,
        ecriture: false,
      );
      expect(d.statut, StatutCleMemoireIa.indeterminee);
      expect(d.cle, isNull);
    });

    test('symétrie écriture/lecture : le jour inconnu ne rend JAMAIS une clé '
        'canonique', () {
      final CleMemoireIa d = verifierCleMemoireIa(
        iaMemKey: null,
        numReunion: 1,
        numCourse: 1,
        jourProgramme: null,
        ecriture: false,
      );
      expect(d.cle, isNull);
      expect(d.statut, StatutCleMemoireIa.indeterminee);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A48-R — RENFORCEMENT EXIGÉ PAR LE MANDAT « SUPPRESSION DE L'EXCEPTION
  //  NON AUTORISÉE » : les quatre cas nommés, et la symétrie stricte.
  // ═══════════════════════════════════════════════════════════════════════
  group('A48-R — les quatre cas du mandat', () {
    test('1. DEUX courses de MÊMES NUMÉROS sur DEUX JOURNÉES différentes ne se '
        'rapprochent JAMAIS', () {
      //  R1C1 du 26/12 et R1C1 du 27/12 : les numéros sont identiques, le jour
      //  diffère. Seule la clé du jour DÉMONTRÉ est utilisable.
      final CleMemoireIa jour26 = verifierCleMemoireIa(
        iaMemKey: 'R1C1_26122026',
        numReunion: 1,
        numCourse: 1,
        jourProgramme: '26122026',
        ecriture: false,
      );
      final CleMemoireIa jour27 = verifierCleMemoireIa(
        iaMemKey: 'R1C1_26122026',
        numReunion: 1,
        numCourse: 1,
        jourProgramme: '27122026',
        ecriture: false,
      );
      expect(jour26.cle, 'R1C1_26122026');
      expect(jour26.statut, StatutCleMemoireIa.historiqueConcordante);
      expect(jour27.cle, 'R1C1_27122026',
          reason: 'la clé du 26 ne peut pas servir au 27');
      expect(jour27.statut, StatutCleMemoireIa.historiqueContradictoire);
      expect(jour27.cleHistoriqueEcartee, 'R1C1_26122026');
      expect(jour26.cle == jour27.cle, isFalse,
          reason: 'deux courses de mêmes numéros, deux jours ⇒ deux clés');
    });

    test('2. DATE INCONNUE ⇒ état indéterminé, aucune clé, en lecture ET en '
        'écriture', () {
      for (final bool ecriture in <bool>[false, true]) {
        for (final String? jour in <String?>[null, '', '  ', 'inconnue']) {
          final CleMemoireIa d = verifierCleMemoireIa(
            iaMemKey: 'R1C1_27122026',
            numReunion: 1,
            numCourse: 1,
            jourProgramme: jour,
            ecriture: ecriture,
          );
          expect(d.statut, StatutCleMemoireIa.indeterminee,
              reason: 'ecriture=$ecriture jour=« $jour »');
          expect(d.cle, isNull,
              reason: 'ecriture=$ecriture jour=« $jour »');
          expect(d.cleHistoriqueEcartee, 'R1C1_27122026',
              reason: 'donnée historique conservée, jamais supprimée');
        }
      }
    });

    test('3. DATE CONTRADICTOIRE ⇒ clé historique écartée, clé canonique du '
        'jour démontré, en lecture ET en écriture', () {
      for (final bool ecriture in <bool>[false, true]) {
        final CleMemoireIa d = verifierCleMemoireIa(
          iaMemKey: 'R1C1_28122026', // jour du DÉPART (J+1), pas du programme
          numReunion: 1,
          numCourse: 1,
          jourProgramme: '27122026',
          ecriture: ecriture,
        );
        expect(d.statut, StatutCleMemoireIa.historiqueContradictoire,
            reason: 'ecriture=$ecriture');
        expect(d.cle, 'R1C1_27122026', reason: 'ecriture=$ecriture');
        expect(d.cleHistoriqueEcartee, 'R1C1_28122026');
      }
      //  Contradiction calendairement invalide côté clé : écartée aussi.
      final CleMemoireIa d2 = verifierCleMemoireIa(
        iaMemKey: 'R1C1_31022026',
        numReunion: 1,
        numCourse: 1,
        jourProgramme: '27122026',
        ecriture: false,
      );
      expect(d2.statut, StatutCleMemoireIa.historiqueContradictoire);
      expect(d2.cle, 'R1C1_27122026');
    });

    test('4. IDENTITÉ CONCORDANTE ⇒ clé historique retenue TELLE QUELLE, en '
        'lecture ET en écriture', () {
      for (final bool ecriture in <bool>[false, true]) {
        final CleMemoireIa d = verifierCleMemoireIa(
          iaMemKey: 'R1C1_27122026',
          numReunion: 1,
          numCourse: 1,
          jourProgramme: '27122026',
          ecriture: ecriture,
        );
        expect(d.statut, StatutCleMemoireIa.historiqueConcordante,
            reason: 'ecriture=$ecriture');
        expect(d.cle, 'R1C1_27122026', reason: 'ecriture=$ecriture');
        expect(d.cleHistoriqueEcartee, isNull);
      }
    });

    test('ANTI-RÉCIDIVE — aucune asymétrie lecture/écriture n\'est possible : '
        'les deux régimes rendent EXACTEMENT la même décision', () {
      const List<List<Object?>> cas = <List<Object?>>[
        <Object?>['R1C1_27122026', 1, 1, '27122026'],
        <Object?>['R1C1_28122026', 1, 1, '27122026'],
        <Object?>['R2C1_27122026', 1, 1, '27122026'],
        <Object?>['R1C10_27122026', 1, 1, '27122026'],
        <Object?>['R1C1_27122026', 1, 1, null],
        <Object?>['R1C1_27122026', 1, 1, '31022026'],
        <Object?>['R1C1_27122026_ia', 1, 1, '27122026'],
        <Object?>['KEY_PERSONNALISEE', 1, 1, '27122026'],
        <Object?>[null, 3, 7, '23042026'],
        <Object?>[null, 3, 7, null],
      ];
      for (final List<Object?> c in cas) {
        final CleMemoireIa lecture = verifierCleMemoireIa(
          iaMemKey: c[0] as String?,
          numReunion: c[1] as int,
          numCourse: c[2] as int,
          jourProgramme: c[3] as String?,
          ecriture: false,
        );
        final CleMemoireIa ecriture = verifierCleMemoireIa(
          iaMemKey: c[0] as String?,
          numReunion: c[1] as int,
          numCourse: c[2] as int,
          jourProgramme: c[3] as String?,
          ecriture: true,
        );
        expect(lecture.statut, ecriture.statut, reason: 'cas $c');
        expect(lecture.cle, ecriture.cle, reason: 'cas $c');
        expect(lecture.cleHistoriqueEcartee, ecriture.cleHistoriqueEcartee,
            reason: 'cas $c');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A48-R — RAPPROCHEMENT TICKET ↔ COURSE DU PROGRAMME CHARGÉ
  //  (`identiteCourseDemontree`) — LA SECONDE ÉCARTE DE L'AUDIT A48 :
  //  `_retrouverCourseZt()` et `_buildPronosticPMU()` ne comparaient que les
  //  NUMÉROS. Les trois critères sont désormais exigés, par la MÊME règle.
  // ═══════════════════════════════════════════════════════════════════════
  group('A48-R — rapprochement ticket ↔ course du programme (trois critères)',
      () {
    test('1. DEUX courses de MÊMES NUMÉROS sur DEUX JOURNÉES : seule celle du '
        'jour du programme est rapprochée', () {
      //  Le ticket est un R1C1 du 27/12. Le programme chargé contient un R1C1
      //  du 26/12 : les numéros concordent, le JOUR non ⇒ refus.
      expect(
        identiteCourseDemontree(
          numReunionTicket: 1,
          numCourseTicket: 1,
          jourProgrammeTicket: '27122026',
          codeReunionCourse: 'R1',
          numCourseCourse: 1,
          jourProgrammeCourse: '26122026',
        ),
        isFalse,
        reason: '★ deux courses de mêmes numéros, deux jours ⇒ JAMAIS '
            'rapprochées',
      );
      //  Même ticket, programme du BON jour ⇒ rapprochement.
      expect(
        identiteCourseDemontree(
          numReunionTicket: 1,
          numCourseTicket: 1,
          jourProgrammeTicket: '27122026',
          codeReunionCourse: 'R1',
          numCourseCourse: 1,
          jourProgrammeCourse: '27122026',
        ),
        isTrue,
      );
    });

    test('2. DATE INCONNUE (ticket ou course) ⇒ aucun rapprochement', () {
      for (final String? jourTicket in <String?>[null, '', '  ', 'inconnue']) {
        expect(
          identiteCourseDemontree(
            numReunionTicket: 1,
            numCourseTicket: 1,
            jourProgrammeTicket: jourTicket,
            codeReunionCourse: 'R1',
            numCourseCourse: 1,
            jourProgrammeCourse: '27122026',
          ),
          isFalse,
          reason: 'jour du ticket « $jourTicket »',
        );
      }
      for (final String? jourCourse in <String?>[null, '', '31022026']) {
        expect(
          identiteCourseDemontree(
            numReunionTicket: 1,
            numCourseTicket: 1,
            jourProgrammeTicket: '27122026',
            codeReunionCourse: 'R1',
            numCourseCourse: 1,
            jourProgrammeCourse: jourCourse,
          ),
          isFalse,
          reason: 'jour de la course « $jourCourse »',
        );
      }
    });

    test('3. DATE CONTRADICTOIRE (jour civil du DÉPART) ⇒ aucun rapprochement',
        () {
      expect(
        identiteCourseDemontree(
          numReunionTicket: 1,
          numCourseTicket: 1,
          jourProgrammeTicket: '27122026', // jour du programme
          codeReunionCourse: 'R1',
          numCourseCourse: 1,
          jourProgrammeCourse: '28122026', // jour civil du départ (J+1)
        ),
        isFalse,
      );
    });

    test('4. IDENTITÉ CONCORDANTE ⇒ rapprochement (et jour ISO accepté)', () {
      expect(
        identiteCourseDemontree(
          numReunionTicket: 1,
          numCourseTicket: 1,
          jourProgrammeTicket: '2026-12-27',
          codeReunionCourse: 'R1',
          numCourseCourse: 1,
          jourProgrammeCourse: '27122026',
        ),
        isTrue,
      );
    });

    test('les NUMÉROS restent exigés : autre course, autre réunion, R1 ≠ R10',
        () {
      expect(
        identiteCourseDemontree(
          numReunionTicket: 1,
          numCourseTicket: 1,
          jourProgrammeTicket: '27122026',
          codeReunionCourse: 'R1',
          numCourseCourse: 10,
          jourProgrammeCourse: '27122026',
        ),
        isFalse,
        reason: 'R1C1 ne désigne jamais R1C10',
      );
      expect(
        identiteCourseDemontree(
          numReunionTicket: 1,
          numCourseTicket: 1,
          jourProgrammeTicket: '27122026',
          codeReunionCourse: 'R2',
          numCourseCourse: 1,
          jourProgrammeCourse: '27122026',
        ),
        isFalse,
      );
      expect(
        identiteCourseDemontree(
          numReunionTicket: 1,
          numCourseTicket: 1,
          jourProgrammeTicket: '27122026',
          codeReunionCourse: 'R10',
          numCourseCourse: 1,
          jourProgrammeCourse: '27122026',
        ),
        isFalse,
        reason: 'R1 ≠ R10',
      );
    });
  });
}
