/// ═══════════════════════════════════════════════════════════════════════════
///  CONSIGNE H / §2 — ARBITRAGE D4 DANS LE CHEMIN DÉCISIONNEL CANONIQUE
///
///  ── LE POINT D'ENTRÉE, IDENTIFIÉ PAR REMONTÉE DES APPELS  `[MESURÉ]`
///
///  `grep -rn "cascadeRecommandation" lib/` rend DIX appelants réels :
///
///      lib/screens/best_bet_screen.dart .............. recommandation affichée
///      lib/screens/conseils_screen.dart .............. conseils
///      lib/services/ia_pronostic_engine.dart ......... décision persistée
///      lib/services/ia_memory_service.dart ........... décision persistée
///      lib/services/data_refresh_service.dart ........ pronostic + persistance
///      lib/services/alert_service.dart ............... alertes
///      lib/services/widget_service.dart .............. widget d'écran d'accueil
///      lib/utils/premium_utils.dart .................. contenu premium
///      lib/widgets/bet_bottom_sheet.dart ............. ticket
///      lib/models/zt_models.dart ..................... documentation du champ
///
///  `cascadeRecommandation` EST donc le point d'entrée canonique : c'est la
///  seule fonction que tous les consommateurs interrogent pour connaître le
///  pari conseillé. Ce fichier s'y insère, et nulle part ailleurs.
///
///  ── LA CHAÎNE, TELLE QU'ELLE EST MAINTENANT COMPLÈTE ─────────────────────
///
///      score brut V6 authentique   (score_brut_v6.dart, poids projetés)
///                ↓  β = 0,0871
///      probabilités calibrées      (probabilitesDecisionnelles + Platt §8.4)
///                ↓
///      sept seuils D4              (verdictD4PourType, seuils verbatim)
///                ↓
///      cascade de recommandation   (cascadeRecommandation, EXISTANTE)
///                ↓
///      consommateurs de l'application
///
///  ── CE QUE CE FICHIER REFUSE DE FAIRE ────────────────────────────────────
///
///   · il ne RÉÉCRIT pas la cascade : il ajoute une ÉTAPE D'ARBITRAGE sur la
///     décision qu'elle a produite ;
///   · il ne fabrique aucune probabilité : quand la distribution est
///     indisponible, il CONSERVE la décision historique et le DIT ;
///   · il ne remplace pas un pari fermé par un autre (ARB-57.3) : le
///     changement de type est postérieur à la cascade et antérieur à
///     l'examen d'éligibilité, qui reste seul juge ;
///   · il ne touche NI `SeuilsConfianceAdaptatifs`, NI les scores, NI les
///     poids, NI les combinaisons de chevaux.
///
///  ── L'INDISPONIBILITÉ N'EST JAMAIS UNE VALEUR INVENTÉE ──────────────────
///
///  Trois issues distinctes, jamais confondues :
///    ① distribution indisponible  → décision historique CONSERVÉE + motif ;
///    ② probabilité de l'événement absente → décision historique CONSERVÉE ;
///    ③ probabilité disponible mais seuil NON satisfait → ABSTENTION motivée.
///
///  ⚠️ Le cas ③ est un vrai changement de comportement : c'est précisément ce
///     que le §2 demande (« les sept seuils doivent influencer effectivement
///     les décisions »). Il est prouvé par test, pas affirmé.
library;

import 'seuils_decisionnels_d4.dart';
import 'raccordement_seuils_d4.dart';

/// L'origine de la décision rendue, publiée pour qu'aucun consommateur ne
/// puisse croire que D4 a décidé là où il n'a pas pu.
enum OrigineArbitrageD4 {
  /// D4 a réellement statué : le seuil a été comparé à une probabilité
  /// calibrée disponible.
  d4AStatue,

  /// D4 n'a pas pu statuer : distribution ou probabilité indisponible. La
  /// décision historique est CONSERVÉE, jamais remplacée par un défaut.
  d4Indisponible,

  /// D4 n'a rien à dire sur ce type de pari (Quarté+, Quinté+ : « sans effet
  /// décisionnel validé »). La décision historique est conservée telle quelle.
  horsPerimetreD4,
}

/// Le résultat d'un arbitrage : la décision retenue et sa provenance.
///
/// ⚠️ La provenance n'est pas décorative : un écran qui afficherait un pari
///    issu d'une ABSTENTION D4 sans le dire présenterait une suppression comme
///    une décision métier ordinaire.
class ArbitrageD4 {
  const ArbitrageD4({
    required this.typePari,
    required this.origine,
    required this.motif,
    this.probabilite,
    this.seuilApplique,
    this.verdict,
  });

  /// Le `typePari` RETENU. Identique à l'entrée quand aucune bascule n'a lieu.
  final String typePari;

  final OrigineArbitrageD4 origine;

  /// Motif lisible, toujours renseigné — un booléen nu obligerait chaque
  /// consommateur à réinventer la justification.
  final String motif;

  /// La probabilité effectivement comparée au seuil, quand il y en a une.
  final double? probabilite;

  /// Le seuil D4 effectivement appliqué, quand il y en a un.
  final double? seuilApplique;

