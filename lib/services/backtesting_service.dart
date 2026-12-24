// ═══════════════════════════════════════════════════════════════════
//  BACKTESTING SERVICE — Pronostic Hippique v1.0 (Lot 3)
//
//  Simule ce qui se serait passé si vous aviez suivi l'IA
//  sur les N derniers jours avec une mise fixe.
//
//  Usage :
//    final result = await BacktestingService.instance.lancer(
//      mise: 10.0,
//      typePari: 'Simple Gagnant',
//      nbJours: 30,
//    );
// ═══════════════════════════════════════════════════════════════════

import 'package:flutter/foundation.dart';
import '../data/connaissances/_adapters/depot_sqlite.dart' show DepotSqlite;
import '../data/connaissances/_adapters/pont_elo.dart' show PontElo;
import '../utils/intervalle_wilson.dart';
import 'finance_simulateur_officiel.dart';
import 'ia_memory_service.dart';
// ★ PC-19 — la matrice commune `3 modes × 4 références`.
import 'laboratoire/agenceur_cohorte_pc19.dart';

/// ★ §5.2 — EFFECTIF MINIMAL POUR QU'UN TAUX DE RÉUSSITE SOIT INTERPRÉTABLE
/// COMME UNE FRÉQUENCE.
///
/// ⚠️ Cette constante ne modifie AUCUNE décision : ni mise, ni seuil D4, ni
///    apprentissage. Elle ne gouverne que la PUBLICATION d'un taux dans le
///    backtesting — en dessous, le taux reste affiché mais son caractère non
///    interprétable est DIT, avec ses bornes théoriques.
const int kEffectifMinimalBacktest = 30;

// ─── Résultat d'une course simulée ───────────────────────────────────────────
class BacktestCourse {
  final String courseKey;
  final String nomCourse;
  final String hippodrome;
  final String discipline;
  final DateTime date;

  /// ★ §7 — LA CONFIANCE PRÉDITE, OU `null` SI ELLE N'A JAMAIS ÉTÉ OBSERVÉE.
  ///
  /// Était `double` et valait `confiancePredite ?? 50.0` : une course sans
  /// confiance affichait 50. `null` dit la vérité ; `50` était une invention.
  final double? confianceIA;
  final String typePariConseille;

  // Résultat réel
  final List<int> arriveeReelle;
  final int?
      rangFavoriIA; // rang du favori IA dans l'arrivée réelle (1 = gagné)

  // Calcul financier — ★ BLOC 1 : issu du MOTEUR OFFICIEL, jamais estimé.
  //   `sort == nonDeterminee` ⇒ `gainNet` et `gainsBruts` valent `null` ;
  //   ils ne valent JAMAIS 0,0 et la course n'entre dans aucun agrégat
  //   financier. C'est la différence entre « perdu » et « on ne sait pas ».
  final double mise;
  final double? gainNet;
  final bool? gagne;
  final SortPariSimule sort;
  final double? gainsBruts;
  final double? remboursements;
  final String? motifIndetermination;
  final List<int> numerosJoues;

  const BacktestCourse({
    required this.courseKey,
    required this.nomCourse,
    required this.hippodrome,
    required this.discipline,
    required this.date,
    required this.confianceIA,
    required this.typePariConseille,
    required this.arriveeReelle,
    this.rangFavoriIA,
    required this.mise,
    required this.gainNet,
    required this.gagne,
    required this.sort,
    this.gainsBruts,
    this.remboursements,
    this.motifIndetermination,
    this.numerosJoues = const <int>[],
  });

  bool get estDetermine => sort != SortPariSimule.nonDeterminee;

  /// ★ BLOC 1 (validation financière) — pari REMBOURSÉ : mise rendue,
  /// ni gain ni perte. Un tel pari est DÉTERMINÉ (on sait ce qui s'est
  /// passé) mais ne doit jamais être présenté comme gagné ou perdu.
  bool get estRembourse => sort == SortPariSimule.rembourse;
}

// ─── Résultat complet d'une simulation ───────────────────────────────────────
class BacktestResult {
  final List<BacktestCourse> courses;
  final double miseTotal;
  final double gainsTotal;
  final double gainNet;
  final int nbGagnes;
  final int nbPerdus;

  /// ★ BLOC 1 (validation financière) — paris REMBOURSÉS (mise rendue).
  ///
  /// Ce sont des paris dont le sort est ÉTABLI, mais qui ne sont NI gagnés
  /// NI perdus. Ils entrent donc dans [nbDetermines] et dans la couverture,
  /// sans jamais apparaître comme des pertes.
  final int nbRembourses;
  final int nbTotal;

  /// ★ MANDAT 24/12 — CONSTAT A04 : UN TAUX INCONNU N'EST PAS « 0 % ».
  ///
  /// DÉFAUT MESURÉ (témoin `mandat2312_a04_valeurs_indeterminees_test`, T2) :
  ///   cohorte de 3 paris TOUS indéterminés (`nbDetermines == 0`,
  ///   `misesDeterminees == 0.0`) → avant : `tauxReussite == 0.0`,
  ///   `roi == 0.0`, et `resumeTexte` annonçait « ROI : +0% » alors que
  ///   `libelleTauxAvecIncertitude` disait, dans le MÊME objet, « aucun pari
  ///   déterminé : aucun taux ». Deux affirmations contradictoires.
  ///
  /// APRÈS : `null` = INDÉTERMINÉ — l'absence de dénominateur ne fabrique plus
  /// un zéro. Un zéro reste publié quand il est DÉMONTRÉ :
  ///   • taux 0 % ⇒ 0 gagné sur N ≥ 1 pari déterminé ;
  ///   • ROI 0 % ⇒ mise déterminée > 0 et gain net nul (remboursement intégral,
  ///     ou gains = mises) ;
  ///   • **aucun** dénominateur ⇒ `null`.
  ///
  /// ⚠️ AUCUNE FORMULE N'EST MODIFIÉE : le quotient est le même ; seule
  ///    l'impossibilité de le calculer cesse de produire un zéro. Les pertes,
  ///    les remboursements et les règles PMU sont intacts.
  final double? tauxReussite; // %, `null` = aucun pari déterminé

