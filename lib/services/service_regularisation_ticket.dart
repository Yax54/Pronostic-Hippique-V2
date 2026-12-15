// ═══════════════════════════════════════════════════════════════════════════
//  ARB-57.2 — RÉGULARISATION MANUELLE : SERVICE TRANSACTIONNEL
//
//  ───────────────────────────────────────────────────────────────────────────
//  ÉTAT MESURÉ DU RACCORDEMENT (avant ce fichier)
//  ───────────────────────────────────────────────────────────────────────────
//  `regularisation_ticket.dart` existait, testé, mais n'avait AUCUN
//  consommateur de production (mesure : `grep -rn "regularisation_ticket"
//  lib/` filtré du module rendait une sortie VIDE). Cinq choses manquaient :
//    ① l'accès au RÉSULTAT OFFICIEL ;
//    ② le CALCUL du verdict par le moteur B-3 ;
//    ③ la CONFIRMATION explicite portée jusqu'à l'écriture ;
//    ④ la PERSISTANCE du journal ;
//    ⑤ la RESTAURATION après redémarrage.
//  Ce fichier est ces cinq choses, ET la transaction qui les rend sûres.
//
//  ───────────────────────────────────────────────────────────────────────────
//  LA TRANSACTION — POURQUOI TROIS ÉCRITURES ET NON DEUX
//  ───────────────────────────────────────────────────────────────────────────
//  Le §2 exige qu'une interruption entre « ticket modifié » et « journal
//  persisté » ne laisse pas une régularisation APPLIQUÉE SANS TRACE. Deux
//  écritures ne peuvent pas garantir cela : entre les deux, il existe un
//  instant où le ticket est modifié et le journal ne le sait pas.
//
//  La séquence est donc, et l'ordre est le contrat :
//
//    ① INTENTION  → journal { statut: intentionEnregistree } PERSISTÉ et RELU.
//                   À cet instant, le ticket est encore INTACT. Si on
//                   s'interrompt ici, le redémarrage voit une intention et un
//                   ticket qui porte `avant` : rien à réparer, rien à croire.
//    ② TICKET     → écriture + PREUVE par relecture du disque.
//                   Si on s'interrompt ici (journal = intention, ticket =
//                   `apres`), le redémarrage CONSTATE l'écart en comparant le
//                   ticket à `avant` et `apres` — deux valeurs connues — et
//                   peut FINALISER l'entrée sans rien réécrire. C'est
//                   exactement la « possibilité de restauration » exigée.
//    ③ FINALISATION → journal { statut: appliquee } PERSISTÉ et RELU.
//
//  ⚠️ AUCUNE DE CES TROIS ÉTAPES N'EST ANNONCÉE COMME RÉUSSIE SANS SA PREUVE.
//     L'issue `appliqueeEtPersistee` est rendue UNIQUEMENT après ③ relu.
//
//  ───────────────────────────────────────────────────────────────────────────
//  IL N'Y A TOUJOURS QU'UN SEUL MOTEUR FINANCIER
//  ───────────────────────────────────────────────────────────────────────────
//  Le montant n'est pas calculé ici : il vient de `resoudreGainTicketDepuisDonnees`
//  (moteur B-3), atteint par la chaîne officielle `obtenirResultatOfficiel` →
//  ticket construit par `construireTicketPrediction` (B-4.1), puis du SEUL
//  projectionniste `montantOfficielDepuisVerdict`. Ce fichier ne contient
//  AUCUNE multiplication, AUCUN `total`, AUCUN arbitrage de dividende.
//
//  ───────────────────────────────────────────────────────────────────────────
//  CE FICHIER N'APPREND RIEN, ET PAR ABSENCE D'IMPORT
//  ───────────────────────────────────────────────────────────────────────────
//  Il n'importe ni `ia_memory_service`, ni `elo_service`, ni calibration.
//  Une régularisation ne peut donc déclencher ni gradient, ni seuil, ni ELO.
// ═══════════════════════════════════════════════════════════════════════════

import '../models/pmu_models.dart';
import 'branchement_verdict_course.dart' show construireTicketPrediction;
import 'chaine_financiere_officielle.dart'
    show
        CauseNonDetermination,
        RecuperationOfficielle,
        obtenirResultatOfficiel;
import 'depot_journal_regularisations.dart';
import 'enregistreur_verdict_gain_pmu.dart' show montantOfficielDepuisVerdict;
import 'moteur_gain_pmu.dart' show VerdictGain;
import 'regularisation_ticket.dart';
import 'resolution_gain_ticket_pmu.dart'
    show ResultatOfficielCourse, resoudreGainTicketDepuisDonnees;
import 'resultat_officiel_repository.dart' show IdentiteCoursePmu;