  /// Le verdict complet, conservé pour l'affichage et les diagnostics.
  final VerdictSeuilD4? verdict;

  bool get aBasculeSurD4 => origine == OrigineArbitrageD4.d4AStatue;
}

/// Libellé d'abstention, aligné sur celui de la cascade existante.
///
/// ⚠️ On réutilise `'À surveiller'`, déjà reconnu par `estAbstention`, la
///    persistance et le calendrier. Un libellé nouveau casserait ces
///    consommateurs sans rien apporter.
const String kLibelleAbstentionD4 = 'À surveiller';

/// ★ ARBITRE la décision de la cascade par les sept seuils D4.
///
/// [typePariHistorique] est EXACTEMENT ce que `cascadeRecommandation` vient de
/// produire. [probabilites] sont celles de `probabilitesDecisionnelles`, donc
/// issues du score brut V6 et de la table §8.4.
///
/// Rend un [ArbitrageD4] : soit la décision historique intacte, soit une
/// ABSTENTION motivée par un seuil non satisfait. Jamais un troisième pari.
ArbitrageD4 arbitrerParD4({
  required String typePariHistorique,
  required ProbabilitesDecisionnelles probabilites,
  bool seuilsActifs = kSeuilsD4Actifs,
}) {
  // ── ① Le drapeau est le SEUL interrupteur. Un seul endroit le porte. ──
  if (!seuilsActifs) {
    return ArbitrageD4(
      typePari: typePariHistorique,
      origine: OrigineArbitrageD4.horsPerimetreD4,
      motif: 'seuils D4 désactivés : décision historique conservée',
    );
  }

  // ── ② Distribution indisponible : on ne remplace RIEN. ────────────────
  if (!probabilites.disponible) {
    return ArbitrageD4(
      typePari: typePariHistorique,
      origine: OrigineArbitrageD4.d4Indisponible,
      motif: 'probabilités décisionnelles indisponibles '
          '(${probabilites.motifIndisponibilite?.name}) : '
          'décision historique conservée',
    );
  }

  // Le type reste dans le domaine D4 mais son événement n'est pas chiffrable.
  // Garder le contrat existant de D4 indisponible, sans inventer un verdict.
  if ((typePariHistorique == 'Simple Placé' ||
          typePariHistorique == 'Gagnant+Placé') &&
      probabilites.probabiliteSimplePlace == null &&
      (probabilites.placesPayeesRetenues == null || probabilites.motifPlacement != null)) {
    return ArbitrageD4(
      typePari: typePariHistorique,
      origine: OrigineArbitrageD4.d4Indisponible,
      motif: probabilites.motifPlacement ?? 'Placement indisponible (effectif réglementaire indéterminé ou '
          'insuffisant). Décision historique conservée.',
    );
  }

  // ── ③ Le verdict du type effectivement proposé. ────────────────────────
  final VerdictSeuilD4? verdict = verdictD4PourType(
    typePari: typePariHistorique,
    p: probabilites,
  );

  // Aucune règle pour ce type (Quarté+, Quinté+, libellés d'abstention) :
  // D4 n'a pas à s'y prononcer, la décision reste celle de la cascade.
  if (verdict == null) {
    return ArbitrageD4(
      typePari: typePariHistorique,
      origine: OrigineArbitrageD4.horsPerimetreD4,
      motif: 'aucun seuil D4 pour « $typePariHistorique » : '
          'décision historique conservée',
    );
  }

  // ── ④ Le seuil est satisfait : la décision est CONFIRMÉE par D4. ───────
  if (verdict.satisfait) {
    return ArbitrageD4(
      typePari: typePariHistorique,
      origine: OrigineArbitrageD4.d4AStatue,
      motif: verdict.motif,
      probabilite: _probabiliteComparee(verdict),
      seuilApplique: verdict.seuilApplique,
      verdict: verdict,
    );
  }

  // ── ⑤ Le seuil n'est PAS satisfait : ABSTENTION motivée. ───────────────
  //
  //  ⚠️ On ne cherche PAS un autre pari. Substituer un Couplé Placé à un
  //     Couplé Gagnant refusé serait inventer une décision que ni la cascade
  //     ni D4 n'ont prise. L'abstention est la seule issue qui ne fabrique
  //     rien — et c'est déjà le comportement de la cascade quand aucun seuil
  //     n'est atteint.
  return ArbitrageD4(
    typePari: kLibelleAbstentionD4,
    origine: OrigineArbitrageD4.d4AStatue,
    motif: 'abstention D4 : ${verdict.motif}',
    probabilite: _probabiliteComparee(verdict),
    seuilApplique: verdict.seuilApplique,
    verdict: verdict,
  );
}

/// La probabilité qui a réellement servi à comparer.
///
/// ⚠️ Le Gagnant+Placé peut être satisfait par sa branche « sinon » (P_SP) :
///    publier systématiquement P_SG donnerait un chiffre qui n'a pas décidé.
double? _probabiliteComparee(VerdictSeuilD4 v) =>
    v.probabiliteBranche ?? v.probabilitePlace ?? v.probabiliteGagnant;
