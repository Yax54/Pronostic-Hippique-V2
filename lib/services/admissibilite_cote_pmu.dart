// ═══════════════════════════════════════════════════════════════════════════
//  ADMISSIBILITÉ TEMPORELLE DE LA COTE PMU
//
//  ── LE DÉFAUT QUE CE FICHIER CORRIGE ─────────────────────────────────────
//
//  `zone_turf_service.dart` (avant correction) lisait la cote d'un partant
//  ainsi :
//
//      final rapportDirect = pm['dernierRapportDirect'];
//      if (rapportDirect is Map) coteVal = direct['rapport'];
//      if (coteVal <= 0 && rapportRef is Map) coteVal = ref['rapport'];
//
//  ⇒ Le rapport DIRECT est lu EN PREMIER, et AUCUN des deux rapports n'est
//    contrôlé en date. Or les deux portent un champ `dateRapport` (epoch ms).
//
//  MESURES (corpus de recherche, 5 336 fichiers) :
//    • corpus témoin (captures authentiquement avant-course, 58 fichiers,
//      741 partants) : `dernierRapportDirect` présent chez 689 partants,
//      et 0 / 689 postérieur au départ (médiane −244,4 min).
//      ⇒ le DIRECT n'est PAS structurellement une donnée d'après-course.
//    • corpus brut (captures faites après la course) : `dernierRapportDirect`
//      présent chez 31 453 / 31 453 partants, postérieur au départ chez
//      31 389 / 31 453 (99,80 %), médiane +1,3 min.
//      `dernierRapportReference` : 30 712 / 31 354 avant le départ (98,0 %),
//      médiane −30,0 min.
//
//  ⇒ CONCLUSION : le défaut n'est pas la NATURE du champ `dernierRapportDirect`
//    — c'est l'ABSENCE DE CONTRÔLE TEMPOREL. Une cote directe est parfaitement
//    exploitable si elle était réellement disponible à l'instant de décision.
//
//  ── CE QUE CE FICHIER FAIT, ET CE QU'IL NE FAIT PAS ──────────────────────
//
//  Il DÉCIDE laquelle des deux cotes est admissible pour un calcul donné. Il ne
//  modifie :
//    • ni l'acquisition réseau des cotes (`chargerProgramme`, `_chargerPartants`) ;
//    • ni `PmuParticipant.cote` / `coteDirect` / `coteAffichee`
//      (`pmu_models.dart:464`), donc ni l'affichage temps réel, ni le suivi
//      toutes les trois minutes ;
//    • ni `CoteTrackerService` ni ses instantanés (historiques conservés) ;
//    • ni la formule S du chantier 56, ni β = 1, ni λ = 0, ni les 18
//      coefficients externes ;
//    • ni les 19 critères ni leur poids : `_scoreCote` reçoit simplement une
//      cote absente là où aucune cote n'est admissible, ce qu'il traite déjà
//      par sa neutralité documentée (50,0).
//
//  ⚠️ AUCUNE COTE DE SUBSTITUTION. Quand aucune des deux n'est admissible, la
//     valeur rendue est `null` — jamais 0,0, jamais une moyenne, jamais la
//     dernière valeur connue. L'appelant écrit alors une cote VIDE, qui est
//     l'état « donnée indisponible » déjà prévu par la chaîne.
//
//  ⚠️ AUCUN RECALCUL RÉTROACTIF. Ce fichier ne touche aucun pronostic déjà
//     enregistré, aucun historique d'apprentissage, aucun instantané T0.
//
//  ── LES DEUX BORNES (identiques à `admissibilite_temporelle_r.dart`) ──────
//
//    (1) L'INSTANT DE DÉCISION — la cote ne doit pas être postérieure à
//        l'instant où le calcul est mené. En production cet instant précède le
//        départ ; en rejeu il lui est postérieur, et c'est alors la borne (2)
//        qui décide seule.
//    (2) LE DÉPART — aucune observation postérieure au départ ne peut
//        influencer un pronostic antérieur.
//        ⚠️ Ce n'est PAS le verrou T−10 : voir la note au point 7 de
//        `controlerCotePmu`. Appliquer T−10 ici écartait des cotes valides
//        pour toute course chargée moins de 10 min avant son départ.
//
//  ── TROIS VERDICTS, ET RIEN D'AUTRE ──────────────────────────────────────
//
//  Un défaut à « admissible » serait le mensonge silencieux que l'ARB-51 §3
//  interdit. Un horodatage ABSENT n'est pas un horodatage FAUX : il rend
//  `indetermine`, pas `exclu`. La distinction est conservée jusqu'au motif.
// ═══════════════════════════════════════════════════════════════════════════