/// Issue d'une régularisation RACCORDÉE.
///
/// Chaque valeur nomme une situation RÉELLE et distincte. Aucune ne se traduit
/// par « c'est fait » sans preuve.
enum IssueRegularisationRaccordee {
  /// Le verdict a été calculé et la proposition attend une confirmation.
  /// RIEN N'A ENCORE ÉTÉ ÉCRIT.
  preteAConfirmer,

  /// Intention persistée, ticket écrit et prouvé, journal finalisé et relu.
  appliqueeEtPersistee,

  /// L'identifiant du ticket est vide : rien n'a été tenté.
  refuseeTicketNonIdentifie,

  /// La preuve officielle est incomplète : rien n'a été calculé, rien écrit.
  refuseePreuveIncomplete,

  /// Aucune confirmation nommée : rien n'a été écrit.
  refuseeSansConfirmation,

  /// Le ticket est introuvable : rien n'a été tenté.
  refuseeTicketIntrouvable,

  /// L'identité de la course ne peut pas être établie : aucun résultat
  /// officiel n'est cherché, et aucun n'est supposé.
  refuseeIdentiteIndeterminable,

  /// Aucun résultat officiel exploitable : le moteur ne peut pas prononcer.
  /// `null` ≠ « perdu ».
  resultatOfficielIndisponible,

  /// Ticket non constructible (capture incomplète, mise absente…) : le moteur
  /// refuse, et rien n'est complété.
  ticketNonConstructible,

  /// Le verdict recalculé est IDENTIQUE à l'état actuel : rien à faire.
  sansChangement,

  /// L'état du ticket a changé entre la préparation et la confirmation.
  preparationPerimee,

  /// L'INTENTION n'a pas pu être persistée : AUCUNE écriture du ticket n'a
  /// été tentée. C'est l'échec le plus sûr — rien n'a bougé.
  echecIntentionNonPersistee,

  /// Le ticket a peut-être été écrit, mais le journal n'a pas pu être finalisé.
  /// L'opération N'EST PAS annoncée comme appliquée ; l'entrée reste au statut
  /// de l'étape atteinte et sera RÉPARÉE au prochain démarrage.
  interrompueJournalNonFinalise,

  /// L'écriture du ticket n'a pas été confirmée : le journal reste à
  /// `intentionEnregistree`, donc le redémarrage constatera que le ticket
  /// porte encore l'ancien état. Rien n'est annoncé.
  echecEcritureTicket,

  /// L'annulation demandée porte sur une entrée introuvable.
  annulationRefuseeEntreeIntrouvable,

  /// L'annulation est refusée : le ticket porte des montants qui ne sont plus
  /// ceux écrits par cette régularisation (modification légitime ultérieure).
  annulationRefuseeMontantsModifies,

  /// L'annulation n'a pas pu être persistée : le ticket est INTACT.
  annulationRefuseeNonPersistee,

  /// Le ticket n'a pas pu être restauré : l'entrée n'est PAS déclarée annulée.
  annulationEchoueeTicketNonRestaure,

  /// L'annulation a été appliquée, persistée et prouvée.
  annulationAppliquee,
}

/// Ce que le service rend : l'issue, et les états RÉELS.
class ResultatRegularisationRaccordee {
  final IssueRegularisationRaccordee issue;

  /// Explication lisible. Elle nomme la cause, jamais une réussite supposée.
  final String explication;

  /// État du ticket AVANT, tel que lu.
  final EtatFinancierTicket? ancien;

  /// État du ticket APRÈS, tel que RELU après écriture.
  final EtatFinancierTicket? nouveau;

  /// Verdict prononcé par B-3, quand il a pu l'être.
  final VerdictGain? verdict;

  /// Proposition complète quand une confirmation est attendue. Elle porte
  /// l'identifiant et la preuve jusqu'à l'écriture : l'appelant ne peut pas
  /// appliquer un ticket différent de celui qu'il a vu.
  final PropositionRegularisation? proposition;

  const ResultatRegularisationRaccordee({
    required this.issue,
    required this.explication,
    this.ancien,
    this.nouveau,
    this.verdict,
    this.proposition,
  });

  /// `true` UNIQUEMENT si l'écriture ET le journal sont prouvés.
  bool get estAppliquee =>
      issue == IssueRegularisationRaccordee.appliqueeEtPersistee;

  bool get estPreteAConfirmer =>
      issue == IssueRegularisationRaccordee.preteAConfirmer &&
      proposition != null;

  String? get confirmationTexte => proposition?.texteConfirmation;
}

/// Résultat d'une réparation au démarrage.
class BilanReparationJournal {
  /// Opérations examinées (statut non terminal).
  final int examinees;

  /// Opérations dont l'écriture du ticket est CONSTATÉE : entrée finalisée.
  final int finalisees;

  /// Opérations dont le ticket porte encore `avant` : entrée close sans
  /// écriture (l'interruption a eu lieu avant toute modification).
  final int closesSansEcriture;

  /// Opérations dont le ticket ne porte NI `avant` NI `apres` : une autre
  /// modification est intervenue. L'entrée est LAISSÉE en l'état et signalée.
  final int ambigues;

