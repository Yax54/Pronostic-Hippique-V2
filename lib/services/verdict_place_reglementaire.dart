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
//  ── APPLIQUÉE DÈS LE PREMIER PRONOSTIC, SANS DATE DE RUPTURE ─────────────
//  ★ Rectification du 14/12/2026 : l'installation repart NEUVE. Il n'existe
//  donc aucun historique antérieur à préserver, et AUCUNE date de rupture
//  n'a d'objet. La règle corrigée s'applique dès le premier verdict rendu.
//
//  Ce qui a été supprimé, et pourquoi :
//    · `kArb57DateRupture` — une date fixe comparée à la date d'observation.
//      Elle n'était sûre que parce qu'elle tombait après tout le corpus
//      existant : sa seule fonction était de rendre la correction inerte sur
//      un historique qu'une installation neuve ne possédera jamais. C'était
//      une date de rupture ARTIFICIELLE, exactement ce que la consigne
//      interdit de conserver.
//    · le paramètre `dateRupture` qui permettait à un appelant — et à un test —
//      de simuler une date de bascule.
//
//  Ce qui est PRÉSERVÉ : le module reste PUR. Il ne lit aucune horloge, ne
//  décide d'aucune date, n'écrit rien. `dateObservation` est conservée comme
//  paramètre documentaire de l'appelant mais ne conditionne plus le verdict.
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
/// [dateObservation] : conservée pour la traçabilité de l'appelant. Elle ne
/// conditionne PLUS le verdict : la règle corrigée s'applique dès le premier
/// pronostic d'une installation neuve (plus aucune date de rupture).
VerdictPlaceReglementaire verdictPlace({
  required int? rang,
  required int? nbInscrits,
  required int nbPartantsAnalyses,
  required DateTime dateObservation,
}) {
  // ── 1. Nombre de places payées.
  int? places = placesPayeesSimplePlace(nbInscrits);
  if (places == null && nbInscrits == null && nbPartantsAnalyses >= 8) {
    // Les inscrits sont au moins aussi nombreux que les partants analysés :
    // à 8 partants analysés, il y a forcément au moins 8 inscrits, donc
    // 3 places. Le verdict est déterminé SANS deviner l'effectif exact.
    places = 3;
  }

  // ── 2. Sans nombre de places, aucun verdict — et surtout pas un repli sur
  //    « rang ≤ 3 », qui serait exactement le défaut qu'on corrige.
  if (places == null) return VerdictPlaceReglementaire.indetermine;

  // ── 3. Le cheval est-il dans les places ?
  if (rang == null || rang <= 0) return VerdictPlaceReglementaire.nonPaye;
  return rang <= places
      ? VerdictPlaceReglementaire.paye
      : VerdictPlaceReglementaire.nonPaye;
}

/// Variante SANS exiger le nombre exact d'inscrits.
///
/// ── POURQUOI CETTE VARIANTE EXISTE ────────────────────────────────────────
/// `IaPronostic` ne stocke pas le nombre d'inscrits. Exiger `nbInscrits` pour
/// rendre un verdict condamnerait tout l'historique à « indéterminé » et
/// priverait l'apprentissage de tout signal. Mais on ne comble pas ce manque
/// en supposant l'effectif le plus favorable : ce serait exactement le défaut
/// qu'on corrige.
///
/// On exploite donc ce qui est CERTAIN : [nbPartantsAnalyses] est une borne
/// INFÉRIEURE du nombre d'inscrits (on ne peut pas analyser un cheval qui
/// n'est pas inscrit).
///
///   · analysés ≥ 8  ⇒ inscrits ≥ 8 ⇒ **3 places**. Verdict tranché.
///   · analysés ≥ 4  ⇒ inscrits ≥ 4 ⇒ places ∈ {2, 3}.
///        - rang ≤ 2  ⇒ payé     (vrai que 2 ou 3 places soient payées) ;
///        - rang ≥ 4  ⇒ non payé (jamais plus de 3 places au PMU) ;
///        - rang == 3 ⇒ indéterminé (2 places ⇒ perdu, 3 places ⇒ payé).
///   · analysés < 4  ⇒ ni 2 ni 3 places garanties ⇒ indéterminé.
///
/// Le cas `rang == 3` avec moins de 8 analysés est donc **indéterminé**, et
/// non « payé » : c'est précisément le 3ᵉ sur six partants que le code
/// historique créditait à tort.
VerdictPlaceReglementaire verdictPlaceAvecBorneInferieure({
  required int? rang,
  required int? nbInscrits,
  required int nbPartantsAnalyses,
  required DateTime dateObservation,
}) {
  // 1. Effectif exact connu : la règle s'applique sans approximation.
  if (nbInscrits != null) {
    return verdictPlace(
      rang: rang,
      nbInscrits: nbInscrits,
      nbPartantsAnalyses: nbPartantsAnalyses,
      dateObservation: dateObservation,
    );
  }

  // 2. Effectif inconnu : on raisonne sur la borne inférieure.
  if (rang == null || rang <= 0) return VerdictPlaceReglementaire.nonPaye;
  if (nbPartantsAnalyses >= 8) {
    return rang <= 3
        ? VerdictPlaceReglementaire.paye
        : VerdictPlaceReglementaire.nonPaye;
  }
  if (nbPartantsAnalyses >= 4) {
    if (rang <= 2) return VerdictPlaceReglementaire.paye;
    if (rang >= 4) return VerdictPlaceReglementaire.nonPaye;
    return VerdictPlaceReglementaire.indetermine; // rang == 3
  }
  return VerdictPlaceReglementaire.indetermine;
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