/// Verdict d'admissibilité temporelle d'UNE cote PMU.
enum AdmissibiliteCote {
  /// La preuve temporelle existe et respecte les deux bornes.
  admissible,

  /// L'admissibilité ne peut pas être établie (horodatage ou départ absent).
  /// ⚠️ Aucune conclusion : ce n'est pas un refus, c'est une absence de preuve.
  indetermine,

  /// La preuve existe et viole une borne : la cote est écartée du calcul.
  exclu,
}

/// Provenance d'une cote : les deux seuls champs PMU qui en portent une.
enum ProvenanceCote {
  /// `dernierRapportDirect` — la plus fraîche, `typeRapport = 'DIRECT'`.
  directe,

  /// `dernierRapportReference` — `typeRapport = 'REFERENCE'`.
  reference,
}

/// Source effectivement retenue après contrôle.
enum SourceCoteRetenue { directe, reference, aucune }

/// Motifs de refus ou d'indétermination. Constantes : un motif affiché ne doit
/// jamais être une chaîne construite à la volée, sinon il n'est pas testable.
const String kMotifCoteAbsente = 'rapport absent';
const String kMotifCoteTypePariInattendu = 'typePari inattendu';
const String kMotifCoteNumeroIncoherent = 'numPmu1 ne correspond pas au partant';
const String kMotifCoteDateAbsente = 'dateRapport absente ou invalide';
const String kMotifCoteMontantAbsent = 'rapport absent ou nul';
const String kMotifCotePosterieureDecision =
    'dateRapport postérieure à l\'instant de décision';
const String kMotifCotePosterieureDepart =
    'dateRapport postérieure au départ';
const String kMotifCoteDepartIndetermine = 'heure de départ indéterminée';

/// Le SEUL type de pari dont une cote sert à l'alimentation des critères.
///
/// ⚠️ Mesuré : `E_SIMPLE_GAGNANT` est le typePari de 100 % des rapports du
///    corpus (9 686 / 9 686 en Référence, 9 711 / 9 711 en Direct, échantillon
///    de 800 fichiers). Un rapport d'un autre type serait une donnée d'une
///    AUTRE nature servie à la place de celle attendue : il est écarté.
const String kTypePariCoteAdmise = 'E_SIMPLE_GAGNANT';

/// Recopie de `kFenetreVerrouillageT10` (`lecture_externe_t0.dart:51`).
///
/// ⚠️ POURQUOI ELLE N'EST PAS IMPORTÉE. Le module R importe
///    `lecture_externe_t0.dart`, qui importe le dépôt SQLite. Le présent
///    fichier est appelé depuis `zone_turf_service` à chaque partant de chaque
///    course : lui faire tirer la chaîne SQLite pour lire une constante serait
///    un coût sans contrepartie. La valeur est donc recopiée à l'IDENTIQUE, et
///    un test compare les deux constantes (`admissibilite_cote_pmu_test.dart`)
///    pour qu'une divergence future échoue au lieu de passer inaperçue.
const Duration kFenetreVerrouillageT10Cote = Duration(minutes: 10);

/// Verdict d'admissibilité pour UN rapport, avec son motif.
///
/// `[montant]` est la valeur publiée telle quelle quand le verdict est
/// `admissible`, et `null` dans tous les autres cas. Il n'y a donc aucun
/// chemin par lequel une valeur écartée pourrait être lue par mégarde.
class VerdictCote {
  final ProvenanceCote provenance;
  final AdmissibiliteCote admissibilite;

  /// Montant publié, ou `null` si non admissible.
  final double? montant;

  /// Horodatage du rapport, ou `null` s'il est absent.
  final DateTime? dateRapport;

