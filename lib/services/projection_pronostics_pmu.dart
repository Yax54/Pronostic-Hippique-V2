/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / LOT 3 / É8 — AFFICHAGE DES DEUX PRONOSTICS ET AURAS
/// ═══════════════════════════════════════════════════════════════════════════
///
///  RÔLE
///  ────
///  Source UNIQUE et CENTRALISÉE de :
///    • la ligne 1 (pronostic IA initial, authentique et immuable) ;
///    • la ligne 2 (pronostic IA + PMU, évolutif jusqu'à T−10, verrouillé après) ;
///    • l'attribution des auras JAUNES et ROUGES (§10 à §14) ;
///    • les explications détaillées et les transitions successives (§19).
///
///  ── CE QUE CE SERVICE N'EST PAS ───────────────────────────────────────────
///
///  Ce service ne CALCULE aucun score, aucun rang, aucune normalisation, aucune
///  aura « à sa façon ». Il ne fait que LIRE les états déjà persistés par les
///  mécanismes des LOTS 1 et 2, et projeter leur différence.
///
///  Il ne modifie :
///    • aucun des 19 critères historiques ;
///    • aucune formule, aucun poids, aucun seuil, aucune calibration ;
///    • aucune règle de normalisation (`_normaliserScores` / `_appliquerNormalisation`) ;
///    • aucune règle métier PMU ;
///    • aucun mécanisme de verrouillage T−10.
///
///  ── LA MÉTHODE D'ATTRIBUTION : CONTREFACTUELLE, SUR DONNÉES PERSISTÉES ────
///
///  Le plan fonctionnel (§3.1, §3.4) et le rapport de confrontation (§7, point 4)
///  imposent la méthode **contrefactuelle** : « neutraliser l'ajustement du seul
///  cheval, garder celui des autres ». Ce n'est PAS `Δrang`, qui ne serait qu'une
///  corrélation de signes.
///
///  `[MESURÉ]` L'état B persiste déjà, PAR PARTANT
///  (`persistance_actualisation_t0.dart:954-964`) :
///
///    • `brut_t0`     = C_i(t₀) — score brut figé ;
///    • `brut_t`      = C_i(t)  — score brut recalculé à l'instant de référence ;
///    • `differentiel` = C_i(t) − C_i(t₀)   ← **l'ajustement PROPRE au cheval** ;
///    • `score_s`     = S_i(t) = B_i + différentiel + λ·E_i(t), avec λ = 0 ;
///    • `score_normalise`, `rang`.
///
///  `differentiel` EST l'effet propre mesuré par le moteur, avec les paramètres
///  figés et l'admissibilité temporelle déjà appliquée. Aucune formule n'est
///  réécrite ici : on lit cette valeur. C'est exactement le contrefactuel exigé —
///  la contribution du cheval seul, les autres étant maintenus par construction,
///  puisqu'ils entrent dans le même calcul avec leurs propres différentiels.
///
///  ── POURQUOI LA COMPARAISON AU SCORE NORMALISÉ SERAIT FAUSSE ──────────────
///
///  §3.2 : « Les scores des chevaux sont INTERDÉPENDANTS. Une hausse du score
///  brut d'un cheval peut faire baisser mécaniquement le score normalisé des
///  autres. » Le score normalisé est relatif à la course et à son amplitude.
///  S'appuyer dessus pour attribuer une aura produirait des auras sur des
///  chevaux n'ayant subi AUCUN ajustement propre. C'est pourquoi l'attribution
///  porte sur `differentiel`, et non sur `score_normalise`.
///
///  ── LE PRINCIPE DIRECTEUR : « LE DOUTE S'ABSTIENT » ───────────────────────
///
///  Aucune aura n'est attribuée sans démonstration. Toute donnée manquante,
///  illisible ou contradictoire produit `AuraAucune` avec un motif nommé. Aucun
///  seuil arbitraire n'est introduit : la seule borne est `kEpsilonDifferentiel`,
///  égal au seuil de bruit de représentation déjà utilisé par
///  `PersistanceActualisationT0._arrondi` (1e-10), donc PAS un seuil métier.
///
///  ── RÉFÉRENCES CONTRACTUELLES ────────────────────────────────────────────
///
///   • `PLAN_FONCTIONNEL…CHANTIER56.md` §2.5, §3.1 à §3.6, §5.1 à §5.6 ;
///   • `REGISTRE_ARBITRAGES…` ARB-20 (règles opposables), **ARB-51** (aura rouge
///     en remplacement de l'orange) ;
///   • `CHECKLIST_LOT3_CHANTIER56.md` §3 (É8) ;
///   • consigne du LOT 3 §4 à §24.
/// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import '../data/connaissances/_adapters/depot_sqlite.dart';
import 'conservation_comparative_t0.dart';
import 'instantane_t0.dart';
import 'persistance_actualisation_t0.dart';
import 'persistance_t0.dart' show PersistanceT0;

// ═══════════════════════════════════════════════════════════════════════════
//  1. AURAS — ARB-51 : JAUNE (amélioration) et ROUGE (dégradation)
// ═══════════════════════════════════════════════════════════════════════════

/// Aura affichable d'un cheval dans la ligne IA + PMU.
///
/// ⚠️ **ARB-51** : l'aura **orange est définitivement abandonnée**. Il n'existe
///    PAS de variante orange. Une seule couleur de dégradation : le rouge.
///    Cette énumération est la seule source de vérité : toute couleur affichée
///    en dérive, aucun écran ne doit en produire une autre.
enum Aura {
  /// **Amélioration individuelle DÉMONTRÉE** entraînant une progression réelle
  /// du classement.
  jaune,

  /// **Dégradation individuelle DÉMONTRÉE** entraînant un recul réel du
  /// classement.
  rouge,

  /// **Aucune causalité individuelle démontrée** — ou donnée insuffisante.
  aucune,
}

/// Motif EXACT d'attribution ou de non-attribution d'une aura.
///
/// Chaque valeur est un cas distinct du contrat (§11, §12, §13). Aucune n'est
/// une estimation : une cause non démontrée vaut [AuraAucune] avec son motif.
enum MotifAura {
  /// Ajustement propre positif ET progression réelle du rang ⇒ `jaune`.
  ameliorationIndividuelleDemontree,

  /// Ajustement propre négatif ET recul réel du rang ⇒ `rouge`.
  degradationIndividuelleDemontree,

  /// L'ajustement propre est nul ou négligeable : le mouvement de rang, s'il
  /// existe, ne vient PAS du cheval (§13 « déplacement purement mécanique »).
  deplacementMecanique,

  /// Le score propre a bougé mais le rang n'a pas bougé (§13).
  scoreSansEffetSurRang,

  /// Ajustement propre et variation de rang de SENS CONTRAIRES.
  ///
  /// §3.1 du plan fonctionnel : « la règle actuelle ne tranche pas ». La
  /// consigne du LOT 3 §11/§12 exige que l'amélioration (resp. la dégradation)
  /// « contribue effectivement » à la progression (resp. au recul). Une
  /// contribution contredite n'est pas démontrée ⇒ **aucune aura**, et le
  /// désaccord est PUBLIÉ dans l'explication. Aucune couleur n'est inventée.
  sensContradictoire,

