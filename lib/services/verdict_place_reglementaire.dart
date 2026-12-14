// ═══════════════════════════════════════════════════════════════════════════
//  ARB-57 — VERDICT RÉGLEMENTAIRE DES PARIS « PLACÉ »
//
//  ── LE DÉFAUT CORRIGÉ ────────────────────────────────────────────────────
//  Le code historique jugeait un pari placé par `rang <= 3`, EN DUR, quelle
//  que soit la taille du champ. Or le règlement PMU n'accorde pas trois places
//  dans un champ de 4 à 7 partants : il en accorde DEUX. Un cheval 3ᵉ sur six
//  partants n'est donc PAS payé au Simple Placé, et le code le comptait
//  pourtant comme un succès. Conséquence mesurée par la recherche (§11) :
//  le taux de réussite « placé » est SURESTIMÉ, donc l'apprentissage apprend
//  sur un verdict gonflé.
//
//  ── LA RÈGLE APPLIQUÉE (règlement PMU, Simple Placé) ─────────────────────
//    · 4 à 7 inscrits  → 2 places payées ;
//    · 8 inscrits et + → 3 places payées ;
//    · moins de 4 partants → pari non proposé, donc AUCUN verdict.
//
//  ── TROIS ÉTATS, JAMAIS DEUX ─────────────────────────────────────────────
//  `paye` / `nonPaye` / `indetermine`. Un verdict indéterminé n'est NI une
//  réussite NI un échec : il est EXCLU des dénominateurs d'apprentissage.
//  C'est la doctrine ARB-51 §3 appliquée au verdict : on ne déclare pas
//  admissible ce qu'on ne peut pas établir.
//
//  ── PROSPECTIF, JAMAIS RÉTROACTIF ────────────────────────────────────────
//  La date de rupture est portée par la constante [kArb57DateRupture]. Toute
//  observation antérieure garde son verdict historique : aucune connaissance
//  n'est recalculée. Le module est PUR : il ne lit aucune horloge, ne décide
//  d'aucune date, n'écrit rien. C'est l'appelant qui dit à quelle date
//  l'observation se rattache.
// ═══════════════════════════════════════════════════════════════════════════

/// Verdict d'un pari placé. Trois états, jamais deux.
enum VerdictPlaceReglementaire {
  /// Le cheval est dans les places réellement payées.
  paye,

  /// Le cheval est arrivé au-delà des places payées.
  nonPaye,

  /// Les données nécessaires manquent : AUCUN verdict. Ni réussite, ni échec.
  indetermine,
}

/// Date de rupture d'ARB-57 : les observations ANTÉRIEURES à cet instant
/// conservent leur verdict historique. `null` = correction non encore activée
/// (état par défaut, tant que la validation n'a pas eu lieu).
///
/// ⚠️ Tant que cette constante vaut `null`, [verdictPlace] n'est JAMAIS
///    appelé pour décider : les appelants restent sur l'ancienne règle. Le
///    module est PRÊT, pas ACTIVÉ. Activer consiste à renseigner une date,
///    dans un commit dédié, avec sauvegarde préalable.
const DateTime? kArb57DateRupture = null;

/// Nombre de places réellement payées au Simple Placé, selon le nombre
/// d'INSCRITS (et non de partants : un non-partant ne réduit pas le nombre de
/// places, le règlement porte sur les inscrits).
///
/// Rend `null` quand le nombre d'inscrits est inconnu ou inférieur à 4 : dans
/// ce cas aucun verdict ne peut être rendu — on ne devine pas.
int? placesPayeesSimplePlace(int? nbInscrits) {
  if (nbInscrits == null) return null;
  if (nbInscrits < 4) return null;
  return nbInscrits >= 8 ? 3 : 2;
}

/// Verdict réglementaire pour un cheval, à partir de son rang d'arrivée.
///
/// [rang] : rang officiel du cheval. `null` ou `<= 0` = absent de l'arrivée
/// (donc perdant), SAUF si le cheval est non-partant — que l'appelant doit
/// avoir écarté AVANT d'appeler, car un non-partant n'est pas un échec.
///
/// [nbInscrits] : nombre d'inscrits à l'épreuve. `null` ⇒ indéterminé.
///
/// [nbPartantsAnalyses] : nombre de partants effectivement analysés. Sert de
/// borne INFÉRIEURE au nombre d'inscrits quand celui-ci manque : les inscrits
/// sont au moins aussi nombreux que les partants analysés. Si cette borne
/// suffit à garantir 3 places (≥ 8), le verdict est rendu ; sinon il est
/// indéterminé. On ne suppose jamais l'effectif le plus favorable.
///
/// [dateObservation] et [dateRupture] : la correction est PROSPECTIVE. Si
/// l'observation précède la rupture, ou si la rupture n'est pas fixée, la
/// fonction rend `null` et l'appelant DOIT garder sa règle historique.
VerdictPlaceReglementaire? verdictPlace({
  required int? rang,
  required int? nbInscrits,
  required int nbPartantsAnalyses,
  required DateTime dateObservation,
  DateTime? dateRupture,
}) {
  final DateTime? rupture = dateRupture ?? kArb57DateRupture;
  // ── 1. Correction non activée, ou observation antérieure : AUCUN verdict
  //    nouveau. On ne réécrit pas le passé.
  if (rupture == null) return null;
  if (dateObservation.isBefore(rupture)) return null;

  // ── 2. Nombre de places payées.
  int? places = placesPayeesSimplePlace(nbInscrits);
  if (places == null && nbInscrits == null && nbPartantsAnalyses >= 8) {
    // Les inscrits sont au moins aussi nombreux que les partants analysés :
    // à 8 partants analysés, il y a forcément au moins 8 inscrits, donc
    // 3 places. Le verdict est déterminé SANS deviner l'effectif exact.
    places = 3;
  }

  // ── 3. Sans nombre de places, aucun verdict — et surtout pas un repli sur
  //    « rang ≤ 3 », qui serait exactement le défaut qu'on corrige.
  if (places == null) return VerdictPlaceReglementaire.indetermine;

  // ── 4. Le cheval est-il dans les places ?
  if (rang == null || rang <= 0) return VerdictPlaceReglementaire.nonPaye;
  return rang <= places
      ? VerdictPlaceReglementaire.paye
      : VerdictPlaceReglementaire.nonPaye;
}

/// Ce verdict compte-t-il dans un dénominateur d'apprentissage ?
///
/// ⚠️ Un verdict INDÉTERMINÉ ne compte NI comme réussite NI comme échec. Il
///    est exclu des deux. C'est l'exigence explicite de la consigne.
bool verdictComptabilisable(VerdictPlaceReglementaire? v) =>
    v == VerdictPlaceReglementaire.paye || v == VerdictPlaceReglementaire.nonPaye;

/// Ce verdict constitue-t-il une réussite ? `false` pour `indetermine` — on
/// n'accorde pas une réussite par défaut.
bool verdictEstReussite(VerdictPlaceReglementaire? v) =>
    v == VerdictPlaceReglementaire.paye;

/// Description lisible, pour les diagnostics et l'affichage expert.
String libelleVerdictPlace(VerdictPlaceReglementaire v) {
  switch (v) {
    case VerdictPlaceReglementaire.paye:
      return 'payé';
    case VerdictPlaceReglementaire.nonPaye:
      return 'non payé';
    case VerdictPlaceReglementaire.indetermine:
      return 'indéterminé (données insuffisantes)';
  }
}
