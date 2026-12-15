// ignore_for_file: depend_on_referenced_packages
import '../utils/format_euros.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Calculateur de gains PMU — Pronostic Hippique
//
// ══════════════════════════════════════════════════════════════════
//  RÈGLES PMU OFFICIELLES :
//
//  SIMPLE GAGNANT / SIMPLE PLACÉ
//    • Cote publiée en temps réel par PMU avant le départ
//    • Gain = mise × cote (cote réelle récupérée via API)
//    • Ces cotes sont VRAIES et disponibles avant la course
//
//  TIERCÉ / QUARTÉ+ / QUINTÉ+
//    • PMU NE PUBLIE PAS de cote avant la course pour les combinés
//    • Le dividende est calculé APRÈS la course par mutualisation
//    • Le gain dépend du total parié et du nombre de gagnants
//    • → On affiche une BANDE EMPIRIQUE observée, jamais une prévision
//    • → Après la course, on récupère le vrai dividende PMU via API
//
// ══════════════════════════════════════════════════════════════════
//  ★ PC-08 / NA-19 — BANDES EMPIRIQUES, MESURÉES. (remplace les anciennes
//    « fourchettes » dont AUCUNE source n'avait été retrouvée)
//
//  SOURCE — dividendes OFFICIELS de `rapports-definitifs`, corpus privé
//  `recherche_math/corpus/rapports/` (2 614 fichiers de rapports) :
//    • période : du 01/10/2026 au 31/10/2026 (72 journées distinctes) ;
//    • effectif : 72 courses portant Tiercé, Quarté+ et Quinté+ officiels ;
//    • unité   : tous les montants sont des dividendes **pour 1 € de mise**
//                (`dividende` / `dividendeUnite = PourUnEuro`), puis
//                multipliés par la mise demandée ;
//    • les rapports « Ordre », « Désordre », « Bonus » sont DISTINGUÉS :
//      un même type de pari porte plusieurs lignes, aux ordres de grandeur
//      totalement différents. Les confondre serait une faute.
//
//  ⚠️ CE QUE CES BANDES SONT, ET CE QU'ELLES NE SONT PAS
//    • CE SONT des **quantiles observés** (p10 / médiane / p90) sur un
//      échantillon historique : « dans les 72 courses observées, 10 % des
//      dividendes ont été inférieurs à p10, 50 % inférieurs à la médiane,
//      90 % inférieurs à p90 ».
//    • CE NE SONT **PAS** des intervalles de confiance : il n'y a aucune
//      garantie sur la couverture d'une valeur future.
//    • CE NE SONT **PAS** une prévision du gain de la prochaine course. Le
//      dividende dépend de la masse pariée et du nombre de gagnants, deux
//      grandeurs inconnues avant l'arrivée.
//    • 72 courses sont une PREMIÈRE BASE EMPIRIQUE, pas une validation
//      scientifique définitive. Les déciles extrêmes (p10/p90) reposent sur
//      ~7 observations chacun.
//
//  ⚠️ LE « FACTEUR COTE » A ÉTÉ SUPPRIMÉ, ET VOICI POURQUOI.
//    L'ancien code multipliait toutes les bornes par
//    `(coteMoy / 10).clamp(0.5, 5.0)` : un facteur linéaire en la cote
//    moyenne, borné par des valeurs arbitraires, sans aucune source.
//    MESURE sur 71 courses appariables aux cotes réelles :
//      corrélation ln(cote moyenne des 3 premiers) ↔ ln(dividende Tiercé
//      désordre) = **+0,362**, soit **R² = 0,131** : 13 % de la variance
//      seulement, avec une élasticité estimée ≈ 3,1 — TRÈS loin du
//      coefficient 1/10 linéaire employé. Ce facteur n'était donc pas
//      seulement sans source : il était MAL SPÉCIFIÉ.
//    ⚠️ Et cette élasticité n'est PAS réintroduite ici : un R² de 13 %
//       ne permet pas une estimation individuelle fiable. On préfère une
//       bande large et honnête à une précision simulée. Une éventuelle
//       régression quantile documentée est consignée pour Fable 5.2.
//
//  ⚠️ AUCUN MOTEUR OFFICIEL N'EST TOUCHÉ : `moteur_gain_pmu.dart` et la
//     chaîne financière officielle n'importent PAS ce fichier (vérifié).
//     Aucun score, poids, seuil, mise réelle ni apprentissage ne dépend
//     de ces montants — ils ne servent qu'à l'ESTIMATION AFFICHÉE.
// ══════════════════════════════════════════════════════════════════
// ─────────────────────────────────────────────────────────────────────────────

/// ★ PC-08 / NA-19 — bande empirique d'un rapport, en € **par euro de mise**.
///
/// `null` partout ⇒ catégorie sans données suffisantes ⇒ l'appelant DOIT
/// afficher « estimation non disponible » plutôt qu'un chiffre inventé.
class BandeEmpiriqueDividende {
  /// Quantile 10 % des dividendes observés (€ par € misé).
  final double? p10;

  /// Quantile 50 % — médiane observée.
  final double? mediane;