  /// Motif, ou `null` quand le verdict est `admissible`.
  final String? motif;

  const VerdictCote({
    required this.provenance,
    required this.admissibilite,
    this.montant,
    this.dateRapport,
    this.motif,
  });

  bool get estAdmissible => admissibilite == AdmissibiliteCote.admissible;
  bool get estIndetermine => admissibilite == AdmissibiliteCote.indetermine;
  bool get estExclu => admissibilite == AdmissibiliteCote.exclu;
}

/// Résultat de la sélection sur les DEUX rapports d'un partant.
class CoteRetenue {
  /// Cote effectivement admissible, ou `null` si aucune ne l'est.
  final double? cote;

  /// Source retenue.
  final SourceCoteRetenue source;

  /// Verdicts des deux rapports, conservés pour l'audit et les tests.
  final VerdictCote? verdictDirect;
  final VerdictCote? verdictReference;

  const CoteRetenue({
    required this.cote,
    required this.source,
    this.verdictDirect,
    this.verdictReference,
  });

  bool get aucune => source == SourceCoteRetenue.aucune;
}

/// Contrôle temporel d'UN rapport PMU.
///
/// Paramètres :
///   • [rapport]         — la valeur brute publiée (`dernierRapportDirect` ou
///                         `dernierRapportReference`), non typée : le JSON PMU
///                         peut rendre `null`, un `Map`, ou autre chose.
///   • [provenance]      — lequel des deux champs on est en train de lire.
///   • [numeroAttendu]   — le numéro du partant auquel ce rapport est rattaché.
///   • [heureDepart]     — l'heure de départ de la course, ou `null` si elle
///                         n'est pas déterminée. `null` ⇒ `indetermine` : on
///                         ne peut pas prouver la borne (2), donc on ne
///                         déclare rien.
///   • [instantDecision] — l'instant où le calcul est mené.
VerdictCote controlerCotePmu({
  required Object? rapport,
  required ProvenanceCote provenance,
  required String numeroAttendu,
  required DateTime? heureDepart,
  required DateTime instantDecision,
}) {
  VerdictCote refus(AdmissibiliteCote a, String m) =>
      VerdictCote(provenance: provenance, admissibilite: a, motif: m);

  // ── 1. Le rapport doit exister et être un objet.
  if (rapport is! Map) {
    return refus(AdmissibiliteCote.indetermine, kMotifCoteAbsente);
  }

  // ── 2. Il doit porter sur le pari attendu. Un rapport d'un autre typePari
  //      ne décrit pas la même grandeur : il est ÉCARTÉ, pas mis en attente.
  final String typePari = (rapport['typePari'] as String? ?? '').trim();
  if (typePari != kTypePariCoteAdmise) {
    return refus(AdmissibiliteCote.exclu, kMotifCoteTypePariInattendu);
  }

  // ── 3. Il doit porter sur CE cheval. Mesuré : `numPmu1` est toujours
  //      cohérent sur le témoin (0 écart / 741). Le contrôle est conservé
  //      parce qu'il est gratuit et qu'une incohérence attribuerait la cote
  //      d'un autre cheval.
  final Object? numPmu1 = rapport['numPmu1'];
  if (numPmu1 != null && '$numPmu1'.trim() != numeroAttendu.trim()) {
    return refus(AdmissibiliteCote.exclu, kMotifCoteNumeroIncoherent);
  }

  // ── 4. Le montant doit être une valeur exploitable.
  final double? montant = (rapport['rapport'] as num?)?.toDouble();
  if (montant == null || montant <= 0) {
    return refus(AdmissibiliteCote.indetermine, kMotifCoteMontantAbsent);
  }

  // ── 5. L'horodatage doit exister. Un horodatage absent n'est PAS un
  //      horodatage faux : `indetermine`, jamais `exclu`, jamais « admissible
  //      par défaut ».
  final Object? dateBrute = rapport['dateRapport'];
  final int? dateMs = dateBrute is int
      ? dateBrute
      : (dateBrute is num ? dateBrute.toInt() : null);
  if (dateMs == null || dateMs <= 0) {
    return refus(AdmissibiliteCote.indetermine, kMotifCoteDateAbsente);
  }
  // `dateRapport` est publié en epoch MILLISECONDES (vérifié sur le corpus :
  // 1797156001000 pour une course partant à 1797162000000). Aucune autre
  // unité n'est acceptée, aucune n'est supposée.
  final DateTime dateRapport =
      DateTime.fromMillisecondsSinceEpoch(dateMs, isUtc: true);

  // ── 6. BORNE (1) — pas de cote du futur par rapport au calcul.
  if (dateRapport.isAfter(instantDecision.toUtc())) {
    return refus(AdmissibiliteCote.exclu, kMotifCotePosterieureDecision);
  }

  // ── 7. BORNE (2) — pas d'observation postérieure au DÉPART.
  //
  //   ⚠️ CE N'EST **PAS** LE VERROU T−10. Rectification assumée : une première
  //      version de ce fichier appliquait `heureDepart − 10 min` en recopiant
  //      le module R. C'était TROP STRICT et cela dégradait le comportement
  //      réel : pour une course chargée moins de 10 minutes avant son départ
  //      — cas courant d'un utilisateur qui ouvre l'application au moment du
  //      départ — la borne aurait écarté TOUTES les cotes, y compris une cote
  //      parfaitement disponible à l'instant du calcul.
  //      Le verrou T−10 est le contrat du pronostic IA + PMU VERROUILLÉ
  //      (ARB-51, `kFenetreVerrouillageT10`) ; il n'a pas à être dupliqué ici.
  //      L'arbitrage validé énonce exactement deux interdits :
  //        • pas postérieure à l'instant du calcul ;
  //        • pas issue d'une observation postérieure au départ.
  if (heureDepart == null) {
    return refus(AdmissibiliteCote.indetermine, kMotifCoteDepartIndetermine);
  }
  if (dateRapport.isAfter(heureDepart.toUtc())) {
    return refus(AdmissibiliteCote.exclu, kMotifCotePosterieureDepart);
  }

  return VerdictCote(
    provenance: provenance,
    admissibilite: AdmissibiliteCote.admissible,
    montant: montant,
    dateRapport: dateRapport,
  );
}

