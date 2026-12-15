// ═══════════════════════════════════════════════════════════════════════════
//  IA NARRATIVE MODELS — v10.66
//  Couche narrative d'affichage uniquement.
//  Ne modifie aucun calcul IA, aucun poids, aucun pronostic.
//
//  v10.65 : ajout taux7j, taux7jPrecedent, meilleureDiscipline,
//           widgetPremiumLePlusStable, progression7j, regression7j
//  v10.66 : ajout typePariLePlusStable, typePariLePlusInstable,
//           signalExpertDisponible, getter aTypePari
// ═══════════════════════════════════════════════════════════════════════════

class IaNarrativeContext {
  final String pseudoUtilisateur;

  // ── Comparaison jour J vs hier ────────────────────────────────────────────
  final int nbCoursesJour;
  final int nbBonnesCoursesJour;
  final int nbCoursesHier;
  final int nbBonnesCoursesHier;

  // ★ PC-15 / BL2-A15 — NULLABLE, CAR LA DONNÉE N'EXISTE PAS DANS CE CONTEXTE.
  //   Aucune source authentique de ROI n'alimente ce contexte narratif :
  //   `RapportJournalier` ne porte AUCUN champ de retour sur mise. Les deux
  //   champs recevaient donc la constante `0`, ce qui affirmait « ROI nul »
  //   alors qu'il s'agissait de « non mesuré ». `null` = information
  //   INDISPONBLE ; `0.0` = zéro RÉELLEMENT constaté (une journée peut finir
  //   exactement à l'équilibre). Aucun calcul financier n'a été créé pour les
  //   remplir : les deux champs n'ont aucun consommateur.
  final double? roiJour;
  final double? roiHier;

  // ── Streaks premium ───────────────────────────────────────────────────────
  final int streakPlusSur;
  final int streakMeilleurPari;
  final int streakTopEquilibre;
  final int streakPlusRentable;
  final int streakConseilJour;

  // ── ★ v10.65 : Tendances 7 jours ─────────────────────────────────────────
  /// Taux de réussite moyen sur les 7 derniers jours (0.0–1.0).
  final double taux7j;

  /// Taux de réussite moyen sur les 7 jours précédents (jours 8–14).
  final double taux7jPrecedent;

  // ── ★ v10.65 : Points forts ───────────────────────────────────────────────
  /// Meilleure discipline IA sur la période récente (ex : 'Plat', 'Trot').
  /// Vide si non disponible.
  final String meilleureDiscipline;

  /// Widget premium le plus stable (ex : 'Conseil du Jour', 'Meilleur Pari').
  /// Vide si non disponible.
  ///
  /// ★ PC-15 / BL2-A15 — désormais alimenté par les séries réelles de
  /// `IaMemoryService.calculerStreakPremium(sourceWidget: …)` (les 5 widgets).
  /// Le widget n'est désigné que si AU MOINS UN streak est ≥ 2 jours (seuil
  /// d'affichage existant `PremiumStreak.actif`) ET si le maximum est UNIQUE :
  /// deux widgets à égalité ne permettent pas de désigner « le plus stable »,
  /// l'état reste alors indisponible (chaîne vide).
  final String widgetPremiumLePlusStable;

  // ── ★ v10.66 : Type de pari & signal expert ───────────────────────────────
  /// Type de pari le plus stable sur 14 jours (ex : 'Simple Gagnant').
  /// Null si données insuffisantes.
  final String? typePariLePlusStable;

  /// Type de pari le moins stable sur 14 jours (ex : 'Quinté+').
  /// Null si données insuffisantes.
  ///
  /// ★ PC-15 / BL2-A15 — ÉTAT INCONNU ASSUMÉ. Ce champ n'a AUCUN
  /// consommateur (`[MESURÉ]` : 2 seuls sites, le modèle et le constructeur
  /// de `home_screen.dart`). Aucun indicateur statistique n'a été inventé
  /// pour l'alimenter. Limite documentée : le classement « le plus stable »
  /// (taux MAXIMAL, Σ nbFavoriGagnant / Σ nbPronostiques sur 14 jours) est
  /// calculé ; son symétrique « le plus instable » (taux MINIMAL) exigerait
  /// un critère de significativité supplémentaire pour ne pas désigner un
  /// type de pari simplement peu joué. Il reste donc `null`.
  final String? typePariLePlusInstable;

  // ── ★ PC-15 / BL2-A15 : disponibilité des états ───────────────────────────

  /// Faux si le ROI du jour est INDISPONIBLE (aucune source de ROI dans ce
  /// contexte). Ne pas confondre avec « ROI de 0,0 % ». À utiliser avant
  /// d'afficher un ROI : `if (ctx.aRoiJour) …`.
  bool get aRoiJour => roiJour != null;

