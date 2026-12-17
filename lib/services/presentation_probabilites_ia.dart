/// ═══════════════════════════════════════════════════════════════════════════
///  §4 DU DOSSIER FABLE — ADAPTATION D'AFFICHAGE DE L'IA INTERACTIVE
///  (`p` et `P_B` en POURCENTAGE, vocabulaire D3, motif d'abstention)
/// ═══════════════════════════════════════════════════════════════════════════
///
///  ── LA PRESCRIPTION, CITÉE ────────────────────────────────────────────────
///
///  `docs/DOSSIER_DECISION_INTEGRATION_MATHEMATIQUE_20261215.md`, §4,
///  tableau des adaptations, ligne « IA interactive » :
///
///    « Afficher `p` et `P_B` en pourcentage, jamais le score comme une
///      probabilité ; employer le vocabulaire du tableau de D3. »
///
///  Et le tableau de vocabulaire D3, au même dossier :
///
///    | Score IA        | `S = Σ w·x`                    | points (0-100) |
///    | Victoire        | `p = softmax(β·S)`             | %              |
///    | Placement       | `H_SP`                         | %              |
///    | Paiement        | `P_B` recalée                  | %              |
///    | Espérance nette | `P_B × dividende attendu − 1`  | % de la mise   |
///
///  ── CE QUE CE MODULE EST ──────────────────────────────────────────────────
///
///  Un FORMATEUR. Il ne calcule aucune probabilité, ne choisit aucune
///  calibration, ne relit aucune table. Il reçoit des grandeurs DÉJÀ
///  produites par les modules compétents et rend des CHAÎNES destinées à
///  l'affichage, avec :
///    · `p` et `P_B` exprimés en POURCEENTAGE ;
///    · le score IA exprimé en POINTS, et JAMAIS en pourcentage ;
///    · les libellés exacts du tableau D3 ;
///    · le motif d'abstention ou d'indisponibilité, quand il existe.
///
///  ── CE QUE CE MODULE N'EST PAS, ET NE FERA JAMAIS ─────────────────────────
///
///  · il n'importe NI `recalibration_dynamique.dart`, NI `Platt`, NI
///    `calibration_probabilites.dart` : aucun recalage concurrent n'est
///    implémenté ici (garde R-13.1 respectée, et par construction) ;
///  · il ne décide RIEN : il ne lit ni seuil, ni table, ni magasin ;
///  · il n'écrit rien, ne consulte aucune horloge, ne lit aucune préférence ;
///  · il ne touche NI les 19 critères, NI les poids, NI la formule S
///    (β = 1, λ = 0), NI les sept seuils D4, NI la cascade.
///
///  ── TEMPORALITÉ — LA RÈGLE DU §3 DE L'ARBITRAGE ───────────────────────────
///
///  Ce module ne produit AUCUNE grandeur historique. Il ne reçoit que ce que
///  l'appelant a réellement en main :
///    · soit une `ProbabilitesDecisionnelles` produite à l'INSTANT ;
///    · soit rien du tout.
///  Une décision LUE à T0 (`OrigineDecision.persisteeT0`) N'A PAS conservé sa
///  distribution de probabilités : `IaPronostic` porte `scoresIA` et
///  `typePariConseille`, jamais la table de calibration du jour-là. Recalculer
///  `p` aujourd'hui avec la table d'aujourd'hui produirait une probabilité
///  qui n'a jamais existé au moment de la décision — exactement ce que le §3
///  interdit. Dans ce cas ce module rend l'INDISPONIBILITÉ MOTIVÉE, et rien
///  d'autre. Voir [kMotifProbabilitesNonConserveesT0].
///
///  ⚠️ Ce choix est vérifiable : il suffit de lire [presenterProbabilites] —
///     il n'existe aucun chemin par lequel un `IaPronostic` deviendrait une
///     probabilité.
library;

import 'recherche/raccordement_seuils_d4.dart'
    show ProbabilitesDecisionnelles, MotifIndisponibiliteDecision;

// ═══════════════════════════════════════════════════════════════════════════
//  1. LE VOCABULAIRE D3, DÉCLARÉ UNE SEULE FOIS
// ═══════════════════════════════════════════════════════════════════════════

/// Libellé EXACT de la grandeur ① du tableau D3 — une note, jamais une
/// probabilité. L'unité est le POINT, sur 100.
const String kLibelleScoreIa = 'Score IA';

/// Libellé EXACT de la grandeur ② du tableau D3 — `p = softmax(β·S)`.
const String kLibelleProbabiliteVictoire = 'Probabilité de victoire';

/// Libellé EXACT de la grandeur ③ du tableau D3 — `H_SP`, le cheval finit
/// dans les places payées.
const String kLibelleProbabilitePlacement = 'Probabilité de placement';

