// ═══════════════════════════════════════════════════════════════════════════
//  DIAGNOSTIC DÉCISIONNEL D4 — BLOC 2 (« Diagnostic IA »)
//
//  ── CE QUE CE MODULE FAIT, ET RIEN DE PLUS ────────────────────────────────
//  Il expose, pour une course et à un instant DONNÉ, ce que D4 a réellement
//  vu et décidé :
//    · les quatre probabilités calibrées du pari examiné ;
//    · le seuil effectivement appliqué et la probabilité comparée ;
//    · l'origine de l'arbitrage (D4 a statué / indisponible / hors périmètre) ;
//    · le motif d'abstention, quand il y en a un ;
//    · le motif d'indisponibilité de la distribution, quand il y en a un.
//
//  ── CE QU'IL NE FAIT PAS ──────────────────────────────────────────────────
//  · il ne décide RIEN : il appelle les modules existants et RAPporte ;
//  · il ne recalcule aucune probabilité : `probabilitesDecisionnelles` reste
//    le seul producteur, β reste `kS82BetaFige`, la table reste §8.4 ;
//  · il n'invente aucun seuil : il lit les sept constantes existantes ;
//  · il n'écrit rien, ne persiste rien, ne consulte aucune horloge ;
//  · il ne modifie AUCUN seuil pour rendre une recommandation visible.
//
//  ── TEMPORALITÉ ───────────────────────────────────────────────────────────
//  Le diagnostic est produit avec le θ et la table de l'INSTANT DE L'APPEL,
//  exactement comme le producteur de décision. Il n'est jamais employé pour
//  réécrire une décision historique : une fiche T0 se LIT, elle ne se
//  rediagnostique pas avec les paramètres d'aujourd'hui.
// ═══════════════════════════════════════════════════════════════════════════

import '../models/zt_models.dart';
import 'ia_memory_models.dart' show SeuilsConfianceAdaptatifs;
import 'recherche/decision_d4_course.dart' show ContexteD4, contexteD4PourCourse;
import 'recherche/arbitrage_decisionnel_d4.dart'
    show ArbitrageD4, OrigineArbitrageD4, arbitrerParD4;
import 'recherche/raccordement_seuils_d4.dart'
    show
        ProbabilitesDecisionnelles,
        MotifIndisponibiliteDecision,
        kEffectifMinimalDecisionnel;
import 'recherche/seuils_decisionnels_d4.dart'
    show
        kSeuilsD4Actifs,
        kD4SimpleGagnantProba,
        kD4CoteSimpleGagnantMax,
        kD4GagnantPlaceProbaGagnant,
        kD4GagnantPlaceProbaPlace,
        kD4SimplePlaceProba,
        kD4CoupleGagnantProba,
        kD4CouplePlaceProba,
        kD4TierceProba,
        kD4QuarteProba;
import 'recommandation_pari_service.dart'
    show RecommandationPari, cascadeRecommandation;

/// État de la distribution de probabilités, tel qu'un diagnostic doit le dire.
enum EtatDistributionD4 {
  /// La distribution est calculée : D4 peut statuer.
  disponible,

  /// Le champ est vide : aucun partant admissible.
  champVide,

  /// Moins de [kEffectifMinimalDecisionnel] partants : le pari n'existe pas.
  effectifInsuffisant,

  /// Aucune cote exploitable.
  coteInconnue,

  /// Le pari n'est pas dans le périmètre D4 (Quarté+, Quinté+).
  horsPerimetre,

  /// La distribution n'a pas pu être produite pour une autre raison.
  indetermine,

  /// Les seuils D4 sont désactivés : aucun diagnostic décisionnel n'a lieu.
  desactive,
}

/// Le diagnostic complet d'un pari pour une course, à un instant.
///
/// Toutes les grandeurs sont en LECTURE SEULE. Aucune n'entre dans une
/// décision : elles sont destinées à l'affichage expert et au Laboratoire.
class DiagnosticDecisionnelD4 {
  const DiagnosticDecisionnelD4({
    required this.etat,
    required this.seuilsActifs,
    required this.typeHistorique,
    required this.typeRetenu,
    required this.arbitrage,
    required this.contexte,
    required this.motifIndisponibilite,
    required this.seuilApplique,
    required this.probabiliteComparee,
  });

  /// État de la distribution, dit explicitement.
  final EtatDistributionD4 etat;

  /// État de l'interrupteur de PRODUCTION (`kSeuilsD4Actifs`), jamais un
  /// drapeau de test.
  final bool seuilsActifs;