  /// ROI officiel en %, `null` = aucune mise déterminée (donc indéterminé).
  final double? roi; // Return on Investment %, `null` = indéterminé
  final double gainNetCumule; // gain cumulé sur toute la période
  // Séries
  final int meilleureSerieGagnante;
  final int pireSeriesPerdantes;
  // Courbe gains cumulés (index = numéro de course, valeur = gain cumulé)
  final List<double> courbeGains;
  // Répartition par discipline
  final Map<String, StatDiscipline> parDiscipline;
  // Répartition par hippodrome (top 5)
  final Map<String, StatDiscipline> parHippodrome;
  // ★ v9.93 : Perte maximale consécutive (maxDrawdown)
  final double maxDrawdown;
  // ★ v10.35 : Ventilation par type de pari (synergie avec vrais critères PMU)
  final Map<String, StatTypePari> parTypePari;

  // ★ BLOC 1 — PÉRIMÈTRE FINANCIER OFFICIEL
  //
  //  Ces champs existent pour qu'une statistique ne puisse JAMAIS présenter un
  //  résultat fictif comme mesuré, ni un indéterminé comme une perte.
  //
  /// Nombre de paris dont le sort financier est ÉTABLI par le moteur officiel.
  final int nbDetermines;

  /// Nombre de paris dont le résultat officiel est introuvable/insuffisant.
  /// Ils ne sont ni gagnants ni perdants : ils sont INCONNUS.
  final int nbNonDetermines;

  /// Somme des mises des paris DÉTERMINÉS uniquement (base du ROI).
  final double misesDeterminees;

  /// Somme des mises des paris indéterminés, tenue À PART.
  final double misesIndeterminees;

  /// Somme des remboursements officiels (jamais fondus dans le gain).
  final double remboursements;

  /// Couverture officielle en % : paris déterminés / paris simulés.
  final double couvertureOfficielle;

  /// Vrai si la couverture est trop faible pour que le ROI signifie quelque
  /// chose. Un ROI calculé sur 3 paris établis et 40 inconnus n'est pas un ROI.
  final bool couvertureInsuffisante;

  /// ★ PC-19 — MATRICE `3 modes × 4 références` de la cohorte backtestée.  ///
  /// ⚠️ CHAMP ADDITIF. Aucun calcul financier existant n'est modifié : le
  ///    backtesting continue de résoudre chaque pari par le moteur officiel.
  ///    La matrice APPORTE la comparaison que PC-19 exige — elle ne remplace
  ///    aucun chiffre. `null` quand la base de connaissances n'est pas
  ///    ouverte : on ne fabrique pas une comparaison sans source.
  final CohorteTroisModes? matriceTroisModes;

  /// ★ §7 — CE BACKTEST EST PROSPECTIF, PAS RÉTROSPECTIF.
  ///
  /// Il lit les `scoresIA` ENREGISTRÉS avant la course (voir l'en-tête du
  /// fichier) : aucun poids actuel n'entre dans la sélection des numéros.
  /// C'est l'opposé du Laboratoire, qui recalcule avec les poids du jour.
  /// À lire avec [SimulationResultat.estRetrospective].
  static const bool estRetrospective = false;

  /// ★ §7 — profondeur RÉELLE de la cohorte backtestée. `null` si vide.
  final DateTime? cohorteDu;
  final DateTime? cohorteAu;

  /// ★ §7 — courses ÉCARTÉES parce que leur confiance prédite est ABSENTE
  /// alors qu'un filtre de confiance était actif. Donnée manquante, jamais
  /// remplacée par 0 ni par 50. Compteur distinct de [nbExclusSousSeuil].
  final int nbExclusConfianceAbsente;

  /// ★ §7 — courses ÉCARTÉES parce que leur confiance OBSERVÉE est
  /// strictement sous le seuil. C'est un choix du filtre, pas une lacune.
  final int nbExclusSousSeuil;

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ §5.2 — SÉPARATION CHRONOLOGIQUE EXPLICITE ET INCERTITUDE MESURÉE
  // ══════════════════════════════════════════════════════════════════════════
  //
  //  CE QUI MANQUAIT, ET POURQUOI C'EST UN DÉFAUT
  //  ────────────────────────────────────────────
  //  · La cohorte était rendue par ses seules bornes `cohorteDu`/`cohorteAu`.
  //    Deux courses à la même date ne sont pas ordonnées : la démonstration
  //    « le passé ne contient aucune information du futur » exige de dire
  //    QUELLE course a servi de coupure, et combien de courses sont de part
  //    et d'autre. Sans cela, l'ordre chronologique restait une propriété du
  //    code, invérifiable depuis le résultat.
  //  · Les taux étaient publiés PONCTUELS. « 32 % sur 25 paris » et « 32 %
  //    sur 400 paris » s'affichaient de la même façon : l'incertitude
  //    d'échantillonnage n'était ni mesurée ni publiable, alors que
  //    `intervalleWilson` existait déjà dans `lib/utils/intervalle_wilson.dart`
  //    et n'était appelé par aucun backtesting.

  /// ★ §5.2 — DATE DE COUPURE CHRONOLOGIQUE : la date MÉDIANE des courses
  /// effectivement retenues, ou `null` si l'échantillon est vide.
  ///
  /// ⚠️ Ce n'est PAS une date de décision ni une frontière de stratégie : c'est
  ///    la borne qui rend l'ordre VÉRIFIABLE. Tout ce qui est strictement
  ///    antérieur est `anterieures`, tout ce qui est postérieur ou égal est
  ///    `posterieures`.
  final DateTime? dateCoupure;

  /// Nombre de courses STRICTEMENT antérieures à [dateCoupure].
  final int nbCoursesAnterieures;

  /// Nombre de courses à [dateCoupure] ou après.
  final int nbCoursesPosterieures;

  /// ★ §5.2 — INTERVALLE DE WILSON À 95 % DU TAUX DE RÉUSSITE.
  ///
  /// Calculé sur les paris **déterminés** (les seuls dont le sort est établi),
  /// par la fonction canonique `intervalleWilson`, jamais par une seconde
  /// formule. `null` quand aucun pari n'est déterminé : un intervalle sur zéro
  /// observation est une invention.
  IntervalleProportion? get intervalleTauxReussite => intervalleWilson(
        nbGagnes,
        nbDetermines,
      );

  /// Vrai si l'échantillon déterminé est trop petit pour qu'un taux soit
  /// interprétable comme une fréquence de réussite.
  ///
  /// ⚠️ Ce seuil ne gouverne que la PUBLICATION, jamais une décision : il ne
  ///    touche ni la mise, ni les seuils D4, ni l'apprentissage.
  bool get tauxNonInterpretable => nbDetermines < kEffectifMinimalBacktest;

