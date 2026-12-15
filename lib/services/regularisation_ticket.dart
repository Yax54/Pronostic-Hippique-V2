// ═══════════════════════════════════════════════════════════════════════════
//  ARB-57.2 — RÉGULARISATION MANUELLE, JOURNALISÉE ET RÉVERSIBLE D'UN TICKET
//
//  CE MODULE N'EST PAS UN MOTEUR FINANCIER. Il n'existe aucun deuxième moteur,
//  et il n'en existera pas : le nouveau gain est TOUJOURS produit par le moteur
//  officiel B-3 (`resoudreGainTicketDepuisDonnees` → `resoudreGainTicket`).
//  Ce module ne calcule rien : il compare, il journalise, il applique sur
//  décision explicite de l'utilisateur, et il sait revenir en arrière.
//
//  LA RÈGLE DE FOND, ET ELLE EST TOUTE LA FONCTIONNALITÉ :
//  une régularisation corrige un VERDICT FINANCIER FAUX sur un ticket DÉJÀ
//  enregistré. Elle ne crée aucun apprentissage, elle n'ajuste aucun poids,
//  aucun seuil, aucune calibration, aucun ELO. « Régulariser un gain » et
//  « apprendre » sont deux choses séparées : les confondre ferait entrer une
//  correction de saisie dans le gradient, exactement ce que la consigne
//  interdit (« aucun nouvel apprentissage déclenché artificiellement par une
//  régularisation financière »).
//
//  LES SIX EXIGENCES, TOUTES STRUCTURELLES ICI :
//    ① preuve officielle          → [PreuveOfficielleRegularisation],
//                                    refusée si elle n'est pas nommée ;
//    ② identification du ticket   → [idTicket], non vide, obligatoire ;
//    ③ ancien et nouveau VERDICT  → lus sur le ticket avant/après ;
//    ④ ancien et nouveau GAIN     → lus sur le ticket avant/après ;
//    ⑤ confirmation explicite     → [RegularisationTicket] refuse de
//                                    s'appliquer sans `confirmePar`.
//    ⑥ journalisation + retour    → [JournalRegularisations] conserve des
//                                    entrées IMMUABLES, et [annuler] restaure
//                                    l'état ANTÉRIEUR exact.
//
//  ⚠️ AUCUNE MODIFICATION AUTOMATIQUE GLOBALE. Ce module ne parcourt AUCUNE
//     collection : il régularise LE ticket qu'on lui désigne, par son
//     identifiant. Il n'existe aucune boucle sur les tickets, nulle part.
// ═══════════════════════════════════════════════════════════════════════════

import '../models/pmu_models.dart';
import '../models/decision_gain_pmu.dart' show DecisionGainPmu;

/// Preuve OFFICIELLE qui fonde une régularisation.
///
/// Sans elle, aucune régularisation n'est possible : une correction financière
/// sans preuve serait une simple réécriture d'historique.
class PreuveOfficielleRegularisation {
  /// Nature de la preuve : `'rapportOfficiel'`, `'arriveeOfficielle'`,
  /// `'correctionOperateur'`… Chaîne non vide obligatoire.
  final String nature;

  /// Référence vérifiable : identité de course, code de rapport, horodatage de
  /// la correction opérateur. Non vide obligatoire.
  final String reference;

  /// Explication lisible, destinée au journal.
  final String description;

  const PreuveOfficielleRegularisation({
    required this.nature,
    required this.reference,
    required this.description,
  });

  /// `true` si la preuve est réellement nommable. Un champ vide ne prouve rien.
  bool get estComplete =>
      nature.trim().isNotEmpty &&
      reference.trim().isNotEmpty &&
      description.trim().isNotEmpty;

  // ── PERSISTANCE (régularisation manuelle — raccordement §4) ───────────────
  //    La preuve doit survivre au redémarrage : sans elle, le journal
  //    restauré ne prouverait plus rien. Les trois champs sont recopiés
  //    littéralement, sans normalisation.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'nature': nature,
        'reference': reference,
        'description': description,
      };

  factory PreuveOfficielleRegularisation.fromJson(Map<String, dynamic> j) =>
      PreuveOfficielleRegularisation(
        nature: (j['nature'] as String?) ?? '',
        reference: (j['reference'] as String?) ?? '',
        description: (j['description'] as String?) ?? '',
      );
}

