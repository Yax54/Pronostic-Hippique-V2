// ═══════════════════════════════════════════════════════════════════
//  MODÈLES ZONE-TURF v8.0
//  Généré par Lot 1 — ELO + Entraîneur + Tendance + Forme 12 courses
// ═══════════════════════════════════════════════════════════════════
// ═══════════════════════════════════════════════════════════════════
//  MODÈLES ZONE-TURF — v8.0 (Lot 1 : ELO + Entraîneur + Tendance)
//
//  NOUVEAUTÉS v8.0 :
//   • EloScore : score ELO dynamique par cheval (remplace score statique)
//   • scoreEntraineur : taux de réussite de l'entraîneur (nouveau critère L)
//   • getTendance() : détecte ↑ hausse / ↓ baisse / → stable sur 12 courses
//   • eloRating / eloNbCourses dans ZtPartant
//   • IaCalibrationRegistry inchangé (compatibilité)
// ═══════════════════════════════════════════════════════════════════

// ★ RM-05-a1 (14/12/2026) — Import ADDITIF : les verdicts de cote.
//   Ce fichier n'importait rien. Le module d'admissibilité n'importe que
//   `dart:core` : aucune dépendance nouvelle n'entre dans la chaîne de
//   `ZtPartant` (les modèles ne tirent donc pas le service par ricochet).
import '../services/admissibilite_cote_pmu.dart'
    show AdmissibiliteCote, ProvenanceCote;
// ★ AUDIT 24/12/2026 — CONSTAT A14 : l'ORIGINE de la valeur du critère R.
//   Import ADDITIF, même nature que le précédent : le module n'importe RIEN
//   (énumération + helpers purs), donc les modèles ne tirent aucun service.
import '../services/disponibilite_mouvement_r.dart'
    show DisponibiliteMouvementR;

// dart:math non utilisé directement dans ce fichier

// ─── Registre de calibration IA ─────────────────────────────────────────────
class IaCalibrationRegistry {
  static double _calibrationScore = 50.0;
  static void update(double score) {
    _calibrationScore = score.clamp(10.0, 90.0);
  }

  static double get value => _calibrationScore;
}

// ─── Résultat complet d'une course ──────────────────────────────────────────
class ResultatCourse {
  final List<int> arriveeOfficielle;
  final List<int> disqualifies;
  final Map<int, String> statutsPartants;

  /// ★ LOT B-2 bis — GROUPES OFFICIELS EXACTS (`List<List<int>>`).
  ///
  /// `arriveeOfficielle` est un APLATISSEMENT. Elle ne peut pas représenter
  /// deux chevaux ex æquo : `[5, 7]` et `[7, 5]` y sont indiscernables et le
  /// rang de chacun devient indéterminable. Ce champ porte donc la structure
  /// exacte publiée par l'API, groupes préservés.
  ///
  /// `null` = groupes NON CONNUS (aucune donnée, ou structure invalide).
  /// Ne jamais en déduire une absence d'ex æquo.
  final List<List<int>>? arriveeGroupes;

  /// ★ LOT B-2 bis — caractère définitif, tel que fourni par l'API.
  /// `null` = inconnu. Aucune valeur par défaut : on n'affirme jamais
  /// « définitif » sans que l'API le dise.
  final bool? arriveeDefinitive;

  const ResultatCourse({
    required this.arriveeOfficielle,
    this.disqualifies = const [],
    this.statutsPartants = const {},
    this.arriveeGroupes,
    this.arriveeDefinitive,
  });
  bool get aDesDisqualifies => disqualifies.isNotEmpty;

  /// `true` s'il y a au moins un ex æquo parmi les groupes CONNUS.
  /// `false` si les groupes sont inconnus : on n'affirme pas l'absence.
  bool get aDesExAequo => arriveeGroupes?.any((g) => g.length > 1) ?? false;

  String get resumeDisq {
    if (disqualifies.isEmpty) return '';
    return 'DISQ : ${disqualifies.map((n) => 'N°$n').join(', ')}';
  }
}

// ─── Score ELO d'un cheval ───────────────────────────────────────────────────
// Stocké dans EloService, passé au ZtPartant lors du calcul IA
class EloScore {
  final String nomCheval;
  final double rating; // Score ELO courant (défaut 1500)
  final int nbCourses; // Nombre de courses analysées
  final double variationMois; // Variation sur les 30 derniers jours (+/-)

  const EloScore({
    required this.nomCheval,
    this.rating = 1500.0,
    this.nbCourses = 0,
    this.variationMois = 0.0,
  });

  // ★ ARB-A8 — CONVERSION UNIQUE, par délégation à [noteEloDepuisRating].
  //
  //   ⚠️ DÉFAUT CORRIGÉ : cette classe portait `((rating − 1200) / 8)` sans
  //      aucune bascule, donc une SECONDE formule de production. Doc d'origine
  //      annonçait « ELO 1200 → 20 » alors que le code donnait 0 : la
  //      description et le calcul divergeaient déjà. Les deux sont remplacés.
  //   ⚠️ Conséquence du défaut, mesurée : un cheval dont on ne savait rien
  //      (repli `rating: 1500`) recevait 37,5 / 100 — une note PÉNALISANTE
  //      présentée comme une évaluation, au lieu de la neutralité 50.
  double get scoreNormalise => noteEloDepuisRating(rating);

  // Label de niveau
  String get niveau {
    if (rating >= 1800) return '⭐ Elite';
    if (rating >= 1650) return '🔥 Très bon';
    if (rating >= 1550) return '✅ Bon';
    if (rating >= 1450) return '📊 Moyen';
    return '⚠️ Faible';
  }

  Map<String, dynamic> toJson() => {
        'nom': nomCheval,
        'rating': rating,
        'nb': nbCourses,
        'var': variationMois,
      };

  factory EloScore.fromJson(Map<String, dynamic> j) => EloScore(
        nomCheval: j['nom'] as String? ?? '',
        rating: (j['rating'] as num?)?.toDouble() ?? 1500.0,
        nbCourses: j['nb'] as int? ?? 0,
        variationMois: (j['var'] as num?)?.toDouble() ?? 0.0,
      );
}

// ─── Tendance de forme ───────────────────────────────────────────────────────
enum TendanceForme { hausse, stable, baisse, insuffisant }

// ─── Partant ─────────────────────────────────────────────────────────────────
class ZtPartant {
  final String numero;
  final String nom;
  final String driver;
  final String entraineur;
  final String proprietaire;
  final String gains;
  final String record;
  final String musique;
  final String cote;
  // ★ RM-05-a1 (14/12/2026) — IDENTIFICATION DE L'ÉTAT DE LA COTE.
  //
  //   DÉFAUT MESURÉ : `cote == ''` signifie indifféremment « le PMU n'a rien
  //   publié », « la donnée n'avait pas d'horodatage exploitable », « la
  //   donnée était temporellement inadmissible » ou « le champ était
  //   réellement vide ». `_scoreCote` rend 50,0 dans tous ces cas, ce qui est
  //   le contrat historique et N'EST PAS modifié. Mais un diagnostic ou une
  //   expérimentation ne pouvait pas distinguer une absence d'une exclusion :
  //   il aurait compté « cote manquante » là où la cote existait et avait été
  //   écartée par une borne temporelle.
  //
  //   Ces deux champs sont ADDITIFS : aucun consommateur existant ne les lit,
  //   aucune formule ne les utilise. `cote` garde exactement son rôle.
  final AdmissibiliteCote? coteAdmissibilite;
  final ProvenanceCote? coteProvenance;
  final String ageSexe;

  // Champs enrichissement IA
  final String musiqueDistanceSpecifique;
  final double poids;
  final int placeDepartInt;
  final int joursRepos;
  final String hippodromeActuel;
  final String statsJockeyCsv;
  final String statsHippodromeCsv;
  final String statutPmu;

  // ★ v8.0 : Stats entraîneur — "nom|%vic|%plc|nbCourses30j"
  final String statsEntraineurCsv;

  // ★ v8.0 : ELO — rating ELO du cheval (0 = inconnu)
  final double eloRating;
  final int eloNbCourses;
  final double eloVariationMois;

  // ★ v9.0 : Nouveaux critères amélioration IA
  // N — Terrain : "bon|3|2|1" = nb courses sur terrain bon|victoires|top3|top5
  //              Terrains : "bon", "souple", "lourd", "tres_lourd", "sable"
  //              Format : "terrain|nbC|nbV|nbTop3"
  final String statsTerrainCsv;
  // P — Poids porté total en kg (déjà dans poids, renommé pour clarté)
  // Q — Gains sur 12 derniers mois pour la progression (en euros)
  //
  //   D-10 : le champ reste un `int` pour ne casser aucune sérialisation
  //   existante. `gainsDernierAnDisponible` porte l'information qui manquait :
  //   un zéro peut être AUTHENTIQUE (l'API a répondu zéro) ou signifier
  //   ABSENT (l'API n'a rien fourni). Les deux états étaient confondus, ce qui
  //   avait conduit à fabriquer la valeur. `gainsDernierAnSource` conserve la
  //   provenance exacte de la donnée (« pmu_gainsSaison », « pmu_gainsAnnee »
  //   ou « absent »).
  final int gainsDernierAn;

  /// `true` si et seulement si la valeur provient réellement d'une réponse PMU.
  final bool gainsDernierAnDisponible;

  /// Provenance de `gainsDernierAn`. « absent » ⇒ aucune observation.
  final String gainsDernierAnSource;

  // ─── IDENTITÉ DU CHEVAL (D-11) ────────────────────────────────────────────
  //
  //   Le moteur IA ne recevait AUCUN identifiant de cheval : `ZtPartant`
  //   n'en portait aucun, alors que le PMU publie `idCheval` sur 100 % des
  //   partants mesurés (471/471), valeur exactement `'<nom>-<mère>-<père>'`
  //   dans 471/471 cas. La chaîne d'identité se rompait donc ici, avant même
  //   d'atteindre les observations et les statistiques.
  //
  //   Ces champs sont TRANSMIS, pas fusionnés : aucune jointure n'est faite
  //   sur leur seule base (§7, D-11).

  /// Identifiant authentique publié par le fournisseur, s'il existe.
  final String idFournisseur;

  /// Niveau d'identité effectivement atteint (`fournisseur`, `composite`,
  /// `provisoire`), au sens de `NiveauIdentite`. Chaîne vide si non renseigné.
  final String niveauIdentite;

  // Scores IA calculés
  late final double scoreIA;
  late final String labelIA;
  late final String explicationIA;
  late final int rang;

  ZtPartant({
    required this.numero,
    required this.nom,
    required this.driver,
    required this.entraineur,
    required this.proprietaire,
    required this.gains,
    required this.record,
    required this.musique,
    required this.cote,
    this.coteAdmissibilite, // ★ RM-05-a1 : état observable de la cote
    this.coteProvenance,    // ★ RM-05-a1 : directe ou référence
    required this.ageSexe,
    this.musiqueDistanceSpecifique = '',
    this.poids = 0.0,
    this.placeDepartInt = 0,
    this.joursRepos = 0,
    this.hippodromeActuel = '',
    this.statsJockeyCsv = '',
    this.statsHippodromeCsv = '',
    this.statutPmu = 'PARTANT',
    this.statsEntraineurCsv = '', // ★ v8.0
    this.eloRating = 0.0, // ★ v8.0 : 0 = inconnu
    this.eloNbCourses = 0, // ★ v8.0
    this.eloVariationMois = 0.0, // ★ v8.0
    this.statsTerrainCsv = '', // ★ v9.0 : terrain
    this.gainsDernierAn = 0, // ★ v9.0 : progression
    this.gainsDernierAnDisponible = false, // D-10 : absent ≠ zéro authentique
    this.gainsDernierAnSource = 'absent', // D-10 : provenance
    this.idFournisseur = '', // D-11 : identité du fournisseur
    this.niveauIdentite = '', // D-11 : niveau atteint
    double? scoreIA,
    String? labelIA,
    String? explicationIA,
    int? rang,
  }) {
    this.scoreIA = scoreIA ?? 0.0;
    this.labelIA = labelIA ?? '';
    this.explicationIA = explicationIA ?? '';
    this.rang = rang ?? 0;
  }