/// Libellé EXACT de la grandeur ④ du tableau D3 — `P_B` RECALÉE : le pari B
/// est payé.
const String kLibelleProbabilitePaiement = 'Probabilité de paiement (pari)';

/// Libellé de l'espérance de rendement net — D4 rubrique 10 la déclare
/// **non validée**, et le libellé doit le dire.
const String kLibelleEsperanceRendementNet =
    'Espérance de rendement net (indic. non validé)';

/// Unité du score : des POINTS. Jamais « % ».
const String kUniteScoreIa = 'pts';

/// Unité des probabilités : le POURCENTAGE. C'est la seule unité admise pour
/// `p`, `H_SP` et `P_B` par le tableau D3.
const String kUnitePourcentage = '%';

/// Motif rendu quand une décision a été LUE à T0 : sa distribution n'a pas
/// été conservée, et on refuse de la reconstruire avec les paramètres
/// d'aujourd'hui.
const String kMotifProbabilitesNonConserveesT0 =
    'distribution_non_conservee_a_t0';

/// Motif rendu quand la distribution de l'instant a été refusée par le
/// producteur — le motif d'origine est alors conservé tel quel.
const String kMotifDistributionIndisponibleInstant =
    'distribution_indisponible_a_l_instant';

// ═══════════════════════════════════════════════════════════════════════════
//  2. LE RÉSULTAT — DES CHAÎNES PRÊTES À AFFICHER
// ═══════════════════════════════════════════════════════════════════════════

/// Une grandeur prête à afficher : son libellé, sa valeur formatée et son
/// unité. Les trois sont SÉPARÉS pour qu'aucun appelant ne puisse recomposer
/// un libellé différent du vocabulaire D3.
class GrandeurAffichee {
  const GrandeurAffichee({
    required this.libelle,
    required this.valeur,
    required this.unite,
    required this.brut,
  });

  /// Le libellé du tableau D3, tel quel.
  final String libelle;

  /// La valeur formatée, SANS unité (ex. `'23,7'`).
  final String valeur;

  /// L'unité (`'%'` ou `'pts'`). Jamais confondue entre les deux.
  final String unite;

  /// La valeur numérique d'origine, conservée pour les tests et les
  /// diagnostics. `null` quand la grandeur n'a pas pu être produite.
  final double? brut;

  /// `'23,7 %'` ou `'88 pts'`. Le séparateur suit l'usage français : une
  /// espace insécable avant l'unité est rendue par une espace simple, pour
  /// rester lisible dans tous les moteurs de rendu.
  String get texte => '$valeur $unite';

  @override
  String toString() => '$libelle : $texte';
}

/// La présentation complète d'une course pour l'IA interactive.
///
/// ⚠️ `probabiliteVictoire` et `probabilitePaiement` sont les DEUX grandeurs
///    prescrites par le §4. `score` est présent pour être affiché EN POINTS,
///    et pour rendre visible qu'il n'est pas une probabilité.
class PresentationProbabilites {
  const PresentationProbabilites({
    required this.score,
    required this.probabiliteVictoire,
    required this.probabilitePaiement,
    required this.motifIndisponibilite,
    required this.vocabulaireComplet,
  });

  /// ① Le score : une NOTE en points (0-100).
  final GrandeurAffichee? score;

  /// ② `p` en pourcentage.
  final GrandeurAffichee? probabiliteVictoire;

  /// ④ `P_B` recalée en pourcentage.
  final GrandeurAffichee? probabilitePaiement;

  /// Pourquoi une ou plusieurs grandeurs manquent. `null` quand tout est
  /// disponible. Jamais un vide muet.
  final String? motifIndisponibilite;

  /// Les deux grandeurs prescrites par le §4 (`p` et `P_B`) ont-elles toutes
  /// deux été produites ? Publié pour que l'appelant n'ait pas à re-déduire
  /// la condition — et donc à la réécrire, et donc à la faire diverger.
  final bool vocabulaireComplet;

  /// Toutes les grandeurs demandées ont-elles pu être produites ?
  bool get estComplete =>
      probabiliteVictoire != null && probabilitePaiement != null;

  /// Au moins une grandeur est-elle affichable ?
  bool get aQuelqueChose =>
      score != null || probabiliteVictoire != null || probabilitePaiement != null;

  @override
  String toString() => 'PresentationProbabilites('
      'score=${score?.texte ?? "—"}, '
      'p=${probabiliteVictoire?.texte ?? "—"}, '
      'P_B=${probabilitePaiement?.texte ?? "—"}, '
      'motif=$motifIndisponibilite)';
}

