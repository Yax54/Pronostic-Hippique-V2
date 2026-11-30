// ══════════════════════════════════════════════════════════════════════════
// R21 §ELO — CRITÈRES D'ÉLIGIBILITÉ À LA SURVEILLANCE « CHEVAL EN PROGRESSION »
//
// SOURCE UNIQUE DE LA RÈGLE — §2 et §10 de la consigne :
//   Ce fichier est le SEUL endroit où les trois seuils sont écrits. La
//   surveillance, la notification Kotlin et l'indicateur visuel doivent tous
//   passer par lui. Il ne doit pas exister trois mécanismes indépendants
//   susceptibles de produire des résultats contradictoires.
//
// LES TROIS CRITÈRES SONT CEUX DU CODE EXISTANT, RECOPIÉS À L'IDENTIQUE.
//   Mesure de référence — `HippiqueWorker.alerterProgressionEloCheval()` :
//       if (variation > 60 && nbCourses >= 5 && rating > 1600)
//   Comparaisons STRICTES : `>` pour la variation, `>=` pour le nombre de
//   courses, `>` pour le rating. Ce fichier les reproduit à l'identique, y
//   compris cette asymétrie volontaire. Aucun seuil n'est ajusté.
//
// CE QUE CE FICHIER NE FAIT PAS :
//   • aucun calcul ELO, aucune formule, aucun K-factor ;
//   • aucune modification de `variationMois` : elle est LUE telle que
//     `EloScore` la porte, y compris son évolution temporelle calculée par
//     `EloService` ;
//   • aucune prévision, aucune projection, aucune extrapolation ;
//   • aucune influence sur les 19 critères, les poids, les pronostics.
//
// CE FICHIER EST DU DART PUR : aucune dépendance Flutter, aucun stockage,
// aucune horloge implicite. Il est donc testable sans simulation d'Android.
// ══════════════════════════════════════════════════════════════════════════

/// Seuils d'éligibilité — RECOPIÉS du code existant, jamais choisis ici.
///
/// ⚠️ NE PAS MODIFIER : ce sont les conditions de qualification validées
///    (§2 de la consigne). Toute valeur différente constituerait une règle
///    métier nouvelle.
class CriteresProgressionElo {
  const CriteresProgressionElo._();

  /// Progression mensuelle STRICTEMENT supérieure à 60 points.
  static const double progressionMinimale = 60.0;

  /// Nombre de courses SUPÉRIEUR OU ÉGAL à 5.
  static const int coursesMinimales = 5;

  /// ELO STRICTEMENT supérieur à 1600 points.
  static const double eloMinimal = 1600.0;

  /// Évalue l'éligibilité d'un état ELO.
  ///
  /// Reproduit EXACTEMENT la condition mesurée dans
  /// `HippiqueWorker.alerterProgressionEloCheval()`.
  static bool estEligible({
    required double progressionMois,
    required int nbCourses,
    required double rating,
  }) {
    return progressionMois > progressionMinimale &&
        nbCourses >= coursesMinimales &&
        rating > eloMinimal;
  }

  /// Motif lisible du refus, dans l'ordre d'évaluation du code existant.
  /// Rend `null` si le cheval est éligible. Sert au diagnostic et aux tests.
  static String? motifRefus({
    required double progressionMois,
    required int nbCourses,
    required double rating,
  }) {
    if (!(progressionMois > progressionMinimale)) {
      return 'progression $progressionMois <= $progressionMinimale';
    }
    if (!(nbCourses >= coursesMinimales)) {
      return 'nbCourses $nbCourses < $coursesMinimales';
    }
    if (!(rating > eloMinimal)) {
      return 'rating $rating <= $eloMinimal';
    }
    return null;
  }

  /// Les trois valeurs sont-elles exploitables ? Une valeur non finie ou
  /// négative n'est pas une connaissance : elle ne rend pas un cheval
  /// éligible, et elle n'est pas corrigée ici.
  static bool valeursExploitables({
    required double progressionMois,
    required int nbCourses,
    required double rating,
  }) {
    return progressionMois.isFinite &&
        rating.isFinite &&
        progressionMois >= 0 &&
        rating >= 0 &&
        nbCourses >= 0;
  }
}

/// État ELO observé d'un cheval, pour une discipline donnée.
///
/// C'est un INSTANTANÉ des données existantes, pas un calcul. Il ne contient
/// que ce que `EloScore` porte déjà, plus la discipline qui fait partie de la
/// clé ELO (`NOM|DISCIPLINE`).
class EtatEloCheval {
  const EtatEloCheval({
    required this.nom,
    required this.discipline,
    required this.rating,
    required this.progressionMois,
    required this.nbCourses,
    this.idFournisseur = '',
  });

  /// Nom tel que l'application le connaît (non normalisé pour l'affichage).
  final String nom;

  /// Discipline canonique (`TROT_ATTELE`, `PLAT`, …) ou `''` pour la clé
  /// globale historique. Fait partie de l'identité ELO.
  final String discipline;

  final double rating;
  final double progressionMois;
  final int nbCourses;

  /// Identifiant fournisseur s'il est connu. Sert à l'identification fiabilisée
  /// (§6) ; il peut être vide, et il n'est jamais deviné.
  final String idFournisseur;