  factory ZtPartant.fromJson(Map<String, dynamic> j) => ZtPartant(
        numero: j['num']?.toString() ?? '?',
        nom: j['cheval'] as String? ?? '?',
        driver: j['driver'] as String? ?? '',
        entraineur: j['entraineur'] as String? ?? '',
        musiqueDistanceSpecifique: j['musique_dist'] as String? ?? '',
        poids: (j['poids'] as num?)?.toDouble() ?? 0.0,
        placeDepartInt: j['place_depart'] as int? ?? 0,
        joursRepos: j['jours_repos'] as int? ?? 0,
        hippodromeActuel: j['hippodrome_actuel'] as String? ?? '',
        statsJockeyCsv: j['stats_jockey_csv'] as String? ?? '',
        statsHippodromeCsv: j['stats_hippo_csv'] as String? ?? '',
        statutPmu: j['statut_pmu'] as String? ?? 'PARTANT',
        proprietaire: j['proprietaire'] as String? ?? '',
        gains: j['gains'] as String? ?? '',
        record: j['record'] as String? ?? '',
        musique: j['musique'] as String? ?? '',
        cote: j['cote'] as String? ?? '',
        ageSexe: j['age_sexe'] as String? ?? '',
        statsEntraineurCsv: j['stats_entr_csv'] as String? ?? '', // ★ v8.0
        eloRating: (j['elo_r'] as num?)?.toDouble() ?? 0.0, // ★ v8.0
        eloNbCourses: j['elo_nb'] as int? ?? 0, // ★ v8.0
        eloVariationMois: (j['elo_v'] as num?)?.toDouble() ?? 0.0, // ★ v8.0
        statsTerrainCsv: j['stats_terrain_csv'] as String? ?? '', // ★ v9.0
        gainsDernierAn: j['gains_an'] as int? ?? 0, // ★ v9.0
        // D-10 : compatibilité ascendante. Les JSON anciens n'ont pas
        // `gains_dispo` ; on ne peut pas affirmer que leur valeur est
        // authentique, donc on la laisse indisponible pour le critère, tout
        // en conservant le nombre pour l'affichage.
        gainsDernierAnDisponible: j['gains_dispo'] as bool? ?? false,
        gainsDernierAnSource: j['gains_src'] as String? ?? 'absent',
        scoreIA: (j['score_ia'] as num?)?.toDouble() ?? 0.0,
        labelIA: j['label_ia'] as String? ?? '',
        explicationIA: j['explication_ia'] as String? ?? '',
        rang: j['rang'] as int? ?? 0,
        // ★ CHANTIER 63 — L'IDENTITÉ DU CHEVAL (D-11) ÉTAIT PERDUE PAR LA
        //   SÉRIALISATION DANS LES DEUX SENS.
        //
        //   DÉFAUT MESURÉ : `ZtPartant` porte `idFournisseur` et
        //   `niveauIdentite` (l.183, l.187), renseignés par le programme PMU
        //   (`zone_turf_service.dart` l.1564). Ni `toJson()` ni `fromJson()`
        //   ne les transmettaient. Tout passage par JSON — cache local, retour
        //   d'isolate, sauvegarde/restauration — les remettait à `''`.
        //
        //   CONSÉQUENCE MESURÉE, pas supposée : trois consommateurs lisent
        //   `p.idFournisseur` (`zone_turf_service.dart` l.1617, l.3282 ;
        //   `surveillance_elo_coordination.dart` l.346). Les deux premiers
        //   alimentent `ResolveurIdentite` et les associations entraîneur ; le
        //   troisième REFUSE une correspondance ELO quand deux identités
        //   fournisseur divergent. Identité vidée ⇒ ce refus ne peut plus
        //   s'exercer : le garde-fou devient inerte, silencieusement.
        //
        //   ⚠️ RESTAURATION DE LA TRANSMISSION UNIQUEMENT. Aucune règle du
        //      résolveur, du rapprochement, des homonymes ou de l'ELO n'est
        //      touchée. Aucun identifiant n'est inventé : clé absente ⇒ `''`,
        //      qui est la valeur « inconnu » déjà traitée par les appelants
        //      (`.isNotEmpty`). Aucun recalcul rétroactif.
        idFournisseur: j['id_fournisseur'] as String? ?? '',
        niveauIdentite: j['niveau_identite'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'num': numero, 'cheval': nom, 'driver': driver,
        'entraineur': entraineur, 'proprietaire': proprietaire,
        'gains': gains, 'record': record, 'musique': musique,
        'cote': cote, 'age_sexe': ageSexe,
        'musique_dist': musiqueDistanceSpecifique,
        'poids': poids, 'place_depart': placeDepartInt,
        'jours_repos': joursRepos, 'hippodrome_actuel': hippodromeActuel,
        'stats_jockey_csv': statsJockeyCsv,
        'stats_hippo_csv': statsHippodromeCsv,
        'statut_pmu': statutPmu,
        'stats_entr_csv': statsEntraineurCsv, // ★ v8.0
        'elo_r': eloRating, // ★ v8.0
        'elo_nb': eloNbCourses, // ★ v8.0
        'elo_v': eloVariationMois, // ★ v8.0
        'stats_terrain_csv': statsTerrainCsv, // ★ v9.0
        'gains_an': gainsDernierAn, // ★ v9.0
        'gains_dispo': gainsDernierAnDisponible, // D-10
        'gains_src': gainsDernierAnSource, // D-10
        'score_ia': scoreIA, 'label_ia': labelIA,
        'explication_ia': explicationIA, 'rang': rang,
        // ★ CHANTIER 63 — symétrie avec `fromJson` (identité D-11).
        'id_fournisseur': idFournisseur,
        'niveau_identite': niveauIdentite,
      };

  // ── Numéro entier ──────────────────────────────────────────────────
  int get numInt {
    try {
      return int.parse(numero);
    } catch (_) {
      return 999;
    }
  }

  // ── Gains en entier ───────────────────────────────────────────────
  int get gainsInt {
    final cleaned = gains.replaceAll(RegExp(r'[^\d]'), '');
    return int.tryParse(cleaned) ?? 0;
  }

  // ══════════════════════════════════════════════════════════════════
  //  LECTURE DE LA MUSIQUE — VARIANTE V-M3, UNIQUE EN PRODUCTION
  //
  //  DÉFAUT MESURÉ DANS LE PARSEUR HISTORIQUE
  //  ────────────────────────────────────────
  //  Le jeton `0` — « arrivé au-delà de la 9ᵉ place » au sens PMU — était
  //  traduit en `position: 99, estNonPartant: true`. Or `scoreForme` fait
  //  `if (s.estNonPartant) continue;` : une course RÉELLEMENT COURUE et
  //  PERDUE était donc **exclue silencieusement** de la note de forme, comme
  //  si le cheval n'avait pas participé. Le cheval était récompensé pour
  //  avoir mal couru — l'inverse de ce que le critère doit mesurer.
  //
  //  Les suffixes d'obstacle `s`, `c`, `o` n'étaient pas lus non plus :
  //  `3s` (3ᵉ sur les haies) ne produisait aucun jeton en Steeple.
  //
  //  CORRECTION (V-M3)
  //  ─────────────────
  //  · `0` → position 10, **performance réelle** (`estNonPartant: false`) ;
  //  · suffixes `s`, `c`, `o` lus, comme `a`/`m`/`h`/`p` ;
  //  · `T`, `R` (tombé, rétrogradé) comptés comme incidents, comme A/D/B ;
  //  · les parenthèses d'année restent ignorées.
  //
  //  ⚠️ La position 10 est une CATÉGORIE, pas une dixième place exacte : le
  //     PMU ne publie pas le rang au-delà de 9. Le contrat de points
  //     (`pos > 8 → 6 pts`) est inchangé : la valeur numérique exacte n'a
  //     aucun effet sur la note.
  //
  //  UNIFICATION DU 14/12/2026 — ARB-A7 / chantier V-M3
  //  ────────────────────────────────────────────────────
  //  · LECTURE UNIQUE. Ce parseur ne consulte plus AUCUNE bascule et
  //    n'accepte plus AUCUN mode : il n'existe qu'une seule lecture en
  //    production. Un booléen `true` en production laissait croire que deux
  //    comportements coexistaient — c'était le défaut d'architecture.
  //  · La lecture v9.92 (jeton `0` exclu, suffixes d'obstacle ignorés, `A`
  //    seul incident) n'est PLUS dans ce fichier : elle est FIGÉE dans
  //    `lib/services/laboratoire/lecture_musique_v992.dart`, strictement
  //    isolée, sans aucun consommateur de production. Garde structurelle :
  //    `test/arb_a7_musique_vm3_test.dart` A7-5.
  //  · Les notes DÉJÀ ENREGISTRÉES gardent leur valeur : rien n'est
  //    recalculé rétroactivement. La rupture est estampillée sur chaque
  //    pronostic par `kVersionFormuleCriteres = 'vm3-2026-12-14'`, relu par
  //    le Laboratoire.
  //  · Aucun retour arrière par drapeau n'est plus offert : un changement de
  //    règle de lecture se traite désormais par une NOUVELLE version de
  //    formule, pas par un booléen dormant en production.
  static List<({int position, bool estPenalite, bool estNonPartant})>
      _parserMusique(String musique) {
    if (musique.isEmpty) return [];
    // ★ V-M3 : suffixes `a`m`h`p` + obstacles `s`c`o`.
    const String suff = '[amhpsco]';
    const String incidents = '([AaTtRr]$suff)|([Dd]$suff)|([Bb]$suff)';
    final tokenRegex = RegExp(
      '(\\()|(\\))|$incidents|(0$suff)|(1\\d$suff|[2-9]\\d$suff|[1-9]$suff)',
      caseSensitive: true,
    );
    bool inParentheses = false;
    final result = <({int position, bool estPenalite, bool estNonPartant})>[];
    for (final m in tokenRegex.allMatches(musique)) {
      if (m.group(1) != null) {
        inParentheses = true;
        continue;
      }
      if (m.group(2) != null) {
        inParentheses = false;
        continue;
      }
      if (inParentheses) continue;
      if (m.group(6) != null) {
        // ★ V-M3 — `0` = arrivé AU-DELÀ DE LA 9ᵉ PLACE : une course réellement
        //   courue et perdue, donc une PERFORMANCE, pas un non-partant.
        //   ⚠️ 10 est une CATÉGORIE (le PMU ne publie pas le rang au-delà de 9),
        //      et `pos > 8 → 6 pts` : la valeur exacte est sans effet.
        result.add((position: 10, estPenalite: false, estNonPartant: false));
      } else if (m.group(3) != null ||
          m.group(4) != null ||
          m.group(5) != null) {
        // Arrêté, tombé, rétrogradé, disqualifié : pénalité réelle
        result.add((position: 99, estPenalite: true, estNonPartant: false));
      } else if (m.group(7) != null) {
        final raw = m.group(7)!;
        final pos = int.tryParse(raw.substring(0, raw.length - 1)) ?? 99;
        result.add((position: pos, estPenalite: false, estNonPartant: false));
      }
    }
    return result;
  }

  /// Positions seules, dans l'ordre de lecture (incidents = 99), telles que la
  /// PRODUCTION les lit. Sert aux contrôles de conformité : la lecture v9.92
  /// n'est plus rejouable ici, elle est figée dans le module du Laboratoire
  /// (`positionsMusiqueV992`).
  static List<int> positionsMusiquePourControle(String musique) {
    return _parserMusique(musique).map((e) => e.position).toList();
  }

  // ── Score forme 0-100 ─────────────────────────────────────────────
  double get scoreForme {
    if (musique.isEmpty) return 30.0;
    final sorties = _parserMusique(musique);
    if (sorties.isEmpty) return 30.0;
    final recent = sorties.take(5).toList();
    final weights = [1.0, 0.78, 0.60, 0.46, 0.34];
    double total = 0;
    double totalWeight = 0;
    for (int i = 0; i < recent.length; i++) {
      final s = recent[i];
      final w = i < weights.length ? weights[i] : 0.15;
      if (s.estNonPartant) continue; // ★ v9.92 : non-partant ignoré
      if (s.estPenalite) {
        totalWeight += w;
        continue;
      }
      final pos = s.position;
      double pts;
      if (pos == 1) {
        pts = 100;
      } else if (pos == 2) {
        pts = 78;
      }
      else if (pos == 3) {
        pts = 60;
      }
      else if (pos <= 5) {
        pts = 35;
      }
      else if (pos <= 8) {
        pts = 18;
      }
      else {
        pts = 6;
      }
      total += pts * w;
      totalWeight += w;
    }
    return (totalWeight > 0 ? total / totalWeight : 30.0).clamp(0.0, 100.0);
  }

  // ── Nombre victoires récentes ──────────────────────────────────────
  int get nbVictoiresRecentes {
    final sorties = _parserMusique(musique);
    return sorties
        .take(6)
        .where((s) => !s.estPenalite && !s.estNonPartant && s.position == 1)
        .length;
  }

  // ── Record en secondes ─────────────────────────────────────────────
  double get recordEnSecondes {
    // ★ v9.92 : supporte les dixièmes de seconde Trot ("1'15"4 ou 1'154)
    final m = RegExp(r"(\d+)'(\d{2})(?:[\x22\x27]?(\d))?").firstMatch(record);
    if (m == null) return 9999.0;
    final minutes = double.parse(m.group(1)!);
    final secondes = double.parse(m.group(2)!);
    final dixieme = m.group(3) != null ? double.parse(m.group(3)!) / 10.0 : 0.0;
    return minutes * 60 + secondes + dixieme;
  }

  // ── Cote décimale ─────────────────────────────────────────────────
  double get coteDecimale {
    if (cote.isEmpty) return 99.0;
    return double.tryParse(cote.replaceAll(',', '.')) ?? 99.0;
  }

  // ── copyWith ──────────────────────────────────────────────────────
  ZtPartant copyWith({
    double? scoreIA,
    String? labelIA,
    String? explicationIA,
    int? rang,
    String? musiqueDistanceSpecifique,
    int? joursRepos,
    String? hippodromeActuel,
    String? statsJockeyCsv,
    String? statsHippodromeCsv,
    String? statutPmu,
    String? statsEntraineurCsv, // ★ v8.0
    double? eloRating, // ★ v8.0
    int? eloNbCourses, // ★ v8.0
    double? eloVariationMois, // ★ v8.0
    String? statsTerrainCsv, // ★ v9.0
    int? gainsDernierAn, // ★ v9.0
    // D-10 : la provenance suit la valeur dans la copie. Sans cela, un
    // partant copié perdrait la distinction absent / zéro authentique et
    // redeviendrait indistinguable.
    bool? gainsDernierAnDisponible,
    String? gainsDernierAnSource,
    // ★ LOT Z2-D — le score du critère R doit SURVIVRE à la copie.
    //
    //   DÉFAUT MESURÉ (`test/z2_reproduction_n1_coursekey_test.dart`, Z2-D) :
    //   `IaPronosticEngine.analyserCourse()` écrit `p.scoreMouvementCote`
    //   AVANT de calculer les scores, puis retourne des `ZtPartant` produits
    //   par CE `copyWith`. Le champ n'étant pas recopié, chaque partant rendu
    //   retombait à sa valeur par défaut 50.0 (« neutre / hors fenêtre ») :
    //   mesuré 75.0 → 50.0. Le critère R (6 % du score) alimentait donc
    //   correctement le CALCUL mais arrivait neutralisé à l'AFFICHAGE
    //   (`fiche_cheval_screen.dart:549`) et au libellé de tendance
    //   (`labelMouvementCote`, ci-dessous).
    //
    //   ⚠️ AUCUN SCORE IA N'EST MODIFIÉ PAR CETTE LIGNE. Le score est lu par
    //      `_calculerScoreBrutEtCriteres` (`ia_pronostic_engine.dart:263`,
    //      `final scoreMouvCote = p.scoreMouvementCote;`) à partir du partant
    //      d'ORIGINE, AVANT tout `copyWith` (l.78 et l.139). Recopier le champ
    //      dans la copie ne peut donc pas changer un score : cela restitue
    //      seulement une valeur d'affichage. Mesuré avant/après sur la même
    //      course : scores identiques au chiffre près.
    //
    //   `null` = non fourni ⇒ la valeur de l'original est conservée, comme
    //   pour les autres champs de cette méthode.
    double? scoreMouvementCote, // ★ LOT Z2-D
    // ★ AUDIT 24/12/2026 — CONSTAT A14 : l'ORIGINE suit la valeur dans la
    //   copie. Sans cette ligne, `analyserCourse*` (qui termine par un
    //   `copyWith`) restituerait la valeur du critère R mais PERDRAIT sa
    //   disponibilité — exactement le défaut Z2-D, un cran plus loin.
    DisponibiliteMouvementR? disponibiliteMouvementR,
    // ★ CHANTIER 63 — L'IDENTITÉ DU CHEVAL (D-11) DOIT SURVIVRE À LA COPIE.
    //
    //   DÉFAUT MESURÉ : ce `copyWith` est le constructeur de copie utilisé par
    //   `IaPronosticEngine.analyserCourse()` pour produire les partants
    //   enrichis. Il énumère 30 champs et n'incluait ni `idFournisseur` ni
    //   `niveauIdentite`. Chaque partant rendu par une analyse arrivait donc
    //   avec une identité VIDE, y compris quand la source PMU la fournissait.
    //
    //   Conséquences mesurées sur les consommateurs existants :
    //     • `zone_turf_service.dart` l.1617 et l.3282 alimentent
    //       `ResolveurIdentite` et les associations entraîneur avec
    //       `p.idFournisseur` — l'identité transmise était vide ;
    //     • `surveillance_elo_coordination.dart` l.346 n'écarte une
    //       correspondance ELO que si les DEUX identités sont non vides : une
    //       identité vidée rend ce garde-fou inerte.
    //
    //   ⚠️ RESTAURATION DE LA TRANSMISSION SEULE. Aucun identifiant n'est
    //      inventé, aucune règle de rapprochement, d'homonymie ou d'ELO n'est
    //      modifiée. `null` ⇒ valeur de l'original conservée, comme partout
    //      dans cette méthode.
    String? idFournisseur,
    String? niveauIdentite,
  }) {
    return ZtPartant(
      numero: numero, nom: nom, driver: driver, entraineur: entraineur,
      proprietaire: proprietaire, gains: gains, record: record,
      musique: musique, cote: cote, ageSexe: ageSexe, poids: poids,
      // ★ RM-05-a1 — L'ÉTAT DE LA COTE DOIT SURVIVRE À LA COPIE, comme
      //   `idFournisseur` a dû y survivre (chantier 63). Ce `copyWith` est
      //   celui qu'utilise `IaPronosticEngine.analyserCourse` pour produire
      //   les partants enrichis : sans cette ligne, l'état serait perdu dès
      //   la première analyse et le diagnostic ne verrait plus jamais qu'une
      //   cote a été écartée.
      coteAdmissibilite: coteAdmissibilite,
      coteProvenance: coteProvenance,
      placeDepartInt: placeDepartInt,
      idFournisseur: idFournisseur ?? this.idFournisseur, // ★ CHANTIER 63
      niveauIdentite: niveauIdentite ?? this.niveauIdentite, // ★ CHANTIER 63
      musiqueDistanceSpecifique:
          musiqueDistanceSpecifique ?? this.musiqueDistanceSpecifique,
      joursRepos: joursRepos ?? this.joursRepos,
      hippodromeActuel: hippodromeActuel ?? this.hippodromeActuel,
      statsJockeyCsv: statsJockeyCsv ?? this.statsJockeyCsv,
      statsHippodromeCsv: statsHippodromeCsv ?? this.statsHippodromeCsv,
      statutPmu: statutPmu ?? this.statutPmu,
      statsEntraineurCsv: statsEntraineurCsv ?? this.statsEntraineurCsv,
      eloRating: eloRating ?? this.eloRating,
      eloNbCourses: eloNbCourses ?? this.eloNbCourses,
      eloVariationMois: eloVariationMois ?? this.eloVariationMois,
      statsTerrainCsv: statsTerrainCsv ?? this.statsTerrainCsv, // ★ v9.0
      gainsDernierAn: gainsDernierAn ?? this.gainsDernierAn, // ★ v9.0
      gainsDernierAnDisponible:
          gainsDernierAnDisponible ?? this.gainsDernierAnDisponible, // D-10
      gainsDernierAnSource: gainsDernierAnSource ?? this.gainsDernierAnSource,
      scoreIA: scoreIA ?? this.scoreIA,
      labelIA: labelIA ?? this.labelIA,
      explicationIA: explicationIA ?? this.explicationIA,
      rang: rang ?? this.rang,
    )
      // ★ LOT Z2-D — recopie HORS du constructeur : `scoreMouvementCote`
      //   n'est pas un paramètre du constructeur `ZtPartant` mais un champ
      //   MUTABLE initialisé à 50.0. Le passer au constructeur écraserait
      //   toujours la valeur de l'original ; on l'affecte donc après coup,
      //   et uniquement si l'appelant en fournit une.
      ..scoreMouvementCote = scoreMouvementCote ?? this.scoreMouvementCote
      // ★ A14 : l'origine survit à la copie, comme la valeur (Z2-D).
      ..disponibiliteMouvementR =
          disponibiliteMouvementR ?? this.disponibiliteMouvementR;
  }

  // ── estHorsCourse ─────────────────────────────────────────────────
  bool get estHorsCourse {
    final s = statutPmu.toUpperCase();
    return s == 'DISQUALIFIE' ||
        s == 'NON_PARTANT' ||
        s == 'ARRETE' ||
        s == 'TOMBE' ||
        s == 'ABANDONNE' ||
        s == 'DISTANCE' ||
        s == 'DISQUALIFIED' ||
        s == 'RETRAIT';
  }

  // ── Score forme distance spécifique ──────────────────────────────
  double get scoreFormeDistanceSpecifique {
    final muse = musiqueDistanceSpecifique.isNotEmpty
        ? musiqueDistanceSpecifique
        : musique;
    if (muse.isEmpty) return 40.0;
    final sorties = _parserMusique(muse);
    if (sorties.isEmpty) return 40.0;
    final recent = sorties.take(5).toList();
    final weights = [1.0, 0.80, 0.62, 0.48, 0.35];
    double total = 0;
    double wTotal = 0;
    for (int i = 0; i < recent.length; i++) {
      final s = recent[i];
      final w = i < weights.length ? weights[i] : 0.20;
      if (s.estNonPartant) continue; // ★ v9.92
      if (s.estPenalite) {
        wTotal += w;
        continue;
      }
      final pos = s.position;
      double pts;
      if (pos == 1) {
        pts = 100;
      } else if (pos == 2) {
        pts = 82;
      }
      else if (pos == 3) {
        pts = 66;
      }
      else if (pos <= 5) {
        pts = 50;
      }
      else if (pos <= 8) {
        pts = 33;
      }
      else {
        pts = 15;
      }
      total += pts * w;
      wTotal += w;
    }
    final bonus = musiqueDistanceSpecifique.isNotEmpty ? 8.0 : 0.0;
    return ((wTotal > 0 ? total / wTotal : 40.0) + bonus).clamp(0.0, 100.0);
  }

  // ── Score hippodrome ──────────────────────────────────────────────
  double get scoreHippodrome {
    if (statsHippodromeCsv.isEmpty) return 50.0;
    final parts = statsHippodromeCsv.split('|');
    if (parts.length < 3) return 50.0;
    final nbCourses = int.tryParse(parts[0]) ?? 0;
    final nbVict = int.tryParse(parts[1]) ?? 0;
    final nbTop3 = int.tryParse(parts[2]) ?? 0;
    if (nbCourses <= 0) return 50.0;
    if (nbCourses < 3) return 55.0;
    final tauxVict = nbVict / nbCourses;
    final tauxTop3 = nbTop3 / nbCourses;
    final scoreVict = (tauxVict * 200.0).clamp(0.0, 100.0);
    final scoreTop3 = (tauxTop3 * 125.0).clamp(0.0, 100.0);
    final score = scoreVict * 0.60 + scoreTop3 * 0.40;
    final bonusData = (nbCourses >= 10) ? 5.0 : (nbCourses >= 6 ? 2.0 : 0.0);
    return (score + bonusData).clamp(0.0, 100.0);
  }

  // ── Score repos ───────────────────────────────────────────────────
  double get scoreRepos {
    if (joursRepos <= 0) return 50.0;
    const ancres = [
      (j: 0, s: 50.0),
      (j: 7, s: 18.0),
      (j: 14, s: 72.0),
      (j: 21, s: 96.0),
      (j: 28, s: 90.0),
      (j: 35, s: 80.0),
      (j: 50, s: 62.0),
      (j: 70, s: 40.0),
      (j: 90, s: 22.0),
      (j: 120, s: 10.0),
    ];
    final d = joursRepos.toDouble();
    if (d <= ancres.first.j) return ancres.first.s;
    if (d >= ancres.last.j) return ancres.last.s;
    for (int i = 0; i < ancres.length - 1; i++) {
      final a = ancres[i];
      final b = ancres[i + 1];
      if (d >= a.j && d <= b.j) {
        final t = (d - a.j) / (b.j - a.j);
        return (a.s + t * (b.s - a.s)).clamp(0.0, 100.0);
      }
    }
    return 10.0;
  }

  // ── Jockey taux victoire ──────────────────────────────────────────
  double get jockeyTauxVictoire {
    if (statsJockeyCsv.isEmpty) return -1;
    final parts = statsJockeyCsv.split('|');
    if (parts.length < 2) return -1;
    return double.tryParse(parts[1]) ?? -1;
  }

  // ── Jockey taux place ─────────────────────────────────────────────
  double get jockeyTauxPlace {
    if (statsJockeyCsv.isEmpty) return -1;
    final parts = statsJockeyCsv.split('|');
    if (parts.length < 3) return -1;
    return double.tryParse(parts[2]) ?? -1;
  }

  // ★ v8.0 ── Score entraîneur ───────────────────────────────────────
  // Format statsEntraineurCsv : "nom|%vic|%plc|nbCourses30j|%vic7j|nb7j"
  // ex: "FABRE A.|22|48|35|40|5" → 22% vic 30j, 48% plc, 35 courses,
  //     40% victoire sur les 7 derniers jours (5 courses) → en forme !
  // ★ v9.92 POINT 7 : forme court terme (7j) détectée et bonifiée
  double get scoreEntraineur {
    if (statsEntraineurCsv.isEmpty) return 50.0;
    final parts = statsEntraineurCsv.split('|');
    if (parts.length < 2) return 50.0;
    final tauxVic = double.tryParse(parts[1]) ?? -1;
    if (tauxVic < 0) return 50.0;
    final tauxPlc =
        parts.length >= 3 ? (double.tryParse(parts[2]) ?? 0.0) : 0.0;
    final nb30j = parts.length >= 4 ? (int.tryParse(parts[3]) ?? 0) : 0;
    // ★ v9.92 : taux victoire 7 derniers jours (signal court terme)
    final tauxVic7j =
        parts.length >= 5 ? (double.tryParse(parts[4]) ?? -1.0) : -1.0;
    final nb7j = parts.length >= 6 ? (int.tryParse(parts[5]) ?? 0) : 0;

    double score = 0.0;
    // Taux victoire 30j (contribution 55%)
    if (tauxVic >= 22) {
      score += 55.0;
    } else if (tauxVic >= 18) {
      score += 47.0;
    }
    else if (tauxVic >= 15) {
      score += 40.0;
    }
    else if (tauxVic >= 12) {
      score += 33.0;
    }
    else if (tauxVic >= 10) {
      score += 26.0;
    }
    else if (tauxVic >= 7) {
      score += 18.0;
    }
    else {
      score += 10.0;
    }
    // Taux placé (contribution 25%)
    if (tauxPlc >= 50) {
      score += 25.0;
    } else if (tauxPlc >= 42) {
      score += 21.0;
    }
    else if (tauxPlc >= 35) {
      score += 17.0;
    }
    else if (tauxPlc >= 28) {
      score += 13.0;
    }
    else {
      score += 7.0;
    }
    // Bonus activité 30j (5%)
    if (nb30j >= 30) {
      score += 5.0;
    } else if (nb30j >= 15) {
      score += 3.0;
    }
    else if (nb30j >= 5) {
      score += 1.0;
    }
    // ★ v9.92 : Bonus forme court terme 7j (15% max)
    // Entraîneur avec ≥3 courses cette semaine et taux > historique → en forme
    if (tauxVic7j >= 0 && nb7j >= 3) {
      final surperformance = tauxVic7j - tauxVic; // écart vs historique
      if (surperformance >= 15) {
        score += 15.0; // très en forme
      } else if (surperformance >= 8) {
        score += 10.0; // en forme
      }
      else if (surperformance >= 3) {
        score += 5.0; // légèrement en forme
      }
      else if (surperformance <= -15) {
        score -= 8.0; // en baisse de forme
      }
    }
    return score.clamp(0.0, 100.0);
  }

  // ★ v8.0 ── Score ELO normalisé ────────────────────────────────────
  // 0 = pas de données ELO → retour neutre 50
  //
  // ═══════════════════════════════════════════════════════════════════════
  //  ★ ARB-A8 — RECENTRAGE SUR LA VALEUR INITIALE (V-E1), APPLIQUÉ.
  //
  //  DÉFAUT MESURÉ (`20_variantes_criteres.log`, repris dans
  //  `ARBITRAGES_MATHEMATIQUES_PRESENTATION_INTEGRALE_20261213.md` §ARB-A8) :
  //  l'ELO de base vaut 1 500, mais la note était `(rating − 1200) / 8`. Un
  //  cheval à la valeur INITIALE recevait donc 37,5 au lieu du neutre 50.
  //  Conséquence mesurée : **99,5 % des chevaux connus étaient notés SOUS la
  //  note neutre**, et un cheval inconnu (50) était mieux noté qu'un cheval
  //  dont on savait quelque chose. Le critère PÉNALISAIT l'expérience.
  //
  //  CORRECTION : `50 + (rating − 1500) / 8`. Même pente (donc le classement
  //  des chevaux connus entre eux est INCHANGÉ — la transformation est
  //  affine), mais le point neutre tombe sur la valeur initiale.
  //
  //  ⚠️ AUCUN RECALCUL HISTORIQUE. Les ELO accumulés par `EloService` ne sont
  //  pas touchés ; seule la TRADUCTION rating → note change. Les pronostics
  //  passés gardent les notes qu'ils ont enregistrées.
  //
  //  ⚠️ EFFET SUR LE PRONOSTIC : mesuré NUL (Δ log-loss −0,0003
  //  [−0,0011 ; +0,0006]) — le critère pèse 3,6 %. C'est une correction de
  //  JUSTESSE, pas un gain de performance. La présenter autrement serait faux.
  //
  //  Bascule [kArbA8EloCentre] : `false` restaure exactement l'ancienne
  //  formule, pour que la comparaison soit possible et le retour arrière sûr.
  // ═══════════════════════════════════════════════════════════════════════
  /// ★ ARB-A8 — UNIQUE formule de production, par délégation.
  ///
  /// ⚠️ Plus de bascule, plus de second chemin : le calcul vit dans
  ///    [noteEloDepuisRating] et NULLE PART ailleurs.
  double get scoreElo => noteEloDepuisRating(eloRating);

  // ★ v9.0 ── N. Score terrain ────────────────────────────────────────
  // Format statsTerrainCsv : "terrain|nbC|nbV|nbTop3"
  // Ex: "bon|8|3|6" → 8 courses sur terrain bon, 3 victoires, 6 top3
  // Retourne un score 0-100 basé sur les perf sur CE type de terrain
  double scoreTerrain(String terrainCourse) {
    if (statsTerrainCsv.isEmpty || terrainCourse.isEmpty) return 50.0;
    // Parser les entrées (plusieurs terrains séparés par ';')
    final entries = statsTerrainCsv.split(';');
    for (final entry in entries) {
      final parts = entry.split('|');
      if (parts.length < 4) continue;
      final terrainStocke = parts[0].toLowerCase().trim();
      final terrainNorm = _normaliserTerrain(terrainCourse);
      if (terrainStocke != terrainNorm) continue;
      final nbC = int.tryParse(parts[1]) ?? 0;
      final nbV = int.tryParse(parts[2]) ?? 0;
      final nbT3 = int.tryParse(parts[3]) ?? 0;
      if (nbC <= 0) return 50.0;
      if (nbC < 2) return 55.0; // peu de données → légèrement positif
      final tauxVic = nbV / nbC;
      final tauxTop3 = nbT3 / nbC;
      final scoreVic = (tauxVic * 200.0).clamp(0.0, 100.0);
      final scoreTop3 = (tauxTop3 * 130.0).clamp(0.0, 100.0);
      final score = scoreVic * 0.55 + scoreTop3 * 0.45;
      final bonusData = nbC >= 8 ? 5.0 : (nbC >= 4 ? 2.0 : 0.0);
      return (score + bonusData).clamp(0.0, 100.0);
    }
    return 50.0; // terrain inconnu → neutre
  }

  /// Normalisation de la clé de terrain, côté CONSOMMATEUR.
  ///
  /// ★ CHANTIER ALIMENTATION — ALIGNEMENT SUR LE PRODUCTEUR.
  ///
  /// ⚠️ DÉFAUT MESURÉ. Cette fonction est appliquée à `course.piste`, donc à
  ///    une clé DÉJÀ normalisée par `_normaliserTerrainPmu`. Elle la
  ///    re-normalisait avec des règles différentes, ce qui rompait l'égalité
  ///    stricte exigée par `scoreTerrain` :
  ///      • `tres_lourd` → `lourd` (la branche testait 'tres' sans accent alors
  ///        que la clé reçue contient 'très') ;
  ///      • `sable` était produit à la place de la vraie clé `psf_standard`.
  ///
  ///    Les deux côtés produisent désormais la MÊME clé pour la même entrée.
  ///    Aucun barème n'est modifié : seule la conversion est rendue cohérente.
  static String _normaliserTerrain(String t) {
    final lower = t.toLowerCase();
    // ⚠️ ORDRE CRITIQUE. Cette fonction reçoit une clé DÉJÀ normalisée
    //    (`tres_lourd`, avec underscore). Tester 'très lourd' avant le
    //    remplacement des underscores laissait passer `tres_lourd` dans la
    //    branche `lourd` → la clé devenait `lourd`, différente de celle du
    //    stockage. On rétablit donc les espaces AVANT de tester.
    final canon = lower.replaceAll('_', ' ');
    if (canon.contains('très lourd') || canon.contains('tres lourd')) {
      return 'tres_lourd';
    }
    if (lower.contains('lourd')) return 'lourd';
    if (lower.contains('souple')) return 'souple';
    if (lower.contains('bon')) return 'bon';
    if (lower.contains('sable')) return 'sable';
    // Une piste synthétique reste une piste synthétique : elle n'est ni
    // « bon » ni « sable ». La clé doit être identique à celle du stockage.
    if (lower.contains('psf')) return lower.replaceAll(' ', '_');
    if (lower.contains('piste')) return 'sable';
    return lower.replaceAll(' ', '_');
  }

  // ★ v9.0 ── O. Divergence forme/cote (détection coup préparé) ───────
  // Si scoreForme élevé MAIS cote élevée → cheval sous-coté → bonus
  // Si scoreForme faible ET cote faible → faux favori → malus
  double get scoreDivergenceFormeCote {
    final sf = scoreFormeLong;
    final c = coteDecimale;
    if (c <= 0 || c >= 99) return 50.0;

    // ★ v9.90 : Seuil abaissé 5.0→2.5 — les favoris modérés (cote 2.5-5) peuvent
    // aussi être sous-cotés et c'est précisément là où le signal est le plus utile.
    if (c < 2.5) return 50.0;

    // Cote attendue approximative selon la forme (modèle log inversé)
    // scoreForme=80 → cote attendue ~3-4, scoreForme=40 → cote attendue ~10-15
    final coteAttendue =
        (100.0 / (sf.clamp(10.0, 90.0) / 10.0)).clamp(1.5, 50.0);
    final ratio =
        coteAttendue / c.clamp(2.5, 99.0); // ★ v9.90 : aligné avec seuil 2.5
    // ratio > 2 : cote réelle très supérieure à ce qu'on attend → sous-coté → bonus fort
    // ratio 1.3-2 : légèrement sous-coté → petit bonus
    // ratio 0.7-1.3 : cohérent → neutre
    // ratio < 0.7 : sur-coté (faux favori) → malus
    if (ratio >= 2.5) return 90.0;
    if (ratio >= 2.0) return 80.0;
    if (ratio >= 1.5) return 68.0;
    if (ratio >= 1.2) return 58.0;
    if (ratio >= 0.8) return 50.0;
    if (ratio >= 0.6) return 38.0;
    return 25.0; // faux favori clair
  }

  // ★ v9.0 ── P. Score poids porté ─────────────────────────────────────
  // Ne s'applique qu'au galop (plat + obstacles)
  // Compare le poids de ce cheval au poids moyen du champ
  // Poids plus léger = avantage
  double scorePoids(double poidsMoyenChamp) {
    if (poids <= 0 || poidsMoyenChamp <= 0) return 50.0;
    final delta = poidsMoyenChamp - poids; // positif = ce cheval est plus léger
    // Chaque kg de différence = ~2-3 longueurs en galop (règle empirique)
    if (delta >= 4.0) return 85.0;
    if (delta >= 2.5) return 73.0;
    if (delta >= 1.0) return 62.0;
    if (delta >= -0.5) return 50.0;
    if (delta >= -2.0) return 38.0;
    if (delta >= -3.5) return 27.0;
    return 15.0;
  }

  // ── Diagnostic d'alimentation du critère progression (D-27, §9) ────
  //
  //   Rend visible ce qui était silencieux : le critère utilise-t-il une
  //   donnée authentique, ou rend-il sa neutralité faute de donnée ?
  //   Purement observationnel — ne modifie aucun score.
  String get diagnosticProgression {
    if (!gainsDernierAnDisponible) {
      return 'Donnée absente : aucune valeur de gains récents fournie par le '
          'PMU. Le critère applique son comportement neutre existant '
          '(âge + tendance uniquement). Aucune valeur n\'est fabriquée.';
    }
    if (gainsDernierAn <= 0) {
      return 'Zéro AUTHENTIQUE fourni par le PMU ($gainsDernierAnSource) : '
          'conservé tel quel. Aucune différence de traitement avec une '
          'absence au niveau du calcul, mais la provenance est tracée.';
    }
    final total = gainsInt;
    if (total <= 0) {
      return 'Gains récents authentiques ($gainsDernierAn EUR) mais gains '
          'carrière absents : le ratio de progression n\'est pas calculable.';
    }
    final ratio = gainsDernierAn / total;
    return 'Donnée authentique ($gainsDernierAnSource) : '
        '$gainsDernierAn EUR sur $total EUR de carrière '
        '= ratio ${ratio.toStringAsFixed(3)}.';
  }

  // ★ v9.0 ── Q. Score progression de carrière ─────────────────────────
  // Basé sur l'âge + la dynamique des gains sur l'année passée
  // gainsDernierAn = gains des 12 derniers mois en euros
  double get scoreProgression {
    // Extraire l'âge depuis ageSexe (ex: "H4" = hongre 4 ans, "M3" = mâle 3 ans)
    final ageMatch = RegExp(r'\d+').firstMatch(ageSexe);
    final age = ageMatch != null ? int.tryParse(ageMatch.group(0)!) ?? 0 : 0;

    double score = 50.0;

    // 1. Bonus/malus âge — chevaux 3-5 ans sont en phase de progression
    if (age == 3) {
      score += 12.0; // jeune en plein développement
    } else if (age == 4) {
      score += 8.0; // pic de progression
    }
    else if (age == 5) {
      score += 4.0; // encore en hausse possible
    }
    else if (age == 6) {
      score += 0.0; // stable
    }
    else if (age == 7) {
      score -= 3.0; // légère décrue
    }
    else if (age >= 8) {
      score -= 8.0; // déclin probable
    }

    // 2. Gains dernière année vs gains totaux (ratio progression)
    //
    //    ⚠️ D-10 — SEULE LA DISPONIBILITÉ CHANGE, PAS LA FORMULE.
    //       Avant : le bloc s'exécutait dès que `gainsDernierAn > 0`, valeur
    //       qui pouvait avoir été FABRIQUÉE à 20 % des gains carrière par le
    //       producteur. Le critère recevait donc une observation inexistante.
    //       Après : le bloc exige `gainsDernierAnDisponible`, c'est-à-dire une
    //       valeur réellement fournie par le PMU. Les seuils, les bonus et la
    //       structure du calcul sont INCHANGÉS au chiffre près.
    //
    //       Un zéro AUTHENTIQUE (`gainsDernierAnDisponible == true` et
    //       `gainsDernierAn == 0`) ne satisfait pas `gainsDernierAn > 0` et
    //       n'entre donc pas dans le bloc : c'est le comportement existant,
    //       conservé tel quel, et il n'est remplacé par aucune invention.
    final gainsTotal = gainsInt;
    if (gainsDernierAnDisponible && gainsTotal > 0 && gainsDernierAn > 0) {
      // Si les gains de l'an dernier représentent une forte fraction des gains totaux
      // → le cheval progresse vite (a beaucoup gagné récemment)
      final ratioAnnee = gainsDernierAn / gainsTotal.toDouble();
      if (ratioAnnee >= 0.40) {
        score += 15.0; // 40%+ des gains en 1 an → très actif
      } else if (ratioAnnee >= 0.25) {
        score += 8.0;
      }
      else if (ratioAnnee >= 0.15) {
        score += 3.0;
      }
      else if (ratioAnnee < 0.05) {
        score -= 5.0; // peu actif récemment
      }
    }

    // 3. Bonus tendance forme haussière (cohérence avec scoreFormeLong)
    if (tendanceForme == TendanceForme.hausse) score += 6.0;
    if (tendanceForme == TendanceForme.baisse) score -= 4.0;

    return score.clamp(0.0, 100.0);
  }

  // ★ v9.92 ── R. Score mouvement de cote ──────────────────────────────
  // Alimenté par CoteTrackerService en temps réel.
  // Valeur par défaut : 50.0 (neutre) = hors fenêtre ou pas encore de données.
  // Dans la fenêtre 30 min : remplacé par le vrai score basé sur la variation.
  // Stocké comme champ mutable car mis à jour en cours de course.
  double scoreMouvementCote = 50.0;

  /// ★ AUDIT 24/12/2026 — CONSTAT A14 : ORIGINE de `scoreMouvementCote`.
  ///
  /// DÉFAUT MESURÉ AVANT CE CHAMP : la valeur 50,0 désignait à la fois une
  /// observation RÉELLE et stable (barème `MouvementCote.scoreIA`,
  /// `return 50.0; // Stable`), un substitut « hors fenêtre » et une donnée
  /// absente. `labelMouvementCote` en déduisait « hors fenêtre » pour les
  /// trois, donc un mouvement authentiquement mesuré et stable était présenté
  /// comme ABSENT, et une absence recevait la même note de critère qu'une
  /// mesure.
  ///
  /// ⚠️ CHAMP ADDITIF. Aucune formule ne le lit, aucune valeur numérique n'est
  ///    changée (50,0 reste 50,0 dans le calcul composite), le poids du
  ///    critère R et son barème sont intacts.
  ///
  /// `null` = origine non déclarée : c'est le cas des partants construits hors
  /// moteur (JSON historique, tests), pour lesquels on ne fabrique aucune
  /// provenance — les consommateurs retombent alors sur le comportement
  /// antérieur.
  DisponibiliteMouvementR? disponibiliteMouvementR;

  /// ★ AUDIT 25/12/2026 — ARBITRAGE A14 §3 : LA VALEUR EFFECTIVEMENT UTILISÉE
  /// DANS LE CALCUL, distincte de la valeur BRUTE observée.
  ///
  /// ── LES QUATRE NOTIONS QUE CE CHAMP SÉPARE ────────────────────────────────
  ///   1. la VALEUR BRUTE observée ............ `scoreMouvementCote` (conservée
  ///      pour la traçabilité, inchangée : un barème mesuré reste un barème
  ///      mesuré) ;
  ///   2. sa PROVENANCE ....................... `disponibiliteMouvementR` ;
  ///   3. son ADMISSIBILITÉ TEMPORELLE ........ portée par la provenance
  ///      (`temporellementInadmissible` = preuve acquise après le verrou T−10) ;
  ///   4. la VALEUR EFFECTIVEMENT UTILISÉE .... CE getter, seul lu par le
  ///      calcul composite.
  ///
  /// ── DÉFAUT MESURÉ QUE CETTE DISTINCTION CORRIGE ───────────────────────────
  ///   `_calculerScoreBrutEtCriteres` lisait `p.scoreMouvementCote` sans
  ///   regarder la provenance. Une preuve datée après T−10 — donc déclarée
  ///   `temporellementInadmissible` — pesait donc dans le score composite
  ///   EXACTEMENT comme une observation admissible. Mesuré le 25/12/2026 :
  ///   `scoresBrutsV6` rendait 61,94212097024857 pour un critère R
  ///   `temporellementInadmissible` à 90,0 — identique à un 90,0 `observee`, et
  ///   différent du neutre 61,733179255016736.
  ///
  /// ── CE QUI EST NEUTRALISÉ, ET À QUELLE VALEUR ─────────────────────────────
  ///   Seul `temporellementInadmissible` est neutralisé, à 50,0 — la valeur
  ///   neutre du contrat historique (`cote_tracker_service.dart`, `return 50.0;
  ///   // Stable`) et la politique déjà déclarée par la production
  ///   (`mouvCoteAdmissibleOuNeutre`, ARB-51). Aucune autre provenance n'est
  ///   touchée : une observation réellement admissible, une observation stable
  ///   calculée, un substitut neutre ou une absence gardent exactement la
  ///   valeur qu'elles portaient.
  ///
  /// ── CE QUI N'EST PAS TOUCHÉ ───────────────────────────────────────────────
  ///   · le barème `MouvementCote.scoreIA` ;
  ///   · le poids du critère R (table brute 0,06 / poids effectifs) ;
  ///   · la formule composite des 19 critères ;
  ///   · la normalisation, les classements, les seuils D4 ;
  ///   · `scoreMouvementCote` elle-même, qui reste la valeur brute affichée.
  ///
  ///   ⇒ C'est une décision d'ADMISSIBILITÉ (quelle donnée participe au calcul),
  ///     pas une modification de formule.
  double get scoreMouvementCoteUtilise =>
      disponibiliteMouvementR ==
              DisponibiliteMouvementR.temporellementInadmissible
          ? 50.0
          : scoreMouvementCote;

  /// ★★★ AUDIT 25/12/2026 — CONSTAT A14, TROISIÈME PASSE : LA NOTE EFFECTIVE DU
  ///     CRITÈRE R EST-ELLE ÉTABLIE ?
  ///
  /// ── LE DÉFAUT RÉSIDUEL MESURÉ ───────────────────────────────────────────
  /// `disponibiliteMouvementR == null` (provenance non déclarée : donnée
  /// ancienne, partant construit hors moteur) signifie que l'origine de la
  /// valeur N'EST PAS CONNUE. On ne peut donc pas dire si `scoreMouvementCote`
  /// est une observation, un substitut ou une absence — la NOTE EFFECTIVE
  /// n'est pas établie.
  ///
  /// Avant ce getter, la fiche cheval rangeait quand même `Mouv. cote` dans
  /// les points forts / faibles avec la valeur brute : elle affichait donc
  /// « ✅ Points forts — Mouv. cote 90 » ET, dans la ligne de traçabilité,
  /// « note effective non établie ». Contradiction.
  ///
  /// ── CE QUE CE GETTER DIT ─────────────────────────────────────────────────
  /// `true` seulement quand une provenance est déclarée — les quatre états
  /// qui portent une note effective décidée par le moteur :
  ///   observee / neutreCalculee : observation réellement mesurée ;
  ///   substitutNeutre : neutralité de politique (hors fenêtre) ;
  ///   absente : donnée manquante (le moteur utilise 50,0) ;
  ///   temporellementInadmissible : neutralisée à 50,0 par
  ///   `scoreMouvementCoteUtilise`.
  ///
  /// ⚠️ AUCUNE VALEUR N'EST INVENTÉE ICI : ce getter ne calcule rien, il
  ///    refuse seulement de présenter comme établie une note dont l'origine
  ///    est inconnue. Aucune formule, aucun poids, aucun seuil touchés.
  bool get noteMouvementREtablie => disponibiliteMouvementR != null;

  /// Label d'affichage pour l'UI
  ///
  /// ★ A14 — la neutralité 50,0 n'est PLUS interprétée comme « pas de
  ///   données ». Trois cas sont désormais distingués :
  ///     · 50,0 avec origine `neutreCalculee` ⇒ 'stable' (OBSERVATION) ;
  ///     · 50,0 avec toute autre origine (ou origine non déclarée) ⇒ `null`,
  ///       comportement historique conservé ;
  ///     · score ≠ 50,0 ⇒ barème inchangé.
  String? get labelMouvementCote {
    if (scoreMouvementCote == 50.0) {
      return disponibiliteMouvementR == DisponibiliteMouvementR.neutreCalculee
          ? 'stable'
          : null; // hors fenêtre / absent / non déclaré
    }
    if (scoreMouvementCote >= 85) return 'effondrement';
    if (scoreMouvementCote >= 70) return 'forte_baisse';
    if (scoreMouvementCote >= 58) return 'baisse';
    if (scoreMouvementCote <= 20) return 'forte_hausse';
    if (scoreMouvementCote <= 32) return 'hausse';
    if (scoreMouvementCote <= 42) return 'legere_hausse';
    return 'stable';
  }

  // ★ v8.0 ── Tendance forme sur 12 courses ─────────────────────────
  // Analyse les 12 dernières sorties pour détecter hausse/baisse/stable
  TendanceForme get tendanceForme {
    final sorties = _parserMusique(musique);
    final valid = sorties
        .where((s) => !s.estPenalite && !s.estNonPartant)
        .take(12)
        .toList(); // ★ v9.92
    if (valid.length < 4) return TendanceForme.insuffisant;

    // Diviser en 2 moitiés : récente (0..n/2) vs ancienne (n/2..n)
    final mid = valid.length ~/ 2;
    final recente = valid.sublist(0, mid);
    final ancienne = valid.sublist(mid);

    double moyRecente =
        recente.map((s) => s.position.toDouble()).reduce((a, b) => a + b) /
            recente.length;
    double moyAncienne =
        ancienne.map((s) => s.position.toDouble()).reduce((a, b) => a + b) /
            ancienne.length;

    // Position plus basse = meilleure → hausse si moyRecente < moyAncienne
    final delta = moyAncienne - moyRecente; // positif = amélioration
    if (delta >= 2.0) return TendanceForme.hausse;
    if (delta <= -2.0) return TendanceForme.baisse;
    return TendanceForme.stable;
  }

  // Label de la tendance
  String get tendanceLabel {
    switch (tendanceForme) {
      case TendanceForme.hausse:
        return '↑ En hausse';
      case TendanceForme.baisse:
        return '↓ En baisse';
      case TendanceForme.stable:
        return '→ Stable';
      case TendanceForme.insuffisant:
        return '— Données insuffisantes';
    }
  }

  // ★ v8.0 ── Score forme sur 12 courses (extended) ─────────────────
  // Remplace le calcul sur 8 courses par un calcul sur 12 avec pondération
  // exponentielle douce + bonus/malus tendance intégrés
  double get scoreFormeLong {
    if (musique.isEmpty) return 25.0;
    final sorties = _parserMusique(musique);
    if (sorties.isEmpty) return 28.0;

    // Prendre 12 sorties (au lieu de 8)
    final recent = sorties.take(12).toList();
    // Poids exponentiels décroissants (somme ≈ 4.5)
    final weights = [
      1.0,
      0.82,
      0.66,
      0.53,
      0.42,
      0.33,
      0.26,
      0.20,
      0.15,
      0.11,
      0.08,
      0.06
    ];

    double total = 0;
    double weightTotal = 0;
    double totalPenalite = 0;

    for (int i = 0; i < recent.length; i++) {
      final s = recent[i];
      final weight = i < weights.length ? weights[i] : 0.04;
      // ★ v9.92 : non-partant = ignoré silencieusement (pas de pénalité, pas de pts)
      if (s.estNonPartant) continue;
      double pts;
      if (s.estPenalite) {
        pts = 0.0;
        totalPenalite += 15.0 * weight;
      } else {
        final pos = s.position;
        if (pos == 1) {
          pts = 100.0;
        } else if (pos == 2) {
          pts = 78.0;
        }
        else if (pos == 3) {
          pts = 60.0;
        }
        else if (pos == 4) {
          pts = 46.0;
        }
        else if (pos == 5) {
          pts = 35.0;
        }
        else if (pos == 6) {
          pts = 26.0;
        }
        else if (pos <= 8) {
          pts = 18.0;
        }
        else if (pos <= 10) {
          pts = 11.0;
        }
        else if (pos <= 14) {
          pts = 6.0;
        }
        else {
          pts = 2.0;
        }
      }
      total += pts * weight;
      weightTotal += weight;
    }

    double score = weightTotal > 0 ? total / weightTotal : 25.0;
    score -= totalPenalite;

    // Bonus tendance haussière
    switch (tendanceForme) {
      case TendanceForme.hausse:
        score += 8.0;
        break;
      case TendanceForme.stable:
        score += 2.0;
        break;
      case TendanceForme.baisse:
        score -= 5.0;
        break;
      default:
        break;
    }

    // Bonus continuité top3
    final top3 = sorties.take(3);
    if (top3
        .every((s) => !s.estPenalite && !s.estNonPartant && s.position <= 3)) {
      score += 10.0;
    } else if (top3
        .every((s) => !s.estPenalite && !s.estNonPartant && s.position <= 5)) {
      score += 5.0;
    }

    return score.clamp(0.0, 100.0);
  }
}

// ─── Course ─────────────────────────────────────────────────────────────────
// NOTE : ZtCourse et ZtReunion restent IDENTIQUES à la V2 pour compatibilité.
// Seuls ZtPartant et les nouvelles classes sont modifiés.
// Copiez le reste de zt_models.dart de la V2 à partir de "class ZtCourse"
// sans modification.
class ZtCourse {
  final int numCourse;
  final String anchor;
  final String nom;
  final String heure;
  final String distance;
  final String prix;
  final String type; // Plat, Haies, Attelé, Monté, Steeple
  final String piste;
  final String categorie;
  final bool isQuinte;
  final bool isQuarte; // ★ Quarté+ (14+ partants, pas Quinté)
  /// ★ v9.93 : Course classique sans Quarté/Quinté (Groupe 1/2/3, Poule d'Essai, etc.)
  /// → PMU ne publie que le Tiercé dans son API, Quarté et Quinté impossibles.
  /// Détection : (categorieSpeciale vide OU ne contient ni QUINTE ni QUARTE)
  ///             ET discipline Plat ET dotation >= 80 000 €
  ///             OU nom contient GROUPE, GROUP, POULE, ARC, JOCKEY CLUB, DIANE
  final bool isClassiqueSansMultiple;
  final List<int> pronosticZt; // Pronostic officiel Zone-Turf
  List<ZtPartant> partants;