// ═══════════════════════════════════════════════════════════════════════════
//  3. LE FORMATAGE — LE SEUL ENDROIT QUI CONNAÎT LES UNITÉS
// ═══════════════════════════════════════════════════════════════════════════

/// Formate une probabilité BORNÉE à [0, 1] en POURCENTAGE, à une décimale.
///
/// Rend `null` — et non `'0 %'` — pour une valeur absente, non finie, ou hors
/// de `[0, 1]`. Un `0 %` se lirait « événement impossible », ce qu'une absence
/// de donnée n'est pas.
///
/// ⚠️ Le multiplicateur 100 est écrit ici et NULLE PART ailleurs dans le
///    module : il n'existe donc qu'un seul endroit où une probabilité devient
///    un pourcentage, et une seule façon de se tromper d'unité.
String? formaterPourcentage(double? probabilite) {
  if (probabilite == null || !probabilite.isFinite) return null;
  if (probabilite < 0.0 || probabilite > 1.0) return null;
  return (probabilite * 100.0).toStringAsFixed(1).replaceAll('.', ',');
}

/// Formate un SCORE en POINTS, à l'unité, sans décimale.
///
/// Rend `null` pour une valeur absente ou non finie. Un score négatif ou
/// supérieur à 100 est REFUSÉ : ce n'est pas une note de ce moteur, et
/// l'afficher en « % » serait précisément la confusion que D3 interdit.
String? formaterScorePoints(double? score) {
  if (score == null || !score.isFinite) return null;
  if (score < 0.0 || score > 100.0) return null;
  return score.toStringAsFixed(0);
}

// ═══════════════════════════════════════════════════════════════════════════
//  4. LA CONSTRUCTION — DEUX CAS, JAMAIS CONFONDUS
// ═══════════════════════════════════════════════════════════════════════════

/// Libellé lisible d'un motif d'indisponibilité du producteur.
///
/// ⚠️ Chaque cause garde SON libellé : « champ vide » n'est pas « effectif
///    insuffisant », qui n'est pas « cote inconnue ». Les fusionner rendrait
///    une abstention motivée indiscernable d'une panne.
String libelleMotifIndisponibilite(MotifIndisponibiliteDecision? motif) {
  switch (motif) {
    case MotifIndisponibiliteDecision.champVide:
      return 'aucun partant admissible dans le champ';
    case MotifIndisponibiliteDecision.effectifInsuffisant:
      return 'moins de 5 partants : le pari n\'existe pas au PMU';
    case MotifIndisponibiliteDecision.coteInconnue:
      return 'cote indisponible : aucune décision de gain possible';
    case MotifIndisponibiliteDecision.horsPerimetreD4:
      return 'type de pari hors du périmètre décisionnel D4';
    case MotifIndisponibiliteDecision.distributionIndisponible:
      return 'distribution de probabilités indisponible';
    case null:
      return 'distribution indisponible';
  }
}

/// ★ CAS ② — PRÉSENTE LES GRANDEURS D'UNE DISTRIBUTION DE L'INSTANT.
///
/// [probabilites] est produite par le producteur EXISTANT
/// (`probabilitesDecisionnelles`). Ce module ne fait que la LIRE.
///
/// [typePari] désigne le pari dont on affiche la `P_B`. Le champ correspondant
/// de [ProbabilitesDecisionnelles] est employé — jamais un autre : afficher la
/// probabilité du Couplé Gagnant à côté d'un Simple Gagnant changerait la
/// nature du pari annoncé.
///
/// [scorePoints] est le score du cheval concerné, en points.
PresentationProbabilites presenterProbabilites({
  required ProbabilitesDecisionnelles probabilites,
  required String typePari,
  double? scorePoints,
}) {
  final GrandeurAffichee? score = _grandeurScore(scorePoints);

  if (!probabilites.disponible) {
    return PresentationProbabilites(
      score: score,
      probabiliteVictoire: null,
      probabilitePaiement: null,
      motifIndisponibilite:
          libelleMotifIndisponibilite(probabilites.motifIndisponibilite),
      vocabulaireComplet: false,
    );
  }

  final double? p = _probabiliteDuType(probabilites, typePari);
  final GrandeurAffichee? gp = _grandeurPourcentage(
    libelle: kLibelleProbabiliteVictoire,
    probabilite: p,
  );
  final GrandeurAffichee? gpb = _grandeurPourcentage(
    libelle: kLibelleProbabilitePaiement,
    probabilite: _probabilitePaiementDuType(probabilites, typePari),
  );

  return PresentationProbabilites(
    score: score,
    probabiliteVictoire: gp,
    probabilitePaiement: gpb,
    motifIndisponibilite: (gp == null || gpb == null)
        ? 'probabilité non calculable pour ce type de pari'
        : null,
    vocabulaireComplet: gp != null && gpb != null,
  );
}

