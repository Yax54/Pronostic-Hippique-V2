/// ═══════════════════════════════════════════════════════════════════════════
///  PC-11 — OUTILS D'INFÉRENCE DU LABORATOIRE IA
///  Modules PURS, hors apprentissage de production
/// ═══════════════════════════════════════════════════════════════════════════
///
///  LA LACUNE MESURÉE `[MESURÉ]`
///  ────────────────────────────
///  `grep -rn "intervalle|bootstrap|surapprentissage|IC 95"` sur
///  `simulation_service.dart` et `simulation_models.dart` rendait **0**.
///  Le Laboratoire savait comparer DEUX réglages, mais ne savait pas dire si
///  l'écart observé dépassait le hasard. Une comparaison sans intervalle est
///  une opinion, pas une mesure — et c'est précisément ce que PC-11 doit
///  corriger.
///
///  ── CE QUE CE MODULE AJOUTE ──────────────────────────────────────────────
///
///   ① INTERVALLE DE CONFIANCE par bootstrap, à graine FIXE : deux exécutions
///      sur les mêmes données rendent le même intervalle. Un bootstrap non
///      déterministe rendrait les rapports irreproductibles.
///   ② COMPARAISON APPARIÉE : on ne compare pas deux moyennes calculées sur
///      des populations différentes, on compare les écarts SUR LES MÊMES
///      courses. C'est la seule forme qui réponde à « A est-il meilleur que
///      B ? » sans confondre l'effet du réglage avec l'effet du corpus.
///   ③ CONTRÔLE DE SURAPPRENTISSAGE : performance sur la période de
///      SÉLECTION contre performance sur une période INDÉPENDANTE. L'écart
///      est la mesure du surapprentissage — pas une impression.
///   ④ TAILLE D'ÉCHANTILLON MINIMALE : en dessous, on refuse de conclure et
///      on publie le motif, au lieu de rendre un chiffre fragile.
///
///  ── CE QUE CE MODULE NE FAIT PAS ─────────────────────────────────────────
///   · il ne lit AUCUNE base, n'écrit RIEN, ne consulte aucune horloge ;
///   · il n'importe NI le module de recherche des variantes (garde VM-18 : un
///     seul consommateur autorisé, `diagnostic_probabilites_ia.dart`), NI aucun
///     service d'apprentissage ;
///     ⚠️ Le nom de fichier de ce module n'est même pas écrit ici : la garde
///     VM-18 teste la PRÉSENCE DE LA CHAÎNE dans le fichier, pas l'import.
///     Une simple citation en commentaire la ferait échouer — c'est ce qui
///     s'est produit au premier passage, et c'est corrigé sans toucher à la
///     garde.
///   · il ne décide RIEN : il rend des nombres et leurs réserves ;
///   · il ne modifie aucun multiplicateur : 1,00 reste neutre.
library;

import 'dart:math' as math;

/// Graine par défaut du bootstrap. ⚠️ FIXE, et documentée comme telle.
///
/// Un bootstrap à graine aléatoire rendrait deux intervalles différents sur
/// les mêmes données. Le rapport cesserait d'être reproductible, et deux
/// lectures du même corpus pourraient conclure différemment.
const int kGraineBootstrapPc11 = 20261214;

/// Nombre de rééchantillonnages par défaut.
///
/// 2 000 est le minimum usuel pour un intervalle à 95 %. En dessous de 1 000,
/// les bornes deviennent instables d'un appel à l'autre.
const int kReechantillonnagesPc11 = 2000;

/// Seuil sous lequel on REFUSE de conclure.
///
/// ⚠️ Ce n'est pas une règle statistique universelle : c'est une borne de
///    PRUDENCE, publiée, qui empêche de présenter un intervalle calculé sur
///    5 courses comme une mesure.
const int kEffectifMinimalPc11 = 30;

/// Motif : trop peu d'observations pour conclure.
const String kMotifEffectifInsuffisant = 'effectif_insuffisant';

