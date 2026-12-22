// ═══════════════════════════════════════════════════════════════════════════
//  AFFICHAGE UNIFIÉ DES PROBABILITÉS — §7 COLONNES « Victoire » ET « Placement »
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── CE QUE CE MODULE REND ─────────────────────────────────────────────────
//
//  Pour CHAQUE cheval d'une course, deux probabilités CALIBRÉES :
//
//    · Victoire  : que le cheval termine premier ;
//    · Placement : qu'il termine dans les places RÉMUNÉRÉES, au sens du
//                  règlement de la course (2 places de 4 à 7 inscrits,
//                  3 places dès 8 inscrits).
//
//  ── LES DEUX GRANDEURS SONT DISTINCTES, ET NE SE CONFONDENT JAMAIS ────────
//
//  La probabilité de VICTOIRE est la distribution de victoire elle-même,
//  c'est-à-dire `probabilitesVictoireEchelle` sur les scores bruts V6 — donc
//  `p = softmax(β·S)` avec β = 0,0871 figé. Elle est publiée TELLE QUELLE par
//  le producteur unique : ce module ne la recalcule pas.
//
//  La probabilité de PLACEMENT est l'événement de Harville exact
//  « ce cheval figure dans les K premières places » (N4 par `{i}`), puis le
//  recalage Platt de `simple_place_gp` — c'est-à-dire EXACTEMENT la
//  calibration que la table §8.4 porte pour cet événement.
//
//  ⚠️ ON N'APPLIQUE PAS le recalage global `kPlattA20261216` (a = 0,829657,
//     b = −0,175974) : il a été ajusté sur « le favori gagne » (N3), pas sur
//     « un cheval quelconque est placé ». Deux calibrations ont été ajustées
//     sur deux événements différents — les croiser serait une faute d'échelle
//     silencieuse (mesurée 4 fois sur ce dépôt).
//
//  ── COHÉRENCE VICTOIRE / PLACEMENT (§11 de la consigne) ───────────────────
//
//  L'événement « placé » CONTIENT l'événement « premier » : pour tout K ≥ 1,
//  H_SP(i) ≥ p(i). Vérifié par énumération exhaustive sur les cas de référence
//  et par témoins permanents dans `test/`. Après recalage, la propriété est
//  conservée sur les champs réels (49 750 cas mesurés, 0 violation). Un témoin
//  permanent la vérifie sur des champs construits pour l'éprouver.
//
//  ── CE QUE CE MODULE NE FAIT PAS ──────────────────────────────────────────
//
//  · il ne recalcule AUCUNE distribution : elle vient de
//    `ProbabilitesDecisionnelles.distributionVictoire`, publiée par le
//    producteur unique ;
//  · il ne modifie aucun score affiché, aucun poids, aucun seuil, aucune
//    décision ;
//  · il n'écrit rien, ne lit aucune horloge ;
//  · il n'importe ni `recalibration_dynamique.dart` ni
//    `calibration_probabilites.dart` (R-13.1 intacte).
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'probabilites_pari_ia.dart'
    show
        ProbabilitesPariIa,
        placesPayeesPlaces,
        placesPayeesReglementaires,
        probabilitesPourPari;
import 'raccordement_seuils_d4.dart'
    show ProbabilitesDecisionnelles, appliquerRecalage, placementCoherent, kMotifPlacementIncoherent;

/// La clé d'événement de la table §8.4 employée pour le PLACEMENT.
///
/// ⚠️ Ce n'est pas un choix : c'est la clé sous laquelle Fable (D3) a ajusté
///    la calibration de « le cheval est payé au Placé ».
const String kEvenementPlacement = 'simple_place_gp';