  /// Date de la course au format ddmmyyyy (renseigné par ZtReunion)
  String dateStr;

  /// ★ CORRECTION BLOC 1 — caractère DÉFINITIF de l'arrivée, tel que le PMU le
  /// publie sur l'objet COURSE de `/programme/{date}`.
  ///
  /// Trois états, jamais deux : `true` (l'API l'affirme), `false` (l'API
  /// l'infirme), `null` (l'API ne le dit pas — mesuré 8 fois sur 316 courses).
  /// `null` n'est jamais converti en `true` : on n'affirme pas un caractère
  /// définitif que la source ne publie pas.
  final bool? arriveeDefinitive;

  /// ★ É10 renforcée / PC-02 (NA-02) — INSTANT RÉEL DU DÉPART.
  ///
  /// Millisecondes depuis l'époque, tel que fourni par la source (`heureDepart`
  /// du programme PMU). C'est un instant absolu : il ne dépend ni de la date
  /// du programme, ni du fuseau de l'appareil. `null` quand la source ne l'a
  /// pas fourni ou pour une course lue d'un cache antérieur à cette version.
  final int? departEpochMs;

  /// ★ ARB-57 — EFFECTIF RÉGLEMENTAIRE publié par le PMU.
  ///
  /// `nombreDeclaresPartants` du programme : c'est le nombre de chevaux
  /// DÉCLARÉS à l'épreuve, y compris les non-partants. C'est LUI qui fixe le
  /// nombre de places payées au Simple Placé (2 de 4 à 7, 3 dès 8).
  ///
  /// MESURÉ sur le corpus admissible (2 579 courses appariées) :
  /// concordance avec `nParticipants` du manifest dans **2 561 cas (99,30 %)**.
  /// Les 18 écarts sont concentrés sur une seule journée (24/10/2026).
  ///
  /// C'est cette donnée qui remplace la BORNE INFÉRIEURE que constituait
  /// `partants.length` : celle-ci se trompe dans 1,15 % des courses dès qu'un
  /// non-partant fait passer l'effectif de 7 à 8.
  ///
  /// `null` quand la source ne le publie pas : on n'invente rien.
  final int? nombreDeclaresPartants;

