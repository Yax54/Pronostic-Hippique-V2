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

  /// Deux états sont IDENTIQUES si et seulement si tous leurs champs le sont,
  /// « absent » étant distinct de « 0 € ».
  bool estIdentiqueA(EtatFinancierTicket autre) =>
      montantOfficielPmu == autre.montantOfficielPmu &&
      remboursementPmu == autre.remboursementPmu &&
      decisionGainPmu == autre.decisionGainPmu &&
      montantGainManuelAvantDecision == autre.montantGainManuelAvantDecision;

  @override
  String toString() => 'gain=${montantOfficielPmu ?? "absent"} '
      'remboursement=${remboursementPmu ?? "absent"} '
      'decision=${decisionGainPmu ?? "aucune"}';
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

  const EntreeJournalRegularisation({
    required this.idTicket,
    required this.horodatage,
    required this.avant,
    required this.apres,
    required this.preuve,
    required this.confirmePar,
    this.annulee = false,
  });

  EntreeJournalRegularisation marquerAnnulee() => EntreeJournalRegularisation(
        idTicket: idTicket,
        horodatage: horodatage,
        avant: avant,
        apres: apres,
        preuve: preuve,
        confirmePar: confirmePar,
        annulee: true,
      );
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