/// État financier d'un ticket, figé au moment où on le lit.
///
/// C'est un CONSTAT, pas un calcul : chaque valeur est recopiée du ticket.
/// `null` reste `null` (information absente), jamais `0.0`.
class EtatFinancierTicket {
  final double? montantOfficielPmu;
  final double? remboursementPmu;
  final DecisionGainPmu? decisionGainPmu;
  final double? montantGainManuelAvantDecision;

  const EtatFinancierTicket({
    required this.montantOfficielPmu,
    required this.remboursementPmu,
    required this.decisionGainPmu,
    required this.montantGainManuelAvantDecision,
  });

  /// Lit l'état d'un ticket, sans rien modifier.
  factory EtatFinancierTicket.depuis(UserPrediction t) => EtatFinancierTicket(
        montantOfficielPmu: t.montantOfficielPmu,
        remboursementPmu: t.remboursementPmu,
        decisionGainPmu: t.decisionGainPmu,
        montantGainManuelAvantDecision: t.montantGainManuelAvantDecision,
      );

  /// L'état d'un ticket, réduit aux DEUX champs de montant — et RIEN d'autre.
  ///
  /// ⚠️ CES DEUX CONSTRUCTEURS NE SONT PAS INTERCHANGEABLES.
  ///    `depuis` LIT quatre champs d'un ticket pour les CONSTATER : c'est une
  ///    lecture, mais elle traverse la garde d'écriture financière (C3) parce
  ///    qu'elle passe des champs protégés en argument nommé. Le présent
  ///    constructeur, lui, est destiné aux COMPARAISONS DE MONTANTS : il
  ///    laisse `decisionGainPmu` à `null` et `montantGainManuelAvantDecision`
  ///    à `null` par construction, donc il ne peut jamais faire croire qu'une
  ///    décision a changé.
  ///
  ///    ⚠️ CONSÉQUENCE, ET ELLE EST VOULUE : deux états issus de ce
  ///    constructeur peuvent être « identiques » alors que les décisions
  ///    diffèrent. Il ne doit donc JAMAIS servir à prouver qu'un ticket n'a
  ///    pas changé — pour cela, `depuis` est le seul outil correct, et la
  ///    comparaison doit porter sur les quatre champs.
  const EtatFinancierTicket.montants({
    required this.montantOfficielPmu,
    required this.remboursementPmu,
  })  : decisionGainPmu = null,
        montantGainManuelAvantDecision = null;

  /// Deux états sont IDENTIQUES si et seulement si tous leurs champs le sont,
  /// « absent » étant distinct de « 0 € ».
  bool estIdentiqueA(EtatFinancierTicket autre) =>
      montantOfficielPmu == autre.montantOfficielPmu &&
      remboursementPmu == autre.remboursementPmu &&
      decisionGainPmu == autre.decisionGainPmu &&
      montantGainManuelAvantDecision == autre.montantGainManuelAvantDecision;

  /// Les DEUX SEULS champs qu'une régularisation écrit sont-ils identiques ?
  ///
  /// ⚠️ C'EST LA GARDE D'ANNULATION, ET ELLE DOIT ÊTRE AUSSI ÉTROITE QUE
  ///    L'ÉCRITURE : une annulation n'écrit que `montantOfficielPmu` et
  ///    `remboursementPmu`. Elle ne doit donc être bloquée QUE si ces deux
  ///    champs ont bougé.
  ///
  ///    Une décision `Accepter`/`Refuser` prise APRÈS la régularisation change
  ///    `decisionGainPmu` sans toucher aux montants : elle ne doit PAS empêcher
  ///    l'annulation, car l'annulation ne la réécrirait pas. La confondre avec
  ///    une modification de montant rendrait l'annulation impossible dès que
  ///    l'utilisateur a statué — c'est-à-dire dans le cas le plus courant.
  bool memesMontantsQue(EtatFinancierTicket autre) =>
      montantOfficielPmu == autre.montantOfficielPmu &&
      remboursementPmu == autre.remboursementPmu;