  /// Le cheval entre ou sort du champ des partants : la comparaison
  /// contrefactuelle n'est pas définissable sur deux champs différents.
  champModifie,

  /// Aucun état B persisté pour cette course : il n'y a rien à comparer.
  aucunEtatB,

  /// L'état B ou l'état A est illisible : aucun calcul n'est fondé.
  donneeIllisible,

  /// Le cheval est absent de l'un des deux états : transition incomplète.
  partantAbsent,
}

/// Le libellé humain d'un motif, employé par la fenêtre explicative.
String libelleMotifAura(MotifAura m) {
  switch (m) {
    case MotifAura.ameliorationIndividuelleDemontree:
      return 'Amélioration individuelle démontrée, avec progression réelle du '
          'classement.';
    case MotifAura.degradationIndividuelleDemontree:
      return 'Dégradation individuelle démontrée, avec recul réel du '
          'classement.';
    case MotifAura.deplacementMecanique:
      return 'Le classement a pu bouger, mais l\'ajustement propre au cheval '
          'est nul : le déplacement est mécanique (mouvement d\'autres '
          'partants ou du champ).';
    case MotifAura.scoreSansEffetSurRang:
      return 'Le score propre au cheval a évolué, mais son classement n\'a pas '
          'bougé : aucun effet démontré sur le classement.';
    case MotifAura.sensContradictoire:
      return 'L\'ajustement propre et la variation de classement sont de sens '
          'contraires : l\'origine de l\'évolution ne peut pas être '
          'attribuée au cheval.';
    case MotifAura.champModifie:
      return 'Le champ des partants a changé entre les deux états : la '
          'comparaison individuelle n\'est pas définissable.';
    case MotifAura.aucunEtatB:
      return 'Aucune actualisation PMU n\'a été enregistrée pour cette course : '
          'il n\'y a rien à comparer.';
    case MotifAura.donneeIllisible:
      return 'Les données conservées sont illisibles ou incomplètes : aucune '
          'conclusion n\'est tirée.';
    case MotifAura.partantAbsent:
      return 'Le cheval est absent de l\'un des deux états conservés : sa '
          'transition n\'est pas comparable.';
  }
}

/// Borne de bruit de représentation des flottants.
///
/// ⚠️ Ce n'est **PAS un seuil métier**. C'est la même valeur que
///    `PersistanceActualisationT0._arrondi` et que
///    `ConservationComparativeT0.TransitionCheval.scoreAEvolue` : elle sépare
///    « la valeur a bougé » de « la valeur est identique à l'erreur machine
///    près ». Aucune amplitude minimale d'amélioration n'est introduite ici :
///    en créer une serait exactement le « seuil arbitraire supplémentaire »
///    que §13 interdit.
const double kEpsilonDifferentiel = 1e-10;

// ═══════════════════════════════════════════════════════════════════════════
//  2. LIGNE 1 — LE PRONOSTIC IA INITIAL
// ═══════════════════════════════════════════════════════════════════════════

/// Un partant tel qu'il apparaît dans une ligne de pronostic.
///
/// ⚠️ `rang` est le rang dans le CLASSEMENT COMPLET, jamais la position dans la
///    sélection affichée. Un cheval 12ᵉ sur 16 partants porte `rang = 12` même
///    s'il n'est pas affiché : c'est ce qui rend possible la vérification
///    « un cheval mal classé peut remonter » (§6) et l'explication d'une entrée
///    dans la sélection (§19).
class PartantPronostic {
  const PartantPronostic({
    required this.numero,
    required this.rang,
    required this.scoreNormalise,
    required this.scoreBrut,
    required this.differentielPropre,
    this.aura = Aura.aucune,
    this.motif = MotifAura.aucunEtatB,
  });

  /// Numéro de programme — seule identité de cheval disponible dans `c56_*`.
  final String numero;

  /// Rang dans le classement COMPLET (1 = meilleur).
  final int rang;

  /// Score normalisé affichable (§3.4 : « afficher les scores NORMALISÉS »).
  final double scoreNormalise;

  /// Score brut. Sert à la démonstration, jamais présenté comme une preuve
  /// d'ajustement (§3.4).
  final double scoreBrut;

  /// `C_i(t) − C_i(t₀)` — l'ajustement PROPRE. `null` pour la ligne 1, où
  /// aucun ajustement n'existe par définition.
  final double? differentielPropre;

  final Aura aura;
  final MotifAura motif;

  bool get aUneAura => aura != Aura.aucune;

  @override
  String toString() => 'PartantPronostic(#$numero, rang $rang, ${aura.name})';
}

/// Une ligne de pronostic complète : le classement ENTIER, plus la sélection.
///
/// ⚠️ Le classement complet est TOUJOURS conservé. La sélection affichée en est
///    extraite (§8), et ne la remplace jamais : c'est la condition pour ne pas
///    « inventer un classement initial pour un cheval non visible » (§9).
class LignePronostic {
  const LignePronostic({
    required this.entete,
    required this.classementComplet,
    required this.selection,
    required this.instant,
    this.commentaire,
  });

  /// Libellé de la ligne (`« Pronostic IA »`, `« Pronostic IA + PMU »`).
  final String entete;

  /// TOUS les partants évalués, triés par rang croissant.
  final List<PartantPronostic> classementComplet;

  /// Sélection affichée, extraite du classement complet selon le type de pari.
  final List<PartantPronostic> selection;

  /// Instant réel de l'état. Pour la ligne 1 : `instantT0`. Pour la ligne 2 :
  /// l'instant de référence de l'actualisation retenue.
  final DateTime instant;

  /// Commentaire adapté à la situation réelle (§2.5). `null` si aucun.
  final String? commentaire;

  /// Rang d'un cheval dans le classement COMPLET, ou `null` s'il n'y figure pas.
  int? rangDe(String numero) {
    for (final PartantPronostic p in classementComplet) {
      if (p.numero == numero) return p.rang;
    }
    return null;
  }

