// ═══════════════════════════════════════════════════════════════════════════
//  PERSISTANCE ADDITIVE DES PROBABILITÉS — CAPTURE À L'INSTANT T0
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── LE PROBLÈME QUE CE MODULE RÉSOUT ──────────────────────────────────────
//
//  Le §10 de la consigne exige de CONSERVER, quand elles existent :
//
//    · le score technique de chaque cheval ;
//    · sa probabilité de victoire ;
//    · sa probabilité de placement ;
//    · la probabilité de réussite complète du pari ;
//    · le type exact de pari ;
//    · la sélection effective ;
//    · la définition de l'événement probabiliste ;
//    · la provenance et la version de calibration ;
//    · l'instant de référence.
//
//  Or `IaPronostic` ne portait, jusqu'ici, NI la distribution de victoire, NI
//  les probabilités par cheval : il ne conservait que `scoresIA`. Un écran qui
//  voulait afficher « Victoire 32 % » sur un pronostic ancien n'avait donc
//  d'autre choix que de RECALCULER avec les paramètres d'aujourd'hui — ce que
//  le §10 interdit nommément.
//
//  ── CE QUE CE MODULE EST ──────────────────────────────────────────────────
//
//  Un CAPTUREUR : il lit le contexte D4 de l'INSTANT de la décision (par le
//  producteur unique `contexteD4PourCourse`), en extrait les grandeurs déjà
//  publiées, et les rend sous une forme SÉRIALISABLE qui voyagera dans
//  `IaPronostic`.
//
//  ── CE QU'IL N'EST PAS, ET NE FERA JAMAIS ────────────────────────────────
//
//  · il ne calcule AUCUNE probabilité : distribution, victoire, placement et
//    réussite du pari viennent respectivement de
//    `ProbabilitesDecisionnelles.distributionVictoire`, de `probabilitesParCheval`
//    et de `reussiteCompleteDuPari` — les modules déjà validés ;
//  · il ne choisit NI échelle, NI β, NI calibration : la table est celle que
//    le producteur unique a employée, et son origine est consignée TELLE QUELLE ;
//  · il n'écrit rien, ne lit aucune horloge : l'instant de référence est celui
//    de la fiche (`IaPronostic.datePronostic`), déjà établi par l'appelant ;
//  · il n'invente aucune valeur : une grandeur non calculable reste `null`, et
//    son motif est conservé ;
//  · il n'importe NI le module de recalibration dynamique NI celui de
//    calibration des probabilités (les deux seuls modules protégés par la
//    garde R-13.1) : la capture ne fait que LIRE ce que le producteur unique
//    a déjà publié.
//
//  ── LA RÈGLE DE NON-RÉÉCRITURE (§10) ──────────────────────────────────────
//
//  Une fois ces grandeurs écrites dans une fiche T0, AUCUN code ne les
//  recalcule. Les fiches ne sont créées qu'une fois (`enregistrerPronostic`
//  sort immédiatement si la clé existe déjà) : une évolution ultérieure des
//  poids V6 ou de la calibration ne peut donc pas réécrire une probabilité
//  historique.
// ═══════════════════════════════════════════════════════════════════════════
library;

import '../../models/zt_models.dart';
import 'decision_d4_course.dart' show ContexteD4, contexteD4PourCourse;
import 'probabilites_par_cheval.dart' show DistributionParCheval, probabilitesParCheval;
import 'raccordement_seuils_d4.dart' show ProbabilitesDecisionnelles;
import 'reussite_pari_complet.dart'
    show ReussitePari, profondeurSelectionPourType, reussiteCompleteDuPari;
import 'seuils_decisionnels_d4.dart'
    show TableCalibrationDecisionnelle, kSeuilsD4Actifs;

/// La version du FORMAT de capture — incrémentée si la forme change.
///
/// ⚠️ Ce n'est pas la version de la formule des 19 critères
///    (`kVersionFormuleCriteres`), ni celle de la table de calibration
///    (`table.origine`). Trois marques distinctes, jamais confondues.
const String kVersionCaptureProbabilites = 'cap-prob-1';

