// ═══════════════════════════════════════════════════════════════════════════
//  §10 — RACCORDEMENT EFFECTIF : DE LA CALIBRATION §8.4 AUX SEPT SEUILS D4
//
//  ── POURQUOI CE FICHIER EXISTE ────────────────────────────────────────────
//
//  `seuils_decisionnels_d4.dart` sait TRADUIRE une probabilité en décision. Il
//  ne sait pas d'où vient cette probabilité : c'est voulu, il ne lit rien.
//  `recalibration_dynamique_store.dart` sait, lui, RESTAURER un objet de
//  calibration daté — mais aucun module ne faisait jusqu'ici la jointure.
//
//  Ce fichier fait exactement cette jointure, et rien de plus :
//
//    ZtCourse ──► distribution de victoire ──► probabilités N1–N6 (① §9)
//                                                      │
//                     recalage Platt de l'événement ───┤  (table §8.4)
//                                                      ▼
//                                        probabilités CALIBRÉES
//                                                      │
//                                        verdicts des sept seuils D4
//
//  ── LES TROIS GARANTIES QUE LE §10 EXIGE ICI ─────────────────────────────
//
//  ① « Remplacer le score affiché comme grandeur décisionnelle probabiliste
//     par les probabilités correctement calibrées. » → aucune fonction de ce
//     fichier ne compare un score à un seuil. Les seules grandeurs comparées
//     sont des probabilités issues du recalage Platt de la table.
//
//  ② « Raccorder effectivement la calibration initiale ET le mécanisme de
//     recalibration dynamique du §8.4 aux consommateurs prévus. » →
//     [FournisseurCalibrationDecisionnelle] sert la table : celle restaurée
//     par le magasin si elle est valide et cohérente, celle LIVRÉE de Fable
//     sinon. Aucune troisième provenance n'existe.
//
//  ③ « Vérifier la conservation du dernier état valide en cas d'échec ou
//     d'effectif insuffisant. » → un contenu illisible ne fait JAMAIS perdre
//     l'état livré (qui est le dernier état valide quand rien n'a été appris),
//     et un effectif insuffisant rend une ABSTENTION motivée, jamais une
//     probabilité inventée sur un champ incomplet.
// ═══════════════════════════════════════════════════════════════════════════

import '../../models/zt_models.dart';
import '../recalibration_dynamique_store.dart';
import 'calibration_probabilites.dart';
import 'pont_probabilites_pari.dart';
import 'probabilites_pari_ia.dart';
import 'recalibration_dynamique.dart';
import 'score_brut_v6.dart';
import 'seuils_decisionnels_d4.dart';

/// Nombre minimal de partants pour qu'une probabilité de pari soit calculable.
///
/// ⚠️ Ce n'est PAS un seuil D4 et ce n'est PAS une valeur nouvelle : c'est le
///    plus grand nombre de places nécessaires parmi les paris couverts ici
///    (Quinté+ : 5 places). En dessous, le pari n'existe pas au PMU et le
///    calcul n'aurait aucun sens. Aucune décision ne dépend d'un chiffre
///    inventé : la valeur est la profondeur de l'événement le plus exigeant.
const int kEffectifMinimalDecisionnel = 5;

/// Pourquoi une probabilité décisionnelle n'a pas pu être produite.
enum MotifIndisponibiliteDecision {
  /// La course n'a aucun partant admissible.
  champVide,

  /// Le champ compte moins de [kEffectifMinimalDecisionnel] partants.
  effectifInsuffisant,

  /// Aucune cote exploitable : D4 interdit le Simple Gagnant dans ce cas, et
  /// la table de décision doit pouvoir le DIRE au lieu de rendre un chiffre.
  coteInconnue,

  /// Le pari demandé ne figure pas parmi les sept seuils de D4.
  horsPerimetreD4,

  /// §2 : aucune distribution de victoire n'a pu être construite sur le score
  /// brut V6 — échelle de poids non conforme à la configuration (Σw ≠ 1),
  /// notes indisponibles, ou Softmax vide. Distinct de [motifIndisponibilite]
  /// de champ, pour qu'aucun consommateur ne puisse confondre « champ
  /// incomplet » et « grandeur non calculable ».
  distributionIndisponible,
}