  /// Faux si le ROI d'hier est INDISPONIBLE. Idem `aRoiJour`.
  bool get aRoiHier => roiHier != null;

  /// Vrai si au moins un signal expert est calculable (discipline ou typePari disponible).
  final bool signalExpertDisponible;

  const IaNarrativeContext({
    required this.pseudoUtilisateur,
    required this.nbCoursesJour,
    required this.nbBonnesCoursesJour,
    required this.nbCoursesHier,
    required this.nbBonnesCoursesHier,
    // ★ PC-15 / BL2-A15 — non requis : `null` = INDISPONIBLE (défaut réel).
    this.roiJour,
    this.roiHier,
    required this.streakPlusSur,
    required this.streakMeilleurPari,
    required this.streakTopEquilibre,
    required this.streakPlusRentable,
    required this.streakConseilJour,
    this.taux7j = 0.0,
    this.taux7jPrecedent = 0.0,
    this.meilleureDiscipline = '',
    this.widgetPremiumLePlusStable = '',
    this.typePariLePlusStable,
    this.typePariLePlusInstable,
    this.signalExpertDisponible = false,
  });

  /// Vrai si un widget premium « le plus stable » est désignable.
  /// ★ PC-15 / BL2-A15 — remplace le test implicite `isNotEmpty`.
  bool get aWidgetStable => widgetPremiumLePlusStable.isNotEmpty;

  // Les champs `roiJour`/`roiHier` étant désormais nullables, aucun getter
  // comparatif existant ne s'y réfère (aucun ne l'utilisait avant PC-15) :
  // la disponibilité se teste par `aRoiJour` / `aRoiHier`.

  // ── Taux calculés ─────────────────────────────────────────────────────────

  double get tauxJour {
    if (nbCoursesJour <= 0) return 0;
    return nbBonnesCoursesJour / nbCoursesJour;
  }

  double get tauxHier {
    if (nbCoursesHier <= 0) return 0;
    return nbBonnesCoursesHier / nbCoursesHier;
  }

  // ── États comparatifs jour J vs hier ─────────────────────────────────────

  /// Vrai si aujourd'hui est significativement meilleur qu'hier (>5% d'écart).
  bool get progressionJour =>
      nbCoursesJour > 0 && nbCoursesHier > 0 && tauxJour > tauxHier + 0.05;

  /// Vrai si aujourd'hui est significativement plus faible qu'hier (>5% d'écart).
  bool get regressionJour =>
      nbCoursesJour > 0 && nbCoursesHier > 0 && tauxJour < tauxHier - 0.05;

  /// Vrai si les deux journées sont comparables sans écart significatif.
  bool get jourStable => nbCoursesJour > 0 && !progressionJour && !regressionJour;

  // ── ★ v10.65 : États comparatifs 7 jours ─────────────────────────────────

  /// Vrai si la tendance hebdomadaire progresse (>3% d'écart).
  bool get progression7j =>
      taux7j > 0 && taux7jPrecedent > 0 && taux7j > taux7jPrecedent + 0.03;

  /// Vrai si la tendance hebdomadaire régresse (>3% d'écart).
  bool get regression7j =>
      taux7j > 0 && taux7jPrecedent > 0 && taux7j < taux7jPrecedent - 0.03;

  /// Vrai si la tendance 7j est disponible (données suffisantes).
  bool get a7jDonnees => taux7j > 0 && taux7jPrecedent > 0;

  // ── Série premium ─────────────────────────────────────────────────────────

  /// Vrai si au moins un widget premium est en série gagnante (≥ 2 jours).
  bool get premiumEnSerie =>
      streakPlusSur >= 2 ||
      streakMeilleurPari >= 2 ||
      streakTopEquilibre >= 2 ||
      streakPlusRentable >= 2 ||
      streakConseilJour >= 2;

  // ── ★ v10.66 : Getters type de pari ──────────────────────────────────────

  /// Vrai si un type de pari stable est disponible.
  bool get aTypePari =>
      typePariLePlusStable != null && typePariLePlusStable!.isNotEmpty;

  // ── Pseudo à afficher ─────────────────────────────────────────────────────

  /// Pseudo à afficher (fallback 'Parieur' si vide).
  String get pseudoAffiche =>
      pseudoUtilisateur.trim().isEmpty ? 'Parieur' : pseudoUtilisateur.trim();

  /// Libellé lisible du widget premium le plus stable.
  String get widgetLibelle {
    switch (widgetPremiumLePlusStable) {
      case 'conseilJour':
        return 'Conseil du Jour';
      case 'meilleurPari':
        return 'Meilleur Pari';
      case 'topEquilibre':
        return 'Top Équilibre';
      case 'plusSur':
        return 'Plus Sûr';
      case 'plusRentable':
        return 'Plus Rentable';
      default:
        return widgetPremiumLePlusStable;
    }
  }
}
