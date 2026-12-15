// ═══════════════════════════════════════════════════════════════════════════
//  ARB-57.2 — TESTS DU RACCORDEMENT EFFECTIF DE LA RÉGULARISATION MANUELLE
//
//  ───────────────────────────────────────────────────────────────────────────
//  CE QUE CES TÉMOINS PROUVENT, ET RIEN DE PLUS
//  ───────────────────────────────────────────────────────────────────────────
//  Ils n'examinent PAS le moteur B-3 (déjà couvert ailleurs) ni la
//  correspondance pari/rapport. Ils prouvent le CANAL :
//    ① refus sans preuve / sans confirmation / hors préparation ;
//    ② préparation devenue périmée ;
//    ③ transaction en TROIS temps (intention → ticket → finalisation) ;
//    ④ persistance et RESTAURATION du journal ;
//    ⑤ ANNULATION, y compris son refus quand une modification légitime est
//      intervenue ;
//    ⑥ INTERRUPTION : jamais d'opération annoncée réussie sans preuve ;
//    ⑦ lecture défaillante : jamais remplacée par un journal vide.
//
//  ───────────────────────────────────────────────────────────────────────────
//  ILS SONT SANS FLUTTER, ET C'EST VOULU
//  ───────────────────────────────────────────────────────────────────────────
//  Le dépôt de journal est INJECTÉ. On peut donc simuler une panne d'écriture,
//  une coupure entre deux étapes, et vérifier EXACTEMENT l'état du disque — ce
//  qu'un test branché sur `SharedPreferences` réel ne ferait pas de façon
//  déterministe.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/services/depot_journal_regularisations.dart';
import 'package:pronostic_hippique/services/regularisation_ticket.dart';
import 'package:pronostic_hippique/services/service_regularisation_ticket.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  DOUBLE DE TEST — dépôt en mémoire, avec pannes SIMULÉES
// ═══════════════════════════════════════════════════════════════════════════

/// Dépôt en mémoire qui obéit au contrat de [DepotJournalRegularisations]
/// (écriture + RELECTURE de preuve) et permet de simuler une panne.
class _DepotFaux implements DepotJournalRegularisations {

  /// Contenu réellement « sur le disque ».
  List<Map<String, dynamic>> disque = <Map<String, dynamic>>[];

  /// Nombre d'écritures ACCEPTÉES avant que le support ne refuse.
  /// `-1` = jamais de panne.
  int ecrituresRestantes = -1;

  /// Si vrai, la LECTURE échoue (stockage illisible).
  bool lectureEchoue = false;

  int nbEcritures = 0;
  int nbLectures = 0;

  @override
  Future<LectureJournalRegularisations> lire() async {
    nbLectures++;
    final j = JournalRegularisations();
    if (lectureEchoue) {
      return LectureJournalRegularisations(
        journal: JournalRegularisations(),
        entreesIgnorees: 0,
        lectureEchouee: true,
      );
    }
    // ⚠️ On RESTAURE depuis une COPIE : un test ne doit pas pouvoir modifier
    //    le « disque » en modifiant le journal rendu.
    final copie = <dynamic>[
      for (final e in disque) Map<String, dynamic>.from(e),
    ];
    final ignorees = j.restaurer(copie);
    return LectureJournalRegularisations(
      journal: j,
      entreesIgnorees: ignorees,
      lectureEchouee: false,
    );
  }