/// Les deux probabilités calibrées d'un cheval, avec leur disponibilité.
///
/// ⚠️ Un `null` N'EST PAS un zéro : il dit « cette grandeur n'a pas pu être
///    calibrée ». Un zéro dirait « l'événement est impossible », ce qui est une
///    autre affirmation.
class ProbabilitesCheval {
  const ProbabilitesCheval({
    required this.numero,
    required this.probabiliteVictoire,
    required this.probabilitePlacement,
    required this.placesPayees,
    this.probabilitePlacementHarville,
    this.estPremierIA = false,
  });

  final String numero;

  /// `p = softmax(β·S)`. `null` si le cheval est absent de la distribution.
  final double? probabiliteVictoire;

  /// ★★ G.68 — LA PROBABILITÉ DE PLACEMENT **CALIBRÉE**, et elle seule.
  ///
  /// `σ(a·logit(H_SP) + b)` pour `simple_place_gp`. Elle n'est publiée que
  /// pour le **PREMIER cheval du classement IA** — le seul rang sur lequel la
  /// calibration a été ajustée et validée (g42, exact). Aux autres rangs elle
  /// vaut `null` : la calibration n'y est pas démontrée, et l'étendre était
  /// précisément l'anomalie 5.
  ///
  /// ⚠️ Ce `null` dit « cette grandeur n'est pas calibrée », jamais « 0 ».
  ///    Il ne masque aucune grandeur : la Harville exacte est publiée à côté,
  ///    sous son propre nom, dans [probabilitePlacementHarville].
  final double? probabilitePlacement;

  /// ★★ G.68 — LA PROBABILITÉ DE PLACEMENT **HARVILLE EXACTE**, non recalée.
  ///
  /// C'est N4 sur `{i}` : « au moins 1 des K premières places est occupée par
  /// ce cheval ». Elle est mathématiquement exacte pour tou(te)s les chevaux
  /// de l'univers, et c'est elle qui satisfait l'identité collective
  /// Σᵢ H_SP(i) = K.
  ///
  /// ⚠️ Ce n'est PAS une probabilité empiriquement calibrée : le doc, le nom
  ///    et l'affichage le disent. On ne la publie jamais sous le nom de la
  ///    grandeur calibrée.
  final double? probabilitePlacementHarville;

  /// Vrai si ce cheval est le 1er du classement de la distribution — le seul
  /// rang où le recalage `simple_place_gp` est dans son domaine démontré.
  final bool estPremierIA;

  /// Le nombre de places rémunérées retenu pour CETTE course.
  final int placesPayees;

  /// ★★ G.68 — La probabilité de placement CALIBRÉE est-elle publiée pour ce
  /// cheval ? (Vrai seulement pour le 1er IA, quand le recalage s'applique.)
  bool get placementCalibrePubliable => probabilitePlacement != null;

  /// Vrai si la cohérence d'emboîtement est vérifiable et respectée.
  ///
  /// ⚠️ Ce n'est PAS une correction : la propriété est une conséquence
  ///    mathématique de l'inclusion des événements. On la VÉRIFIE, on ne la
  ///    force pas — si elle était fausse, il faudrait en chercher la cause.
  bool get coherenceEmboitement {
    final double? v = probabiliteVictoire;
    final double? p = probabilitePlacement;
    if (v == null || p == null) return true; // rien à comparer
    return p >= v - 1e-12;
  }

  @override
  String toString() => 'ProbabilitesCheval($numero : '
      'p=${probabiliteVictoire?.toStringAsFixed(4) ?? "—"}, '
      'H_SP=${probabilitePlacement?.toStringAsFixed(4) ?? "—"}, '
      'K=$placesPayees)';
}

/// Les probabilités calibrées de TOUS les chevaux d'une course.
class DistributionParCheval {
  const DistributionParCheval({
    required this.parNumero,
    required this.placesPayees,
    required this.ordre,
    this.motifIndisponibilite,
    this.motifPlacementIndisponible,
    this.motifPlacementNonCalibre,
  });

  /// Index par numéro de cheval, dans l'ordre décroissant de probabilité de
  /// victoire (le classement de la distribution, pas un classement inventé).
  final Map<String, ProbabilitesCheval> parNumero;