  /// `true` si le journal a été persisté après réparation.
  final bool persistant;

  const BilanReparationJournal({
    required this.examinees,
    required this.finalisees,
    required this.closesSansEcriture,
    required this.ambigues,
    required this.persistant,
  });

  static const BilanReparationJournal rien = BilanReparationJournal(
    examinees: 0,
    finalisees: 0,
    closesSansEcriture: 0,
    ambigues: 0,
    persistant: true,
  );

  bool get aQuelqueChose =>
      finalisees > 0 || closesSansEcriture > 0 || ambigues > 0;
}

/// Fonctions d'accès et d'écriture, INJECTÉES.
class AccesRegularisation {
  /// Rend les prédictions COURANTES (lecture seule).
  final List<UserPrediction> Function() predictions;

  /// Écrit l'état financier du ticket [id] ; `true` seulement si le support
  /// persistant confirme. En production, délègue à
  /// `PmuProvider.appliquerRegularisationFinanciere`.
  final Future<bool> Function(String id, EtatFinancierTicket nouveau) ecrire;

  const AccesRegularisation({
    required this.predictions,
    required this.ecrire,
  });
}

/// Le service. Il ne tient aucun état métier hors du journal, qui est persisté.
class ServiceRegularisationTicket {
  ServiceRegularisationTicket({
    required this.acces,
    DepotJournalRegularisations? depot,
  }) : _depot = depot ?? DepotJournalRegularisationsPrefs.instance;

  final AccesRegularisation acces;
  final DepotJournalRegularisations _depot;

  JournalRegularisations _journal = JournalRegularisations();

  bool _restaure = false;
  Future<bool>? _restaurationEnCours;

  int dernieresEntreesIgnorees = 0;
  bool derniereRestaurationEchouee = false;
  BilanReparationJournal dernierBilan = BilanReparationJournal.rien;

  JournalRegularisations get journal => _journal;
  bool get estRestaure => _restaure;

  // ══════════════════════════════════════════════════════════════════════════
  //  RESTAURATION APRÈS REDÉMARRAGE
  // ══════════════════════════════════════════════════════════════════════════

  /// Relit le journal, puis RÉPARE les opérations interrompues.
  ///
  /// ⚠️ ELLE NE RÉAPPLIQUE JAMAIS UNE RÉGULARISATION TERMINÉE. Une entrée
  ///    `appliquee` ou `annulationAppliquee` n'est pas touchée : la réappliquer
  ///    écraserait une modification légitime intervenue depuis.
  ///
  /// ⚠️ UNE LECTURE DÉFAILLANTE N'EST JAMAIS REMPLACÉE PAR UN JOURNAL VIDE.
  ///    Si la lecture échoue, `_journal` N'EST PAS réassigné (il reste vide en
  ///    mémoire, mais `derniereRestaurationEchouee = true`), et l'appelant doit
  ///    REFUSER toute nouvelle opération : écrire par-dessus un journal
  ///    illisible détruirait l'historique et la réversibilité.
  Future<bool> restaurerAuDemarrage() {
    if (_restaure) return Future<bool>.value(true);
    final enCours = _restaurationEnCours;
    if (enCours != null) return enCours;
    final futur = _restaurerInterne();
    _restaurationEnCours = futur;
    return futur;
  }

  Future<bool> _restaurerInterne() async {
    final lecture = await _depot.lire();
    dernieresEntreesIgnorees = lecture.entreesIgnorees;
    derniereRestaurationEchouee = lecture.lectureEchouee;
    if (lecture.lectureEchouee) {
      // ⚠️ ON NE PERSISTE RIEN ICI. Persister le journal vide écraserait
      //    l'historique illisible — c'est-à-dire la seule preuve restante.
      _restaurationEnCours = null;
      return false;
    }
    _journal = lecture.journal;
    _restaure = true;
    dernierBilan = await reparerOperationsInterrompues();
    _restaurationEnCours = null;
    return true;
  }

  /// Vrai si le journal est utilisable : restauré, et lecture non échouée.
  ///
  /// ⚠️ TOUTE ÉCRITURE EST REFUSÉE TANT QUE CECI EST FAUX.
  bool get journalUtilisable => _restaure && !derniereRestaurationEchouee;

