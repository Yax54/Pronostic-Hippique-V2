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

    test('en LECTURE, une clé historique dont les NUMÉROS concordent n\'est '
        'pas écartée au seul motif que le jour est inconnu (aucun jour inventé)',
        () {
      final CleMemoireIa d = verifierCleMemoireIa(
        iaMemKey: 'R1C1_27122026',
        numReunion: 1,
        numCourse: 1,
        jourProgramme: null,
        ecriture: false,
      );
      expect(d.statut, StatutCleMemoireIa.historiqueConcordante);
      expect(d.cle, 'R1C1_27122026');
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
}