  /// Nombre de places rémunérées de la course.
  final int placesPayees;

  /// Les numéros, dans l'ordre décroissant de probabilité de victoire.
  final List<String> ordre;

  /// Motif d'indisponibilité de la distribution entière, ou `null`.
  final String? motifIndisponibilite;

  /// ★★ G.67 — ANOMALIE 4 : LE PLACEMENT SEUL EST INDISPONIBLE.
  ///
  /// ── POURQUOI CE CHAMP EXISTE, DISTINCT DE [motifIndisponibilite] ─────────
  /// Quand l'effectif réglementaire est INDÉTERMINÉ (inscrits inconnus ET
  /// moins de 8 partants analysés), le nombre de places payées ne peut pas
  /// être établi. La probabilité de PLACEMENT n'est alors pas calculable —
  /// mais la probabilité de VICTOIRE, elle, l'est parfaitement : elle ne
  /// dépend d'aucune place payée.
  ///
  /// ⚠️ Renvoyer la distribution ENTIÈRE comme indisponible reviendrait à
  ///    effacer une grandeur parfaitement établie. Ce champ dit la vérité
  ///    exacte : la victoire est publiée, le placement est refusé, et son
  ///    motif est nommé. `placementDe(numero)` rend `null` pour tous les
  ///    chevaux — jamais un zéro, jamais une supposition.
  final String? motifPlacementIndisponible;

  /// ★★ G.68 — ANOMALIE 5 : POURQUOI LE PLACEMENT N'EST PAS CALIBRÉ AUX
  /// AUTRES RANGS QUE LE PREMIER.
  ///
  /// Le recalage `simple_place_gp` a été ajusté sur « le PREMIER cheval IA est
  /// payé au Placé » et sur ce seul événement (g42, exact). L'étendre à tous
  /// les rangs cassait l'identité collective Σᵢ P(i placé) = K. Ce motif dit
  /// ce que le consommateur doit afficher à la place d'un pourcentage
  /// présenté comme calibré.
  final String? motifPlacementNonCalibre;

  /// Le placement CALIBRÉ est-il publiable pour cette course ?
  bool get placementPubliable => motifPlacementIndisponible == null && placesPayees > 0;

  /// ★★ G.68 — Σ des probabilités de placement CALIBRÉES publiées.
  ///
  /// Avec le recalage restreint au 1er IA, cette somme ne prétend plus valoir
  /// K : seule la somme des **Harville exactes** le fait. Ce getter existe pour
  /// que le témoin de l'identité collective porte sur la bonne grandeur.
  double? get sommePlacementCalibre {
    double? s;
    for (final ProbabilitesCheval c in parNumero.values) {
      final double? p = c.probabilitePlacement;
      if (p == null) continue;
      s = (s ?? 0.0) + p;
    }
    return s;
  }

  /// ★★ G.68 — Σ des probabilités de placement HARVILLE EXACTES.
  ///
  /// C'est CETTE somme qui doit valoir K (identité de l'espérance du nombre de
  /// placés). Un écart ici serait une faute de calcul ; un écart sur
  /// [sommePlacementCalibre] est, lui, la conséquence attendue d'une
  /// calibration marginale — et l'anomalie 5 était de le publier comme si
  /// c'était la même chose.
  double? get sommePlacementHarville {
    double? s;
    for (final ProbabilitesCheval c in parNumero.values) {
      final double? p = c.probabilitePlacementHarville;
      if (p == null) continue;
      s = (s ?? 0.0) + p;
    }
    return s;
  }

  /// ★★ G.68 — La probabilité Harville exacte d'un numéro, ou `null`.
  double? placementHarvilleDe(String numero) =>
      parNumero[numero]?.probabilitePlacementHarville;

  bool get estDisponible => motifIndisponibilite == null && parNumero.isNotEmpty;

  /// La probabilité de victoire d'un numéro, ou `null`.
  double? victoireDe(String numero) => parNumero[numero]?.probabiliteVictoire;