/// Les probabilités décisionnelles d'une course, telles que les sept seuils
/// D4 les consomment.
///
/// ⚠️ CHAQUE CHAMP EST UNE PROBABILITÉ (0–1) DÉJÀ RECALIBRÉE, jamais un score,
///    jamais un pourcentage. L'affichage convertit ; le calcul non.
class ProbabilitesDecisionnelles {
  const ProbabilitesDecisionnelles({
    required this.probabiliteSimpleGagnant,
    required this.probabiliteSimplePlace,
    required this.probabiliteCoupleGagnant,
    required this.probabiliteCouplePlace,
    required this.probabiliteTierce,
    required this.table,
    required this.numeroGagnant,
    required this.numeroPlace,
    required this.coupleGagnant,
    required this.couplePlace,
    required this.tierce,
    this.motifIndisponibilite,
    this.coteGagnant,
    this.motifPlacement,
    this.distributionVictoire = const <String, double>{},
    this.nbInscritsReglementaires,
    this.placesPayeesRetenues,
  });

  /// Toutes les probabilités et les sélections sont ABSENTES : le champ était
  /// vide ou trop court. Ce n'est pas une erreur, c'est un refus motivé.
  factory ProbabilitesDecisionnelles.indisponible({
    required TableCalibrationDecisionnelle table,
    required MotifIndisponibiliteDecision motif,
  }) =>
      ProbabilitesDecisionnelles(
        probabiliteSimpleGagnant: null,
        probabiliteSimplePlace: null,
        probabiliteCoupleGagnant: null,
        probabiliteCouplePlace: null,
        probabiliteTierce: null,
        table: table,
        numeroGagnant: null,
        numeroPlace: null,
        coupleGagnant: const <String>[],
        couplePlace: const <String>[],
        tierce: const <String>[],
        motifIndisponibilite: motif,
      );

  /// `P_SG` recalibré : probabilité que le 1er du classement IA gagne.
  final double? probabiliteSimpleGagnant;

  /// `P_SP` recalibré : probabilité que le 1er du classement IA soit placé.
  final double? probabiliteSimplePlace;

  /// `P_CG` recalibré : probabilité que le couplé IA des deux premiers gagne.
  final double? probabiliteCoupleGagnant;

  /// `P_CP` recalibré : probabilité que le couplé IA soit dans les trois.
  final double? probabiliteCouplePlace;

  /// `P_T3` recalibré : convention de l'application pour le Tiercé
  /// (« au moins 2 des 3 premiers »), événement `tierce_critere`.
  final double? probabiliteTierce;

  /// La table qui a PRODUIT ces valeurs. Elle voyage avec elles : une
  /// probabilité dont on ignore la provenance n'est pas décisionnelle.
  final TableCalibrationDecisionnelle table;

  final String? numeroGagnant;
  final String? numeroPlace;
  final List<String> coupleGagnant;
  final List<String> couplePlace;
  final List<String> tierce;

  /// La cote du gagnant IA, quand elle est exploitable. `null` interdit le
  /// Simple Gagnant (D4 ne tranche pas sans cote).
  final double? coteGagnant;
  final String? motifPlacement;

  /// ★ AFFICHAGE UNIFIÉ DES PROBABILITÉS (§5 de la consigne) — la distribution
  ///   de victoire QUI A PRODUIT ces probabilités, telle que
  ///   `probabilitesVictoireEchelle` l'a rendue (somme 1).
  ///
  /// ⚠️ CHAMP ADDITIF, avec valeur par défaut VIDE : aucun appelant existant
  ///    n'a besoin de le renseigner, et un objet construit sans lui garde
  ///    exactement le comportement d'avant. Le producteur
  ///    `probabilitesDecisionnelles` le renseigne désormais.
  ///
  /// ── POURQUOI IL EST PUBLIÉ ICI, ET PAS RECALCULÉ AILLEURS ────────────────
  ///
  /// La probabilité de réussite COMPLÈTE d'un pari (Couplé, Tiercé, Quarté+…)
  /// exige la distribution ENTIÈRE, pas seulement les cinq probabilités déjà
  /// recalées. Sans ce champ, chaque écran aurait dû RECONSTRUIRE la
  /// distribution — donc choisir une échelle de score et un β, exactement ce
  /// que le §2 ferme (trois échelles, trois β dans le dépôt).
  ///
  /// En la publiant ici, la distribution voyage avec les probabilités qu'elle
  /// a produites : « une probabilité dont on ignore la provenance n'est pas
  /// décisionnelle ». Un consommateur d'affichage la LIT, il ne la fabrique
  /// jamais.
  final Map<String, double> distributionVictoire;

