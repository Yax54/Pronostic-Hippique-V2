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

/// Motif : le dénominateur cumulé est nul, donc le rapport n'existe pas.
///
/// Un rapport dont le dénominateur vaut zéro n'est pas « zéro » : il n'existe
/// pas. On le refuse au lieu d'inventer une valeur.
const String kMotifDenominateurNul = 'denominateur_nul';

/// Motif : une ou plusieurs observations n'ont pas de valeur finie (NaN ou
/// infini), donc la grandeur n'est pas mesurable.
///
/// ★ MANDAT 24/12 — CONSTAT A13 : DÉFAUT MESURÉ. `intervalleConfianceMoyenne`
///   rendait un intervalle `estDisponible == true` alors que ses grandeurs
///   étaient NaN ou infinies :
///     · observation `NaN`  → disponible=true, moyenne=NaN, borneHaute=NaN
///     · observation infinie → disponible=true, moyenne=Infinity
///   Une protection sur la taille, l'effectif et le niveau existait, mais
///   AUCUNE sur la FINITUDE des observations. Une donnée invalide produisait
///   donc un résultat APPAREMENT valide — exactement ce que le constat
///   interdit. Le refus se fait ici, AVANT tout calcul : aucune borne n'est
///   fabriquée, aucun « 0 » de repli n'est inventé.
const String kMotifValeurNonFinie = 'valeur_non_finie';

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
  // ★ MANDAT 24/12 — CONSTAT A13 : UNE OBSERVATION NON FINIE N'EST PAS UNE
  //   MESURE. Défaut mesuré : sans cette garde, une seule observation NaN
  //   suffisait à publier `estDisponible == true` avec moyenne=NaN,
  //   borneHaute=NaN (et moyenne=Infinity pour un infini). Une valeur non
  //   mesurable devenait donc un résultat apparemment numérique valide.
  //   Le refus a lieu AVANT tout calcul : aucune borne de repli n'est
  //   inventée et aucun zéro n'est substitué.
  for (final double o in observations) {
    if (!o.isFinite) {
      return IntervalleConfiance.indisponible(
        motifIndisponibilite: kMotifValeurNonFinie,
        effectif: observations.length,
      );
    }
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

/// Intervalle de confiance bootstrap d'un RAPPORT DE SOMMES.
///
/// ── POURQUOI CE SECOND POINT D'ENTRÉE, ET PAS UNE MOYENNE ────────────────
/// Le ROI officiel n'est pas une moyenne d'observations : c'est
///   Σ résultat net / Σ mises × 100.
/// Quand toutes les mises sont égales (1 € par pari, ou 2 € pour un
/// Gagnant+Placé), ce rapport se ramène à une moyenne : la mise commune se
/// factorise et disparaît. Dès que les mises DIFFÈRENT — ce qui est le cas
/// d'un panier mêlant un Gagnant+Placé à 2 € et des paris à 1 € — la moyenne
/// des rendements individuels N'EST PLUS le ROI : elle donne le même poids à
/// un pari de 1 € et à un pari de 2 €. Substituer l'une à l'autre serait donc
/// une erreur de définition, pas une approximation.
///
/// ── CE QUE FAIT CETTE FONCTION ───────────────────────────────────────────
/// Elle rééchantillonne CONJOINTEMENT chaque numérateur et son dénominateur
/// (le même tirage sert les deux : le couple reste apparié), puis recalcule
/// le rapport des sommes sur l'échantillon. C'est exactement le bootstrap du
/// ROI, obtenu avec le MÊME moteur que [intervalleConfianceMoyenne] : même
/// graine fixe, même nombre de rééchantillonnages, même refus sous l'effectif
/// minimal, mêmes quantiles empiriques.
///
/// [numerateurs] : les résultats nets, un par pari chiffré.
/// [denominateurs] : les mises engagées correspondantes, dans le MÊME ordre.
/// Le rapport observé n'est pas multiplié par 100 ici : c'est un rapport.
IntervalleConfiance intervalleConfianceRapportDeSommes({
  required List<double> numerateurs,
  required List<double> denominateurs,
  double niveau = 0.95,
  int graine = kGraineBootstrapPc11,
  int reechantillonnages = kReechantillonnagesPc11,
}) {
  if (numerateurs.isEmpty || denominateurs.isEmpty) {
    return const IntervalleConfiance.indisponible(
      motifIndisponibilite: kMotifAucuneObservation,
      effectif: 0,
    );
  }
  if (numerateurs.length != denominateurs.length) {
    return IntervalleConfiance.indisponible(
      motifIndisponibilite: kMotifSeriesNonAppariables,
      effectif: numerateurs.length,
    );
  }
  if (numerateurs.length < kEffectifMinimalPc11) {
    return IntervalleConfiance.indisponible(
      motifIndisponibilite: kMotifEffectifInsuffisant,
      effectif: numerateurs.length,
    );
  }
  if (niveau <= 0.0 || niveau >= 1.0) {
    return IntervalleConfiance.indisponible(
      motifIndisponibilite: 'niveau_hors_bornes',
      effectif: numerateurs.length,
    );
  }
  // ★ MANDAT 24/12 — CONSTAT A13 : même garde de finitude sur le RAPPORT DE
  //   SOMMES. Un numérateur ou un dénominateur non fini rendrait le rapport
  //   NaN/infini : la grandeur n'est pas mesurable, elle est refusée AVANT
  //   tout calcul (aucune borne inventée, aucun zéro de repli).
  for (int i = 0; i < numerateurs.length; i++) {
    if (!numerateurs[i].isFinite || !denominateurs[i].isFinite) {
      return IntervalleConfiance.indisponible(
        motifIndisponibilite: kMotifValeurNonFinie,
        effectif: numerateurs.length,
      );
    }
  }

  double sommeNum = 0.0;
  double sommeDen = 0.0;
  for (int i = 0; i < numerateurs.length; i++) {
    sommeNum += numerateurs[i];
    sommeDen += denominateurs[i];
  }
  if (sommeDen <= 0.0) {
    return IntervalleConfiance.indisponible(
      motifIndisponibilite: kMotifDenominateurNul,
      effectif: numerateurs.length,
    );
  }
  final double rapport = sommeNum / sommeDen;

  final math.Random rng = math.Random(graine);
  final List<double> rapportsReech = <double>[];
  final int n = numerateurs.length;
  for (int r = 0; r < reechantillonnages; r++) {
    double sNum = 0.0;
    double sDen = 0.0;
    for (int i = 0; i < n; i++) {
      final int j = rng.nextInt(n); // un seul tirage : le couple reste apparié
      sNum += numerateurs[j];
      sDen += denominateurs[j];
    }
    // Un rééchantillonnage dont le dénominateur cumulé est nul n'a pas de
    // rapport : il est écarté, jamais remplacé par zéro.
    if (sDen <= 0.0) continue;
    rapportsReech.add(sNum / sDen);
  }
  if (rapportsReech.isEmpty) {
    return IntervalleConfiance.indisponible(
      motifIndisponibilite: kMotifDenominateurNul,
      effectif: numerateurs.length,
    );
  }
  rapportsReech.sort();

  final double alpha = (1.0 - niveau) / 2.0;
  final int iBas = (alpha * (rapportsReech.length - 1)).floor();
  final int iHaut = ((1.0 - alpha) * (rapportsReech.length - 1))
      .ceil()
      .clamp(0, rapportsReech.length - 1);

  return IntervalleConfiance.disponible(
    moyenne: rapport,
    borneBasse: rapportsReech[iBas],
    borneHaute: rapportsReech[iHaut],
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
///
/// [niveau] : niveau de CONFIANCE de l'intervalle de l'écart, transmis tel
/// quel à [intervalleConfianceMoyenne]. Défaut 0,95 : le comportement
/// historique est INCHANGÉ pour tout appelant qui ne le précise pas.
///
/// ★ AUDIT 24/12/2026 — MANDAT RÉSIDUEL, CONSTAT A12.
///   L'intervalle qui porte le VERDICT (`ecartEtabli`) était auparavant
///   toujours calculé à 95 % nominal, y compris quand l'appelant annonçait
///   une famille de comparaisons et publiait un niveau corrigé par Bonferroni
///   (98,33 % pour 3 réglages). Le verdict affiché ne reposait donc pas sur
///   l'intervalle annoncé. Ce paramètre permet à l'appelant de faire porter
///   le verdict sur l'intervalle correspondant à SA famille, sans qu'aucun
///   protocole nouveau soit inventé : le bootstrap, la graine, l'effectif
///   minimal et les quantiles empiriques restent identiques.
ComparaisonAppariee comparerApparie({
  required List<double> a,
  required List<double> b,
  double niveau = 0.95,
}) {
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
  // ★ MANDAT 24/12 — CONSTAT A13 : une observation non finie rendrait l'écart
  //   `a[i] - b[i]` non fini, donc l'écart moyen et son intervalle NaN/infinis.
  //   La comparaison est refusée AVANT tout calcul : l'appariement est vérifié
  //   (même longueur) et la finitude l'est aussi. Aucune valeur inventée.
  for (int i = 0; i < a.length; i++) {
    if (!a[i].isFinite || !b[i].isFinite) {
      return ComparaisonAppariee.indisponible(
        motifIndisponibilite: kMotifValeurNonFinie,
        nbPaires: math.min(a.length, b.length),
      );
    }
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
  final IntervalleConfiance ic =
      intervalleConfianceMoyenne(observations: ecarts, niveau: niveau);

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

/// ★ DÉFAUT CORRIGÉ LE 14/12/2026 — UNITÉ DE LA CORRECTION.
///
///  La version précédente s'appelait `niveauCorrigeBonferroni` et rendait
///  `max(α / m, 0,50)`. ⚠️ Comme `α / m ≤ 0,05 < 0,50` POUR TOUTE entrée
///  plausible, le plancher mordait toujours : la fonction rendait **0,50**
///  quelle que soit la valeur, c'est-à-dire **aucune correction du tout**, et
///  pire, un α de 50 %. Le calcul était faux, pas seulement ambigu.
///
///  Deux grandeurs étaient confondues :
///   · α = SEUIL DE SIGNIFICATIVITÉ (0,05). Il DIMINUE avec la correction :
///     α_corrigé = α / m. Pour α = 0,05 et m = 3 → 0,0166667.
///   · 1 − α = NIVEAU DE CONFIANCE (0,95). Il AUGMENTE : 1 − α/m → 0,9833333.
///
///  Ce module publie désormais les DEUX, dans un objet qui nomme son unité,
///  et le plancher porte sur α — jamais sur une grandeur dont il ne partage
///  pas l'unité.
const double kAlphaNominalPc11 = 0.05;

/// Plancher sur **α**. En dessous, l'intervalle bootstrap exigerait un niveau
/// de confiance supérieur à 99,9 %, que 2 000 rééchantillonnages ne peuvent
/// pas estimer de façon stable : les bornes empiriques deviendraient le
/// maximum et le minimum de l'échantillon, donc du bruit.
const double kSeuilSignificativiteMinimalPc11 = 0.001;

/// Motif : le plancher a mordu, la correction publiée est INCOMPLÈTE.
///
/// ⚠️ Ce motif existe pour une raison précise : quand `m` est grand (19
///    réglages ⇒ m = 171), la correction exacte demanderait α = 0,000292,
///    sous le plancher. Publier 0,001 sans le dire présenterait une
///    correction partielle comme complète. Le drapeau [plancherApplique] et
///    le nombre exact [alphaCorrigeExact] le rendent vérifiable.
const String kMotifCorrectionIncomplete = 'correction_bonferroni_incomplete';

/// Correction de Bonferroni, avec son unité explicite.
class CorrectionBonferroni {
  const CorrectionBonferroni({
    required this.alphaNominal,
    required this.alphaCorrige,
    required this.alphaCorrigeExact,
    required this.nbComparaisons,
    required this.plancherApplique,
  });

  /// α de départ (0,05 par convention). C'est un SEUIL, pas une confiance.
  final double alphaNominal;

  /// α effectivement publié : `max(α / m, plancher)`.
  final double alphaCorrige;

  /// `α / m` SANS plancher — publié pour que la correction soit vérifiable.
  final double alphaCorrigeExact;

  final int nbComparaisons;

  /// `true` si le plancher a mordu : la correction est alors INCOMPLÈTE.
  final bool plancherApplique;

  /// Niveau de CONFIANCE correspondant, `1 − α_corrigé`.
  ///
  /// ⚠️ C'est CETTE grandeur qu'un intervalle consomme, jamais α.
  double get niveauConfianceCorrige => 1.0 - alphaCorrige;

  /// Libellé de réserve, vide si la correction est complète.
  String get motifIncompletude => plancherApplique ? kMotifCorrectionIncomplete : '';

  bool get estComplete => !plancherApplique;

  @override
  String toString() => 'CorrectionBonferroni(α=$alphaNominal, m=$nbComparaisons, '
      'α_corrigé=${alphaCorrige.toStringAsFixed(6)}, '
      'confiance=${niveauConfianceCorrige.toStringAsFixed(4)}'
      '${plancherApplique ? ", PLANCHER — incomplète" : ""})';
}

/// Correction de Bonferroni : `α_corrigé = α / m`, borné par le bas par
/// [kSeuilSignificativiteMinimalPc11].
///
/// ⚠️ POURQUOI CETTE CORRECTION N'EST PAS UN DÉTAIL : comparer H réglages
///    produit H(H−1)/2 comparaisons. À 5 % chacune, sur 10 comparaisons, la
///    probabilité d'AU MOINS une fausse supériorité dépasse 40 %. Sans
///    correction, le Laboratoire finirait toujours par « trouver » un
///    gagnant — et ce gagnant serait du bruit.
CorrectionBonferroni corrigerBonferroni({
  required int nbComparaisons,
  double alphaNominal = kAlphaNominalPc11,
}) {
  if (nbComparaisons <= 1) {
    return CorrectionBonferroni(
      alphaNominal: alphaNominal,
      alphaCorrige: alphaNominal,
      alphaCorrigeExact: alphaNominal,
      nbComparaisons: nbComparaisons,
      plancherApplique: false,
    );
  }
  final double exact = alphaNominal / nbComparaisons;
  final bool plancher = exact < kSeuilSignificativiteMinimalPc11;
  return CorrectionBonferroni(
    alphaNominal: alphaNominal,
    alphaCorrige: plancher ? kSeuilSignificativiteMinimalPc11 : exact,
    alphaCorrigeExact: exact,
    nbComparaisons: nbComparaisons,
    plancherApplique: plancher,
  );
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