/// Sélection de LA cote d'un partant, dans l'ordre métier historique :
/// la DIRECTE d'abord (c'est la plus fraîche), puis la RÉFÉRENCE en repli.
///
/// ⚠️ L'ordre de préférence est celui du code d'origine : il n'est pas
///    inversé. Ce qui change est qu'une cote n'est retenue que si ELLE-MÊME
///    satisfait les deux bornes. Une directe inadmissible n'empêche pas la
///    référence de servir, si celle-ci est admissible.
CoteRetenue selectionnerCoteAdmissible({
  required Object? rapportDirect,
  required Object? rapportReference,
  required String numeroAttendu,
  required DateTime? heureDepart,
  required DateTime instantDecision,
}) {
  final VerdictCote vDirect = controlerCotePmu(
    rapport: rapportDirect,
    provenance: ProvenanceCote.directe,
    numeroAttendu: numeroAttendu,
    heureDepart: heureDepart,
    instantDecision: instantDecision,
  );
  if (vDirect.estAdmissible) {
    return CoteRetenue(
      cote: vDirect.montant,
      source: SourceCoteRetenue.directe,
      verdictDirect: vDirect,
    );
  }

  final VerdictCote vRef = controlerCotePmu(
    rapport: rapportReference,
    provenance: ProvenanceCote.reference,
    numeroAttendu: numeroAttendu,
    heureDepart: heureDepart,
    instantDecision: instantDecision,
  );
  if (vRef.estAdmissible) {
    return CoteRetenue(
      cote: vRef.montant,
      source: SourceCoteRetenue.reference,
      verdictDirect: vDirect,
      verdictReference: vRef,
    );
  }

  // ── AUCUNE COTE DE SUBSTITUTION. `cote` reste `null`, la source est
  //    `aucune`, et les deux verdicts sont conservés pour que la raison soit
  //    auditable. L'appelant écrit une cote VIDE — l'état « donnée
  //    indisponible » que la chaîne traite déjà.
  return CoteRetenue(
    cote: null,
    source: SourceCoteRetenue.aucune,
    verdictDirect: vDirect,
    verdictReference: vRef,
  );
}