  /// ★ ARB-57.3 — OFFRE RÉELLE DE PARIS publiée par le PMU pour CETTE course.
  ///
  /// Liste FERMÉE des codes API réellement ouverts à la vente sur cette course
  /// (`paris[].typePari` du programme, ex. `E_SIMPLE_GAGNANT`, `E_COUPLE_PLACE`,
  /// `E_TRIO`…). C'est la seule information qui dise quels paris EXISTENT sur
  /// cette course : aucun autre champ ne le dit.
  ///
  /// ⚠️ TROIS ÉTATS, JAMAIS DEUX — c'est le point critique de ARB-57.3 :
  ///    • `null`  — la source n'a pas publié d'offre (programme partiel, cache
  ///                antérieur à cette version). L'offre est INCONNUE.
  ///    • vide    — la source a publié une liste VIDE. L'offre est connue et
  ///                elle est nulle : aucun pari ouvert sur cette course.
  ///    • non vide — l'offre est connue et voici ses paris.
  ///
  ///  Confondre `null` et vide ferait conclure « aucun pari disponible » là où
  ///  l'on ne sait simplement rien — et une recommandation serait supprimée pour
  ///  une raison inventée. `offreConnue` porte cette distinction.
  ///
  /// ⚠️ NE JAMAIS DÉDUIRE CETTE OFFRE DU NOMBRE DE CHEVAUX. `isQuinte`,
  ///    `isQuarte` et `isClassiqueSansMultiple` étaient jusqu'ici les seuls
  ///    témoins de l'offre, et ils ne couvrent que 3 paris sur 13. Une course à
  ///    14 partants n'a pas forcément de Quarté+ ; une course à 6 partants a
  ///    toujours un Couplé. Le nombre de chevaux ne fonde aucun droit de pari.
  ///
  /// Le champ est ADDITIF : constructeur inchangé pour les appelants existants
  /// (facultatif), `copyWith` préserve l'existant si non renseigné, et la
  /// sérialisation écrit la clé `offre_paris_pmu`. Aucune formule historique,
  /// aucun poids, aucun seuil n'en dépend.
  final List<String>? offreParisPmu;