  PartantPronostic? partant(String numero) {
    for (final PartantPronostic p in classementComplet) {
      if (p.numero == numero) return p;
    }
    return null;
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  3. LES ENTRÉES ET SORTIES DE SÉLECTION (§8, §9)
// ═══════════════════════════════════════════════════════════════════════════

/// Une entrée ou une sortie de la sélection affichée.
///
/// ⚠️ Une entrée n'implique AUCUN ajustement propre : un cheval peut entrer
///    mécaniquement parce qu'un autre a été dégradé ou retiré (§9). L'aura
///    portée ici est celle du cheval, telle qu'attribuée indépendamment — elle
///    peut donc être `aucune`.
class MouvementSelection {
  const MouvementSelection({
    required this.numero,
    required this.entre,
    required this.rangClassement,
    required this.aura,
  });

  final String numero;

  /// `true` = entrée dans la sélection ; `false` = sortie.
  final bool entre;

  /// Rang dans le CLASSEMENT COMPLET — réel, jamais inventé (§9).
  final int rangClassement;

  /// Aura du cheval telle qu'attribuée. `aucune` pour une entrée mécanique.
  final Aura aura;

  @override
  String toString() =>
      'MouvementSelection(#$numero, ${entre ? "entrée" : "sortie"}, '
      'rang $rangClassement, ${aura.name})';
}

// ═══════════════════════════════════════════════════════════════════════════
//  4. LA PROJECTION COMPLÈTE POUR UN AFFICHAGE
// ═══════════════════════════════════════════════════════════════════════════

/// Tout ce qu'un écran doit afficher pour une course, et RIEN de plus.
///
/// C'est l'unique objet consommé par les widgets. Aucun widget ne recalcule ni
/// ne réattribue : §26 (« La présentation graphique ne doit contenir aucune
/// nouvelle règle métier »).
class ProjectionPronostics {
  const ProjectionPronostics({
    required this.ligneInitiale,
    required this.lignePmu,
    required this.mouvements,
    required this.situation,
    required this.instantReferenceB,
    required this.verrouille,
    required this.avertissements,
    required this.etatReference,
  });

  /// État de la référence IA initiale, qualifié par la fabrique de production
  /// (`disponible` / `manquante` / `nonIntegre`).
  ///
  /// ⚠️ §20 : un instantané T₀ **manquant** n'est jamais reconstruit, et un
  ///    instantané **non intègre** n'est jamais réparé automatiquement. L'écran
  ///    doit pouvoir distinguer les deux d'une absence de données PMU.
  final EtatReferenceInitiale etatReference;

  /// Ligne 1 — IA initiale. Immuable.
  final LignePronostic ligneInitiale;

  /// Ligne 2 — IA + PMU. Identique à la ligne 1 si aucune évolution.
  final LignePronostic lignePmu;

  /// Entrées et sorties de la sélection, INDÉPENDAMMENT du nombre d'auras.
  final List<MouvementSelection> mouvements;

  /// Situation qualifiée par É7 (§5.5) — jamais confondue avec une autre.
  final SituationComparaison? situation;

  /// Instant réel de l'état B, `null` si aucun état B n'existe.
  final DateTime? instantReferenceB;

  /// `true` si le verrou T−10 est posé : plus aucune évolution n'est possible.
  final bool verrouille;

  /// Réserves et anomalies PUBLIÉES — jamais absorbées.
  ///
  /// Contient par exemple : « état B illisible », « cheval absent d'un état »,
  /// « sens contradictoire sur le cheval 7 ». Un écran doit pouvoir les montrer.
  final List<String> avertissements;

  /// Tous les chevaux portant une aura, dans l'ordre du classement PMU.
  List<PartantPronostic> get chevauxAvecAura => lignePmu.classementComplet
      .where((PartantPronostic p) => p.aUneAura)
      .toList(growable: false);

  /// `true` si la ligne 2 est strictement identique à la ligne 1 (mêmes
  /// chevaux, mêmes rangs). C'est un résultat NORMAL, pas un défaut.
  ///
  /// ⚠️ É9 : ce getter n'existe que si les deux classements complets sont de
  ///    même longueur ; il compare les RANGS, pas les sélections. Il est donc
  ///    indépendant du découpage par écran.
  bool get identique {
    final List<PartantPronostic> a = ligneInitiale.classementComplet;
    final List<PartantPronostic> b = lignePmu.classementComplet;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].numero != b[i].numero || a[i].rang != b[i].rang) return false;
    }
    return true;
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  5. LE SERVICE
// ═══════════════════════════════════════════════════════════════════════════

/// L'avertissement émis quand aucune actualisation n'existe.
const String kAvertAucunEtatB = 'aucun état B';

/// L'avertissement émis quand l'état A est illisible.
const String kAvertEtatAIllisible = 'état A illisible';

/// L'avertissement émis quand l'état A existe mais ne satisfait pas son
/// contrôle d'intégrité. §20 : « Aucune réparation automatique d'une archive
/// incohérente. » On ne l'utilise donc pas comme référence.
const String kAvertEtatANonIntegre = 'état A non intègre';

/// L'avertissement émis quand un contenu d'état B est illisible.
const String kAvertEtatBIllisible = 'état B illisible';

/// L'avertissement émis quand le cheval est absent d'un des deux états.
const String kAvertPartantAbsent = 'partant absent d\'un état';

/// L'avertissement émis quand l'ajustement propre et le rang divergent de sens.
const String kAvertSensContradictoire = 'sens contradictoire';

/// Lecture seule et projection des deux pronostics, avec attribution des auras.
///
/// ⚠️ AUCUNE ÉCRITURE, AUCUNE FORMULE. Voir l'en-tête du fichier.
class ProjectionPronosticsService {
  const ProjectionPronosticsService({required DepotSqlite depot})
      : _depot = depot;

  final DepotSqlite _depot;