  @override
  String toString() => 'gain=${montantOfficielPmu ?? "absent"} '
      'remboursement=${remboursementPmu ?? "absent"} '
      'decision=${decisionGainPmu ?? "aucune"}';

  // ── PERSISTANCE (régularisation manuelle — raccordement §4) ───────────────
  //    ⚠️ « ABSENT » N'EST PAS « 0 € » : un `null` est écrit comme absence de
  //    clé-valeur (valeur `null` explicite dans le JSON), et relu comme `null`.
  //    Une sérialisation qui convertirait `null` en `0.0` transformerait un
  //    gain inconnu en perte établie — exactement le défaut interdit.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'gain': montantOfficielPmu,
        'remb': remboursementPmu,
        'decision': decisionGainPmu?.name,
        'manuelAvant': montantGainManuelAvantDecision,
      };

  factory EtatFinancierTicket.fromJson(Map<String, dynamic> j) {
    final d = j['decision'] as String?;
    DecisionGainPmu? decision;
    if (d != null) {
      for (final e in DecisionGainPmu.values) {
        if (e.name == d) {
          decision = e;
          break;
        }
      }
    }
    return EtatFinancierTicket(
      montantOfficielPmu: (j['gain'] as num?)?.toDouble(),
      remboursementPmu: (j['remb'] as num?)?.toDouble(),
      decisionGainPmu: decision,
      montantGainManuelAvantDecision: (j['manuelAvant'] as num?)?.toDouble(),
    );
  }
}

/// Issue d'une tentative de régularisation.
enum IssueRegularisation {
  /// La régularisation a été appliquée et journalisée.
  appliquee,

  /// La preuve officielle est incomplète : rien n'a été fait.
  refuseePreuveIncomplete,

  /// L'identifiant du ticket est vide : rien n'a été fait.
  refuseeTicketNonIdentifie,

  /// Aucune confirmation explicite n'a été fournie : rien n'a été fait.
  refuseeSansConfirmation,

  /// Le nouvel état est IDENTIQUE à l'ancien : rien à faire, rien de journalisé.
  sansChangement,

  /// Le ticket visé est introuvable dans le journal consultable.
  refuseeTicketIntrouvable,
}

/// ★ ARB-57.2 — OÙ EN EST LA TRANSACTION, EXACTEMENT.
///
/// ───────────────────────────────────────────────────────────────────────────
///  POURQUOI UN STATUT, ET PAS UN SIMPLE BOOLÉEN
/// ───────────────────────────────────────────────────────────────────────────
///  Le §2 exige : « une interruption entre la modification du ticket et la
///  persistance du journal ne peut pas laisser une régularisation appliquée
///  sans trace ni possibilité de restauration ».
///
///  Une intention écrite AVANT l'écriture du ticket rend l'interruption
///  réparable : au redémarrage, une entrée `enCours` désigne une opération
///  dont on ne sait pas si elle a abouti, et l'outil de réparation compare le
///  ticket à `avant`/`apres` — deux valeurs connues — au lieu de deviner.
///
///  ⚠️ UN BOOLÉEN NE PEUT PAS PORTER CETTE INFORMATION. `annulee = true`
///     mélangerait « décidée » et « appliquée », ce qui est exactement le
///     mensonge interdit : un journal qui affirme une restauration qui n'a pas
///     eu lieu.
///
///  ⚠️ `annulee` (le booléen historique) EST CONSERVÉ : les trois témoins
///     existants s'appuient dessus, et le supprimer romprait une protection
///     validée. Le statut est ADDITIF.
enum StatutOperationJournal {
  /// L'intention est écrite, mais le ticket n'a PAS encore été écrit.
  /// Une entrée dans cet état au redémarrage désigne une opération interrompue
  /// AVANT toute modification : le ticket doit porter `avant`.
  intentionEnregistree,

  /// Le ticket a été écrit ET relu, mais le journal n'a pas encore été
  /// réécrit avec ce statut.
  /// Une entrée dans cet état au redémarrage désigne une opération qui a
  /// probablement abouti : le ticket doit porter `apres`.
  ticketEcrit,