  @override
  Future<bool> persister(JournalRegularisations journal) async {
    nbEcritures++;
    if (ecrituresRestantes == 0) {
      // Panne : le support refuse. Le disque NE CHANGE PAS.
      return false;
    }
    if (ecrituresRestantes > 0) ecrituresRestantes--;

    disque = <Map<String, dynamic>>[
      for (final e in journal.entrees) e.toJson(),
    ];
    // Preuve par relecture : le contenu écrit doit être relu à l'identique.
    final relu = await lire();
    if (relu.lectureEchouee) return false;
    return relu.nbEntrees == journal.entrees.length;
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  OUTILS
// ═══════════════════════════════════════════════════════════════════════════

PreuveOfficielleRegularisation _preuve({String reference = 'R1C1'}) =>
    PreuveOfficielleRegularisation(
      nature: 'rapportOfficiel',
      reference: reference,
      description: 'Rapport officiel publié après correction du PMU.',
    );

EtatFinancierTicket _etat({
  double? gain,
  double? remb,
  bool avecDecision = false,
}) =>
    EtatFinancierTicket(
      montantOfficielPmu: gain,
      remboursementPmu: remb,
      decisionGainPmu: null,
      montantGainManuelAvantDecision: avecDecision ? 10.0 : null,
    );

/// Construit une préparation SANS passer par le réseau : on injecte
/// directement la proposition, comme le ferait `preparer` après avoir obtenu
/// un verdict. Cela isole le CANAL de la chaîne de récupération officielle.
ResultatRegularisationRaccordee _preparation({
  required String id,
  required EtatFinancierTicket ancien,
  required EtatFinancierTicket nouveau,
  PreuveOfficielleRegularisation? preuve,
}) {
  final p = PropositionRegularisation(
    idTicket: id,
    ancien: ancien,
    nouveau: nouveau,
    preuve: preuve ?? _preuve(),
  );
  return ResultatRegularisationRaccordee(
    issue: IssueRegularisationRaccordee.preteAConfirmer,
    explication: p.texteConfirmation,
    ancien: ancien,
    nouveau: nouveau,
    proposition: p,
  );
}

/// Accès en mémoire : la « prédiction » évolue avec les écritures.
class _Monde {
  _Monde({required EtatFinancierTicket etatInitial}) : etat = etatInitial;

  EtatFinancierTicket etat;
  int nbEcritures = 0;
  bool refuserEcriture = false;

  List<UserPrediction> predictions() => <UserPrediction>[
        UserPrediction(
          id: 'T1',
          dateStr: '15122026',
          numReunion: 1,
          numCourse: 1,
          nomCourse: 'Prix de test',
          hippodrome: 'Caen',
          numeroCheval: 3,
          nomCheval: 'Cheval',
          cote: 4.5,
          typePari: 'Simple Gagnant',
          createdAt: DateTime(2026, 12, 15),
          scoreIA: 70,
          montantMise: 10,
          montantOfficielPmu: etat.montantOfficielPmu,
          remboursementPmu: etat.remboursementPmu,
          decisionGainPmu: etat.decisionGainPmu,
          montantGainManuelAvantDecision:
              etat.montantGainManuelAvantDecision,
          montantGainManuel: 10.0,
        ),
      ];

  Future<bool> ecrire(String id, EtatFinancierTicket nouveau) async {
    nbEcritures++;
    if (refuserEcriture) return false;
    etat = nouveau;
    return true;
  }
}

void main() {
  group('ARB-57.2 — RACCORDEMENT : refus et garde-fous', () {
    test('① aucune écriture sans preuve officielle complète', () async {
      final monde = _Monde(etatInitial: _etat(gain: 0.0));
      final depot = _DepotFaux();
      final service = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service.restaurerAuDemarrage();

      final prep = _preparation(
        id: 'T1',
        ancien: _etat(gain: 0.0),
        nouveau: _etat(gain: 25.0),
        preuve: const PreuveOfficielleRegularisation(
          nature: '',
          reference: '',
          description: '',
        ),
      );

      final r = await service.appliquer(preparation: prep, confirmePar: 'moi');
      expect(r.issue, IssueRegularisationRaccordee.refuseePreuveIncomplete);
      expect(monde.nbEcritures, 0, reason: 'aucune écriture de ticket');
      expect(depot.nbEcritures, 0, reason: 'aucune intention persistée');
    });

    test('② aucune écriture sans confirmation nommée', () async {
      final monde = _Monde(etatInitial: _etat(gain: 0.0));
      final depot = _DepotFaux();
      final service = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service.restaurerAuDemarrage();

      final prep =
          _preparation(id: 'T1', ancien: _etat(gain: 0.0), nouveau: _etat(gain: 25.0));
      final r = await service.appliquer(preparation: prep, confirmePar: '   ');
      expect(r.issue, IssueRegularisationRaccordee.refuseeSansConfirmation);
      expect(monde.nbEcritures, 0);
      expect(depot.nbEcritures, 0, reason: 'aucune intention persistée');
    });

    test('③ une préparation périmée ne produit AUCUNE écriture', () async {
      final monde = _Monde(etatInitial: _etat(gain: 0.0));
      final depot = _DepotFaux();
      final service = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service.restaurerAuDemarrage();

      final prep =
          _preparation(id: 'T1', ancien: _etat(gain: 0.0), nouveau: _etat(gain: 25.0));
      // Le ticket change APRÈS la préparation.
      monde.etat = _etat(gain: 12.0, remb: 3.0);

      final r = await service.appliquer(preparation: prep, confirmePar: 'moi');
      expect(r.issue, IssueRegularisationRaccordee.preparationPerimee);
      expect(monde.nbEcritures, 0, reason: 'aucune écriture sur un instantané '
          'périmé');
      expect(monde.etat.montantOfficielPmu, 12.0, reason: 'état intact');
      expect(depot.nbEcritures, 0);
    });

    test('④ l\'opération est REFUSÉE si le journal n\'est pas utilisable',
        () async {
      final monde = _Monde(etatInitial: _etat(gain: 0.0));
      final depot = _DepotFaux()..lectureEchoue = true;
      final service = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      final restaure = await service.restaurerAuDemarrage();

      expect(restaure, isFalse);
      expect(service.derniereRestaurationEchouee, isTrue,
          reason: '« lecture échouée » est distinct de « journal vide »');
      expect(service.journalUtilisable, isFalse);

      final prep =
          _preparation(id: 'T1', ancien: _etat(gain: 0.0), nouveau: _etat(gain: 25.0));
      final r = await service.appliquer(preparation: prep, confirmePar: 'moi');
      expect(r.issue, IssueRegularisationRaccordee.echecIntentionNonPersistee);
      expect(monde.nbEcritures, 0,
          reason: 'écrire par-dessus un journal illisible détruirait '
              'l\'historique et la réversibilité');
      expect(depot.disque, isEmpty,
          reason: 'le journal illisible N\'EST PAS remplacé par un journal vide');
    });
  });

  group('ARB-57.2 — RACCORDEMENT : transaction en trois temps', () {
    test('⑤ régularisation effective : intention, ticket, finalisation',
        () async {
      final monde = _Monde(etatInitial: _etat(gain: 0.0));
      final depot = _DepotFaux();
      final service = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service.restaurerAuDemarrage();

      final prep = _preparation(
        id: 'T1',
        ancien: _etat(gain: 0.0),
        nouveau: _etat(gain: 25.0, remb: 10.0),
      );
      final r = await service.appliquer(preparation: prep, confirmePar: 'moi');

      expect(r.issue, IssueRegularisationRaccordee.appliqueeEtPersistee);
      expect(monde.etat.montantOfficielPmu, 25.0);
      expect(monde.etat.remboursementPmu, 10.0,
          reason: 'le remboursement a son champ propre, jamais additionné');
      expect(monde.nbEcritures, 1);

      // Le journal porte UNE entrée terminale, et elle est SUR LE DISQUE.
      expect(service.journal.entrees.length, 1);
      final e = service.journal.entrees.single;
      expect(e.statut, StatutOperationJournal.appliquee);
      expect(e.annulee, isFalse);
      expect(e.idOperation, isNotEmpty);
      expect(depot.disque.length, 1, reason: 'journal persisté');
      expect(depot.disque.single['statut'], 'appliquee');
    });

    test('⑥ la décision de l\'utilisateur et sa trace ne sont PAS touchées',
        () async {
      final monde = _Monde(etatInitial: _etat(gain: 0.0, avecDecision: true));
      final depot = _DepotFaux();
      final service = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service.restaurerAuDemarrage();

      final prep =
          _preparation(id: 'T1', ancien: _etat(gain: 0.0, avecDecision: true), nouveau: _etat(gain: 25.0, avecDecision: true));
      await service.appliquer(preparation: prep, confirmePar: 'moi');

      expect(monde.etat.decisionGainPmu, isNull,
          reason: 'une régularisation de gain ne prend AUCUNE décision');
      expect(monde.etat.montantGainManuelAvantDecision, 10.0,
          reason: 'la trace de la saisie manuelle est préservée');
    });

    test('⑦ journal persisté puis RESTAURÉ par un nouveau service', () async {
      final monde = _Monde(etatInitial: _etat(gain: 0.0));
      final depot = _DepotFaux();
      final service1 = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service1.restaurerAuDemarrage();
      final prep =
          _preparation(id: 'T1', ancien: _etat(gain: 0.0), nouveau: _etat(gain: 25.0));
      await service1.appliquer(preparation: prep, confirmePar: 'moi');

      // « Redémarrage » : nouveau service sur le MÊME dépôt (même disque).
      final service2 = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      final ok = await service2.restaurerAuDemarrage();

      expect(ok, isTrue);
      expect(service2.journal.entrees.length, 1, reason: 'journal restauré');
      expect(service2.dernierePour('T1')?.statut,
          StatutOperationJournal.appliquee);
      expect(service2.dernierBilan.finalisees, 0,
          reason: 'une opération TERMINÉE n\'est jamais réappliquée');
    });
  });

  group('ARB-57.2 — RACCORDEMENT : interruption et annulation', () {
    test('⑧ échec d\'écriture du ticket : rien n\'est annoncé, l\'intention '
        'reste traçable et sera close sans écriture', () async {
      final monde = _Monde(etatInitial: _etat(gain: 0.0))
        ..refuserEcriture = true;
      final depot = _DepotFaux();
      final service = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service.restaurerAuDemarrage();
      final prep =
          _preparation(id: 'T1', ancien: _etat(gain: 0.0), nouveau: _etat(gain: 25.0));
      final r = await service.appliquer(preparation: prep, confirmePar: 'moi');

      expect(r.issue, IssueRegularisationRaccordee.echecEcritureTicket);
      expect(monde.etat.montantOfficielPmu, 0.0, reason: 'ticket intact');
      // L'intention est SUR LE DISQUE, au statut non terminal.
      expect(depot.disque.single['statut'], 'intentionEnregistree');

      // Redémarrage : le ticket porte encore `avant` → l'entrée est CLOSE.
      monde.refuserEcriture = false;
      final service2 = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service2.restaurerAuDemarrage();
      expect(service2.dernierBilan.closesSansEcriture, 1);
      expect(service2.dernierBilan.finalisees, 0);
      expect(service2.dernierBilan.ambigues, 0);
    });

    test('⑨ INTERRUPTION après l\'écriture du ticket : réparée par CONSTAT, '
        'sans réécriture', () async {
      final monde = _Monde(etatInitial: _etat(gain: 0.0));
      // Le support accepte l'intention, puis refuse la finalisation.
      final depot = _DepotFaux()..ecrituresRestantes = 1;
      final service = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service.restaurerAuDemarrage();
      final prep =
          _preparation(id: 'T1', ancien: _etat(gain: 0.0), nouveau: _etat(gain: 25.0));
      final r = await service.appliquer(preparation: prep, confirmePar: 'moi');

      // Le ticket EST écrit, mais l'opération n'est PAS annoncée appliquée.
      expect(r.issue,
          IssueRegularisationRaccordee.interrompueJournalNonFinalise);
      expect(monde.etat.montantOfficielPmu, 25.0, reason: 'ticket écrit');
      expect(depot.disque.single['statut'], 'intentionEnregistree',
          reason: 'trace conservée : ni perdue, ni prétendue appliquée');

      // Redémarrage : le ticket porte EXACTEMENT `apres` → finalisée.
      depot.ecrituresRestantes = -1;
      final ecrituresAvant = monde.nbEcritures;
      final service2 = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service2.restaurerAuDemarrage();

      expect(service2.dernierBilan.finalisees, 1,
          reason: 'l\'opération interrompue est RÉPARÉE');
      expect(monde.nbEcritures, ecrituresAvant,
          reason: 'la réparation CONSTATE, elle ne réécrit pas le ticket');
      expect(service2.journal.dernierePour('T1')?.statut,
          StatutOperationJournal.appliquee);
      expect(depot.disque.single['statut'], 'appliquee');
    });

    test('⑩ modification légitime ultérieure : l\'opération interrompue est '
        'AMBIGUË et n\'est pas réécrite', () async {
      final monde = _Monde(etatInitial: _etat(gain: 0.0));
      final depot = _DepotFaux()..ecrituresRestantes = 1;
      final service = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service.restaurerAuDemarrage();
      final prep =
          _preparation(id: 'T1', ancien: _etat(gain: 0.0), nouveau: _etat(gain: 25.0));
      await service.appliquer(preparation: prep, confirmePar: 'moi');

      // Une AUTRE modification intervient ensuite : ni `avant`, ni `apres`.
      monde.etat = _etat(gain: 40.0);

      depot.ecrituresRestantes = -1;
      final service2 = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service2.restaurerAuDemarrage();

      expect(service2.dernierBilan.ambigues, 1);
      expect(service2.dernierBilan.finalisees, 0);
      expect(monde.etat.montantOfficielPmu, 40.0,
          reason: 'la modification légitime n\'est PAS écrasée');
    });

    test('⑪ annulation : restaure l\'état antérieur et laisse une trace',
        () async {
      final monde = _Monde(etatInitial: _etat(gain: 0.0, remb: null));
      final depot = _DepotFaux();
      final service = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service.restaurerAuDemarrage();
      final prep = _preparation(
        id: 'T1',
        ancien: _etat(gain: 0.0, remb: null),
        nouveau: _etat(gain: 25.0, remb: 10.0),
      );
      await service.appliquer(preparation: prep, confirmePar: 'moi');
      expect(monde.etat.remboursementPmu, 10.0);

      final ann = await service.annuler(idTicket: 'T1', confirmePar: 'moi');

      expect(ann.issue, IssueRegularisationRaccordee.annulationAppliquee);
      expect(monde.etat.montantOfficielPmu, 0.0, reason: 'gain restauré');
      expect(monde.etat.remboursementPmu, isNull,
          reason: 'null restauré, JAMAIS converti en 0 €');
      // L'historique n'est jamais effacé : l'entrée d'origine reste, annulée.
      expect(service.journal.entrees.length, 2);
      expect(service.journal.entrees.first.annulee, isTrue);
      expect(service.journal.entrees.last.statut,
          StatutOperationJournal.annulationAppliquee);
      expect(depot.disque.length, 2, reason: 'annulation persistée');
    });

    test('⑫ annulation REFUSÉE si les montants ont été modifiés depuis',
        () async {
      final monde = _Monde(etatInitial: _etat(gain: 0.0));
      final depot = _DepotFaux();
      final service = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service.restaurerAuDemarrage();
      final prep =
          _preparation(id: 'T1', ancien: _etat(gain: 0.0), nouveau: _etat(gain: 25.0));
      await service.appliquer(preparation: prep, confirmePar: 'moi');

      // Une modification LÉGITIME intervient : un nouveau verdict officiel.
      monde.etat = _etat(gain: 60.0);

      final ann = await service.annuler(idTicket: 'T1', confirmePar: 'moi');

      expect(ann.issue,
          IssueRegularisationRaccordee.annulationRefuseeMontantsModifies);
      expect(monde.etat.montantOfficielPmu, 60.0,
          reason: 'la modification légitime n\'est PAS écrasée');
      expect(service.journal.entrees.first.annulee, isFalse,
          reason: 'aucune annulation n\'est journalisée');
    });

    test('⑬ une décision Accepter/Refuser postérieure n\'empêche PAS '
        'l\'annulation (elle ne touche pas les montants)', () async {
      final monde = _Monde(etatInitial: _etat(gain: 0.0));
      final depot = _DepotFaux();
      final service = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service.restaurerAuDemarrage();
      final prep =
          _preparation(id: 'T1', ancien: _etat(gain: 0.0), nouveau: _etat(gain: 25.0));
      await service.appliquer(preparation: prep, confirmePar: 'moi');

      // La décision change, les montants NON.
      monde.etat = EtatFinancierTicket(
        montantOfficielPmu: 25.0,
        remboursementPmu: null,
        decisionGainPmu: null,
        montantGainManuelAvantDecision: 10.0,
      );

      final ann = await service.annuler(idTicket: 'T1', confirmePar: 'moi');
      expect(ann.issue, IssueRegularisationRaccordee.annulationAppliquee,
          reason: 'l\'annulation n\'écrit que deux champs : seule leur '
              'modification doit la bloquer');
    });

    test('⑭ aucune annulation proposée quand il n\'y a rien à annuler',
        () async {
      final monde = _Monde(etatInitial: _etat(gain: 5.0));
      final depot = _DepotFaux();
      final service = ServiceRegularisationTicket(
        acces: AccesRegularisation(
          predictions: monde.predictions,
          ecrire: monde.ecrire,
        ),
        depot: depot,
      );
      await service.restaurerAuDemarrage();

      expect(service.derniereAnnulablePour('T1'), isNull);
      expect(service.etatFinancierARestaurerPour('T1'), isNull);
      final ann = await service.annuler(idTicket: 'T1', confirmePar: 'moi');
      expect(ann.issue,
          IssueRegularisationRaccordee.annulationRefuseeEntreeIntrouvable);
      expect(monde.etat.montantOfficielPmu, 5.0);
    });
  });
}