  /// Projette les deux pronostics d'une course, prêts à afficher.
  ///
  /// [nombreAffiche] est le nombre de chevaux attendu par l'écran appelant
  /// (§7). Il n'est PAS une règle métier nouvelle : chaque écran conserve le
  /// sien, et ce paramètre ne fait que l'appliquer aux deux lignes.
  Future<ProjectionPronostics> projeter({
    required String cleIdentite,
    required int nombreAffiche,
  }) async {
    final List<String> avertissements = <String>[];

    // ── 1. L'ÉTAT A, relu par la fabrique de production. ──────────────────
    //
    //   `PersistanceT0.relire` n'est PAS un simple `SELECT` : il exécute les
    //   trois contrôles d'É7 (désérialisabilité, empreinte, cohérence des
    //   colonnes ET DES TABLES ENFANTS). C'est ce qui permet de distinguer
    //   « absent », « illisible » et « altéré » — trois situations que §20
    //   interdit de confondre, et qu'un `fromJson` nu aplatirait.
    final _EtatA etatA = await _relireA(cleIdentite);
    if (etatA.instantane == null) {
      avertissements.add(etatA.reference == EtatReferenceInitiale.nonIntegre
          ? kAvertEtatANonIntegre
          : kAvertEtatAIllisible);
      //   ⚠️ Un état A absent ou illisible n'autorise pas à AFFIRMER que le
      //      pronostic n'est pas verrouillé : la ligne `c56_verrou` peut
      //      exister indépendamment de la lisibilité de l'instantané. On la
      //      relit donc, plutôt que de publier un `false` non vérifié. Aucun
      //      classement n'est fabriqué pour autant (§3).
      final bool verrouilleSansA = await _verrouPose(cleIdentite);
      return ProjectionPronostics(
        ligneInitiale: _ligneVide('Pronostic IA'),
        lignePmu: _ligneVide('Pronostic IA + PMU'),
        mouvements: const <MouvementSelection>[],
        situation: null,
        instantReferenceB: null,
        verrouille: verrouilleSansA,
        avertissements: avertissements,
        etatReference: etatA.reference,
      );
    }
    final InstantaneT0 a = etatA.instantane!;

    // ── 2. LA LIGNE 1 : l'état A, intact, jamais influencé par B. ─────────
    //
    //   ⚠️ Aucun ajustement propre n'existe pour la ligne 1 : son
    //      `differentielPropre` est `null` par construction, et son aura est
    //      TOUJOURS `aucune`. Attribuer une aura à la ligne 1 reviendrait à lui
    //      appliquer les évolutions du second pronostic — interdit (§17).
    final List<PartantPronostic> classementA = <PartantPronostic>[
      for (final ScoreNormaliseT0 s in a.normalises)
        PartantPronostic(
          numero: s.numero,
          rang: s.rangInitial,
          scoreNormalise: s.scoreNormalise,
          // Un brut introuvable n'est pas un brut nul (E10-03).
          scoreBrut: _brutDe(a, s.numero) ?? double.nan,
          differentielPropre: null,
        ),
    ]..sort(
        (PartantPronostic x, PartantPronostic y) => x.rang.compareTo(y.rang));

    final LignePronostic ligneInitiale = LignePronostic(
      entete: 'Pronostic IA',
      classementComplet: classementA,
      selection: classementA.take(nombreAffiche).toList(growable: false),
      instant: a.instantT0,
    );

    // ── 3. L'ÉTAT B, s'il existe. ─────────────────────────────────────────
    final Map<String, Object?>? brutB =
        await PersistanceActualisationT0(_depot).relireDerniere(cleIdentite);

    if (brutB == null) {
      //   ★ AUCUN ÉTAT B : la ligne 2 REPRODUIT la ligne 1 (§2.5 et §2.6).
      //     Ce n'est pas un défaut : « L'objectif du pronostic IA + PMU est
      //     d'améliorer potentiellement le pronostic initial, et non de
      //     produire artificiellement un pronostic différent. » Aucune
      //     actualisation n'est inventée.
      //
      //   ⚠️ DÉFAUT MESURÉ ET CORRIGÉ DANS CE TOUR (É9, brique 1) :
      //      ce retour publiait `verrouille: false` EN DUR. Conséquence réelle :
      //      dès qu'aucune actualisation PMU n'était encore disponible — c'est
      //      l'état courant d'une application ouverte avant l'arrivée des
      //      données — la projection ANNONÇAIT « non verrouillé » même quand
      //      T−10 était franchi et que la ligne `c56_verrou` existait. Le
      //      pronostic redevenait donc présenté comme encore modifiable alors
      //      qu'il ne l'était plus : c'est exactement ce que §9 interdit.
      //      Le verrou est désormais RELU, comme dans le chemin nominal — la
      //      décision reste celle de `_verrouPose`, aucun état n'est inventé.
      final bool verrouilleSansB = await _verrouPose(cleIdentite);
      avertissements.add(kAvertAucunEtatB);
      return ProjectionPronostics(
        ligneInitiale: ligneInitiale,
        lignePmu: LignePronostic(
          entete: 'Pronostic IA + PMU',
          classementComplet: classementA,
          selection: classementA.take(nombreAffiche).toList(growable: false),
          instant: a.instantT0,
          commentaire: verrouilleSansB
              ? 'Pronostic verrouillé à T−10 — en attente des données PMU'
              : 'En attente des données PMU',
        ),
        mouvements: const <MouvementSelection>[],
        situation: SituationComparaison.sansDonneesPmu,
        instantReferenceB: null,
        verrouille: verrouilleSansB,
        avertissements: avertissements,
        etatReference: EtatReferenceInitiale.disponible,
      );
    }

    final Map<String, Object?>? contenu = _map(brutB['contenu']);
    if (contenu == null) {
      //   ⚠️ Même défaut que ci-dessus, corrigé de la même façon : une
      //      actualisation illisible ne doit pas faire DISPARAÎTRE le verrou.
      final bool verrouilleContenuIllisible = await _verrouPose(cleIdentite);
      avertissements.add(kAvertEtatBIllisible);
      return ProjectionPronostics(
        ligneInitiale: ligneInitiale,
        lignePmu: LignePronostic(
          entete: 'Pronostic IA + PMU',
          classementComplet: classementA,
          selection: classementA.take(nombreAffiche).toList(growable: false),
          instant: a.instantT0,
          commentaire: 'Actualisation PMU illisible',
        ),
        mouvements: const <MouvementSelection>[],
        situation: SituationComparaison.actualisationNonRealisee,
        instantReferenceB: null,
        verrouille: verrouilleContenuIllisible,
        avertissements: avertissements,
        etatReference: EtatReferenceInitiale.disponible,
      );
    }

    final DateTime? instantB =
        _parser(brutB['instant_actualisation'] as String?);
    if (instantB == null) {
      avertissements.add(kAvertEtatBIllisible);
    }

    // ── 4. LA LIGNE 2, avec attribution des auras. ────────────────────────
    final bool champEvolue = contenu['champ_evolue'] == true;
    final _EtatBPronostic b = _lireEtatB(contenu);

    if (b.estVide) {
      avertissements.add(kAvertEtatBIllisible);
    }

    final List<PartantPronostic> classementB = <PartantPronostic>[];
    for (final MapEntry<String, _ScoreB> e in b.parNumero.entries) {
      final _ScoreB s = e.value;
      final int? rangA = _rangDe(classementA, e.key);

      final double? differentiel = s.differentiel;
      final AttributionAura attribution = differentiel == null
          ? const AttributionAura(
              aura: Aura.aucune, motif: MotifAura.donneeIllisible)
          : _attribuer(
              rangA: rangA,
              rangB: s.rang,
              differentiel: differentiel,
              champEvolue: champEvolue,
            );
      if (attribution.motif == MotifAura.sensContradictoire) {
        avertissements.add('$kAvertSensContradictoire — n° ${e.key}');
      } else if (attribution.motif == MotifAura.partantAbsent) {
        avertissements.add('$kAvertPartantAbsent — n° ${e.key}');
      }

      classementB.add(PartantPronostic(
        numero: e.key,
        rang: s.rang,
        scoreNormalise: s.scoreNormalise,
        // `scoreBrut` n'a aucun lecteur dans `lib/` (mesuré) : il reste un
        // nombre pour ne pas changer le contrat de `PartantPronostic`. La
        // valeur réellement exploitée est `differentielPropre`, nullable.
        scoreBrut: s.brutT ?? double.nan,
        differentielPropre: s.differentiel,
        aura: attribution.aura,
        motif: attribution.motif,
      ));
    }
    classementB.sort(
        (PartantPronostic x, PartantPronostic y) => x.rang.compareTo(y.rang));

    final List<PartantPronostic> selectionB =
        classementB.take(nombreAffiche).toList(growable: false);
    final List<PartantPronostic> selectionA =
        classementA.take(nombreAffiche).toList(growable: false);

    // ── 5. ENTRÉES ET SORTIES — indépendantes des auras (§8, §9). ─────────
    final Set<String> numerosA =
        selectionA.map((PartantPronostic p) => p.numero).toSet();
    final Set<String> numerosB =
        selectionB.map((PartantPronostic p) => p.numero).toSet();

    //   ⚠️ DÉFAUT MESURÉ ET CORRIGÉ DANS CE TOUR. Cette liste itérait
    //      `classementB` / `classementA` ENTIERS : tout cheval absent de la
    //      sélection d'en face était publié comme « entrant » ou « sortant »,
    //      y compris ceux qui n'étaient ni dans l'une ni dans l'autre. Avec
    //      16 partants et 5 affichés, un simple mouvement de trois chevaux
    //      produisait ONZE « entrées » — un contresens sur §8, qui parle de la
    //      sélection affichée. La source correcte est la SÉLECTION.
    final List<MouvementSelection> mouvements = <MouvementSelection>[
      for (final PartantPronostic p in selectionB)
        if (!numerosA.contains(p.numero))
          MouvementSelection(
            numero: p.numero,
            entre: true,
            rangClassement: p.rang,
            aura: p.aura,
          ),
      for (final PartantPronostic p in selectionA)
        if (!numerosB.contains(p.numero))
          MouvementSelection(
            numero: p.numero,
            entre: false,
            rangClassement: p.rang,
            aura: _auraDe(classementB, p.numero),
          ),
    ];

    final SituationComparaison situation = _qualifierSituation(
      champEvolue: champEvolue,
      identique: _classementsIdentiques(classementA, classementB),
    );

    final bool verrouille = await _verrouPose(cleIdentite);

    return ProjectionPronostics(
      ligneInitiale: ligneInitiale,
      lignePmu: LignePronostic(
        entete: 'Pronostic IA + PMU',
        classementComplet: classementB,
        selection: selectionB,
        instant: instantB ?? a.instantT0,
        commentaire: _commentaire(
          situation: situation,
          instant: instantB,
          verrouille: verrouille,
        ),
      ),
      mouvements: mouvements,
      situation: situation,
      instantReferenceB: instantB,
      verrouille: verrouille,
      avertissements: avertissements,
      etatReference: EtatReferenceInitiale.disponible,
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  5.1 · ATTRIBUTION DE L'AURA — §10 à §14
  // ═══════════════════════════════════════════════════════════════════════

  /// L'attribution, DÉTERMINISTE et REPRODUCTIBLE (§26).
  ///
  /// La démonstration exigée est une **conjonction** de trois faits mesurés :
  ///   ① l'ajustement PROPRE au cheval (`differentiel`) est non nul et a un sens ;
  ///   ② son rang a RÉELLEMENT bougé ;
  ///   ③ les deux vont DANS LE MÊME SENS — c'est-à-dire que l'ajustement propre
  ///      contribue effectivement au mouvement observé.
  ///
  /// ⚠️ Aucune de ces trois conditions n'est suffisante seule :
  ///    • ② seul = simple remontée de position ⇒ aucune aura (§11) ;
  ///    • ① seul = score qui change sans effet sur le rang ⇒ aucune aura (§13) ;
  ///    • ③ contredit = contribution non démontrée ⇒ aucune aura (§3.1).
  static AttributionAura _attribuer({
    required int? rangA,
    required int rangB,
    required double differentiel,
    required bool champEvolue,
  }) {
    // ① Le champ a changé : la comparaison contrefactuelle n'est pas
    //    définissable sur deux champs différents. On ne fabrique rien.
    if (champEvolue) {
      return const AttributionAura(
        aura: Aura.aucune,
        motif: MotifAura.champModifie,
      );
    }

    // ② Le cheval n'existe pas dans l'état A : sa transition n'est pas
    //    comparable. Une entrée n'est PAS une amélioration (§9).
    if (rangA == null) {
      return const AttributionAura(
        aura: Aura.aucune,
        motif: MotifAura.partantAbsent,
      );
    }

    final bool differentielNonNul = differentiel.abs() > kEpsilonDifferentiel;
    final int deltaRang = rangA - rangB; // > 0 ⇒ le cheval a progressé
    final bool rangABouge = deltaRang != 0;

    // ③ Aucun ajustement propre : le mouvement, s'il existe, est mécanique.
    if (!differentielNonNul) {
      return AttributionAura(
        aura: Aura.aucune,
        motif: rangABouge
            ? MotifAura.deplacementMecanique
            : MotifAura.scoreSansEffetSurRang,
      );
    }

    // ④ Ajustement propre mais aucun mouvement de rang.
    if (!rangABouge) {
      return const AttributionAura(
        aura: Aura.aucune,
        motif: MotifAura.scoreSansEffetSurRang,
      );
    }

    // ⑤ Ajustement propre ET mouvement de rang : les deux doivent concorder.
    final bool concordent = (differentiel > 0 && deltaRang > 0) ||
        (differentiel < 0 && deltaRang < 0);

    if (!concordent) {
      return const AttributionAura(
        aura: Aura.aucune,
        motif: MotifAura.sensContradictoire,
      );
    }

    return differentiel > 0
        ? const AttributionAura(
            aura: Aura.jaune,
            motif: MotifAura.ameliorationIndividuelleDemontree,
          )
        : const AttributionAura(
            aura: Aura.rouge,
            motif: MotifAura.degradationIndividuelleDemontree,
          );
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  5.2 · EXPLICATIONS DÉTAILLÉES — §19
  // ═══════════════════════════════════════════════════════════════════════

  /// L'explication complète d'un cheval : TOUTES ses transitions successives.
  ///
  /// Réutilise `ConservationComparativeT0` (§20 : « Réutiliser
  /// `ConservationComparativeT0` ») — aucune règle n'est réécrite.
  ///
  /// ⚠️ Le cheval peut être ABSENT de la sélection affichée : c'est
  ///    précisément le cas d'un cheval SORTANT, dont l'évolution doit rester
  ///    consultable (§9, §19).
  Future<ExplicationCheval?> expliquer({
    required String cleIdentite,
    required String numero,
  }) async {
    final int? rangA = await _rangInitial(cleIdentite, numero);
    final List<Map<String, Object?>> etatsB = await _tousLesEtatsB(cleIdentite);

    if (etatsB.isEmpty) return null;

    final List<TransitionAffichee> transitions = <TransitionAffichee>[];
    for (final Map<String, Object?> brut in etatsB) {
      final Map<String, Object?>? contenu = _map(brut['contenu']);
      if (contenu == null) continue;
      final DateTime? instant =
          _parser(brut['instant_actualisation'] as String?);

      final double? brutT0;
      final double? brutT;
      final double? differentiel;
      final double? scoreNormalise;
      int? rang;

      double? trouveBrutT0;
      double? trouveBrutT;
      double? trouveDiff;
      double? trouveNorm;
      int? trouveRang;

      for (final Object? o
          in (contenu['scores'] as List?) ?? const <Object?>[]) {
        final Map<String, Object?>? m = _map(o);
        if (m == null || m['numero'] != numero) continue;
        trouveBrutT0 = _double(m['brut_t0']);
        trouveBrutT = _double(m['brut_t']);
        trouveDiff = _double(m['differentiel']);
        trouveNorm = _double(m['score_normalise']);
        trouveRang = _int(m['rang']);
        break;
      }

      brutT0 = trouveBrutT0;
      brutT = trouveBrutT;
      differentiel = trouveDiff;
      scoreNormalise = trouveNorm;
      rang = trouveRang;

      if (trouveRang == null) continue;

      transitions.add(TransitionAffichee(
        instant: instant,
        rang: rang,
        scoreNormalise: scoreNormalise,
        scoreBrutT0: brutT0,
        scoreBrutT: brutT,
        differentielPropre: differentiel,
        motif: _motifDeTransition(
          differentiel: differentiel,
          rangA: rangA,
          rangB: rang,
          champEvolue: contenu['champ_evolue'] == true,
        ),
      ));
    }

    if (transitions.isEmpty) return null;
    transitions.sort((TransitionAffichee x, TransitionAffichee y) {
      //   Un instant illisible ne se voit attribuer aucune date d'ordre : il
      //   est placé en fin de série et reste PUBLIÉ comme illisible, plutôt que
      //   d'être daté de l'époque Unix comme s'il s'agissait d'une vraie date.
      final DateTime? a = x.instant;
      final DateTime? b = y.instant;
      if (a == null && b == null) return 0;
      if (a == null) return 1;
      if (b == null) return -1;
      return a.compareTo(b);
    });

    return ExplicationCheval(
      cleIdentite: cleIdentite,
      numero: numero,
      rangInitial: rangA,
      transitions: transitions,
      verrouille: await _verrouPose(cleIdentite),
    );
  }

  /// Motif d'une transition, calculé par la MÊME fonction que les auras.
  ///
  /// ⚠️ Réutiliser `_attribuer` garantit qu'une transition passée et l'aura
  ///    affichée ne peuvent pas diverger : il n'y a qu'une seule règle.
  static MotifAura _motifDeTransition({
    required double? differentiel,
    required int? rangA,
    required int? rangB,
    required bool champEvolue,
  }) {
    if (champEvolue) return MotifAura.champModifie;
    if (rangA == null || rangB == null) return MotifAura.partantAbsent;
    if (differentiel == null) return MotifAura.donneeIllisible;
    return _attribuer(
      rangA: rangA,
      rangB: rangB,
      differentiel: differentiel,
      champEvolue: false,
    ).motif;
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  5.3 · OUTILS INTERNES — LECTURE SEULE
  // ═══════════════════════════════════════════════════════════════════════

  /// Relit l'état A par la FABRIQUE DE PRODUCTION (`PersistanceT0.relire`).
  ///
  /// ⚠️ Un `fromJson` direct ne verrait que le contenu JSON. `relire` exécute
  ///    en plus `_verifierCoherenceColonnes`, qui contrôle les colonnes ET les
  ///    **tables enfants** — exactement le défaut mesuré pendant É7. Recopier
  ///    l'instantané en contournant ce contrôle reviendrait à présenter comme
  ///    intègre une archive qui ne l'est pas (§20).
  Future<_EtatA> _relireA(String cleIdentite) async {
    try {
      final InstantaneT0? i = await PersistanceT0(_depot).relire(cleIdentite);
      if (i == null) {
        return const _EtatA(
          instantane: null,
          reference: EtatReferenceInitiale.manquante,
        );
      }
      return _EtatA(
        instantane: i,
        reference: EtatReferenceInitiale.disponible,
      );
    } on StateError {
      //   Contenu illisible ou incohérent avec ses colonnes : l'instantané
      //   existe mais n'est PAS intègre. On ne le répare pas (§20).
      return const _EtatA(
        instantane: null,
        reference: EtatReferenceInitiale.nonIntegre,
      );
    } catch (_) {
      return const _EtatA(
        instantane: null,
        reference: EtatReferenceInitiale.nonIntegre,
      );
    }
  }

  /// Tous les états B enregistrés, du plus ANCIEN au plus récent.
  ///
  /// ⚠️ `relireDerniere` ne suffit pas pour les évolutions SUCCESSIVES (§16) :
  ///    l'historique exige la série complète. On lit donc la table, sans rien
  ///    recalculer, et sans jamais écrire.
  Future<List<Map<String, Object?>>> _tousLesEtatsB(String cleIdentite) async {
    final List<Map<String, Object?>> lignes =
        await _depot.requeteBruteParametree(
      'SELECT a.id, a.instant_actualisation, a.contenu, a.champ_evolue '
      'FROM c56_actualisation a '
      'JOIN c56_pronostic_initial p ON p.id = a.id_pronostic_initial '
      'WHERE p.cle_identite = ? '
      'ORDER BY a.instant_actualisation ASC',
      <Object?>[cleIdentite],
    );
    return <Map<String, Object?>>[
      for (final Map<String, Object?> l in lignes)
        <String, Object?>{...l, 'contenu': _map(l['contenu'])},
    ];
  }

  Future<int?> _rangInitial(String cleIdentite, String numero) async {
    final _EtatA a = await _relireA(cleIdentite);
    final InstantaneT0? i = a.instantane;
    if (i == null) return null;
    for (final ScoreNormaliseT0 s in i.normalises) {
      if (s.numero == numero) return s.rangInitial;
    }
    return null;
  }

  /// Le verrou T−10 est-il posé ?
  ///
  /// ⚠️ La production n'écrit qu'UNE valeur dans `c56_verrou.etat` :
  ///    `'verrouille'` (`raccordement_t10.dart:660`, seul `INSERT` du dépôt).
  ///    La comparaison reste tolérante à la casse mais N'INVENTE pas d'état :
  ///    toute autre valeur — y compris vide — vaut « non verrouillé ».
  Future<bool> _verrouPose(String cleIdentite) async {
    final List<Map<String, Object?>> lignes =
        await _depot.requeteBruteParametree(
      'SELECT v.etat FROM c56_verrou v '
      'JOIN c56_pronostic_initial p ON p.id = v.id_pronostic_initial '
      'WHERE p.cle_identite = ? LIMIT 1',
      <Object?>[cleIdentite],
    );
    if (lignes.isEmpty) return false;
    final String? etat = (lignes.first['etat'] as String?)?.trim();
    if (etat == null || etat.isEmpty) return false;
    return etat.toLowerCase() == 'verrouille';
  }

  _EtatBPronostic _lireEtatB(Map<String, Object?> contenu) {
    final Map<String, _ScoreB> parNumero = <String, _ScoreB>{};
    for (final Object? o in (contenu['scores'] as List?) ?? const <Object?>[]) {
      final Map<String, Object?>? m = _map(o);
      if (m == null) continue;
      final Object? n = m['numero'];
      if (n is! String) continue;
      final double? norm = _double(m['score_normalise']);
      final int? rang = _int(m['rang']);
      if (norm == null || rang == null) continue;
      // ★ É10 renforcée / PC-13 (E10-03) : un brut ou un différentiel absent
      //   n'est plus remplacé par 0,0. Un différentiel de 0,0 est une MESURE
      //   (« aucun ajustement propre ») ; l'afficher pour une valeur illisible
      //   attribuait un motif mécanique à une donnée qu'on n'a pas pu lire.
      parNumero[n] = _ScoreB(
        numero: n,
        rang: rang,
        scoreNormalise: norm,
        brutT: _double(m['brut_t']),
        differentiel: _double(m['differentiel']),
      );
    }
    return _EtatBPronostic(parNumero: parNumero);
  }

  static SituationComparaison _qualifierSituation({
    required bool champEvolue,
    required bool identique,
  }) {
    if (identique) return SituationComparaison.analyseSansEvolution;
    return SituationComparaison.analyseAvecEvolution;
  }

  static bool _classementsIdentiques(
    List<PartantPronostic> a,
    List<PartantPronostic> b,
  ) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].numero != b[i].numero) return false;
    }
    return true;
  }

