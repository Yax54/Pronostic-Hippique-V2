// ═══════════════════════════════════════════════════════════════════════════
//  G.52 — LA NOTIFICATION « UN RÉSULTAT OFFICIEL VIENT D'ÊTRE PERSISTÉ »
//
//  ── CE QUE CE FICHIER EST, ET CE QU'IL N'EST PAS ──────────────────────────
//
//  C'est un **fait établi**, rien de plus : « telle course (mois, clé) possède
//  désormais une arrivée officielle EFFECTIVEMENT ÉCRITE ». Il n'exprime :
//
//    · aucun jugement sur l'opportunité de déclencher quoi que ce soit ;
//    · aucune condition, aucun seuil, aucune cadence ;
//    · aucune dépendance au module mathématique de recalibration ;
//    · aucune exécution de calcul.
//
//  Il existe pour une seule raison mesurée : L0 (`ArriveeOfficielleService`) et
//  L1 (`ResultatOfficielRepository`) sont les DEUX seuls endroits du dépôt où
//  une arrivée officielle devient durable. Le service de recalibration est, par
//  arbitrage, l'UNIQUE propriétaire du déclenchement, de ses conditions et de
//  son exécution — il lui faut donc un moyen d'apprendre le fait sans que L0/L1
//  n'aient à le connaître.
//
//  ── POURQUOI UN SEUL LISTENER NOMMÉ, ET NON UNE LISTE ────────────────────
//
//  Une liste de rappels rendrait possible une double inscription silencieuse
//  (deux abonnés pour un seul fait) : exactement la redondance que les
//  protections du raccordement interdisent. Un seul emplacement, affecté une
//  fois, rend la double inscription IMPOSSIBLE par construction. `null` est
//  l'état normal tant que l'amorçage n'a pas eu lieu : la publication ne fait
//  alors RIEN, et l'écriture officielle n'en dépend jamais.
//
//  ── CE QUE LA PUBLICATION GARANTIT À L'APPELANT ───────────────────────────
//
//  `publierResultatOfficielPersiste` ne lève JAMAIS et ne rend jamais de Future.
//  Le rappel est invoqué de façon SYNCHRONE, dans un `try/catch` : une panne du
//  rappel (ou de ce qu'il déclenche plus tard) ne peut pas altérer le résultat
//  de l'écriture officielle. C'est une exigence explicite du raccordement :
//  « aucune modification du résultat de l'écriture officielle si la recalibration
//  échoue ».
//
//  ⚠️ Ce fichier n'importe NI `recalibration_dynamique.dart`, NI
//     `service_recalibration_dynamique.dart`, NI `recalibration_dynamique_store`.
//     Cette absence est une propriété vérifiée par test, pas une intention.
// ═══════════════════════════════════════════════════════════════════════════

/// Un résultat officiel **effectivement persisté**.
///
/// Le triplet est celui de `IdentiteCoursePmu` : `mois` (AAAAMM) et `courseKey`
/// (clé de course PMU). Aucune date n'est fabriquée, aucun numéro n'est ajouté :
/// la notification transporte EXACTEMENT ce que l'écriture vient de confirmer.
class ResultatOfficielPersiste {
  const ResultatOfficielPersiste({
    required this.mois,
    required this.courseKey,
    required this.source,
  });

  /// Le mois de shard réellement écrit (`AAAAMM`).
  final String mois;

  /// La clé de la course réellement écrite.
  final String courseKey;

  /// La couche qui a confirmé l'écriture : `'L0'` ou `'L1'`.
  ///
  /// Ce champ n'ordonne rien et aucun abonné ne doit s'en servir pour décider :
  /// il existe pour que le fait publié reste **traçable** (une même course peut
  /// être publiée deux fois, une fois par couche — la déduplication appartient
  /// à l'abonné, pas à la publication).
  final String source;

  @override
  String toString() => 'ResultatOfficielPersiste($source $mois/$courseKey)';
}

/// Le rappel unique. `null` ⇒ personne n'écoute, la publication est inerte.
typedef EcouteurResultatOfficielPersiste = void Function(
    ResultatOfficielPersiste fait);

/// Emplacement unique de l'écouteur.
EcouteurResultatOfficielPersiste? _ecouteurResultatOfficielPersiste;

/// Installe l'écouteur. **Remplace** l'éventuel précédent : il n'existe jamais
/// deux abonnés à la fois. Appelé à l'amorçage, une fois par processus.
set surResultatOfficielPersiste(EcouteurResultatOfficielPersiste? ecouteur) {
  _ecouteurResultatOfficielPersiste = ecouteur;
}

/// Lit l'écouteur courant (diagnostic, tests). `null` ⇒ publication inerte.
EcouteurResultatOfficielPersiste? get ecouteurResultatOfficielPersiste =>
    _ecouteurResultatOfficielPersiste;

/// Publie le fait : « ce résultat officiel vient d'être écrit ».
///
/// **Ne lève jamais.** Toute exception de l'écouteur est absorbée ici : la
/// persistance officielle ne doit pas dépendre de ce qu'un abonné fait de
/// l'information. Aucune valeur de retour : l'appelant n'a rien à en attendre.
void publierResultatOfficielPersiste({
  required String mois,
  required String courseKey,
  required String source,
}) {
  final EcouteurResultatOfficielPersiste? e = _ecouteurResultatOfficielPersiste;
  if (e == null) return;
  try {
    e(ResultatOfficielPersiste(
      mois: mois,
      courseKey: courseKey,
      source: source,
    ));
  } catch (_) {
    // Volontairement muet : le fait est DÉJÀ établi et écrit sur le disque.
    // Un abonné défaillant ne peut ni l'annuler, ni le transformer en échec.
  }
}
