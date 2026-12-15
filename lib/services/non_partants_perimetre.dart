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
//  ⚠️ ACTIVÉE LE 2026-12-14, APRÈS RACCORDEMENT EFFECTIF.
//
//     L'ORDRE A ÉTÉ RESPECTÉ, ET C'EST LA CONDITION DE VALIDITÉ :
//       1. le champ `statutFavoriOfficiel` est désormais RÉELLEMENT ÉCRIT à
//          l'enregistrement d'un résultat, depuis les statuts officiels
//          conservés et pour le SEUL cheval désigné par le pronostic ;
//       2. l'effectif réglementaire authentique est transmis par les quatre
//          voies d'enregistrement ;
//       3. la garde est ensuite ACTIVÉE.
//
//     Activer avant d'alimenter aurait produit une correction sans effet
//     observable : la garde n'aurait jamais vu de non-partant, et l'activation
//     n'aurait été qu'une déclaration.
//
//     ⚠️ La constante est CONSERVÉE comme point de vérité unique, mais elle
//        n'est plus une bascule de migration : il n'existe aucun état
//        historique à requalifier (installation neuve), donc aucune date de
//        rupture, aucune version méthodologique, aucun rejeu rétroactif.
//        Un non-partant n'a jamais été compté avant cette activation ; les
//        compteurs déjà écrits ne sont pas recalculés.
// ═══════════════════════════════════════════════════════════════════════════

/// Correction ARB-A6 bis appliquée ? `true` depuis le raccordement effectif.
///
/// Ce n'est PAS une bascule de migration : aucun historique n'est requalifié,
/// rien n'est recalculé rétroactivement. C'est le point de vérité unique de la
/// règle « un non-partant n'est pas une observation ».
const bool kArbA6bisActif = true;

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
/// Avec [kArbA6bisActif] à `true`, la réponse est celle de
/// [nonPartantEstObservationValide] : `false` pour une statistique sportive ou
/// un verdict de pronostic, `true` pour un remboursement ou un résultat
/// financier.
///
/// [actif] reste accepté pour que les témoins puissent démontrer, sur la même
/// fonction, ce que faisait le comportement d'avant l'activation. Ce n'est pas
/// une bascule de production : aucun appelant de production ne le passe.
bool compteDansDenominateurApprentissage({
  required bool estNonPartant,
  required UsageObservation usage,
  bool? actif,
}) {
  final bool on = actif ?? kArbA6bisActif;
  if (!on) return true; // comportement d'avant l'activation, défaut compris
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

/// Ce type de pari ne porte-t-il qu'UN SEUL cheval ?
///
/// ⚠️ QUESTION DÉCISIVE POUR L'ABSTENTION. Pour un pari à UN cheval (Simple
///    Gagnant, Simple Placé, Gagnant+Placé), si ce cheval est non-partant, le
///    pari tout entier n'a pas d'objet : il n'y a pas de verdict à rendre.
///    Pour un pari à PLUSIEURS chevaux (Couplé, Tiercé, Quarté+, Quinté+…),
///    les autres chevaux ont couru : **le pari conserve un verdict propre**, et
///    l'abstention du favori ne doit PAS annuler ce verdict.
///
///     Confondre les deux ferait disparaître de vraies réussites et de vraies
///     pertes du dénominateur d'apprentissage : un quinté gagnant avec un
///     favori non-partant serait effacé de la mesure.
///
/// Table FERMÉE, alignée sur `tailleCombinaisonAttendue` du moteur B-0 (les
/// trois types à 1 cheval). Un type inconnu rend `false` : on n'efface pas un
/// verdict par défaut — c'est le choix conservateur.
bool typePariPorteUnSeulCheval(String typePari) {
  switch (typePari.trim()) {
    case 'Simple Gagnant':
    case 'Simple Placé':
    case 'Gagnant+Placé':
      return true;
    default:
      return false;
  }
}

/// Le statut officiel BRUT désigne-t-il un cheval qui n'a pas pris le départ ?
///
/// SOURCE UNIQUE de cette lecture. Elle était dupliquée à l'identique dans le
/// service de mémoire et dans l'écran de performance : deux tables de libellés
/// qui pouvaient diverger silencieusement. Elles appellent désormais celle-ci.
///
/// ⚠️ `null`, chaîne vide ou statut non reconnu ⇒ `false`. Ce `false` signifie
///    « rien ne prouve un non-partant », JAMAIS « le cheval a couru » : la
///    distinction est portée par les appelants, qui ne convertissent un `null`
///    ni en réussite ni en échec.
///
/// ⚠️ Un cheval DISQUALIFIÉ ou ARRÊTÉ n'est PAS un non-partant : il a couru,
///    son pari n'est pas remboursé du seul fait de la disqualification. Les
///    confondre inventerait un remboursement.
bool estStatutNonPartant(String? statutBrut) {
  final String s = (statutBrut ?? '').trim().toUpperCase();
  if (s.isEmpty) return false;
  switch (s) {
    case 'NON_PARTANT':
    case 'NONPARTANT':
    case 'RETRAIT':
      return true;
    default:
      return false;
  }
}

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
