// ═══════════════════════════════════════════════════════════════════════════
//  simulation_models.dart — Data classes pour le Laboratoire IA
//
//  LECTURE SEULE — aucun poids modifié, aucun apprentissage, aucune sauvegarde
//  de scores ou de pronostics. Uniquement des structures de données en mémoire.
// ═══════════════════════════════════════════════════════════════════════════

// ── Correspondance clés JSON court → nom poids long ──────────────────────────
// ScoresCriteres.toJson() → 'f','g','r'...
// IaPoidsAdaptatifs       → 'forme','gains','record'...
const Map<String, String> kCleCourtVersLong = {
  'f':  'forme',
  'g':  'gains',
  'r':  'record',
  'c':  'cote',
  'k':  'constance',
  'v':  'victoires',
  'd':  'discipline',
  'ds': 'distSpec',
  'j':  'jockey',
  'rp': 'repos',
  'hp': 'hippo',
  'en': 'entraineur',
  'el': 'elo',
  'tr': 'terrain',
  'dv': 'divergence',
  'pr': 'poidsRel',
  'pg': 'progression',
  'mc': 'mouvCote',
  'pd': 'placeDepart',
};

// Inverse : nom long → clé courte
const Map<String, String> kCleLongVersCourt = {
  'forme':       'f',
  'gains':       'g',
  'record':      'r',
  'cote':        'c',
  'constance':   'k',
  'victoires':   'v',
  'discipline':  'd',
  'distSpec':    'ds',
  'jockey':      'j',
  'repos':       'rp',
  'hippo':       'hp',
  'entraineur':  'en',
  'elo':         'el',
  'terrain':     'tr',
  'divergence':  'dv',
  'poidsRel':    'pr',
  'progression': 'pg',
  'mouvCote':    'mc',
  'placeDepart': 'pd',
};

// Labels affichage court
const Map<String, String> kLabelsSimu = {
  'f':  'A · Forme',
  'g':  'B · Gains',
  'r':  'C · Record',
  'c':  'D · Cote',
  'k':  'E · Constance',
  'v':  'F · Victoires',
  'd':  'G · Discipline',
  'ds': 'H · Distance',
  'j':  'I · Jockey',
  'rp': 'J · Repos',
  'hp': 'K · Hippodrome',
  'en': 'L · Entraîneur',
  'el': 'M · ELO',
  'tr': 'N · Terrain',
  'dv': 'O · Divergence',
  'pr': 'P · Poids',
  'pg': 'Q · Progression',
  'mc': 'R · Mouv.Cote',
  'pd': 'S · Départ',
};

// ── Paramètres d'une simulation ───────────────────────────────────────────────
class SimulationParams {
  /// 'Toutes' | 'Plat' | 'Trot' | 'Obstacle'
  final String discipline;

  /// Multiplicateurs par clé courte de critère (ex: 'ds' → 1.4)
  /// Clés absentes = multiplicateur 1.0 (neutre)
  final Map<String, double> multiplicateurs;

  const SimulationParams({
    this.discipline = 'Toutes',
    this.multiplicateurs = const {},
  });

  /// Multiplicateur effectif pour un critère (défaut 1.0)
  double mult(String cleCourtCritere) =>
      multiplicateurs[cleCourtCritere] ?? 1.0;

  /// Retourne une copie avec un multiplicateur modifié
  SimulationParams copyWith({
    String? discipline,
    Map<String, double>? multiplicateurs,
  }) => SimulationParams(
    discipline:      discipline      ?? this.discipline,
    multiplicateurs: multiplicateurs ?? this.multiplicateurs,
  );

  /// Réinitialise tous les multiplicateurs à 1.0
  SimulationParams reset() => SimulationParams(discipline: discipline);

  /// Sérialisation pour SharedPreferences (candidat)
  Map<String, dynamic> toJson() => {
    'discipline':      discipline,
    'multiplicateurs': multiplicateurs,
  };

  factory SimulationParams.fromJson(Map<String, dynamic> j) => SimulationParams(
    discipline: j['discipline'] as String? ?? 'Toutes',
    multiplicateurs: (j['multiplicateurs'] as Map<String, dynamic>? ?? {})
        .map((k, v) => MapEntry(k, (v as num).toDouble())),
  );
}

// ── Bloc stats pour une période ───────────────────────────────────────────────
class SimBloc {
  final int    nbCourses;
  final int    nbCoursesRoi;    // courses avec dividende/cote utilisable
  final double top1;            // % favori IA gagne
  final double top3;            // % au moins 1 des top3 IA dans top3 réel
  final double top5;            // % au moins 1 des top5 IA dans top5 réel
  final double roi;             // (retour - mise) / mise * 100
  final double gainNet;         // en €, mise = 1€ par course
  final int    outsiders;       // chevaux cote > 10 dans Top3 simulé ET Top3 réel