  /// EXAMINE les opérations interrompues et les clôt par CONSTAT.
  ///
  /// Pour chaque entrée non terminale, on compare le ticket à `avant` et
  /// `apres` — deux valeurs connues, journalisées avant l'écriture :
  ///   • ticket porte EXACTEMENT `apres` → l'opération avait abouti :
  ///     l'entrée est finalisée (aucune écriture sur le ticket) ;
  ///   • ticket porte EXACTEMENT `avant` → l'opération n'avait pas abouti :
  ///     l'entrée est close comme non appliquée (aucune écriture) ;
  ///   • ni l'un ni l'autre → une modification est intervenue : l'entrée est
  ///     LAISSÉE en l'état et comptée comme AMBIGUË. On ne devine pas.
  Future<BilanReparationJournal> reparerOperationsInterrompues() async {
    final interrompues = _journal.operationsInterrompues();
    if (interrompues.isEmpty) {
      return BilanReparationJournal.rien;
    }

    var finalisees = 0;
    var closes = 0;
    var ambigues = 0;
    var modifie = false;

    for (final e in interrompues) {
      final ticket = _trouverTicket(e.idTicket);
      if (ticket == null) {
        ambigues++;
        continue;
      }
      final actuel = EtatFinancierTicket.depuis(ticket);

      if (actuel.estIdentiqueA(e.apres)) {
        // L'opération avait abouti : on ACHEVE l'entrée, sans toucher au ticket.
        final remplacement = _avecStatut(
          e,
          e.annulee
              ? StatutOperationJournal.annulationAppliquee
              : StatutOperationJournal.appliquee,
        );
        if (_journal.remplacerParIdOperation(e.idOperation, remplacement)) {
          finalisees++;
          modifie = true;
        } else {
          ambigues++;
        }
        continue;
      }

      if (actuel.estIdentiqueA(e.avant)) {
        // L'opération n'avait pas abouti. Pour une régularisation, l'entrée
        // n'aurait pas dû exister sans écriture ; on la CLÔT comme annulée pour
        // que la réversibilité ne propose pas de « revenir » à un état déjà en
        // place. Le ticket n'est PAS touché.
        final remplacement = _avecStatut(
          e,
          e.annulee
              ? StatutOperationJournal.annulationAppliquee
              : StatutOperationJournal.appliquee,
        ).marquerAnnulee();
        if (_journal.remplacerParIdOperation(e.idOperation, remplacement)) {
          closes++;
          modifie = true;
        } else {
          ambigues++;
        }
        continue;
      }

      // Ni `avant` ni `apres` : une autre modification est intervenue. On ne
      // réécrit RIEN et on ne déclare RIEN : l'entrée reste pour inspection.
      ambigues++;
    }

    var persistant = true;
    if (modifie) {
      persistant = await _depot.persister(_journal);
    }

    return BilanReparationJournal(
      examinees: interrompues.length,
      finalisees: finalisees,
      closesSansEcriture: closes,
      ambigues: ambigues,
      persistant: persistant,
    );
  }

  static EntreeJournalRegularisation _avecStatut(
    EntreeJournalRegularisation e,
    StatutOperationJournal statut,
  ) =>
      EntreeJournalRegularisation(
        idTicket: e.idTicket,
        horodatage: e.horodatage,
        avant: e.avant,
        apres: e.apres,
        preuve: e.preuve,
        confirmePar: e.confirmePar,
        annulee: e.annulee,
        annulationAppliquee: statut == StatutOperationJournal.annulationAppliquee,
        idOperation: e.idOperation,
        statut: statut,
      );

  // ══════════════════════════════════════════════════════════════════════════
  //  CONSULTATION DU JOURNAL
  // ══════════════════════════════════════════════════════════════════════════

  /// La dernière opération journalisée pour [idTicket] (annulées comprises),
  /// afin que l'écran puisse l'afficher et proposer une annulation.
  EntreeJournalRegularisation? dernierePour(String idTicket) =>
      _journal.dernierePour(idTicket);

  /// La dernière opération APPLIQUÉE et NON ANNULÉE pour [idTicket].
  ///
  /// C'est celle qu'une annulation doit viser. Rend `null` s'il n'y en a
  /// aucune : on ne propose alors aucune annulation.
  EntreeJournalRegularisation? derniereAnnulablePour(String idTicket) {
    for (var i = _journal.entrees.length - 1; i >= 0; i--) {
      final e = _journal.entrees[i];
      if (e.idTicket != idTicket.trim()) continue;
      if (!e.annulee && e.statut == StatutOperationJournal.appliquee) return e;
      return null; // une entrée plus récente tranche : pas d'annulation
    }
    return null;
  }

  /// L'état financier à RESTAURER pour [idTicket], ou `null`.
  EtatFinancierTicket? etatFinancierARestaurerPour(String idTicket) {
    final e = derniereAnnulablePour(idTicket);
    return e?.avant;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ① PRÉPARER — recalcule le verdict, n'écrit RIEN
  // ══════════════════════════════════════════════════════════════════════════

  Future<ResultatRegularisationRaccordee> preparer({
    required String idTicket,
    required PreuveOfficielleRegularisation preuve,
    bool autoriserReseau = true,
  }) async {
    if (idTicket.trim().isEmpty) {
      return const ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.refuseeTicketNonIdentifie,
        explication: 'Aucun ticket désigné : rien ne peut être régularisé.',
      );
    }
    if (!preuve.estComplete) {
      return const ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.refuseePreuveIncomplete,
        explication: 'La preuve officielle est incomplète (nature, référence '
            'ou description manquante) : une correction sans preuve serait une '
            'réécriture d\'historique.',
      );
    }

