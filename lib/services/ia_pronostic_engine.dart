// ═══════════════════════════════════════════════════════════════════
//  MOTEUR IA DE PRONOSTICS — Pronostic Hippique v8.0 (Lot 1)
//
//  NOUVEAUTÉS v8.0 :
//   ★ Critère M — ELO dynamique par cheval (5%)
//      Intégré via EloService, le score ELO remplace partiellement
//      le score forme pour les chevaux avec historique riche
//   ★ Critère L — Score entraîneur (4%)
//      Taux de victoire/place de l'entraîneur sur 30 jours
//   ★ scoreFormeLong() — Analyse 12 courses (au lieu de 8)
//      + bonus tendance ↑↓→ intégré dans le calcul
//   ★ Seuils de confiance adaptatifs par hippodrome
//      Via IaMemoryService.seuilsConfiancePourHippodrome()
//   ★ Compression des données : ScoresCriteres v8 inclut elo + entraineur
//   ★ Toutes les signatures publiques conservées (compatibilité V2)
// ═══════════════════════════════════════════════════════════════════

import 'dart:math' as math;
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../models/zt_models.dart';
import '../data/connaissances/_core/diagnostic_alimentation.dart';
import 'ia_memory_service.dart';
import 'ia_memory_models.dart';
import 'elo_service.dart';
import 'cote_tracker_service.dart'; // ★ v9.92
// ★ CHANTIER 56 / LOT 2 / É2 — modèle pur de l'instantané T₀. Import sans
//   cycle : `instantane_t0.dart` n'importe NI ce moteur, NI `ia_memory_service`.
import 'instantane_t0.dart';
// ★ ARB-A11 (14/12/2026) — Diagnostic de probabilités, LECTURE SEULE.
//   Aucun chemin de décision ne le lit : cascade, seuils, mise et apprentissage
//   sont intacts. Consommé par le Laboratoire (PC-11) et les écrans experts.
import 'diagnostic_probabilites_ia.dart';
import 'adaptateur_identite_t0.dart';
import 'admissibilite_temporelle_r.dart';
import 'disponibilite_mouvement_r.dart'; // ★ A14 — origine de la valeur R
import 'decision_persistee_course.dart' show deciderOuLire;
import 'recommandation_pari_service.dart' show RecommandationPari;
// ★ AUDIT 24/12 — BLOC 1, famille « catégorie silencieusement exclue ».
//   Prédicat canonique d'appartenance au galop (Plat ∪ Haies ∪ Steeple ∪ Cross).
//   Remplace deux copies divergentes de la même liste dans ce fichier.
import '../utils/discipline_utils.dart' show estDisciplineGalop;

// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — CONTRÔLE À PARAMÈTRES FIGÉS
//
//  Ces déclarations sont AJOUTÉES. Aucune ligne existante n'est modifiée par
//  leur introduction : `analyserCourse`, `analyserCourseAvecCriteres`,
//  `extraireScoresCriteres`, `_normaliserScores` et
//  `_calculerScoreBrutEtCriteres` conservent leur signature et leur formule.
// ═══════════════════════════════════════════════════════════════════════════

/// Mode d'exécution du contrôle É5.
///
/// ⚠️ LA TRIPLE DISTINCTION (L2-5.4) EST PORTÉE PAR CE TYPE, PAS PAR UN
///    COMMENTAIRE.
///      • [rejeu]        — les entrées sont celles de T₀ ; le résultat doit
///                         reproduire l'instantané. Le garde-fou L2-5.3 est
///                         ACTIF et son franchissement LÈVE.
///      • [actualisation] — les entrées sont les données factuelles
///                         admissibles à l'instant t ; les paramètres restent
///                         ceux de T₀ ; la normalisation est RECALCULÉE sur le
///                         véritable champ de partants. Le garde-fou de rejeu
///                         n'a pas de sens ici (les bruts ont légitimement le
///                         droit de changer) ; c'est la garde d'idempotence
///                         qui s'applique à la place.
enum ModeControleT0 {
  /// Rejeu exact de T₀. Les paramètres viennent de l'instantané.
  rejeu,

  /// Actualisation à l'instant t : paramètres figés, normalisation recalculée.
  actualisation,
}

/// Tolérance numérique du rejeu de T₀ (exigence : **1e-9**).
const double kToleranceRejeuT0 = 1e-9;

/// Facteur λ de la formule `S_i(t) = B_i + [C_i(t) − C_i(t₀)] + λ·E_i(t)`.
///
/// `λ = 0` est PROVISOIRE et non négociable dans le périmètre É5 : les
/// 18 coefficients externes de `E_i(t)` ne sont ni démontrés ni activés.
/// Aucune recherche mathématique du chantier 56 n'est rouverte ici.
const double kLambdaT0 = 0.0;

/// Terme `E_i(t)` — **NON CALCULÉ**.
///
/// ⚠️ Cette constante n'est pas un calcul : elle DÉCLARE l'absence de calcul.
///    `E_i(t)` n'est implémenté nulle part, et le restera tant que les
///    18 coefficients externes ne seront pas démontrés. Sa valeur est donc
///    nulle, et `λ · E_i(t) = 0` **indépendamment de toute implémentation
///    ultérieure** : le produit est nul parce que λ l'est, pas parce que E
///    vaudrait zéro par convention.
const double kEnergieT0NonCalculee = 0.0;

/// Motif : le champ de la course est vide, il n'y a rien à contrôler.
const String kMotifControleChampVide = 'champ_vide';

/// Motif : le champ analysé ne compte aucun partant commun avec l'instantané.
const String kMotifControleAucuneCorrespondance = 'aucune_correspondance';

/// Motif : normalisation impossible, la raison vient de l'instantané.
const String kMotifControleNormalisationNonEffectuee =
    'normalisation_non_effectuee';

/// ★ FS-04 — motifs pour lesquels le calcul de contrôle n'a PAS pu utiliser
/// l'ELO de T₀ et a donc lu l'ELO courant.
/// · instantané antérieur à la conservation de l'ELO (rien n'est reconstitué) ;
const String kMotifEloT0NonConserve = 'elo_t0_non_conserve';

/// · ELO conservé incohérent avec le critère ELO figé dans l'empreinte ;
const String kMotifEloT0Incoherent = 'elo_t0_incoherent';

/// · ELO conservé pour une partie seulement du champ contrôlé.
const String kMotifEloT0Partiel = 'elo_t0_partiel';

/// · métadonnées de T₀ présentes mais non scellées, ou scellement invalide :
///   elles ne sont tenues pour authentiques pour AUCUN partant.
const String kMotifMetaT0NonScellees = 'meta_t0_non_scellees';

/// ★ FS-04 (suite) — mêmes motifs, pour les statistiques entraîneur de T₀.
const String kMotifEntraineurT0NonConserve = 'entraineur_t0_non_conserve';
const String kMotifEntraineurT0Incoherent = 'entraineur_t0_incoherent';
const String kMotifEntraineurT0Partiel = 'entraineur_t0_partiel';

/// **Garde-fou L2-5.3 FRANCHI.**
///
/// ⚠️ Cette exception n'est pas décorative : elle interrompt le calcul. Un
///    rejeu qui ne reproduit pas l'instantané est un défaut, pas un écart
///    tolérable — il signifie que les paramètres figés ne suffisent plus à
///    reproduire la référence, donc que la référence n'est plus une référence.
class GardeFouT0Declenche implements Exception {
  /// Motif lisible : ce qui a été comparé et de combien l'écart dépasse.
  final String motif;

  /// Écart maximal mesuré sur les scores bruts.
  final double ecartBruts;

  /// Écart maximal mesuré sur les 19 critères.
  final double ecartCriteres;

  /// Numéro du partant portant l'écart maximal (les deux peuvent différer).
  final String? numeroEcartBruts;
  final String? numeroEcartCriteres;

  const GardeFouT0Declenche({
    required this.motif,
    required this.ecartBruts,
    required this.ecartCriteres,
    this.numeroEcartBruts,
    this.numeroEcartCriteres,
  });

  @override
  String toString() => 'GardeFouT0Declenche($motif ; '
      'ecartBruts=$ecartBruts${numeroEcartBruts == null ? '' : ' sur $numeroEcartBruts'} ; '
      'ecartCriteres=$ecartCriteres'
      '${numeroEcartCriteres == null ? '' : ' sur $numeroEcartCriteres'} ; '
      'tolerance=$kToleranceRejeuT0)';
}

/// Résultat du contrôle pour UN partant.
///
/// ⚠️ Les cinq grandeurs sont conservées SÉPARÉMENT, jamais fusionnées : c'est
///    ce qui permet de vérifier la formule terme à terme au lieu de constater
///    un total.
class ScoreControleT0 {
  /// Numéro du partant.
  final String numero;

  /// `B_i = C_i(t₀)` — score BRUT figé, lu dans l'instantané. Jamais recalculé.
  final double brutT0;

  /// `C_i(t)` — score BRUT recalculé à l'instant t avec les paramètres figés.
  final double brutT;

  /// `C_i(t) − C_i(t₀)` — contribution du différentiel factuel.
  final double differentiel;

  /// `λ·E_i(t)` — vaut `0.0` par construction (`λ = 0`, `E` non calculé).
  final double termeLambda;

  /// `S_i(t) = B_i + [C_i(t) − C_i(t₀)] + λ·E_i(t)`.
  final double scoreS;

  /// Score normalisé effectivement calculé à partir de `S_i(t)`.
  final double scoreNormalise;

  /// Rang issu du classement par `scoreNormalise` décroissant.
  final int rang;

  const ScoreControleT0({
    required this.numero,
    required this.brutT0,
    required this.brutT,
    required this.differentiel,
    required this.termeLambda,
    required this.scoreS,
    required this.scoreNormalise,
    required this.rang,
  });

  @override
  String toString() => 'ScoreControleT0($numero, B=$brutT0, C=$brutT, '
      'd=$differentiel, lambdaE=$termeLambda, S=$scoreS, '
      'norm=$scoreNormalise, rang=$rang)';
}

/// Résultat complet d'un contrôle.
class ResultatControleT0 {
  final ModeControleT0 mode;

  /// Scores par partant, triés par numéro croissant (ordre canonique).
  final List<ScoreControleT0> scores;

  /// Paramètres RÉELLEMENT utilisés. C'est l'instance de l'instantané, et non
  /// une copie recalculée : la preuve « paramètres figés » se lit ici.
  final ParametresFigesT0 parametres;

  /// Nombre de partants effectivement contrôlés.
  final int nombrePartants;

  /// Écart maximal sur les scores bruts, mesuré en mode [ModeControleT0.rejeu].
  /// Vaut `0.0` en mode actualisation, où la comparaison n'a pas de sens.
  final double ecartRejeuBruts;

  /// Écart maximal sur les 19 critères, mesuré en mode rejeu.
  final double ecartRejeuCriteres;

  /// Motif d'un contrôle vide ou non normalisé. `null` en nominal.
  final String? motif;

  /// Paramètres de normalisation effectivement appliqués au contrôle.
  /// En mode rejeu, ce sont ceux de l'instantané ; en mode actualisation, ils
  /// ont été recalculés sur le véritable champ et sont exposés ici pour être
  /// vérifiables.
  final ParametresFigesT0 parametresNormalisation;

  /// Confiance globale recalculée par le CŒUR UNIQUE `_calculerConfiance`,
  /// avec la calibration **figée** de l'instantané.
  ///
  /// ⚠️ `null` quand le contrôle n'a produit aucun score : on ne rend pas une
  ///    confiance pour un champ qui n'existe pas.
  final double? confiance;

  /// Libellé du rang 1, produit par le CŒUR UNIQUE `_determinerLabel`.
  ///
  /// ⚠️ Ce libellé dépend de DEUX choses : les seuils CODÉS EN DUR de
  ///    `_determinerLabel` (75 / 52), et le score normalisé du contrôle — donc
  ///    des paramètres figés. Il ne dépend d'AUCUN seuil appris
  ///    (`ia_seuils_v1`), et c'est ce que L2-5.12 doit démontrer : une
  ///    modification de `ia_seuils_v1` entre t₀ et t ne peut pas changer ce
  ///    libellé, et le test doit le MESURER plutôt que l'affirmer.
  final String? libelleRang1;

  /// ARB-51 — Admissibilité temporelle du critère R, PAR PARTANT.
  ///
  /// ⚠️ `null` en mode rejeu : le rejeu n'interroge aucune donnée de
  ///    mouvement postérieure à t₀, il n'a donc rien à déclarer.
  ///
  /// ⚠️ Ce champ est DISTINCT des scores. La valeur 50.0 injectée dans le
  ///    calcul est la même pour `exclu` et pour `indetermine`, mais la
  ///    DÉCLARATION, elle, ne les confond jamais : c'est exactement ce que
  ///    l'ARB-51 §3 exige (« ne jamais présenter la donnée comme admissible »).
  final Map<String, MouvementAdmissibleR>? mouvCoteAdmissibilite;

  /// ★ FS-04 — `null` si l'ELO du calcul est celui conservé à T₀ pour tout
  /// le champ contrôlé ; sinon le motif pour lequel l'ELO COURANT a servi
  /// (`kMotifEloT0NonConserve`, `kMotifEloT0Incoherent`, `kMotifEloT0Partiel`).
  /// Dans ce second cas, `differentiel` peut contenir un effet de
  /// l'apprentissage ELO, et pas seulement des faits de la course.
  final String? motifEloNonFige;

  /// Vrai si l'ELO du calcul est celui de T₀ pour tout le champ contrôlé.
  bool get eloFige => motifEloNonFige == null;

  /// ★ FS-04 (suite) — `null` si les statistiques entraîneur du calcul sont
  /// celles de T₀ ; sinon le motif pour lequel les valeurs courantes ont servi.
  final String? motifEntraineurNonFige;

  bool get entraineurFige => motifEntraineurNonFige == null;

  /// Numéros dont l'entraîneur annoncé diffère de celui de T₀ : pour eux, la
  /// valeur courante a servi (fait de la course, non figé).
  final List<String> entraineursChanges;

  /// ★ PC-21 — texte de la cote de chaque partant contrôlé, tel que ce calcul
  /// l'a consommé. `null` quand aucun calcul n'a eu lieu.
  final Map<String, String>? cotesConsommees;

  const ResultatControleT0({
    required this.mode,
    required this.scores,
    required this.parametres,
    required this.nombrePartants,
    required this.ecartRejeuBruts,
    required this.ecartRejeuCriteres,
    required this.parametresNormalisation,
    this.confiance,
    this.libelleRang1,
    this.motif,
    this.mouvCoteAdmissibilite,
    this.motifEloNonFige,
    this.cotesConsommees,
    this.motifEntraineurNonFige,
    this.entraineursChanges = const <String>[],
  });

  /// Admissibilité du critère R pour [numero], `null` si non déclarée
  /// (rejeu, ou numéro absent du champ contrôlé).
  MouvementAdmissibleR? admissibiliteRDe(String numero) =>
      mouvCoteAdmissibilite?[numero];

  /// Score normalisé d'un partant, `null` s'il n'est pas dans le champ.
  double? normaliseDe(String numero) {
    for (final s in scores) {
      if (s.numero == numero) return s.scoreNormalise;
    }
    return null;
  }

  /// Rang d'un partant, `null` s'il n'est pas dans le champ.
  int? rangDe(String numero) {
    for (final s in scores) {
      if (s.numero == numero) return s.rang;
    }
    return null;
  }

  /// Classement complet, du rang 1 au dernier.
  List<String> get classement => (List<ScoreControleT0>.from(scores)
        ..sort((a, b) => a.rang.compareTo(b.rang)))
      .map((s) => s.numero)
      .toList(growable: false);

  @override
  String toString() => 'ResultatControleT0(${mode.name}, '
      'n=$nombrePartants, ecartBruts=$ecartRejeuBruts, '
      'ecartCriteres=$ecartRejeuCriteres'
      '${motif == null ? '' : ', motif=$motif'})';
}

class IaPronosticEngine {

  // ══════════════════════════════════════════════════════════════════
  // DIAGNOSTIC D'ALIMENTATION (D-27, §9)
  // ══════════════════════════════════════════════════════════════════
  //
  //   D-27 exige que le repli de discipline soit OBSERVABLE. Sans cela, une
  //   course dont la discipline n'est pas reconnue est prédite avec la famille
  //   `global` — mesurée inerte (variation 5.55e-17 sur 169 jours, contre
  //   6.32e-2 pour `plat`) — sans que rien ne le signale nulle part.
  //
  //   Ce diagnostic est PUREMENT OBSERVATIONNEL :
  //     • il ne change aucun poids, aucun seuil, aucun score ;
  //     • il ne supprime pas la famille `global` (D-27 l'interdit) ;
  //     • il est écrit après le calcul, jamais avant.
  static DiagnosticDiscipline? _dernierDiagnosticDiscipline;

  /// Diagnostic de la dernière course analysée. `null` avant tout appel.
  static DiagnosticDiscipline? get dernierDiagnosticDiscipline =>
      _dernierDiagnosticDiscipline;