  /// Le commentaire de la ligne 2 — couche DISTINCTE du classement verrouillé
  /// (§3.5). Il peut évoluer sans jamais réécrire le classement.
  static String? _commentaire({
    required SituationComparaison situation,
    required DateTime? instant,
    required bool verrouille,
  }) {
    switch (situation) {
      case SituationComparaison.analyseSansEvolution:
        final String h = instant == null
            ? ''
            : ' — dernière actualisation : '
                '${_heure(instant)}';
        return 'Aucun changement$h';
      case SituationComparaison.analyseAvecEvolution:
        final String h = instant == null
            ? ''
            : 'Dernière actualisation : '
                '${_heure(instant)}';
        final String v = verrouille
            ? 'Pronostic verrouillé à T−10.'
            : 'Pronostic susceptible d\'évoluer jusqu\'à T−10.';
        return '$h — $v';
      case SituationComparaison.sansDonneesPmu:
        return 'En attente des données PMU';
      case SituationComparaison.actualisationNonRealisee:
        return 'Actualisation PMU non effectuée';
      case SituationComparaison.verrouillageNormal:
        return 'Verrouillage non normal';
      case SituationComparaison.courseAnnulee:
        return 'Course annulée';
    }
  }

  static Aura _auraDe(List<PartantPronostic> classementB, String numero) {
    for (final PartantPronostic p in classementB) {
      if (p.numero == numero) return p.aura;
    }
    return Aura.aucune;
  }