/// Les probabilités d'UN cheval, telles qu'elles ont été publiées à T0.
class ProbabiliteChevalT0 {
  const ProbabiliteChevalT0({
    required this.numero,
    this.victoire,
    this.placement,
    this.placementCalibre,
    this.scorePoints,
  });

  final String numero;

  /// `p = softmax(β·S)`, telle que publiée. `null` = non disponible.
  final double? victoire;

  /// `H_SP` recalée pour `simple_place_gp`. `null` = non disponible.
  final double? placement;

  /// true pour Platt, false pour Harville, null si la méthode est inconnue.
  final bool? placementCalibre;

  /// Score technique en POINTS (jamais un pourcentage).
  final double? scorePoints;

  Map<String, dynamic> versJson() => <String, dynamic>{
        'n': numero,
        if (victoire != null) 'v': victoire,
        if (placement != null) 'p': placement,
        if (placementCalibre != null) 'pc': placementCalibre,
        if (scorePoints != null) 's': scorePoints,
      };

  static ProbabiliteChevalT0? depuisJson(Object? brut) {
    if (brut is! Map) return null;
    final Object? n = brut['n'];
    if (n is! String || n.isEmpty) return null;
    return ProbabiliteChevalT0(
      numero: n,
      victoire: (brut['v'] as num?)?.toDouble(),
      placement: (brut['p'] as num?)?.toDouble(),
      placementCalibre: brut['pc'] is bool ? brut['pc'] as bool : null,
      scorePoints: (brut['s'] as num?)?.toDouble(),
    );
  }
}

/// La capture complète des probabilités d'une fiche T0.
///
/// ⚠️ Tous les champs sont FACULTATIFS à la lecture : une fiche ancienne, qui
///    ne porte pas cette capture, se relit sans erreur et rend `null` — ce qui
///    est exactement « grandeur non conservée », et non « grandeur nulle ».
class CaptureProbabilitesT0 {
  const CaptureProbabilitesT0({
    required this.versionCapture,
    required this.typePari,
    required this.selection,
    required this.definitionEvenement,
    required this.evenementCalibre,
    required this.origineCalibration,
    required this.probabilitesParCheval,
    required this.placesPayees,
    this.probabiliteReussiteComplete,
    this.libelleGrandeurPartielle,
    this.probabilitePartielle,
    this.motifIndisponibilite,
    this.dateMesureCalibration,
    this.declencheurArme,
  });

  final String versionCapture;

  /// Le type de pari auquel se rapporte la réussite enregistrée.
  final String typePari;

  /// La SÉLECTION EFFECTIVE au moment de la capture.
  final List<String> selection;

  /// Définition en clair de l'événement probabiliste mesuré.
  final String definitionEvenement;

  /// Clé d'événement de la table §8.4 employée, ou `null`.
  final String? evenementCalibre;

  /// `initiale_fable` ou `reestimee` — la provenance de la calibration.
  final String origineCalibration;

  /// Instant de mesure de la calibration, quand il est connu.
  final DateTime? dateMesureCalibration;

  /// Écart prévu/observé au-delà de deux erreurs-types ?
  final bool? declencheurArme;

  /// Les probabilités publiées, par numéro de cheval.
  final List<ProbabiliteChevalT0> probabilitesParCheval;

  /// Nombre de places rémunérées retenu pour la course.
  final int placesPayees;

  /// Probabilité de réussite COMPLÈTE du pari, ou `null`.
  final double? probabiliteReussiteComplete;

  /// Nom exact de la grandeur PARTIELLE, quand il en existe une.
  final String? libelleGrandeurPartielle;

  /// La grandeur partielle elle-même, sous son nom exact.
  final double? probabilitePartielle;

  /// Motif d'indisponibilité de la réussite complète, ou `null`.
  final String? motifIndisponibilite;