  /// Construit et mémorise le diagnostic de discipline d'une course.
  ///
  /// ★ §3 (17/12/2026) — la provenance publiée est désormais celle des
  ///   pondérations RÉELLEMENT servies : les 19 poids GLOBAUX effectifs, quelle
  ///   que soit la discipline (V6 est l'unique mécanisme d'apprentissage). Une
  ///   table `poidsParDiscipline` héritée peut exister : elle est SIGNALÉE,
  ///   jamais comptée comme provenance de calcul.
  ///
  /// ★★ CORRIGÉ APRÈS CONTRE-ÉPREUVE (G.43.7) — la première version de cette
  ///   correction lisait TOUJOURS `IaMemoryService.instance.poids`, en ignorant
  ///   `poidsOverride`. Elle décrivait donc les poids du service alors que le
  ///   calcul venait de s'exécuter avec une AUTRE instance : le diagnostic
  ///   publiait une provenance qui n'était pas celle employée. [poidsEmployes]
  ///   est désormais l'instance EFFECTIVEMENT utilisée par l'appelant.
  static void _majDiagnosticDiscipline(
    ZtCourse course, {
    IaPoidsAdaptatifs? poidsEmployes,
  }) {
    final IaPoidsAdaptatifs p =
        poidsEmployes ?? IaMemoryService.instance.poids;
    _dernierDiagnosticDiscipline = diagnostiquerDiscipline(
      disciplineSource: course.type,
      normalise: IaPoidsAdaptatifs.normaliseDiscipline,
      familleGlobalDisponible: p.poidsParDiscipline.containsKey('global'),
      tableDisciplineHistoriquePresente:
          p.tableDisciplineHistoriquePresente(course.type),
      // Une pondération V6 est « apprise » dès que la table globale a été
      // réestimée. Sinon l'instance porte les pondérations initiales
      // projetées — ce qui reste un état VALIDE (arbitrage §1).
      ponderationV6Apprise: p.nbMisesAJour > 0,
      // §3 : provenance MESURÉE sur les poids réellement servis, jamais
      // déduite d'une présence de clé (contre-épreuve G.43.7).
      sommePoidsServis: IaMemoryService.poidsEffectifsServisPour(p, course.type)
          .values
          .fold<double>(0.0, (double a, double b) => a + b),
    );
  }

  // ══════════════════════════════════════════════════════════════════
  // ★ AUDIT 24/12/2026 — CONSTAT A14 : ORIGINE DE LA VALEUR DU CRITÈRE R
  // ══════════════════════════════════════════════════════════════════
  //
  //   ── LE DÉFAUT QUE CETTE FONCTION SERT À SUPPRIMER ────────────────────
  //   `p.scoreMouvementCote = score ?? 50.0` coalesçait TROIS situations
  //   distinctes dans la même valeur 50,0 :
  //     · observation RÉELLE et stable (barème `MouvementCote.scoreIA`,
  //       `return 50.0; // Stable`, variation dans ]−10 %, +10 % [) ;
  //     · valeur de REMPLACEMENT hors fenêtre d'activation de R (30 min) ;
  //     · donnée ABSENTE (`scoreCritereR()` rend `null`).
  //   En aval, `labelMouvementCote` traitait 50,0 comme « hors fenêtre » :
  //   un mouvement authentiquement mesuré et stable était donc présenté comme
  //   ABSENT, et une absence recevait la même note de critère qu'une mesure.
  //
  //   ── CE QUE CETTE FONCTION FAIT ────────────────────────────────────────
  //   Elle DÉCLARE l'origine. Elle ne calcule rien, ne modifie ni le barème,
  //   ni le poids, ni la fenêtre de 30 min, ni `scoreCritereR`.
  //
  //   ⚠️ `limiteVerrouillageT10` (ARB-51) est RÉUTILISÉE telle quelle pour
  //      distinguer une preuve acquise après le verrou. La preuve tardive
  //      n'est pas écartée ici — le comportement historique de production est
  //      conservé — mais elle est DÉCLARÉE inadmissible, conformément à
  //      l'ARB-51 §3 (« ne jamais présenter la donnée comme admissible »).
  /// Origine de la valeur du critère R pour un partant.
  ///
  /// Rend `null` uniquement si aucune conclusion n'est possible sans inventer
  /// une provenance — cas réservé à la fenêtre fermée ET aucune preuve,
  /// qui reste `substitutNeutre` : la neutralité 50,0 y est une décision de
  /// politique, pas une observation.
  static DisponibiliteMouvementR _origineMouvementR({
    required String courseKey,
    required String numero,
    required ZtCourse course,
    required bool dansFenetre,
    required double? score,
  }) {
    // Hors fenêtre : la neutralité est une VALEUR DE REMPLACEMENT, jamais une
    // mesure — quelle que soit la présence d'une preuve.
    if (!dansFenetre) return DisponibiliteMouvementR.substitutNeutre;

    // Fenêtre ouverte, aucune preuve : DONNÉE ABSENTE (cache vide, isolate
    // sans mouvements transportés). On ne fabrique aucune provenance.
    if (score == null) return DisponibiliteMouvementR.absente;

    // Une preuve existe. Est-elle temporellement admissible ?
    final limite = limiteVerrouillageT10(course);
    if (limite != null) {
      final m = CoteTrackerService.instance.mouvementPourPartant(
          courseKey, numero);
      if (m != null && m.dernierSnap.isAfter(limite)) {
        return DisponibiliteMouvementR.temporellementInadmissible;
      }
    }

    // Preuve recevable. Reste à distinguer l'observation stable (50,0 produit
    // par le barème) d'une observation dont la variation sort du palier neutre.
    return score == 50.0
        ? DisponibiliteMouvementR.neutreCalculee
        : DisponibiliteMouvementR.observee;
  }

  // ══════════════════════════════════════════════════════════════════
  // POINT D'ENTRÉE PRINCIPAL
  // ══════════════════════════════════════════════════════════════════
  static List<ZtPartant> analyserCourse(ZtCourse course,
      {IaPoidsAdaptatifs? poidsOverride}) {
    final partants = course.partants;
    if (partants.isEmpty) return [];

    final poidsGlobaux   = poidsOverride ?? IaMemoryService.instance.poids;
    final poidsEffectifs = IaMemoryService.poidsEffectifsServisPour(poidsGlobaux, course.type);
    // D-27 : rendre le repli `global` observable sans toucher au calcul.
    // §3 : le diagnostic décrit l'instance EFFECTIVEMENT employée.
    _majDiagnosticDiscipline(course, poidsEmployes: poidsGlobaux);

    // ★ v9.92 : enrichir avec ELO par discipline
    final partantsEnrichis = EloService.instance.enrichirAvecElo(partants,
        discipline: course.type);

    // ★ v9.92 : alimenter scoreMouvementCote depuis CoteTrackerService
    // Dans la fenêtre 30 min → score basé sur le mouvement réel
    // Hors fenêtre → 50.0 (neutre, critère inactif)
    // ★ A14 — l'ORIGINE de la valeur est déclarée à côté d'elle. Les VALEURS
    //   sont strictement inchangées (50.0 neutre, score réel sinon) : seul un
    //   champ ADDITIF de provenance est renseigné, pour qu'une observation
    //   stable ne soit plus indiscernable d'une absence de donnée.
    final courseKey = _buildCourseKey(course);
    final dansFenetre = CoteTrackerService.instance.estDansFenetre(course);
    for (final p in partantsEnrichis) {
      double? scoreBrut;
      if (dansFenetre) {
        scoreBrut = CoteTrackerService.instance
            .scoreCritereR(courseKey, p.numero);
        p.scoreMouvementCote = scoreBrut ?? 50.0;
      } else {
        p.scoreMouvementCote = 50.0; // hors fenêtre = neutre
      }
      p.disponibiliteMouvementR = _origineMouvementR(
        courseKey: courseKey,
        numero: p.numero,
        course: course,
        dansFenetre: dansFenetre,
        score: scoreBrut,
      );
    }

    final scores  = <String, double>{};
    final criteres = <String, ScoresCriteres>{};

    for (final p in partantsEnrichis) {
      final (score, sc) = _calculerScoreBrutEtCriteres(
          p, course, poids: poidsGlobaux, poidsEffectifs: poidsEffectifs);
      scores[p.numero]   = score;
      criteres[p.numero] = sc;
    }

    // ★ v9.90 : extrait dans _normaliserScores() — évite la duplication
    _normaliserScores(scores);

    final sorted = [...partantsEnrichis];
    sorted.sort((a, b) => (scores[b.numero] ?? 0).compareTo(scores[a.numero] ?? 0));

    final result = <ZtPartant>[];
    for (int i = 0; i < sorted.length; i++) {
      final p          = sorted[i];
      final scoreAff   = (scores[p.numero] ?? 0).clamp(0.0, 100.0);
      final rang       = i + 1;
      result.add(p.copyWith(
        scoreIA:       scoreAff,
        labelIA:       _determinerLabel(rang, scoreAff, i, sorted.length),
        explicationIA: _genererExplication(p, rang, scoreAff, course),
        rang:          rang,
      ));
    }
    return result;
  }

  /// Retourne les scores de critères (déprécié — préférer analyserCourseAvecCriteres)
  static Map<String, ScoresCriteres> extraireScoresCriteres(ZtCourse course) {
    final partants       = course.partants;
    if (partants.isEmpty) return {};
    final poidsGlobaux   = IaMemoryService.instance.poids;
    final poidsEffectifs = IaMemoryService.poidsEffectifsServisPour(poidsGlobaux, course.type);
    final partantsE      = EloService.instance.enrichirAvecElo(partants,
        discipline: course.type); // ★ v9.92
    final result         = <String, ScoresCriteres>{};
    for (final p in partantsE) {
      final (_, sc) = _calculerScoreBrutEtCriteres(
          p, course, poids: poidsGlobaux, poidsEffectifs: poidsEffectifs);
      result[p.numero] = sc;
    }
    return result;
  }

  /// ★ v7.1+ Calcul unique — partants classés + ScoresCriteres en UNE SEULE PASSE
  static (List<ZtPartant>, Map<String, ScoresCriteres>) analyserCourseAvecCriteres(
    ZtCourse course, {IaPoidsAdaptatifs? poidsOverride}) {
    final partants = course.partants;
    if (partants.isEmpty) return ([], {});

    final poidsGlobaux   = poidsOverride ?? IaMemoryService.instance.poids;
    final poidsEffectifs = IaMemoryService.poidsEffectifsServisPour(poidsGlobaux, course.type);
    // D-27 : c'est CE chemin que les producteurs persistés utilisent
    // (`data_refresh_service`, `ia_memory_service`), donc c'est ici que le
    // repli doit être observable pour être utile.
    // §3 : le diagnostic décrit l'instance EFFECTIVEMENT employée.
    _majDiagnosticDiscipline(course, poidsEmployes: poidsGlobaux);

    // ★ v9.92 : enrichir avec ELO par discipline
    final partantsE = EloService.instance.enrichirAvecElo(partants,
        discipline: course.type);

    // ★ CORRECTION BLOC 1 (raccordement du critère R) — 3ᵉ DÉFAUT DE LA CHAÎNE R
    //
    //   DÉFAUT MESURÉ : cette fonction — qui est celle utilisée par les TROIS
    //   producteurs de pronostics persistés (`data_refresh_service.dart:101`,
    //   `:791`, `:1046`, `ia_memory_service.dart:6197`) — n'alimentait JAMAIS
    //   `p.scoreMouvementCote`. Contrairement à `analyserCourse()`
    //   (l.43-55), elle n'appelait ni `cleCourseMouvements()`, ni
    //   `CoteTrackerService.scoreCritereR()`. Le champ conservait donc sa
    //   valeur par défaut `50.0` (« neutre, hors fenêtre »,
    //   `zt_models.dart:674`) et `ScoresCriteres.mouvCote` valait 50.0 dans
    //   TOUS les scores persistés, y compris pendant la fenêtre des 30 min où
    //   un mouvement réel était disponible.
    //
    //   C'est le second maillon de BL3-A22 : corriger l'ancre ne suffit pas si
    //   le consommateur n'est jamais appelé. Ajout STRICTEMENT ÉQUIVALENT à
    //   `analyserCourse()`, sans modifier la formule du critère ni son poids.
    final courseKey = _buildCourseKey(course);
    final dansFenetre = CoteTrackerService.instance.estDansFenetre(course);
    // ★ A14 — même déclaration d'ORIGINE que dans `analyserCourse()`.
    //   Les valeurs restent identiques au bit près ; seul le champ additif
    //   `disponibiliteMouvementR` est renseigné.
    for (final p in partantsE) {
      double? scoreBrut;
      if (dansFenetre) {
        scoreBrut = CoteTrackerService.instance
            .scoreCritereR(courseKey, p.numero);
        p.scoreMouvementCote = scoreBrut ?? 50.0;
      } else {
        p.scoreMouvementCote = 50.0; // hors fenêtre = neutre
      }
      p.disponibiliteMouvementR = _origineMouvementR(
        courseKey: courseKey,
        numero: p.numero,
        course: course,
        dansFenetre: dansFenetre,
        score: scoreBrut,
      );
    }

    final scores  = <String, double>{};
    final criteres = <String, ScoresCriteres>{};

    for (final p in partantsE) {
      final (score, sc) = _calculerScoreBrutEtCriteres(
          p, course, poids: poidsGlobaux, poidsEffectifs: poidsEffectifs);
      scores[p.numero]   = score;
      criteres[p.numero] = sc;
    }

    // ★ v9.90 : extrait dans _normaliserScores() — évite la duplication
    _normaliserScores(scores);

    final sorted = [...partantsE];
    sorted.sort((a, b) => (scores[b.numero] ?? 0).compareTo(scores[a.numero] ?? 0));

    final result = <ZtPartant>[];
    for (int i = 0; i < sorted.length; i++) {
      final p        = sorted[i];
      final scoreAff = (scores[p.numero] ?? 0).clamp(0.0, 100.0);
      final rang     = i + 1;
      result.add(p.copyWith(
        scoreIA:       scoreAff,
        labelIA:       _determinerLabel(rang, scoreAff, i, sorted.length),
        explicationIA: _genererExplication(p, rang, scoreAff, course),
        rang:          rang,
      ));
    }
    return (result, criteres);
  }