/// ★ CAS ① — AUCUNE DISTRIBUTION CONSERVÉE : ON LE DIT, ON NE RECONSTRUIT PAS.
///
/// Rend une présentation dont les deux probabilités sont `null` et dont le
/// motif NOMME la cause. Le score, lui, peut rester affichable : c'est une
/// note historique, conservée dans la fiche T0 (`scoresIA`), et son unité est
/// le POINT — le score n'a jamais été une probabilité, donc rien n'est
/// reconstruit en l'affichant.
///
/// ⚠️ N'appeler cette fonction QUE lorsqu'aucune distribution n'a été
///    conservée. Elle ne « devine » aucune valeur : elle publie une absence.
PresentationProbabilites presenterSansDistributionConservee({
  double? scorePoints,
}) {
  return PresentationProbabilites(
    score: _grandeurScore(scorePoints),
    probabiliteVictoire: null,
    probabilitePaiement: null,
    motifIndisponibilite:
        'probabilités non conservées au moment de la décision (T0) — '
        'elles ne sont pas reconstruites avec les paramètres actuels',
    vocabulaireComplet: false,
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  5. HELPERS PRIVÉS — AUCUNE VALEUR INVENTÉE
// ═══════════════════════════════════════════════════════════════════════════

GrandeurAffichee? _grandeurScore(double? score) {
  final String? v = formaterScorePoints(score);
  if (v == null) return null;
  return GrandeurAffichee(
    libelle: kLibelleScoreIa,
    valeur: v,
    unite: kUniteScoreIa,
    brut: score,
  );
}

GrandeurAffichee? _grandeurPourcentage({
  required String libelle,
  required double? probabilite,
}) {
  final String? v = formaterPourcentage(probabilite);
  if (v == null) return null;
  return GrandeurAffichee(
    libelle: libelle,
    valeur: v,
    unite: kUnitePourcentage,
    brut: probabilite,
  );
}

/// `p` du pari examiné — la probabilité de VICTOIRE de son premier cheval.
///
/// ⚠️ Pour un pari à plusieurs chevaux (Couplé, Tiercé), D3 définit `p` comme
///    la probabilité de VICTOIRE, et `P_B` comme la probabilité de PAIEMENT DU
///    PARI. Ce sont deux grandeurs différentes : `p` reste donc la victoire du
///    premier cheval de la sélection, et `P_B` porte l'événement du pari.
double? _probabiliteDuType(
    ProbabilitesDecisionnelles p, String typePari) {
  switch (typePari) {
    case 'Simple Gagnant':
    case 'Gagnant+Placé':
      return p.probabiliteSimpleGagnant;
    case 'Simple Placé':
      return p.probabiliteSimplePlace;
    case 'Couplé Gagnant':
      // La victoire du PREMIER cheval du couplé reste la grandeur `p` : le
      // couplé lui-même est couvert par `P_B`.
      return p.probabiliteSimpleGagnant;
    case 'Couplé Placé':
      return p.probabiliteSimplePlace;
    case 'Tiercé':
    case 'Tiercé Ordre':
    case 'Tiercé Désordre':
      return p.probabiliteSimpleGagnant;
    case 'Quarté+':
    case 'Quinté+':
      // Hors périmètre D4 : aucune probabilité n'est publiée pour ces types,
      // et on n'en fabrique pas une à partir de celle du Gagnant.
      return null;
    default:
      return null;
  }
}

/// `P_B` — la probabilité de PAIEMENT DU PARI, recalée D3.
///
/// Chaque type lit SON champ : c'est la seule façon de garantir que la
/// probabilité affichée est celle du pari annoncé.
double? _probabilitePaiementDuType(
    ProbabilitesDecisionnelles p, String typePari) {
  switch (typePari) {
    case 'Simple Gagnant':
      return p.probabiliteSimpleGagnant;
    case 'Simple Placé':
      return p.probabiliteSimplePlace;
    case 'Gagnant+Placé':
      // Le G+P est payé si l'un des deux est payé ; D3 ne publie pas de
      // recalage dédié. On publie donc la composante PLACÉ, qui est la plus
      // faible des deux et donc la borne prudente — et on ne l'appelle pas
      // « Gagnant+Placé ».
      return p.probabiliteSimplePlace;
    case 'Couplé Gagnant':
      return p.probabiliteCoupleGagnant;
    case 'Couplé Placé':
      return p.probabiliteCouplePlace;
    case 'Tiercé':
    case 'Tiercé Ordre':
    case 'Tiercé Désordre':
      return p.probabiliteTierce;
    case 'Quarté+':
    case 'Quinté+':
      return null;
    default:
      return null;
  }
}
