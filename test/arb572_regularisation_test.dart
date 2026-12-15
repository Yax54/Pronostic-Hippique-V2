// ═══════════════════════════════════════════════════════════════════════════
//  ARB-57.2 — TÉMOINS DE LA RÉGULARISATION MANUELLE, JOURNALISÉE, RÉVERSIBLE
//
//  Ce que ces témoins prouvent :
//    ① aucune écriture sans PREUVE officielle complète ;
//    ② aucune écriture sans IDENTIFICATION du ticket ;
//    ③ aucune écriture sans CONFIRMATION explicite ;
//    ④ l'ancien ET le nouveau verdict/gain sont présentés avant d'écrire ;
//    ⑤ le journal conserve l'entrée, et une annulation RESTAURE l'état d'avant ;
//    ⑥ une régularisation sans changement n'écrit RIEN ;
//    ⑦ ce module ne parcourt AUCUN ticket : il n'y a pas de boucle globale.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/regularisation_ticket.dart';

const PreuveOfficielleRegularisation _preuveValide =
    PreuveOfficielleRegularisation(
  nature: 'rapportOfficiel',
  reference: 'R1C1_17112026/E_SIMPLE_PLACE',
  description: 'Rapport officiel corrigé : 3 places payées (8 inscrits).',
);

const EtatFinancierTicket _avant = EtatFinancierTicket(
  montantOfficielPmu: 12.0,
  remboursementPmu: null,
  decisionGainPmu: null,
  montantGainManuelAvantDecision: null,
);

const EtatFinancierTicket _apres = EtatFinancierTicket(
  montantOfficielPmu: 21.0,
  remboursementPmu: null,
  decisionGainPmu: null,
  montantGainManuelAvantDecision: null,
);

PropositionRegularisation _proposition({
  String id = 'TICKET-001',
  EtatFinancierTicket ancien = _avant,
  EtatFinancierTicket nouveau = _apres,
  PreuveOfficielleRegularisation preuve = _preuveValide,
}) =>
    PropositionRegularisation(
      idTicket: id,
      ancien: ancien,
      nouveau: nouveau,
      preuve: preuve,
    );

final DateTime _t0 = DateTime.utc(2026, 12, 15, 10, 30);