  /// Ce que la cascade a produit, avant tout arbitrage.
  final String typeHistorique;

  /// Ce que D4 a retenu — identique à [typeHistorique] s'il n'a rien basculé.
  final String typeRetenu;

  /// L'arbitrage complet, `null` quand D4 n'a pas pu être produit.
  final ArbitrageD4? arbitrage;

  /// Le contexte scellé, `null` quand les seuils sont désactivés.
  final ContexteD4? contexte;

  /// Pourquoi la distribution manque, quand elle manque.
  final MotifIndisponibiliteDecision? motifIndisponibilite;

  /// Le seuil D4 réellement confronté.
  final double? seuilApplique;

  /// La probabilité réellement confrontée au seuil.
  final double? probabiliteComparee;

  /// D4 a-t-il changé la décision ?
  bool get aBascule => typeRetenu != typeHistorique;

  /// D4 a-t-il produit une abstention ?
  bool get estAbstentionD4 =>
      arbitrage != null &&
      arbitrage!.origine == OrigineArbitrageD4.d4AStatue &&
      aBascule;

  /// D4 a-t-il pu statuer (que ce soit pour confirmer ou pour abstenir) ?
  bool get d4AStatue =>
      arbitrage?.origine == OrigineArbitrageD4.d4AStatue;

  @override
  String toString() =>
      'DiagnosticDecisionnelD4(${etat.name}, actifs=$seuilsActifs, '
      'historique=$typeHistorique → retenu=$typeRetenu, '
      'P=${probabiliteComparee?.toStringAsFixed(4) ?? "—"}, '
      'seuil=${seuilApplique?.toStringAsFixed(4) ?? "—"})';
}

/// Les sept seuils D4, exposés EN LECTURE SEULE pour l'affichage expert.
///
/// Rendus tels quels depuis les constantes protégées : aucune valeur n'est
/// recopiée, aucun arrondi n'est appliqué. `null` signifie « ce type de pari
/// n'a pas de seuil de probabilité validé » (Quarté+).
class SeuilsD4Publies {
  const SeuilsD4Publies({
    required this.simpleGagnant,
    required this.coteSimpleGagnantMax,
    required this.gagnantPlaceGagnant,
    required this.gagnantPlacePlace,
    required this.simplePlace,
    required this.coupleGagnant,
    required this.couplePlace,
    required this.tierce,
    required this.quarte,
    required this.effectifMinimal,
  });

  final double simpleGagnant;
  final double coteSimpleGagnantMax;
  final double gagnantPlaceGagnant;
  final double gagnantPlacePlace;
  final double simplePlace;
  final double coupleGagnant;
  final double couplePlace;
  final double tierce;
  final double? quarte;
  final int effectifMinimal;

  /// Les valeurs RÉELLES du moteur. Aucune n'est recopiée à la main.
  static SeuilsD4Publies actuels() => const SeuilsD4Publies(
        simpleGagnant: kD4SimpleGagnantProba,
        coteSimpleGagnantMax: kD4CoteSimpleGagnantMax,
        gagnantPlaceGagnant: kD4GagnantPlaceProbaGagnant,
        gagnantPlacePlace: kD4GagnantPlaceProbaPlace,
        simplePlace: kD4SimplePlaceProba,
        coupleGagnant: kD4CoupleGagnantProba,
        couplePlace: kD4CouplePlaceProba,
        tierce: kD4TierceProba,
        quarte: kD4QuarteProba,
        effectifMinimal: kEffectifMinimalDecisionnel,
      );
}