  /// ★★ G.67 — ANOMALIE 4 : L'EFFECTIF RÉGLEMENTAIRE QUI A GOUVERNÉ CES
  ///     PROBABILITÉS.
  ///
  /// ── POURQUOI IL VOYAGE AVEC ELLES ────────────────────────────────────────
  /// Le nombre de places payées au Simple Placé n'est pas une décoration : il
  /// entre dans N4 (`probabilitePartielle`) et change donc la VALEUR de
  /// `probabiliteSimplePlace`. Un consommateur qui rejoue la réussite complète
  /// d'un pari depuis ces probabilités (la capture T0 le fait, et
  /// `reussiteConserveePourSelection` aussi) DOIT employer le même nombre de
  /// places que le producteur. Sans ce champ, il n'aurait d'autre choix que de
  /// prendre `distributionVictoire.length` — c'est-à-dire de refaire
  /// exactement le défaut corrigé ici.
  ///
  /// ⚠️ `null` ⇒ INCONNU. Ce n'est pas « 8 par défaut » ni « la longueur de la
  ///    distribution » : c'est un fait non établi, et les appelants qui en
  ///    dépendent doivent REFUSER plutôt que supposer.
  ///
  /// ⚠️ CHAMP ADDITIF à valeur par défaut `null` : aucun appelant existant n'a
  ///    besoin de le renseigner, et un objet construit sans lui garde exactement
  ///    le comportement d'avant.
  final int? nbInscritsReglementaires;

  /// ★★ G.67 — LE NOMBRE DE PLACES PAYÉES EFFECTIVEMENT RETENU par le
  ///     producteur, c'est-à-dire celui qui a servi aux calculs et à
  ///     l'affichage. `null` quand il est indéterminé (moins de 4 inscrits,
  ///     inscrits inconnus et borne inférieure < 8).
  ///
  /// ⚠️ Publié ici pour qu'AUCUN consommateur n'ait à le recalculer : une
  ///    seconde application de la règle pourrait diverger de la première.
  final int? placesPayeesRetenues;

  final MotifIndisponibiliteDecision? motifIndisponibilite;

  bool get disponible => motifIndisponibilite == null;
}

/// Applique le recalage Platt de l'événement `evenement` à la probabilité
/// brute [h].
///
/// ⚠️ Si l'événement n'a pas de recalage dans [table], on rend `null` — on
///    n'applique pas un recalage d'un autre événement, et on ne rend pas `h`
///    tel quel comme si rien n'avait été recalibré.
double? appliquerRecalage(
  TableCalibrationDecisionnelle table,
  String evenement,
  double? h,
) {
  if (h == null || !h.isFinite || h <= 0.0 || h >= 1.0) {
    return null;
  }
  if (!table.parametres.betaDecisionnelValide ||
      !table.parametres.autorisePlatt(evenement)) {
    return null;
  }
  final Platt? p = table.parametres.platt[evenement];
  if (p == null || !p.estValide) {
    return null;
  }
  final double r = p.appliquer(h);
  if (!r.isFinite || r <= 0.0 || r >= 1.0) return null;
  return r;
}

enum EtatCoteD4 { absente, invalide, horsDomaine, exploitable }

({EtatCoteD4 etat, double? valeur}) qualifierCoteD4(String texte) {
  final brut = texte.trim();
  if (brut.isEmpty) return (etat: EtatCoteD4.absente, valeur: null);
  final double? c = double.tryParse(brut.replaceAll(',', '.'));
  if (c == null || !c.isFinite || c <= 0.0) {
    return (etat: EtatCoteD4.invalide, valeur: null);
  }
  // 99 peut être un prix authentique ou une ancienne sentinelle.
  // Le nombre seul ne permet pas de trancher. La règle D4 est inchangée.
  return (etat: c >= 99.0 ? EtatCoteD4.horsDomaine : EtatCoteD4.exploitable,
      valeur: c);
}

double? coteDecisionnelle(ZtPartant p) {
  final cote = qualifierCoteD4(p.cote);
  return cote.etat == EtatCoteD4.exploitable ? cote.valeur : null;
}