void main() {
  group('ARB-57.2 — aucune écriture sans les trois conditions', () {
    test('① sans preuve complète : refus, journal VIDE', () {
      final j = JournalRegularisations();
      final issue = appliquerRegularisation(
        proposition: _proposition(
          preuve: const PreuveOfficielleRegularisation(
            nature: 'rapportOfficiel',
            reference: '   ',
            description: 'x',
          ),
        ),
        confirmePar: 'utilisateur',
        journal: j,
        horodatage: _t0,
      );
      expect(issue, IssueRegularisation.refuseePreuveIncomplete);
      expect(j.entrees, isEmpty, reason: 'un refus ne journalise rien');
    });

    test('② sans identification du ticket : refus, journal VIDE', () {
      final j = JournalRegularisations();
      final issue = appliquerRegularisation(
        proposition: _proposition(id: '  '),
        confirmePar: 'utilisateur',
        journal: j,
        horodatage: _t0,
      );
      expect(issue, IssueRegularisation.refuseeTicketNonIdentifie);
      expect(j.entrees, isEmpty);
    });

    test('③ sans confirmation explicite : refus, journal VIDE', () {
      final j = JournalRegularisations();
      for (final confirme in <String?>[null, '', '   ']) {
        final issue = appliquerRegularisation(
          proposition: _proposition(),
          confirmePar: confirme,
          journal: j,
          horodatage: _t0,
        );
        expect(issue, IssueRegularisation.refuseeSansConfirmation);
      }
      expect(j.entrees, isEmpty,
          reason: 'aucune écriture sans confirmation nommée');
    });

    test('⑥ un état identique n\'écrit RIEN, même tout confirmé', () {
      final j = JournalRegularisations();
      final issue = appliquerRegularisation(
        proposition: _proposition(nouveau: _avant),
        confirmePar: 'utilisateur',
        journal: j,
        horodatage: _t0,
      );
      expect(issue, IssueRegularisation.sansChangement);
      expect(j.entrees, isEmpty);
    });
  });

  group('ARB-57.2 — la proposition présente l\'ancien ET le nouveau', () {
    test('④ le texte nomme les deux gains et sépare remboursement', () {
      const avecRemb = EtatFinancierTicket(
        montantOfficielPmu: 75.0,
        remboursementPmu: 10.0,
        decisionGainPmu: null,
        montantGainManuelAvantDecision: null,
      );
      final p = _proposition(nouveau: avecRemb);
      final t = p.texteConfirmation;
      expect(t, contains('12.00'), reason: 'l\'ANCIEN gain doit être montré');
      expect(t, contains('75.00'), reason: 'le NOUVEAU gain doit être montré');
      expect(t, contains('remboursement'), reason:
          'le remboursement est présenté SÉPARÉMENT du gain gagné');
      // Il est bien distinct du gain : son montant apparaît, il n'est pas
      // additionné au gain (75 + 10 = 85 ne doit apparaître nulle part).
      expect(t.contains('85.00'), isFalse,
          reason: 'additionner ferait payer un impôt sur une mise rendue');
      expect(p.applicable, isTrue);
    });

    test('un état ABSENT n\'est jamais présenté comme 0 €', () {
      const absent = EtatFinancierTicket(
        montantOfficielPmu: null,
        remboursementPmu: null,
        decisionGainPmu: null,
        montantGainManuelAvantDecision: null,
      );
      final t = _proposition(nouveau: absent).texteConfirmation;
      expect(t, contains('absent'));
      expect(t.contains('0.00 €'), isFalse,
          reason: '« absent » et « 0 € » sont deux informations différentes');
    });
  });

  group('ARB-57.2 — journalisation et réversibilité', () {
    test('⑤ l\'application journalise, et l\'annulation RESTAURE l\'avant',
        () {
      final j = JournalRegularisations();
      final issue = appliquerRegularisation(
        proposition: _proposition(),
        confirmePar: 'utilisateur',
        journal: j,
        horodatage: _t0,
      );
      expect(issue, IssueRegularisation.appliquee);
      expect(j.entrees, hasLength(1));

      final e = j.dernierePour('TICKET-001')!;
      expect(e.avant.montantOfficielPmu, 12.0);
      expect(e.apres.montantOfficielPmu, 21.0);
      expect(e.preuve.reference, _preuveValide.reference);
      expect(e.confirmePar, 'utilisateur');
      expect(e.annulee, isFalse);

      // RÉVERSIBILITÉ : l'état d'avant est intégralement restitué.
      final restaure = etatARestaurer(journal: j, idTicket: 'TICKET-001')!;
      expect(restaure.montantOfficielPmu, 12.0);
      expect(restaure.estIdentiqueA(_avant), isTrue,
          reason: 'la restauration doit rendre l\'état EXACT d\'avant');

      // L'annulation n'EFFACE pas l'entrée : elle la marque.
      expect(j.marquerAnnulee('TICKET-001'), isTrue);
      expect(j.entrees, hasLength(1),
          reason: 'l\'historique ne doit jamais être effacé');
      expect(j.entrees.single.annulee, isTrue);
      // Une seconde annulation est impossible : il n'y a plus rien à annuler.
      expect(j.marquerAnnulee('TICKET-001'), isFalse);
    });

    test('un ticket sans journal n\'a AUCUN état à restaurer', () {
      final j = JournalRegularisations();
      expect(etatARestaurer(journal: j, idTicket: 'INCONNU'), isNull,
          reason: 'rien n\'est reconstruit à partir de rien');
    });

    test('le journal isole les tickets : régulariser l\'un n\'affecte pas '
        'l\'autre', () {
      final j = JournalRegularisations();
      appliquerRegularisation(
        proposition: _proposition(id: 'A'),
        confirmePar: 'u',
        journal: j,
        horodatage: _t0,
      );
      appliquerRegularisation(
        proposition: _proposition(
            id: 'B', nouveau: const EtatFinancierTicket(
          montantOfficielPmu: 5.0,
          remboursementPmu: null,
          decisionGainPmu: null,
          montantGainManuelAvantDecision: null,
        )),
        confirmePar: 'u',
        journal: j,
        horodatage: _t0,
      );
      expect(j.dernierePour('A')!.apres.montantOfficielPmu, 21.0);
      expect(j.dernierePour('B')!.apres.montantOfficielPmu, 5.0);
      expect(j.entrees, hasLength(2),
          reason: 'chaque ticket a SA propre entrée');
    });
  });
}