  /// Journal réécrit et persisté après l'écriture du ticket. État terminal.
  appliquee,

  /// Annulation : intention écrite, ticket pas encore restauré.
  annulationDemandee,

  /// Annulation : le ticket a été restauré ET relu. État terminal.
  annulationAppliquee,
}

/// Une opération de régularisation, PRÊTE à être appliquée mais PAS appliquée.
///
/// C'est la « proposition » présentée à l'utilisateur : elle porte l'ancien et
/// le nouveau verdict, l'ancien et le nouveau gain, et la preuve. Elle ne
/// modifie rien tant que [applique] n'a pas été appelée avec une confirmation.
///
/// Le nouveau gain n'est PAS calculé ici : il est FOURNI par l'appelant, qui
/// l'a obtenu du moteur officiel B-3. Ce module ne sait pas calculer un gain et
/// ne cherche pas à l'apprendre — c'est la garantie qu'il n'existe pas de
/// deuxième moteur financier.
class PropositionRegularisation {
  final String idTicket;
  final EtatFinancierTicket ancien;
  final EtatFinancierTicket nouveau;
  final PreuveOfficielleRegularisation preuve;

  const PropositionRegularisation({
    required this.idTicket,
    required this.ancien,
    required this.nouveau,
    required this.preuve,
  });

  /// `true` si la proposition ne changerait rien.
  bool get sansChangement => ancien.estIdentiqueA(nouveau);

  /// `true` si la proposition est applicable : ticket nommé, preuve complète,
  /// et un changement réel à apporter.
  bool get applicable =>
      idTicket.trim().isNotEmpty && preuve.estComplete && !sansChangement;

  /// Texte de confirmation à présenter AVANT toute écriture. Il nomme le gain
  /// « gagné » et le remboursement SÉPARÉMENT : les confondre ferait payer un
  /// impôt sur une mise rendue.
  String get texteConfirmation {
    String montant(double? v) => v == null ? 'absent' : '${v.toStringAsFixed(2)} €';
    return 'Ticket ${idTicket.trim()}\n'
        'ANCIEN — gain gagné : ${montant(ancien.montantOfficielPmu)}, '
        'remboursement : ${montant(ancien.remboursementPmu)}\n'
        'NOUVEAU — gain gagné : ${montant(nouveau.montantOfficielPmu)}, '
        'remboursement : ${montant(nouveau.remboursementPmu)}\n'
        'Preuve : ${preuve.nature} — ${preuve.reference}\n'
        '${preuve.description}';
  }
}

/// Entrée de journal, IMMUABLE. Aucun champ n'est jamais réécrit.
class EntreeJournalRegularisation {
  final String idTicket;
  final DateTime horodatage;
  final EtatFinancierTicket avant;
  final EtatFinancierTicket apres;
  final PreuveOfficielleRegularisation preuve;
  final String confirmePar;

  /// Identifiant de l'annulation, si elle a eu lieu. `null` = non annulée.
  final bool annulee;

  /// ★ ARB-57.2 — L'ANNULATION A-T-ELLE ÉTÉ APPLIQUÉE AU TICKET ?
  ///
  /// ⚠️ DISTINCTION INDISPENSABLE, ET ELLE N'EST PAS COSMÉTIQUE.
  ///    `annulee = true` seul ne prouve RIEN sur le ticket : il ne dit que
  ///    « une annulation a été décidée ». Une interruption entre la décision et
  ///    l'écriture du ticket laisserait alors un journal qui affirme une
  ///    restauration qui n'a pas eu lieu — exactement le mensonge que le §2
  ///    interdit.
  ///
  ///    Ce champ n'est donc écrit à `true` qu'APRÈS confirmation de l'écriture
  ///    du ticket. Tant qu'il est `false`, l'entrée dit : « annulation
  ///    demandée, ticket pas (encore) restauré ».
  final bool annulationAppliquee;