  /// Libellé du taux, avec son incertitude, ou son refus explicite.
  ///
  /// ⚠️ Trois états distincts, jamais confondus : « pas de pari déterminé »,
  ///    « effectif trop faible », « taux publié avec son intervalle ».
  String get libelleTauxAvecIncertitude {
    if (nbDetermines == 0) {
      return 'aucun pari déterminé : aucun taux';
    }
    final IntervalleProportion? ic = intervalleTauxReussite;
    if (ic == null) return 'aucun pari déterminé : aucun taux';
    // `nbDetermines == 0` est déjà retourné ci-dessus : ici le taux existe.
    final String pct = '${tauxReussite!.toStringAsFixed(1)} %';
    if (tauxNonInterpretable) {
      return '$pct sur $nbDetermines pari(s) déterminé(s) — effectif sous '
          '$kEffectifMinimalBacktest : taux NON INTERPRÉTABLE comme une '
          'fréquence de réussite (IC 95 % théorique '
          '${(ic.bas * 100).toStringAsFixed(1)}–'
          '${(ic.haut * 100).toStringAsFixed(1)} %)';
    }
    return '$pct sur $nbDetermines pari(s) déterminé(s), '
        'IC 95 % ${(ic.bas * 100).toStringAsFixed(1)}–'
        '${(ic.haut * 100).toStringAsFixed(1)} %';
  }

  const BacktestResult({
    required this.courses,
    required this.miseTotal,
    required this.gainsTotal,
    required this.gainNet,
    required this.nbGagnes,
    required this.nbPerdus,
    this.nbRembourses = 0, // ★ BLOC 1 (validation financière)
    required this.nbTotal,
    required this.tauxReussite,
    required this.roi,
    required this.gainNetCumule,
    required this.meilleureSerieGagnante,
    required this.pireSeriesPerdantes,
    required this.courbeGains,
    required this.parDiscipline,
    required this.parHippodrome,
    this.maxDrawdown = 0.0, // ★ v9.93
    this.parTypePari = const {}, // ★ v10.35
    this.nbDetermines = 0, // ★ BLOC 1
    this.nbNonDetermines = 0, // ★ BLOC 1
    this.misesDeterminees = 0.0, // ★ BLOC 1
    this.misesIndeterminees = 0.0, // ★ BLOC 1
    this.remboursements = 0.0, // ★ BLOC 1
    this.couvertureOfficielle = 0.0, // ★ BLOC 1
    this.couvertureInsuffisante = false, // ★ BLOC 1
    this.matriceTroisModes, // ★ PC-19
    this.nbExclusConfianceAbsente = 0, // ★ §7
    this.nbExclusSousSeuil = 0, // ★ §7
    this.cohorteDu, // ★ §7
    this.cohorteAu, // ★ §7
    this.dateCoupure, // ★ §5.2
    this.nbCoursesAnterieures = 0, // ★ §5.2
    this.nbCoursesPosterieures = 0, // ★ §5.2
  });

  bool get estRentable => gainNet > 0;

  /// ★ A04 — gain net AFFICHABLE : `null` quand il ne repose sur aucune mise
  /// déterminée.
  ///
  /// `gainNet` (le champ) reste la somme des nets des paris DÉTERMINÉS — il ne
  /// change pas. Mais publier « Gain net : +0 € » sur une cohorte dont AUCUN
  /// pari n'a été déterminé ferait lire un résultat mesuré là où il n'y a
  /// qu'une absence de données. `null` ⇒ le libellé écrit « N/D ».
  double? get gainNetAffiche => misesDeterminees > 0 ? gainNet : null;

  String get resumeTexte {
    // ★ A04 — `roi` est null-able : un ROI indéterminé s'écrit « N/D ».
    final roiStr = roi == null
        ? 'N/D'
        : (roi! >= 0
            ? '+${roi!.toStringAsFixed(0)}%'
            : '${roi!.toStringAsFixed(0)}%');
    // ★ A04 — même règle pour le gain net : `null` ⇒ « N/D », sans signe.
    final gn = gainNetAffiche;
    final gnStr = gn == null
        ? 'N/D'
        : '${gn >= 0 ? "+" : ""}${gn.toStringAsFixed(0)} €';
    final base =
        '$nbGagnes gagnés / $nbTotal paris — ROI : $roiStr — Gain net : $gnStr';
    // ★ BLOC 1 : la couverture ET les indéterminés sont TOUJOURS annoncés.
    //   Sans eux, l'utilisateur lirait un ROI sur un sous-ensemble sans le
    //   savoir — exactement ce que le mandat interdit.
    final couv = 'Couverture officielle : '
        '${couvertureOfficielle.toStringAsFixed(0)} %';
    final inde = nbNonDetermines > 0
        ? ' — $nbNonDetermines pari(s) NON DÉTERMINÉ(S) '
            '(${misesIndeterminees.toStringAsFixed(0)} € non comptés)'
        : '';
    final alerte = couvertureInsuffisante
        ? ' ⚠️ Couverture insuffisante : ce ROI n\'est pas représentatif.'
        : '';
    // ★ §7 — LES EXCLUSIONS DU FILTRE SONT ANNONCÉES, PAS MASQUÉES.
    //   Sans cette ligne, l'utilisateur lirait un échantillon réduit sans
    //   savoir pourquoi — et croirait que ces courses n'existaient pas.
    final exclus = (nbExclusConfianceAbsente + nbExclusSousSeuil) == 0
        ? ''
        : ' — ${nbExclusConfianceAbsente + nbExclusSousSeuil} course(s) '
            'hors filtre de confiance '
            '($nbExclusConfianceAbsente sans confiance mesurée, '
            '$nbExclusSousSeuil sous le seuil)';
    return '$base — $couv$inde$alerte$exclus';
  }
}

// ★ v9.82 : classe rendue publique (était _StatDiscipline) pour accès depuis ia_performance_screen
class StatDiscipline {
  int nbTotal = 0;
  int nbGagnes = 0;
  double gainNet = 0.0;

  /// ★ BLOC 1 — paris dont le résultat officiel est INDISPONIBLE.
  /// Ils sont comptés pour que l'utilisateur voie l'échantillon réel, mais ils
  /// ne sont ni gagnés ni perdus et n'entrent dans aucun taux.
  int nbNonDetermines = 0;

  /// Taux calculé sur les paris DÉTERMINÉS seulement. `null` si aucun : un
  /// taux inconnu n'est pas 0 %.
  double? get taux {
    final determines = nbTotal - nbNonDetermines;
    return determines > 0 ? nbGagnes / determines * 100 : null;
  }
}

