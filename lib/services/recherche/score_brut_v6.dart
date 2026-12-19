// ═══════════════════════════════════════════════════════════════════════════
//  §2 — SCORE BRUT V6 : LE SCORE DU CHEMIN DÉCISIONNEL
//
//  ── CE QUE CE FICHIER CORRIGE, ET POURQUOI ────────────────────────────────
//
//  La décision est ARBITRÉE et ne se réouvre pas :
//
//      « nous conservons la solution de Fable 5.2, avec le β initial de
//        0,0871 appliqué au score brut V6. »
//
//      Score brut V6 ............ retenu pour la calibration initiale
//      Pondérations ............. poids V6 après projection
//      β initial ................ 0,0871
//      β = 0,025733 (affiché) ... NON retenu sur ce chemin décisionnel
//
//  Or l'échelle que ce dépôt appelait « brut » n'était PAS celle-là.
//
//    · `kBetaScoreBrut20261216` = 0,061981 s'applique à
//      `C = Σ poidsᵢ · critèreᵢ` avec les poids EFFECTIFS du moteur, dont la
//      somme vaut 1,26 (mesuré : somme des 19 coefficients = 1,2600000000).
//      La mesure de dispersion intra-course qui l'accompagne (8,9841) est
//      celle de CETTE grandeur.
//
//    · La configuration V6 réellement étudiée par Fable — le script
//      `outils/s82_platt_enumeration_exacte_20261216/g45_platt_enumeration_exacte.py`
//      — emploie les poids V6 PROJETÉS `w = θ⁺ / Σθ⁺`, dont la somme vaut 1,00
//      par construction. [MESURÉ] dans `g45.log` :
//          θ(A) : Σθ = 1.004933 ; Σw = 1.000000 ; part enrichie = 39.38 %
//      Son score est donc `s = Σ wᵢ · noteᵢ` sur l'ÉCHELLE DES NOTES.
//
//    · Une même somme `s` sur deux échelles différentes ne peut pas partager
//      le même β : β est l'inverse de l'échelle du score. Appliquer 0,0871 à
//      la grandeur 1,26 reviendrait à multiplier la température par 1,26 sans
//      le dire ; appliquer 0,061981 à la grandeur 1,00, à la diviser par 1,26.
//      Aucune équivalence n'a été démontrée pour l'un ou l'autre croisement.
//
//  ── CE QUE CE MODULE EST, ET CE QU'IL N'EST PAS ───────────────────────────
//
//  C'est un POINT D'ACCÈS, pas un moteur. Il ne calcule AUCUNE note, AUCUN
//  poids, AUCUN θ : tout vient du moteur existant.
//
//    · les 19 notes ......... `IaPronosticEngine.extraireScoresCriteres`
//                             (seul producteur des `ScoresCriteres`) ;
//    · θ V6 courant ......... `IaMemoryService.instance.thetaV6`, persisté,
//                             ou l'a priori `kThetaInitialV6` ;
//    · poids projetés ....... `poidsPositifsNormalises` puis
//                             `IaPoidsAdaptatifs.projeter` — la MÊME chaîne
//                             que celle qui écrit les poids de production,
//                             donc jamais une seconde formule.
//
//  ── TEMPORALITÉ (§6 de la consigne) ───────────────────────────────────────
//
//  Le θ employé est celui disponible À L'INSTANT DE L'APPEL. Aucune fonction
//  de ce fichier ne remonte le temps : il n'y a ni date, ni historique, ni
//  recalcul rétroactif. Une course passée, réanalysée aujourd'hui, reçoit le θ
//  d'aujourd'hui — et c'est écrit dans la valeur rendue (`origineTheta`), pour
//  qu'aucun consommateur ne puisse le présenter comme rétrospectif.
//
//  ── CE QUI EST PRÉSERVÉ, INTÉGRALEMENT ────────────────────────────────────
//
//  · formule S (β = 1, λ = 0) — non touchée, non appelée ici ;
//  · score affiché `scoreIA` et sa β 0,025733 — conservés partout où ils
//    étaient déjà employés (Laboratoire déjà livré, §8.4) ; ce module ne les
//    remplace pas, il fournit l'autre échelle à qui la demande ;
//  · les trois modes et les quatre références — le θ et les notes ne changent
//    pas selon la référence ; seule la fenêtre de données change, et elle est
//    portée par `EtatPronostic` que ce fichier ne modifie pas ;
//  · les 19 critères, leurs poids, leurs seuils, les 18 coefficients
//    externes désactivés — aucun d'eux n'est lu en écriture ici.
// ═══════════════════════════════════════════════════════════════════════════