  static int? _rangDe(List<PartantPronostic> classementA, String numero) {
    for (final PartantPronostic p in classementA) {
      if (p.numero == numero) return p.rang;
    }
    return null;
  }

  static double? _brutDe(InstantaneT0 a, String numero) {
    for (final ScoreBrutT0 b in a.bruts) {
      if (b.numero == numero) return b.scoreBrut;
    }
    return null;
  }

  static LignePronostic _ligneVide(String entete) => LignePronostic(
        entete: entete,
        classementComplet: const <PartantPronostic>[],
        selection: const <PartantPronostic>[],
        instant: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );

  static String _heure(DateTime d) {
    final DateTime l = d.toLocal();
    return '${l.hour.toString().padLeft(2, '0')} h '
        '${l.minute.toString().padLeft(2, '0')}';
  }

  static Map<String, Object?>? _map(Object? o) {
    if (o is Map) return o.cast<String, Object?>();
    if (o is String) {
      try {
        final Object? d = jsonDecode(o);
        if (d is Map) return d.cast<String, Object?>();
      } catch (_) {/* illisible ⇒ null, jamais une map fabriquée */}
    }
    return null;
  }

  static double? _double(Object? o) => o is num ? o.toDouble() : null;

  static int? _int(Object? o) => o is num ? o.toInt() : null;