const String kMotifPlacementIncoherent =
    'Placement calibré indisponible. Estimation incompatible avec la victoire.';

/// Gagner implique être placé. Ne pas corriger le nombre par écrêtage.
double? placementCoherent({
  required double? placement,
  required double? victoire,
  double? victoireCalibree,
}) {
  if (placement == null || !placement.isFinite || placement < 0 ||
      placement > 1 || victoire == null) {
    return null;
  }
  for (final v in [victoire, victoireCalibree]) {
    if (v != null && (!v.isFinite || v < 0 || v > 1 ||
        v > placement + 1e-12)) {
      return null;
    }
  }
  return placement;
}

/// Calcule les cinq probabilités décisionnelles d'une course avec la [table]
/// fournie.
///
/// ── §2 : QUELLE GRANDEUR EST CALIBRÉE ICI, ET POURQUOI CE N'EST PLUS `scoreIA`
///
/// La décision est ARBITRÉE : « β initial de 0,0871 appliqué au score brut
/// V6 », avec les poids V6 APRÈS PROJECTION (Σw = 1). Ce n'est pas l'échelle
/// que ce fichier employait auparavant.
///
/// Avant : `distributionVictoireDepuisScores(course)` lisait `p.scoreIA` avec
/// `kBetaMesure20261216` (0,025733). Or aucune équivalence n'a été démontrée
/// entre cette échelle et la grandeur V6 de Fable ; et le β qui accompagne
/// l'échelle des poids effectifs du moteur (Σ = 1,26) est 0,061981, un
/// TROISIÈME nombre encore. Trois échelles, trois β, aucun raccordement
/// démontré : c'était précisément le défaut.
///
/// Maintenant : la distribution vient de [scoresBrutsV6], c'est-à-dire
/// `Σ wᵢ·noteᵢ` avec les poids projetés, et la température est celle de
/// l'OBJET DE CALIBRATION DATÉ (`table.parametres.beta`) — arbitrage D2
/// ligne 622 : « β lu dans l'objet de calibration daté (0,0871 au départ) ».
/// Cet objet porte 0,0871 tant qu'aucune réestimation n'a été acceptée, si
/// bien que le résultat numérique est inchangé dans ce cas ; il porte le β
/// réestimé dès qu'une récalibration armée l'a remplacé.
///
/// ── CE QUI N'EST PAS CHANGÉ ───────────────────────────────────────────────
///
///   · la SÉLECTION reste celle du classement de l'application
///     (`selectionIA`, donc `partantsParRangIA`) : on mesure la probabilité du
///     pari RÉELLEMENT proposé, pas celui d'un autre classement ;
///   · la convention de réussite reste celle de `probabilitesPourPari` (§9 ①) ;
///   · le recalage reste celui de l'ÉVÉNEMENT de la table §8.4 ;
///   · `scoreIA` reste le score AFFICHÉ, intact, et n'est plus la grandeur
///     décisionnelle probabiliste.
///
/// [theta] transporte un θ V6 EXPLICITE, exactement comme [scoresBrutsV6] le
/// permet déjà. Il n'est employé que par les chemins qui n'ont PAS accès au
/// singleton : l'isolate de `data_refresh_service` (un isolate a sa propre
/// mémoire, `IaMemoryService.instance.thetaV6` y serait `null` et le calcul
/// retomberait silencieusement sur l'a priori d'initialisation — donc sur un
/// θ périmé). Laissé `null`, le θ courant du service est employé : c'est le
/// chemin de tous les consommateurs qui vivent dans le processus principal.
///
/// ⚠️ Ce paramètre ne change AUCUNE grandeur : β vient de l'objet de
///    calibration daté (0,0871 au départ) et les poids restent projetés par la
///    chaîne de production. Il ne transporte que l'état θ que l'appelant a
///    capturé à SON instant.
///
/// [beta] n'est pas exposé : il n'existe qu'une β sur ce chemin, et la rendre
/// paramétrable rouvrirait la porte au croisement d'échelles que le §2 ferme.
ProbabilitesDecisionnelles probabilitesDecisionnelles({
  required ZtCourse course,
  required TableCalibrationDecisionnelle table,
  List<double>? theta,
}) {
  final List<ZtPartant> champ = course.partants
      .where((ZtPartant p) => !p.estHorsCourse)
      .toList();
  if (champ.isEmpty) {
    return ProbabilitesDecisionnelles.indisponible(
      table: table,
      motif: MotifIndisponibiliteDecision.champVide,
    );
  }
  if (champ.length < kEffectifMinimalDecisionnel) {
    return ProbabilitesDecisionnelles.indisponible(
      table: table,
      motif: MotifIndisponibiliteDecision.effectifInsuffisant,
    );
  }

  // ── §2 — LA GRANDEUR DÉCISIONNELLE : score brut V6, température β ────────
  final ScoresBrutsV6 bruts = scoresBrutsV6(course, theta: theta);
  if (!bruts.estDisponible || !bruts.echelleCoherente) {
    // Une échelle de poids qui ne vaut pas 1 n'est pas la configuration V6 :
    // on s'abstient plutôt que d'appliquer 0,0871 à une grandeur 26 % trop
    // grande. Le motif est nommé, jamais silencieux.
    return ProbabilitesDecisionnelles.indisponible(
      table: table,
      motif: MotifIndisponibiliteDecision.distributionIndisponible,
    );
  }
  // ★★ ARBITRAGE D2, LIGNE 622 (rendu par l'utilisateur — 17/12/2026) ───────
  //
  //   « Probabilité de victoire IA : p = softmax(β·S), β lu dans l'objet de
  //     calibration daté (0,0871 au départ). »
  //
  //   DÉFAUT MESURÉ AVANT CETTE CORRECTION : cette fonction employait la
  //   CONSTANTE gelée `kS82BetaFige`, jamais `table.parametres.beta`. Or
  //   `table` est l'objet de calibration daté, qui porte précisément le β
  //   réestimé par la calibration dynamique. Conséquence mesurée : un β
  //   réestimé, armé, persisté, restauré et servi par
  //   `servirTableDecisionnelle` n'entrait dans AUCUNE formule — seuls les
  //   sept recalages Platt étaient consommés (`appliquerRecalage`). Le
  //   raccordement était donc complet en apparence et inerte en fait : la
  //   « présence d'un β réestimé dans la provenance » ne prouvait rien de son
  //   utilisation numérique.
  //
  //   CE QUI CHANGE, ET CE QUI NE CHANGE PAS :
  //     · β est désormais LU dans l'objet de calibration daté. Tant qu'aucune
  //       réestimation n'est acceptée, cet objet est celui de Fable et β vaut
  //       0,0871 : les résultats sont STRICTEMENT inchangés.
  //     · Aucune formule n'est modifiée : c'est le même Softmax
  //       `probabilitesVictoireEchelle`, seule la provenance de β change.
  //     · Le repli sur la table complète se fait avant cet appel.
  //       Un objet injecté invalide ne doit pas produire un couple hybride.
  if (!table.parametres.betaDecisionnelValide) {
    return ProbabilitesDecisionnelles.indisponible(
      table: table,
      motif: MotifIndisponibiliteDecision.distributionIndisponible,
    );
  }
  final double betaEmployee = table.parametres.beta;
  final Map<String, double> distribution =
      probabilitesVictoireEchelle(bruts.scores, beta: betaEmployee);
  if (distribution.isEmpty) {
    return ProbabilitesDecisionnelles.indisponible(
      table: table,
      motif: MotifIndisponibiliteDecision.distributionIndisponible,
    );
  }

  final int nbPartants = distribution.length;

  // ── ★★ G.67 — ANOMALIE 4 : L'EFFECTIF RÉGLEMENTAIRE DE LA COURSE ─────────
  //
  //   `nbPartants` ci-dessus est la LONGUEUR DE L'UNIVERS PROBABILISTE. Ce
  //   n'est PAS l'effectif réglementaire : le règlement PMU compte les
  //   INSCRITS (`nombreDeclaresPartants`, ARB-57), non-partants compris.
  //
  //   `[MESURÉ]` Avec 8 inscrits dont 1 non-partant, il reste 7 chevaux
  //   analysés ; l'ancien code transmettait `nbPartants = 7` à
  //   `probabilitesPourPari`, qui en déduisait 2 places payées — tandis que
  //   l'affichage, lui, en annonçait 3 (calculées sur les inscrits). Deux
  //   nombres de places pour une seule course, dans le même objet.
  //
  //   `placesPayeesReglementaires` est la marche déjà arbitrée (ARB-57) :
  //     ① inscrits connus  ⇒ la règle de l'opérateur, telle quelle ;
  //     ② inscrits inconnus ⇒ `nbPartants` est une borne INFÉRIEURE des
  //        inscrits : à 8 partants analysés, 3 places sont certaines ;
  //     ③ sinon ⇒ INDÉTERMINÉ (`null`), et AUCUNE probabilité de placement
  //        n'est publiée.
  //
  //   ⚠️ On n'assimile JAMAIS la longueur de la distribution à l'effectif
  //      réglementaire, et un cheval NON ANALYSÉ n'est pas un non-partant.
  final int? placesReglementaires = placesPayeesReglementaires(
    nbInscrits: course.nombreDeclaresPartants,
    nbPartantsAnalyses: nbPartants,
  );

  final List<String> top1 = selectionIA(course, 1);
  final List<String> top2 = selectionIA(course, 2);
  final List<String> top3 = selectionIA(course, 3);
  if (top3.length < 3) {
    return ProbabilitesDecisionnelles.indisponible(
      table: table,
      motif: MotifIndisponibiliteDecision.effectifInsuffisant,
    );
  }

  // ── Les cinq événements, chacun avec SA convention (① du §9) ─────────────
  //
  // ⚠️ On réutilise `probabilitesPourPari` : la convention de réussite n'est
  //    pas réécrite ici. Une seconde écriture de la même convention finirait
  //    par diverger de la première.
  final ProbabilitesPariIa sg = probabilitesPourPari(
    typePari: 'Simple Gagnant',
    numeros: top1,
    probabilitesVictoireBrutes: distribution,
    nbPartants: nbPartants,
    placesReglementaires: placesReglementaires,
  );
  // L'API historique déduit deux places de sept analysés si on lui
  // transmet null. Ici une indétermination doit rester explicite.
  final ProbabilitesPariIa? sp = placesReglementaires == null
      ? null
      : probabilitesPourPari(
    typePari: 'Simple Placé',
    numeros: top1,
    probabilitesVictoireBrutes: distribution,
    nbPartants: nbPartants,
    placesReglementaires: placesReglementaires,
  );
  final ProbabilitesPariIa cg = probabilitesPourPari(
    typePari: 'Couplé Gagnant',
    numeros: top2,
    probabilitesVictoireBrutes: distribution,
    nbPartants: nbPartants,
    placesReglementaires: placesReglementaires,
  );
  final ProbabilitesPariIa cp = probabilitesPourPari(
    typePari: 'Couplé Placé',
    numeros: top2,
    probabilitesVictoireBrutes: distribution,
    nbPartants: nbPartants,
    placesReglementaires: placesReglementaires,
  );
  final ProbabilitesPariIa t3 = probabilitesPourPari(
    typePari: 'Tiercé',
    numeros: top3,
    probabilitesVictoireBrutes: distribution,
    nbPartants: nbPartants,
    placesReglementaires: placesReglementaires,
  );

  // ── Recalage par ÉVÉNEMENT (§8.4) ────────────────────────────────────────
  // L'événement est celui sur lequel le recalage a été AJUSTÉ : appliquer
  // celui du Gagnant à un Tiercé serait une faute d'échelle silencieuse.
  final double? pSg =
      appliquerRecalage(table, 'simple_gagnant', sg.probabiliteReussitePronostic);
  final double? pSpEstime = appliquerRecalage(
      table, 'simple_place_gp', sp?.probabiliteReussitePronostic);
  final double? pSp = placementCoherent(placement: pSpEstime,
      victoire: top1.isEmpty ? null : distribution[top1.first],
      victoireCalibree: pSg);
  final double? pCg = appliquerRecalage(
      table, 'couple_gagnant', cg.probabiliteReussitePronostic);
  final double? pCp = appliquerRecalage(
      table, 'couple_place', cp.probabiliteReussitePronostic);
  final double? pT3 = appliquerRecalage(
      table, 'tierce_critere', t3.probabiliteReussitePronostic);

  final List<ZtPartant> parRang = course.partantsParRangIA
      .where((ZtPartant p) => !p.estHorsCourse)
      .toList();
  final ZtPartant? gagnant = parRang.isEmpty ? null : parRang.first;

  return ProbabilitesDecisionnelles(
    probabiliteSimpleGagnant: pSg,
    probabiliteSimplePlace: pSp,
    motifPlacement: pSpEstime != null && pSp == null
        ? kMotifPlacementIncoherent : null,
    probabiliteCoupleGagnant: pCg,
    probabiliteCouplePlace: pCp,
    probabiliteTierce: pT3,
    table: table,
    numeroGagnant: top1.isEmpty ? null : top1.first,
    numeroPlace: top1.isEmpty ? null : top1.first,
    coupleGagnant: top2,
    couplePlace: top2,
    tierce: top3,
    coteGagnant: gagnant == null ? null : coteDecisionnelle(gagnant),
    // ★ §5 : la distribution QUI A PRODUIT ces valeurs voyage avec elles. Elle
    //   n'est pas recalculée par le consommateur — elle est publiée ici, une
    //   seule fois, par le producteur unique.
    distributionVictoire: distribution,
    // ★★ G.67 — L'EFFECTIF RÉGLEMENTAIRE ET LES PLACES RETENUES VOYAGENT AUSSI.
    //   Un consommateur qui rejoue la réussite complète depuis ces probabilités
    //   (la capture T0, ou `reussiteConserveePourSelection`) emploie le MÊME
    //   nombre de places que le producteur, au lieu de reprendre
    //   `distribution.length` — c'est-à-dire au lieu de refaire le défaut.
    nbInscritsReglementaires: course.nombreDeclaresPartants,
    placesPayeesRetenues: placesReglementaires,
  );
}