import '../../models/zt_models.dart';
import '../ia_memory_models.dart';
import '../ia_memory_service.dart';
import '../ia_pronostic_engine.dart';
import 'calibration_probabilites.dart' show kS82BetaFige;
import 'v6_estimateur.dart' show poidsPositifsNormalises;

/// D'où vient le θ employé pour construire les poids projetés.
///
/// ⚠️ Ce n'est pas une décoration : sans elle, un consommateur ne peut pas
///    distinguer une probabilité calculée avec un θ appris d'une probabilité
///    calculée avec l'a priori d'initialisation. Les deux sont légitimes, mais
///    elles n'ont pas la même valeur de preuve.
enum OrigineThetaV6 {
  /// θ appris et persisté (`ia_v6_theta_v1`), relu au démarrage.
  appris,

  /// Aucun θ appris : a priori `kThetaInitialV6` (dérivé de `03_v6_theta.json`).
  aPriori,
}

/// Les scores bruts V6 d'une course, avec leur provenance complète.
///
/// `scores` porte `sᵢ = Σₖ wₖ · noteᵢₖ`, `w` étant les poids V6 PROJETÉS
/// (somme exactement 1). C'est la grandeur à laquelle [kS82BetaFige]
/// s'applique, et à elle seule.
class ScoresBrutsV6 {
  const ScoresBrutsV6({
    required this.scores,
    required this.poidsProjetes,
    required this.origineTheta,
    required this.sommePoids,
  });

  /// Score brut V6 par numéro de partant, hors partants déclarés hors course.
  final Map<String, double> scores;

  /// Les 19 poids projetés effectivement employés, indexés par critère.
  final Map<String, double> poidsProjetes;

  final OrigineThetaV6 origineTheta;

  /// Somme des poids projetés — MESURÉE, jamais supposée valoir 1.
  ///
  /// Elle vaut 1 par construction ; elle est publiée pour que le contrôle
  /// `|Σw − 1| ≤ 1e-9` soit une assertion vérifiable et non une croyance.
  final double sommePoids;

  bool get estDisponible => scores.isNotEmpty;

  /// Vrai si la somme des poids est bien celle de la configuration V6.
  bool get echelleCoherente => (sommePoids - 1.0).abs() <= 1e-9;
}

/// Construit les scores bruts V6 d'une course.
///
/// Rend `ScoresBrutsV6` vide si la course n'a aucun partant : jamais une table
/// vide présentée comme un résultat, jamais une valeur inventée pour combler.
///
/// [theta] permet d'injecter un θ explicite pour les tests et pour un rejeu
/// documenté. En production il reste `null`, et le θ courant du service est
/// employé — celui disponible à l'instant de l'appel.
ScoresBrutsV6 scoresBrutsV6(
  ZtCourse course, {
  List<double>? theta,
}) {
  final List<ZtPartant> champ = course.partants
      .where((ZtPartant p) => !p.estHorsCourse)
      .toList();
  if (champ.isEmpty) {
    return const ScoresBrutsV6(
      scores: <String, double>{},
      poidsProjetes: <String, double>{},
      origineTheta: OrigineThetaV6.aPriori,
      sommePoids: 0.0,
    );
  }

  // ── 1. θ : courant, ou explicite ──────────────────────────────────────────
  final List<double>? thetaCourant =
      theta ?? IaMemoryService.instance.thetaV6;
  final bool appris = thetaCourant != null &&
      thetaCourant.length == IaMemoryService.criteresV6.length;

  final List<String> criteres = IaMemoryService.criteresV6;
  final List<double> thetaEmploye = appris
      ? thetaCourant
      : <double>[
          for (final String c in criteres)
            IaMemoryService.kThetaInitialV6[c] ?? 0.0,
        ];

  // ── 2. Poids projetés — la chaîne EXACTE de la production ─────────────────
  //    `poidsPositifsNormalises` puis `IaPoidsAdaptatifs.projeter` : ce sont
  //    les deux mêmes appels que la branche V6 de `IaMemoryService`, donc il
  //    n'existe pas ici de seconde implémentation à faire diverger.
  final Map<String, double> projetes = poidsV6Projetes(thetaEmploye);
  final double somme =
      projetes.values.fold<double>(0.0, (double a, double b) => a + b);

  // ── 3. Notes : le moteur les produit, ce module les lit seulement ────────
  final Map<String, ScoresCriteres> notes =
      IaPronosticEngine.extraireScoresCriteres(course);

  final Map<String, double> scores = <String, double>{};
  for (final ZtPartant p in champ) {
    final ScoresCriteres? sc = notes[p.numero];
    if (sc == null) continue;
    double s = 0.0;
    for (final String c in criteres) {
      s += sc.valeurPourCritere(c) * (projetes[c] ?? 0.0);
    }
    if (s.isFinite) scores[p.numero] = s;
  }

  return ScoresBrutsV6(
    scores: scores,
    poidsProjetes: projetes,
    origineTheta: appris ? OrigineThetaV6.appris : OrigineThetaV6.aPriori,
    sommePoids: somme,
  );
}