  /// `true` si la source a réellement publié une offre (même vide).
  bool get offreConnue => offreParisPmu != null;

  /// ★ ARB-57.3 — LES PARIS EXPLICITEMENT OUVERTS À LA VENTE, ou `null`.
  ///
  /// ───────────────────────────────────────────────────────────────────────────
  ///  POURQUOI CE CHAMP EXISTE, ET POURQUOI IL EST SÉPARÉ DE [offreParisPmu]
  /// ───────────────────────────────────────────────────────────────────────────
  ///  DEUX QUESTIONS DIFFÉRENTES, ET LES CONFONDRE EST UNE FAUTE :
  ///    ① « Le type de pari EXISTE-t-il dans l'offre PMU de cette course ? »
  ///       → [offreParisPmu]. C'est une propriété de la COURSE, valable pour
  ///       toute la journée, indépendante de l'heure.
  ///    ② « Ce pari est-il OUVERT À LA VENTE à l'instant de l'observation ? »
  ///       → ce champ. C'est une propriété de l'INSTANT, qui change au fil de
  ///       la journée et se ferme au départ.
  ///  Un pari peut EXISTER (①) et être FERMÉ (②). L'annoncer comme « jouable »
  ///  sur la seule foi de ① serait faux.
  ///
  /// ───────────────────────────────────────────────────────────────────────────
  ///  ⚠️ ADMISSIBILITÉ TEMPORELLE — LA RÈGLE CENTRALE
  /// ───────────────────────────────────────────────────────────────────────────
  ///  MESURE : `enVente` vaut `false` sur 2 228 des 2 228 entrées `paris[]` du
  ///  corpus. Ce corpus est constitué de courses DÉJÀ COURUES : une valeur
  ///  relevée APRÈS le départ vaut `false` par construction, et ne dit RIEN sur
  ///  ce qui était ouvert AVANT.
  ///
  ///  Cette valeur n'est donc admissible QUE si elle a été observée AVANT le
  ///  départ. [observationAvantDepart] porte ce fait, et [pariEnVente] refuse
  ///  de répondre quand il est faux. Une observation tardive n'invalide JAMAIS
  ///  rétroactivement une recommandation historique : elle ne permet
  ///  simplement aucune conclusion.
  ///
  ///  `null` = non observé (ou observé hors délai). Trois états, comme
  ///  [offreParisPmu] : inconnu / vide / non vide.
  final List<String>? parisEnVente;

  /// L'observation de [parisEnVente] a-t-elle été faite AVANT le départ ?
  ///
  /// `null` = on ne sait pas. `false` = elle est tardive, donc INADMISSIBLE
  /// pour toute conclusion sur l'ouverture passée.
  final bool? observationAvantDepart;

  /// ★ §5.2 — LES TYPES DE PARIS DONT L'OUVERTURE N'A **PAS** ÉTÉ RENSEIGNÉE.
  ///
  /// ───────────────────────────────────────────────────────────────────────────
  ///  POURQUOI CE CHAMP EXISTE
  /// ───────────────────────────────────────────────────────────────────────────
  ///  [parisEnVente] ne peut pas, à lui seul, distinguer trois situations que
  ///  le §5.2 exige de ne JAMAIS confondre :
  ///    • le type est OUVERT                       → il figure dans [parisEnVente] ;
  ///    • le type est EXPLICITEMENT FERMÉ           → il est absent de la liste,
  ///                                                  et son ouverture a été lue ;
  ///    • le type est PRÉSENT DANS L'OFFRE MAIS son  → il est absent de la liste
  ///      champ `enVente` est ABSENT ou MAL TYPÉ       **pour une autre raison**.
  ///  Sans ce troisième ensemble, un champ absent était traité comme une
  ///  fermeture prouvée : l'information PARTIELLE devenait une fermeture
  ///  GÉNÉRALE, ce que la consigne interdit nommément.
  ///
  ///  ⚠️ `null` (ou liste vide) = « je n'ai aucune information sur les champs
  ///     manquants », et non « aucun champ ne manque ». Aucune valeur n'est
  ///     inventée dans un cas ni dans l'autre : c'est le PARSEUR qui décide,
  ///     sur la foi de ce qu'il a réellement lu.
  final List<String>? parisNonRenseignes;

  /// `true` si l'ouverture à la vente a été observée ET est temporellement
  /// admissible.
  bool get venteConnue => parisEnVente != null && observationAvantDepart == true;

  /// Ce pari est-il OUVERT À LA VENTE, au sens strict ?
  ///
  /// Rend `null` — « je ne peux pas conclure » — dans TOUS ces cas :
  ///   • aucune observation n'a été faite (`parisEnVente == null`) ;
  ///   • l'observation est tardive ou d'instant inconnu
  ///     (`observationAvantDepart != true`) : une valeur relevée après le
  ///     départ ne détermine pas rétroactivement la disponibilité ;
  ///   • le type est présent dans l'offre mais son champ `enVente` n'a pas été
  ///     renseigné ([parisNonRenseignes]) : une information partielle ne prouve
  ///     pas une fermeture ;
  ///   • le code est inconnu du référentiel.
  ///
  /// Rend `true`/`false` UNIQUEMENT sur une observation admissible ET, pour un
  /// `false`, sur un champ réellement lu.
  bool? pariEnVente(String code) {
    if (!venteConnue) return null;
    final liste = parisEnVente!;
    if (liste.contains(code) || liste.contains(code.toLowerCase())) return true;
    // ★ §5.2 — absent de la liste ne suffit pas : encore faut-il que le champ
    //   ait été LU. Sinon l'ouverture est INCONNUE, pas « fermée ».
    final manquants = parisNonRenseignes;
    if (manquants != null &&
        (manquants.contains(code) || manquants.contains(code.toLowerCase()))) {
      return null;
    }
    return false;
  }

  /// Le PMU ouvre-t-il RÉELLEMENT ce pari sur cette course ?
  ///
  /// Rend `null` si l'offre est INCONNUE : on ne répond ni oui ni non, et
  /// l'appelant conserve son comportement antérieur. Rend `true`/`false`
  /// seulement sur une offre publiée.
  ///
  /// [code] est le code API exact (`E_COUPLE_PLACE`, …). Un code inconnu n'est
  /// jamais assimilé à un autre pari.
  bool? pariOuvert(String code) {
    final offre = offreParisPmu;
    if (offre == null) return null;
    return offre.contains(code);
  }