/// Le verdict D4 d'un TYPE DE PARI, à partir des probabilités calculées.
///
/// Rend `null` quand le type n'a pas de seuil D4 — au premier rang desquels le
/// Quarté+, que D4 laisse « sans effet décisionnel validé ». `null` signifie
/// « aucune règle », et non « règle non satisfaite ».
VerdictSeuilD4? verdictD4PourType({
  required String typePari,
  required ProbabilitesDecisionnelles p,
}) {
  if (!p.disponible) return null;
  switch (typePari) {
    case 'Simple Gagnant':
      final double? pg = p.probabiliteSimpleGagnant;
      if (pg == null) return null;
      return verdictSimpleGagnantD4(probabiliteGagnant: pg, cote: p.coteGagnant);
    case 'Simple Placé':
      final double? pp = p.probabiliteSimplePlace;
      if (pp == null) return null;
      return verdictSimplePlaceD4(probabilitePlace: pp);
    case 'Gagnant+Placé':
      final double? pg = p.probabiliteSimpleGagnant;
      final double? pp = p.probabiliteSimplePlace;
      if (pg == null || pp == null) return null;
      return verdictGagnantPlaceD4(
        probabiliteGagnant: pg,
        probabilitePlace: pp,
        cote: p.coteGagnant,
      );
    case 'Couplé Gagnant':
      final double? cg = p.probabiliteCoupleGagnant;
      if (cg == null) return null;
      return verdictCoupleGagnantD4(probabiliteCouple: cg);
    case 'Couplé Placé':
      final double? cp = p.probabiliteCouplePlace;
      if (cp == null) return null;
      return verdictCouplePlaceD4(probabiliteCouplePlace: cp);
    case 'Tiercé':
    case 'Tiercé Ordre':
    case 'Tiercé Désordre':
      final double? t = p.probabiliteTierce;
      if (t == null) return null;
      return verdictTierceD4(probabiliteTierce: t, table: p.table);
    case 'Quarté+':
    case 'Quinté+':
      return verdictQuarteD4();
    default:
      return null;
  }
}