// ─── Stats par type de pari ─────────────────────────────────────────────────
// ★ v10.35 : Ventilation par type de pari — même structure que StatDiscipline
//            + Kelly optimal calculé depuis le taux de réussite réel
class StatTypePari {
  int nbTotal = 0;
  int nbGagnes = 0;
  double gainNet = 0.0;
  double miseTotal = 0.0;
  int maxSerie = 0; // série perdante max pour ce type
  int _serieCourante = 0;

  /// ★ BLOC 1 — paris de ce type dont le résultat officiel est INDISPONIBLE.
  int nbNonDetermines = 0;

  /// ★ BLOC 1 (validation financière) — paris REMBOURSÉS de ce type.
  /// Mise rendue : ni gain ni perte, aucune série brisée.
  int nbRembourses = 0;

  /// Nombre de paris réellement établis pour ce type.
  ///
  /// ⚠️ `nbTotal` ne compte QUE les paris déterminés (voir [ajouterPari] et
  ///    [ajouterPariRembourse]) : un indéterminé ne dilue donc pas le taux,
  ///    et un remboursement non plus.
  int get nbDetermines => nbTotal;

  /// Taux sur les paris DÉTERMINÉS. `null` si aucun : inconnu ≠ 0 %.
  double? get taux => nbTotal > 0 ? nbGagnes / nbTotal * 100 : null;
  double? get roi => miseTotal > 0 ? (gainNet / miseTotal) * 100 : null;

  // ★ É10 renforcée / PC-08 (NA-11) — cote nette OBSERVÉE, plus 3,5 fixe.
  double _gainNetGagnants = 0;
  double _miseGagnants = 0;

  /// Gain net moyen par euro misé sur les paris GAGNÉS de ce type ; `null`
  /// si aucun pari gagné n'a été mesuré.
  double? get coteNetteObservee =>
      _miseGagnants > 0 ? _gainNetGagnants / _miseGagnants : null;

  /// Fraction de Kelly `(p·b − q) / b`, avec `p` = fréquence de réussite
  /// observée et `b` = [coteNetteObservee]. `null` quand elle n'est pas
  /// calculable (moins de 5 paris, ou aucun gain mesuré) : inconnu ≠ 0.
  ///
  /// Avant, `b` valait 3,5 pour tous les types de pari : à p = 0,30 le
  /// résultat passait de 10 % à 0 % selon cette seule constante.
  double? kellyFraction() {
    if (nbTotal < 5) return null;
    final double? b = coteNetteObservee;
    if (b == null || b <= 0) return null;
    final p = nbGagnes / nbTotal;
    final k = (p * b - (1.0 - p)) / b;
    return k.clamp(0.0, 0.25);
  }

  void ajouterPari(bool gagne, double gain, double mise) {
    nbTotal++;
    miseTotal += mise;
    gainNet += gain;
    if (gagne) {
      nbGagnes++;
      _gainNetGagnants += gain;
      _miseGagnants += mise;
      _serieCourante = 0;
    } else {
      _serieCourante++;
      if (_serieCourante > maxSerie) maxSerie = _serieCourante;
    }
  }