  static DateTime? _parser(String? iso) {
    if (iso == null) return null;
    return DateTime.tryParse(iso)?.toUtc();
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  6. OBJETS DE SUPPORT
// ═══════════════════════════════════════════════════════════════════════════

/// Le résultat d'une attribution d'aura, avec son motif.
class AttributionAura {
  const AttributionAura({required this.aura, required this.motif});

  final Aura aura;
  final MotifAura motif;

  @override
  String toString() => 'AttributionAura(${aura.name}, ${motif.name})';
}

/// Une transition telle qu'affichée dans la fenêtre explicative (§19).
class TransitionAffichee {
  const TransitionAffichee({
    required this.instant,
    required this.rang,
    required this.scoreNormalise,
    required this.scoreBrutT0,
    required this.scoreBrutT,
    required this.differentielPropre,
    required this.motif,
  });

  /// Instant RÉEL du changement, tel que persisté. `null` si illisible — et
  /// alors PUBLIÉ, jamais remplacé par l'heure courante.
  final DateTime? instant;

  final int? rang;

  /// Score normalisé à cet instant (§3.4 : « afficher les scores NORMALISÉS »).
  final double? scoreNormalise;

  /// Score brut à T₀ — le contexte nécessaire pour interpréter une variation.
  final double? scoreBrutT0;

  /// Score brut à cet instant.
  final double? scoreBrutT;

  /// Ajustement propre à cet instant. C'est ce qui DÉMONTRE la cause.
  final double? differentielPropre;

  final MotifAura motif;

  bool get aUneAura =>
      motif == MotifAura.ameliorationIndividuelleDemontree ||
      motif == MotifAura.degradationIndividuelleDemontree;

  @override
  String toString() => 'TransitionAffichee(${instant?.toIso8601String()}, '
      'rang $rang, ${motif.name})';
}

/// L'explication COMPLÈTE d'un cheval, sur toute la durée de la course.
///
/// ⚠️ **DONNÉE ABSENTE, MESURÉE ET PUBLIÉE — RÉSERVE §20.**
///
///    §19 demande « le numéro **et le nom** du cheval ». Or
///    `[MESURÉ]` `InstantaneT0.champ` ne conserve QUE des numéros :
///    `ChampT0` (instantane_t0.dart:215) porte `numerosAnalyses`,
///    `nombrePartants`, `numerosNonPartants` — **aucun nom**. Les huit tables
///    `c56_*` ne contiennent donc nulle part le nom d'un partant.
///
///    Ce n'est PAS une négligence de ce service : la donnée n'a jamais été
///    conservée par les LOTS 1 et 2. §20 interdit de la reconstruire
///    rétroactivement, interdit un stockage parallèle, et interdit une
///    migration de schéma sans autorisation. L'écran affiche donc le NUMÉRO,
///    qui est l'identité réelle disponible dans `c56_*`, et n'invente aucun
///    nom. Obtenir le nom exigerait une décision explicite de votre part
///    (extension du champ conservé), qui sort du périmètre d'É8.
class ExplicationCheval {
  const ExplicationCheval({
    required this.cleIdentite,
    required this.numero,
    required this.rangInitial,
    required this.transitions,
    required this.verrouille,
  });

  final String cleIdentite;
  final String numero;

  /// Rang initial RÉEL dans le classement complet. `null` si le cheval n'était
  /// pas analysé à T₀ — on ne l'invente pas (§9).
  final int? rangInitial;

  /// Transitions successives, de la plus ancienne à la plus récente (§16).
  final List<TransitionAffichee> transitions;

  final bool verrouille;

  /// Le rang FINAL affiché pour ce cheval, `null` si aucune transition.
  int? get rangFinal => transitions.isEmpty ? null : transitions.last.rang;

  /// Le motif le PLUS RÉCENT — celui qui détermine l'aura affichée.
  MotifAura? get motifCourant =>
      transitions.isEmpty ? null : transitions.last.motif;

  bool get aUneAuraCourante =>
      motifCourant == MotifAura.ameliorationIndividuelleDemontree ||
      motifCourant == MotifAura.degradationIndividuelleDemontree;

  /// Le nombre de positions gagnées (positif) ou perdues (négatif) depuis T₀.
  ///
  /// `null` si le rang initial ou final est inconnu : une variation ne se
  /// calcule pas sur une absence.
  int? get progressionTotale {
    final int? fin = rangFinal;
    if (rangInitial == null || fin == null) return null;
    return rangInitial! - fin;
  }

  /// `true` si le cheval a connu PLUSIEURS évolutions (§16).
  bool get aEvolutionsSuccessives => transitions.length > 1;
}

/// Lecture interne de l'état A : l'instantané (s'il est intègre) ET l'état de
/// la référence. Les deux sont nécessaires : « absent » et « altéré » ne se
/// présentent pas de la même façon à l'utilisateur (§20).
class _EtatA {
  const _EtatA({required this.instantane, required this.reference});

  final InstantaneT0? instantane;
  final EtatReferenceInitiale reference;
}

/// Lecture interne d'un état B.
class _EtatBPronostic {
  const _EtatBPronostic({required this.parNumero});

  final Map<String, _ScoreB> parNumero;

  bool get estVide => parNumero.isEmpty;
}

class _ScoreB {
  const _ScoreB({
    required this.numero,
    required this.rang,
    required this.scoreNormalise,
    required this.brutT,
    required this.differentiel,
  });

  final String numero;
  final int rang;
  final double scoreNormalise;

  /// `null` si la valeur conservée est absente ou illisible.
  final double? brutT;
  final double? differentiel;
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★ CHANTIER 56 / LOT 3 / É9 — DÉCLINAISON D'UNE PROJECTION COMPLÈTE
//
//  ── LE PROBLÈME QUE CETTE EXTENSION RÉSOUT ────────────────────────────────
//
//  `projeter()` prend `nombreAffiche` en paramètre parce que `LignePronostic`
//  PORTE la sélection (`selection`) en plus du classement complet. Cette
//  sélection dépend du nombre de chevaux attendu par l'écran : un TOP3 et un
//  TOP5 ne peuvent pas sortir de la même projection sans erreur.
//
//  §3 de la consigne d'É9 interdit explicitement « un cache de projections
//  limitées indexé uniquement par course » : un TOP3 ne doit jamais être
//  retourné à un consommateur demandant un TOP5.
//
//  ── LA SOLUTION RETENUE, SANS NOUVELLE ARCHITECTURE ───────────────────────
//
//  On SÉPARE ce qui est commun de ce qui est propre à l'écran :
//
//    • le CLASSEMENT COMPLET authentique (ligne 1 et ligne 2), les auras, les
//      mouvements, la situation, le verrou : identiques pour tous les écrans ;
//    • la SÉLECTION affichée : dérivée par `take(n)`, sans aucun recalcul.
//
//  `decouper(n)` reconstruit une `ProjectionPronostics` à partir des MÊMES
//  objets `PartantPronostic` — par simple sous-liste — et rejoue les mouvements
//  sur le nouveau découpage. Aucune aura n'est réattribuée : les objets sont
//  partagés, pas recopiés avec un nouveau calcul.
//
//  ⚠️ Le cache de la source commune (voir `source_projections.dart`) ne stocke
//     donc QUE la projection complète, dont `nombreAffiche` est la valeur la
//     plus grande demandée. La sélection de chaque écran en est extraite.
//     Un `n` SUPÉRIEUR à ce qui a été chargé n'est PAS servi tronqué : la
//     source recharge, ou refuse. C'est cette règle qui interdit le défaut
//     « TOP3 rendu à un TOP5 ».
// ═══════════════════════════════════════════════════════════════════════════

extension DecoupageProjection on ProjectionPronostics {
  /// Le plus grand nombre de chevaux pour lequel cette projection peut servir
  /// un écran. `0` si aucun classement n'est disponible.
  int get profondeurDisponible {
    final int a = ligneInitiale.classementComplet.length;
    final int b = lignePmu.classementComplet.length;
    if (a == 0 || b == 0) return 0;
    return a < b ? a : b;
  }

  /// `true` si cette projection peut servir une sélection de [n] chevaux.
  bool peutServir(int n) => n > 0 && profondeurDisponible >= n;

  /// Décline la projection pour un écran demandant [n] chevaux.
  ///
  /// ⚠️ Ne recrée AUCUNE règle : la sélection est une sous-liste du classement
  ///    complet, et les mouvements sont rejoués par comparaison d'ensembles sur
  ///    les nouvelles sélections (± la fonction du service, à l'identique).
  ProjectionPronostics decouper(int n) {
    if (n <= 0) return this;
    List<PartantPronostic> prendre(List<PartantPronostic> c) =>
        c.length <= n ? c : c.sublist(0, n);

    final List<PartantPronostic> selectionA =
        prendre(ligneInitiale.classementComplet);
    final List<PartantPronostic> selectionB =
        prendre(lignePmu.classementComplet);

    // Les mouvements sont REJOUÉS sur les nouvelles sélections, avec la même
    // règle que le service : une entrée = présent en B et absent de A ; une
    // sortie = présent en A et absent de B. Aucune aura n'est recalculée :
    // `auraDe` lit celle déjà portée par le classement complet.
    final Set<String> numerosA =
        selectionA.map((PartantPronostic p) => p.numero).toSet();
    final Set<String> numerosB =
        selectionB.map((PartantPronostic p) => p.numero).toSet();
    Aura auraDe(String numero) {
      for (final PartantPronostic p in lignePmu.classementComplet) {
        if (p.numero == numero) return p.aura;
      }
      return Aura.aucune;
    }

    final List<MouvementSelection> mouvements = <MouvementSelection>[
      for (final PartantPronostic p in selectionB)
        if (!numerosA.contains(p.numero))
          MouvementSelection(
            numero: p.numero,
            entre: true,
            rangClassement: p.rang,
            aura: p.aura,
          ),
      for (final PartantPronostic p in selectionA)
        if (!numerosB.contains(p.numero))
          MouvementSelection(
            numero: p.numero,
            entre: false,
            rangClassement: p.rang,
            aura: auraDe(p.numero),
          ),
    ];

    return ProjectionPronostics(
      ligneInitiale: LignePronostic(
        entete: ligneInitiale.entete,
        classementComplet: ligneInitiale.classementComplet,
        selection: selectionA,
        instant: ligneInitiale.instant,
        commentaire: ligneInitiale.commentaire,
      ),
      lignePmu: LignePronostic(
        entete: lignePmu.entete,
        classementComplet: lignePmu.classementComplet,
        selection: selectionB,
        instant: lignePmu.instant,
        commentaire: lignePmu.commentaire,
      ),
      mouvements: mouvements,
      situation: situation,
      instantReferenceB: instantReferenceB,
      verrouille: verrouille,
      avertissements: avertissements,
      etatReference: etatReference,
    );
  }
}