  /// ★ ARB-57.2 — IDENTIFIANT D'OPÉRATION, durable et unique.
  ///
  /// ⚠️ POURQUOI IL EST NÉCESSAIRE : une régularisation s'écrit en DEUX temps
  ///    persistés (intention, puis ticket, puis finalisation). Sans clé de
  ///    corrélation, la finalisation ne pourrait pas désigner l'entrée qu'elle
  ///    achève — elle risquerait d'en achever une autre, ou de ne trouver
  ///    qu'une entrée « ressemblante » (même ticket, même montant) et de
  ///    déclarer réussie une opération différente.
  ///
  ///    La clé est GÉNÉRÉE par l'appelant (horloge + ticket), jamais dérivée
  ///    d'un contenu métier : deux opérations jumelles sur le même ticket
  ///    restent distinctes.
  final String idOperation;

  /// ★ ARB-57.2 — OÙ EN EST CETTE OPÉRATION (voir [StatutOperationJournal]).
  ///
  /// Une entrée dont le statut n'est ni `appliquee` ni `annulationAppliquee`
  /// désigne une opération INTERROMPUE : elle sera examinée au redémarrage.
  final StatutOperationJournal statut;

  const EntreeJournalRegularisation({
    required this.idTicket,
    required this.horodatage,
    required this.avant,
    required this.apres,
    required this.preuve,
    required this.confirmePar,
    this.annulee = false,
    this.annulationAppliquee = false,
    this.idOperation = '',
    this.statut = StatutOperationJournal.appliquee,
  });

  EntreeJournalRegularisation marquerAnnulee() => EntreeJournalRegularisation(
        idTicket: idTicket,
        horodatage: horodatage,
        avant: avant,
        apres: apres,
        preuve: preuve,
        confirmePar: confirmePar,
        annulee: true,
        annulationAppliquee: annulationAppliquee,
        idOperation: idOperation,
        statut: statut,
      );

  /// L'annulation est CONFIRMÉE sur le ticket.
  EntreeJournalRegularisation marquerAnnulationAppliquee() =>
      EntreeJournalRegularisation(
        idTicket: idTicket,
        horodatage: horodatage,
        avant: avant,
        apres: apres,
        preuve: preuve,
        confirmePar: confirmePar,
        annulee: annulee,
        annulationAppliquee: true,
        idOperation: idOperation,
        statut: StatutOperationJournal.annulationAppliquee,
      );

  // ── PERSISTANCE (régularisation manuelle — raccordement §4) ───────────────
  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': idTicket,
        'ts': horodatage.toIso8601String(),
        'avant': avant.toJson(),
        'apres': apres.toJson(),
        'preuve': preuve.toJson(),
        'par': confirmePar,
        'annulee': annulee,
        'annulApp': annulationAppliquee,
        'op': idOperation,
        'statut': statut.name,
      };

  /// Rend `null` plutôt que de fabriquer une entrée : un horodatage illisible
  /// ne permet pas de prouver l'ordre des opérations, et une entrée dont
  /// l'ordre est indémontrable ne doit pas entrer dans le journal.
  static EntreeJournalRegularisation? fromJson(Map<String, dynamic> j) {
    final ts = DateTime.tryParse((j['ts'] as String?) ?? '');
    if (ts == null) return null;
    final avant = j['avant'];
    final apres = j['apres'];
    final preuve = j['preuve'];
    if (avant is! Map || apres is! Map || preuve is! Map) return null;
    return EntreeJournalRegularisation(
      idTicket: (j['id'] as String?) ?? '',
      horodatage: ts,
      avant: EtatFinancierTicket.fromJson(Map<String, dynamic>.from(avant)),
      apres: EtatFinancierTicket.fromJson(Map<String, dynamic>.from(apres)),
      preuve: PreuveOfficielleRegularisation.fromJson(
          Map<String, dynamic>.from(preuve)),
      confirmePar: (j['par'] as String?) ?? '',
      annulee: j['annulee'] == true,
      // ⚠️ ABSENT = `false`. Une entrée écrite avant l'ajout de ce champ ne
      //    peut PAS prétendre que son annulation a été appliquée : on ne
      //    fabrique jamais une preuve d'écriture rétroactive.
      annulationAppliquee: j['annulApp'] == true,
      idOperation: (j['op'] as String?) ?? '',
      // ⚠️ ABSENT = `appliquee`. C'est la valeur SÛRE pour une entrée
      //    historique : elle a été écrite après une opération menée à son
      //    terme, sinon elle n'aurait pas existé sous cette forme.
      statut: StatutOperationJournal.values.firstWhere(
        (e) => e.name == (j['statut'] as String?),
        orElse: () => StatutOperationJournal.appliquee,
      ),
    );
  }
}

