// ═══════════════════════════════════════════════════════════════════════════
//  ★ BLOC 3 / LOT 6 — A38 : ISSUE NOMMÉE D'UNE MIGRATION DE DÉMARRAGE
//
//  ── LE DÉFAUT QUE CE TYPE REND IMPOSSIBLE ─────────────────────────────────
//
//  Les quatre migrations one-shot du démarrage rendaient `Future<void>` et
//  étaient appelées avec `.ignore()` : `main.dart` ne pouvait ni savoir si
//  elles avaient abouti, ni attendre. Un drapeau posé sur un dépôt incomplet
//  rendait la migration « terminée » pour toujours.
//
//  Un `bool` ne suffirait PAS à corriger cela : il confondrait
//      · « déjà fait »           (rien à refaire, la relire suffit)
//      · « fait maintenant »     (écriture acceptée par le magasin)
//      · « réellement vide »     (lecture réussie, rien à migrer)
//      · « refusé »              (magasin ou coordination : à rejouer)
//      · « échoué »              (erreur réelle : à rejouer)
//  Ces cinq faits appellent des décisions DIFFÉRENTES, et §2.3 exige que les
//  mesures soient distinguables. Seuls les trois premiers autorisent à poser
//  le drapeau historique de la migration.
//
//  ⚠️ AUCUNE RÈGLE MÉTIER N'EST TOUCHÉE : les clés de migration restent
//     exactement les mêmes, les formules et les filtres aussi. Ce fichier ne
//     décrit que le COMPTE-RENDU.
// ═══════════════════════════════════════════════════════════════════════════
library;

/// État constaté d'une migration de démarrage.
enum EtatMigrationDemarrage {
  /// La clé de migration était déjà posée ET relue sur le magasin : rien à
  /// refaire. Ce n'est pas un succès neuf, mais ce n'est pas un échec.
  dejaTerminee,

  /// Le travail a eu lieu, l'écriture a été ACCEPTÉE par le magasin et la
  /// relecture pertinente le confirme.
  terminee,

  /// La lecture a RÉUSSI et il n'y avait rien à migrer (historique
  /// réellement vide). Distinct d'une lecture qui n'a pas abouti.
  vide,

  /// Refus : période de restauration ouverte (coordination) OU écriture
  /// refusée par le magasin (`setXxx` → `false`, ou exception du magasin).
  /// Le drapeau NE DOIT PAS avoir été posé : la migration reste à rejouer.
  refusee,

  /// Échec réel : lecture impossible, fournisseur indisponible, exception
  /// inattendue. Le drapeau NE DOIT PAS avoir été posé.
  echec,
}

/// Compte-rendu d'une migration de démarrage.
///
/// [aReussi] est la seule question que `main.dart` pose : « la migration
/// est-elle réellement terminée (ou l'était-elle déjà / n'y avait-il rien à
/// faire) ? ». Tout le reste est du diagnostic.
class ResultatMigrationDemarrage {
  const ResultatMigrationDemarrage({
    required this.nom,
    required this.etat,
    this.ecrituresConfirmees = 0,
    this.relecture = 0,
    this.detail,
  });

  /// Nom lisible de la migration, pour les journaux et les preuves.
  final String nom;

  final EtatMigrationDemarrage etat;

  /// Nombre d'écritures ACCEPTÉES par le magasin pendant cette migration.
  final int ecrituresConfirmees;

  /// Résultat de la relecture pertinente (0 si aucune n'était applicable).
  final int relecture;

  /// Précision libre (cause d'un refus, d'un échec, motif de l'état).
  final String? detail;

  /// Vrai pour les trois états qui autorisent la life-cycle de démarrage à
  /// considérer la migration comme ACHEVÉE : déjà là, terminée, ou vide.
  bool get aReussi =>
      etat == EtatMigrationDemarrage.dejaTerminee ||
      etat == EtatMigrationDemarrage.terminee ||
      etat == EtatMigrationDemarrage.vide;

  /// Vrai si le drapeau historique de migration a pu être posé / était posé.
  bool get drapeauConsomme =>
      etat == EtatMigrationDemarrage.dejaTerminee ||
      etat == EtatMigrationDemarrage.terminee ||
      etat == EtatMigrationDemarrage.vide;

  @override
  String toString() => 'ResultatMigrationDemarrage($nom, ${etat.name}, '
      'ecritures=$ecrituresConfirmees, relecture=$relecture'
      '${detail == null ? '' : ', $detail'})';
}