  // ══════════════════════════════════════════════════════════════════
  // MÉTHODE SŒUR T₀ — CHANTIER 56 / LOT 2 / É2 (L2-2.1)
  // ══════════════════════════════════════════════════════════════════
  //
  //   OBJET : rendre T₀ reproductible, en capturant les scores BRUTS à la
  //   source. Un brut n'est JAMAIS reconstruit depuis un score normalisé.
  //
  //   ⚠️ AUCUNE LIGNE MODIFIÉE dans `analyserCourse`,
  //      `analyserCourseAvecCriteres` ni `_calculerScoreBrutEtCriteres`.
  //      Cette méthode est AJOUTÉE à côté. Elle RÉUTILISE
  //      `_calculerScoreBrutEtCriteres` : aucune formule n'est dupliquée.
  //
  //   ⚠️ L'IDENTITÉ AVEC `analyserCourse` EST OBTENUE PAR CONSTRUCTION, PAS
  //      PAR COPIE : cette méthode commence par APPELER `analyserCourse`.
  //      Les partants rendus sont donc littéralement ceux de la production.
  //      Les bruts sont ensuite recalculés sur une PRISE (`copyWith`), et ce
  //      second calcul est sans effet de bord, ce qui est PROUVÉ et non
  //      supposé :
  //        • `_calculerScoreBrutEtCriteres` ne mute jamais `p` (mesuré :
  //          aucune affectation `p.<champ> =` dans son corps) ;
  //        • `_scoreJockey(ZtPartant)` ne reçoit pas `course` et ne peut donc
  //          pas lire `p.scoreMouvementCote`, que la 1re passe vient de poser ;
  //        • la copie est faite AVANT tout appel, donc la 1re passe a déjà
  //          figé `scoreMouvementCote` sur des objets devenus inatteignables.
  //      Le test L2-2.6 compare le résultat à `analyserCourse` à 1e-9 sur les
  //      19 critères ET sur les scores affichés, et ne se contente pas de
  //      cette preuve de lecture.
  //
  //   ⚠️ `_dernierDiagnosticDiscipline` EST ÉCRIT ICI, comme dans les trois
  //      autres chemins, parce que `analyserCourse` est appelée. La valeur
  //      finale est celle de la DERNIÈRE analyse : l'effet sur un appelant qui
  //      lirait le diagnostic entre deux calculs est MESURÉ par L2-2.10, pas
  //      supposé nul.
  //
  //   ⚠️ L'INSTANTANÉ EST UNE DONNÉE DE MESURE. Aucune écriture dans
  //      `IaMemoryService`, aucun appel à `ia_poids_v3`, aucun apprentissage.
  //      Le test L2-2.8 le mesure.
  static CaptureT0 analyserCourseAvecBruts(
    ZtCourse course, {
    IaPoidsAdaptatifs? poidsOverride,
    DateTime? instantT0,
  }) {
    // 1) La production d'abord : les partants sont ceux de `analyserCourse`.
    final partants = analyserCourse(course, poidsOverride: poidsOverride);

    // 2)…9) La capture est construite par la méthode PARTAGÉE, qui ne
    //       relance AUCUNE analyse. `analyserCourseAvecBruts` n'est donc
    //       plus qu'un enchaînement : produire, puis capturer.
    return capturerDepuisPartants(
      course,
      partants,
      poidsOverride: poidsOverride,
      instantT0: instantT0,
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  VARIANTE ADDITIVE — CAPTURE DEPUIS DES PARTANTS DÉJÀ PRODUITS
  //  (CHANTIER 56 / LOT 2 / É5 — RACCORDEMENT 1, §2 de la consigne)
  // ══════════════════════════════════════════════════════════════════════
  //
  //   POURQUOI CETTE MÉTHODE EXISTE, ET CE QU'ELLE EMPÊCHE
  //
  //   Le raccordement applicatif doit capturer le PREMIER pronostic
  //   AUTHENTIQUE. La première version du raccordement appelait
  //   `CycleT0.executer` → `analyserCourseAvecBruts` → `analyserCourse` :
  //   une SECONDE analyse, indépendante de celle que la production venait de
  //   rendre à l'utilisateur. Deux analyses successives peuvent différer
  //   (mouvements de cotes arrivés entre-temps, ELO répliqué, discipline
  //   diagnostiquée) : l'instantané aurait alors décrit un pronostic que
  //   PERSONNE n'a vu. C'est exactement le « instantané fictif » que la
  //   consigne proscrit — non pas antidaté, mais DÉSYNCHRONISÉ.
  //
  //   Cette méthode supprime la cause : elle reçoit les partants que la
  //   production a RÉELLEMENT produits et construit la capture À PARTIR
  //   D'EUX. Une seule analyse, un seul classement, un seul instantané.
  //
  //   ⚠️ AUCUNE FORMULE N'EST DUPLIQUÉE. Le corps ci-dessous est
  //      LITTÉRALEMENT celui de l'ancienne `analyserCourseAvecBruts` à partir
  //      de l'étape 2 : il a été DÉPLACÉ, pas réécrit. Le brut est recalculé
  //      par `_calculerScoreBrutEtCriteres` sur une PRISE des partants
  //      reçus — ce recalcul est sans effet de bord (prouvé par L2-2.6 :
  //      identité à 1e-9 entre `analyserCourse` et la méthode sœur).
  //
  //   ⚠️ LE RECALCUL DU BRUT N'EST PAS UNE SECONDE ANALYSE. `analyserCourse`
  //      enchaîne : enrichissement ELO → scoreMouvementCote → brut ET
  //      critères → normalisation → tri. Ici on ne reprend QUE le calcul du
  //      brut, sur les partants dont l'ENRICHISSEMENT EST DÉJÀ FIGÉ par la
  //      production. Aucun appel à ELO, aucun appel à `CoteTrackerService`,
  //      aucun `_majDiagnosticDiscipline`, aucun tri : d'où l'identité
  //      mesurée, et non espérée.
  static CaptureT0 capturerDepuisPartants(
    ZtCourse course,
    List<ZtPartant> partants, {
    IaPoidsAdaptatifs? poidsOverride,
    DateTime? instantT0,
  }) {

    // 2) Aucun partant ⇒ AUCUNE capture.
    //    Un instantané à 0 partant prétendrait décrire un champ qui n'existe
    //    pas : il serait une donnée de mesure FAUSSE. On refuse explicitement,
    //    avec un motif distinct de celui de l'identité, pour que le diagnostic
    //    ne confonde pas « identité indéterminable » et « rien à mesurer ».
    if (partants.isEmpty) {
      return CaptureT0(
        partants: const <ZtPartant>[],
        instantane: null,
        motifSansCapture: kMotifCaptureChampVide,
        diagnosticSansCapture:
            'Course sans partant : aucune mesure à capturer.',
      );
    }

    // 3) Paramètres EFFECTIFS, relus comme la production les lit.
    final poidsGlobaux = poidsOverride ?? IaMemoryService.instance.poids;
    final poidsEffectifs =
        IaMemoryService.poidsEffectifsServisPour(poidsGlobaux, course.type);

    // 4) Identité canonique — par l'ADAPTATEUR DÉDIÉ (ARB-46), qui réutilise
    //    `cleCourseIdentite()` sans en reproduire l'algorithme. Aucune
    //    troisième convention n'est introduite ici.
    //    Une résolution refusée (date absente, ancre illisible, contradiction,
    //    numéro non positif) ⇒ AUCUNE capture. On n'invente aucune identité,
    //    et cela ne perturbe pas le pronostic historique : `analyserCourse` a
    //    déjà rendu ses partants à l'étape 1.
    final resolution = resoudreIdentiteT0(course: course);
    if (!resolution.resolu) {
      return CaptureT0(
        partants: partants,
        instantane: null,
        motifSansCapture: kMotifCaptureIdentiteIndeterminee,
        diagnosticSansCapture: resolution.diagnosticRefus,
      );
    }
    final cleIdentite = resolution.identite!.cleIdentite;
    final cleCourse = resolution.identite!.cleCourse;

    // 4) Bruts : recalcul sur une PRISE du MÊME champ enrichi. La prise part
    //    des objets rendus par `analyserCourse`, qui ont déjà reçu l'enrichis-
    //    sement ELO et `scoreMouvementCote` : le second calcul voit donc
    //    exactement l'état d'entrée de la production, pas un état antérieur.
    //    Seuls les champs de SORTIE (scoreIA, labelIA, explicationIA, rang)
    //    sont neutralisés : aucun de ces quatre champs n'est lu par
    //    `_calculerScoreBrutEtCriteres`.
    // ★ FS-04 : l'ELO porté par chaque partant AU MOMENT du calcul de B.
    //   C'est la valeur que `_calculerScoreBrutEtCriteres` lit ci-dessous
    //   (`p.scoreElo`) : elle est relevée, jamais relue dans `EloService`.
    final eloT0 = <EloFigeT0>[
      for (final p in partants)
        EloFigeT0(
          numero: p.numero,
          rating: p.eloRating,
          nbCourses: p.eloNbCourses,
          variationMois: p.eloVariationMois,
        ),
    ]..sort((a, b) => a.numero.compareTo(b.numero));

    // ★ PC-21 : le TEXTE de la cote de chaque partant, tel que le calcul
    //   ci-dessous le lit (`_scoreCote(p.cote)`, `p.coteDecimale`).
    final cotesT0 = <CoteT0>[
      for (final p in partants) CoteT0(numero: p.numero, texte: p.cote),
    ]..sort((a, b) => a.numero.compareTo(b.numero));

    // ★ FS-04 (suite) : statistiques entraîneur lues par le calcul
    //   ci-dessous (`p.scoreEntraineur`), avec le nom de l'entraîneur.
    final entraineursT0 = <EntraineurFigeT0>[
      for (final p in partants)
        EntraineurFigeT0(
          numero: p.numero,
          entraineur: p.entraineur,
          stats: p.statsEntraineurCsv,
        ),
    ]..sort((a, b) => a.numero.compareTo(b.numero));

    final brutsParNumero = <String, double>{};
    final criteresParNumero = <String, ScoresCriteres>{};
    for (final p in partants) {
      final prise = p.copyWith(
        scoreIA: 0.0,
        labelIA: '',
        explicationIA: '',
        rang: 0,
      );
      final (score, sc) = _calculerScoreBrutEtCriteres(
        prise,
        course,
        poids: poidsGlobaux,
        poidsEffectifs: poidsEffectifs,
      );
      brutsParNumero[p.numero] = score;
      criteresParNumero[p.numero] = sc;
    }

    // 5) Paramètres de normalisation, DÉRIVÉS DES SEULS BRUTS. La
    //    normalisation elle-même reste celle de `_normaliserScores` : elle
    //    n'est ni reproduite, ni modifiée, ni appelée une seconde fois ici.
    // ★ ARB-A11 — DIAGNOSTIC DE PROBABILITÉS, LECTURE SEULE.
    //
    //   Calculé à partir des BRUTS, et non des affichés : le score affiché a
    //   déjà subi la normalisation de champ `r·normé + (1−r)·brut`. Le passer
    //   dans un softmax empilerait deux normalisations et rendrait β dépendant
    //   de la taille du peloton — β perdrait tout sens unique.
    //
    //   ⚠️ Ce diagnostic N'EST LU par aucun chemin de décision. Il est posé à
    //      côté du score historique, qui reste `p.scoreIA`.
    final DiagnosticProbabilites diagnosticProba = diagnostiquerProbabilites(
      bruts: brutsParNumero,
      beta: kArbA11Beta,
    );
    final DiagnosticProbabilites diagnosticLectureHistorique =
        diagnostiquerLectureHistorique(
      scoresAffiches: <String, double>{
        for (final p in partants) p.numero: p.scoreIA,
      },
    );

    final parametres = deriverParametresDepuisBruts(
      bruts: brutsParNumero,
      poidsEffectifs: poidsEffectifs,
      poidsComplets: poidsGlobaux.toJson(),
      calibration: poidsGlobaux.calibrationScore,
    );

    // 6) Scores BRUTS et NORMALISÉS effectifs.
    //
    //    Le normalisé est RELU depuis le classement que la production vient de
    //    produire (`partants[i].scoreIA`, qui est
    //    `(scores[num] ?? 0).clamp(0.0, 100.0)` — `analyserCourse` l.114-115).
    //    Le CLAMP de la production n'est PAS retiré.
    //
    //    ⚠️ DÉFAUT PROPRE CORRIGÉ : un drapeau `scoreNormaliseClampe` avait été
    //    ajouté ici pour « rendre le commentaire exact ». Il ne servait à
    //    aucune exigence de reproductibilité : le brut est capturé à la source
    //    (étape 4), donc l'écrêtage éventuel du score AFFICHÉ ne dégrade aucune
    //    information nécessaire au rejeu. Le champ est SUPPRIMÉ — on n'ajoute
    //    pas un champ pour justifier un commentaire.
    final bruts = <ScoreBrutT0>[
      for (final e in brutsParNumero.entries)
        ScoreBrutT0(
          numero: e.key,
          scoreBrut: e.value,
          criteres: criteresParNumero[e.key]!,
        ),
    ]..sort((a, b) => a.numero.compareTo(b.numero));
    final normalises = <ScoreNormaliseT0>[
      for (final p in partants)
        ScoreNormaliseT0(
          numero: p.numero,
          // `scoreIA` et `rang` sont `late final` NON NULLABLES
          // (`zt_models.dart:190/193`, initialisés par le constructeur à
          // `scoreIA ?? 0.0` / `rang ?? 0`) : aucun `??` n'est nécessaire.
          scoreNormalise: p.scoreIA,
          rangInitial: p.rang,
        ),
    ]..sort((a, b) => a.numero.compareTo(b.numero));

    // 7) Champ exact. Un non-partant n'est pas « absent » : il est déclaré.
    final numerosAnalyses = partants.map((p) => p.numero).toList(growable: false);
    final nonPartants = <String>[
      for (final p in course.partants)
        if (!numerosAnalyses.contains(p.numero)) p.numero,
    ];

    // 8) Heure de départ : `null` si elle n'est pas déterminable. Le getter
    //    `heureDateTime` de `ZtCourse` retombe sur `DateTime(2000,1,1,...)`
    //    quand `dateStr` est absent : cette valeur n'est PAS une heure réelle.
    //    L'accepter rendrait la disponibilité temporelle « artificiellement
    //    vraie », ce que la consigne interdit (É3).
    final DateTime? heureDepart;
    if (course.dateStr.length == 8 &&
        RegExp(r'^\d{8}$').hasMatch(course.dateStr) &&
        RegExp(r'^\d{1,2}:\d{2}$').hasMatch(course.heure)) {
      final h = course.heureDateTime;
      heureDepart = h.year == 2000 && h.month == 1 && h.day == 1 ? null : h;
    } else {
      heureDepart = null;
    }

    // 9) Instantané. `instantT0` n'est jamais reconstruit : il est mesuré, ou
    //    fourni par l'appelant qui l'a mesuré.
    final t0 = instantT0 ?? DateTime.now();
    final sansEmpreinte = InstantaneT0(
      id: '',
      cleCourse: cleCourse,
      cleIdentite: cleIdentite,
      empreinte: '',
      instantT0: t0,
      heureDepart: heureDepart,
      discipline: course.type,
      disciplineNormalisee:
          IaPoidsAdaptatifs.normaliseDiscipline(course.type),
      champ: ChampT0(
        numerosAnalyses: numerosAnalyses,
        nombrePartants: numerosAnalyses.length,
        numerosNonPartants: nonPartants,
      ),
      arriveeGroupes: null,
      arriveeDefinitive: course.arriveeDefinitive,
      statutCourse: null,
      versionMoteur: kVersionMoteurIaPronostic,
      versionSchema: 5,
      parametres: parametres,
      bruts: bruts,
      normalises: normalises,
    );
    final empreinte = sansEmpreinte.calculerEmpreinte();

    return CaptureT0(
      partants: partants,
      // ★ ARB-A11 — diagnostic de probabilités, hors empreinte (comme `eloT0`
      //   et `cotesT0`). Dérivé des bruts déjà figés.
      diagnosticProbabilites: diagnosticProba,
      diagnosticLectureHistorique: diagnosticLectureHistorique,
      instantane: InstantaneT0(
        id: idDepuisEmpreinte(empreinte),
        cleCourse: sansEmpreinte.cleCourse,
        cleIdentite: sansEmpreinte.cleIdentite,
        empreinte: empreinte,
        instantT0: sansEmpreinte.instantT0,
        heureDepart: sansEmpreinte.heureDepart,
        discipline: sansEmpreinte.discipline,
        disciplineNormalisee: sansEmpreinte.disciplineNormalisee,
        champ: sansEmpreinte.champ,
        arriveeGroupes: sansEmpreinte.arriveeGroupes,
        arriveeDefinitive: sansEmpreinte.arriveeDefinitive,
        statutCourse: sansEmpreinte.statutCourse,
        versionMoteur: sansEmpreinte.versionMoteur,
        versionSchema: sansEmpreinte.versionSchema,
        parametres: sansEmpreinte.parametres,
        bruts: sansEmpreinte.bruts,
        normalises: sansEmpreinte.normalises,
        // ★ FS-04 : hors empreinte (voir `EloFigeT0`).
        eloT0: eloT0,
        // ★ PC-21 : hors empreinte (voir `CoteT0`).
        cotesT0: cotesT0,
        entraineursT0: entraineursT0,
        // ★ Scellement des métadonnées, lié à l'empreinte de CET instantané.
      ).scelle(),
      motifSansCapture: null,
    );
  }

  // ══════════════════════════════════════════════════════════════════
  // CONTRÔLE À PARAMÈTRES FIGÉS — CHANTIER 56 / LOT 2 / É5 (L2-5.1 → L2-5.4)
  // ══════════════════════════════════════════════════════════════════
  //
  //   FORMULE APPLIQUÉE (contrat du chantier 56, non rouverte ici) :
  //
  //       S_i(t) = B_i + [ C_i(t) − C_i(t₀) ] + λ·E_i(t)
  //
  //     • B_i  = C_i(t₀) : le score BRUT figé, LU dans l'instantané.
  //     • β = 1 définitif → aucun amortissement n'est appliqué.
  //     • λ = 0 provisoire → λ·E_i(t) = 0 parce que λ est nul, et non parce
  //       que E_i(t) vaudrait zéro par convention. Les 18 coefficients
  //       externes de E_i(t) ne sont ni démontrés ni activés.
  //     • Conséquence ARITHMÉTIQUE, et non une approximation :
  //           S_i(t) = B_i + C_i(t) − B_i = C_i(t).
  //       Le contrôle vaut donc exactement le recalcul brut. C'est le niveau
  //       actuel du chantier, et il n'est pas amélioré ici.
  //
  //   ── CE QUI N'EST **PAS** FAIT, VOLONTAIREMENT ────────────────────────
  //
  //     • Aucune formule n'est recopiée : le brut vient de
  //       `_calculerScoreBrutEtCriteres` (appel direct), la normalisation de
  //       `_appliquerNormalisation` (cœur unique, partagé avec
  //       `_normaliserScores`), les paramètres de normalisation de
  //       `deriverParametresDepuisBruts`. Aucune duplication.
  //     • Aucune lecture de `IaMemoryService.instance.poids` : les poids
  //       viennent EXCLUSIVEMENT de `instantane.parametres.poidsComplets`
  //       (reconstruits par `IaPoidsAdaptatifs.fromJson`, qui est la
  //       désérialisation symétrique de `toJson`) et de
  //       `instantane.parametres.poidsEffectifs`.
  //     • Aucun appel à `_majDiagnosticDiscipline` : ce contrôle ne doit pas
  //       perturber `_dernierDiagnosticDiscipline` (L2-5.14). Il n'est pas un
  //       chemin de production, il ne prétend pas l'être.
  //     • Aucune écriture : ni `_poids`, ni `ia_poids_v3`, ni ELO, ni archive.
  //
  //   ── LE CRITÈRE R (mouvCote) : FIGÉ EN REJEU, ACTUALISABLE EN ACTUALISATION
  //
  //     MESURE QUI A CORRIGÉ UN DÉFAUT DE `b659a7c`. La première version
  //     restaurait `p.scoreMouvementCote` depuis `instantane.bruts[].criteres
  //     .mouvCote` dans LES DEUX modes. C'était une lecture trop large de
  //     L2-5.13 :
  //
  //       L2-5.13 (checklist, l.181) : « un mouvement POSTÉRIEUR à t₀ n'entre
  //       pas dans le contrôle » — cela ne dit rien d'un mouvement ANTÉRIEUR
  //       au verrou et POSTÉRIEUR à t₀, c'est-à-dire d'un FAIT ADMISSIBLE ;
  //
  //       L2-5.4 (checklist, l.165) : « actualisation utilise les DONNÉES
  //       FACTUELLES ADMISSIBLES avec paramètres FIGÉS » — les faits entrent,
  //       seuls les paramètres sont figés ;
  //
  //       §48.5 (registre) : « le pronostic IA + PMU évolue jusqu'à T−10,
  //       pari enregistré ou non ». Figer R en actualisation empêcherait
  //       cette évolution et rendrait M2 structurellement nul sur R à l'É6.
  //
  //     COMPORTEMENT RETENU, et mesuré par `l2_e5_mouvcote_test.dart` :
  //       • REJEU          ⇒ valeur FIGÉE de l'instantané, exclusivement. Un
  //                          mouvement postérieur à t₀ n'entre jamais, qu'il
  //                          soit ou non admissible au sens de T−10.
  //       • ACTUALISATION  ⇒ le mécanisme de PRODUCTION lui-même
  //                          (`estDansFenetre` + `scoreCritereR`), exactement
  //                          comme `analyserCourse` l.317-327. Aucune formule
  //                          n'est recopiée, aucune fenêtre n'est redéfinie :
  //                          ce sont les deux fonctions publiques existantes.
  //
  //     ⚠️ CE QUI N'EST PAS TOUCHÉ : la formule du critère R
  //        (`MouvementCote.scoreIA`), sa fenêtre de 30 minutes
  //        (`estDansFenetre`, `diff >= 0 && diff <= 30`) et son poids (0.06).
  //        Si le mouvement est absent ou la fenêtre fermée, la production rend
  //        50.0 (neutre) — et le contrôle rend la même chose, puisqu'il appelle
  //        la même fonction.
  /// ★ PC-21 — les cotes conservées dans [instantane] sont-elles CELLES QUE
  /// LE CALCUL A CONSOMMÉES ? Vrai si, pour chaque partant, la note que le
  /// texte conservé produit est exactement la note du critère cote figée dans
  /// l'empreinte. `null` si l'instantané ne conserve aucune cote.
  ///
  /// La note est calculée par la fonction de production (`_scoreCote`),
  /// appelée telle quelle : aucune formule n'est recopiée.
  static bool? cotesT0Coherentes(InstantaneT0 instantane) {
    final List<CoteT0>? cotes = instantane.cotesT0;
    if (cotes == null) return null;
    // ★ La concordance des NOTES ne prouve pas l'identité des COTES : 150 et
    //   200 donnent la même note plancher. Le scellement, lui, établit que le
    //   texte relu est celui écrit à la capture. Les deux sont exigés.
    if (instantane.metadonneesIntegres != true) return false;
    final Map<String, double> figes = <String, double>{
      for (final b in instantane.bruts) b.numero: b.criteres.cote,
    };
    if (cotes.length != figes.length) return false;
    for (final CoteT0 c in cotes) {
      final double? attendu = figes[c.numero];
      if (attendu == null || _scoreCote(c.texte) != attendu) return false;
    }
    return true;
  }

  static ResultatControleT0 controlerCourseT0(
    ZtCourse course,
    InstantaneT0 instantane, {
    ModeControleT0 mode = ModeControleT0.rejeu,
    DateTime? instantReference,
  }) {
    // ── 1. Paramètres FIGÉS, et rien d'autre.
    final figes = instantane.parametres;
    final poidsFiges = IaPoidsAdaptatifs.fromJson(
      Map<String, dynamic>.from(figes.poidsComplets),
    );
    final poidsEffectifs = Map<String, double>.from(figes.poidsEffectifs);

    // ── 2. Champ vide : rien à contrôler. On le DIT, on ne rend pas un
    //    résultat vide qui aurait l'air d'un succès.
    if (course.partants.isEmpty) {
      return ResultatControleT0(
        mode: mode,
        scores: const <ScoreControleT0>[],
        parametres: figes,
        parametresNormalisation: figes,
        nombrePartants: 0,
        ecartRejeuBruts: 0.0,
        ecartRejeuCriteres: 0.0,
        motif: kMotifControleChampVide,
      );
    }

    // ── 3. Entrées du calcul : ELO enrichi par le mécanisme de production
    //    (`enrichirAvecElo`, réutilisé, jamais reproduit), puis critère R
    //    selon le MODE (voir le commentaire de méthode ci-dessus).
    final mouvCoteFige = <String, double>{
      for (final b in instantane.bruts) b.numero: b.criteres.mouvCote,
    };

    // Le mécanisme de production n'est sollicité QU'EN actualisation. En rejeu
    // il n'est même pas appelé : le gel n'est pas un filtre appliqué après
    // coup, c'est une absence de lecture.
    //
    // ── ARB-51 : ADMISSIBILITÉ TEMPORELLE (ACTUALISATION SEULEMENT) ────────
    //
    //   La version précédente interrogeait directement `scoreCritereR`, qui ne
    //   consulte PAS l'horodatage du mouvement : il rend `scoreIA` dès que la
    //   donnée existe. Un mouvement acquis APRÈS le verrou T−10 — ou même
    //   après le départ — pouvait donc entrer dans le calcul de contrôle. La
    //   production le fait aussi, mais un calcul de contrôle ne peut pas s'en
    //   accommoder : il prétendrait reproduire un pronostic verrouillé.
    //
    //   ⇒ La protection `admissibilite_temporelle_r.dart` décide, pour chaque
    //     partant, si une preuve de mouvement est admissible À L'INSTANT DE
    //     RÉFÉRENCE DU CALCUL, dans les deux bornes du contrat :
    //       • verrou T−10 (`kFenetreVerrouillageT10`), égalité admise ;
    //       • fenêtre historique de R (30 min), évaluée à l'instant de
    //         référence et NON à l'horloge d'exécution.
    //
    //   ⚠️ ELLE EST PROPRE AU MOTEUR DE CONTRÔLE. `scoreCritereR`,
    //      `estDansFenetre`, la formule de R, sa fenêtre et son poids brut sont
    //      INTOUCHÉS. Le mode rejeu n'appelle même pas ce module.
    //
    //   ⚠️ AUCUN HORODATAGE N'EST INVENTÉ. Si l'admissibilité est indéterminée
    //      ou la preuve exclue, la valeur injectée est la neutre 50.0 du
    //      contrat historique, mais l'admissibilité N'EST PAS déclarée pour
    //      autant : elle est conservée séparément dans `mouvCoteAdmissibilite`.
    final Map<String, MouvementAdmissibleR> mouvCoteAdmissibilite =
        <String, MouvementAdmissibleR>{};
    final Map<String, double> mouvCoteActuel = <String, double>{};
    if (mode == ModeControleT0.actualisation) {
      final courseKey = _buildCourseKey(course);
      // Instant de référence : celui fourni, sinon l'horloge. ⚠️ Un calcul
      // mené tardivement trouve ici un instant tardif ; c'est la comparaison
      // aux BORNES (verrou T−10 et fenêtre R) qui empêche la fuite, pas
      // l'instant lui-même.
      final reference = instantReference ?? DateTime.now();
      for (final p in course.partants) {
        final m = selectionnerMouvementAdmissibleR(
          courseKey: courseKey,
          numero: p.numero,
          course: course,
          instantReference: reference,
        );
        mouvCoteAdmissibilite[p.numero] = m;
        mouvCoteActuel[p.numero] = mouvCoteAdmissibleOuNeutre(m);
      }
    }

    // ★ FS-04 (12/12/2026) — L'ELO DU CONTRÔLE EST CELUI DE T₀.
    //
    //   Avant : seul `EloService.enrichirAvecElo` alimentait le calcul, donc
    //   l'ELO COURANT. Une arrivée enregistrée entre T₀ et t entrait dans
    //   `C(t) − B` (mesuré : 0,7134) alors qu'aucune donnée PMU n'avait
    //   changé ; en rejeu, le garde-fou de reproductibilité se déclenchait.
    //
    //   Désormais : quand l'instantané conserve l'ELO utilisé à T₀ (`eloT0`),
    //   c'est lui qui est injecté. `enrichirAvecElo` reste appelé — mécanisme
    //   de production, inchangé — et sert pour tout numéro sans valeur
    //   conservée.
    //
    //   ⚠️ CONTRÔLE D'INTÉGRITÉ : `eloT0` est hors empreinte. Il n'est admis
    //      que si le critère ELO qu'il produit est EXACTEMENT celui figé dans
    //      `bruts[].criteres.elo` (qui est dans l'empreinte). Sinon il est
    //      écarté EN BLOC et le résultat le déclare (`eloFige == false`).
    //   ⚠️ INSTANTANÉ HISTORIQUE (sans `eloT0`) : rien n'est reconstitué. Le
    //      comportement antérieur s'applique et `eloFige == false` le dit.
    //   ⚠️ `EloService` n'est ni écrit ni gelé : il continue d'apprendre.
    //   ⚠️ Aucune formule n'est touchée : seule la DONNÉE d'entrée du critère
    //      ELO change de provenance, de « courante » à « celle de T₀ ».
    final criteresFigesPourElo = <String, double>{
      for (final b in instantane.bruts) b.numero: b.criteres.elo,
    };
    var eloFigeParNumero = <String, EloFigeT0>{
      for (final e in instantane.eloT0 ?? const <EloFigeT0>[]) e.numero: e,
    };
    String? motifEloNonFige;
    // ★ Les métadonnées de T₀ sont hors empreinte : elles ne sont admises
    //   que si leur scellement est valide (voir `kVersionScellementMetaT0`).
    final bool metaAuthentiques = instantane.metadonneesIntegres == true;
    if (instantane.eloT0 == null) {
      motifEloNonFige = kMotifEloT0NonConserve;
    } else if (!metaAuthentiques) {
      motifEloNonFige = kMotifMetaT0NonScellees;
      eloFigeParNumero = <String, EloFigeT0>{};
    } else {
      for (final p in course.partants) {
        final attendu = criteresFigesPourElo[p.numero];
        if (attendu == null) continue; // numéro absent de l'instantané
        final e = eloFigeParNumero[p.numero];
        if (e == null) {
          motifEloNonFige = kMotifEloT0Partiel;
          break;
        }
        if (p.copyWith(eloRating: e.rating).scoreElo != attendu) {
          motifEloNonFige = kMotifEloT0Incoherent;
          break;
        }
      }
      // Tout ou rien : un ELO de T₀ incomplet ou incohérent n'est utilisé
      // pour AUCUN partant, sinon le champ mêlerait deux états de l'ELO.
      if (motifEloNonFige != null) eloFigeParNumero = <String, EloFigeT0>{};
    }

    // ★ FS-04 (suite) — STATISTIQUES ENTRAÎNEUR : CELLES DE T₀.
    //
    //   Elles viennent du corpus interne, qui s'enrichit entre T₀ et t. Même
    //   règle que pour l'ELO : valeur de T₀ réinjectée si elle est scellée,
    //   complète et cohérente avec le critère figé dans l'empreinte ; sinon
    //   la valeur courante sert, et le résultat le déclare.
    //   ⚠️ Si le PMU annonce un AUTRE entraîneur qu'à T₀, c'est un fait de la
    //      course : la valeur de T₀ n'est pas réinjectée pour ce partant, et
    //      son numéro est rendu dans `entraineursChanges`.
    //   ⚠️ Jockey, hippodrome et terrain viennent des données PMU du partant :
    //      faits admissibles, non figés.
    final criteresFigesEntraineur = <String, double>{
      for (final b in instantane.bruts) b.numero: b.criteres.entraineur,
    };
    var entraineurFigeParNumero = <String, EntraineurFigeT0>{
      for (final e in instantane.entraineursT0 ?? const <EntraineurFigeT0>[])
        e.numero: e,
    };
    String? motifEntraineurNonFige;
    if (instantane.entraineursT0 == null) {
      motifEntraineurNonFige = kMotifEntraineurT0NonConserve;
    } else if (!metaAuthentiques) {
      motifEntraineurNonFige = kMotifMetaT0NonScellees;
    } else {
      for (final p in course.partants) {
        final attendu = criteresFigesEntraineur[p.numero];
        if (attendu == null) continue; // numéro absent de l'instantané
        final e = entraineurFigeParNumero[p.numero];
        if (e == null) {
          motifEntraineurNonFige = kMotifEntraineurT0Partiel;
          break;
        }
        if (p.copyWith(statsEntraineurCsv: e.stats).scoreEntraineur !=
            attendu) {
          motifEntraineurNonFige = kMotifEntraineurT0Incoherent;
          break;
        }
      }
    }
    if (motifEntraineurNonFige != null) {
      entraineurFigeParNumero = <String, EntraineurFigeT0>{};
    }
    final statsEntraineurT0 = <String, String>{};
    final entraineursChanges = <String>[];
    for (final p in course.partants) {
      final e = entraineurFigeParNumero[p.numero];
      if (e == null) continue;
      if (e.entraineur == p.entraineur) {
        statsEntraineurT0[p.numero] = e.stats;
      } else {
        entraineursChanges.add(p.numero);
      }
    }

    final partantsEnrichis = <ZtPartant>[
      for (final p in EloService.instance
          .enrichirAvecElo(course.partants, discipline: course.type))
        p.copyWith(
          // `copyWith(null)` conserve la valeur courante.
          statsEntraineurCsv: statsEntraineurT0[p.numero],
          // `copyWith(null)` conserve la valeur enrichie : sans ELO de T₀
          // admis, l'ELO de production reste en place, sans valeur inventée.
          eloRating: eloFigeParNumero[p.numero]?.rating,
          eloNbCourses: eloFigeParNumero[p.numero]?.nbCourses,
          eloVariationMois: eloFigeParNumero[p.numero]?.variationMois,
          // En rejeu : la valeur FIGÉE, ou la valeur de production si le
          // numéro n'a pas été capturé (on ne remplace pas une absence par un
          // nombre inventé). En actualisation : le fait admissible.
          scoreMouvementCote: mode == ModeControleT0.rejeu
              ? (mouvCoteFige[p.numero] ?? p.scoreMouvementCote)
              : (mouvCoteActuel[p.numero] ?? p.scoreMouvementCote),
          // Champs de SORTIE neutralisés : aucun des quatre n'est lu par
          // `_calculerScoreBrutEtCriteres` (mesuré, cf. en-tête de
          // `analyserCourseAvecBruts`).
          scoreIA: 0.0,
          labelIA: '',
          explicationIA: '',
          rang: 0,
        ),
    ];

    // ★ PC-21 : le texte de la cote de chaque partant RÉELLEMENT passé au
    //   calcul ci-dessous. Relevé sur les objets mêmes que la fonction de
    //   production reçoit : la cote conservée ne peut pas différer de la cote
    //   consommée.
    final cotesConsommees = <String, String>{
      for (final p in partantsEnrichis) p.numero: p.cote,
    };

    // ── 4. Bruts C_i(t) et 19 critères, par la fonction de production.
    final brutT = <String, double>{};
    final criteresT = <String, ScoresCriteres>{};
    for (final p in partantsEnrichis) {
      final (score, sc) = _calculerScoreBrutEtCriteres(
        p,
        course,
        poids: poidsFiges,
        poidsEffectifs: poidsEffectifs,
      );
      brutT[p.numero] = score;
      criteresT[p.numero] = sc;
    }

    // ── 5. Référence B_i : les bruts figés de l'instantané, indexés.
    final brutT0 = <String, double>{
      for (final b in instantane.bruts) b.numero: b.scoreBrut,
    };
    final criteresT0 = <String, ScoresCriteres>{
      for (final b in instantane.bruts) b.numero: b.criteres,
    };

    // ── 6. Champ effectivement contrôlé : l'intersection. Un numéro absent
    //    d'un côté n'a pas de différentiel mesurable ; il n'est ni inventé
    //    ni complété par zéro.
    final numeros = <String>[
      for (final n in brutT.keys)
        if (brutT0.containsKey(n)) n,
    ]..sort();
    if (numeros.isEmpty) {
      return ResultatControleT0(
        mode: mode,
        scores: const <ScoreControleT0>[],
        parametres: figes,
        parametresNormalisation: figes,
        nombrePartants: 0,
        ecartRejeuBruts: 0.0,
        ecartRejeuCriteres: 0.0,
        motif: kMotifControleAucuneCorrespondance,
        // ⚠️ On ne jette pas les admissibilités déjà établies : elles restent
        //    la seule déclaration honnête sur la donnée de cotes disponible,
        //    même si aucun numéro n'est commun avec l'instantané.
        mouvCoteAdmissibilite:
            mode == ModeControleT0.actualisation ? mouvCoteAdmissibilite : null,
      );
    }

    // ── 7. GARDE-FOU L2-5.3 — MESURÉ AVANT TOUTE NORMALISATION, ET ACTIF EN
    //    MODE REJEU UNIQUEMENT.
    //
    //    ⚠️ En mode actualisation, un écart est LÉGITIME : c'est l'objet même
    //       du contrôle que de constater que les faits ont changé. Y appliquer
    //       le garde-fou reviendrait à interdire l'actualisation. Le garde-fou
    //       porte donc sur ce qu'il doit garder : la REPRODUCTIBILITÉ de T₀.
    double ecartBruts = 0.0;
    double ecartCriteres = 0.0;
    String? numeroEcartBruts;
    String? numeroEcartCriteres;
    if (mode == ModeControleT0.rejeu) {
      for (final n in numeros) {
        final d = (brutT[n]! - brutT0[n]!).abs();
        if (d > ecartBruts) {
          ecartBruts = d;
          numeroEcartBruts = n;
        }
        final a = criteresT[n]!;
        final b = criteresT0[n]!;
        // Les 19 critères, dans l'ordre déclaré de `ScoresCriteres`.
        final paires = <(double, double)>[
          (a.forme, b.forme),
          (a.gains, b.gains),
          (a.record, b.record),
          (a.cote, b.cote),
          (a.constance, b.constance),
          (a.victoires, b.victoires),
          (a.discipline, b.discipline),
          (a.distSpec, b.distSpec),
          (a.jockey, b.jockey),
          (a.repos, b.repos),
          (a.hippo, b.hippo),
          (a.entraineur, b.entraineur),
          (a.elo, b.elo),
          (a.terrain, b.terrain),
          (a.divergence, b.divergence),
          (a.poidsRel, b.poidsRel),
          (a.progression, b.progression),
          (a.mouvCote, b.mouvCote),
          (a.placeDepart, b.placeDepart),
        ];
        for (final (x, y) in paires) {
          final dc = (x - y).abs();
          if (dc > ecartCriteres) {
            ecartCriteres = dc;
            numeroEcartCriteres = n;
          }
        }
      }
      if (ecartBruts > kToleranceRejeuT0 || ecartCriteres > kToleranceRejeuT0) {
        throw GardeFouT0Declenche(
          motif: 'rejeu non reproductible a $kToleranceRejeuT0 : '
              'ecartBruts=$ecartBruts, ecartCriteres=$ecartCriteres',
          ecartBruts: ecartBruts,
          ecartCriteres: ecartCriteres,
          numeroEcartBruts: numeroEcartBruts,
          numeroEcartCriteres: numeroEcartCriteres,
        );
      }
    }

    // ── 8. S_i(t) = B_i + [C_i(t) − C_i(t₀)] + λ·E_i(t).
    //    Les trois termes sont conservés SÉPARÉMENT dans `ScoreControleT0`.
    final sScores = <String, double>{};
    final differentiels = <String, double>{};
    final termesLambda = <String, double>{};
    for (final n in numeros) {
      // λ·E_i(t) : E n'est PAS calculé (18 coefficients non démontrés). Le
      // produit est nul parce que λ = 0, ce qui reste vrai quelle que soit
      // une future implémentation de E.
      final termeLambda = kLambdaT0 * kEnergieT0NonCalculee;
      final differentiel = brutT[n]! - brutT0[n]!;
      sScores[n] = brutT0[n]! + differentiel + termeLambda;
      differentiels[n] = differentiel;
      termesLambda[n] = termeLambda;
    }

    // ── 9. Paramètres de normalisation.
    final ParametresFigesT0 normalisation;
    if (mode == ModeControleT0.rejeu) {
      // REJEU : les paramètres de l'instantané, EXCLUSIVEMENT.
      normalisation = figes;
    } else {
      // ACTUALISATION : recalculés sur le VÉRITABLE champ de partants, par la
      // fonction dédiée (aucune formule de normalisation n'est recopiée ici).
      normalisation = deriverParametresDepuisBruts(
        bruts: sScores,
        poidsEffectifs: poidsEffectifs,
        poidsComplets: figes.poidsComplets,
        calibration: figes.calibration,
      );
    }

    // ── 10. Normalisation. Deux cas, et le motif est EXPLICITE quand elle
    //     n'a pas lieu :
    //       • la source déclare `normalisationEffectuee == 0` ⇒ la production
    //         n'a pas normalisé ; le contrôle ne normalise pas non plus, sinon
    //         il contredirait la référence ;
    //       • sinon, le cœur unique `_appliquerNormalisation` applique
    //         EXACTEMENT la formule de production.
    final normalises = Map<String, double>.from(sScores);
    String? motif;
    if (normalisation.normalisationEffectuee == 0) {
      motif =
          normalisation.motifSortie ?? kMotifControleNormalisationNonEffectuee;
    } else {
      final appliquee = _appliquerNormalisation(
        scores: normalises,
        minS: normalisation.minS!,
        maxS: normalisation.maxS!,
        range: normalisation.rangeS!,
        ratioNorme: normalisation.ratioNorme!,
      );
      if (!appliquee) {
        motif = kMotifControleNormalisationNonEffectuee;
      }
    }

    // ── 11. Rangs : même règle de tri que la production (score décroissant),
    //    puis numéro croissant comme départage déterministe.
    // ★ NA-16 (12/12/2026) — DÉPARTAGE DES EX ÆQUO : CELUI DE LA PRODUCTION.
    //
    //   DÉFAUT MESURÉ (`journaux/E10_NA16_SONDE_EX_AEQUO_DART.log`) : à scores
    //   STRICTEMENT égaux (n° 2, 6 et 10), la production classait 2-6-10 et ce
    //   contrôle 10-2-6. Il départageait par `a.compareTo(b)` sur des TEXTES
    //   (« 10 » avant « 2 »), alors que la production trie la liste des
    //   partants dans l'ordre du programme et laisse les ex æquo dans cet
    //   ordre. Conséquence : un rejeu ne reproduisait pas le classement de
    //   T₀, et la persistance y voyait une « évolution » qui n'existait pas.
    //
    //   CORRECTION : à score égal, l'ordre du programme (`course.partants`).
    //   Aucun seuil d'égalité n'est introduit : seuls des scores EXACTEMENT
    //   égaux sont départagés. Le tri de production n'est pas touché.
    //   ⚠️ Limite : `List.sort` de Dart n'est stable que jusqu'à 32 éléments ;
    //      au-delà, l'ordre de production des ex æquo n'est pas garanti.
    final ordreProgramme = <String, int>{
      for (var i = course.partants.length - 1; i >= 0; i--)
        course.partants[i].numero: i,
    };
    final ordre = List<String>.from(numeros)
      ..sort((a, b) {
        final c = normalises[b]!.compareTo(normalises[a]!);
        if (c != 0) return c;
        return ordreProgramme[a]!.compareTo(ordreProgramme[b]!);
      });
    final rangs = <String, int>{
      for (var i = 0; i < ordre.length; i++) ordre[i]: i + 1,
    };

    // ── 12. Assemblage. Aucune valeur n'est recalculée après coup.
    final scores = <ScoreControleT0>[
      for (final n in numeros)
        ScoreControleT0(
          numero: n,
          brutT0: brutT0[n]!,
          brutT: brutT[n]!,
          differentiel: differentiels[n]!,
          termeLambda: termesLambda[n]!,
          scoreS: sScores[n]!,
          scoreNormalise: (normalises[n] ?? 0.0).clamp(0.0, 100.0),
          rang: rangs[n]!,
        ),
    ];

    // ── 13. Sorties dérivées, toutes produites par les CŒURS UNIQUES de la
    //    production, jamais par une copie :
    //      • la confiance utilise la calibration FIGÉE (T7) ;
    //      • le libellé utilise `_determinerLabel`, dont les seuils sont
    //        CODÉS EN DUR — donc insensibles à `ia_seuils_v1` (T8).
    final parRang = List<ScoreControleT0>.from(scores)
      ..sort((a, b) => a.rang.compareTo(b.rang));
    final confiance = _calculerConfiance(
      scoresTries:
          parRang.map((s) => s.scoreNormalise).toList(growable: false),
      calibration: figes.calibration,
    );
    final libelleRang1 = parRang.isEmpty
        ? null
        : _determinerLabel(
            parRang.first.rang,
            parRang.first.scoreNormalise,
            0,
            scores.length,
          );

    return ResultatControleT0(
      mode: mode,
      scores: scores,
      parametres: figes,
      parametresNormalisation: normalisation,
      nombrePartants: numeros.length,
      ecartRejeuBruts: ecartBruts,
      ecartRejeuCriteres: ecartCriteres,
      confiance: confiance,
      libelleRang1: libelleRang1,
      motif: motif,
      // ARB-51 : la déclaration d'admissibilité voyage AVEC le résultat, sinon
      // elle serait invérifiable de l'extérieur. `null` en rejeu (aucune
      // donnée postérieure à t₀ n'a été lue).
      mouvCoteAdmissibilite:
          mode == ModeControleT0.actualisation ? mouvCoteAdmissibilite : null,
      motifEloNonFige: motifEloNonFige,
      motifEntraineurNonFige: motifEntraineurNonFige,
      entraineursChanges: List<String>.unmodifiable(entraineursChanges),
      cotesConsommees: <String, String>{
        for (final n in numeros) n: cotesConsommees[n] ?? '',
      },
    );
  }

  // ══════════════════════════════════════════════════════════════════
  // NORMALISATION MIN/MAX — ★ v9.90 : méthode extraite (était dupliquée)
  // ★ v9.92 POINT 6 : ratio dynamique selon le nombre de partants
  //
  // Petit champ (≤6)  : 40% normalisé + 60% brut
  //   → la normalisation amplifierait trop de petits écarts
  // Champ moyen (7-12): 60% normalisé + 40% brut (comportement précédent)
  // Grand champ (13+) : 75% normalisé + 25% brut
  //   → beaucoup de partants = les écarts bruts sont moins lisibles
  // ══════════════════════════════════════════════════════════════════
  static void _normaliserScores(Map<String, double> scores) {
    final vals = scores.values.toList();
    if (vals.length < 3) return;
    final minS  = vals.reduce((a, b) => a < b ? a : b);
    final maxS  = vals.reduce((a, b) => a > b ? a : b);
    final range = maxS - minS;
    if (range <= 1.0) return;

    // ★ v9.92 : ratio dynamique
    final n = vals.length;
    final ratioNorme = n <= 6 ? 0.40 : n <= 12 ? 0.60 : 0.75;

    // ★ CHANTIER 56 / LOT 2 / É5 : le corps est extrait vers le CŒUR UNIQUE
    //   `_appliquerNormalisation`. Ce n'est PAS une modification de formule :
    //   les trois conditions de sortie ci-dessus sont conservées à
    //   l'IDENTIQUE et le calcul délégué est le même, ligne pour ligne. La
    //   seule différence est qu'il est désormais partagé avec le contrôle à
    //   paramètres figés, qui sinon aurait dû en recopier la formule — ce que
    //   la consigne É5 interdit explicitement.
    _appliquerNormalisation(
      scores: scores,
      minS: minS,
      maxS: maxS,
      range: range,
      ratioNorme: ratioNorme,
    );
  }

  /// Cœur UNIQUE de la normalisation min/max.
  ///
  /// ⚠️ C'est la SEULE implémentation de la formule dans le fichier. Elle est
  ///    appelée par `_normaliserScores` (production, paramètres recalculés) et
  ///    par `controlerCourseT0` (contrôle, paramètres FIGÉS). Aucune des deux
  ///    n'en possède une copie, donc une évolution future de la formule se
  ///    propage aux deux — ce qui rend la référence T₀ vulnérable de façon
  ///    DÉTECTABLE : le garde-fou L2-5.3 du rejeu lèvera.
  ///
  /// Rend `true` si la normalisation a été appliquée, `false` si elle a été
  /// refusée par l'une des deux gardes (moins de 3 scores, ou amplitude
  /// insuffisante). ⚠️ Le refus n'est PAS un succès silencieux : l'appelant
  /// doit le déclarer.
  static bool _appliquerNormalisation({
    required Map<String, double> scores,
    required double minS,
    required double maxS,
    required double range,
    required double ratioNorme,
  }) {
    if (scores.length < 3) return false;
    if (range <= 1.0) return false;

    final ratioBrut = 1.0 - ratioNorme;

    for (final k in scores.keys) {
      final brut  = scores[k]!;
      final norme = ((brut - minS) / range * 100.0).clamp(0.0, 100.0);
      scores[k]   = norme * ratioNorme + brut * ratioBrut;
    }
    return true;
  }

  // ══════════════════════════════════════════════════════════════════
  // CALCUL DU SCORE BRUT — v9.93 (19 critères)
  // ══════════════════════════════════════════════════════════════════
  static (double, ScoresCriteres) _calculerScoreBrutEtCriteres(
      ZtPartant p, ZtCourse course,
      {IaPoidsAdaptatifs? poids, Map<String, double>? poidsEffectifs}) {

    // ★ LOT 22/12/2026 — LE REPLI NE SERT PLUS LA TABLE BRUTE Σ = 1,26.
    //
    //   CE QUI ÉTAIT ÉCRIT ICI, ET POURQUOI C'ÉTAIT UN DÉFAUT D'INTÉGRATION.
    //   `[MESURÉ]` — ce repli rendait `IaPoidsAdaptatifs.defaut()`, c'est-à-dire
    //   la RÉFÉRENCE BRUTE HISTORIQUE (Σ = 1,26). Le commentaire d'alors le
    //   justifiait en affirmant que « les TROIS producteurs passent tous
    //   `poids: poidsGlobaux`, donc `w` n'est JAMAIS `defaut()` en production ».
    //   L'affirmation était exacte pour les trois appelants d'alors, mais elle
    //   ne protégeait rien : un quatrième appelant, un appel de test, ou une
    //   évolution future aurait reçu — sans erreur ni trace — une table dont la
    //   somme vaut 1,26 pour un calcul dont tous les autres chemins supposent
    //   Σ = 1,00 (`poidsInitiauxV6()` depuis la projection V6). Le score brut
    //   aurait alors été surévalué de 26 %, et la note aurait changé de
    //   GRANDEUR, pas seulement de valeur.
    //
    //   CE QUI EST FAIT. Le repli appelle désormais la SOURCE CANONIQUE UNIQUE
    //   des poids initiaux, `IaMemoryService.poidsInitiauxV6()`, celle que le
    //   service sert sur une installation vierge et celle qu'emploient le
    //   classement, le calcul décisionnel et la remise à zéro. Il n'y a donc
    //   plus qu'UN SEUL état initial possible dans tout le moteur.
    //
    //   ⚠️ `IaPoidsAdaptatifs.defaut()` N'EST PAS SUPPRIMÉ NI MODIFIÉ : il reste
    //      la référence BRUTE documentée (Σ = 1,26), utilisée par la migration
    //      des états vierges historiques (`_reconcilierEtatV6`) et par les
    //      épreuves qui vérifient son contrat. C'est son emploi comme POIDS DE
    //      CALCUL qui disparaît, pas son existence.
    //
    //   ⚠️ AUCUN CALCUL N'EST MODIFIÉ : les 19 critères, les 19 pondérations,
    //      la normalisation, l'ordre et les arrondis sont intacts. Seule la
    //      valeur de repli — jamais atteinte en production — change de source.
    final w  = poids ?? IaMemoryService.poidsInitiauxV6();
    final pe = poidsEffectifs ?? {
      'forme': w.forme, 'gains': w.gains, 'record': w.record,
      'cote': w.cote, 'constance': w.constance,
      'victoires': w.victoires, 'discipline': w.discipline,
      'distSpec': w.distSpec, 'jockey': w.jockey,
      'repos': w.repos, 'hippo': w.hippo,
    };

    // ── A. FORME RÉCENTE — ★ v8.0 : utilise scoreFormeLong (12 courses + tendance)
    final scoreForme = p.scoreFormeLong;

    // ── B. GAINS CARRIÈRE
    final scoreGains = _scoreGains(p.gains, course);

    // ── C. RECORD / TEMPS
    final scoreRecord = _scoreRecord(p.record, course);

    // ── D. COTE MARCHÉ
    final scoreCote = _scoreCote(p.cote);

    // ── E. CONSTANCE / RÉGULARITÉ
    final scoreConstance = _scoreConstance(p.musique);

    // ── F. VICTOIRES RÉCENTES
    final scoreVictoires = (p.nbVictoiresRecentes * 22.0).clamp(0.0, 100.0);

    // ── G. DISCIPLINE
    final scoreDiscipline = _scoreDisciplineCompatibilite(p, course);

    // ── H. DISTANCE SPÉCIALITÉ
    final scoreDistSpec = _scoreDistanceSpecialite(p, course);

    // ── I. JOCKEY / DRIVER
    final scoreJockey = _scoreJockey(p);

    // ── J. FRAÎCHEUR PHYSIQUE
    final scoreRepos = p.scoreRepos;

    // ── K. HIPPODROME
    final scoreHippo = p.scoreHippodrome;

    // ★ v8.0 ── L. ENTRAÎNEUR (nouveau, 4%)
    final scoreEntraineur = p.scoreEntraineur;

    // ★ v8.0 ── M. SCORE ELO DYNAMIQUE (nouveau, 5%)
    // Neutre (50) si pas de données ELO
    final scoreElo = p.scoreElo;

    // ★ v9.0 ── N. SCORE TERRAIN ──────────────────────────────────────
    // Perf du cheval sur le type de terrain de la course
    final scoreTerrain = p.scoreTerrain(course.piste);

    // ★ v9.0 ── O. DIVERGENCE FORME/COTE (coup préparé) ───────────────
    // Bonus si cheval sous-coté par rapport à sa forme réelle
    final scoreDivergence = p.scoreDivergenceFormeCote;

    // ★ v9.0 ── P. POIDS PORTÉ RELATIF ───────────────────────────────
    // Ne s'applique qu'au galop (plat + obstacles)
    //
    // ★ AUDIT 24/12 — BLOC 1, famille « catégorie silencieusement exclue ».
    //
    //   ── CE QUI ÉTAIT FAUX (erreur de RECONNAISSANCE, pas de formule) ────
    //   La classification métier est : Galop = Plat ∪ Obstacle, avec
    //   Obstacle = Haies ∪ Steeple-chase ∪ Cross. Or `_pmuDisciplineToZt`
    //   (zone_turf_service.dart:3227) produit SIX libellés, dont « Cross »
    //   et « Steeple Chase ». Le test sur 'steeple' couvrait « Steeple
    //   Chase » ; « Cross » n'était reconnu par AUCUNE branche : la course
    //   recevait `scorePoids = 50.0` (neutre) alors qu'elle est du galop.
    //
    //   ── CE QUI N'EST PAS TOUCHÉ ────────────────────────────────────────
    //   · la FORMULE `scorePoids` (barème delta → 85/73/62/50/38/27/15) ;
    //   · le poids `poidsRel` (0,03) et la table effective V6 ;
    //   · la neutralité hors galop (50.0) et le cas Trot.
    //   Seule l'appartenance au galop est corrigée, par UN prédicat unique
    //   (avant : deux copies divergentes de la même liste).
    final isGalopCourse = estDisciplineGalop(course.type);
    final poidsMoyen = isGalopCourse && course.partants.isNotEmpty
        ? course.partants
              .where((pp) => pp.poids > 0)
              .map((pp) => pp.poids)
              .fold(0.0, (a, b) => a + b) /
            course.partants.where((pp) => pp.poids > 0).length.clamp(1, 999)
        : 0.0;
    final scorePoids = isGalopCourse ? p.scorePoids(poidsMoyen) : 50.0;

    // ★ v9.0 ── Q. PROGRESSION DE CARRIÈRE ───────────────────────────
    final scoreProgression = p.scoreProgression;

    // ★ v9.92 ── R. MOUVEMENT DE COTE (signal argent informé) ─────────
    // Dans la fenêtre 30 min → score basé sur le mouvement réel
    // Hors fenêtre → score neutre 50 (critère inactif)
    // ⚠️ Cette ligne est CONSERVÉE (garde structurelle N7) : elle nomme la
    //    valeur BRUTE, publiée sur le partant (`scoreMouvementCote`) et sa
    //    provenance. C'est la NOTE entrant dans les calculs qui porte la
    //    valeur effectivement utilisée (voir `mouvCote:` plus bas).
    // ignore: unused_local_variable
    final scoreMouvCote = p.scoreMouvementCote; // 0-100, 50 = neutre/hors fenêtre

    // ★ AUDIT 25/12/2026 — ARBITRAGE A14 §3 : LA VALEUR BRUTE NE DOIT PAS
    //   INFLUENCER UNE ANALYSE POUR LAQUELLE ELLE EST INADMISSIBLE.
    //
    //   DÉFAUT MESURÉ (`zz_a14_residuel_probe_test.dart`, SONDE 5) : cette
    //   ligne lisait `p.scoreMouvementCote` sans regarder la provenance. Une
    //   preuve acquise APRÈS le verrou T−10 — donc déclarée
    //   `temporellementInadmissible` par `_origineMouvementR` — entrait dans le
    //   composite EXACTEMENT comme une observation admissible : mesuré
    //   `scoresBrutsV6` 61,94212097024857 pour 90,0 inadmissible, identique au
    //   90,0 `observee`, contre 61,733179255016736 pour le neutre.
    //
    //   ⇒ La valeur EFFECTIVEMENT UTILISÉE est `scoreMouvementCoteUtilise` :
    //     la valeur brute pour toute provenance, SAUF
    //     `temporellementInadmissible`, neutralisée à 50,0 (valeur neutre du
    //     contrat historique, déjà employée par `mouvCoteAdmissibleOuNeutre`
    //     d'ARB-51).
    //
    //   ⚠️ `scoreMouvCote` reste la valeur BRUTE, conservée pour la traçabilité
    //      et restituée telle quelle dans `ScoresCriteres.mouvCote` : c'est la
    //      CONTRIBUTION AU CALCUL qui est neutralisée, pas la mesure.
    //   ⚠️ AUCUNE FORMULE N'EST TOUCHÉE : ni le barème, ni le poids, ni le
    //      composite, ni la normalisation. Seule l'admissibilité décide de la
    //      participation de la donnée.
    final scoreMouvCoteUtilise = p.scoreMouvementCoteUtilise;

    // ★ v9.93 ── S. PLACE AU DÉPART / CORDE ───────────────────────────
    // En Trot sur longues distances : positions 1-6 favorisées.
    // En Galop sur petites pistes : positions centrales favorisées.
    // Neutre (50) si discipline non concernée ou données manquantes.
    final scorePlaceDepart = _scorePlaceDepart(
        p.placeDepartInt, course.partants.length,
        course.type, course.distance);

    // ── PONDÉRATION TOTALE — 19 critères ★ v9.93
    final wEntr       = pe['entraineur']  ?? w.getPoids('entraineur');
    final wElo        = pe['elo']         ?? w.getPoids('elo');
    final wTerr       = pe['terrain']     ?? w.getPoids('terrain');
    final wDiv        = pe['divergence']  ?? w.getPoids('divergence');
    final wPoid       = pe['poidsRel']    ?? w.getPoids('poidsRel');
    final wProg       = pe['progression'] ?? w.getPoids('progression');
    final wMouvCote   = pe['mouvCote']    ?? w.getPoids('mouvCote');
    final wPlaceDepart= pe['placeDepart'] ?? w.getPoids('placeDepart'); // ★ v9.93

    // ── Poids fallback — 19 critères.
    //
    // ★ BL1-A19 — CE COMMENTAIRE AFFIRMAIT « somme ≈ 1.00 » : FAUX, MESURÉ.
    //   Il a ensuite été corrigé en « 1,10 », CE QUI ÉTAIT ENCORE FAUX.
    //   Voici la mesure RÉELLE, instrumentée sur les 19 coefficients.
    //
    //   MESURE 1 — AUCUN repli n'est atteint en production.
    //     • Les trois producteurs (`analyserCourse`, `extraireScoresCriteres`,
    //       `analyserCourseAvecCriteres`) passent TOUS `poidsEffectifs`, donc
    //       `pe` n'est jamais le `Map` de 11 clés ci-dessus : les 7 littéraux
    //       `?? 0.21` … `?? 0.02` sont INATTEIGNABLES (mesuré : 0 / 7).
    //     • `pe` contient les 19 clés (`poidsEffectifsPourDiscipline` complète
    //       les 12 enrichis), donc les 8 ternaires `wX > 0 ? wX : plancher`
    //       retournent TOUJOURS `wX`, jamais le plancher (mesuré : 0 / 8).
    //     • Somme des 19 coefficients effectifs = 1,2600000000, exactement la
    //       somme brute des poids de `IaPoidsAdaptatifs.defaut()`.
    //
    //   MESURE 2 — ce que donneraient les replis s'ils étaient atteints.
    //       littéraux  0,21+0,10+0,08+0,06+0,08+0,04+0,02 = 0,59
    //     + 4 poids lus sur `w` (distSpec 0,08 + jockey 0,07 + repos 0,03
    //       + hippo 0,04)                                = 0,22
    //     + 8 planchers RÉELS 0,04+0,05+0,05+0,04+0,03+0,03+0,06+0,03 = 0,33
    //     → 1,14. (Le commentaire précédent annonçait 0,29 puis 1,10 : deux
    //       planchers étaient recopiés faux — `entraineur` vaut 0,04 et non
    //       0,03 ; `poidsRel` et `progression` valent 0,03 et non 0,02.)
    //     Ce chiffre de 1,14 est DONC THÉORIQUE : il ne décrit aucun chemin
    //     réellement exécuté. Il est conservé ici pour mémoire.
    //
    //   ⚠️ CONSÉQUENCE RÉELLE, ET ELLE EST MESURÉE : ce chemin ne normalise
    //      PAS. Tant que l'IA n'a jamais appris, la somme vaut 1,26 et un
    //      score composite peut donc dépasser la plage 0–100 des entrées.
    //      Sur une course de 8 partants mesurée : scores publics
    //      98,21 | 93,31 | 85,49 | 68,66 | 61,49 | 56,57 | 43,50 | 35,54
    //      avec un état vierge, contre
    //      90,67 | 87,73 | 77,88 | 61,45 | 54,37 | 49,21 | 36,17 | 28,54
    //      après `clamp()` (somme 1,00) — soit +7 pt environ par cheval.
    //      L'ORDRE, lui, est identique (mesuré). Ce sont donc les SEUILS
    //      ABSOLUS (`seuilSimpleGagnant` 80, `seuilCoupleGagnant` 75…) qui
    //      sont franchis plus facilement tant que l'IA n'a pas appris.
    //
    //   ⚠️ AUCUNE VALEUR N'EST MODIFIÉE : c'est une correction documentaire.
    //      Normaliser ici changerait la formule des 19 critères (BL1-A04/A06 —
    //      DÉCISION UTILISATEUR INDISPENSABLE).
    final score = scoreForme      * (pe['forme']      ?? 0.21)
                + scoreGains      * (pe['gains']      ?? 0.10)
                + scoreRecord     * (pe['record']     ?? 0.08)
                + scoreCote       * (pe['cote']       ?? 0.06)
                + scoreConstance  * (pe['constance']  ?? 0.08)
                + scoreVictoires  * (pe['victoires']  ?? 0.04)
                + scoreDiscipline * (pe['discipline'] ?? 0.02)
                + scoreDistSpec   * (pe['distSpec']   ?? w.distSpec)
                + scoreJockey     * (pe['jockey']     ?? w.jockey)
                + scoreRepos      * (pe['repos']      ?? w.repos)
                + scoreHippo      * (pe['hippo']      ?? w.hippo)
                + scoreEntraineur * (wEntr       > 0 ? wEntr       : 0.03)
                + scoreElo        * (wElo        > 0 ? wElo        : 0.04)
                + scoreTerrain    * (wTerr       > 0 ? wTerr       : 0.05)
                + scoreDivergence * (wDiv        > 0 ? wDiv        : 0.04)
                + scorePoids      * (wPoid       > 0 ? wPoid       : 0.02)
                + scoreProgression* (wProg       > 0 ? wProg       : 0.02)
                // ★ ARBITRAGE A14 §3 (25/12/2026) : la contribution lit
                //   `scoreMouvCoteUtilise`, la valeur EFFECTIVEMENT utilisée
                //   (valeur brute sauf `temporellementInadmissible` → 50,0).
                //   `scoreMouvCote` — la valeur BRUTE — reste publiée telle
                //   quelle dans `ScoresCriteres.mouvCote` ci-dessous.
                + scoreMouvCoteUtilise * (wMouvCote   > 0 ? wMouvCote   : 0.06)
                + scorePlaceDepart* (wPlaceDepart> 0 ? wPlaceDepart: 0.03); // ★ v9.93

    final criteres = ScoresCriteres(
      forme:       scoreForme,
      gains:       scoreGains,
      record:      scoreRecord,
      cote:        scoreCote,
      constance:   scoreConstance,
      victoires:   scoreVictoires,
      discipline:  scoreDiscipline,
      distSpec:    scoreDistSpec,
      jockey:      scoreJockey,
      repos:       scoreRepos,
      hippo:       scoreHippo,
      entraineur:  scoreEntraineur,
      elo:         scoreElo,
      terrain:     scoreTerrain,
      divergence:  scoreDivergence,
      poidsRel:    scorePoids,
      progression: scoreProgression,
      // ★ ARBITRAGE A14 §3 (25/12/2026) — LA NOTE QUI ENTRE DANS LES CALCULS
      //   PORTE LA VALEUR EFFECTIVEMENT UTILISÉE, PAS LA VALEUR BRUTE.
      //
      //   DÉFAUT MESURÉ (`zz_a14_residuel_probe_test.dart`, SONDE 5, puis
      //   témoin N1/N6 du 25/12/2026) : neutraliser la seule contribution du
      //   composite ne suffisait PAS. `scoresBrutsV6` — la chaîne D4 — n'utilise
      //   PAS le composite : elle relit les 19 notes et applique Σ w·note
      //   (`score_brut_v6.dart:181`). `ScoresCriteres.mouvCote` portant encore la
      //   valeur brute, un 90,0 `temporellementInadmissible` pesait de nouveau
      //   EXACTEMENT comme un 90,0 `observee` : mesuré 61,94212097024857 contre
      //   61,733179255016736 pour le neutre. La neutralisation n'atteignait donc
      //   pas le calcul « concerné ».
      //
      //   `ScoresCriteres` est la table des NOTES ENTRANT DANS LES CALCULS
      //   (composite ET Σ w·note) : c'est la valeur utilisée qui y figure. La
      //   MESURE brute n'est pas perdue pour autant — elle reste sur le partant
      //   (`ZtPartant.scoreMouvementCote`) avec sa provenance
      //   (`disponibiliteMouvementR`), qui sont les deux canaux de traçabilité.
      //
      //   ⚠️ Aucune formule n'est touchée : ni barème, ni poids, ni Σ w·note,
      //      ni les sept seuils D4. Est décidé ce qui PARTICIPE au calcul.
      mouvCote:    scoreMouvCoteUtilise,
      placeDepart: scorePlaceDepart, // ★ v9.93
    );

    return (score, criteres);
  }

  // ══════════════════════════════════════════════════════════════════
  // CRITÈRES INDIVIDUELS — inchangés sauf _scoreMusiqueRecente (supprimé,
  // remplacé par p.scoreFormeLong dans le partant)
  // ══════════════════════════════════════════════════════════════════

  // ★ ARB-A5 — CE QUE MESURE RÉELLEMENT LE CRITÈRE « discipline ».
  //
  //  Il NE mesure PAS une aptitude à la discipline : il ne lit ni la
  //  discipline d'origine du cheval, ni ses résultats dans cette discipline.
  //  Il lit `p.recordEnSecondes` (temps TOTAL, cf. `zone_turf_service.dart`
  //  qui convertit les ms/km en chrono sur cette distance). Distance divisée
  //  par le chrono de toute la course, c'est une VITESSE en m/s, seuillée à
  //  9 / 10,5 / 12 puis modulée par la catégorie de course.
  //
  //  MESURÉ (arbitrage ARB-A5, `20_variantes_criteres.log`) :
  //   · vitesse minimale observée 9,4 m/s ; 99,4 % des records dépassent 12
  //     ⇒ le palier maximal (85) est presque TOUJOURS atteint ;
  //   · le modulateur de catégorie est COMMUN À TOUTE LA COURSE ⇒ dans une
  //     course, ce critère vaut une CONSTANTE si le cheval a un record,
  //     50 sinon ;
  //   · concordance 0,514 [0,506 ; 0,521] — identique à celle de
  //     l'indicatrice « un record existe » (0,513). **Le critère EST cette
  //     indicatrice.**
  //
  //  ⚠️ NE PAS « CORRIGER » EN AJOUTANT DES PALIERS : ce serait recréer le
  //     critère C (record), déjà présent et plus lourd (12 %). L'arbitrage
  //     retient l'option (a) : garder en le décrivant correctement.
  //     Neutraliser redistribuerait 1,7 % de poids sans gain démontré
  //     (Δ log-loss −0,0001 [−0,0009 ; +0,0007]).
  //  ⚠️ Le critère jumeau H (`_scoreDistanceSpecialite`) n'est PAS une copie
  //     de la forme dans le chemin réel : à forme et constance données,
  //     z = +7,5. Il n'est pas modifié.
  static double _scoreDisciplineCompatibilite(ZtPartant p, ZtCourse course) {
    final recSecondes = p.recordEnSecondes;
    if (!recSecondes.isFinite || recSecondes <= 0 || recSecondes >= 9999) return 50.0;
    final distStr = course.distance.replaceAll(RegExp(r'[^\d]'), '');
    final dist    = int.tryParse(distStr) ?? 0;
    if (dist == 0) return 50.0;
    final vitesse = dist / recSecondes;

    double score;
    if (vitesse >= 12.0) {
      score = 85.0;
    } else if (vitesse >= 10.5) {
      score = 70.0;
    }
    else if (vitesse >= 9.0) {
      score = 55.0;
    }
    else {
      score = 40.0;
    }

    // ★ v9.93 POINT 2 : Ajustement selon la catégorie de course
    // Un cheval habitué aux courses de "Conditions" peut être déstabilisé
    // en "Handicap" où les poids sont redistribués selon le palmarès.
    // En "Réclamer" (claiming), les chevaux sont souvent en fin de cycle.
    final cat = course.categorie.toLowerCase();
    if (cat.contains('handicap')) {
      // En Handicap : les poids sont équilibrés → réduction de l'avantage vitesse
      score = (score * 0.92).clamp(0.0, 100.0);
    } else if (cat.contains('reclam') || cat.contains('claim')) {
      // Course réclameur : signal négatif sur la qualité du champ
      score = (score * 0.88).clamp(0.0, 100.0);
    } else if (cat.contains('condition') || cat.contains('listed') ||
               cat.contains('groupe') || cat.contains('group')) {
      // Course de conditions ou de Groupe : champ plus fort → signal positif
      // si le cheval est compétitif (score déjà élevé)
      if (score >= 70) score = (score * 1.06).clamp(0.0, 100.0);
    }

    return score;
  }

  static double _scoreDistanceSpecialite(ZtPartant p, ZtCourse course) {
    final distStr   = course.distance.replaceAll(RegExp(r'[^\d]'), '');
    final distCourse = int.tryParse(distStr) ?? 0;
    if (p.musiqueDistanceSpecifique.isNotEmpty && distCourse > 0) {
      final entries = p.musiqueDistanceSpecifique.split(',');
      final musiquesDist = <String>[];
      for (final entry in entries) {
        final parts = entry.split(':');
        if (parts.length == 2) {
          final dist = int.tryParse(parts[0]) ?? 0;
          if (dist > 0 && (dist - distCourse).abs() <= 100) {
            musiquesDist.add(parts[1]);
          }
        }
      }
      if (musiquesDist.isNotEmpty) return p.scoreFormeDistanceSpecifique;
    }
    if (distCourse > 0 && p.recordEnSecondes > 0 && p.recordEnSecondes < 9999) {
      final vitesse    = distCourse / p.recordEnSecondes;
      // ★ AUDIT 24/12 — même correctif de RECONNAISSANCE que le critère P
      //   (voir `estDisciplineGalop`). Le seuil de vitesse (13,0 galop /
      //   8,5 trot) est INCHANGÉ ; seule l'appartenance au galop l'est.
      final isGalop    = estDisciplineGalop(course.type);
      final vitesseMin = isGalop ? 13.0 : 8.5;
      if (vitesse >= vitesseMin) return (p.scoreForme * 1.15).clamp(0.0, 100.0);
    }
    return p.scoreForme * 0.90;
  }

  static double _scoreJockey(ZtPartant p) {
    final tauxVic = p.jockeyTauxVictoire;
    final tauxPlc = p.jockeyTauxPlace;
    if (tauxVic < 0) return 50.0;
    double score = 0.0;
    if (tauxVic >= 22) {
      score += 60.0;
    } else if (tauxVic >= 18) {
      score += 52.0;
    }
    else if (tauxVic >= 15) {
      score += 44.0;
    }
    else if (tauxVic >= 12) {
      score += 37.0;
    }
    else if (tauxVic >= 10) {
      score += 30.0;
    }
    else if (tauxVic >= 7) {
      score += 22.0;
    }
    else {
      score += 14.0;
    }
    if (tauxPlc >= 50) {
      score += 40.0;
    } else if (tauxPlc >= 42) {
      score += 33.0;
    }
    else if (tauxPlc >= 35) {
      score += 27.0;
    }
    else if (tauxPlc >= 28) {
      score += 20.0;
    }
    else {
      score += 12.0;
    }
    return score.clamp(0.0, 100.0);
  }

  static double _scoreGains(String gains, ZtCourse course) {
    final gainsCourse = course.partants
        .map((p) => p.gainsInt).where((g) => g > 0).toList();
    if (gainsCourse.isEmpty) return 50.0;
    final maxGains = gainsCourse.reduce((a, b) => a > b ? a : b);
    final myGains  = _parseGains(gains);
    if (maxGains == 0) return 50.0;
    return ((myGains / maxGains) * 100.0).clamp(0.0, 100.0);
  }

  static int _parseGains(String gains) {
    final cleaned = gains.replaceAll(RegExp(r'[^\d]'), '');
    return int.tryParse(cleaned) ?? 0;
  }

  static double _scoreRecord(String record, ZtCourse course) {
    if (record.isEmpty) return 50.0;
    final records = course.partants
        .map((p) => p.recordEnSecondes).where((r) => r.isFinite && r > 0 && r < 9999.0).toList();
    if (records.isEmpty) return 50.0;
    final myRecord    = _parseRecord(record);
    if (!myRecord.isFinite || myRecord <= 0 || myRecord >= 9999.0) return 50.0;
    final bestRecord  = records.reduce((a, b) => a < b ? a : b);
    final worstRecord = records.reduce((a, b) => a > b ? a : b);
    final range       = worstRecord - bestRecord;
    if (range == 0) return 50.0;
    return ((worstRecord - myRecord) / range * 100).clamp(0.0, 100.0);
  }

  static double _parseRecord(String record) {
    // ★ v9.92 : dixièmes de seconde Trot ("1'15"4 ou 1'154)
    final m = RegExp(r"(\d+)'(\d{2})(?:[\x22\x27]?(\d))?").firstMatch(record);
    if (m == null) return 9999.0;
    final minutes  = double.parse(m.group(1)!);
    final secondes = double.parse(m.group(2)!);
    final dixieme  = m.group(3) != null ? double.parse(m.group(3)!) / 10.0 : 0.0;
    return minutes * 60 + secondes + dixieme;
  }

  static double _scoreCote(String cote) {
    if (cote.isEmpty) return 50.0;
    final c = double.tryParse(cote.trim().replaceAll(',', '.'));
    if (c == null || !c.isFinite || c <= 0) return 50.0;
    return (95.0 - 28.0 * math.log(c.clamp(1.0, 999.0))).clamp(10.0, 95.0);
  }

  /// Constance / régularité sur les 6 dernières sorties.
  ///
  /// ★★ §3.2 (15/12/2026) — RACCORDEMENT AU DÉCODEUR V-M3.
  ///
  ///   DÉFAUT MESURÉ. Cette fonction lisait la musique par le RegExp local de
  ///   `_extrairePositions`, c'est-à-dire la lecture v9.92 que V-M3 a corrigée
  ///   et que la production n'utilise PLUS depuis ARB-A7 (14/12/2026) :
  ///     · seuls les suffixes `a` `m` `h` `p` étaient vus → une performance
  ///       d'obstacle (`3s`, `2c`, `4o`) ne produisait AUCUN jeton ;
  ///     · le jeton `0` (« arrivé au-delà de la 9ᵉ place ») était IGNORÉ, donc
  ///       une course réellement courue et perdue disparaissait du calcul ;
  ///     · seuls `A` `D` `B` étaient des incidents — `T` (tombé) et `R`
  ///       (rétrogradé) passaient inaperçus.
  ///   Conséquence chiffrée sur les corpus réels (`derives_v6/02_constance_vm3.log`) :
  ///     31,11 % des 56 381 notes de constance changent, écart moyen −12,35 pt,
  ///     avec 13 441 hausses et 14 572 baisses. Ce n'était donc pas un détail.
  ///
  ///   CORRECTION. La lecture est déléguée à `ZtPartant.positionsMusiquePourControle`,
  ///   qui est la SEULE implémentation de V-M3 en production. Aucun second
  ///   décodeur n'est écrit ici : un seul chemin de lecture subsiste.
  ///
  ///   ⚠️ LA FORMULE N'EST PAS MODIFIÉE. Seuls les jetons lus changent. Le
  ///      contrat `top5 × 60 + top3 × 40 − pénalité × 30`, borné à [0 ; 100],
  ///      reste identique au caractère près.
  ///   ⚠️ Le jeton `0` arrive désormais en position 10 : il ne compte ni dans
  ///      `top5` ni dans `top3`, et n'est pas une pénalité. C'est exactement ce
  ///      que fait `scoreFormeLong`, donc les deux notes cessent de diverger
  ///      sur la lecture.
  ///   ⚠️ Un incident (99) reste une pénalité, comme avant. `T` et `R` en
  ///      ajoutent deux causes, ce qui est la correction voulue.
  static double _scoreConstance(String musique) {
    if (musique.isEmpty) return 25.0;
    // ★ §3.2 — lecture V-M3, source unique (`zt_models.dart`).
    final positions = ZtPartant.positionsMusiquePourControle(musique);
    if (positions.isEmpty) return 25.0;
    final recent = positions.take(6).toList();
    int top5Count = 0; int top3Count = 0; int abandonCount = 0;
    for (final pos in recent) {
      if (pos == 99) { abandonCount++; continue; }
      if (pos <= 5) top5Count++;
      if (pos <= 3) top3Count++;
    }
    final ratioTop5   = top5Count    / recent.length;
    final ratioTop3   = top3Count    / recent.length;
    final ratioAbandon = abandonCount / recent.length;
    return ((ratioTop5 * 60.0 + ratioTop3 * 40.0) - ratioAbandon * 30.0)
        .clamp(0.0, 100.0);
  }

  // ══════════════════════════════════════════════════════════════════
  // LABELS ET EXPLICATIONS — inchangés + ajouts v8.0
  // ══════════════════════════════════════════════════════════════════

  static String _determinerLabel(int rang, double score, int index, int total) {
    // ★ v9.2 : seuils +5 pts après normalisation min/max
    if (rang == 1 && score >= 75) return '🥇 FAVORI IA';
    if (rang == 1 && score >= 52) return '⭐ SÉLECTION IA';
    if (rang == 1)                return '🎯 CHOIX IA';
    if (rang == 2)                return '🥈 2ème choix';
    if (rang == 3)                return '🥉 3ème choix';
    if (rang <= 5)                return '✅ À surveiller';
    if (rang > total - 2)         return '⚠️ Outsider';
    return '📊 Dans le lot';
  }

  static String _genererExplication(ZtPartant p, int rang, double score, ZtCourse course) {
    final raisons = <String>[];

    // Forme (v8.0 : avec tendance)
    final scoreForme = p.scoreFormeLong;
    if (scoreForme >= 75) {
      final tendance = p.tendanceLabel;
      raisons.add('Excellente forme récente $tendance');
    } else if (scoreForme >= 55) {
      raisons.add('Bonne forme (${_resumeMusique(p.musique)})');
    } else if (scoreForme <= 25) {
      raisons.add('Forme en baisse récemment');
    }

    // ELO v8.0
    if (p.eloRating > 0) {
      final elo = EloScore(nomCheval: p.nom, rating: p.eloRating,
          nbCourses: p.eloNbCourses, variationMois: p.eloVariationMois);
      if (p.eloRating >= 1700) {
        raisons.add('ELO très élevé (${p.eloRating.round()}) — ${elo.niveau}');
      } else if (p.eloRating >= 1600) {
        raisons.add('Bon ELO (${p.eloRating.round()}) — ${elo.niveau}');
      }
      if (p.eloVariationMois > 50) raisons.add('ELO en forte progression (+${p.eloVariationMois.round()} ce mois)');
    }

    // Entraîneur v8.0
    final scoreEntr = p.scoreEntraineur;
    if (scoreEntr >= 75 && p.entraineur.isNotEmpty) {
      raisons.add('Top entraîneur ${p.entraineur}');
    } else if (scoreEntr >= 60 && p.entraineur.isNotEmpty) {
      raisons.add('Bon entraîneur ${p.entraineur}');
    }

    // Victoires
    final nbV = p.nbVictoiresRecentes;
    if (nbV >= 3) {
      raisons.add('$nbV victoires récentes');
    } else if (nbV == 2) {
      raisons.add('2 victoires récentes');
    }
    else if (nbV == 1) {
      raisons.add('1 victoire récente');
    }

    // Gains
    final gains = p.gainsInt;
    if (gains >= 100000) {
      raisons.add('Très bons gains de carrière (${_formatGains(gains)})');
    } else if (gains >= 50000) {
      raisons.add('Bons gains (${_formatGains(gains)})');
    }

    // Record
    if (p.record.isNotEmpty) {
      final rec     = p.recordEnSecondes;
      final records = course.partants.map((pp) => pp.recordEnSecondes)
          .where((r) => r.isFinite && r > 0 && r < 9999).toList();
      if (records.isNotEmpty && rec > 0 && rec < 9999) {
        records.sort();
        if (rec == records.first) {
          raisons.add('Meilleur record du champ (${p.record})');
        } else if (records.length > 2 && rec <= records[2]) {
          raisons.add('Bon record (${p.record})');
        }
      }
    }

    // Cote
    if (p.cote.isNotEmpty) {
      final c = double.tryParse(p.cote.trim().replaceAll(',', '.'));
      if (c != null && c.isFinite && c > 0) {
        if (c <= 3.0) {
          raisons.add('Grand favori du marché (×${p.cote})');
        } else if (c <= 5.0) {
          raisons.add('Favori (×${p.cote})');
        } else if (c >= 10.0 && rang <= 3) {
          raisons.add('Outsider à surveiller (×${p.cote})');
        }
      }
    }

    // Jockey
    final tauxVic = p.jockeyTauxVictoire;
    if (tauxVic >= 0 && p.driver.isNotEmpty) {
      if (tauxVic >= 18) {
        raisons.add('Top jockey ${p.driver} (${tauxVic.round()}% vic)');
      } else if (tauxVic >= 12) {
        raisons.add('Bon jockey ${p.driver}');
      }
    }

    // Repos
    final repos = p.joursRepos;
    if (repos >= 14 && repos <= 35) {
      raisons.add('Fraîcheur optimale (${repos}j)');
    } else if (repos > 55) {
      raisons.add('Longue absence (${repos}j)');
    }
    else if (repos >= 1 && repos <= 6) {
      raisons.add('Course récente (${repos}j) — possible fatigue');
    }

    // Distance spécialité
    final scoreDistSpec = _scoreDistanceSpecialite(p, course);
    if (scoreDistSpec >= 78 && p.musiqueDistanceSpecifique.isNotEmpty) {
      raisons.add('Spécialiste de la distance');
    }

    // ★ v9.0 — Terrain
    final sT = p.scoreTerrain(course.piste);
    if (sT >= 75 && course.piste.isNotEmpty) {
      raisons.add('Excellent sur terrain ${course.piste}');
    } else if (sT <= 30 && course.piste.isNotEmpty) {
      raisons.add('Mauvais résultats sur terrain ${course.piste}');
    }

    // ★ v9.0 — Coup préparé (divergence forme/cote)
    final sDiv = p.scoreDivergenceFormeCote;
    if (sDiv >= 80) {
      raisons.add('⚡ Coup préparé possible — sous-coté (×${p.cote})');
    } else if (sDiv <= 30) {
      raisons.add('Faux favori — cote trop basse vs forme réelle');
    }

    // ★ v9.0 — Progression
    final sProg = p.scoreProgression;
    if (sProg >= 72) {
      final ageMatch = RegExp(r'\d+').firstMatch(p.ageSexe);
      final age = ageMatch != null ? ageMatch.group(0) : '';
      raisons.add('Cheval en progression ($age ans, tendance haussière)');
    }

    if (raisons.isEmpty) {
      return rang <= 3 ? 'Profil intéressant sur critères multiples' : 'Critères limités — outsider';
    }
    return raisons.join(' • ');
  }

  static String _resumeMusique(String musique) {
    final positions = RegExp(r'\b(\d+)[amph]\b').allMatches(musique).toList();
    final recent    = positions.take(5).map((m) => m.group(1)!).toList();
    if (recent.isEmpty) return 'pas de données';
    return recent.join('-');
  }

  static String _formatGains(int gains) {
    if (gains >= 1000000) return '${(gains / 1000000).toStringAsFixed(1)}M€';
    if (gains >= 1000)    return '${(gains / 1000).toStringAsFixed(0)}k€';
    return '$gains€';
  }

  // ══════════════════════════════════════════════════════════════════
  // CONFIANCE GLOBALE — CŒUR UNIQUE (CHANTIER 56 / LOT 2 / É5)
  // ══════════════════════════════════════════════════════════════════
  //
  //  ⚠️ CE BLOC A ÉTÉ DÉPLACÉ, PAS RÉÉCRIT. Il était en ligne dans
  //     `genererPronostic` ; il est désormais ici pour être PARTAGÉ avec le
  //     contrôle à paramètres figés (L2-5.11), qui sinon aurait dû en
  //     recopier la formule. Le corps, l'ordre des opérations, les trois
  //     clamps (40–95, 40–95, 0.70–1.05, 0.85–1.10) et les coefficients
  //     (0.40 / 0.50 / 40.0 / 0.20 / 0.55 / 150.0) sont IDENTIQUES.
  //
  //  ⚠️ SEULE DIFFÉRENCE, ET ELLE EST VOULUE : la calibration est un
  //     PARAMÈTRE au lieu d'être lue sur `IaCalibrationRegistry`. La
  //     production passe `IaCalibrationRegistry.value` — donc un comportement
  //     strictement inchangé — tandis que le contrôle passe la valeur FIGÉE
  //     capturée à T₀. Une modification de `IaCalibrationRegistry` après T₀
  //     n'atteint donc jamais le contrôle.
  //
  //  `scoresTries` doit être trié par rang croissant (rang 1 en tête).
  static double _calculerConfiance({
    required List<double> scoresTries,
    required double calibration,
  }) {
    if (scoresTries.isEmpty) return 40.0;

    final s1 = scoresTries[0];
    final s2 = scoresTries.length >= 2 ? scoresTries[1] : s1;
    final s3 = scoresTries.length >= 3 ? scoresTries[2] : s2;
    final qualiteFavori = s1.clamp(0.0, 100.0) * 0.40;
    final dominance     = ((s1 - s2).clamp(0.0, 50.0) / 50.0) * 40.0;
    final cohesionTop3  = ((s2 + s3) / 2.0).clamp(0.0, 100.0) * 0.20;
    final scoreBrut     = qualiteFavori + dominance + cohesionTop3;
    double confiance = (40.0 + scoreBrut * 0.55).clamp(40.0, 95.0);

    // ★ v9.2 : ajustement par variance réelle du champ
    if (scoresTries.length >= 4) {
      final mean = scoresTries.reduce((a, b) => a + b) / scoresTries.length;
      final variance = scoresTries
              .map((s) => (s - mean) * (s - mean))
              .reduce((a, b) => a + b) /
          scoresTries.length;
      final facteurVariance = (variance / 150.0).clamp(0.70, 1.05);
      confiance = (confiance * facteurVariance).clamp(40.0, 95.0);
    }

    // ★ v8.0 : ajustement par calibration
    final facteurCalib = (calibration / 50.0).clamp(0.85, 1.10);
    return (confiance * facteurCalib).clamp(40.0, 95.0);
  }

  // ══════════════════════════════════════════════════════════════════
  // GÉNÉRATION DU PRONOSTIC COMPLET
  // ══════════════════════════════════════════════════════════════════
  static PronosticIA genererPronostic(ZtCourse course, String hippodrome) {
    final partantsScores = analyserCourse(course);
    final sorted = [...partantsScores]..sort((a, b) => a.rang.compareTo(b.rang));
    final top5   = sorted.take(5).toList();
    final selection = top5.map((p) => p.numero).join(' - ');

    // ★ CHANTIER 56 / LOT 2 / É5 — la formule de confiance est EXTRAITE vers
    //   `_calculerConfiance`, cœur unique partagé avec le contrôle à
    //   paramètres figés. Ce n'est PAS une modification de formule : le corps
    //   déplacé est identique ligne pour ligne, et la calibration est passée
    //   explicitement — `IaCalibrationRegistry.value` ici (production), la
    //   valeur FIGÉE de l'instantané dans `controlerCourseT0` (contrôle).
    final confiance = _calculerConfiance(
      scoresTries: sorted.map((p) => p.scoreIA).toList(growable: false),
      calibration: IaCalibrationRegistry.value,
    );

    // ★ A26 — DÉCISION UNIQUE : un seul appel à la cascade de référence.
    //   Le libellé ET le type canonique proviennent de la MÊME recommandation :
    //   impossible désormais qu'ils divergent.
    final RecommandationPari reco = sorted.isEmpty
        ? const RecommandationPari(
            typePari: 'À surveiller',
            conseil: 'Aucun partant classé : aucune recommandation possible.',
            nbNumeros: 0,
          )
        : _recommandationUnique(course, sorted);
    final conseil = sorted.isEmpty
        ? 'À surveiller — aucun partant classé, aucune recommandation possible'
        : adaptateurLibelleConseil(reco, course);
    final analyse = _genererAnalyseTextuelle(course, sorted, hippodrome);

    return PronosticIA(
      numCourse: course.numCourse.toString(),
      nomCourse: course.nom,
      heure: course.heure,
      hippodrome: hippodrome,
      top5: top5,
      selection: selection,
      confianceGlobale: confiance,
      analyseTextuelle: analyse,
      conseil: conseil,
      // ★ A26 — la DÉCISION est transportée telle quelle, sans recalcul.
      typePari: reco.typePari,
      nbNumerosPari: reco.nbNumeros,
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  A26 / CHANTIER 41 — BARÈME PARALLÈLE SUPPRIMÉ
  // ══════════════════════════════════════════════════════════════════════
  //
  //  CE QUI A ÉTÉ SUPPRIMÉ ET POURQUOI
  //  ---------------------------------
  //  La méthode `_determinerConseil` contenait, jusqu'à cette correction, un
  //  SEPTIÈME barème indépendant : 63 lignes de conditions numériques figées
  //  (75/55/45, 80/65/58, 65/58/57, 80/30, 70/62/57/52…) qui ne lisaient
  //  AUCUN seuil adaptatif. Mesuré par `test/a26_coexistence_bareme_test.dart` :
  //    • 150/1 452 courses seulement donnaient le même type que la cascade
  //      (10,3 % de concordance) sur un corpus simulé ;
  //    • trois types de pari n'étaient JAMAIS émis par ce barème
  //      (Couplé Placé, Gagnant+Placé, Simple Placé) alors que la cascade
  //      les émet couramment ;
  //    • déplacer un seuil appris changeait la cascade sans changer ce barème.
  //
  //  ⚠️ PORTÉE DES MESURES : les 89,7 % de divergences portent EXCLUSIVEMENT
  //     sur le corpus SIMULÉ de 1 452 courses. Aucune extrapolation n'est faite
  //     aux courses PMU réelles.
  //
  //  CE QUE CES MÉTHODES SONT DEVENUES
  //  --------------------------------
  //  De simples ADAPTATEURS DE PRÉSENTATION. Elles n'appliquent plus aucune
  //  décision : elles interrogent `cascadeRecommandation()` — référence unique
  //  (feuille de route R2) — puis formatent le libellé à partir du type
  //  canonique et des données réelles (numéros, noms).
  //
  //  ⚠️ AUCUN SEUIL, AUCUNE BORNE, AUCUNE CONDITION NUMÉRIQUE ne subsiste ici.
  //     Si un jour un nombre doit changer, il change DANS la cascade, jamais ici.
  //
  //  GARANTIES
  //  ---------
  //  • `cascadeRecommandation` n'est pas modifiée ; elle n'est pas infléchie
  //    pour reproduire l'ancien barème ;
  //  • aucun critère, poids, seuil, gradient, TOP3, ELO, historique touché ;
  //  • le calcul de `confianceGlobale` (facteurVariance, IaCalibrationRegistry,
  //    clamp 40–95) est TOTALEMENT INCHANGÉ et indépendant de cette méthode ;
  //  • appel unique à la cascade par conseil : aucune double exécution.
  // ══════════════════════════════════════════════════════════════════════

  /// Conseil de présentation pour un type de pari canonique.
  ///
  /// Le TYPE vient de la cascade ; seul le TEXTE est construit ici.
  ///
  /// ⚠️ Ce texte n'est PLUS une source de vérité : les écrans qui ont besoin du
  ///    type métier lisent `PronosticIA.typePari` (champ explicite) et
  ///    `RecommandationPari.nbNumeros`, jamais cette phrase.
  static String adaptateurLibelleConseil(
    RecommandationPari reco,
    ZtCourse course,
  ) {
    final sorted = course.partantsParRangIA;
    final premier = sorted.isNotEmpty ? sorted.first : null;
    final n1 = premier?.numero ?? '?';
    final nom1 = premier?.nom ?? '?';
    String num(int i) => i < sorted.length ? sorted[i].numero : '?';

    switch (reco.typePari) {
      case 'Quinté+':
        return 'Quinté+ officiel — jouer les ${reco.nbNumeros} numéros de la '
            'sélection IA (${_listeNumeros(course, reco.nbNumeros)})';
      case 'Quarté+':
        return 'Quarté+ officiel — sélection resserrée sur ${reco.nbNumeros} '
            'chevaux (${_listeNumeros(course, reco.nbNumeros)})';
      case 'Tiercé':
        return 'Tiercé — ${reco.nbNumeros} candidats retenus '
            '(${_listeNumeros(course, reco.nbNumeros)})';
      case 'Couplé Gagnant':
        return 'Couplé Gagnant N°$n1–N°${num(1)} — deux favoris très proches';
      case 'Couplé Placé':
        return 'Couplé Placé N°$n1–N°${num(1)} — les deux dans le top 3';
      case 'Gagnant+Placé':
        return 'Gagnant+Placé N°$n1 $nom1 — sécurise la mise';
      case 'Simple Gagnant':
        return 'Simple gagnant N°$n1 $nom1 — favori IA dominant';
      case 'Simple Placé':
        return 'Simple placé N°$n1 $nom1 — jouer la sécurité (top 3)';
      case 'À surveiller':
        return 'À surveiller — scores IA insuffisants, passer cette course';
      default:
        // Type inconnu : on n'invente RIEN, on relaie le libellé de la cascade.
        return reco.conseil;
    }
  }

  /// Liste « N°1, 2, 3 » bornée au nombre réellement décidé par la cascade.
  static String _listeNumeros(ZtCourse course, int n) {
    final sorted = course.partantsParRangIA;
    final pris = sorted.take(n < 1 ? 0 : n).map((p) => p.numero).toList();
    return pris.isEmpty ? 'sélection incomplète' : 'N°${pris.join(', ')}';
  }

  /// Méthode historique CONSERVÉE comme point d'entrée public.
  ///
  /// ⚠️ Elle ne contient plus aucun barème : elle délègue intégralement.
  ///    Signature inchangée ⇒ aucun appelant n'est cassé.
  static String determinerConseilPublic(ZtCourse course) {
    return _determinerConseil(course, course.partantsParRangIA);
  }

  /// ★ A26 — TYPE DE PARI CANONIQUE, porte d'entrée publique.
  ///
  /// Utilisée par `races_screen` pour la couleur et l'icône : la décision ne
  /// doit plus être déduite du libellé. Retourne `'À surveiller'` sur une
  /// course sans partant classé, comme la cascade.
  static String determinerTypePariPublic(ZtCourse course) {
    final sorted = course.partantsParRangIA;
    if (sorted.isEmpty) return 'À surveiller';
    return _recommandationUnique(course, sorted).typePari;
  }

  /// ★ CHANTIER 63 — DÉCISION UNIQUE POUR LA LISTE DES COURSES.
  ///
  /// DÉFAUT MESURÉ : `races_screen` (l.754 et l.761) appelait DEUX portes
  /// publiques pour la MÊME course au même instant :
  ///   • `determinerConseilPublic(course)` → `_determinerConseil()` →
  ///     `_recommandationUnique()` → `cascadeRecommandation` ;
  ///   • `determinerTypePariPublic(course)` → `_recommandationUnique()` →
  ///     `cascadeRecommandation`.
  /// `cascadeRecommandation` était donc évaluée DEUX fois, et
  /// `course.partantsParRangIA` (qui ALLOUE et TRIE une copie, l.1376-1380)
  /// était construit QUATRE fois par cellule : une fois par porte publique,
  /// puis une fois par `adaptateurLibelleConseil()` et une fois par
  /// `_listeNumeros()`.
  ///
  /// `cascadeRecommandation` est PURE et sans état (documenté l.163 de
  /// `data_refresh_service`) : les deux appels produisaient donc la MÊME
  /// décision. Ce n'était pas un défaut de résultat, c'était un calcul
  /// redondant — exactement ce que le chantier 63 doit éliminer.
  ///
  /// ⚠️ AUCUNE FORMULE N'EST MODIFIÉE : cette porte appelle la MÊME cascade,
  ///    avec les MÊMES arguments, et délègue au MÊME adaptateur de
  ///    présentation. Elle ne fait que cesser d'appeler deux fois ce qui est
  ///    pur. `determinerConseilPublic` et `determinerTypePariPublic` sont
  ///    CONSERVÉES telles quelles : ce sont des points d'entrée publics
  ///    utilisés par les tests A26, et les supprimer serait une régression.
  ///
  /// Retourne `null` sur une course sans partant classé : l'appelant décide
  /// alors de son propre affichage, et la cascade n'est pas invoquée.
  static RecommandationPari? decisionUnique(ZtCourse course) {
    final sorted = course.partantsParRangIA;
    if (sorted.isEmpty) return null;
    return _recommandationUnique(course, sorted);
  }

  /// Libellé de présentation pour une décision DÉJÀ calculée.
  ///
  /// Évite de recalculer la cascade quand l'appelant en détient le résultat.
  /// Le comportement est identique à `determinerConseilPublic` : même
  /// adaptateur, même entrée, donc même phrase.
  static String conseilDepuisDecision(RecommandationPari? reco, ZtCourse course) {
    if (reco == null) {
      return 'À surveiller — aucun partant classé, aucune recommandation possible';
    }
    return adaptateurLibelleConseil(reco, course);
  }

  /// Ancien barème parallèle → **adaptateur de présentation** (A26).
  ///
  /// ⚠️ Garde : `sorted` peut être VIDE (course sans partant classé). On ne
  ///    touche donc jamais `sorted.first` sans vérification préalable.
  static String _determinerConseil(ZtCourse course, List<ZtPartant> sorted) {
    if (sorted.isEmpty) {
      // Abstention explicite, cohérente avec la garde de la cascade (l.243).
      return 'À surveiller — aucun partant classé, aucune recommandation possible';
    }
    final reco = _recommandationUnique(course, sorted);
    return adaptateurLibelleConseil(reco, course);
  }

  /// Appel UNIQUE à la cascade de référence.
  ///
  /// ⚠️ Le point de vérité est ici, et nulle part ailleurs : c'est ce qui
  ///    garantit qu'un seul barème décide. `seuilsConfiance` est le même
  ///    getter que celui utilisé par `conseils_screen`, `alert_service`,
  ///    `widget_service`, `premium_utils` et `bet_bottom_sheet` — conventions
  ///    identiques aux autres consommateurs de référence.
  static RecommandationPari _recommandationUnique(
    ZtCourse course,
    List<ZtPartant> sorted,
  ) {
    // ★ §2/§3 — chemin décisionnel UNIQUE. `sorted` est le classement que le
    //   producteur VIENT de calculer : il est transmis explicitement pour que
    //   la décision porte sur les mêmes scores que le reste du pronostic.
    //   `deciderOuLire` lit la fiche T0 si elle existe, et ne décide à
    //   l'instant (contexte D4 réel) que dans le cas contraire.
    return deciderOuLire(course: course, scores: sorted).recommandation;
  }

  static String _genererAnalyseTextuelle(
      ZtCourse course, List<ZtPartant> sorted, String hippodrome) {
    if (sorted.isEmpty) return 'Analyse indisponible — pas de partants.';
    final leader = sorted[0];
    final type   = course.type.isNotEmpty ? course.type : 'course';
    final buffer = StringBuffer();
    buffer.write('📍 $hippodrome | ${course.heure} | $type | ${course.distance}\n\n');
    buffer.write('🏆 Notre sélection IA: ');
    buffer.write(sorted.take(5).map((p) => '${p.numero}·${p.nom}').join(', '));
    buffer.write('\n\n');
    buffer.write('🎯 ${leader.nom} (N°${leader.numero}) est notre favori IA — ');
    buffer.write(leader.explicationIA);
    buffer.write('.\n\n');
    if (sorted.length >= 2) {
      final second = sorted[1];
      buffer.write('💡 ${second.nom} (N°${second.numero}) à surveiller — ');
      buffer.write(second.explicationIA);
      buffer.write('.\n');
    }
    return buffer.toString();
  }

  // ══════════════════════════════════════════════════════════════════
  // UTILITAIRES
  // ══════════════════════════════════════════════════════════════════
  // ★ v9.93 ── S. PLACE AU DÉPART / CORDE ─────────────────────────────────
  // Disponible dès la publication des partants (veille ou matin J).
  //
  // Calibration réaliste basée sur statistiques PMU :
  //   Trot longue distance : +8 à +12% pour les 3 premières places
  //   Trot courte distance : +5 à +8% pour les 4 premières places
  //   Galop courte piste   : impact faible (+3 à +5%)
  //
  // Score centré sur 50 — plage réduite (38-65) pour ne pas
  // distordre les critères plus discriminants (Forme, ELO, etc.).
  //   ⚠️ DÉFAUT D'ENCODAGE MESURÉ ET CORRIGÉ (27/11/2026)
  //
  //      `ZoneTurfService._pmuDisciplineToZt` produit les libellés ACCENTUÉS
  //      « Attelé » et « Monté ». Or ce test comparait à « attele » et
  //      « monte » SANS ACCENT : `'attelé'.contains('attele')` est FAUX.
  //      La branche TROT était donc INATTEIGNABLE en production.
  //
  //      PREUVE : `flutter test test/audit_corpus_19_criteres_test.dart` (M2)
  //      sur 44 courses réelles rejouées dans le producteur :
  //        • trot attelé, `placeCorde` publié sur 4 courses → placeDepart = {50.0}
  //          (critère neutralisé alors que la donnée existait) ;
  //        • plat 1 400 m → placeDepart = {43.0, 48.0, 54.0, 58.0} (actif).
  //
  //      La branche trot n'est PAS modifiée : seule la CONDITION D'ENTRÉE est
  //      rendue atteignable, en neutralisant les accents comme le faisait déjà
  //      `_scoreJockey`/`_memeHippodrome` ailleurs dans le code.
  static String _sansAccent(String s) {
    const accents = {
      'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u',
      'ç': 'c', 'œ': 'oe', 'æ': 'ae',
    };
    var t = s.toLowerCase().trim();
    accents.forEach((k, v) => t = t.replaceAll(k, v));
    return t;
  }

  static double _scorePlaceDepart(int place, int nbPartants, String type, String distance) {
    if (place <= 0 || nbPartants <= 0) return 50.0;
    final typeNorm = _sansAccent(type);
    final isTrot  = typeNorm.contains('trot') ||
                    typeNorm.contains('attele') ||
                    typeNorm.contains('monte');
    final distM   = int.tryParse(distance.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

    if (isTrot) {
      if (distM >= 2200) {
        // Longue distance — avantage première ligne documenté (~+10%)
        if (place <= 3)  return 65.0;
        if (place <= 6)  return 55.0;
        if (place <= 9)  return 47.0;
        return 38.0;
      } else {
        // Courte/moyenne distance — avantage moins marqué (~+6%)
        if (place <= 2)  return 62.0;
        if (place <= 4)  return 55.0;
        if (place <= 6)  return 50.0;
        if (place <= 9)  return 45.0;
        return 40.0;
      }
    } else if (distM > 0 && distM <= 1400) {
      // Galop courte distance — impact corde faible (~+4%)
      final ratio = place / nbPartants;
      if (ratio <= 0.20) return 58.0;
      if (ratio <= 0.40) return 54.0;
      if (ratio <= 0.70) return 48.0;
      return 43.0;
    }
    return 50.0; // Galop longue distance ou type non concerné
  }


  /// ★ LOT Z2-B — ACCÈS DE MESURE à la clé réellement utilisée par le moteur.
  ///
  /// `_buildCourseKey` est privée : sans cet accès, un test ne peut que
  /// SUPPOSER le format (c'était le défaut du harnais Z2-A/Z2-B, qui codait
  /// en dur « C{nC}_{date} »). Cette fonction rend la clé de production
  /// elle-même — aucune logique dupliquée, aucun format réimplémenté.
  ///
  /// Elle n'est appelée par aucun code de production.
  @visibleForTesting
  static String cleCourseMouvements(ZtCourse course) => _buildCourseKey(course);

  static String _buildCourseKey(ZtCourse course) {
    // Format de RÉFÉRENCE, imposé par la production : "R{nR}C{nC}_DDMMYYYY".
    // Références mesurées : `cote_tracker_service.dart:391`,
    // `data_refresh_service.dart:95/480/1044`, `ia_memory_service.dart:6170`,
    // et le producteur public `buildCourseKey()` (`arrivee_reelle_widget.dart`).
    //
    // ★ LOT Z2-B — le numéro de réunion n'est plus SUPPOSÉ.
    //
    //   DÉFAUT MESURÉ (`test/z2_reproduction_n1_coursekey_test.dart`, Z2-A/Z2-B)
    //   sur données réelles (94 courses de `prog_15112026.json`) :
    //     • la production écrit sous « R1C1_22112026 » ;
    //     • le moteur interrogeait « C1_22112026 » (placeholder) ;
    //     • mesures : 1 mouvement sous la clé de production, 0 sous celle du
    //       moteur ⇒ `scoreCritereR()` renvoyait toujours `null` et le critère
    //       R (6 % du score) restait neutralisé à 50.0.
    //
    //   Le numéro est désormais LU dans `course.anchor`, qui porte déjà
    //   « R{nR}C{nC} » (producteur : `zone_turf_service.dart:207`,
    //   `anchor: '$numOfficiel$numOrdre'`). Aucun champ ajouté au modèle,
    //   donc AUCUNE modification du JSON persisté ni des caches existants.
    //
    //   ⚠️ SI LE NUMÉRO EST INCONNU, ON NE RECONSTRUIT RIEN.
    //      Aucune troisième convention, aucun chiffre inventé (« R1 » par
    //      défaut serait une clé fausse désignant une AUTRE réunion, donc
    //      potentiellement les mouvements d'un autre cheval). On rend alors
    //      une clé VIDE : `scoreCritereR('' , n)` ne peut rien trouver, et
    //      le critère R reste explicitement à sa valeur neutre.
    final String numR = _numReunionDepuisAnchor(course.anchor);
    if (numR.isEmpty) return '';

    final String jour = course.dateStr.length == 8
        ? course.dateStr
        : _dateDuJourDdmmyyyy();
    return 'R${numR}C${course.numCourse}_$jour';
  }

  /// Extrait le numéro de réunion de `anchor` (« R3C5 » → « 3 »).
  ///
  /// Rend une chaîne VIDE si l'ancre ne porte pas un numéro exploitable :
  /// l'appelant ne doit alors construire aucune clé (voir ci-dessus).
  static String _numReunionDepuisAnchor(String anchor) {
    final m = RegExp(r'^R(\d+)C\d+$').firstMatch(anchor.trim());
    if (m == null) return '';
    final n = int.tryParse(m.group(1)!);
    if (n == null || n <= 0) return '';
    return '$n';
  }

  static String _dateDuJourDdmmyyyy() {
    final now = DateTime.now();
    return '${now.day.toString().padLeft(2, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.year}';
  }

  static int scoreColor(double score) {
    if (score >= 80) return 0xFF00C853;
    if (score >= 65) return 0xFF64DD17;
    if (score >= 50) return 0xFFFFD600;
    if (score >= 35) return 0xFFFF6D00;
    return 0xFFD50000;
  }

  static int labelColor(String label) {
    if (label.contains('FAVORI'))    return 0xFFFFD700;
    if (label.contains('SÉLECTION')) return 0xFF4CAF50;
    if (label.contains('2ème'))      return 0xFF90CAF9;
    if (label.contains('3ème'))      return 0xFFCE93D8;
    if (label.contains('surveiller')) return 0xFF80DEEA;
    if (label.contains('Outsider'))  return 0xFFFF8A65;
    return 0xFFB0BEC5;
  }
}