/// Journal des régularisations. Il ne fait que CONSERVER.
///
/// Une annulation n'efface JAMAIS l'entrée : elle en ajoute une seconde, et
/// marque la première comme annulée. L'historique complet reste lisible.
class JournalRegularisations {
  final List<EntreeJournalRegularisation> _entrees =
      <EntreeJournalRegularisation>[];

  List<EntreeJournalRegularisation> get entrees =>
      List<EntreeJournalRegularisation>.unmodifiable(_entrees);

  /// La dernière opération portant sur [idTicket], ou `null`.
  EntreeJournalRegularisation? dernierePour(String idTicket) {
    for (var i = _entrees.length - 1; i >= 0; i--) {
      if (_entrees[i].idTicket == idTicket.trim()) return _entrees[i];
    }
    return null;
  }

  void ajouter(EntreeJournalRegularisation e) => _entrees.add(e);

  /// Marque comme annulée la dernière entrée NON annulée de [idTicket].
  bool marquerAnnulee(String idTicket) {
    final cible = idTicket.trim();
    for (var i = _entrees.length - 1; i >= 0; i--) {
      if (_entrees[i].idTicket == cible) {
        if (_entrees[i].annulee) return false;
        _entrees[i] = _entrees[i].marquerAnnulee();
        return true;
      }
    }
    return false;
  }

  /// `true` si au moins une entrée porte sur [idTicket].
  bool contient(String idTicket) => dernierePour(idTicket) != null;

  // ── TRANSACTION : recherche et remplacement PAR IDENTIFIANT D'OPÉRATION ───
  //    L'identifiant est la SEULE clé qui désigne une opération sans ambiguïté.
  //    Ni le ticket ni le montant ne peuvent servir de clé : deux opérations
  //    jumelles sur le même ticket porteraient les mêmes.

  /// L'entrée d'identifiant [idOperation], ou `null`.
  EntreeJournalRegularisation? parIdOperation(String idOperation) {
    if (idOperation.isEmpty) return null;
    for (var i = _entrees.length - 1; i >= 0; i--) {
      if (_entrees[i].idOperation == idOperation) return _entrees[i];
    }
    return null;
  }

  /// Remplace l'entrée d'identifiant [idOperation] par [remplacement].
  ///
  /// Rend `false` si l'identifiant est introuvable : la finalisation ne
  /// « devine » jamais l'entrée qu'elle achève.
  bool remplacerParIdOperation(
      String idOperation, EntreeJournalRegularisation remplacement) {
    if (idOperation.isEmpty) return false;
    for (var i = _entrees.length - 1; i >= 0; i--) {
      if (_entrees[i].idOperation == idOperation) {
        _entrees[i] = remplacement;
        return true;
      }
    }
    return false;
  }

  /// Retire l'entrée d'identifiant [idOperation].
  ///
  /// ⚠️ USAGE STRICTEMENT LIMITÉ À L'ANNULATION D'UNE INTENTION NON PERSISTÉE.
  ///    Si la persistance de l'intention échoue, l'entrée n'existe QUE en
  ///    mémoire : la laisser ferait croire, dans cette session, à une
  ///    opération traçable qui n'existe pas sur le disque. Aucun autre appel
  ///    n'est légitime — une entrée persistée ne se retire jamais, elle
  ///    s'annule.
  bool retirerParIdOperation(String idOperation) {
    if (idOperation.isEmpty) return false;
    for (var i = _entrees.length - 1; i >= 0; i--) {
      if (_entrees[i].idOperation == idOperation) {
        _entrees.removeAt(i);
        return true;
      }
    }
    return false;
  }