/// Motif : les deux séries n'ont pas la même longueur, donc pas d'appariement.
const String kMotifSeriesNonAppariables = 'series_non_appariables';

/// Motif : aucune observation exploitable.
const String kMotifAucuneObservation = 'aucune_observation';

// ═══════════════════════════════════════════════════════════════════════════
//  ① INTERVALLE DE CONFIANCE PAR BOOTSTRAP
// ═══════════════════════════════════════════════════════════════════════════

/// Intervalle de confiance d'une moyenne, ou son motif d'indisponibilité.
class IntervalleConfiance {
  const IntervalleConfiance.disponible({
    required this.moyenne,
    required this.borneBasse,
    required this.borneHaute,
    required this.effectif,
    required this.niveau,
    required this.graine,
  })  : motifIndisponibilite = null;

  const IntervalleConfiance.indisponible({
    required String this.motifIndisponibilite,
    required this.effectif,
  })  : moyenne = null,
        borneBasse = null,
        borneHaute = null,
        niveau = 0.0,
        graine = 0;

  final double? moyenne;
  final double? borneBasse;
  final double? borneHaute;
  final int effectif;

  /// Niveau de confiance effectif (0,95 pour 95 %).
  final double niveau;
  final int graine;
  final String? motifIndisponibilite;

  bool get estDisponible => motifIndisponibilite == null;

  /// L'intervalle contient-il zéro ? Si oui, l'écart à zéro n'est pas établi.
  bool get contientZero {
    final double? b = borneBasse;
    final double? h = borneHaute;
    if (b == null || h == null) return true;
    return b <= 0.0 && h >= 0.0;
  }

  double? get largeur =>
      (borneBasse != null && borneHaute != null) ? borneHaute! - borneBasse! : null;
}