  /// ★ BLOC 1 (validation financière) — enregistre un pari REMBOURSÉ.
  ///
  /// Il compte dans l'échantillon ([nbTotal], [miseTotal]) parce que sa mise a
  /// bien été engagée puis rendue, mais il n'est NI gagné NI perdu :
  ///   • `nbGagnes` inchangé → il ne gonfle pas le taux de réussite ;
  ///   • `_serieCourante` inchangée → il ne brise aucune série, ni ne
  ///     l'allonge. Le compter comme perte ferait apparaître une série
  ///     perdante là où l'utilisateur a récupéré son argent.
  void ajouterPariRembourse(double remboursement, double mise) {
    nbTotal++;
    miseTotal += mise;
    // Le net d'un remboursement intégral est exactement nul ; on transporte
    // néanmoins la valeur rendue par le moteur plutôt que de la supposer.
    gainNet += remboursement - mise;
    nbRembourses++;
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  §7 — CE BACKTESTING N'EST PAS UNE SIMULATION RÉTROSPECTIVE (17/12/2026)
//
//  La distinction est établie ICI, une fois, pour qu'elle ne soit jamais
//  confondue avec celle du Laboratoire :
//
//    • LABORATOIRE (`SimulationService`) → RÉTROSPECTIF.
//      Il RECALCULE le classement avec les POIDS D'AUJOURD'HUI sur des
//      courses anciennes. Ces poids ont appris sur ces courses.
//      `SimulationResultat.estRetrospective == true`.
//
//    • BACKTESTING (`BacktestingService`, ce fichier) → PROSPECTIF.
//      Il ne recalcule RIEN : il lit les `scoresIA` ENREGISTRÉS au moment du
//      pronostic, donc ce que l'IA savait AVANT la course. Le seul autre
//      élément lu est `typePariConseille`, enregistré aussi. Aucun poids
//      actuel n'entre dans la sélection des numéros.
//
//  ⚠️ Conséquence à ne pas oublier : le backtesting mesure la performance de
//     l'IA TELLE QU'ELLE ÉTAIT, ce qui est la bonne question pour un
//     backtest. Le Laboratoire mesure l'effet d'un CURSEUR sur des courses
//     passées, ce qui est la bonne question pour une optimisation. Les deux
//     chiffres n'ont pas la même nature et ne se comparent pas.
//
//  ★ Ce marquage ne change AUCUN calcul : il rend seulement explicite ce que
//    le code faisait déjà.
// ═══════════════════════════════════════════════════════════════════════════

// ═══════════════════════════════════════════════════════════════════════════
//  §7 — FILTRE DE CONFIANCE : RÈGLE COMMUNE ET UNIQUE (17/12/2026)
//
//  ⚠️ AVANT : deux règles coexistaient et ne retenaient pas le même échantillon.
//
//    • `BacktestingService.lancer()` ............ `p.confiancePredite ?? 50.0`
//        une confiance ABSENTE devenait 50 → elle SURVIVAIT à tout seuil ≤ 50
//        et entrait dans l'échantillon comme si elle avait été observée ;
//    • `ia_tab_backtesting.dart` (martingale) ... `(p.confiancePredite ?? 0)`
//        la même confiance absente devenait 0 → elle était ÉCARTÉE dès que le
//        seuil dépassait 0.
//
//  Deux écrans, deux échantillons, deux résultats — à partir de la même
//  donnée. C'est exactement le défaut que le §7 demande de corriger.
//
//  ── LA RÈGLE ──────────────────────────────────────────────────────────────
//
//  Une confiance ABSENTE n'est ni 0 ni 50 : c'est une DONNÉE MANQUANTE. On ne
//  l'invente pas, on constate qu'elle manque.
//
//    1. Aucun filtre (seuil ≤ 0) → la course RESTE. La confiance n'est pas
//       connue, cela ne disqualifie pas la course : le filtre n'est pas actif.
//       La confiance affichée reste `null` — jamais un nombre inventé.
//    2. Filtre actif (seuil > 0) ET confiance absente → la course est ÉCARTÉE
//       et comptée à part. Sans confiance observée, on ne peut pas affirmer
//       qu'elle satisfait le seuil.
//    3. Filtre actif ET confiance observée → retenue si ≥ seuil, écartée sinon.
//
//  Ce comportement est celui que `roi_value_service.dart` applique DÉJÀ pour
//  les faux favoris (`confiance == null → continue`) : on ne fait que le
//  généraliser, on ne l'invente pas.
//
//  ★ Aucune capacité n'est retirée : le filtre de confiance reste utilisable,
//    l'échantillon non filtré reste entier quand le seuil vaut 0, et les
//    compteurs rendent visibles les exclusions au lieu de les masquer.
// ═══════════════════════════════════════════════════════════════════════════

/// Ce que le filtre de confiance décide pour UNE course.
///
/// Trois issues distinctes, jamais confondues : la course peut être retenue,
/// écartée parce que sa confiance observée est sous le seuil, ou écartée parce
/// que sa confiance est ABSENTE (donnée manquante — motif différent).
enum DecisionFiltreConfiance {
  /// Retenue dans l'échantillon.
  retenue,

  /// Confiance observée, mais strictement inférieure au seuil.
  sousSeuil,

  /// Confiance absente alors qu'un filtre est actif : exclue, et comptée.
  confianceAbsente,
}

/// Règle UNIQUE du filtre de confiance, partagée par le service et l'interface.
///
/// Fonction PURE : ne lit rien, ne modifie rien, ne dépend que de ses
/// arguments — donc reproductible et vérifiable.
///
/// [confiance] : la confiance prédite, ou `null` si elle n'a jamais été
///               enregistrée. **Jamais remplacée par une valeur par défaut.**
/// [seuil]     : seuil minimal ; `<= 0` signifie « aucun filtre ».
DecisionFiltreConfiance deciderFiltreConfiance(
  double? confiance, {
  required double seuil,
}) {
  if (seuil <= 0.0) return DecisionFiltreConfiance.retenue;
  if (confiance == null) return DecisionFiltreConfiance.confianceAbsente;
  if (confiance < seuil) return DecisionFiltreConfiance.sousSeuil;
  return DecisionFiltreConfiance.retenue;
}

/// Raccourci : la course passe-t-elle le filtre de confiance ?
///
/// ⚠️ C'est la SEULE question que doit poser un appelant. Écrire
///    `(p.confiancePredite ?? 50) >= seuil` ou `(p.confiancePredite ?? 0) >= seuil`
///    fabrique une observation : les deux formes sont interdites.
bool passeFiltreConfiance(double? confiance, {required double seuil}) =>
    deciderFiltreConfiance(confiance, seuil: seuil) ==
    DecisionFiltreConfiance.retenue;

// ─── Service de backtesting ───────────────────────────────────────────────────
class BacktestingService {
  static final BacktestingService _instance = BacktestingService._();
  static BacktestingService get instance => _instance;
  BacktestingService._();

  /// Lance une simulation sur l'historique IaMemoryService.
  ///
  /// [mise]        : mise fixe par course (ex: 10.0 €)
  /// [typePari]    : 'Simple Gagnant', 'Simple Placé', 'Conseil IA' (utilise le type conseillé)
  /// [nbJours]     : nombre de jours à simuler (7, 14, 30, 60, 90)
  /// [confianceMin]: seuil minimum de confiance pour parier (0-100)
  /// [discipline]  : ★ v10.20 — filtre sur une discipline (null = toutes)
  /// [hippodrome]  : ★ v10.20 — filtre sur un hippodrome (null = tous)
  Future<BacktestResult> lancer({
    required double mise,
    String typePari = 'Conseil IA',
    int nbJours = 30,
    double confianceMin = 0.0,
    String? discipline, // ★ v10.20
    String? hippodrome, // ★ v10.20
  }) async {
    final pronostics = IaMemoryService.instance.pronostics;
    final limiteDate = DateTime.now().subtract(Duration(days: nbJours));

    // Filtrer les pronostics avec résultats réels, dans la période
    // ★ v10.20 : + filtre discipline / hippodrome optionnel
    final avecResultats = pronostics
        .where((p) =>
            p.resultatsReels &&
            p.arriveeReelle != null &&
            p.arriveeReelle!.isNotEmpty &&
            p.datePronostic.isAfter(limiteDate) &&
            (discipline == null || p.discipline == discipline) &&
            (hippodrome == null || p.hippodrome == hippodrome))
        .toList()
      ..sort((a, b) => a.datePronostic.compareTo(b.datePronostic));

    if (avecResultats.isEmpty) {
      return BacktestResult(
        courses: [],
        miseTotal: 0,
        gainsTotal: 0,
        gainNet: 0,
        nbGagnes: 0,
        nbPerdus: 0,
        nbTotal: 0,
        // ★ A04 — cohorte vide : aucun dénominateur ⇒ indéterminé, jamais 0.
        tauxReussite: null,
        roi: null,
        gainNetCumule: 0,
        meilleureSerieGagnante: 0,
        pireSeriesPerdantes: 0,
        courbeGains: [],
        parDiscipline: {},
        parHippodrome: {},
        parTypePari: {},
      );
    }

    // ★ §5.2 — SÉPARATION CHRONOLOGIQUE, MESURÉE ET PUBLIÉE.
    //
    //   `avecResultats` est déjà trié par date croissante (voir le `..sort`
    //   ci-dessus). L'ordre est donc garanti AVANT toute simulation : aucune
    //   course postérieure n'entre dans le calcul d'une course antérieure, et
    //   aucun poids n'est réestimé à partir du futur (le backtesting ne
    //   réestime d'ailleurs rien : il lit les `scoresIA` enregistrés).
    //
    //   Ce qui manquait n'était pas l'ordre, mais sa PREUVE lisible : la
    //   coupure médiane et les effectifs de part et d'autre. Sans elles,
    //   « séparation chronologique » restait une propriété du code,
    //   invérifiable depuis le résultat publié.
    final DateTime coupure =
        avecResultats[avecResultats.length ~/ 2].datePronostic;
    int nbAnterieures = 0;
    int nbPosterieures = 0;
    for (final p in avecResultats) {
      if (p.datePronostic.isBefore(coupure)) {
        nbAnterieures++;
      } else {
        nbPosterieures++;
      }
    }

    // ★ BLOC 1 — PÉRIMÈTRE FINANCIER : plus aucun calcul local.
    //
    //   Chaque pari est résolu par `FinanceSimulateurOfficiel.simulerPari`,
    //   qui délègue au moteur officiel. Ce service ne fait plus que :
    //     • CHOISIR les numéros à jouer (règle IA : top N des scores) ;
    //     • CHOISIR le type de pari ;
    //     • ADDITIONNER ce que le moteur rend.
    //
    //   ⚠️ Choix anti-triche : la sélection n'utilise QUE `scoresIA`, donc
    //      uniquement ce que l'IA savait AVANT la course. `arriveeReelle`
    //      n'intervient que pour l'AFFICHAGE du rang constaté, jamais dans la
    //      décision ni dans le calcul financier.
    final List<BacktestCourse> courses = [];
    final List<double> courbeGains = [];
    final Map<String, StatDiscipline> parDisc = {};
    final Map<String, StatDiscipline> parHippo = {};

    int serieGagnante = 0;
    int maxSerieGagnante = 0;
    int seriePerdante = 0;
    int maxSeriePerdante = 0;
    int nbGagnes = 0;
    int nbPerdus = 0;
    // ★ §7 — EXCLUSIONS DU FILTRE DE CONFIANCE, tenues À PART.
    //   Deux motifs distincts : confiance ABSENTE (donnée manquante) et
    //   confiance OBSERVÉE mais sous le seuil (choix du filtre). Les fondre
    //   effacerait la différence entre « on ne sait pas » et « on sait que
    //   c'est trop bas ».
    int nbExclusConfianceAbsente = 0;
    int nbExclusSousSeuil = 0;
    // ★ BLOC 1 (validation financière) : paris REMBOURSÉS — mise rendue,
    //   ni gain ni perte. Compteur propre, jamais fondu dans `nbPerdus`.
    int nbRembourses = 0;
    int nbNonDetermines = 0;
    double gainCumule = 0.0;
    double misesDeterminees = 0.0;
    double misesIndeterminees = 0.0;
    double remboursementsTotal = 0.0;
    double gainsBrutsTotal = 0.0;

    for (final p in avecResultats) {
      // ★ §7 — PLUS AUCUNE VALEUR INVENTÉE.
      //
      //   AVANT : `final confiance = p.confiancePredite ?? 50.0;` puis
      //           `if (confiance < confianceMin) continue;`
      //   Une confiance ABSENTE devenait 50. Conséquence mesurable : avec le
      //   seuil par défaut (0), et pour tout seuil ≤ 50, une course dont la
      //   confiance n'a jamais été observée ENTRait dans l'échantillon du
      //   backtesting comme si sa confiance valait 50 — et l'utilisateur
      //   lisait « Confiance ≥ 30 pts » sur des courses qui n'en avaient pas.
      //
      //   APRÈS : la règle commune `deciderFiltreConfiance` tranche. Une
      //   confiance absente est EXCLUE quand un filtre est actif, et comptée
      //   dans `nbExclusConfianceAbsente`. Aucun 0, aucun 50 n'est fabriqué.
      final double? confiance = p.confiancePredite;
      final DecisionFiltreConfiance decision =
          deciderFiltreConfiance(confiance, seuil: confianceMin);
      if (decision == DecisionFiltreConfiance.confianceAbsente) {
        nbExclusConfianceAbsente++;
        continue;
      }
      if (decision == DecisionFiltreConfiance.sousSeuil) {
        nbExclusSousSeuil++;
        continue;
      }

      final arrivee = p.arriveeReelle!;

      // Type de pari effectif — règle HISTORIQUE conservée telle quelle.
      final typeEffectif = typePari == 'Conseil IA'
          ? (p.typePariConseille ?? 'Simple Gagnant')
          : typePari;

      // Numéros joués : top N des scores IA, N dépendant du type. Aucune
      // information post-course n'entre ici.
      final nbNum = FinanceSimulateurOfficiel.nbNumerosPourType(typeEffectif);
      final numerosJoues = _getTopNIA(p.scoresIA, nbNum);
      if (numerosJoues.isEmpty) continue;

      // Rang constaté du premier numéro joué : AFFICHAGE uniquement.
      final rang = arrivee.indexOf(numerosJoues.first) + 1;
      final rangReel = rang > 0 ? rang : null;

      // ── RÉSOLUTION OFFICIELLE ──────────────────────────────────────────
      final ResultatFinancierSimule sim;
      if (typeEffectif == 'Gagnant+Placé') {
        // Mise historique : une mise sur chaque composante (le gain était
        // auparavant calculé sur `mise * cote - mise * 2`). On ne change pas
        // cette règle de mise, on change seulement QUI calcule le gain.
        sim = await FinanceSimulateurOfficiel.simulerGagnantPlace(
          courseKey: p.courseKey,
          numero: numerosJoues.first,
          miseGagnant: mise,
          misePlace: mise,
        );
      } else {
        sim = await FinanceSimulateurOfficiel.simulerPari(
          courseKey: p.courseKey,
          typePari: typeEffectif,
          numerosJoues: numerosJoues,
          mise: mise,
        );
      }

      final gagne = sim.sort == SortPariSimule.gagne;
      final rembourse = sim.sort == SortPariSimule.rembourse;
      final estDetermine = sim.estDetermine;

      if (estDetermine) {
        misesDeterminees += sim.mise;
        gainsBrutsTotal += sim.gain ?? 0.0;
        remboursementsTotal += sim.remboursement ?? 0.0;
        gainCumule += sim.resultatNet ?? 0.0;
        courbeGains.add(gainCumule);
        if (gagne) {
          nbGagnes++;
          serieGagnante++;
          seriePerdante = 0;
          if (serieGagnante > maxSerieGagnante) {
            maxSerieGagnante = serieGagnante;
          }
        } else if (rembourse) {
          // ★ CORRECTION BLOC 1 (validation financière) — REMBOURSEMENT.
          //
          //   DÉFAUT CORRIGÉ : `sim.sort` pouvait valoir `rembourse` (mise
          //   rendue) et tombait dans la branche `else` → compté PERDU et
          //   brisait une série gagnante. Un remboursement n'est pas une
          //   perte : le net vaut 0 (remb − mise), donc il n'entre pas dans
          //   le résultat, et il ne doit casser AUCUNE série — sinon une
          //   série gagnante serait interrompue par une annulation.
          nbRembourses++;
          // Séries INCHANGÉES : ni incrément, ni remise à zéro.
        } else {
          nbPerdus++;
          seriePerdante++;
          serieGagnante = 0;
          if (seriePerdante > maxSeriePerdante) {
            maxSeriePerdante = seriePerdante;
          }
        }
      } else {
        // ⚠️ NON DÉTERMINÉ : la mise n'entre PAS dans `misesDeterminees`, la
        //    course n'entre NI dans la courbe NI dans le résultat net, et elle
        //    ne compte NI comme gain NI comme perte.
        //
        //    ★ CORRECTION BLOC 1 (validation financière) — ELLE INTERROMPT
        //    AUSSI LES DEUX SÉRIES.
        //
        //    DÉFAUT MESURÉ (test `5.1`, ROUGE) : laisser les compteurs de série
        //    intacts (« neutre ») RELIE deux séries à travers l'inconnu. Trois
        //    gains, une course sans résultat, deux gains → on annonçait
        //    « 5 gains consécutifs ». C'est faux : la 4ᵉ course n'a pas de
        //    résultat, on ne sait pas ce qui s'y est passé.
        //
        //    La règle correcte n'est donc pas « neutre » mais « SÉPARATEUR » :
        //    un indéterminé clôt le segment courant sans rien y ajouter. Les
        //    séries mesurées ne valent alors que DANS un segment continu de
        //    courses connues — ce qui est la seule chose démontrable.
        //
        //    Différence avec un remboursement : celui-ci est CONNU (on sait que
        //    la mise est rendue), il n'interrompt donc rien ; l'indéterminé,
        //    lui, est une ignorance, et une ignorance ne peut pas servir de
        //    pont.
        nbNonDetermines++;
        misesIndeterminees += sim.mise;
        serieGagnante = 0;
        seriePerdante = 0;
      }

      // Ventilations : les indéterminés y sont comptés SÉPARÉMENT.
      final disc = p.discipline.isNotEmpty ? p.discipline : 'Inconnu';
      parDisc.putIfAbsent(disc, () => StatDiscipline());
      parDisc[disc]!.nbTotal++;
      if (gagne) parDisc[disc]!.nbGagnes++;
      if (estDetermine) parDisc[disc]!.gainNet += sim.resultatNet ?? 0.0;
      // ★ CORRECTION BLOC 1 : ce compteur était incrémenté INCONDITIONNELLEMENT
      //   (donc pour toutes les courses), ce qui rendait « non déterminés »
      //   égal au nombre total de paris et faussait toute couverture par
      //   discipline. Il ne doit compter QUE les indéterminés.
      if (!estDetermine) parDisc[disc]!.nbNonDetermines++;

      final hippo = p.hippodrome.isNotEmpty ? p.hippodrome : 'Inconnu';
      parHippo.putIfAbsent(hippo, () => StatDiscipline());
      parHippo[hippo]!.nbTotal++;
      if (gagne) parHippo[hippo]!.nbGagnes++;
      if (estDetermine) parHippo[hippo]!.gainNet += sim.resultatNet ?? 0.0;
      if (!estDetermine) parHippo[hippo]!.nbNonDetermines++;

      courses.add(BacktestCourse(
        courseKey: p.courseKey,
        nomCourse: p.nomCourse,
        hippodrome: p.hippodrome,
        discipline: p.discipline,
        date: p.datePronostic,
        confianceIA: confiance,
        typePariConseille: typeEffectif,
        arriveeReelle: arrivee,
        rangFavoriIA: rangReel,
        mise: sim.mise,
        gainNet: estDetermine ? sim.resultatNet : null,
        gagne: estDetermine ? gagne : null,
        sort: sim.sort,
        gainsBruts: estDetermine ? sim.gain : null,
        remboursements: estDetermine ? sim.remboursement : null,
        motifIndetermination: sim.motifIndetermination,
        numerosJoues: numerosJoues,
      ));
    }

    // ── VENTILATION PAR TYPE : reconstruite depuis `courses` ────────────────
    //  Elle est calculée APRÈS la boucle, à partir des résultats officiels
    //  déjà obtenus : aucune deuxième résolution, aucun second moteur.
    final Map<String, StatTypePari> parType = {};
    for (final c in courses) {
      parType.putIfAbsent(c.typePariConseille, () => StatTypePari());
      final st = parType[c.typePariConseille]!;
      if (c.estDetermine) {
        if (c.sort == SortPariSimule.rembourse) {
          st.ajouterPariRembourse(c.remboursements ?? 0.0, c.mise);
        } else {
          st.ajouterPari(c.gagne ?? false, c.gainNet ?? 0.0, c.mise);
        }
      } else {
        st.nbNonDetermines++;
      }
    }

    // ★ v9.93 : Calculer le maxDrawdown (perte maximale consécutive sur la courbe des gains)
    double maxDrawdown = 0.0;
    if (courbeGains.isNotEmpty) {
      double peak = courbeGains.first;
      for (final g in courbeGains) {
        if (g > peak) peak = g;
        final drawdown = peak - g;
        if (drawdown > maxDrawdown) maxDrawdown = drawdown;
      }
    }

    // ★ BLOC 1 — AGRÉGATS OFFICIELS.
    //   `nbPerdus` n'est plus « total − gagnés » : ce serait compter les
    //   indéterminés comme des pertes. Il vient du moteur, pas d'une soustraction.
    final nbTotal = courses.length;
    // ★ BLOC 1 (validation financière) : un REMBOURSEMENT est un sort ÉTABLI.
    //   L'oublier ici ferait baisser artificiellement la couverture officielle
    //   et laisserait croire à des données manquantes là où le PMU a répondu.
    final nbDetermines = nbGagnes + nbPerdus + nbRembourses;
    final miseTotal = misesDeterminees;
    final gainsTotal = gainsBrutsTotal;
    final gainNet = gainCumule;
    // ★ A04 — le quotient est INCHANGÉ ; seule son impossibilité cesse de
    //   produire un zéro : pas de dénominateur ⇒ `null` (indéterminé).
    final double? taux =
        nbDetermines > 0 ? nbGagnes / nbDetermines * 100 : null;
    final double? roi =
        misesDeterminees > 0 ? (gainNet / misesDeterminees) * 100 : null;
    final couverture = nbTotal > 0 ? nbDetermines / nbTotal * 100 : 0.0;
    final couvertureInsuffisante = nbTotal > 0 && couverture < 50.0;

    // Top 5 hippodromes seulement
    final topHippos = Map.fromEntries(
      (parHippo.entries.toList()
            ..sort((a, b) => b.value.nbTotal.compareTo(a.value.nbTotal)))
          .take(5),
    );

    // ★ PC-19 — RACCORDEMENT EFFECTIF DU CONSOMMATEUR « BACKTESTING ».
    //
    //   La matrice est lue sur la MÊME base de connaissances que celle qui a
    //   servi au backtesting. Elle est AJOUTÉE au résultat : elle n'entre dans
    //   aucun de ses champs financiers, qui restent calculés par le moteur
    //   officiel.
    //
    //   ⚠️ Échec de lecture ≠ backtesting en échec : si la base n'est pas
    //      ouvrable, la matrice vaut `null` et les chiffres financiers, eux,
    //      restent valides. On ne fait pas tomber une mesure financière
    //      établie à cause d'une lecture de comparaison.
    CohorteTroisModes? matrice;
    final DepotSqlite? depot = PontElo.instance.depotPourSauvegarde;
    if (depot != null) {
      matrice = await lireCohorteTroisModes(depot: depot, limite: 200);
    }

    debugPrint('[Backtesting] ✅ $nbTotal paris simulés sur $nbJours jours '
        '— déterminés : $nbDetermines ($nbGagnes gagnés / $nbPerdus perdus), '
        'non déterminés : $nbNonDetermines — couverture : '
        '${couverture.toStringAsFixed(0)} % — Gain net officiel : '
        '${misesDeterminees > 0 ? "${gainNet.toStringAsFixed(0)} €" : "N/D"} '
        '— ROI officiel : '
        '${roi == null ? "N/D" : "${roi.toStringAsFixed(0)} %"}');

    return BacktestResult(
      courses: courses,
      miseTotal: miseTotal,
      gainsTotal: gainsTotal,
      gainNet: gainNet,
      nbGagnes: nbGagnes,
      nbPerdus: nbPerdus,
      nbRembourses: nbRembourses,
      nbTotal: nbTotal,
      tauxReussite: taux,
      roi: roi,
      gainNetCumule: gainCumule,
      meilleureSerieGagnante: maxSerieGagnante,
      pireSeriesPerdantes: maxSeriePerdante,
      courbeGains: courbeGains,
      parDiscipline: parDisc,
      parHippodrome: topHippos,
      maxDrawdown: maxDrawdown, // ★ v9.93
      parTypePari: parType, // ★ v10.35
      // ★ BLOC 1
      nbDetermines: nbDetermines,
      nbNonDetermines: nbNonDetermines,
      misesDeterminees: misesDeterminees,
      misesIndeterminees: misesIndeterminees,
      remboursements: remboursementsTotal,
      couvertureOfficielle: couverture,
      couvertureInsuffisante: couvertureInsuffisante,
      matriceTroisModes: matrice, // ★ PC-19
      // ★ §7 — exclusions du filtre de confiance, comptées séparément.
      nbExclusConfianceAbsente: nbExclusConfianceAbsente,
      nbExclusSousSeuil: nbExclusSousSeuil,
      // ★ §7 — profondeur réelle de la cohorte (`avecResultats` est déjà trié).
      cohorteDu: avecResultats.first.datePronostic,
      cohorteAu: avecResultats.last.datePronostic,
      // ★ §5.2 — SÉPARATION CHRONOLOGIQUE PUBLIÉE, PAS SEULEMENT RESPECTÉE.
      dateCoupure: coupure,
      nbCoursesAnterieures: nbAnterieures,
      nbCoursesPosterieures: nbPosterieures,
    );
  }

  // ═════════════════════════════════════════════════════════════════════════
  //  ★ BLOC 1 — SUPPRESSION DU CALCULATEUR FICTIF
  //
  //  Ce qui a été RETIRÉ ici, et pourquoi (mesuré, pas supposé) :
  //
  //    • repli `4.5` quand la cote PMU manquait  → dividende inventé ;
  //    • `cotePlaceEstimee = coteGagnant / 4`     → cote placé inventée ;
  //    • Couplé Gagnant  × 8.0                    → multiplicateur inventé ;
  //    • Couplé Placé    × 4.0                    → multiplicateur inventé ;
  //    • Tiercé ordre    × 50.0 / désordre × 20.0 → multiplicateurs inventés ;
  //    • Quarté+ 4/4     × 40.0 / bonus × 5.0     → multiplicateurs inventés ;
  //    • Quinté+ 5/5     × 100.0 / bonus × 8.0    → multiplicateurs inventés.
  //
  //  Aucun de ces nombres n'a jamais été publié par le PMU. Ils produisaient
  //  des ROI et des courbes de gains entièrement fictifs, présentés comme des
  //  mesures.
  //
  //  REMPLACEMENT : `FinanceSimulateurOfficiel.simulerPari`, qui délègue au
  //  moteur officiel via la chaîne commune. Aucun second moteur financier.
  // ═════════════════════════════════════════════════════════════════════════

  /// Retourne les N numéros avec les meilleurs scores IA
  List<int> _getTopNIA(Map<String, double> scoresIA, int n) {
    final sorted = scoresIA.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted
        .take(n)
        .map((e) => int.tryParse(e.key))
        .whereType<int>()
        .toList();
  }

  /// Résumé rapide : combien de courses avec résultats disponibles
  int get nbCoursesDisponibles => IaMemoryService.instance.pronostics
      .where((p) => p.resultatsReels && p.arriveeReelle != null)
      .length;

  /// Plage de dates disponible
  ({DateTime? debut, DateTime? fin}) get plageDisponible {
    final avecResultats = IaMemoryService.instance.pronostics
        .where((p) => p.resultatsReels)
        .map((p) => p.datePronostic)
        .toList();
    if (avecResultats.isEmpty) return (debut: null, fin: null);
    avecResultats.sort();
    return (debut: avecResultats.first, fin: avecResultats.last);
  }
}