/// ★★ LA CHAÎNE CANONIQUE DES 19 POIDS V6 PROJETÉS, EN UN SEUL ENDROIT.
///
/// `poidsPositifsNormalises` puis `IaPoidsAdaptatifs.projeter` : ce sont les
/// deux mêmes appels que la branche V6 de `IaMemoryService`. Ce helper existe
/// pour qu'un second consommateur (la constitution du corpus de recalibration)
/// puisse obtenir les poids SANS recopier la chaîne — une copie divergerait un
/// jour, et deux jeux de poids « V6 » circuleraient.
///
/// [theta] absent ⇒ le θ courant du service, ou l'a priori d'initialisation.
Map<String, double> poidsV6Projetes(List<double>? theta) {
  final List<String> criteres = IaMemoryService.criteresV6;
  final List<double>? thetaCourant = theta ?? IaMemoryService.instance.thetaV6;
  final bool appris = thetaCourant != null &&
      thetaCourant.length == IaMemoryService.criteresV6.length;
  final List<double> thetaEmploye = appris
      ? thetaCourant
      : <double>[
          for (final String c in criteres)
            IaMemoryService.kThetaInitialV6[c] ?? 0.0,
        ];
  final List<double> positifs = poidsPositifsNormalises(thetaEmploye);
  final Map<String, double> brut = <String, double>{
    for (int i = 0; i < criteres.length; i++) criteres[i]: positifs[i],
  };
  return IaPoidsAdaptatifs.projeter(brut);
}

/// ★★ ARBITRAGE DU 18/12/2026 (option A) — LE SCORE BRUT V6 DE NOTES DÉJÀ
///     CONSERVÉES : `sᵢ = Σⱼ wⱼ · noteᵢⱼ`, `w` = poids V6 projetés (Σw = 1).
///
/// ── POURQUOI CETTE FONCTION EXISTE ────────────────────────────────────────
/// `scoresBrutsV6` exige un `ZtCourse` : elle RECALCULE les 19 notes avec le
/// moteur de production, sur les données d'AUJOURD'HUI. Pour une course
/// historique, ce serait une reconstruction rétrospective — les notes
/// conserveraient l'état du moteur d'aujourd'hui, pas celui de T₀.
///
/// Ici les notes sont celles CONSERVÉES dans l'instantané T₀
/// (`contenu['bruts'][i]['criteres']`, sérialisées par `ScoreBrutT0.toJson`).
/// La seule chose appliquée est la pondération validée : `w · note`. Aucune
/// note n'est recalculée, aucune n'est inventée, aucune formule de score
/// concurrente n'est écrite — c'est la traduction exacte de
/// `scoresBrutsV6` (même boucle, mêmes poids) appliquée à des notes FIGÉES.
///
/// ⚠️ Une note non finie est OMISE (donc le partant est omis) : on ne la
///    remplace jamais par une valeur de repli, ce qui fabriquerait un score.
///
/// ⚠️ C'est bien `w · note` (Σw = 1) et NON `poidsEffectifs · note`
///    (Σ = 1,26) : l'échelle à laquelle β = 0,0871 s'applique.
Map<String, double> scoresBrutsV6DepuisNotes({
  required Map<String, ScoresCriteres> notes,
  required Map<String, double> poidsProjetes,
}) {
  final List<String> criteres = IaMemoryService.criteresV6;
  final Map<String, double> scores = <String, double>{};
  for (final MapEntry<String, ScoresCriteres> e in notes.entries) {
    final String numero = e.key;
    if (numero.isEmpty) continue;
    final ScoresCriteres sc = e.value;
    double s = 0.0;
    bool noteInvalide = false;
    for (final String c in criteres) {
      final double note = sc.valeurPourCritere(c);
      if (!note.isFinite) {
        noteInvalide = true;
        break;
      }
      s += note * (poidsProjetes[c] ?? 0.0);
    }
    if (noteInvalide || !s.isFinite) continue;
    scores[numero] = s;
  }
  return scores;
}