  /// Quantile 90 % des dividendes observés.
  final double? p90;

  /// Nombre d'observations (lignes de rapport) ayant servi.
  final int effectif;

  /// Nombre de courses distinctes ayant servi.
  final int nbCourses;

  const BandeEmpiriqueDividende({
    required this.p10,
    required this.mediane,
    required this.p90,
    required this.effectif,
    required this.nbCourses,
  });

  /// Catégorie sans données suffisantes : aucune valeur n'est fabriquée.
  static const BandeEmpiriqueDividende indisponible = BandeEmpiriqueDividende(
    p10: null,
    mediane: null,
    p90: null,
    effectif: 0,
    nbCourses: 0,
  );

  bool get estDisponible =>
      p10 != null && mediane != null && p90 != null && effectif > 0;

  /// Bande mise à l'échelle de la mise réelle. Rend `null` si indisponible :
  /// l'appelant ne reçoit jamais un 0 déguisé en donnée.
  (double, double, double)? pourMise(double mise) {
    if (!estDisponible || mise <= 0) return null;
    return (p10! * mise, mediane! * mise, p90! * mise);
  }
}

class GainCalculator {

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ PC-08 — BANDES EMPIRIQUES MESURÉES (voir l'en-tête du fichier)
  //
  //  Montants en € POUR 1 € DE MISE (quantiles p10 / médiane / p90).
  //  Effectifs et période sont portés par les constantes pour être affichés.
  // ══════════════════════════════════════════════════════════════════════════

  /// Période d'observation des dividendes officiels.
  static const String kPeriodeBandesPc08 = '01/10/2026 → 31/10/2026';
  /// Nombre de journées distinctes du corpus.
  static const int kNbJourneesBandesPc08 = 72;

  /// Tiercé — rapport DÉSORDRE. n = 72 lignes sur 72 courses.
  static const BandeEmpiriqueDividende kTierceDesordre = BandeEmpiriqueDividende(
    p10: 11.60, mediane: 62.15, p90: 352.28, effectif: 72, nbCourses: 72,
  );

  /// Tiercé — rapport ORDRE. n = 72 lignes sur 72 courses.
  static const BandeEmpiriqueDividende kTierceOrdre = BandeEmpiriqueDividende(
    p10: 73.80, mediane: 395.30, p90: 2044.75, effectif: 72, nbCourses: 72,
  );

  /// Quarté+ — rapport DÉSORDRE. n = 73 lignes sur 72 courses.
  static const BandeEmpiriqueDividende kQuarteDesordre = BandeEmpiriqueDividende(
    p10: 33.84, mediane: 172.50, p90: 1292.04, effectif: 73, nbCourses: 72,
  );

  /// Quarté+ — rapport ORDRE. n = 58 lignes sur 57 courses.
  /// ⚠️ Effectif moindre : tous les Quarté+ n'ont pas de rapport « Ordre »
  ///    (aucun gagnant dans l'ordre). Ce n'est pas une donnée manquante par
  ///    accident, c'est la structure du jeu — et cela BIAISE la bande vers
  ///    le haut, puisqu'un ordre non trouvé ne produit aucun dividende.
  static const BandeEmpiriqueDividende kQuarteOrdre = BandeEmpiriqueDividende(
    p10: 397.61, mediane: 1885.65, p90: 6276.87, effectif: 58, nbCourses: 57,
  );

  /// Quinté+ — rapport DÉSORDRE. n = 73 lignes sur 72 courses.
  static const BandeEmpiriqueDividende kQuinteDesordre = BandeEmpiriqueDividende(
    p10: 31.96, mediane: 237.60, p90: 5169.32, effectif: 73, nbCourses: 72,
  );

  /// Quinté+ — rapport ORDRE. n = 57 lignes sur 55 courses.
  /// ⚠️ Même biais structurel que le Quarté+ Ordre : un ordre sans gagnant
  ///    ne publie pas de rapport.
  static const BandeEmpiriqueDividende kQuinteOrdre = BandeEmpiriqueDividende(
    p10: 2644.40, mediane: 15940.60, p90: 89424.64, effectif: 57, nbCourses: 55,
  );

  /// Quinté+ — rapport BONUS 4 sur 5. n = 364 lignes sur 72 courses
  /// (plusieurs lignes par course : une par combinaison 4/5 payée).
  static const BandeEmpiriqueDividende kQuinteBonus4sur5 =
      BandeEmpiriqueDividende(
    p10: 2.80, mediane: 7.40, p90: 39.20, effectif: 364, nbCourses: 72,
  );

  /// Mention affichable : ce que la bande EST.
  static const String kMentionBandeEmpirique =
      'Bande empirique : quantiles 10 %, 50 % et 90 % des dividendes '
      'officiels observés du ${'01/10/2026'} au 31/10/2026 (72 journées, '
      '72 courses). Observation historique — ce n\'est ni une prévision du '
      'gain de la prochaine course, ni un intervalle de confiance.';

  /// Mention affichable quand aucune donnée ne permet d'estimer.
  static const String kMentionEstimationIndisponible =
      'Estimation non disponible — données insuffisantes.';

  // ─── Simple Gagnant ──────────────────────────────────────────────────────────
  // Cote RÉELLE récupérée depuis l'API PMU. Gain = mise × cote.
  static GainResult simpleGagnant(double mise, double coteGagnant) {
    if (mise <= 0 || coteGagnant <= 1) {
      return GainResult.zero(TypePariCalc.simpleGagnant, mise);
    }
    final retour = mise * coteGagnant;
    final gainNet = retour - mise;
    return GainResult(
      type: TypePariCalc.simpleGagnant,
      mise: mise,
      coteUtilisee: coteGagnant,
      gainNet: gainNet,
      retourTotal: retour,
      scenarioPessimiste: -mise,
      estFourchette: false,
      explication:
          'Cote réelle PMU × mise\n'
          'Si N°X arrive 1er → retour ${_fmt(retour)} (gain net ${_fmtGain(gainNet)})\n'
          'Si N°X arrive 2e ou plus → perte ${_fmtGain(-mise)}',
    );
  }

  // ─── Simple Placé ─────────────────────────────────────────────────────────────
  // Cote Placé calculée depuis la cote Gagnant réelle PMU.
  static GainResult place(double mise, double coteGagnant, int nbPartants) {
    if (mise <= 0 || coteGagnant <= 1) {
      return GainResult.zero(TypePariCalc.place, mise);
    }
    final cotePlace = _cotePlace(coteGagnant, nbPartants);
    final retour = mise * cotePlace;
    final gainNet = retour - mise;
    return GainResult(
      type: TypePariCalc.place,
      mise: mise,
      coteUtilisee: cotePlace,
      gainNet: gainNet,
      retourTotal: retour,
      scenarioPessimiste: -mise,
      estFourchette: false,
      explication:
          'Cote Placé ≈ ×${cotePlace.toStringAsFixed(2)} (cote Gagnant ÷ diviseur PMU)\n'
          'Si top 3 → retour ${_fmt(retour)} (gain net ${_fmtGain(gainNet)})\n'
          'Si 4e ou moins → perte ${_fmtGain(-mise)}',
    );
  }

  // ─── Gagnant + Placé ──────────────────────────────────────────────────────────
  static GainResult gagnantEtPlace(double mise, double coteGagnant, int nbPartants) {
    if (mise <= 0 || coteGagnant <= 1) {
      return GainResult.zero(TypePariCalc.gagnantEtPlace, mise * 2);
    }
    final miseReelle = mise * 2;
    final cotePlace = _cotePlace(coteGagnant, nbPartants);
    final retourSi1er = mise * coteGagnant + mise * cotePlace;
    final gainSi1er = retourSi1er - miseReelle;
    final retourSiPlace = mise * cotePlace;
    final gainSiPlace = retourSiPlace - miseReelle;
    return GainResult(
      type: TypePariCalc.gagnantEtPlace,
      mise: miseReelle,
      coteUtilisee: coteGagnant,
      gainNet: gainSi1er,
      gainSiPlace: gainSiPlace,
      retourTotal: retourSi1er,
      scenarioPessimiste: -miseReelle,
      estFourchette: false,
      explication:
          '⚠️ Mise réelle : ${_fmt(miseReelle)} (= ${_fmt(mise)} Gagnant + ${_fmt(mise)} Placé)\n'
          'Si 1er → +${_fmtGain(gainSi1er)} (Gagnant ×${coteGagnant.toStringAsFixed(2)} + Placé ×${cotePlace.toStringAsFixed(2)})\n'
          'Si 2e/3e → ${_fmtGain(gainSiPlace)} (seulement Placé encaissé)\n'
          'Si 4e+ → perte ${_fmtGain(-miseReelle)}',
    );
  }

  // ─── Couplé Gagnant ──────────────────────────────────────────────────────────
  static GainResult couple(double mise, double cote1, double cote2) {
    if (mise <= 0 || cote1 <= 1 || cote2 <= 1) {
      return GainResult.zero(TypePariCalc.couple, mise);
    }
    final gainBrut = mise * (cote1 - 1) * (cote2 - 1) * 0.75;
    final retour = mise + gainBrut;
    return GainResult(
      type: TypePariCalc.couple,
      mise: mise,
      coteUtilisee: cote1 * cote2 * 0.75,
      gainNet: gainBrut,
      retourTotal: retour,
      scenarioPessimiste: -mise,
      estFourchette: false,
      explication:
          '2 chevaux doivent être dans le top 2 (ordre libre)\n'
          'Gain estimé ≈ ${_fmtGain(gainBrut)}\n'
          'Dividende réel fixé par PMU après la course',
    );
  }

  // ─── Tiercé ──────────────────────────────────────────────────────────────────
  // Dividende INCONNU avant la course → bande EMPIRIQUE observée (PC-08).
  // Le facteur cote a été supprimé : voir l'en-tête du fichier.
  static GainResult tierce(double mise, List<double> cotes3, int nbPartants) {
    if (mise <= 0) return GainResult.zero(TypePariCalc.tierce, mise);

    final bOrdre = kTierceOrdre.pourMise(mise);
    final bDesordre = kTierceDesordre.pourMise(mise);
    // Données insuffisantes ⇒ on ne fabrique AUCUN montant.
    if (bOrdre == null || bDesordre == null) {
      return GainResult.zero(TypePariCalc.tierce, mise);
    }
    final (minOrdre, medOrdre, maxOrdre) = bOrdre;
    final (minDesordre, medDesordre, maxDesordre) = bDesordre;

    return GainResult(
      type: TypePariCalc.tierce,
      mise: mise,
      coteUtilisee: 0, // pas de cote unique pour les combinés
      gainNet: medOrdre - mise,
      gainSiDesordre: medDesordre - mise,
      retourTotal: medOrdre,
      scenarioPessimiste: -mise,
      estFourchette: true,
      fourchetteMinDesordre: minDesordre,
      fourchetteMaxDesordre: maxDesordre,
      fourchetteMedianeDesordre: medDesordre,
      fourchetteMinOrdre: minOrdre,
      fourchetteMaxOrdre: maxOrdre,
      fourchetteMedianeOrdre: medOrdre,
      explication:
          '3 chevaux dans le top 3\n'
          '⚠️ Dividende fixé par PMU après la course\n'
          'Désordre observé : ${_fmt(minDesordre)} → ${_fmt(maxDesordre)} '
          '(médiane ${_fmt(medDesordre)})\n'
          'Dans l\'ordre observé : ${_fmt(minOrdre)} → ${_fmt(maxOrdre)} '
          '(médiane ${_fmt(medOrdre)})\n'
          '$kMentionBandeEmpirique',
    );
  }

  // ─── Quarté+ ─────────────────────────────────────────────────────────────────
  static GainResult quarte(double mise, List<double> cotes4, int nbPartants) {
    if (mise <= 0) return GainResult.zero(TypePariCalc.quarte, mise);

    final bOrdre = kQuarteOrdre.pourMise(mise);
    final bDesordre = kQuarteDesordre.pourMise(mise);
    if (bOrdre == null || bDesordre == null) {
      return GainResult.zero(TypePariCalc.quarte, mise);
    }
    final (minOrdre, medOrdre, maxOrdre) = bOrdre;
    final (minDesordre, medDesordre, maxDesordre) = bDesordre;

    return GainResult(
      type: TypePariCalc.quarte,
      mise: mise,
      coteUtilisee: 0,
      gainNet: medOrdre - mise,
      gainSiDesordre: medDesordre - mise,
      retourTotal: medOrdre,
      scenarioPessimiste: -mise,
      estFourchette: true,
      fourchetteMinDesordre: minDesordre,
      fourchetteMaxDesordre: maxDesordre,
      fourchetteMedianeDesordre: medDesordre,
      fourchetteMinOrdre: minOrdre,
      fourchetteMaxOrdre: maxOrdre,
      fourchetteMedianeOrdre: medOrdre,
      explication:
          '4 chevaux dans le top 4\n'
          '⚠️ Dividende fixé par PMU après la course\n'
          'Désordre observé : ${_fmt(minDesordre)} → ${_fmt(maxDesordre)} '
          '(médiane ${_fmt(medDesordre)})\n'
          'Dans l\'ordre observé : ${_fmt(minOrdre)} → ${_fmt(maxOrdre)} '
          '(médiane ${_fmt(medOrdre)})\n'
          '$kMentionBandeEmpirique',
    );
  }

  // ─── Quinté+ ─────────────────────────────────────────────────────────────────
  static GainResult quinte(double mise, List<double> cotes5, int nbPartants) {
    if (mise <= 0) return GainResult.zero(TypePariCalc.quinte, mise);

    final bOrdre = kQuinteOrdre.pourMise(mise);
    final bDesordre = kQuinteDesordre.pourMise(mise);
    final bBonus = kQuinteBonus4sur5.pourMise(mise);
    if (bOrdre == null || bDesordre == null || bBonus == null) {
      return GainResult.zero(TypePariCalc.quinte, mise);
    }
    final (minOrdre, medOrdre, maxOrdre) = bOrdre;
    final (minDesordre, medDesordre, maxDesordre) = bDesordre;
    final (min4sur5, med4sur5, max4sur5) = bBonus;

    return GainResult(
      type: TypePariCalc.quinte,
      mise: mise,
      coteUtilisee: 0,
      gainNet: medOrdre - mise,
      gainSiDesordre: medDesordre - mise,
      gainBonus4sur5: med4sur5,
      retourTotal: medOrdre,
      scenarioPessimiste: -mise,
      estFourchette: true,
      fourchetteMinDesordre: minDesordre,
      fourchetteMaxDesordre: maxDesordre,
      fourchetteMedianeDesordre: medDesordre,
      fourchetteMinOrdre: minOrdre,
      fourchetteMaxOrdre: maxOrdre,
      fourchetteMedianeOrdre: medOrdre,
      fourchetteMin4sur5: min4sur5,
      fourchetteMax4sur5: max4sur5,
      fourchetteMediane4sur5: med4sur5,
      explication:
          '5 chevaux dans le top 5\n'
          '⚠️ Dividende fixé par PMU après la course\n'
          'Désordre observé : ${_fmt(minDesordre)} → ${_fmt(maxDesordre)} '
          '(médiane ${_fmt(medDesordre)})\n'
          'Dans l\'ordre observé : ${_fmt(minOrdre)} → ${_fmt(maxOrdre)} '
          '(médiane ${_fmt(medOrdre)})\n'
          '4/5 bons observé : ${_fmt(min4sur5)} → ${_fmt(max4sur5)} '
          '(médiane ${_fmt(med4sur5)})\n'
          '$kMentionBandeEmpirique',
    );
  }

  // ─── Utilitaires ─────────────────────────────────────────────────────────────

  static double _cotePlace(double coteGagnant, int nbPartants) {
    if (coteGagnant <= 0) return 1.10;
    final diviseur = nbPartants >= 8 ? 4.0 : nbPartants >= 5 ? 3.0 : 2.0;
    final cotePlace = (coteGagnant - 1) / diviseur + 1;
    // ★ Fix : si coteGagnant est très faible (ex: 1.1), coteGagnant * 0.65 < 1.10
    // → clamp(min, max) avec min > max → crash "Invalid argument(s)"
    // Solution : s'assurer que max >= min avant le clamp
    final maxClamp = (coteGagnant * 0.65).clamp(1.10, double.infinity);
    return cotePlace.clamp(1.10, maxClamp);
  }

  static double cotePlaceDepuisGagnant(double coteGagnant, int nbPartants) {
    return _cotePlace(coteGagnant, nbPartants);
  }

  // ★ É10 renforcée / NA-19 (PC-08) — PLUS AUCUNE « PROBABILITÉ » ICI.
  //
  // Ce calculateur rendait un `probabiliteEstimee` affiché « ~x % réussite » :
  //   • `1/cote` sans retrait du prélèvement (Σ des 1/cote d'une course > 1,
  //     donc chaque valeur surestimée) ;
  //   • tiercé = p1 × 0,75·p2 × 0,55·p3 : facteurs sans source et de sens
  //     INVERSE au modèle de Harville, où ils sont supérieurs à 1 ;
  //   • placé ×2,8 ; couplé ×6 ; quarté ×0,30 ; quinté ×0,20×0,30 : sans source.
  // Ces valeurs ne pouvaient pas être corrigées ici : ce calculateur ne reçoit
  // que la cote d'un cheval, jamais le champ, or la renormalisation exige
  // toutes les cotes. Le champ `probabiliteEstimee` est donc SUPPRIMÉ.
  // Les probabilités implicites du marché sont calculées, quand le champ le
  // permet, par `probabilite_pari_marche.dart` (renormalisation + Harville).
  // Aucun MONTANT de ce fichier n'a été modifié par cette correction.

  // ★ v9.93 POINT 3 : Critère de Kelly — mise optimale
  //
  // f* = (b×p - q) / b
  //   b = gain net par unité misée (cote - 1)
  //   p = probabilité estimée de gagner (0-1)
  //   q = probabilité de perdre (1 - p)
  //
  // Retourne la fraction OPTIMALE du bankroll à miser (0.0 - 1.0).
  // On applique un Kelly fractionnel (÷4) pour limiter la volatilité :
  //   Kelly plein → trop agressif pour des probabilités estimées imparfaites.
  //   Kelly ÷4 → fraction sûre, largement utilisée en pratique.
  //
  // Si kelly < 0 → pari sans espérance positive → ne pas miser (retourne 0).
  /// ★ É10 renforcée / PC-08 (NA-10) — Kelly n'a de sens qu'avec une
  /// PROBABILITÉ ÉTALONNÉE (entre 0 et 1, confrontée à des fréquences).
  ///
  /// Avant, l'appelant passait un score IA sur 100 : un score de 85 à la cote 4
  /// donnait un Kelly plein de 0,80 et une mise conseillée de 20 % de la
  /// bankroll, sans aucun fondement probabiliste. Un score n'est pas une
  /// probabilité et n'est jamais converti ici. Sans probabilité étalonnée
  /// (`null`), le résultat est 0 : aucune mise n'est conseillée.
  static double kellyFraction({
    required double cote,
    required double? probabiliteCalibree,
    double diviseur = 4.0,
  }) {
    final double? p = probabiliteCalibree;
    if (p == null || !(p > 0 && p < 1) || cote <= 1.0) return 0.0;
    final b = cote - 1.0;
    final kelly = (b * p - (1.0 - p)) / b;
    if (kelly <= 0) return 0.0;
    return (kelly / diviseur).clamp(0.0, 0.25);
  }

  /// Mise conseillée par Kelly en euros ; 0 sans probabilité étalonnée.
  static double miseConseilleeKelly({
    required double bankroll,
    required double cote,
    required double? probabiliteCalibree,
  }) {
    final fraction =
        kellyFraction(cote: cote, probabiliteCalibree: probabiliteCalibree);
    if (fraction <= 0) return 0.0;
    return (bankroll * fraction).clamp(1.0, bankroll * 0.25);
  }

  static String formatEuros(double montant) {
    if (montant.abs() >= 1000000) {
      return '${(montant / 1000000).toStringAsFixed(1)}M€';
    }
    if (montant.abs() >= 1000) {
      return '${(montant / 1000).toStringAsFixed(1)}k€';
    }
    return '${fmtEuros(montant)} €';
  }

  static String formatGain(double gain) {
    final prefix = gain >= 0 ? '+' : '';
    return '$prefix${fmtEuros(gain.abs())} €';
  }

  static String _fmt(double v) {
    if (v.abs() >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M€';
    if (v.abs() >= 1000) return '${(v / 1000).toStringAsFixed(0)}k€';
    return '${fmtEuros(v)} €';
  }
  static String _fmtGain(double v) => '${v >= 0 ? "+" : ""}${fmtEuros(v.abs())} €';
}

// ─── Modèles de résultat ──────────────────────────────────────────────────────

enum TypePariCalc {
  simpleGagnant,
  place,
  gagnantEtPlace,
  couple,
  tierce,
  quarte,
  quinte,
}

class GainResult {
  final TypePariCalc type;
  final double mise;
  final double coteUtilisee;
  final double gainNet;
  final double? gainSiPlace;
  final double? gainSiDesordre;
  final double? gainBonus4sur5;
  final double retourTotal;
  final double scenarioPessimiste;
  final String explication;

  /// true = paris combiné → fourchette affichée, pas un gain exact
  final bool estFourchette;

  /// ★ PC-08 — BANDES EMPIRIQUES pour Tiercé/Quarté/Quinté (null sinon).
  ///
  /// `Min` = quantile 10 %, `Mediane` = quantile 50 %, `Max` = quantile 90 %
  /// des dividendes OFFICIELS observés, mis à l'échelle de la mise. Ce ne sont
  /// ni des bornes garanties ni une prévision : voir l'en-tête du fichier.
  final double? fourchetteMinDesordre;
  final double? fourchetteMaxDesordre;
  final double? fourchetteMedianeDesordre;
  final double? fourchetteMinOrdre;
  final double? fourchetteMaxOrdre;
  final double? fourchetteMedianeOrdre;
  final double? fourchetteMin4sur5;
  final double? fourchetteMax4sur5;
  final double? fourchetteMediane4sur5;

  GainResult({
    required this.type,
    required this.mise,
    required this.coteUtilisee,
    required this.gainNet,
    this.gainSiPlace,
    this.gainSiDesordre,
    this.gainBonus4sur5,
    required this.retourTotal,
    required this.scenarioPessimiste,
    required this.explication,
    this.estFourchette = false,
    this.fourchetteMinDesordre,
    this.fourchetteMaxDesordre,
    this.fourchetteMedianeDesordre,
    this.fourchetteMinOrdre,
    this.fourchetteMaxOrdre,
    this.fourchetteMedianeOrdre,
    this.fourchetteMin4sur5,
    this.fourchetteMax4sur5,
    this.fourchetteMediane4sur5,
  });

  double get gainMin => scenarioPessimiste;
  double get gainMax => gainNet;
  double get scenarioOptimiste => gainNet;

  factory GainResult.zero(TypePariCalc type, double mise) {
    return GainResult(
      type: type,
      mise: mise,
      coteUtilisee: 1.0,
      gainNet: 0.0,
      retourTotal: 0.0,
      scenarioPessimiste: -mise,
      explication: 'Données insuffisantes pour calculer le gain.',
    );
  }

  bool get isPositif => gainNet > 0;

  String get typeLabel {
    switch (type) {
      case TypePariCalc.simpleGagnant: return 'Simple Gagnant';
      case TypePariCalc.place:         return 'Simple Placé';
      case TypePariCalc.gagnantEtPlace:return 'Gagnant + Placé';
      case TypePariCalc.couple:        return 'Couplé Gagnant';
      case TypePariCalc.tierce:        return 'Tiercé';
      case TypePariCalc.quarte:        return 'Quarté+';
      case TypePariCalc.quinte:        return 'Quinté+';
    }
  }

  String get typeEmoji {
    switch (type) {
      case TypePariCalc.simpleGagnant: return '🏆';
      case TypePariCalc.place:         return '🎯';
      case TypePariCalc.gagnantEtPlace:return '🎯🏆';
      case TypePariCalc.couple:        return '🔗';
      case TypePariCalc.tierce:        return '📋';
      case TypePariCalc.quarte:        return '🎰';
      case TypePariCalc.quinte:        return '🌟';
    }
  }

  String get difficulteLabel {
    switch (type) {
      case TypePariCalc.simpleGagnant: return 'Difficile';
      case TypePariCalc.place:         return 'Facile';
      case TypePariCalc.gagnantEtPlace:return 'Moyen';
      case TypePariCalc.couple:        return 'Moyen';
      case TypePariCalc.tierce:        return 'Difficile';
      case TypePariCalc.quarte:        return 'Très difficile';
      case TypePariCalc.quinte:        return 'Expert';
    }
  }

  /// ★ PC-08 — les libellés disent ce que le montant EST : une bande
  /// empirique observée (p10 → p90, médiane), pas une garantie de gain.
  ///
  /// Un rapport sans données suffisantes rend la CHAÎNE VIDE et non « 0 € » :
  /// l'appelant doit alors afficher [GainCalculator.kMentionEstimationIndisponible].
  String get labelFourchetteOrdre {
    if (!estFourchette || fourchetteMinOrdre == null) return '';
    final base = '${GainCalculator.formatEuros(fourchetteMinOrdre!)} → '
        '${GainCalculator.formatEuros(fourchetteMaxOrdre!)}';
    return fourchetteMedianeOrdre == null
        ? base
        : '$base (méd. ${GainCalculator.formatEuros(fourchetteMedianeOrdre!)})';
  }

  String get labelFourchetteDesordre {
    if (!estFourchette || fourchetteMinDesordre == null) return '';
    final base = '${GainCalculator.formatEuros(fourchetteMinDesordre!)} → '
        '${GainCalculator.formatEuros(fourchetteMaxDesordre!)}';
    return fourchetteMedianeDesordre == null
        ? base
        : '$base (méd. '
            '${GainCalculator.formatEuros(fourchetteMedianeDesordre!)})';
  }

  String get labelFourchette4sur5 {
    if (!estFourchette || fourchetteMin4sur5 == null) return '';
    final base = '${GainCalculator.formatEuros(fourchetteMin4sur5!)} → '
        '${GainCalculator.formatEuros(fourchetteMax4sur5!)}';
    return fourchetteMediane4sur5 == null
        ? base
        : '$base (méd. '
            '${GainCalculator.formatEuros(fourchetteMediane4sur5!)})';
  }
}

// ─── Rapport PMU réel (après course) ─────────────────────────────────────────

/// Dividende réel reçu depuis l'API PMU rapports-definitifs
///
/// ★ ÉTAPE 4-C — PRÉSERVATION DES INFORMATIONS OFFICIELLES.
///
/// Les quatre champs HISTORIQUES (`typePari`, `combinaison`, `dividende`,
/// `estOrdre`) sont **inchangés**, en nom comme en type : les écrans
/// (`mes_paris_screen`, `paris_detail_screen`), le provider et les tests
/// existants continuent de lire exactement la même chose.
///
/// Les champs ajoutés ci-dessous étaient **publiés par l'API mais jetés** à la
/// lecture (mesuré le 2026-11-21 : `libelle` présent sur 56/56 rapports). Ils
/// sont **facultatifs et neutres** : leur valeur par défaut est vide, donc une
/// réponse qui ne les contient pas — c'est le cas des fixtures de
/// `z1_reproduction_d4_dividende_test.dart` et `a0_04_...` — produit
/// exactement l'objet d'avant.
///
/// ⚠️ `estOrdre` reste l'heuristique HISTORIQUE
/// (`!combinaison.contains('NP') && !combinaison.contains('D')`). Elle est
/// **fausse** pour « e-Tiercé Ordre » et « e-Tiercé Désordre », qui portent la
/// même combinaison : le seul discriminant fiable est [libelleOfficiel]. La
/// correction de cette heuristique et le remplacement des codes historiques
/// dans les écrans relèvent de lots distincts — ils ne sont PAS faits ici.
class RapportPmu {
  final String typePari;       // ex: "E_TIERCE", "E_QUARTE_PLUS", "E_QUINTE_PLUS"
  final String combinaison;    // ex: "5-12-3" (numéros des chevaux gagnants)
  final double dividende;      // ex: 452.0 (pour 1€ misé)
  final bool estOrdre;         // true = ordre, false = désordre

  /// Libellé officiel EXACT tel que publié (« e-Tiercé Ordre »,
  /// « e-Bonus 4sur5 », « e-Multi en 6 », « Remboursement e-Trio »…).
  ///
  /// C'est le SEUL champ qui distingue de façon fiable l'Ordre du Désordre
  /// lorsqu'une même combinaison porte les deux rapports. `''` si l'API ne
  /// l'a pas fourni.
  final String libelleOfficiel;

  /// Code API du bloc d'origine (`E_TIERCE`, `E_QUINTE_PLUS`…).
  ///
  /// Recopié ici parce que l'aplatissement bloc → rapport fait perdre le
  /// rattachement : `typePari` seul ne dit pas de quel bloc le rapport vient.
  /// `''` si non fourni.
  final String codePariOfficiel;

  /// Rang de la combinaison dans la grille de paiement du bloc
  /// (`1` = ordre, `2` = désordre, `3` = Bonus 4sur5, `4` = Bonus 3…).
  /// `null` si absent.
  final int? rangCombinaisonPayable;

  /// `true` si le BLOC d'origine est explicitement marqué remboursé par l'API.
  /// Mesuré : la clé `rembourse` est portée par le bloc, jamais par le rapport.
  final bool rembourse;

  /// Mise de base du bloc, en centimes (`100`, `150`, `200`, `300`…).
  /// Nécessaire à une reconstitution exacte via
  /// `dividendePourUneMiseDeBase` — reconstitution qui n'est jamais tentée ici.
  /// `null` si absent.
  final int? miseBaseCentimes;

  /// Unité déclarée du dividende (`PourUnEuro`, …). `''` si absente.
  final String dividendeUnite;

  const RapportPmu({
    required this.typePari,
    required this.combinaison,
    required this.dividende,
    required this.estOrdre,
    this.libelleOfficiel = '',
    this.codePariOfficiel = '',
    this.rangCombinaisonPayable,
    this.rembourse = false,
    this.miseBaseCentimes,
    this.dividendeUnite = '',
  });

  /// ★ CORRECTION BLOC 1 (périmètre financier) — `toJson` MANQUAIT.
  ///
  /// MESURE, avant correction : `grep -rn "RapportPmu.fromJson" lib/ test/`
  /// ne rendait QUE la ligne de définition (aucun appelant), et aucune
  /// méthode `toJson` n'existait sur ce type — seule `toString()` (:601).
  /// Un rapport officiel reçu du PMU ne pouvait donc PAS être réécrit sur le
  /// stockage : la chaîne officielle était complète en mémoire et nulle part
  /// sur le disque. C'était le blocage matériel de la persistance des
  /// rapports officiels exigée par l'arbitrage.
  ///
  /// Ce que cette méthode fait : elle écrit les DIX champs, y compris ceux
  /// qui étaient auparavant jetés à la lecture (`libelleOfficiel`,
  /// `codePariOfficiel`, `rangCombinaisonPayable`, `rembourse`,
  /// `miseBaseCentimes`, `dividendeUnite`). Aucune valeur n'est recalculée,
  /// arrondie, normalisée ni complétée : un `null` reste `null`, une chaîne
  /// vide reste vide.
  ///
  /// Ce qu'elle ne fait pas : elle n'invente aucun champ manquant, ne
  /// convertit aucune unité et ne touche à aucun calcul. C'est une simple
  /// recopie.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'typePari': typePari,
        'combinaison': combinaison,
        'dividende': dividende,
        'estOrdre': estOrdre,
        'libelleOfficiel': libelleOfficiel,
        'codePariOfficiel': codePariOfficiel,
        'rangCombinaisonPayable': rangCombinaisonPayable,
        'rembourse': rembourse,
        'miseBaseCentimes': miseBaseCentimes,
        'dividendeUnite': dividendeUnite,
      };

  /// Relit un rapport officiel écrit par [toJson].
  ///
  /// ⚠️ `estOrdre` est lu depuis le JSON quand il est présent ; le paramètre
  ///    nommé reste accepté pour ne pas casser un éventuel appel historique,
  ///    mais il ne peut plus ÉCRASER une valeur écrite : une donnée persistée
  ///    fait foi sur une valeur par défaut.
  ///
  /// Aucun champ absent n'est deviné : `typePari` manquant donne `''`, ce qui
  /// fera refuser le rapport en aval
  /// (`rapportPublieDepuisApi` → `null`), jamais accepter par ressemblance.
  factory RapportPmu.fromJson(Map<String, dynamic> json, {bool estOrdre = false}) {
    final ordreLu = json['estOrdre'];
    return RapportPmu(
      typePari: json['typePari'] as String? ?? '',
      combinaison: json['combinaison'] as String? ?? '',
      dividende: (json['dividende'] as num?)?.toDouble() ?? 0.0,
      estOrdre: ordreLu is bool ? ordreLu : estOrdre,
      libelleOfficiel: json['libelleOfficiel'] as String? ?? '',
      codePariOfficiel: json['codePariOfficiel'] as String? ?? '',
      rangCombinaisonPayable:
          (json['rangCombinaisonPayable'] as num?)?.toInt(),
      rembourse: json['rembourse'] == true,
      miseBaseCentimes: (json['miseBaseCentimes'] as num?)?.toInt(),
      dividendeUnite: json['dividendeUnite'] as String? ?? '',
    );
  }

  /// `true` si ce rapport porte un libellé exploitable.
  bool get aUnLibelleOfficiel => libelleOfficiel.isNotEmpty;

  /// Gain net pour une mise donnée (dividende PMU = retour pour 1€)
  double gainNetPourMise(double mise) => (dividende * mise) - mise;
  double retourPourMise(double mise) => dividende * mise;

  /// Trace lisible — utilisée par les diagnostics, jamais par un calcul.
  @override
  String toString() =>
      'RapportPmu($typePari | "${libelleOfficiel.isEmpty ? "?" : libelleOfficiel}"'
      ' | "$combinaison" | ×${dividende.toStringAsFixed(2)}'
      '${rangCombinaisonPayable == null ? "" : " | rang $rangCombinaisonPayable"}'
      '${rembourse ? " | REMBOURSE" : ""})';
}

// ─── Préréglages de mises rapides ────────────────────────────────────────────

class MisePreset {
  final String label;
  final double valeur;
  const MisePreset(this.label, this.valeur);

  static const List<MisePreset> presets = [
    MisePreset('2€', 2),
    MisePreset('5€', 5),
    MisePreset('10€', 10),
    MisePreset('20€', 20),
    MisePreset('50€', 50),
    MisePreset('100€', 100),
  ];
}