  bool get reussiteCompleteDisponible =>
      probabiliteReussiteComplete != null && motifIndisponibilite == null;

  /// Probabilité de victoire conservée pour un numéro, ou `null`.
  double? victoireDe(String numero) {
    for (final ProbabiliteChevalT0 c in probabilitesParCheval) {
      if (c.numero == numero) return c.victoire;
    }
    return null;
  }

  /// Probabilité de placement conservée pour un numéro, ou `null`.
  bool? placementCalibreDe(String numero) {
    for (final ProbabiliteChevalT0 c in probabilitesParCheval) {
      if (c.numero == numero) return c.placementCalibre;
    }
    return null;
  }

  double? placementDe(String numero) {
    for (final ProbabiliteChevalT0 c in probabilitesParCheval) {
      if (c.numero == numero) return c.placement;
    }
    return null;
  }

  /// Sérialisation ADDITIVE. Chaque clé absente reste absente : une capture
  /// réduite n'écrit pas de `null` inutile.
  Map<String, dynamic> versJson() => <String, dynamic>{
        'vc': versionCapture,
        'tp': typePari,
        'sel': selection,
        'def': definitionEvenement,
        if (evenementCalibre != null) 'ec': evenementCalibre,
        'oc': origineCalibration,
        if (dateMesureCalibration != null)
          'dm': dateMesureCalibration!.toIso8601String(),
        if (declencheurArme != null) 'da': declencheurArme,
        'ppc': probabilitesParCheval.map((c) => c.versJson()).toList(),
        'pl': placesPayees,
        if (probabiliteReussiteComplete != null)
          'rc': probabiliteReussiteComplete,
        if (libelleGrandeurPartielle != null) 'lgp': libelleGrandeurPartielle,
        if (probabilitePartielle != null) 'rp': probabilitePartielle,
        if (motifIndisponibilite != null) 'mi': motifIndisponibilite,
      };

  /// Relecture TOLÉRANTE. Rend `null` si la capture est inexploitable : une
  /// capture partielle ne doit pas produire d'objet qui aurait l'air complet.
  static CaptureProbabilitesT0? depuisJson(Object? brut) {
    if (brut is! Map) return null;
    final Object? version = brut['vc'];
    final Object? type = brut['tp'];
    if (version is! String || version.isEmpty) return null;
    if (type is! String || type.isEmpty) return null;

    final List<ProbabiliteChevalT0> chevaux = <ProbabiliteChevalT0>[];
    final Object? ppc = brut['ppc'];
    if (ppc is List) {
      for (final Object? e in ppc) {
        final ProbabiliteChevalT0? c = ProbabiliteChevalT0.depuisJson(e);
        if (c != null) chevaux.add(c);
      }
    }

    final Object? sel = brut['sel'];
    final List<String> selection = <String>[
      if (sel is List)
        for (final Object? s in sel)
          if (s is String) s,
    ];

    final Object? dateMesure = brut['dm'];
    return CaptureProbabilitesT0(
      versionCapture: version,
      typePari: type,
      selection: selection,
      definitionEvenement:
          brut['def'] is String ? brut['def'] as String : '',
      evenementCalibre: brut['ec'] is String ? brut['ec'] as String : null,
      origineCalibration:
          brut['oc'] is String ? brut['oc'] as String : '',
      dateMesureCalibration:
          dateMesure is String ? DateTime.tryParse(dateMesure) : null,
      declencheurArme: brut['da'] is bool ? brut['da'] as bool : null,
      probabilitesParCheval: chevaux,
      placesPayees: (brut['pl'] as num?)?.toInt() ?? 0,
      probabiliteReussiteComplete: (brut['rc'] as num?)?.toDouble(),
      libelleGrandeurPartielle:
          brut['lgp'] is String ? brut['lgp'] as String : null,
      probabilitePartielle: (brut['rp'] as num?)?.toDouble(),
      motifIndisponibilite: brut['mi'] is String ? brut['mi'] as String : null,
    );
  }