  const SimBloc({
    this.nbCourses    = 0,
    this.nbCoursesRoi = 0,
    this.top1         = 0,
    this.top3         = 0,
    this.top5         = 0,
    this.roi          = 0,
    this.gainNet      = 0,
    this.outsiders    = 0,
  });

  /// Fiabilité de l'échantillon
  String get fiabiliteLabel {
    if (nbCourses < 30)  return '⚠️ Très faible (<30)';
    if (nbCourses < 50)  return '🟡 Indicatif (30–50)';
    if (nbCourses < 150) return '🟠 Intéressant (50–150)';
    return '🟢 Exploitable (>150)';
  }

  bool get fiable => nbCourses >= 50;
}

// ── Résultat complet d'une simulation ────────────────────────────────────────
class SimulationResultat {
  final SimulationParams params;

  // IA actuelle (classement réel enregistré)
  final SimBloc avant;         // historique complet
  final SimBloc avant30j;      // 30 derniers jours
  final SimBloc avant7j;       // 7 derniers jours

  // IA simulée (classement recalculé avec multiplicateurs)
  final SimBloc apres;
  final SimBloc apres30j;
  final SimBloc apres7j;

  final DateTime calculeLe;

  /// ★ §7 — MARQUAGE RÉTROSPECTIF (17/12/2026).
  ///
  /// ── CE QUE CETTE SIMULATION EST, EN TOUTE HONNÊTETÉ ──────────────────────
  ///
  /// Le Laboratoire rejoue des courses **DÉJÀ COURUES** en les notant avec les
  /// **POIDS D'AUJOURD'HUI** (`IaMemoryService.instance.poids`, lus en lecture
  /// seule). Les poids actuels ont été appris — entre autres — SUR ces mêmes
  /// courses. Il en résulte une mesure **RÉTROSPECTIVE**, pas une validation
  /// prospective : le classement « simulé » bénéficie d'une information que
  /// l'IA ne possédait pas au moment de la course.
  ///
  /// Ce n'est PAS un défaut à corriger : c'est la nature même d'un laboratoire
  /// d'optimisation, et la consigne exige de la PRÉSERVER. Ce qui serait
  /// fautif, ce serait de la présenter comme une prévision. Ce champ existe
  /// pour que l'écran puisse le dire.
  ///
  /// ⚠️ Sur ce point précis, « avant » et « après » NE SONT PAS comparables à
  ///    une performance réelle : les deux colonnes sont rétrospectives. La
  ///    neutralité de « avant » (multiplicateurs à 1,00, PC-11/É10) rend
  ///    seulement l'ÉCART attribuable au curseur — elle ne rend pas la mesure
  ///    prospective.
  static const bool estRetrospective = true;

  /// Date de la course la plus ANCIENNE de la cohorte simulée, et la plus
  /// récente. `null` si la cohorte est vide. Permet à l'écran d'annoncer la
  /// profondeur réelle du rejeu (« courses du … au … »).
  final DateTime? cohorteDu;
  final DateTime? cohorteAu;

  /// Nombre de courses de la cohorte complète (avant les filtres de période).
  final int nbCoursesCohorte;

  const SimulationResultat({
    required this.params,
    required this.avant,
    required this.avant30j,
    required this.avant7j,
    required this.apres,
    required this.apres30j,
    required this.apres7j,
    required this.calculeLe,
    this.cohorteDu,
    this.cohorteAu,
    this.nbCoursesCohorte = 0,
  });

  /// ★ §7 — Phrase d'avertissement, prête à afficher.
  ///
  /// Rend `null` si la cohorte est vide (il n'y a alors rien à avertir).
  String? get avertissementRetrospectif {
    if (nbCoursesCohorte == 0) return null;
    final String periode = (cohorteDu != null && cohorteAu != null)
        ? ' du ${_jjmmaaaa(cohorteDu!)} au ${_jjmmaaaa(cohorteAu!)}'
        : '';
    return 'Simulation RÉTROSPECTIVE : $nbCoursesCohorte course(s)$periode '
        'rejouée(s) avec les POIDS ACTUELS. Ces poids ont appris sur ces '
        'mêmes courses — ce n\'est pas une validation prospective.';
  }

  static String _jjmmaaaa(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}'
      '/${d.year}';

  /// Verdict automatique basé sur historique complet
  String get verdict {
    final dTop3 = apres.top3 - avant.top3;
    final dRoi  = apres.roi  - avant.roi;

    if (!apres.fiable) return '⚠️ Échantillon insuffisant pour verdict';
    if (dTop3 > 3.0 && dRoi > 0) return '🟢 Piste prometteuse';
    if (dRoi  > 2.0 && dTop3 >= -1.0) return '🟡 Plus rentable, stabilité ok';
    if (dTop3 > 3.0 && dRoi < -1.0) return '🟠 Plus sûr mais moins rentable';
    if (dTop3 < -3.0 && dRoi < 0)   return '🔴 Défavorable';
    return '⬜ Neutre — pas d\'amélioration significative';
  }