  /// La probabilité de placement d'un numéro, ou `null`.
  double? placementDe(String numero) => parNumero[numero]?.probabilitePlacement;

  /// Tous les témoins de cohérence sont-ils satisfaits ?
  bool get coherenceRespectee =>
      parNumero.values.every((ProbabilitesCheval c) => c.coherenceEmboitement);

  /// Écart minimal `Placement − Victoire` observé. Sert de témoin : il doit
  /// rester ≥ 0 pour tout champ réel.
  double? get ecartMinimalPlacementVictoire {
    double? mini;
    for (final ProbabilitesCheval c in parNumero.values) {
      final double? v = c.probabiliteVictoire;
      final double? p = c.probabilitePlacement;
      if (v == null || p == null) continue;
      final double d = p - v;
      if (mini == null || d < mini) mini = d;
    }
    return mini;
  }

  @override
  String toString() => 'DistributionParCheval(${parNumero.length} chevaux, '
      'K=$placesPayees${motifIndisponibilite == null ? "" : ", $motifIndisponibilite"})';
}

/// Construit les probabilités calibrées de chaque cheval.
///
/// [probabilites] : les probabilités décisionnelles de la course, produites par
///                  le producteur UNIQUE. Elles portent la distribution de
///                  victoire ET la table de calibration.
/// [nbInscrits]    : nombre d'INSCRITS publié par la source. `null` ⇒ on
///                  retombe sur l'effectif de la distribution, qui en est une
///                  borne inférieure — jamais sur un chiffre inventé.
///
/// Rend une distribution VIDE avec son motif si rien n'est calculable : on
/// n'affiche pas de pourcentage sur une distribution absente.
DistributionParCheval probabilitesParCheval({
  required ProbabilitesDecisionnelles probabilites,
  int? nbInscrits,
}) {
  final Map<String, double> distribution = probabilites.distributionVictoire;
  if (!probabilites.disponible || distribution.isEmpty) {
    return const DistributionParCheval(
      parNumero: <String, ProbabilitesCheval>{},
      placesPayees: 0,
      ordre: <String>[],
      motifIndisponibilite: 'distribution de victoire indisponible',
    );
  }

  final int nbPartants = distribution.length;

  //   ★★ G.67 — ANOMALIE 4 : UN SEUL EFFECTIF RÉGLEMENTAIRE, POUR LE CALCUL
  //   COMME POUR L'AFFICHAGE.
  //
  //   ── LE DÉFAUT MESURÉ ──────────────────────────────────────────────────
  //   Le nombre de places rémunérées était pris sur `nbInscrits ?? nbPartants`
  //   pour l'AFFICHAGE, tandis que l'appel à `probabilitesPourPari` recevait
  //   `nbPartants: nbPartants` — la longueur de la distribution. Avec 8
  //   inscrits dont 1 non-partant (7 chevaux analysés), l'affichage annonçait
  //   donc 3 places et la probabilité de placement en employait 2 : deux
  //   nombres de places pour une seule course.
  //
  //   ── CE QUI EST FAIT ────────────────────────────────────────────────────
  //   L'effectif réglementaire est calculé UNE FOIS, par
  //   `placesPayeesReglementaires` — la règle déjà arbitrée (ARB-57, la marche
  //   de `verdictPlace`) — et le MÊME nombre sert au calcul et à l'affichage.
  //
  //   ── LA SOURCE, DANS L'ORDRE ───────────────────────────────────────────
  //   ① `placesPayeesRetenues` publié par le producteur unique : c'est LUI qui
  //      a déjà appliqué la règle. Le consommateur ne la rejoue pas.
  //   ② sinon, `nbInscrits` fourni par l'appelant (le plus proche de la
  //      source), puis `probabilites.nbInscritsReglementaires` — l'effectif
  //      que le producteur a reçu de la course ;
  //   ③ sinon, la marche de la borne inférieure, par la MÊME fonction.
  //
  //   ⚠️ Un cheval NON ANALYSÉ n'est pas un non-partant : il est absent de
  //      l'univers probabiliste sans réduire l'effectif réglementaire.
  //   ⚠️ La longueur de la distribution n'est JAMAIS assimilée à l'effectif
  //      réglementaire.
  //   ⚠️ Si l'effectif est INDÉTERMINÉ (inscrits inconnus ET moins de 8
  //      partants analysés), AUCUNE probabilité de placement n'est publiée.
  //      La VICTOIRE, elle, reste publiée : elle ne dépend pas des places.
  //      On ne suppose jamais l'effectif le plus favorable.
  final int? inscritsConnus = nbInscrits ?? probabilites.nbInscritsReglementaires;
  final int? places = probabilites.placesPayeesRetenues ??
      placesPayeesReglementaires(
        nbInscrits: inscritsConnus,
        nbPartantsAnalyses: nbPartants,
      );

  final List<String> cles = distribution.keys.toList()
    ..sort((String a, String b) {
      final int parProba = distribution[b]!.compareTo(distribution[a]!);
      //   À probabilités ÉGALES, le numéro départage : le tri reste DÉTERMINISTE
      //   et deux exécutions ne peuvent pas diverger.
      return parProba != 0 ? parProba : a.compareTo(b);
    });

  final Map<String, ProbabilitesCheval> parNumero =
      <String, ProbabilitesCheval>{};

  // ═══════════════════════════════════════════════════════════════════════
  //  ★★ G.68 — ANOMALIE 5 : LE DOMAINE DE VALIDITÉ DU RECALAGE PLATT
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ── LE DÉFAUT, TEL QU'IL EST MESURÉ ────────────────────────────────────
  //  Le recalage `simple_place_gp` (a = −0,2214, b = 0,5898) a été AJUSTÉ
  //  sur un seul événement : « le PREMIER cheval du classement IA est payé au
  //  Placé » (`docs/DOSSIER_DECISION_INTEGRATION_MATHEMATIQUE_20261215.md`,
  //  §5, source « g42, exact »). Or ce module l'appliquait à TOUS les rangs.
  //
  //  ── POURQUOI C'EST FAUX, ET CE N'EST PAS UNE OPINION ─────────────────
  //  Dans un modèle où exactement K chevaux occupent les K premières places,
  //  la linéarité de l'espérance du nombre de placés impose Σᵢ P(i placé) = K
  //  — sans aucune hypothèse d'indépendance. En appliquant la MÊME sigmoïde
  //  à chaque marge, on casse cette contrainte collective :
  //      `[MESURÉ]` Σ des placements recalés = 2,9649831107327813 pour K = 3
  //      (`test/e10_affichage_probabilites_modules_test.dart`, F.5bis).
  //  Un ajustement sur le 1er IA seul ne peut pas garantir la somme, et rien
  //  ne démontre qu'il soit la bonne calibration aux autres rangs.
  //
  //  ── CE QUI EST FAIT ───────────────────────────────────────────────────
  //  On RESTREINT le recalage à son domaine démontré. Trois grandeurs sont
  //  désormais DISTINGUES et NOMMÉES :
  //    ① la probabilité Harville brute (N4 sur `{i}`) — mathématiquement
  //       exacte pour l'événement « i dans les K premiers » ;
  //    ② la probabilité CALIBRÉE, publiée seulement pour le 1er IA, seul rang
  //       sur lequel la calibration a été ajustée et validée ;
  //    ③ la probabilité INDISPONIBLE aux autres rangs — `null` + motif nommé.
  //
  //  ⚠️ AUCUNE normalisation, AUCUN écrêtage, AUCUN ajustement du dernier
  //     cheval : ce serait masquer l'incohérence par une correction numérique
  //     arbitraire, exactement ce que la consigne interdit.
  //  ⚠️ On ne présente JAMAIS une grandeur Harville brute comme une probabilité
  //     empiriquement calibrée : elle est publiée sous son propre nom.
  // Le premier de la sélection enregistrée peut différer du maximum du
  // modèle, notamment à égalité. Ne jamais inventer un favori manquant.
  final String? numeroPremierIA =
      probabilites.numeroPlace ?? probabilites.numeroGagnant;
  bool incoherent = false;
  final bool effectifSuffisantPourCalibration = cles.length >= 2;

  for (final String numero in cles) {
    final double? pVictoire = distribution[numero];
    double? pPlacement;
    double? hPlacementHarville;

    if (places != null) {
      //   ── L'événement « ce cheval est dans les `places` premiers » ───────
      //
      //   C'est N4 (`probabilitePartielle`) avec `joues = {ce cheval}` et
      //   `minimumRequis = 1` : « au moins 1 des K premières places est
      //   occupée par ce cheval ». On passe par `probabilitesPourPari` — le
      //   module du §9 — pour ne pas réécrire une seconde fois la convention.
      final ProbabilitesPariIa calcul = probabilitesPourPari(
        typePari: 'Simple Placé',
        numeros: <String>[numero],
        probabilitesVictoireBrutes: distribution,
        nbPartants: nbPartants,
        // ★★ G.67 — LE MÊME NOMBRE DE PLACES QUE L'AFFICHAGE.
        placesReglementaires: places,
      );
      if (calcul.exploitable) {
        hPlacementHarville = calcul.probabiliteReussitePari;
        //   ★★ G.68 — LE RECALAGE N'EST APPLIQUÉ QUE DANS SON DOMAINE.
        if (numero == numeroPremierIA && effectifSuffisantPourCalibration) {
          final estimation = appliquerRecalage(
            probabilites.table,
            kEvenementPlacement,
            calcul.probabiliteReussitePari,
          );
          pPlacement = placementCoherent(placement: estimation,
              victoire: pVictoire,
              victoireCalibree: numero == probabilites.numeroGagnant
                  ? probabilites.probabiliteSimpleGagnant : null);
          incoherent = estimation != null && pPlacement == null;
        }
      }
    }

    parNumero[numero] = ProbabilitesCheval(
      numero: numero,
      probabiliteVictoire: pVictoire,
      probabilitePlacement: pPlacement,
      placesPayees: places ?? 0,
      probabilitePlacementHarville: hPlacementHarville,
      estPremierIA: numero == numeroPremierIA,
    );
  }

  return DistributionParCheval(
    parNumero: parNumero,
    placesPayees: places ?? 0,
    ordre: cles,
    motifPlacementIndisponible: places != null
        ? null
        : 'effectif réglementaire indéterminé (inscrits inconnus et '
            '$nbPartants partant(s) analysé(s) < 8) : aucune place payée '
            'ne peut être établie',
    // ★★ G.68 — le motif de la non-calibration est nommé, jamais tu.
    motifPlacementNonCalibre: incoherent ? kMotifPlacementIncoherent : (places != null && effectifSuffisantPourCalibration)
        ? 'seul le 1er cheval du classement IA est calibré au Placé : le '
            'recalage simple_place_gp a été ajusté sur « le 1er IA est payé '
            'au Placé » (g42, exact) et sur ce seul événement. Aux autres '
            'rangs, la probabilité de placement publiée est la Harville '
            'exacte, NON recalée — aucune calibration n\'y est démontrée.'
        : null,
  );
}

/// Nombre de places rémunérées, sous la règle de l'opérateur.
///
/// ⚠️ Fonction de LECTURE : elle DÉLÈGUE à `placesPayeesPlaces`, la règle
///    écrite une seule fois dans `probabilites_pari_ia.dart`. Elle existe pour
///    que l'affichage puisse nommer la règle sans importer le module de calcul
///    complet, et pour être testable seule. Aucune seconde écriture de la
///    règle n'est introduite.
int placesRemunereesPour(int nbInscrits) => placesPayeesPlaces(nbInscrits);