  /// Ce cheval satisfait-il les critères de surveillance ?
  bool get estEligible => CriteresProgressionElo.valeursExploitables(
        progressionMois: progressionMois,
        nbCourses: nbCourses,
        rating: rating,
      ) &&
      CriteresProgressionElo.estEligible(
        progressionMois: progressionMois,
        nbCourses: nbCourses,
        rating: rating,
      );

  String? get motifNonEligible => CriteresProgressionElo.motifRefus(
        progressionMois: progressionMois,
        nbCourses: nbCourses,
        rating: rating,
      );

  /// Progression arrondie pour l'affichage (« +75 points/mois »).
  String get progressionAffichee => '${progressionMois >= 0 ? '+' : ''}'
      '${progressionMois.round()}';

  /// ELO arrondi pour l'affichage (« 1 685 »).
  String get ratingAffiche {
    final String brut = rating.round().toString();
    // Séparateur de milliers par espace insécable fine, comme le reste de
    // l'interface française. Aucune valeur n'est modifiée, c'est du rendu.
    if (brut.length <= 3) return brut;
    final StringBuffer sb = StringBuffer();
    for (int i = 0; i < brut.length; i++) {
      if (i > 0 && (brut.length - i) % 3 == 0) sb.write('\u202F');
      sb.write(brut[i]);
    }
    return sb.toString();
  }

  /// Deux états sont-ils identiques ? Utilisé pour éviter des écritures
  /// inutiles lors de l'actualisation de la surveillance.
  bool memeEtatQue(EtatEloCheval autre) =>
      rating == autre.rating &&
      progressionMois == autre.progressionMois &&
      nbCourses == autre.nbCourses &&
      discipline == autre.discipline;

  @override
  String toString() => 'EtatEloCheval($nom|$discipline, rating=$rating, '
      'var=$progressionMois, nb=$nbCourses, éligible=$estEligible)';
}

/// Issue d'une réévaluation de surveillance.
///
/// Les six situations du tableau du §4 sont distinguées explicitement : une
/// seule implémentation ne doit pas confondre « maintenu » et « réintégré ».
enum IssueSurveillance {
  /// Le cheval satisfait les critères et n'était pas surveillé.
  ajoute,

  /// Le cheval satisfait les critères et était déjà surveillé — valeurs
  /// différentes : mise à jour.
  actualiseMaintien,

  /// Le cheval satisfait les critères et était déjà surveillé — valeurs
  /// identiques : aucune écriture nécessaire.
  inchange,

  /// Le cheval ne satisfait plus les critères : retrait.
  retire,

  /// Le cheval ne satisfait pas les critères et n'était pas surveillé :
  /// rien à faire.
  absent,
}

/// Résultat d'une réévaluation, avec son motif. Aucune décision n'est muette.
class ResultatReevaluation {
  const ResultatReevaluation({
    required this.issue,
    required this.motif,
    required this.etat,
  });

  final IssueSurveillance issue;
  final String motif;
  final EtatEloCheval etat;

  /// `true` si l'état surveillé doit être écrit sur le disque.
  bool get ecritureNecessaire =>
      issue == IssueSurveillance.ajoute ||
      issue == IssueSurveillance.actualiseMaintien ||
      issue == IssueSurveillance.retire;
}

/// Réévalue la surveillance à partir de l'état ELO COURANT et de la
/// présence effective du cheval dans la liste surveillée.
///
/// C'est une FONCTION PURE : elle ne lit ni n'écrit rien. C'est ce qui garantit
/// le §11 — « la liste de surveillance doit toujours refléter les données ELO,
/// jamais l'inverse ». L'appelant lui fournit l'état ELO réel, tel que
/// `EloService` le porte ; la fonction ne le corrige jamais pour coller à la
/// liste.
///
/// @param etat l'état ELO réel du cheval
/// @param etaitSurveille le cheval figure-t-il actuellement dans la liste ?
/// @param etatSurveillePrcedent l'état mémorisé, s'il était surveillé
ResultatReevaluation reevaluerSurveillance({
  required EtatEloCheval etat,
  required bool etaitSurveille,
  EtatEloCheval? etatSurveillePrecedent,
}) {
  final bool eligible = etat.estEligible;

  if (eligible && !etaitSurveille) {
    return ResultatReevaluation(
      issue: IssueSurveillance.ajoute,
      motif: 'critères satisfaits — entrée en surveillance',
      etat: etat,
    );
  }

  if (eligible && etaitSurveille) {
    // Le cheval satisfait toujours les critères. On distingue le cas où rien
    // n'a changé de celui où une valeur a évolué (progression accrue, ou
    // baisse restant au-dessus des seuils) : ce sont les lignes 2 et 3 du
    // tableau du §4.
    final bool identique =
        etatSurveillePrecedent != null && etat.memeEtatQue(etatSurveillePrecedent);
    return ResultatReevaluation(
      issue: identique
          ? IssueSurveillance.inchange
          : IssueSurveillance.actualiseMaintien,
      motif: identique
          ? 'critères toujours satisfaits — valeurs inchangées'
          : 'critères toujours satisfaits — valeurs mises à jour',
      etat: etat,
    );
  }

  if (!eligible && etaitSurveille) {
    return ResultatReevaluation(
      issue: IssueSurveillance.retire,
      motif: 'critères non satisfaits (${etat.motifNonEligible}) — retrait',
      etat: etat,
    );
  }

  return ResultatReevaluation(
    issue: IssueSurveillance.absent,
    motif: 'critères non satisfaits et cheval non surveillé',
    etat: etat,
  );
}