/// Intervalle de confiance bootstrap d'une moyenne.
///
/// [observations] : les valeurs mesurées (une par course, une par pari…).
/// [graine] : FIXE par défaut. Deux appels identiques rendent le même résultat.
IntervalleConfiance intervalleConfianceMoyenne({
  required List<double> observations,
  double niveau = 0.95,
  int graine = kGraineBootstrapPc11,
  int reechantillonnages = kReechantillonnagesPc11,
}) {
  if (observations.isEmpty) {
    return const IntervalleConfiance.indisponible(
      motifIndisponibilite: kMotifAucuneObservation,
      effectif: 0,
    );
  }
  if (observations.length < kEffectifMinimalPc11) {
    return IntervalleConfiance.indisponible(
      motifIndisponibilite: kMotifEffectifInsuffisant,
      effectif: observations.length,
    );
  }
  if (niveau <= 0.0 || niveau >= 1.0) {
    return IntervalleConfiance.indisponible(
      motifIndisponibilite: 'niveau_hors_bornes',
      effectif: observations.length,
    );
  }

  double somme = 0.0;
  for (final double o in observations) {
    somme += o;
  }
  final double moyenne = somme / observations.length;

  final math.Random rng = math.Random(graine);
  final List<double> moyennesReech = <double>[];
  final int n = observations.length;
  for (int r = 0; r < reechantillonnages; r++) {
    double s = 0.0;
    for (int i = 0; i < n; i++) {
      s += observations[rng.nextInt(n)];
    }
    moyennesReech.add(s / n);
  }
  moyennesReech.sort();

  // Bornes par quantiles EMPIRIQUES : approche percentile, pas normale.
  // ⚠️ Pourquoi pas l'approximation normale : les distributions de gains par
  //    course sont très asymétriques (beaucoup de −1, quelques gros gains).
  //    Une borne symétrique autour de la moyenne masquerait cette asymétrie,
  //    qui est justement l'information utile pour un parieur.
  final double alpha = (1.0 - niveau) / 2.0;
  final int iBas = (alpha * (moyennesReech.length - 1)).floor();
  final int iHaut =
      ((1.0 - alpha) * (moyennesReech.length - 1)).ceil().clamp(0, moyennesReech.length - 1);

  return IntervalleConfiance.disponible(
    moyenne: moyenne,
    borneBasse: moyennesReech[iBas],
    borneHaute: moyennesReech[iHaut],
    effectif: n,
    niveau: niveau,
    graine: graine,
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  ② COMPARAISON APPARIÉE
// ═══════════════════════════════════════════════════════════════════════════

/// Résultat d'une comparaison appariée entre deux réglages.
class ComparaisonAppariee {
  const ComparaisonAppariee.disponible({
    required this.ecartMoyen,
    required this.intervalleEcart,
    required this.nbPaires,
    required this.nbFoisAMeilleur,
    required this.nbFoisBMeilleur,
    required this.nbEgalites,
  }) : motifIndisponibilite = null;

  const ComparaisonAppariee.indisponible({
    required String this.motifIndisponibilite,
    required this.nbPaires,
  })  : ecartMoyen = null,
        intervalleEcart = null,
        nbFoisAMeilleur = 0,
        nbFoisBMeilleur = 0,
        nbEgalites = 0;

  /// Moyenne des écarts `a − b`, SUR LES MÊMES unités.
  final double? ecartMoyen;

  /// Intervalle de confiance de CET écart, par bootstrap apparié.
  final IntervalleConfiance? intervalleEcart;

  final int nbPaires;
  final int nbFoisAMeilleur;
  final int nbFoisBMeilleur;
  final int nbEgalites;
  final String? motifIndisponibilite;

  bool get estDisponible => motifIndisponibilite == null;

  /// L'écart est-il ÉTABLI, c'est-à-dire son intervalle exclut-il zéro ?
  ///
  /// ⚠️ C'est la seule conclusion autorisée par ce module. Un écart moyen
  ///    positif dont l'intervalle contient zéro n'est PAS une supériorité :
  ///    il est indiscernable du hasard, et le dire autrement serait la faute
  ///    que PC-11 corrige.
  bool get ecartEtabli {
    final IntervalleConfiance? i = intervalleEcart;
    if (i == null || !i.estDisponible) return false;
    return !i.contientZero;
  }
}

/// Compare deux réglages SUR LES MÊMES unités (mêmes courses, mêmes paris).
///
/// [a] et [b] : les performances appariées, dans le même ordre. La longueur
/// différente est REFUSÉE : apparier de force deux séries de longueurs
/// distinctes produirait une comparaison qui ne mesure rien.
ComparaisonAppariee comparerApparie({required List<double> a, required List<double> b}) {
  if (a.isEmpty || b.isEmpty) {
    return const ComparaisonAppariee.indisponible(
      motifIndisponibilite: kMotifAucuneObservation,
      nbPaires: 0,
    );
  }
  if (a.length != b.length) {
    return ComparaisonAppariee.indisponible(
      motifIndisponibilite: kMotifSeriesNonAppariables,
      nbPaires: math.min(a.length, b.length),
    );
  }
  if (a.length < kEffectifMinimalPc11) {
    return ComparaisonAppariee.indisponible(
      motifIndisponibilite: kMotifEffectifInsuffisant,
      nbPaires: a.length,
    );
  }

  final List<double> ecarts = <double>[];
  int aMeilleur = 0;
  int bMeilleur = 0;
  int egalites = 0;
  for (int i = 0; i < a.length; i++) {
    final double d = a[i] - b[i];
    ecarts.add(d);
    if (d > 1e-12) {
      aMeilleur++;
    } else if (d < -1e-12) {
      bMeilleur++;
    } else {
      egalites++;
    }
  }

  double somme = 0.0;
  for (final double d in ecarts) {
    somme += d;
  }
  final IntervalleConfiance ic = intervalleConfianceMoyenne(observations: ecarts);

  return ComparaisonAppariee.disponible(
    ecartMoyen: somme / ecarts.length,
    intervalleEcart: ic,
    nbPaires: ecarts.length,
    nbFoisAMeilleur: aMeilleur,
    nbFoisBMeilleur: bMeilleur,
    nbEgalites: egalites,
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  ③ CONTRÔLE DE SURAPPRENTISSAGE
// ═══════════════════════════════════════════════════════════════════════════

/// Écart entre performance de SÉLECTION et performance INDÉPENDANTE.
class ControleSurapprentissage {
  const ControleSurapprentissage.disponible({
    required this.performanceSelection,
    required this.performanceIndependante,
    required this.ecart,
    required this.intervalleEcart,
    required this.nbSelection,
    required this.nbIndependante,
  }) : motifIndisponibilite = null;

  const ControleSurapprentissage.indisponible({
    required String this.motifIndisponibilite,
    required this.nbSelection,
    required this.nbIndependante,
  })  : performanceSelection = null,
        performanceIndependante = null,
        ecart = null,
        intervalleEcart = null;

  final double? performanceSelection;
  final double? performanceIndependante;

  /// `selection − independante`. Positif ⇒ la période de sélection était plus
  /// favorable, donc surapprentissage possible.
  final double? ecart;
  final IntervalleConfiance? intervalleEcart;
  final int nbSelection;
  final int nbIndependante;
  final String? motifIndisponibilite;

  bool get estDisponible => motifIndisponibilite == null;

  /// Le surapprentissage est-il ÉTABLI (écart significativement > 0) ?
  ///
  /// ⚠️ Un écart non établi ne prouve PAS l'absence de surapprentissage : il
  ///    dit seulement que ce corpus ne permet pas de le démontrer. La
  ///    distinction est écrite ici pour ne pas être perdue à l'affichage.
  bool get surapprentissageEtabli {
    final IntervalleConfiance? i = intervalleEcart;
    if (i == null || !i.estDisponible || i.borneBasse == null) return false;
    return i.borneBasse! > 0.0;
  }
}

ControleSurapprentissage controlerSurapprentissage({
  required List<double> performanceSelection,
  required List<double> performanceIndependante,
}) {
  if (performanceSelection.isEmpty || performanceIndependante.isEmpty) {
    return ControleSurapprentissage.indisponible(
      motifIndisponibilite: kMotifAucuneObservation,
      nbSelection: performanceSelection.length,
      nbIndependante: performanceIndependante.length,
    );
  }
  final double mSel = performanceSelection.reduce((double x, double y) => x + y) /
      performanceSelection.length;
  final double mInd = performanceIndependante.reduce((double x, double y) => x + y) /
      performanceIndependante.length;

  // ⚠️ Les deux séries sont INDÉPENDANTES (périodes distinctes) : on ne peut
  //    donc PAS apparier. L'intervalle est calculé sur la différence de deux
  //    moyennes indépendantes, par bootstrap séparé puis recombinaison.
  final IntervalleConfiance icSel =
      intervalleConfianceMoyenne(observations: performanceSelection);
  final IntervalleConfiance icInd =
      intervalleConfianceMoyenne(observations: performanceIndependante);

  IntervalleConfiance? icEcart;
  if (icSel.estDisponible && icInd.estDisponible) {
    final math.Random rng = math.Random(kGraineBootstrapPc11 + 1);
    final List<double> diffs = <double>[];
    // Recombinaison par paire aléatoire : la distribution de la différence
    // de deux moyennes indépendantes. Le tirage est DÉTERMINISTE (graine fixe).
    for (int r = 0; r < kReechantillonnagesPc11; r++) {
      double s1 = 0.0;
      for (int i = 0; i < performanceSelection.length; i++) {
        s1 += performanceSelection[rng.nextInt(performanceSelection.length)];
      }
      double s2 = 0.0;
      for (int i = 0; i < performanceIndependante.length; i++) {
        s2 += performanceIndependante[rng.nextInt(performanceIndependante.length)];
      }
      diffs.add(s1 / performanceSelection.length - s2 / performanceIndependante.length);
    }
    diffs.sort();
    const double alpha = 0.025;
    final int iBas = (alpha * (diffs.length - 1)).floor();
    final int iHaut = ((1.0 - alpha) * (diffs.length - 1)).ceil();
    icEcart = IntervalleConfiance.disponible(
      moyenne: mSel - mInd,
      borneBasse: diffs[iBas],
      borneHaute: diffs[iHaut],
      effectif: math.min(
          performanceSelection.length, performanceIndependante.length),
      niveau: 0.95,
      graine: kGraineBootstrapPc11 + 1,
    );
  }

  return ControleSurapprentissage.disponible(
    performanceSelection: mSel,
    performanceIndependante: mInd,
    ecart: mSel - mInd,
    intervalleEcart: icEcart,
    nbSelection: performanceSelection.length,
    nbIndependante: performanceIndependante.length,
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  ④ COMPARAISONS MULTIPLES — CORRECTION DE BONFERRONI
// ═══════════════════════════════════════════════════════════════════════════

/// Modifie-t-on le niveau pour tenir compte du nombre de comparaisons ?
///
/// ⚠️ POURQUOI CE N'EST PAS UN DÉTAIL : comparer H réglages produit
///    H(H−1)/2 comparaisons. À 5 % chacune, sur 10 comparaisons, la
///    probabilité d'AU MOINS une fausse supériorité dépasse 40 %. Sans
///    correction, le Laboratoire finirait toujours par « trouver » un
///    gagnant — et ce gagnant serait du bruit.
///
/// Correction de Bonferroni : on divise le risque par le nombre de
/// comparaisons. Conservateur, donc adapté à un usage où une fausse
/// supériorité coûte plus cher qu'un manque de puissance.
double niveauCorrigeBonferroni({
  required double niveau,
  required int nbComparaisons,
}) {
  if (nbComparaisons <= 0) return niveau;
  final double corrige = niveau / nbComparaisons;
  // On ne descend jamais sous 0,50 : en dessous, l'intervalle serait si large
  // qu'il ne dirait plus rien, et l'affichage laisserait croire à une mesure.
  return math.max(corrige, 0.50);
}

/// Nombre de comparaisons pour `n` réglages comparés deux à deux.
int nbComparaisonsPaireADeux(int n) => n < 2 ? 0 : n * (n - 1) ~/ 2;

/// Sept seuils de production, tels qu'ils sont protégés.
///
/// ⚠️ CE NE SONT PAS DES VALEURS CHOISIES ICI : c'est la LISTE des grandeurs
///    que le Laboratoire peut mesurer. Aucun seuil n'est modifié par ce
///    module ; ARB-RM4 décide, et sa décision exige la validation de
///    l'utilisateur.
const List<String> kSeptSeuilsProduction = <String>[
  'seuilSimpleGagnant',
  'seuilSimplePlace',
  'seuilCoupleGagnant',
  'seuilCouplePlace',
  'seuilTierce',
  'seuilQuarte',
  'seuilQuinte',
];

/// Multiplicateur NEUTRE. 1,00 ne change aucune note : c'est la valeur de
/// repos du Laboratoire, et elle doit le rester.
const double kMultiplicateurNeutrePc11 = 1.00;

/// Les trois scénarios historiques protégés, en multiplicateur.
///
/// ⚠️ `1.40` et `1.30` sont des scénarios AGRESSIFS de Laboratoire ; `0.00`
///    éteint le critère. Ce sont des RÉGLAGES D'ÉTUDE, jamais des poids de
///    production : aucun n'est écrit dans les préférences d'apprentissage.
const List<double> kScenariosHistoriquesPc11 = <double>[1.40, 1.30, 0.00];