    final ticket = _trouverTicket(idTicket);
    if (ticket == null) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.refuseeTicketIntrouvable,
        explication: 'Le ticket « ${idTicket.trim()} » est introuvable.',
      );
    }

    final ancien = EtatFinancierTicket.depuis(ticket);

    final identite = identiteDepuisPrediction(ticket);
    if (identite == null) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.refuseeIdentiteIndeterminable,
        explication: 'La course de ce ticket ne peut pas être identifiée '
            '(date, réunion ou course manquante ou incohérente) : aucun '
            'résultat officiel ne peut être cherché, et aucun n\'est supposé.',
        ancien: ancien,
      );
    }

    // ① RÉSULTAT OFFICIEL — chaîne officielle, point d'entrée unique.
    final RecuperationOfficielle recuperation = await obtenirResultatOfficiel(
      identite: identite,
      autoriserReseau: autoriserReseau,
    );
    final ResultatOfficielCourse? resultat = recuperation.resultat;
    if (resultat == null) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.resultatOfficielIndisponible,
        explication: _expliquerAbsence(recuperation),
        ancien: ancien,
      );
    }

    // ② VERDICT — moteur B-3. Ticket construit par B-4.1 : une capture
    //    incomplète est REFUSÉE, jamais complétée.
    final construit = construireTicketPrediction(ticket);
    if (!construit.estExploitable) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.ticketNonConstructible,
        explication: 'Le ticket ne peut pas être construit pour le moteur '
            '(${construit.issue?.name ?? 'capture incomplète'}) : rien n\'est '
            'complété, rien n\'est inventé.',
        ancien: ancien,
      );
    }
    final VerdictGain verdict = resoudreGainTicketDepuisDonnees(
      ticket: construit.ticket!,
      resultat: resultat,
    );

    // ③ NOUVEL ÉTAT — projection par le projectionniste officiel.
    final nouveau = etatFinancierDepuisVerdict(ancien, verdict);

    if (ancien.estIdentiqueA(nouveau)) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.sansChangement,
        explication: 'Le verdict officiel recalculé est identique à l\'état '
            'actuel : il n\'y a rien à corriger.',
        ancien: ancien,
        nouveau: nouveau,
        verdict: verdict,
      );
    }

    final proposition = PropositionRegularisation(
      idTicket: idTicket.trim(),
      ancien: ancien,
      nouveau: nouveau,
      preuve: preuve,
    );

    return ResultatRegularisationRaccordee(
      issue: IssueRegularisationRaccordee.preteAConfirmer,
      explication: proposition.texteConfirmation,
      ancien: ancien,
      nouveau: nouveau,
      verdict: verdict,
      proposition: proposition,
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ② APPLIQUER — transaction en trois temps
  // ══════════════════════════════════════════════════════════════════════════

  Future<ResultatRegularisationRaccordee> appliquer({
    required ResultatRegularisationRaccordee preparation,
    required String? confirmePar,
    DateTime? horodatage,
    String? idOperation,
  }) async {
    final proposition = preparation.proposition;

    // Une préparation déjà refusée n'est jamais transformée en succès.
    if (proposition == null) return preparation;

    if (!journalUtilisable) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.echecIntentionNonPersistee,
        explication: 'Le journal n\'a pas pu être lu de façon fiable : aucune '
            'écriture n\'est tentée, car elle écraserait un historique '
            'illisible et détruirait la réversibilité.',
        ancien: proposition.ancien,
        nouveau: proposition.nouveau,
        verdict: preparation.verdict,
      );
    }

    if (!proposition.preuve.estComplete) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.refuseePreuveIncomplete,
        explication: 'La preuve officielle est incomplète : rien n\'a été écrit.',
        ancien: proposition.ancien,
        nouveau: proposition.nouveau,
        verdict: preparation.verdict,
      );
    }

    if ((confirmePar ?? '').trim().isEmpty) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.refuseeSansConfirmation,
        explication: 'Aucune confirmation nommée : rien n\'a été écrit.',
        ancien: proposition.ancien,
        nouveau: proposition.nouveau,
        verdict: preparation.verdict,
        proposition: proposition,
      );
    }

    final id = proposition.idTicket;

    // RE-VÉRIFICATION : une proposition fondée sur un instantané périmé serait
    // une écriture à l'aveugle.
    final actuel = _trouverTicket(id);
    if (actuel == null) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.refuseeTicketIntrouvable,
        explication: 'Le ticket a disparu depuis la préparation : rien n\'est '
            'écrit.',
        ancien: proposition.ancien,
        nouveau: proposition.nouveau,
        verdict: preparation.verdict,
      );
    }
    final etatActuel = EtatFinancierTicket.depuis(actuel);
    if (!etatActuel.estIdentiqueA(proposition.ancien)) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.preparationPerimee,
        explication: 'Le ticket a changé depuis la préparation : aucune '
            'écriture n\'est faite sur un instantané périmé. Relancez la '
            'vérification.',
        ancien: etatActuel,
        nouveau: proposition.nouveau,
        verdict: preparation.verdict,
      );
    }

    final horodatageEffectif = horodatage ?? DateTime.now();
    final operation = (idOperation == null || idOperation.trim().isEmpty)
        ? '${horodatageEffectif.microsecondsSinceEpoch}-$id'
        : idOperation.trim();

    // ══ ① INTENTION — PERSISTÉE ET RELUE AVANT TOUTE ÉCRITURE DU TICKET ════
    final entreeIntention = EntreeJournalRegularisation(
      idTicket: id,
      horodatage: horodatageEffectif,
      avant: proposition.ancien,
      apres: proposition.nouveau,
      preuve: proposition.preuve,
      confirmePar: confirmePar!.trim(),
      idOperation: operation,
      statut: StatutOperationJournal.intentionEnregistree,
    );
    _journal.ajouter(entreeIntention);

    final intentionPersistee = await _depot.persister(_journal);
    if (!intentionPersistee) {
      // ⚠️ LE TICKET N'A PAS ÉTÉ TOUCHÉ. On retire l'intention volatile pour
      //    que l'état en mémoire reste cohérent avec le disque : laisser une
      //    entrée non persistée ferait croire, dans cette session, à une
      //    opération traçable qui n'existe pas.
      _journal.retirerParIdOperation(operation);
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.echecIntentionNonPersistee,
        explication: 'L\'intention n\'a pas pu être enregistrée : le ticket '
            'n\'a PAS été modifié. Rien n\'est annoncé.',
        ancien: proposition.ancien,
        nouveau: proposition.nouveau,
        verdict: preparation.verdict,
      );
    }

    // ══ ② TICKET — écriture puis PREUVE par relecture ══════════════════════
    final bool ecrit = await acces.ecrire(id, proposition.nouveau);
    if (!ecrit) {
      // L'intention reste sur le disque au statut `intentionEnregistree` : au
      // redémarrage, le ticket portera `avant`, et l'entrée sera close sans
      // écriture. C'est traçable, et ce n'est pas présenté comme un succès.
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.echecEcritureTicket,
        explication: 'L\'écriture du ticket n\'a pas été confirmée : '
            'l\'opération n\'est PAS appliquée. Une intention a été conservée '
            'et sera close au prochain démarrage.',
        ancien: proposition.ancien,
        nouveau: proposition.nouveau,
        verdict: preparation.verdict,
      );
    }

    // Relecture de preuve : l'état relu doit être EXACTEMENT le nouveau.
    final relu = EtatFinancierTicket.depuis(_trouverTicket(id) ??
        actuel);
    if (!relu.estIdentiqueA(proposition.nouveau)) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.interrompueJournalNonFinalise,
        explication: 'Le ticket relu ne porte pas exactement le nouvel état : '
            'l\'opération n\'est PAS annoncée comme appliquée. Le journal '
            'conserve l\'intention, qui sera examinée au prochain démarrage.',
        ancien: proposition.ancien,
        nouveau: relu,
        verdict: preparation.verdict,
      );
    }

    // ══ ③ FINALISATION — statut `appliquee`, PERSISTÉ ET RELU ═══════════════
    final entreeFinale = EntreeJournalRegularisation(
      idTicket: id,
      horodatage: horodatageEffectif,
      avant: proposition.ancien,
      apres: proposition.nouveau,
      preuve: proposition.preuve,
      confirmePar: confirmePar.trim(),
      idOperation: operation,
      statut: StatutOperationJournal.appliquee,
    );
    final remplace = _journal.remplacerParIdOperation(operation, entreeFinale);
    if (!remplace) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.interrompueJournalNonFinalise,
        explication: 'Le ticket est écrit, mais l\'entrée de journal n\'a pas '
            'pu être retrouvée pour être finalisée. L\'opération n\'est PAS '
            'annoncée comme appliquée.',
        ancien: proposition.ancien,
        nouveau: proposition.nouveau,
        verdict: preparation.verdict,
      );
    }
    final finalePersistee = await _depot.persister(_journal);
    if (!finalePersistee) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.interrompueJournalNonFinalise,
        explication: 'Le ticket est écrit et relu, mais la finalisation du '
            'journal n\'a pas été confirmée. L\'opération N\'EST PAS annoncée '
            'comme appliquée ; elle sera finalisée au prochain démarrage.',
        ancien: proposition.ancien,
        nouveau: proposition.nouveau,
        verdict: preparation.verdict,
      );
    }

    return ResultatRegularisationRaccordee(
      issue: IssueRegularisationRaccordee.appliqueeEtPersistee,
      explication: 'Régularisation appliquée, journalisée, persistée et relue. '
          'L\'opération est réversible et survivra au redémarrage.',
      ancien: proposition.ancien,
      nouveau: proposition.nouveau,
      verdict: preparation.verdict,
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ③ ANNULER — n'écrase jamais une modification légitime ultérieure
  // ══════════════════════════════════════════════════════════════════════════

  /// Annule la dernière régularisation appliquée du ticket [idTicket].
  ///
  /// ORDRE, ET IL EST LE CONTRAT :
  ///   ① l'entrée visée doit exister, être appliquée et non annulée ;
  ///   ② l'intention d'annulation est PERSISTÉE (`annulationDemandee`) ;
  ///   ③ le ticket est restauré — UNIQUEMENT si ses DEUX MONTANTS sont encore
  ///      ceux que la régularisation avait écrits. Si une modification
  ///      légitime est intervenue, l'annulation est REFUSÉE : elle
  ///      n'écraserait pas seulement la régularisation, elle écraserait aussi
  ///      cette modification ;
  ///   ④ l'entrée est finalisée (`annulationAppliquee`) et persistée.
  Future<ResultatRegularisationRaccordee> annuler({
    required String idTicket,
    required String? confirmePar,
    DateTime? horodatage,
  }) async {
    if (!journalUtilisable) {
      return const ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.annulationRefuseeNonPersistee,
        explication: 'Le journal n\'est pas utilisable : aucune annulation '
            'n\'est tentée.',
      );
    }
    if ((confirmePar ?? '').trim().isEmpty) {
      return const ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.refuseeSansConfirmation,
        explication: 'Aucune confirmation nommée : rien n\'a été fait.',
      );
    }

    final entree = derniereAnnulablePour(idTicket);
    if (entree == null) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.annulationRefuseeEntreeIntrouvable,
        explication: 'Aucune régularisation appliquée et non annulée pour ce '
            'ticket : il n\'y a rien à annuler.',
      );
    }

    final ticket = _trouverTicket(idTicket);
    if (ticket == null) {
      return const ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.refuseeTicketIntrouvable,
        explication: 'Le ticket est introuvable : rien n\'a été restauré.',
      );
    }

    // ⚠️ GARDE : on ne restaure QUE si les deux montants sont encore ceux que
    //    cette régularisation avait écrits. Une modification légitime
    //    intervenue depuis (saisie manuelle, nouveau verdict officiel) ne doit
    //    pas être écrasée par un retour à un état antérieur.
    final actuel = EtatFinancierTicket.depuis(ticket);
    if (!actuel.memesMontantsQue(entree.apres)) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.annulationRefuseeMontantsModifies,
        explication: 'Les montants du ticket ne sont plus ceux écrits par cette '
            'régularisation : une modification légitime est intervenue depuis. '
            'L\'annulation est refusée pour ne pas l\'écraser.',
        ancien: actuel,
        nouveau: entree.avant,
      );
    }

    final horodatageEffectif = horodatage ?? DateTime.now();
    final operation = '${horodatageEffectif.microsecondsSinceEpoch}-annul-$idTicket';

    // ② INTENTION D'ANNULATION PERSISTÉE AVANT TOUTE ÉCRITURE DU TICKET.
    final entreeDemande = EntreeJournalRegularisation(
      idTicket: entree.idTicket,
      horodatage: horodatageEffectif,
      avant: entree.apres, // avant = l'état régularisé, état courant du ticket
      apres: entree.avant, // apres = l'état à restaurer
      preuve: entree.preuve,
      confirmePar: confirmePar!.trim(),
      idOperation: operation,
      statut: StatutOperationJournal.annulationDemandee,
    );
    _journal.ajouter(entreeDemande);
    final intentionPersistee = await _depot.persister(_journal);
    if (!intentionPersistee) {
      _journal.retirerParIdOperation(operation);
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.annulationRefuseeNonPersistee,
        explication: 'L\'intention d\'annulation n\'a pas pu être enregistrée : '
            'le ticket est INTACT, rien n\'est annoncé.',
        ancien: actuel,
        nouveau: entree.avant,
      );
    }

    // ③ RESTAURATION DU TICKET, PUIS PREUVE.
    final bool restaure = await acces.ecrire(entree.idTicket, entree.avant);
    if (!restaure) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.annulationEchoueeTicketNonRestaure,
        explication: 'La restauration du ticket n\'a pas été confirmée : '
            'l\'opération n\'est PAS déclarée annulée. L\'intention reste au '
            'journal et sera examinée au prochain démarrage.',
        ancien: actuel,
        nouveau: entree.avant,
      );
    }
    final apresRestauration = EtatFinancierTicket.depuis(
        _trouverTicket(entree.idTicket) ?? ticket);
    if (!apresRestauration.estIdentiqueA(entree.avant)) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.annulationEchoueeTicketNonRestaure,
        explication: 'Le ticket relu ne porte pas l\'état antérieur : '
            'l\'annulation n\'est PAS déclarée appliquée.',
        ancien: actuel,
        nouveau: apresRestauration,
      );
    }

    // ④ FINALISATION : l'entrée d'origine marquée annulée + la demande close.
    final origine = _journal.parIdOperation(entree.idOperation);
    if (origine != null) {
      _journal.remplacerParIdOperation(
          entree.idOperation, origine.marquerAnnulee());
    }
    _journal.remplacerParIdOperation(
        operation, entreeDemande.marquerAnnulationAppliquee());

    final finalePersistee = await _depot.persister(_journal);
    if (!finalePersistee) {
      return ResultatRegularisationRaccordee(
        issue: IssueRegularisationRaccordee.interrompueJournalNonFinalise,
        explication: 'Le ticket est restauré, mais la finalisation du journal '
            'n\'a pas été confirmée : l\'annulation N\'EST PAS annoncée comme '
            'appliquée. Elle sera finalisée au prochain démarrage.',
        ancien: actuel,
        nouveau: entree.avant,
      );
    }

    return ResultatRegularisationRaccordee(
      issue: IssueRegularisationRaccordee.annulationAppliquee,
      explication: 'Annulation appliquée, journalisée et persistée. Le ticket '
          'porte de nouveau son état antérieur.',
      ancien: actuel,
      nouveau: entree.avant,
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  OUTILS INTERNES — aucune règle financière
  // ══════════════════════════════════════════════════════════════════════════

  UserPrediction? _trouverTicket(String id) {
    final cible = id.trim();
    for (final p in acces.predictions()) {
      if (p.id == cible) return p;
    }
    return null;
  }

  static String _expliquerAbsence(RecuperationOfficielle r) {
    final cause = r.cause;
    if (cause == CauseNonDetermination.identiteIndeterminable) {
      return 'L\'identité de la course ne peut pas être établie : aucun '
          'résultat officiel n\'est cherché.';
    }
    if (cause == CauseNonDetermination.resultatProvisoire) {
      return 'L\'arrivée officielle est PROVISOIRE : aucun verdict financier '
          'ne peut être fondé dessus.';
    }
    if (cause == CauseNonDetermination.arriveeDefinitiveInconnue) {
      return 'Le caractère définitif de l\'arrivée n\'a jamais pu être établi : '
          'aucun verdict financier n\'est fondé sur une information jamais '
          'obtenue.';
    }
    return 'Aucun résultat officiel exploitable : ${r.explication}. '
        'L\'absence d\'information n\'est pas une perte.';
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  FONCTIONS DE PRODUCTION — elles délèguent au chemin officiel existant
// ═══════════════════════════════════════════════════════════════════════════

/// Identité de course d'un ticket, ou `null` — sans jamais supposer la date.
///
/// `dateStr` est au format `ddmmyyyy` (mesuré sur `_todayDateStr`). Une date
/// illisible rend `null` : on ne remplace JAMAIS par « aujourd'hui », ce qui
/// ferait porter la régularisation sur une autre course.
IdentiteCoursePmu? identiteDepuisPrediction(UserPrediction p) {
  final s = p.dateStr.trim();
  if (s.length != 8) return null;
  final j = int.tryParse(s.substring(0, 2));
  final m = int.tryParse(s.substring(2, 4));
  final a = int.tryParse(s.substring(4, 8));
  if (j == null || m == null || a == null) return null;
  final date = DateTime(a, m, j);
  if (date.day != j || date.month != m || date.year != a) return null;
  final identite = IdentiteCoursePmu(
    numReunion: p.numReunion,
    numCourse: p.numCourse,
    date: date,
  );
  return identite.estValide ? identite : null;
}

/// État financier PROJETÉ par le SEUL projectionniste officiel.
///
/// ⚠️ Ce n'est PAS une seconde règle : c'est `montantOfficielDepuisVerdict`
///    (fonction pure de B-4.3) appliquée aux deux champs de montant, avec la
///    même règle de non-écrasement que la voie sûre :
///      • `null` n'écrase jamais une valeur déjà établie ;
///      • le remboursement a son champ propre, jamais additionné au gain ;
///      • `decisionGainPmu` n'est JAMAIS touchée : elle reste ce qu'elle était.
EtatFinancierTicket etatFinancierDepuisVerdict(
  EtatFinancierTicket base,
  VerdictGain verdict,
) {
  final montant = montantOfficielDepuisVerdict(verdict);
  final remboursement = verdict.remboursement > 0 ? verdict.remboursement : null;

  return EtatFinancierTicket(
    montantOfficielPmu: montant ?? base.montantOfficielPmu,
    remboursementPmu: remboursement ?? base.remboursementPmu,
    decisionGainPmu: base.decisionGainPmu,
    montantGainManuelAvantDecision: base.montantGainManuelAvantDecision,
  );
}