  /// Sérialisation complète pour SharedPreferences (candidat journal)
  Map<String, dynamic> toJson() => {
    'params':     params.toJson(),
    'calculeLe':  calculeLe.toIso8601String(),
    'verdict':    verdict,
    'avant':  _blocToJson(avant),
    'apres':  _blocToJson(apres),
    'avant30j': _blocToJson(avant30j),
    'apres30j': _blocToJson(apres30j),
    'avant7j':  _blocToJson(avant7j),
    'apres7j':  _blocToJson(apres7j),
  };

  static Map<String, dynamic> _blocToJson(SimBloc b) => {
    'nbCourses':    b.nbCourses,
    'nbCoursesRoi': b.nbCoursesRoi,
    'top1':    b.top1,
    'top3':    b.top3,
    'top5':    b.top5,
    'roi':     b.roi,
    'gainNet': b.gainNet,
    'outsiders': b.outsiders,
  };
}

// ── Candidat sauvegardé ───────────────────────────────────────────────────────
class SimulationCandidat {
  final String id;          // UUID simple (timestamp)
  final String nom;         // nom libre
  final DateTime date;
  final SimulationResultat resultat;

  const SimulationCandidat({
    required this.id,
    required this.nom,
    required this.date,
    required this.resultat,
  });

  Map<String, dynamic> toJson() => {
    'id':  id,
    'nom': nom,
    'date': date.toIso8601String(),
    'resultat': resultat.toJson(),
  };
}

// ══════════════════════════════════════════════════════════════════════════
//  ★ PC-15 / BL2-A08 — UNE SEULE APPRÉCIATION DE CONFIANCE POUR LE LABORATOIRE
//
//  AVANT : deux calculs coexistaient et DIVERGEAIENT —
//    • `SimulationAssistantPanel._scoreConfiance` (assistant) appliquait un
//      malus d'incohérence 7 j / 30 j de −15 ;
//    • `SimulationScreen._enregistrerPiste` recalculait le même indicateur
//      SANS ce malus.
//  Un même résultat pouvait donc afficher deux scores différents selon
//  l'endroit, avec un écart atteignant 15 points.
//
//  Désormais : un seul calcul, ici, appelé par les deux consommateurs.
//
//  ⚠️ CE QUE CET INDICATEUR EST — ET N'EST PAS
//  ───────────────────────────────────────────
//  C'est une APPRÉCIATION HEURISTIQUE de la solidité d'une simulation :
//  elle combine la taille de l'effectif, l'amélioration observée et des
//  garde-fous de sur-apprentissage. Ce N'EST PAS une probabilité, ce n'est
//  PAS un intervalle de confiance, ce n'est PAS une mesure calibrée : aucun
//  de ces nombres n'a été obtenu par un modèle statistique validé.
//  Les véritables outils statistiques du Laboratoire sont ceux de PC-11
//  (maximum de vraisemblance pénalisé, poids normalisés) — ils sont intacts.
//
//  Aucun poids, aucun seuil, aucun coefficient d'apprentissage de production
//  n'est concerné : le Laboratoire n'écrit rien.
// ══════════════════════════════════════════════════════════════════════════

/// Appréciation HEURISTIQUE (0–100) de la solidité d'une simulation.
///
/// Fonction PURE : ne lit aucune donnée, ne modifie rien, ne dépend que de
/// ses arguments — donc reproductible et vérifiable.
int scoreConfianceSimulation(
  SimulationResultat resultat, {
  required Map<String, double> mults,
}) {
  final int n = resultat.avant.nbCourses;

  // Base : fiabilité selon le nombre de courses observées.
  int score;
  if (n < 30) {
    score = 10;
  } else if (n < 50) {
    score = 35;
  } else if (n < 150) {
    score = 65;
  } else {
    score = 85;
  }

  // Effet mesuré du réglage.
  if (resultat.apres.top3 - resultat.avant.top3 > 0) score += 10;
  if (resultat.apres.roi - resultat.avant.roi > 0) score += 10;

  // Garde-fou : incohérence entre la fenêtre 7 j et la fenêtre 30 j.
  if (resultat.avant30j.nbCourses >= 10 && resultat.avant7j.nbCourses >= 5) {
    final double dRoi7 =
        resultat.apres7j.roi - resultat.avant7j.roi;
    final double dRoi30 =
        resultat.apres30j.roi - resultat.avant30j.roi;
    if ((dRoi7 > 5 && dRoi30 < -2) || (dRoi7 < -5 && dRoi30 > 2)) {
      score -= 15;
    }
  }

  // Garde-fou : nombre de curseurs déplacés.
  final int nbModifies =
      mults.values.where((v) => (v - 1.0).abs() > 0.01).length;
  if (nbModifies > 3) score -= 15;
  if (mults.values.any((v) => v > 1.70)) score -= 20;

  return score.clamp(0, 100);
}