  /// Les opérations INTERROMPUES : statut ni terminal, ni vierge d'intention.
  ///
  /// ⚠️ Ce sont elles — et elles SEULES — que le redémarrage doit examiner.
  ///    Une opération `appliquee` ou `annulationAppliquee` est terminée : la
  ///    réexaminer reviendrait à réappliquer une correction déjà faite.
  List<EntreeJournalRegularisation> operationsInterrompues() => <
      EntreeJournalRegularisation>[
        for (final e in _entrees)
          if (e.statut == StatutOperationJournal.intentionEnregistree ||
              e.statut == StatutOperationJournal.ticketEcrit ||
              e.statut == StatutOperationJournal.annulationDemandee)
            e
      ];

  // ── PERSISTANCE (régularisation manuelle — raccordement §4) ───────────────
  //    Le journal doit survivre au redémarrage : sans restauration, la
  //    réversibilité ne vivrait que le temps d'une session, et une
  //    régularisation deviendrait irréversible dès la fermeture de l'app.
  List<Map<String, dynamic>> toJson() =>
      <Map<String, dynamic>>[for (final e in _entrees) e.toJson()];

  /// Recharge le journal depuis un contenu persisté.
  ///
  /// ⚠️ Les entrées ILLISIBLES SONT IGNORÉES, jamais inventées : une entrée
  ///    dont l'horodatage ne se relit pas ne peut pas prouver l'ordre des
  ///    opérations, donc elle n'entre pas. Le nombre d'entrées ignorées est
  ///    rendu à l'appelant pour qu'il puisse le signaler — une restauration
  ///    partielle silencieuse serait un mensonge par omission.
  int restaurer(List<dynamic> brut) {
    var ignorees = 0;
    for (final item in brut) {
      if (item is! Map) {
        ignorees++;
        continue;
      }
      final e = EntreeJournalRegularisation.fromJson(
          Map<String, dynamic>.from(item));
      if (e == null) {
        ignorees++;
        continue;
      }
      _entrees.add(e);
    }
    return ignorees;
  }
}

/// Restauration : la fonction qui REVIENT en arrière.
///
/// Elle rend l'état ANTÉRIEUR tel qu'il a été journalisé. Elle ne tente aucune
/// reconstruction : si le journal n'a pas d'entrée, elle rend `null` et
/// l'appelant n'a aucune raison d'écrire quoi que ce soit.
EtatFinancierTicket? etatARestaurer({
  required JournalRegularisations journal,
  required String idTicket,
}) {
  final e = journal.dernierePour(idTicket);
  if (e == null) return null;
  return e.avant;
}

/// Applique une proposition, UNIQUEMENT avec une confirmation explicite.
///
/// Rend l'issue, et journalise la SEULE issue qui modifie quelque chose.
/// Cette fonction ne touche AUCUN apprentissage : ni poids, ni seuil, ni
/// calibration, ni ELO. Elle n'énumère aucun ticket : elle ne connaît que
/// celui qu'on lui passe.
IssueRegularisation appliquerRegularisation({
  required PropositionRegularisation proposition,
  required String? confirmePar,
  required JournalRegularisations journal,
  required DateTime horodatage,
}) {
  if (proposition.idTicket.trim().isEmpty) {
    return IssueRegularisation.refuseeTicketNonIdentifie;
  }
  if (!proposition.preuve.estComplete) {
    return IssueRegularisation.refuseePreuveIncomplete;
  }
  if (proposition.sansChangement) {
    return IssueRegularisation.sansChangement;
  }
  if ((confirmePar ?? '').trim().isEmpty) {
    // ⚠️ AUCUNE ÉCRITURE SANS CONFIRMATION NOMMÉE.
    return IssueRegularisation.refuseeSansConfirmation;
  }

  journal.ajouter(EntreeJournalRegularisation(
    idTicket: proposition.idTicket.trim(),
    horodatage: horodatage,
    avant: proposition.ancien,
    apres: proposition.nouveau,
    preuve: proposition.preuve,
    confirmePar: confirmePar!.trim(),
  ));
  return IssueRegularisation.appliquee;
}