/// La table de calibration servie à la décision, et la TRACE de ce qui s'est
/// passé à la restauration.
///
/// ⚠️ CONSERVATION DU DERNIER ÉTAT VALIDE : cette classe ne rend JAMAIS une
///    table vide ni un objet partiel. Si le magasin ne restitue rien
///    d'exploitable, elle rend la table LIVRÉE — qui est alors, factuellement,
///    le dernier état valide puisque aucun autre n'a jamais été accepté.
class TableServie {
  const TableServie({
    required this.table,
    required this.etatRestauration,
    this.motif,
  });

  final TableCalibrationDecisionnelle table;
  final EtatRestaurationCalibration? etatRestauration;
  final String? motif;

  /// Vrai si la table vient d'une RÉESTIMATION effectivement relue.
  bool get vientDUneReestimation =>
      etatRestauration == EtatRestaurationCalibration.restaure &&
      table.estReestimee;

  @override
  String toString() => 'TableServie(${table.origine}, '
      'etat=${etatRestauration?.name ?? "aucun magasin"}'
      '${motif == null ? "" : ", $motif"})';
}

/// Sert la table de calibration utilisée par les seuils D4.
///
/// [magasin] est facultatif : sans magasin (tests, ou avant toute
/// initialisation du stockage), la table livrée est servie et c'est DIT.
///
/// ⚠️ Une réestimation est servie SEULEMENT si elle est cohérente, si son
///    schéma est connu et si ses pondérations correspondent encore aux
///    pondérations courantes ([ponderationsCourantes]). Une calibration
///    PÉRIMÉE n'est pas appliquée : elle décrirait une autre formule.
TableServie servirTableDecisionnelle({
  MagasinCalibration? magasin,
  Map<String, double>? ponderationsCourantes,
}) {
  final TableCalibrationDecisionnelle livree =
      TableCalibrationDecisionnelle.livree();
  if (magasin == null) {
    return TableServie(
      table: livree,
      etatRestauration: null,
      motif: 'aucun magasin : table livrée de Fable',
    );
  }
  final RestaurationCalibration r = magasin.restaurer();
  switch (r.etat) {
    case EtatRestaurationCalibration.absent:
      return TableServie(
        table: livree,
        etatRestauration: r.etat,
        motif: 'aucune calibration persistée : table livrée de Fable',
      );
    case EtatRestaurationCalibration.illisible:
      // ★ LE DERNIER ÉTAT VALIDE EST CONSERVÉ : on ne sert pas un objet
      //   illisible, et on n'efface rien — le contenu reste sur le disque
      //   pour un diagnostic ultérieur.
      return TableServie(
        table: livree,
        etatRestauration: r.etat,
        motif: 'calibration illisible (${r.motif}) : table livrée conservée',
      );
    case EtatRestaurationCalibration.restaure:
      final ObjetCalibrationDate? objet = r.objet;
      if (objet == null) {
        return TableServie(
          table: livree,
          etatRestauration: r.etat,
          motif: 'restauration sans objet : table livrée conservée',
        );
      }
      if (ponderationsCourantes != null &&
          objet.estPerimeePour(ponderationsCourantes)) {
        return TableServie(
          table: livree,
          etatRestauration: r.etat,
          motif: 'calibration PÉRIMÉE (pondérations changées) : '
              'table livrée conservée',
        );
      }
      // ★★ G.66 — ANOMALIE 3 : UNE CALIBRATION RÉESTIMÉE DONT LA COHÉRENCE
      //     PLATT N'EST PAS DÉMONTRÉE N'EST PAS SERVIE.
      //
      //   Une calibration réestimée persistée AVANT G.66 porte des paramètres
      //   Platt ajustés à `kS82BetaFige` (0,0871) alors que son β publié
      //   diffère : c'est le défaut même de l'anomalie 3, et `depuisJson` la
      //   DÉCLARE désormais (`plattSurBetaPublie == false`) plutôt que de la
      //   certifier. Le repli est le mécanisme DÉJÀ EN PLACE : la table livrée
      //   de Fable, qui est le dernier état valide, avec un motif nommé.
      //
      //   ⚠️ Rien n'est effacé : l'objet reste sur le disque pour diagnostic, et
      //      la persistance / le refus restent ceux du magasin.
      if (!objet.parametres.betaDecisionnelValide) {
        return TableServie(
          table: livree,
          etatRestauration: r.etat,
          motif: 'β hors domaine, table complète livrée conservée',
        );
      }
      if (objet.estReestimee && !objet.plattSurBetaPublie) {
        return TableServie(
          table: livree,
          etatRestauration: r.etat,
          motif: 'calibration réestimée dont la cohérence Platt n\'est pas '
              'démontrée (antérieure à G.66) : table livrée conservée',
        );
      }
      final TableCalibrationDecisionnelle? t =
          TableCalibrationDecisionnelle.depuisObjet(objet);
      if (t == null) {
        return TableServie(
          table: livree,
          etatRestauration: r.etat,
          motif: 'objet incohérent : table livrée conservée',
        );
      }
      return TableServie(table: t, etatRestauration: r.etat);
  }
}
