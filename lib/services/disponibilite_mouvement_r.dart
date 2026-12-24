// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT 24/12/2026 — CONSTAT A14
//  DISPONIBILITÉ ET PROVENANCE DE LA VALEUR DU CRITÈRE R (MOUVEMENT DE COTE)
//
//  ── LE DÉFAUT MESURÉ ─────────────────────────────────────────────────────
//
//  La valeur 50,0 servait SIMULTANÉMENT à désigner :
//    · une observation RÉELLEMENT MESURÉE et stable
//      (`MouvementCote.scoreIA`, branche `return 50.0; // Stable`,
//      variation dans ]−10 %, +10 % [) ;
//    · une valeur de REMPLACEMENT : hors fenêtre d'activation de R
//      (`ia_pronostic_engine.dart`, `p.scoreMouvementCote = 50.0`) ;
//    · une donnée ABSENTE : `scoreCritereR()` rend `null` quand aucune
//      preuve n'existe (dont le cas de l'isolate où `_mouvements` est vide).
//
//  Conséquences mesurées avant correction :
//    · `ZtPartant.labelMouvementCote` rendait `null` pour 50,0 ⇒ un mouvement
//      STABLE authentiquement mesuré était présenté comme ABSENT
//      (« hors fenêtre ») ;
//    · la fiche cheval (`fiche_cheval_screen.dart`, `'Mouv. cote'`) affichait
//      50 comme une note de critère, sans dire s'il s'agissait d'une
//      observation ou d'un substitut ;
//    · aucun champ ne distinguait ces trois origines — exactement le défaut
//      que RM-05-a1 avait corrigé pour la COTE (`coteAdmissibilite`,
//      `coteProvenance`) mais qui restait ouvert pour son critère dérivé.
//
//  ── CE QUE CE MODULE FAIT, ET CE QU'IL NE FAIT PAS ──────────────────────
//
//  Il DÉCLARE l'origine de la valeur. Il ne modifie :
//    · ni le barème `MouvementCote.scoreIA` ;
//    · ni le poids du critère R (`mouvCote`, table brute 0,06 / poids effectif
//      selon la discipline) ;
//    · ni la formule composite des 19 critères ;
//    · ni la fenêtre d'activation de 30 min (`estDansFenetre`) ;
//    · ni `scoreCritereR` (qui ne filtre pas par horodatage — comportement
//      historique conservé, cf. contre-épreuve H1 d'ARB-51) ;
//    · ni les sept seuils D4 ;
//    · AUCUNE valeur numérique n'est changée : 50,0 reste 50,0 dans le calcul.
//
//  Aucune valeur n'est inventée : quand l'origine ne peut pas être établie,
//  le champ reste `null` — et les consommateurs doivent alors retomber sur le
//  comportement historique, sans conclure.
//
//  ⚠️ Ce module n'importe RIEN (comme `admissibilite_cote_pmu.dart`) : les
//     modèles de partant peuvent le porter sans tirer aucun service.
// ═══════════════════════════════════════════════════════════════════════════

/// Origine de la valeur portée par `ZtPartant.scoreMouvementCote`.
///
/// Cinq états, et rien d'autre : chacun correspond à l'une des cinq questions
/// que le constat A14 impose de ne plus confondre.
enum DisponibiliteMouvementR {
  /// Observation authentique : un mouvement a été mesuré et sa variation sort
  /// du palier « stable » (score ≠ 50,0).
  observee,

  /// Valeur neutre RÉELLEMENT CALCULÉE : un mouvement a été mesuré, sa
  /// variation est dans ]−10 %, +10 % [, et le barème rend 50,0 (« Stable »).
  /// C'est une OBSERVATION, pas une absence.
  neutreCalculee,

  /// Valeur de REMPLACEMENT : aucune observation n'est utilisée parce que la
  /// fenêtre d'activation du critère R (30 min avant le départ) est fermée.
  /// La neutralité 50,0 est une décision de politique, pas une mesure.
  substitutNeutre,

  /// DONNÉE ABSENTE : aucune preuve de mouvement n'est retenue pour ce
  /// partant (cache vide, isolate sans mouvements transportés, etc.).
  absente,

  /// Preuve EXISTANTE mais TEMPORELLEMENT INADMISSIBLE : elle a été acquise
  /// après la limite du pronostic verrouillé (T−10). Elle est déclarée comme
  /// telle — « ne jamais présenter la donnée comme admissible » (ARB-51 §3).
  ///
  /// ⚠️ La valeur numérique reste celle du comportement historique : ce
  ///    constat ne modifie AUCUNE fenêtre temporelle validée.
  temporellementInadmissible,
}

/// La valeur portée est-elle une OBSERVATION (mesurée, stable ou non) ?
///
/// `false` pour un substitut, une absence ou une preuve hors délai : ces
/// trois cas ne doivent être ni affichés ni présentés comme un critère mesuré.
bool estObservationMouvementR(DisponibiliteMouvementR? d) =>
    d == DisponibiliteMouvementR.observee ||
    d == DisponibiliteMouvementR.neutreCalculee;

/// Libellé lisible, pour les diagnostics et les écrans qui doivent dire
/// l'origine plutôt que la cacher.
String libelleDisponibiliteMouvementR(DisponibiliteMouvementR? d) {
  switch (d) {
    case DisponibiliteMouvementR.observee:
      return 'observation';
    case DisponibiliteMouvementR.neutreCalculee:
      return 'observation (stable)';
    case DisponibiliteMouvementR.substitutNeutre:
      return 'hors fenêtre';
    case DisponibiliteMouvementR.absente:
      return 'données insuffisantes';
    case DisponibiliteMouvementR.temporellementInadmissible:
      return 'hors délai (T−10)';
    case null:
      return 'origine non déclarée';
  }
}