  @override
  String toString() => 'CaptureProbabilitesT0($typePari, '
      '${probabilitesParCheval.length} cheval(aux), '
      'réussite=${reussiteCompleteDisponible ? probabiliteReussiteComplete!.toStringAsFixed(4) : "NON DISPONIBLE"}, '
      'calibration=$origineCalibration)';
}

/// ★ CAPTURE les probabilités d'une course À L'INSTANT de la décision.
///
/// Rend `null` UNIQUEMENT si D4 ne participe pas (seuils inactifs) : dans ce
/// cas il n'existe aucune probabilité à conserver, et on n'en fabrique pas.
///
/// ⚠️ Une distribution INDISPONIBLE ne rend PAS `null` : elle rend une capture
///    qui porte son MOTIF. La différence est décisive — `null` signifie
///    « aucune probabilité n'a été publiée », tandis qu'une capture avec motif
///    signifie « une probabilité a été examinée et refusée ». La seconde est
///    une preuve, la première un silence.
CaptureProbabilitesT0? capturerProbabilitesT0({
  required ZtCourse course,
  required String typePari,
  required List<String> numerosSelection,
  TableCalibrationDecisionnelle? table,
  List<double>? theta,
  bool seuilsActifs = kSeuilsD4Actifs,
}) {
  final ContexteD4? ctx = contexteD4PourCourse(
    course,
    table: table,
    theta: theta,
    seuilsActifs: seuilsActifs,
  );
  if (ctx == null) return null;

  final TableCalibrationDecisionnelle t = ctx.table;

  // ── Les probabilités par cheval : publication, jamais recalcul ──────────
  final DistributionParCheval distribution = probabilitesParCheval(
    probabilites: ctx.probabilites,
    nbInscrits: course.nombreDeclaresPartants,
  );

  final Map<String, double> scores = <String, double>{
    for (final ZtPartant p in course.partants) p.numero: p.scoreIA,
  };

  //   On consigne TOUS les chevaux de la distribution publiée, pas seulement
  //   la sélection : un ticket peut porter une sélection élargie, et le §6
  //   interdit de tronquer arbitrairement.
  final List<ProbabiliteChevalT0> chevaux = <ProbabiliteChevalT0>[
    for (final String num in distribution.ordre)
      ProbabiliteChevalT0(
        numero: num,
        victoire: distribution.victoireDe(num),
        //   ★★ G.68 — ANOMALIE 5. La capture conserve la grandeur PUBLIÉE :
        //   la valeur CALIBRÉE quand elle existe (domaine démontré : le 1er
        //   cheval IA), sinon la Harville exacte — qui est la grandeur
        //   publiée aux autres rangs. Aucune normalisation, aucun écrêtage.
        placement: distribution.placementDe(num) ??
            distribution.placementHarvilleDe(num),
        placementCalibre: distribution.placementDe(num) != null
            ? true
            : (distribution.placementHarvilleDe(num) != null ? false : null),
        scorePoints: scores[num],
      ),
  ];

  // ── La réussite COMPLÈTE du pari, pour le TYPE et la SÉLECTION réels ────
  final ReussitePari reussite = reussiteCompleteDuPari(
    typePari: typePari,
    probabilites: ctx.probabilites,
    numeros: numerosSelection,
  );

  //   La profondeur de sélection n'est consignée que si elle est définie : on
  //   ne remplit pas un champ avec une valeur de complaisance.
  final int? profondeur = profondeurSelectionPourType(typePari);
  final List<String> selection = numerosSelection.isEmpty
      ? const <String>[]
      : (profondeur == null || numerosSelection.length <= profondeur
          ? List<String>.from(numerosSelection)
          : numerosSelection.sublist(0, profondeur));

  return CaptureProbabilitesT0(
    versionCapture: kVersionCaptureProbabilites,
    typePari: typePari,
    selection: selection,
    definitionEvenement: reussite.definitionEvenement,
    evenementCalibre: reussite.evenementCalibre,
    origineCalibration: t.origine,
    dateMesureCalibration: t.dateMesure,
    declencheurArme: t.declencheurArme,
    probabilitesParCheval: chevaux,
    placesPayees: distribution.placesPayees,
    probabiliteReussiteComplete: reussite.probabilite,
    libelleGrandeurPartielle: reussite.libelleGrandeurPartielle,
    probabilitePartielle: reussite.probabilitePartielle,
    motifIndisponibilite: reussite.motifIndisponibilite?.name,
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  REUSSITE D'UNE SÉLECTION AUTRE QUE CELLE CONSERVÉE — SANS RECALAGE NOUVEAU
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── LE DÉFAUT QUE CETTE FONCTION FERME ────────────────────────────────────
//
//  `donneesDepuisCaptureT0` affichait les CHEVAUX du ticket réellement joué
//  dans le panneau de détail, mais publiait la probabilité de réussite de la
//  SÉLECTION CONSERVÉE (`capture.selection`). Sur un ticket Tiercé joué 5-3-9
//  alors que le conseil IA était 1-2-3, la ligne « Réussite du pari » montrait
//  donc la probabilité de 1-2-3 sous les numéros 5-3-9 : deux affirmations
//  incompatibles dans le même bloc.
//
//  ── CE QUE CETTE FONCTION EST, ET N'EST PAS ──────────────────────────────
//
//  Elle rejoue la réussite de la sélection DEMANDÉE avec les grandeurs
//  CONSERVÉES à T0 :
//
//    · la DISTRIBUTION DE VICTOIRE est exactement celle de la capture
//      (`ProbabiliteChevalT0.victoire`), c'est-à-dire `p = softmax(β·S)` telle
//      que publiée au moment de la décision — ces valeurs sont publiées sans
//      recalage, cf. `probabilitesParCheval` ;
//    · la TABLE DE CALIBRATION est celle DONT LA PROVENANCE est consignée
//      (`origineCalibration`, `dateMesureCalibration`, `declencheurArme`).
//
//  Elle n'invente donc ni échelle, ni β, ni calibration : elle emploie
//  `reussiteCompleteDuPari`, le module validé, exactement comme le fait
//  `capturerProbabilitesT0`.
//
//  ⚠️ SI LA PROVENANCE N'EST PAS RECONSTITUABLE, ON NE DEVINE PAS.
//     Seule l'origine `initiale_fable` est reconstituable sans ambiguïté : les
//     paramètres livrés sont des CONSTANTES du dépôt (`kParametresInitiaux`),
//     identiques pour toutes les installations. Une origine `reestimee`
//     dépend, elle, de l'état de calibration propre à l'appareil au moment de
//     la capture : la reconstituer avec la table d'aujourd'hui décrirait une
//     décision qui n'a pas eu lieu (§10). Dans ce cas la fonction rend `null`,
//     et l'appelant affiche une indisponibilité motivée.
//
//  ⚠️ L'ORDRE EST DÉTERMINANT POUR `Tiercé Ordre` : `reussiteCompleteDuPari`
//     emploie `avecOrdre` pour ce seul type, et `probabilitesPourPari` calcule
//     la probabilité de la permutation EXACTE. La sélection est donc transmise
//     dans l'ordre reçu, jamais triée.
//
//  ⚠️ CE FICHIER N'IMPORTE TOUJOURS PAS `recalibration_dynamique.dart` (R-13.1) :
//     `kParametresInitiaux` est ré-exporté par `seuils_decisionnels_d4.dart`,
//     qui est le module de la TABLE. Les deux gardes structurelles
//     (`test/e10_affichage_probabilites_modules_test.dart` G.1,
//     `test/e10_capture_probabilites_t0_test.dart` G.3) restent vraies.
ReussitePari? reussiteConserveePourSelection({
  required CaptureProbabilitesT0 capture,
  required String typePari,
  required List<String> numeros,
}) {
  if (numeros.isEmpty) return null;

  // ── ① La distribution de victoire CONSERVÉE ────────────────────────────
  final Map<String, double> distribution = <String, double>{};
  for (final ProbabiliteChevalT0 c in capture.probabilitesParCheval) {
    final double? v = c.victoire;
    if (v != null && v.isFinite && v > 0.0) {
      distribution[c.numero] = v;
    }
  }
  if (distribution.isEmpty) return null;

  // ── ② La table de calibration, SI sa provenance est reconstituable ─────
  final TableCalibrationDecisionnelle? table = _tableConservee(capture);
  if (table == null) return null;

  // ── ③ La réussite de la SÉLECTION DEMANDÉE, par le module validé ───────
  return reussiteCompleteDuPari(
    typePari: typePari,
    probabilites: ProbabilitesDecisionnelles(
      probabiliteSimpleGagnant: null,
      probabiliteSimplePlace: null,
      probabiliteCoupleGagnant: null,
      probabiliteCouplePlace: null,
      probabiliteTierce: null,
      table: table,
      numeroGagnant: null,
      numeroPlace: null,
      coupleGagnant: const <String>[],
      couplePlace: const <String>[],
      tierce: const <String>[],
      distributionVictoire: distribution,
      // ★★ G.67 — ANOMALIE 4. La capture CONSERVE le nombre de places payées
      //   (`'pl'`, relu `?? 0`). On le restitue tel quel, et RIEN d'autre :
      //   aucun recalcul rétroactif, aucune relecture de l'effectif d'aujourd'hui
      //   pour un pronostic d'hier. Quand la capture ne porte pas la donnée
      //   (`0`), l'effectif réglementaire reste indéterminé : `reussiteCompleteDuPari`
      //   refusera alors de publier un chiffre de placement, ce qui est le
      //   comportement voulu — jamais de repli silencieux sur les chevaux
      //   analysés.
      placesPayeesRetenues: capture.placesPayees > 0 ? capture.placesPayees : null,
    ),
    numeros: numeros,
  );
}

/// Reconstruit la table de calibration CONSERVÉE, ou rend `null`.
///
/// ⚠️ `null` est une RÉPONSE, pas un échec : il dit « la provenance conservée
///    ne permet pas de reconstituer la table ». L'appelant en tire une
///    indisponibilité motivée, jamais une valeur approchée.
///
/// ── COMMENT LA TABLE EST RECONSTITUÉE, SANS DEVINER ────────────────────────
///
///  `TableCalibrationDecisionnelle.livree()` est la table du DÉMARRAGE : ses
///  paramètres sont les constantes livrées du dépôt (`kParametresInitiaux`,
///  β = 0,0871, γ = 1,018, les sept recalages Platt du §8.2) et son origine est
///  `kOrigineCalibrationInitiale`. Ces deux valeurs sont donc identiques sur
///  TOUTES les installations et à TOUTES les dates : les relire n'est pas les
///  réinventer.
///
///  ⚠️ On ne cite NI `kParametresInitiaux` NI `kOrigineCalibrationInitiale` en
///     clair : ces constantes appartiennent au module de recalibration, et ce
///     fichier ne doit pas l'importer (R-13.1, garde G.3). On lit la table
///     livrée, et l'on compare l'origine conservée à LA SIENNE. Une origine
///     `reestimee` ne lui est donc pas égale, et la fonction rend `null`.
TableCalibrationDecisionnelle? _tableConservee(CaptureProbabilitesT0 capture) {
  final TableCalibrationDecisionnelle livree =
      TableCalibrationDecisionnelle.livree();
  if (capture.origineCalibration != livree.origine) return null;
  return TableCalibrationDecisionnelle(
    parametres: livree.parametres,
    origine: livree.origine,
    dateMesure: capture.dateMesureCalibration,
    declencheurArme: capture.declencheurArme ?? false,
  );
}