  ZtCourse({
    required this.numCourse,
    required this.anchor,
    required this.nom,
    required this.heure,
    required this.distance,
    required this.prix,
    required this.type,
    required this.piste,
    required this.categorie,
    required this.isQuinte,
    this.isQuarte = false,
    this.isClassiqueSansMultiple = false, // ★ v9.93
    required this.pronosticZt,
    required this.partants,
    this.dateStr = '',
    this.arriveeDefinitive,
    this.departEpochMs,
    this.nombreDeclaresPartants,
    this.offreParisPmu,
    this.parisEnVente,
    this.observationAvantDepart,
    this.parisNonRenseignes,
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ CHANTIER 63 — copyWith : SEULE façon autorisée de dériver un ZtCourse.
  //
  //  DÉFAUT MESURÉ (chantier 63) : quatre sites reconstruisaient un `ZtCourse`
  //  à la main en énumérant les champs (« zone_turf_service.dart » l.1644 et
  //  l.2116, « data_refresh_service.dart » l.1204). Chaque énumération omettait
  //  silencieusement `isQuarte`, `isClassiqueSansMultiple` et
  //  `arriveeDefinitive` : la course transmise retombait sur les valeurs par
  //  défaut du constructeur (`false`, `false`, `null`), alors que
  //  `cascadeRecommandation` LIT `isQuarte` (l.320) et
  //  `isClassiqueSansMultiple` (l.364). La décision PMU pouvait donc changer
  //  alors que les données PMU d'origine étaient correctes.
  //
  //  PRINCIPE (validé par l'utilisateur, chantier 63 §3) : une transformation
  //  préserve TOUS les champs sauf ceux explicitement modifiés. `copyWith` rend
  //  cette garantie STRUCTURELLE au lieu de dépendre de la vigilance.
  //
  //  ⚠️ `arriveeDefinitive` est DOUBLEMENT nullable (bool?). Un simple
  //     `bool? arriveeDefinitive` ne permettrait pas de distinguer « conserver
  //     l'existant » de « remettre à null ». On utilise donc le motif
  //     `bool? clearArriveeDefinitive` en plus de `bool? arriveeDefinitive` :
  //       • non renseigné (null) + clear=false → CONSERVE la valeur existante
  //       • renseigné                          → REMPLACE par cette valeur
  //       • clear=true                         → REMET explicitement à null
  //     Aucune valeur n'est jamais inventée : null reste null.
  // ══════════════════════════════════════════════════════════════════════════
  ZtCourse copyWith({
    int? numCourse,
    String? anchor,
    String? nom,
    String? heure,
    String? distance,
    String? prix,
    String? type,
    String? piste,
    String? categorie,
    bool? isQuinte,
    bool? isQuarte,
    bool? isClassiqueSansMultiple,
    List<int>? pronosticZt,
    List<ZtPartant>? partants,
    String? dateStr,
    bool? arriveeDefinitive,
    bool clearArriveeDefinitive = false,
    int? departEpochMs,
    /// ★ ARB-57.3 — offre réelle. `null` (omis) CONSERVE l'existante ; pour
    ///   l'effacer explicitement, passer [clearOffreParisPmu]. `null` et « liste
    ///   vide » sont deux états distincts et ne sont jamais confondus.
    List<String>? offreParisPmu,
    List<String>? parisEnVente,
    bool? observationAvantDepart,
    List<String>? parisNonRenseignes,
    bool clearParisEnVente = false,
    bool clearOffreParisPmu = false,
  }) =>
      ZtCourse(
        numCourse: numCourse ?? this.numCourse,
        anchor: anchor ?? this.anchor,
        nom: nom ?? this.nom,
        heure: heure ?? this.heure,
        distance: distance ?? this.distance,
        prix: prix ?? this.prix,
        type: type ?? this.type,
        piste: piste ?? this.piste,
        categorie: categorie ?? this.categorie,
        isQuinte: isQuinte ?? this.isQuinte,
        isQuarte: isQuarte ?? this.isQuarte,
        isClassiqueSansMultiple:
            isClassiqueSansMultiple ?? this.isClassiqueSansMultiple,
        pronosticZt: pronosticZt ?? this.pronosticZt,
        partants: partants ?? this.partants,
        dateStr: dateStr ?? this.dateStr,
        // clear=true ⇒ null ; valeur fournie ⇒ cette valeur ; sinon CONSERVE.
        arriveeDefinitive: clearArriveeDefinitive
            ? null
            : (arriveeDefinitive ?? this.arriveeDefinitive),
        // ★ PC-02 : l'instant réel n'est repris que s'il décrit encore la
        //   course. Si l'appelant change l'heure ou la date sans fournir
        //   d'instant, l'ancien instant serait CONTRADICTOIRE avec la copie :
        //   il est abandonné, et la copie retombe sur son heure déclarée.
        departEpochMs: departEpochMs ??
            ((heure != null && heure != this.heure) ||
                    (dateStr != null && dateStr != this.dateStr)
                ? null
                : this.departEpochMs),
        // ★ ARB-57.3 — clear=true ⇒ null ; valeur fournie ⇒ cette valeur ;
        //   sinon CONSERVE. Une liste VIDE fournie reste une liste vide : c'est
        //   un état distinct de `null` (offre connue et nulle).
        offreParisPmu: clearOffreParisPmu
            ? null
            : (offreParisPmu ?? this.offreParisPmu),
        parisEnVente: clearParisEnVente
            ? null
            : (parisEnVente ?? this.parisEnVente),
        // ★ §5.2 — `parisNonRenseignes` suit EXACTEMENT le sort de
        //   `parisEnVente` : les deux décrivent la MÊME observation. Si la
        //   liste d'ouverture est effacée, les types non renseignés de cette
        //   même observation le sont aussi ; les laisser survivre produirait
        //   une observation composite que personne n'a faite.
        parisNonRenseignes: clearParisEnVente
            ? null
            : (parisNonRenseignes ?? this.parisNonRenseignes),
            observationAvantDepart:
            observationAvantDepart ?? this.observationAvantDepart,
        // ★ A53-3/A53-4 — l'EFFECTIF RÉGLEMENTAIRE survit à `copyWith`.
        //
        //  DÉFAUT MESURÉ : `copyWith` ne recopiait pas `nombreDeclaresPartants`.
        //  Une copie de course perdait donc l'effectif réglementaire lu au
        //  programme (`nbInscrits`, ARB-57 — employé par le verdict de places
        //  payées), et retombait sur la borne inférieure `nbPartantsAnalyses`.
        //
        //  Ce champ n'est PAS modifiable par `copyWith` (aucun appelant n'a de
        //  raison de le réécrire sur une copie) : il est simplement CONSERVÉ,
        //  comme `dateStr`. Aucune règle de conservation n'est touchée.
        //  (aucun paramètre correspondant dans `copyWith` : le champ est
        //  simplement conservé tel quel, sans être modifiable par une copie)
        nombreDeclaresPartants: nombreDeclaresPartants,
      );

  factory ZtCourse.fromJson(Map<String, dynamic> j) => ZtCourse(
        numCourse: j['num'] as int? ?? 0,
        anchor: j['anchor'] as String? ?? '',
        nom: j['nom'] as String? ?? '',
        heure: j['heure'] as String? ?? '?',
        distance: j['distance'] as String? ?? '?',
        prix: j['prix'] as String? ?? '?',
        type: j['type'] as String? ?? '',
        piste: j['piste'] as String? ?? '',
        categorie: j['categorie'] as String? ?? '',
        isQuinte: j['is_quinte'] as bool? ?? false,
        isQuarte: j['is_quarte'] as bool? ?? false,
        // ★ ARB-57.3 — l'offre réelle traverse la sérialisation. Une clé
        //   ABSENTE (cache antérieur) rend `null` = offre INCONNUE ; une clé
        //   présente rend la liste, éventuellement vide. Aucune valeur n'est
        //   inventée dans un cas ni dans l'autre.
        parisEnVente: j['paris_en_vente'] is List
            ? List<String>.from(
                (j['paris_en_vente'] as List).map((e) => '$e'))
            : null,
        observationAvantDepart: j['vente_avant_depart'] is bool
            ? j['vente_avant_depart'] as bool
            : null,
        // ★ §5.2 — une clé ABSENTE (cache antérieur) rend `null` : « je ne sais
        //   pas quels champs manquaient », et non « aucun ne manquait ».
        parisNonRenseignes: j['paris_non_renseignes'] is List
            ? List<String>.from(
                (j['paris_non_renseignes'] as List).map((e) => '$e'))
            : null,
        offreParisPmu: j['offre_paris_pmu'] is List
            ? (j['offre_paris_pmu'] as List)
                .map((e) => e.toString())
                .toList(growable: false)
            : null,
        isClassiqueSansMultiple:
            j['is_classique_sans_multiple'] as bool? ?? false, // ★ v9.93
        pronosticZt: (j['pronostic_zt'] as List<dynamic>? ?? [])
            .map((e) => e as int)
            .toList(),
        partants: (j['partants'] as List<dynamic>? ?? [])
            .map((p) => ZtPartant.fromJson(p as Map<String, dynamic>))
            .toList(),
        // ★ A-3-bis : sans cette clé, un aller-retour JSON (retour d'isolate,
        //   cache local) remettait dateStr à '' → heureDateTime =
        //   DateTime(2000,1,1,h,m) → datePronostic fictive → purge des 90 jours
        //   → perte définitive et silencieuse du pronostic.
        //   Absence = '' : aucune date n'est inventée. Le sentinel 2000 reste
        //   le signal d'absence, il n'est jamais converti en date réelle.
        dateStr: j['dateStr'] as String? ?? '',
        // ★ CHANTIER 63 — `arriveeDefinitive` n'était sérialisé dans AUCUN
        //   sens : il était perdu au premier aller-retour JSON (cache local,
        //   retour d'isolate, sauvegarde/restauration). Il est désormais lu.
        //
        //   ⚠️ COMPATIBILITÉ ASCENDANTE ET TRI-ÉTAT : les JSON antérieurs au
        //      chantier 63 n'ont pas la clé. On lit alors `null`, qui signifie
        //      exactement « l'API ne se prononce pas ». On ne convertit JAMAIS
        //      une absence en `false` : ce serait affirmer un caractère
        //      non-définitif que la source n'a pas publié.
        //      `as bool?` protège aussi contre une valeur d'un autre type.
        arriveeDefinitive: j['arrivee_definitive'] as bool?,
        departEpochMs: j['depart_ms'] is int ? j['depart_ms'] as int : null,
        // ★ A53 (complément) — L'EFFECTIF RÉGLEMENTAIRE TRAVERSE LA
        //   SÉRIALISATION.
        //
        //   DÉFAUT MESURÉ (identique à a19be80) : `nombreDeclaresPartants`
        //   n'était sérialisé dans AUCUN sens, ni ici ni dans `toJson()`.
        //   Tout aller-retour JSON — cache local, sauvegarde/restauration,
        //   et surtout RETOUR D'ISOLATE — le perdait : le pronostic
        //   enregistré portait `nbInscrits == null`, et le verdict de places
        //   payées (ARB-57) retombait sur la borne inférieure.
        //
        //   Le filtrage introduit par A53 (le cheval hors course est retiré
        //   du CALCUL) rend ce défaut plus visible : l'effectif analysé
        //   baisse (8 → 7) alors que l'effectif OFFICIEL reste 8. Sans
        //   transport, la fiche ne garde plus la seule donnée qui fait foi.
        //
        //   PORTÉE : on ne transporte qu'une information officielle DÉJÀ
        //   disponible. Aucune valeur n'est modifiée, aucune n'est inventée.
        //   Une clé ABSENTE (JSON antérieur) rend `null` — exactement
        //   l'information « non conservée » d'ARB-57. Aucune migration
        //   historique, aucun verdict réglementaire touché.
        nombreDeclaresPartants: j['nombre_declares_partants'] as int?,
      );

  Map<String, dynamic> toJson() => {
        'num': numCourse,
        'anchor': anchor,
        'nom': nom,
        'heure': heure,
        'distance': distance,
        'prix': prix,
        'type': type,
        'piste': piste,
        'categorie': categorie,
        'is_quinte': isQuinte,
        'is_quarte': isQuarte,
        'is_classique_sans_multiple': isClassiqueSansMultiple, // ★ v9.93
        'pronostic_zt': pronosticZt,
        'partants': partants.map((p) => p.toJson()).toList(),
        // ★ A-3-bis : symétrie obligatoire avec fromJson. Clé 'dateStr' (et non
        //   'date') pour ne pas entrer en collision avec la clé portée par
        //   ZtReunion.toJson(). Ajout purement additif : aucune clé existante
        //   n'est retirée ni renommée.
        'dateStr': dateStr,
        // ★ CHANTIER 63 — symétrie obligatoire avec `fromJson`. La clé n'est
        //   écrite QUE si la valeur est non nulle : un JSON historique reste
        //   donc strictement inchangé dans sa forme, et `null` ne se propage
        //   pas comme une clé explicite.
        if (arriveeDefinitive != null)
          'arrivee_definitive': arriveeDefinitive,
        // Écrite seulement si connue : un JSON historique garde sa forme.
        if (departEpochMs != null) 'depart_ms': departEpochMs,
        // ★ ARB-57.3 — Écrite seulement si CONNUE : une offre inconnue
        //   (`null`) laisse le JSON historique strictement inchangé. Une offre
        //   connue et VIDE écrit une liste vide, distincte de l'absence.
        if (offreParisPmu != null) 'offre_paris_pmu': offreParisPmu,
        if (parisEnVente != null) 'paris_en_vente': parisEnVente,
        if (parisNonRenseignes != null)
          'paris_non_renseignes': parisNonRenseignes,
        if (observationAvantDepart != null)
          'vente_avant_depart': observationAvantDepart,
        // ★ A53 (complément) — symétrie avec `fromJson` : l'EFFECTIF
        //   RÉGLEMENTAIRE (`nombreDeclaresPartants`, lu au programme PMU)
        //   était perdu au retour d'isolate, faute d'être sérialisé.
        //
        //   Écrite SEULEMENT SI CONNUE : un JSON historique, ou une course
        //   dont le programme ne publie pas le champ, garde sa forme
        //   strictement inchangée (aucun `null` propagé comme clé).
        if (nombreDeclaresPartants != null)
          'nombre_declares_partants': nombreDeclaresPartants,
      };

  /// Heure de départ de la course, en heure locale de l'appareil.
  ///
  /// ★ É10 renforcée / PC-02 (NA-02).
  ///
  ///   Avant : la date du PROGRAMME était recollée sur l'heure locale `HH:mm`.
  ///   Pour une course du programme du 15/11 partant le 16/11 à 00:00 (heure
  ///   de l'appareil), le résultat était faux de 24 heures : verrou T−10
  ///   calculé la veille, fenêtre du critère R jamais ouverte.
  ///
  ///   Désormais : quand la source a fourni l'instant réel ([departEpochMs]),
  ///   c'est LUI qui est rendu. Aucune reconstruction.
  ///
  ///   Repli (course sans instant : cache antérieur, source muette) : l'ancien
  ///   calcul [heureSurDateProgramme], seule information disponible.
  DateTime get heureDateTime {
    final int? ms = departEpochMs;
    if (ms != null && ms > 0) {
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }
    return heureSurDateProgramme;
  }

  /// Date du PROGRAMME + heure locale `HH:mm` — convention historique.
  ///
  /// Ce n'est PAS l'instant du départ pour une course qui part après minuit.
  /// À n'utiliser que là où l'on veut le JOUR DU PROGRAMME (rattachement d'un
  /// pronostic à sa journée, filtres « journée cible »), jamais pour une
  /// échéance.
  ///
  /// ⚠️ CONTRAT — LA DATE DU PROGRAMME EST-ELLE RÉELLEMENT CONNUE ?
  ///
  /// ★ BLOC 3 / LOT 2 — A47. DÉFAUT MESURÉ AVANT CORRECTION : quand `dateStr`
  /// est absent (ou inexploitable), ce getter rendait `DateTime(2000, 1, 1, h, m)`.
  /// Cette sentinelle de l'an 2000 CONTREDISAIT la politique de conservation :
  /// la purge de `IaMemoryService` supprime les pronostics sans résultat
  /// `_maxPronosticsAge = 90` jours ; une clé construite sur `01012000` était
  /// donc « vieille de 26 ans » — un pronostic parfaitement courant devenait
  /// supprimable, et une course dont la date n'est PAS connue était présentée
  /// comme une course de l'an 2000 (donc « terminée »).
  ///
  /// CORRECTION SANS RIEN INVENTER :
  ///   • la sentinelle de l'an 2000 est CONSERVÉE comme valeur de dernier
  ///     recours (des appelants historiques comptent sur un `DateTime`
  ///     non nul, et le changer d'un bloc casserait leur contrat) ;
  ///   • elle est désormais NOMMÉE : [dateDuProgrammeConnue] dit si le jour
  ///     vient réellement de `dateStr`. Un appelant qui construit une clé
  ///     persistée ou décide d'une antériorité DOIT la consulter — c'est ce que
  ///     fait désormais le seul constructeur de clé de ce type
  ///     (`ia_performance_screen.dart`), qui écarte les courses non datées
  ///     au lieu de forger `R1C5_01012000`.
  ///   • AUCUNE règle de purge n'est modifiée : `_maxPronosticsAge = 90` et
  ///     `_maxPronostics = 600` restent intacts. On cesse seulement de
  ///     fabriquer une date fausse.
  bool get dateDuProgrammeConnue {
    if (dateStr.length != 8) return false;
    final day = int.tryParse(dateStr.substring(0, 2));
    final month = int.tryParse(dateStr.substring(2, 4));
    final year = int.tryParse(dateStr.substring(4, 8));
    if (day == null || month == null || year == null) return false;
    if (month < 1 || month > 12 || day < 1 || day > 31) return false;
    final reconstruite = DateTime(year, month, day);
    return reconstruite.year == year &&
        reconstruite.month == month &&
        reconstruite.day == day;
  }

  /// ★ BLOC 3 / LOT 2 — A47. LE JOUR DU PROGRAMME, INDÉPENDAMMENT DE L'HEURE.
  ///
  /// Rend `DateTime(année, mois, jour)` à MINUIT lorsque `dateStr` porte une
  /// date calendairement valide, et `null` sinon — **jamais** la sentinelle de
  /// l'an 2000. C'est le seul accesseur autorisé pour ce qui construit une clé,
  /// une écriture, un classement temporel ou une décision d'antériorité.
  ///
  /// Ne PAS utiliser comme instant de départ : pour cela il faut
  /// [dateCourseFiable], qui n'ajoute l'heure que si elle est lisible.
  DateTime? get jourDuProgramme {
    if (!dateDuProgrammeConnue) return null;
    return DateTime(
      int.parse(dateStr.substring(4, 8)),
      int.parse(dateStr.substring(2, 4)),
      int.parse(dateStr.substring(0, 2)),
    );
  }

  /// ★ BLOC 3 / LOT 2 — A47. Jour certain + heure SEULEMENT si lisible.
  ///
  /// `null` quand le jour est inconnu (aucune date inventée). Quand le jour est
  /// connu mais l'heure absente/illisible (`''`, `'?'`, `'24:00'`), rend le jour
  /// à minuit : la journée est juste, l'heure n'est pas prétendue connue.
  /// Quand l'heure est lisible, rend le jour du programme à cette heure-là.
  DateTime? get dateCourseFiable {
    final jour = jourDuProgramme;
    if (jour == null) return null;
    final parts = heure.split(':');
    if (parts.length == 2) {
      final h = int.tryParse(parts[0].trim());
      final m = int.tryParse(parts[1].trim());
      if (h != null && h >= 0 && h <= 23 && m != null && m >= 0 && m <= 59) {
        return DateTime(jour.year, jour.month, jour.day, h, m);
      }
    }
    return jour;
  }

  /// ★ BLOC 3 / LOT 2 — §4 A47 : L'INSTANT DE DÉPART RÉELLEMENT ÉTABLI, ou
  ///   `null` s'il n'est pas établi.
  ///
  /// ── DÉFAUT MESURÉ (contre-épreuve `bloc3_lot2_a47_decision_depart_test`,
  ///    A47-D1) ─────────────────────────────────────────────────────────────
  ///   `dateCourseFiable` rend MINUIT DU JOUR quand `heure` est illisible
  ///   (`''`, `'?'`). C'est correct pour ce qu'il est — une DATE de
  ///   rattachement — mais un consommateur qui en déduit « la course est-elle
  ///   terminée ? » lit alors minuit comme une HEURE DE DÉPART.
  ///   [MESURÉ] avant correction : `heure='?'` ⇒ `dateCourse = 2026-12-27
  ///   00:00` ⇒ `courseTerminee = true` dans `best_bet_screen`, donc bouton
  ///   « Parier » désactivé et mention « Course terminée » sur une course dont
  ///   l'heure n'a JAMAIS été publiée.
  ///
  /// ── CE QUE CE GETTER SERT À DISTINGUER ────────────────────────────────
  ///   Le JOUR CIVIL peut être connu sans que l'HEURE le soit. Une décision
  ///   d'antériorité (« est-ce passé ? ») exige l'INSTANT, pas le jour :
  ///     · heure lisible (`HH:mm`, y compris `00:00` et après minuit)
  ///         → `DateTime(jour + h:m)` : l'instant est établi ;
  ///     · heure absente ou illisible → `null` : l'instant n'est PAS établi.
  ///       Aucune heure n'est inventée, et le minuit de `dateCourseFiable`
  ///       n'est JAMAIS réutilisé ici.
  ///
  /// ⚠️ NE MODIFIE aucun autre accesseur : `heureDateTime`,
  ///    `heureSurDateProgramme`, `heure` et `dateCourseFiable` gardent
  ///    exactement leur contrat et leurs consommateurs existants.
  ///
  /// ─────────────────────────────────────────────────────────────────────────
  /// ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF : RÉINTÉGRATION DE PC-02 / NA-02.
  ///
  /// DÉFAUT MESURÉ (contre-épreuve `bloc3_lot2_a47_decision_depart_test`,
  /// A47-D3, et jeu de données du mandat) :
  ///   programme du 27/12/2026 ; départ officiel le 28/12/2026 à 00h15 ;
  ///   `dateStr = '27122026'` ; `heure = '00:15'` ; `departEpochMs` = instant
  ///   réel du 28/12 00h15.
  ///   La version précédente de ce getter RECONSTRUISAIT l'instant à partir du
  ///   jour du programme et de `HH:mm` et rendait donc le 27/12 à 00h15 — une
  ///   erreur de 24 HEURES. C'était exactement le défaut PC-02 / NA-02 déjà
  ///   corrigé dans les BLOCS 1 et 2 (`heureDateTime`) : la correction avait
  ///   été RÉINTRODUITE par le nouvel accesseur.
  ///
  /// SOLUTION (mandat, à l'identique) : l'instant officiel déjà disponible
  /// (`departEpochMs`) est PRIORITAIRE. Aucune reconstruction quand la source
  /// a publié l'instant ; aucun mécanisme temporel concurrent n'est créé — on
  /// réutilise le contrat existant de `heureDateTime` (PC-02).
  ///
  /// Repli (source muette, cache antérieur) : uniquement ce qui est
  /// effectivement établi par la source — le jour du programme et une heure
  /// lisible. Ni J, ni J+1 ne sont jamais supposés.
  ///
  /// DISTINCTIONS MAINTENUES :
  ///   • jour du programme    → `jourDuProgramme` / `dateDuProgrammeConnue` ;
  ///   • instant officiel    → ce getter, prioritairement `departEpochMs` ;
  ///   • heure inconnue      → `heure == ''` / `'?'` ou illisible ⇒ `null` ;
  ///   • date inconnue       → `dateStr` invalide ⇒ `null` ;
  ///   • contradiction       → jamais résolue arbitrairement : l'instant publié
  ///     fait foi, aucune heure n'est recollée sur une autre journée.
  DateTime? get instantDepartEtabli {
    // 1) L'INSTANT OFFICIEL, quand la source l'a publié. Priorité absolue :
    //    c'est la seule valeur qui traverse correctement minuit.
    final int? ms = departEpochMs;
    if (ms != null && ms > 0) {
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }

    // 2) Repli : jour du programme + heure lisible. Aucune autre hypothèse.
    final jour = jourDuProgramme;
    if (jour == null) return null;
    final parts = heure.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0].trim());
    final m = int.tryParse(parts[1].trim());
    if (h == null || h < 0 || h > 23) return null;
    if (m == null || m < 0 || m > 59) return null;
    return DateTime(jour.year, jour.month, jour.day, h, m);
  }