/// Produit le diagnostic décisionnel d'une course à l'instant de l'appel.
///
/// [scoresClasses] doit être le classement employé par la cascade : le
/// diagnostic porte sur le pari RÉELLEMENT examiné, jamais sur un autre
/// classement (sinon il documenterait une décision qui n'a pas eu lieu).
///
/// [seuils] est requis pour rejouer la cascade brute ; [actifs] n'est employé
/// que par les tests et les rejeux documentés — en production il reste à sa
/// valeur par défaut, qui est `kSeuilsD4Actifs`.
DiagnosticDecisionnelD4 diagnostiquerDecisionD4({
  required ZtCourse course,
  required SeuilsConfianceAdaptatifs seuils,
  required List<ZtPartant> scoresClasses,
  bool actifs = kSeuilsD4Actifs,
}) {
  // ── ① Le classement est-il exploitable ? ─────────────────────────────────
  if (scoresClasses.isEmpty) {
    return DiagnosticDecisionnelD4(
      etat: EtatDistributionD4.champVide,
      seuilsActifs: actifs,
      typeHistorique: 'À surveiller',
      typeRetenu: 'À surveiller',
      arbitrage: null,
      contexte: null,
      motifIndisponibilite: MotifIndisponibiliteDecision.champVide,
      seuilApplique: null,
      probabiliteComparee: null,
    );
  }

  // ── ② La cascade brute, chemin de production inchangé ────────────────────
  final ZtPartant premier = scoresClasses.first;
  final RecommandationPari brut = cascadeRecommandation(
    course: course,
    seuils: seuils,
    scoreConf: premier.scoreIA,
    score2nd: scoresClasses.length >= 2 ? scoresClasses[1].scoreIA : null,
    score3: scoresClasses.length >= 3 ? scoresClasses[2].scoreIA : null,
    score4: scoresClasses.length >= 4 ? scoresClasses[3].scoreIA : null,
    coteTop: premier.coteDecimale,
  );

  // ── ③ Le contexte D4 — le producteur EXISTANT, rien d'autre ──────────────
  final ContexteD4? ctx = contexteD4PourCourse(course, seuilsActifs: actifs);
  if (ctx == null) {
    return DiagnosticDecisionnelD4(
      etat: EtatDistributionD4.desactive,
      seuilsActifs: actifs,
      typeHistorique: brut.typePari,
      typeRetenu: brut.typePari,
      arbitrage: null,
      contexte: null,
      motifIndisponibilite: null,
      seuilApplique: null,
      probabiliteComparee: null,
    );
  }

  final ProbabilitesDecisionnelles probs = ctx.probabilites;

  // ── ④ L'arbitrage — le module EXISTANT `arbitrerParD4` ───────────────────
  final ArbitrageD4 arb = arbitrerParD4(
    typePariHistorique: brut.typePari,
    probabilites: probs,
    seuilsActifs: actifs,
  );

  // ── ⑤ L'état de la distribution, traduit sans invention ──────────────────
  EtatDistributionD4 etat;
  if (probs.disponible) {
    etat = EtatDistributionD4.disponible;
  } else {
    switch (probs.motifIndisponibilite) {
      case MotifIndisponibiliteDecision.champVide:
        etat = EtatDistributionD4.champVide;
        break;
      case MotifIndisponibiliteDecision.effectifInsuffisant:
        etat = EtatDistributionD4.effectifInsuffisant;
        break;
      case MotifIndisponibiliteDecision.coteInconnue:
        etat = EtatDistributionD4.coteInconnue;
        break;
      case MotifIndisponibiliteDecision.horsPerimetreD4:
        etat = EtatDistributionD4.horsPerimetre;
        break;
      case MotifIndisponibiliteDecision.distributionIndisponible:
        etat = EtatDistributionD4.indetermine;
        break;
      case null:
        etat = EtatDistributionD4.indetermine;
        break;
    }
  }

  // ── ⑥ Ce qui a été comparé : lu dans l'arbitrage, jamais recalculé ───────
  //  `arbitrage.probabilite` et `arbitrage.seuilApplique` sont renseignés par
  //  `arbitrerParD4` LUI-MÊME. On ne les déduit pas d'une seconde lecture des
  //  probabilités : ce serait une deuxième source de vérité.
  return DiagnosticDecisionnelD4(
    etat: etat,
    seuilsActifs: actifs,
    typeHistorique: brut.typePari,
    typeRetenu: arb.typePari,
    arbitrage: arb,
    contexte: ctx,
    motifIndisponibilite: probs.motifIndisponibilite,
    seuilApplique: arb.seuilApplique,
    probabiliteComparee: arb.probabilite,
  );
}

/// Les quatre probabilités du pari susceptible d'être examiné, dans l'ordre
/// employé par les diagnostics : SG, SP, CG, CP. `null` = non calculée.
///
/// Rendues séparément pour qu'un écran puisse expliquer pourquoi un type
/// précis a été refusé, sans avoir à recalculer la distribution.
Map<String, double?> probabilitesParTypePari(ProbabilitesDecisionnelles p) =>
    <String, double?>{
      'Simple Gagnant': p.probabiliteSimpleGagnant,
      'Simple Placé': p.probabiliteSimplePlace,
      'Couplé Gagnant': p.probabiliteCoupleGagnant,
      'Couplé Placé': p.probabiliteCouplePlace,
      'Tiercé': p.probabiliteTierce,
    };
