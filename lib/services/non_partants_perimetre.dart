// ═══════════════════════════════════════════════════════════════════════════
//  ARB-A6 bis — NON-PARTANTS : OBSERVATION VALIDE OU NON
//
//  ── LE DÉFAUT ────────────────────────────────────────────────────────────
//  Un non-partant figure dans le programme PMU mais ne court pas. S'il entre
//  dans un dénominateur d'apprentissage comme « échec prédictif », il PUNIT
//  l'IA pour une course qui n'a pas eu lieu. Corollaire symétrique : s'il en
//  est retiré sans discernement, on perd la trace d'un pronostic authentique.
//
//  La consigne est précise et double :
//    · « Excluez les non-partants des populations d'apprentissage pour
//      lesquelles ils ne constituent pas une observation valide » ;
//    · « Ne transformez pas automatiquement un favori non-partant en échec
//      prédictif » ;
//    · « Distinguez les statistiques sportives, les verdicts de pronostics,
//      les remboursements et les résultats financiers ».
//
//  ── CE QUE CE MODULE FAIT ────────────────────────────────────────────────
//  Il ne décide RIEN et n'écrit RIEN. Il nomme quatre familles d'usage et dit,
//  pour chacune, si un non-partant y constitue une observation valide. C'est
//  la distinction que la consigne exige, rendue explicite et testable plutôt
//  que dispersée dans six fichiers.
//
//  ⚠️ PROSPECTIF : la constante [kArbA6bisActif] est à `false`. Tant qu'elle
//     l'est, aucun dénominateur n'est modifié. Activer consiste à la passer à
//     `true` dans un commit dédié, avec sauvegarde — et les effectifs
//     historiques restent intacts, car les compteurs déjà écrits ne sont
//     jamais recalculés.
// ═══════════════════════════════════════════════════════════════════════════

/// Correction ARB-A6 bis activée ? `false` = aucun dénominateur modifié.
const bool kArbA6bisActif = false;

/// Les quatre familles d'usage, à ne PAS confondre (exigence explicite).
enum UsageObservation {
  /// Statistiques SPORTIVES : ce que le cheval a fait en course.
  /// Un non-partant n'a rien fait : ce n'est pas une observation.
  statistiqueSportive,

  /// VERDICT DE PRONOSTIC : l'IA avait-elle vu juste ?
  /// Un non-partant n'a pas couru : le pronostic n'est ni vérifié ni infirmé.
  /// Ce n'est donc PAS un échec — c'est une absence de verdict.
  verdictPronostic,

  /// REMBOURSEMENT : le ticket est-il remboursé ?
  /// Oui, généralement, et ce n'est PAS une performance de l'IA : c'est une
  /// opération financière de l'opérateur.
  remboursement,

  /// RÉSULTAT FINANCIER : gain ou perte nette.
  /// Un remboursement n'est ni un gain ni une perte : il est neutre.
  resultatFinancier,
}

/// Un non-partant constitue-t-il une observation VALIDE pour cet usage ?
///
/// Rend `false` pour les deux usages où il fausserait la mesure, et `true`
/// pour les deux usages où il a un sens propre (il a bien été remboursé, et
/// le résultat financier de ce remboursement est nul, ce qui est une
/// information réelle).
bool nonPartantEstObservationValide(UsageObservation usage) {
  switch (usage) {
    case UsageObservation.statistiqueSportive:
      return false;
    case UsageObservation.verdictPronostic:
      return false;
    case UsageObservation.remboursement:
      return true;
    case UsageObservation.resultatFinancier:
      return true;
  }
}

/// Ce non-partant doit-il entrer dans le dénominateur d'apprentissage ?
///
/// ⚠️ Tant que [kArbA6bisActif] vaut `false`, la fonction rend `true` : le
///    comportement historique est STRICTEMENT conservé, y compris son défaut.
///    C'est une exigence de méthode — une bascule désactivée doit être un
///    no-op strict, sinon elle prétend ne rien faire en modifiant tout.
bool compteDansDenominateurApprentissage({
  required bool estNonPartant,
  required UsageObservation usage,
  bool? actif,
}) {
  final bool on = actif ?? kArbA6bisActif;
  if (!on) return true; // comportement historique, défaut compris
  if (!estNonPartant) return true; // un partant est toujours une observation
  return nonPartantEstObservationValide(usage);
}

/// Ce non-partant est-il un ÉCHEC prédictif ?
///
/// ⚠️ Jamais. Un non-partant n'a pas couru : on ne peut pas lui attribuer un
///    échec. Rend `false` dans tous les cas — c'est la seule réponse
///    défendable, et c'est exactement ce que la consigne interdit de faire.
bool estEchecPredictif({required bool estNonPartant}) => false == estNonPartant;

/// Effet du non-partant sur le RÉSULTAT FINANCIER, en euros.
///
/// Un remboursement rend la mise : l'effet net est NUL, pas négatif. Rendre
/// `-mise` serait compter une perte qui n'a pas eu lieu.
double effetFinancierNonPartant({required double mise}) => 0.0;

/// Description lisible, pour les diagnostics et la documentation.
String libelleUsage(UsageObservation u) {
  switch (u) {
    case UsageObservation.statistiqueSportive:
      return 'statistique sportive';
    case UsageObservation.verdictPronostic:
      return 'verdict de pronostic';
    case UsageObservation.remboursement:
      return 'remboursement';
    case UsageObservation.resultatFinancier:
      return 'résultat financier';
  }
}