  /// ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF : LE JOUR DU PROGRAMME AU FORMAT CLÉ
  ///   (`JJMMAAAA`), ou `null` s'il n'est pas établi.
  ///
  /// C'est l'AUTORITÉ D'IDENTITÉ d'une course. Elle ne se confond JAMAIS avec
  /// le jour civil de l'instant de départ : une course du programme du 27/12
  /// partant le 28/12 à 00h15 porte l'identité `…_27122026`, et son instant de
  /// départ est le 28/12 00h15. Les deux informations sont distinctes et le
  /// restent (mandat correctif, §3).
  String? get jourProgrammeJjmmaaaa {
    if (!dateDuProgrammeConnue) return null;
    // `dateStr` est déjà `JJMMAAAA` et calendairement validé ci-dessus.
    return dateStr;
  }

  /// ★ MANDAT IDENTITE (§ affichage) — LA DISTANCE TELLE QU'ELLE DOIT ÊTRE
  ///   MONTRÉE : **une seule unité, jamais deux, jamais aucune**.
  ///
  /// DÉFAUT MESURÉ : le champ [distance] porte DÉJÀ son unité quand il vient du
  /// programme PMU (`zone_turf_service.dart` : `distance: '${distanceM}m'`,
  /// ex. `'2100m'`), mais certains producteurs (cache ancien, fixtures, une
  /// partie de `ZtCourse` construite à la main) portent la valeur NUE
  /// (`'2100'`). Les écrans qui écrivaient `'${course.distance}m'` rendaient
  /// donc `'2100mm'` sur les premiers et `'2100m'` sur les seconds — un
  /// doublon d'unité visible à l'utilisateur.
  ///
  /// Ici, on NORMALISE À L'AFFICHAGE SEULEMENT :
  ///   • valeur vide ou `'?'` ⇒ `'?'` (aucune unité inventée) ;
  ///   • valeur se terminant déjà par `m`/`M` ⇒ rendue TELLE QUELLE ;
  ///   • sinon ⇒ suffixée `m`.
  ///
  /// ⚠️ CE GETTER N'EST QU'UN FORMAT D'AFFICHAGE. Il ne remplace JAMAIS
  ///    [distance] dans un calcul : les scores IA, les distances spécifiques
  ///    et les fixtures continuent de lire le champ BRUT (`course.distance`),
  ///    dont le contrat est inchangé.
  String get distanceAffichee => formaterDistanceAffichage(distance);

  /// ★ BLOC 3 / LOT 2 — §2.4 : AUTORITÉ UNIQUE DE FORMATAGE DE LA DISTANCE
  ///   À L'AFFICHAGE. Extraite du getter pour être partagée par les widgets
  ///   qui ne détiennent pas un [ZtCourse] mais seulement la chaîne brute
  ///   (ex. `FavoriButton`, qui reçoit `String distance`).
  ///
  ///   RÈGLES (inchangées, identiques au getter d'origine) :
  ///     • vide ou `'?'`  ⇒ `'?'` (aucune unité inventée) ;
  ///     • finit par `m`/`M` ⇒ rendue telle quelle ;
  ///     • sinon ⇒ suffixée `m`.
  ///
  ///   ⚠️ AFFICHAGE SEULEMENT. Ne remplace JAMAIS une valeur BRUTE dans un
  ///      calcul, une persistance ou un mécanisme métier.
  static String formaterDistanceAffichage(String brut) {
    final String v = brut.trim();
    if (v.isEmpty || v == '?') return '?';
    if (v.toLowerCase().endsWith('m')) return v;
    return '${v}m';
  }

  DateTime get heureSurDateProgramme {
    try {
      final parts = heure.split(':');
      final h = int.parse(parts[0]);
      final m = int.parse(parts[1]);
      if (dateStr.length == 8) {
        final day = int.parse(dateStr.substring(0, 2));
        final month = int.parse(dateStr.substring(2, 4));
        final year = int.parse(dateStr.substring(4, 8));
        return DateTime(year, month, day, h, m);
      }
      return DateTime(2000, 1, 1, h, m);
    } catch (_) {
      return DateTime(2000, 1, 1);
    }
  }

  // Dotation en entier
  int get dotationInt {
    final cleaned = prix.replaceAll(RegExp(r'[^\d]'), '');
    return int.tryParse(cleaned) ?? 0;
  }

  // Icône selon type de course
  String get typeIcon {
    final t = type.toLowerCase();
    if (t.contains('plat')) return '🏇';
    if (t.contains('haies') || t.contains('obstacle')) return '🚧';
    if (t.contains('steeple') || t.contains('cross')) return '🏔️';
    if (t.contains('attelé') || t.contains('attele')) return '🎠';
    if (t.contains('monté') || t.contains('monte')) return '🧑‍🦯';
    if (t.contains('trot')) return '🎠';
    return '🏇';
  }

  // ══════════════════════════════════════════════════════════════════
  //  ★ A53 (arbitrage) — AUTORITÉ UNIQUE DU CLASSEMENT IA ACTIF
  //
  //  DEUX LISTES SÉPARÉES, ET DEUX SEULEMENT :
  //    • `partants`          → liste OFFICIELLE. Elle conserve TOUS les
  //                            chevaux publiés par la source, avec leur
  //                            statut (`statutPmu`, donc « DQ — Disqualifié »
  //                            reste affichable). AUCUNE suppression.
  //    • `partantsActifsIA`  → classement IA ACTIF. Elle exclut les chevaux
  //                            hors course.
  //
  //  DÉFAUT MESURÉ (contrôle indépendant, commit 48ccdb4) : cette liste
  //  n'existait pas. `partantsParRangIA` triait `partants` ENTIER, et les
  //  quatre chemins de production du pronostic affiché passaient la course
  //  complète au moteur (`zone_turf_service.dart:2962` et `:3448`,
  //  `ia_pronostic_engine.dart:2393` via `genererPronostic`, `:539`
  //  `extraireScoresCriteres`). Un cheval disqualifié recevait donc un rang IA
  //  et un score exploitable, et — pire — entrait dans la NORMALISATION
  //  min/max des autres chevaux (`_normaliserScores`). L'exclure après calcul
  //  n'aurait pas suffi : le correctif s'applique AVANT les 19 critères.
  //
  //  ⚠️ PRÉDICAT UNIQUE : `estHorsCourse` (défini une seule fois, plus bas
  //     dans ce fichier). Aucune seconde règle d'exclusion n'est introduite.

  /// Chevaux ACTIFS pour le classement IA : hors course exclus.
  ///
  /// ⚠️ `partants` n'est pas modifié : la liste officielle reste complète.
  List<ZtPartant> get partantsActifsIA =>
      partants.where((p) => !p.estHorsCourse).toList();

  /// Copie de travail à transmettre AU MOTEUR : elle ne porte que les
  /// chevaux actifs. La course d'origine n'est pas touchée.
  ///
  /// ⚠️ `copyWith` conserve l'effectif réglementaire (A53-3/A53-4), donc
  ///    `nombreDeclaresPartants` — et par conséquent `nbInscrits` (ARB-57) —
  ///    reste celui du programme, même si le moteur ne voit que les actifs.
  ZtCourse get courseAnalyseIA =>
      partantsActifsIA.length == partants.length
          ? this
          : copyWith(partants: partantsActifsIA);

  /// Fusion d'après analyse : la liste OFFICIELLE est reconstituée en
  /// conservant, à leur place, les chevaux hors course tels que publiés
  /// (statut intact, aucun rang ni score IA attribué), et en y réinsérant les
  /// chevaux actifs enrichis de leurs nouveaux scores.
  ///
  /// ⚠️ Aucune suppression. Un cheval disqualifié reste dans la liste avec sa
  ///    mention « DQ — Disqualifié » ; il n'a simplement plus de rang IA.
  static List<ZtPartant> fusionnerOfficielsEtClassement({
    required List<ZtPartant> officiels,
    required List<ZtPartant> actifsClasses,
  }) {
    final Map<String, ZtPartant> parNumero = <String, ZtPartant>{
      for (final p in actifsClasses) p.numero: p,
    };
    return <ZtPartant>[
      for (final o in officiels)
        if (o.estHorsCourse)
          // ⚠️ AUCUN rang ni score IA exploitable : un cheval hors course ne
          //    reçoit pas de rang. On neutralise d'éventuelles valeurs
          //    résiduelles d'un calcul antérieur — sans toucher aux données
          //    officielles (numéro, nom, statut, cote, gains…).
          o.copyWith(scoreIA: 0.0, labelIA: '', explicationIA: '', rang: 0)
        else
          (parNumero[o.numero] ?? o),
    ];
  }

  /// Classement IA : chevaux ACTIFS uniquement, triés par rang.
  ///
  /// ⚠️ Un cheval hors course n'a PLUS de rang : il n'entre donc pas dans ce
  ///    classement, et il n'est pas relégué en dernière position.
  List<ZtPartant> get partantsParRangIA {
    final sorted = [...partantsActifsIA];
    sorted.sort((a, b) => a.rang.compareTo(b.rang));
    return sorted;
  }

  /// Pronostic PMU officiel : partants triés par cote croissante (favoris en tête)
  /// Retourne les numéros des 5 premiers favoris selon les cotes PMU
  List<int> get pronosticPMU {
    final avecCote = partants.where((p) => p.coteDecimale > 0).toList()
      ..sort((a, b) => a.coteDecimale.compareTo(b.coteDecimale));
    return avecCote
        .take(5)
        .map((p) => int.tryParse(p.numero) ?? 0)
        .where((n) => n > 0)
        .toList();
  }

  /// Confiance globale IA de la course — formule enrichie v6.0
  /// Combine 3 dimensions : qualité absolue du favori + écart + régularité du top3
  /// + ajustement par calibrationScore de IaMemoryService (évite sur-estimation)
  double get confianceIA {
    final sorted = partantsParRangIA;
    if (sorted.isEmpty) return 0.0;
    if (sorted.length == 1) return sorted.first.scoreIA.clamp(40.0, 95.0);

    final score1 = sorted.first.scoreIA;
    final score2 = sorted[1].scoreIA;
    final score3 = sorted.length >= 3 ? sorted[2].scoreIA : score2;

    // A. Qualité absolue du favori (40% du calcul) — un favori à 40/100 ne peut pas être "HAUTE"
    final qualiteFavori = score1.clamp(0.0, 100.0) * 0.40;

    // B. Écart de domination entre 1er et 2ème (40% du calcul)
    final ecart12 = (score1 - score2).clamp(0.0, 50.0);
    final dominance = (ecart12 / 50.0) * 40.0; // 0→0%, 50→40%

    // C. Régularité du top3 — récompense un podium cohérent (20% du calcul)
    final cohesionTop3 = ((score2 + score3) / 2.0).clamp(0.0, 100.0) * 0.20;

    // Score brut [0, 100]
    final scoreBrut = qualiteFavori + dominance + cohesionTop3;

    // Mise à l'échelle finale : [0,100] → [40,95]
    double confiance = (40.0 + scoreBrut * 0.55).clamp(40.0, 95.0);

    // ★ v6.0 : Ajustement par calibrationScore (via IaCalibrationRegistry)
    // calibrationScore = 50 (neutre), < 50 = sur-estimé → réduire confiance
    // calibrationScore > 50 = bien calibré → légère hausse possible
    // Formule : facteur = calibration / 50, appliqué en [0.85, 1.10]
    final calib = IaCalibrationRegistry.value;
    final facteurCalib = (calib / 50.0).clamp(0.85, 1.10);
    confiance = (confiance * facteurCalib).clamp(40.0, 95.0);

    return score1 > 0 ? confiance : 0.0;
  }
}

// ─── Réunion ─────────────────────────────────────────────────────────────────
class ZtReunion {
  final String code; // R1, R2, R3, R4
  final String lieu; // Chantilly, Vincennes...
  final String discipline; // Plat, Trot, Obstacle
  final String dateStr; // ddmmyyyy
  final List<ZtCourse> courses;

  ZtReunion({
    required this.code,
    required this.lieu,
    required this.discipline,
    required this.dateStr,
    required this.courses,
  });

  factory ZtReunion.fromJson(Map<String, dynamic> j) {
    final date = j['date'] as String? ?? '';
    final courses = (j['courses'] as List<dynamic>? ?? []).map((c) {
      final course = ZtCourse.fromJson(c as Map<String, dynamic>);
      // Propager la date de la réunion aux courses pour heureDateTime
      if (date.isNotEmpty) course.dateStr = date;
      return course;
    }).toList();
    return ZtReunion(
      code: j['code'] as String? ?? '',
      lieu: j['lieu'] as String? ?? '',
      discipline: j['discipline'] as String? ?? '',
      dateStr: date,
      courses: courses,
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'lieu': lieu,
        'discipline': discipline,
        'date': dateStr,
        'courses': courses.map((c) => c.toJson()).toList(),
      };

  // ★ CHANTIER 63 — copyWith : SEULE façon autorisée de dériver un ZtReunion.
  ZtReunion copyWith({
    String? code,
    String? lieu,
    String? discipline,
    String? dateStr,
    List<ZtCourse>? courses,
  }) =>
      ZtReunion(
        code: code ?? this.code,
        lieu: lieu ?? this.lieu,
        discipline: discipline ?? this.discipline,
        dateStr: dateStr ?? this.dateStr,
        courses: courses ?? this.courses,
      );

  // Icône hippodrome selon type
  //
  // ★ AUDIT 24/12 — représentation VISUELLE seulement (aucun calcul).
  //   `_pmuDisciplineToZt` produit « Haies », « Steeple Chase », « Cross »
  //   (il n'émet JAMAIS le mot « obstacle »). Le test sur « obstacle » était
  //   donc du code mort et « Cross » tombait sur l'icône du plat.
  //   Classification métier : Obstacle = Haies ∪ Steeple-chase ∪ Cross.
  String get disciplineIcon {
    final d = discipline.toLowerCase();
    if (d.contains('trot') || d.contains('attel') || d.contains('mont')) {
      return '🎠';
    }
    if (d.contains('obstacle') ||
        d.contains('haies') ||
        d.contains('steeple') ||
        d.contains('cross')) {
      return '🚧';
    }
    return '🏇';
  }

  // Couleur selon discipline
  int get disciplineColor {
    final d = discipline.toLowerCase();
    if (d.contains('trot') || d.contains('attel') || d.contains('mont')) {
      return 0xFF7B68EE; // violet
    }
    // ★ AUDIT 24/12 — même correctif d'exclusion que `disciplineIcon` :
    //   « Haies » / « Steeple Chase » / « Cross » étaient colorés en plat.
    if (d.contains('obstacle') ||
        d.contains('haies') ||
        d.contains('steeple') ||
        d.contains('cross')) {
      return 0xFFE67E22; // orange
    }
    return 0xFF2E7D52; // vert plat
  }

  // Nombre total de partants
  int get totalPartants => courses.fold(0, (acc, c) => acc + c.partants.length);

  // Course Quinté si elle existe
  ZtCourse? get quinteOrNull {
    try {
      return courses.firstWhere((c) => c.isQuinte);
    } catch (_) {
      return null;
    }
  }
}

// ─── Pronostic IA complet ────────────────────────────────────────────────────
class PronosticIA {
  final String numCourse;
  final String nomCourse;
  final String heure;
  final String hippodrome;
  final List<ZtPartant> top5; // Top 5 chevaux triés par score IA
  final String selection; // "3-7-1-5-12"
  final double confianceGlobale; // 0-100
  final String analyseTextuelle;
  final String conseil; // libellé de présentation du pari conseillé

  /// ★ CORRECTION BLOC 3 — ANOMALIE A26 (chantier 41) — TYPE DE PARI CANONIQUE.
  ///
  /// DÉFAUT CORRIGÉ
  /// --------------
  /// Avant cette correction, la seule source du type de pari était la CHAÎNE
  /// `conseil`. Les écrans qui avaient besoin du type métier le RECONSTRUISAIENT
  /// par recherche de sous-chaînes (`course_detail_screen._typePariDuConseil`).
  /// Cette reconstruction s'est révélée fausse de façon mesurable :
  ///
  ///   la phrase « Tiercé conseillé — 4 candidats IA fiables (N°1, 2, 3) —
  ///   Quarté+ non disponible PMU » contient « QUARTÉ » et était donc
  ///   reconstruite en « Quarté+ », alors que la décision était « Tiercé ».
  ///   (Mesuré par `test/a26_coexistence_bareme_test.dart`, cas A26-COEX-4.2.)
  ///
  /// CE QUE CE CHAMP EST
  /// -------------------
  /// La DÉCISION, transportée telle quelle depuis `cascadeRecommandation()`
  /// (source de référence unique). Il n'est jamais recalculé par un écran.
  /// Libellés possibles : 'Quinté+', 'Quarté+', 'Tiercé', 'Couplé Gagnant',
  /// 'Couplé Placé', 'Gagnant+Placé', 'Simple Gagnant', 'Simple Placé',
  /// 'À surveiller'.
  final String typePari;

  /// Nombre de chevaux à retenir pour ce type de pari, TEL QUE DÉCIDÉ par la
  /// cascade (`RecommandationPari.nbNumeros`). 0 pour une abstention.
  /// Remplace la reconstruction `course_detail_screen._nbChevauxPourConseil`.
  final int nbNumerosPari;

  PronosticIA({
    required this.numCourse,
    required this.nomCourse,
    required this.heure,
    required this.hippodrome,
    required this.top5,
    required this.selection,
    required this.confianceGlobale,
    required this.analyseTextuelle,
    required this.conseil,
    // ★ A26 — valeurs par défaut : un `PronosticIA` construit par un ancien
    //   appelant (ou par un test) reste compilable et conserve l'ancien
    //   comportement de présentation. `typePari` vide signifie « non renseigné »,
    //   et les consommateurs retombent alors sur l'analyse de la phrase.
    this.typePari = '',
    this.nbNumerosPari = 0,
  });

  /// Le type de pari est-il renseigné par la cascade ?
  bool get typePariRenseigne => typePari.isNotEmpty;

  /// Y a-t-il abstention ? S'appuie sur la décision, jamais sur le libellé.
  bool get estAbstentionPari =>
      typePari == 'À surveiller' || typePari.isEmpty;
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★ ARB-A8 — ÉLO : point neutre ramené sur la valeur INITIALE.
//
//  Déclaré au niveau du fichier (et non dans la classe) pour être lisible par
//  les tests sans instancier un partant, et pour rendre la bascule unique.
//
//  `false` restaure EXACTEMENT l'ancienne formule `(rating − 1200) / 8`, ce qui
//  permet la comparaison et un retour arrière sûr. `true` applique
//  `50 + (rating − 1500) / 8`, de même pente : le classement des chevaux
//  connus entre eux est inchangé, seul le point neutre se déplace.
// ═══════════════════════════════════════════════════════════════════════════

// ═══════════════════════════════════════════════════════════════════════════
//  ★ ARB-A8 — FORMULE ELO UNIQUE EN PRODUCTION (décision du 14/12/2026)
//
//  L'installation repart NEUVE : il n'y a plus rien à migrer, donc plus aucune
//  raison de conserver deux formules en production. Une seule est retenue :
//
//        M = clamp(50 + (rating − 1500) / 8, 0, 100)
//
//  Références : 1200 → 12,5 · 1400 → 37,5 · 1500 → 50 · 1600 → 62,5 ·
//               1800 → 87,5 · 1900 → 100
//
//  ⚠️ CE QUI A ÉTÉ SUPPRIMÉ, ET POURQUOI
//  ─────────────────────────────────────
//  Il existait QUATRE définitions concurrentes de la même note :
//    1. `ZtPartant.scoreElo`        → `50 + (r−1500)/8` sous bascule (CORRECTE) ;
//    2. `EloScore.scoreNormalise`   → `(r−1200)/8` SANS bascule (ancienne,
//       produisait 1500 → 37,5) — donc le repli « inconnu = 1500 » devenait
//       une note PÉNALISANTE au lieu d'une neutralité ;
//    3. `fiche_cheval_screen`       → `((r−1000)/1500)` : une barre de
//       progression, pas une note IA — troisième échelle, même valeur affichée
//       qu'un critère alors qu'elle n'en est pas un ;
//    4. la variante V-E1 de la recherche (`noteEloCentree`), qui porte
//       exactement la formule retenue.
//
//  La bascule `kArbA8EloCentre` est SUPPRIMÉE : elle ne servait qu'à rendre la
//  comparaison possible AVANT décision, et à garantir un retour arrière pendant
//  la transition d'un ancien apprentissage. Sans migration, elle n'a plus
//  d'objet et ne peut que réintroduire l'ancienne formule par erreur.
//
//  ⚠️ AUCUN RECALCUL HISTORIQUE : les ELO accumulés par `EloService` ne sont
//     pas touchés ; seule la TRADUCTION rating → note est unifiée.
// ═══════════════════════════════════════════════════════════════════════════

/// Valeur ELO de référence : l'ELO de base d'`EloService`. Un cheval à cette
/// valeur reçoit la note neutre 50.
const double kArbA8EloPointNeutre = 1500.0;

/// ★ UNIQUE conversion `rating ELO → note 0-100` de la production.
///
/// ⚠️ TOUT autre calcul de note ELO dans `lib/` est un DÉFAUT. Cette fonction
///    existe pour qu'il n'y ait qu'un seul endroit à corriger, et pour que la
///    garde `arb_a8_elo_centre_test.dart` puisse la vérifier par lecture.
double noteEloDepuisRating(double rating) {
  // Un cheval inconnu reçoit la NEUTRALITÉ 50 — pas une note basse. C'est la
  // distinction que la quatrième définition concurrente confondait.
  if (rating <= 0) return 50.0;
  return (50.0 + (rating - kArbA8EloPointNeutre) / 8.0).clamp(0.0, 100.0);
}
