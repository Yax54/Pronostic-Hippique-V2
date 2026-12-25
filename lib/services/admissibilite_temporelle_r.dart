// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — LOT 2 / É5 — ARB-51
//  ADMISSIBILITÉ TEMPORELLE DU CRITÈRE R POUR LE MOTEUR DE CONTRÔLE
//
//  ── PÉRIMÈTRE, ET CE QU'IL EXCLUT ────────────────────────────────────────
//
//  Ce fichier est ADDITIF. Il ne modifie :
//    • ni `CoteTrackerService.scoreCritereR` (historique, l.362) ;
//    • ni `CoteTrackerService.estDansFenetre` (historique, l.353) ;
//    • ni la formule du critère R (`MouvementCote.scoreIA`, l.70) ;
//    • ni sa fenêtre de 30 minutes ;
//    • ni son poids brut historique de 0,06 (`ia_memory_models.dart:611`) ;
//    • ni aucune autre partie du fonctionnement de `CoteTrackerService`.
//
//  Il ne fait que DÉCIDER si une information de mouvement est temporellement
//  admissible pour le MOTEUR DE CONTRÔLE (É5), et laquelle retenir.
//
//  ── LES DEUX MODES (ARB-51 §2) ───────────────────────────────────────────
//
//    REJEU T₀        : la valeur FIGÉE de l'instantané, exclusivement. Ce
//                      fichier n'est pas consulté du tout — aucune donnée
//                      postérieure à T₀ n'est lue.
//    ACTUALISATION   : les mouvements AUTHENTIQUEMENT disponibles à
//                      l'instant de référence du calcul, dans les limites
//                      du contrat historique du critère R. Aucune
//                      information acquise après cet instant n'intervient.
//
//  ── LES DEUX BORNES, ET LEUR ORIGINE ────────────────────────────────────
//
//    (1) VERROU T−10  — `kFenetreVerrouillageT10` (`lecture_externe_t0.dart:51`)
//        C'est la limite DÉFINITIVE du pronostic IA + PMU : un mouvement dont
//        la donnée a été acquise après `heureDepart − 10 min` n'appartient pas
//        au pronostic verrouillé. Égalité à T−10 : ADMISE (contrat PMU-7).
//
//    (2) FENÊTRE D'ACTIVATION DE R — 30 minutes avant le départ
//        C'est le contrat HISTORIQUE du critère R
//        (`cote_tracker_service.dart:353-356` : `diff >= 0 && diff <= 30`).
//        Elle est évaluée À L'INSTANT DE RÉFÉRENCE du calcul, et non à
//        l'horloge murale du moment où le code s'exécute — c'est tout l'objet
//        de la contre-épreuve G (calcul tardif).
//
//  ⚠️ POURQUOI LA RÈGLE DE 30 MINUTES EST RECOPIÉE ICI ET NON APPELÉE.
//     `estDansFenetre(ZtCourse)` lit `DateTime.now()` en interne : elle ne
//     peut pas être évaluée à un instant de référence choisi. L'appeler
//     reviendrait à accepter l'horloge d'exécution comme instant de calcul,
//     c'est-à-dire à réintroduire exactement la fuite temporelle que l'ARB-51
//     interdit. La règle est donc RÉÉCRITE À L'IDENTIQUE pour un instant
//     paramétré, et son identité avec l'historique est DÉMONTRÉE par la
//     contre-épreuve H (`l2_e5_arb51_test.dart`, H2), qui compare les deux
//     sur le même instant réel. Si l'historique change, H2 échoue.
//
//  ⚠️ POINT DÉLICAT MESURÉ — LE MOUVEMENT EST UN COMPOSITE.
//     `_calculerMouvements` (`cote_tracker_service.dart:571-604`) construit
//     `coteDebut = snaps.first`, `coteCourante = snaps.last`, et
//     `variationPct` à partir des deux. `scoreIA` est un getter DÉRIVÉ de
//     `variationPct`. Un mouvement est donc un agrégat sur une plage
//     temporelle `[premierSnap, dernierSnap]`.
//     ⇒ Le discriminant d'admissibilité est `dernierSnap` : c'est
//       l'horodatage de la donnée qui a produit `coteCourante`, donc de
//       TOUT ce qui en dérive (`variationPct`, `scoreIA`). Un mouvement dont
//       `dernierSnap` est postérieur à la limite est exclu EN BLOC, jamais
//       « partiellement retenu » : on ne recompose pas un mouvement à partir
//       d'un agrégat dont on ignore les snapshots intermédiaires.
//     ⇒ Corollaire : `premierSnap` peut être antérieur à la limite sans que
//       le mouvement soit admissible. C'est voulu, et c'est plus strict.
// ═══════════════════════════════════════════════════════════════════════════

import '../models/zt_models.dart';
import 'cote_tracker_service.dart';
import 'lecture_externe_t0.dart';

/// Fenêtre d'activation HISTORIQUE du critère R, en minutes avant le départ.
///
/// ⚠️ C'est une RECOPIE de la règle mesurée dans
///    `cote_tracker_service.dart:353-356`. Elle n'est jamais utilisée pour
///    modifier le comportement historique : elle sert uniquement à évaluer
///    cette même règle à un INSTANT PARAMÉTRÉ. La contre-épreuve H2 démontre
///    l'identité des deux évaluations à l'instant réel.
const int kFenetreActiveCritereRMinutes = 30;

/// Année sentinelle rendue par `ZtCourse.heureDateTime` quand la date est
/// absente (`zt_models.dart:1352-1354`) : `DateTime(2000, 1, 1, h, m)`.
///
/// ⚠️ Ce n'est PAS une date. La traiter comme telle rendrait l'heure de
///    départ « déterminée » et l'admissibilité artificiellement calculable.
const int kAnneeSentinelleHeureDepart = 2000;

/// Verdict d'admissibilité temporelle d'une information de mouvement.
///
/// ★ TROIS ÉTATS, ET RIEN D'AUTRE. Un défaut à `admissible` serait un
///   mensonge silencieux : c'est précisément ce que l'ARB-51 §3 interdit
///   (« ne jamais présenter la donnée comme admissible »).
enum AdmissibiliteMouvementR {
  /// La preuve temporelle existe et respecte les deux bornes.
  admissible,

  /// L'admissibilité ne peut pas être établie : aucune conclusion.
  indetermine,

  /// La preuve existe mais viole une borne : elle est exclue du calcul.
  exclu,
}

/// Résultat de la sélection d'un mouvement admissible pour UN partant.
///
/// ⚠️ `score` n'est jamais recalculé : il est LU sur `MouvementCote.scoreIA`
///    quand l'admissibilité est `admissible`. Aucune formule n'est reproduite,
///    aucune valeur n'est inventée quand elle ne l'est pas.
class MouvementAdmissibleR {
  /// Numéro du partant.
  final String numero;

  /// Verdict.
  final AdmissibiliteMouvementR admissibilite;

  /// Score du critère R, ou `null` si non admissible.
  final double? score;

  /// Horodatage de la donnée qui porte [score], ou `null`.
  final DateTime? dernierSnap;

  /// Variation en % du mouvement retenu, ou `null`.
  final double? variationPct;

  /// Motif lisible. Jamais vide.
  final String motif;

  /// ★ ARBITRAGE A14 — BORNE EFFECTIVE appliquée à la sélection : la plus
  /// restrictive des deux (`instantReference` et `limiteVerrouillageT10`).
  ///
  /// `null` quand aucune borne n'a pu être calculée (départ indéterminé,
  /// fenêtre de R fermée, preuve absente ou non recevable) : on n'invente alors
  /// aucune borne.
  final DateTime? borneEffective;

  /// ★ ARBITRAGE A14 — vrai quand l'exclusion est due à l'INSTANT DE RÉFÉRENCE
  /// (et non au verrou T−10) : la preuve existait avant T−10 mais n'était pas
  /// encore disponible à l'instant de l'analyse.
  final bool horsInstantReference;

  const MouvementAdmissibleR({
    required this.numero,
    required this.admissibilite,
    required this.score,
    required this.dernierSnap,
    required this.variationPct,
    required this.motif,
    this.borneEffective,
    this.horsInstantReference = false,
  });

  bool get estAdmissible => admissibilite == AdmissibiliteMouvementR.admissible;
  bool get estIndetermine => admissibilite == AdmissibiliteMouvementR.indetermine;
  bool get estExclu => admissibilite == AdmissibiliteMouvementR.exclu;

  /// Valeur à utiliser dans le calcul du contrôle.
  ///
  /// ⚠️ `null` signifie « PAS DE VALEUR ADMISSIBLE ». L'appelant ne doit pas
  ///    le convertir en 50.0 de sa propre initiative : la neutralisation est
  ///    une décision de politique qui doit être prise et déclarée en un seul
  ///    endroit (cf. `mouvCoteAdmissibleOuNeutre`).
  double? get scoreOuNull => estAdmissible ? score : null;

  @override
  String toString() => 'MouvementAdmissibleR(n°$numero, '
      '${admissibilite.name}, motif="$motif"'
      '${score == null ? '' : ', score=$score'}'
      '${dernierSnap == null ? '' : ', dernierSnap=${dernierSnap!.toIso8601String()}'})';
}

/// Limite du pronostic verrouillé : `heureDepart − 10 min`.
///
/// Rend `null` si l'heure de départ n'est pas déterminable — on ne fabrique
/// alors aucune limite, et donc aucune admissibilité.
DateTime? limiteVerrouillageT10(ZtCourse course) {
  final depart = course.heureDateTime;
  // `heureDateTime` rend la sentinelle 2000 quand `dateStr` est absent ou
  // illisible : ce n'est pas une heure de départ.
  if (depart.year == kAnneeSentinelleHeureDepart) return null;
  return depart.subtract(kFenetreVerrouillageT10);
}

/// La fenêtre d'activation du critère R est-elle ouverte À L'INSTANT
/// [instantReference] ?
///
/// Recopie de la règle historique : `diff >= 0 && diff <= 30`, avec
/// `diff = depart.difference(instant).inMinutes`. Rend `false` — donc « pas
/// ouvert » — si le départ n'est pas déterminable : on n'ouvre jamais une
/// fenêtre sur une heure inventée.
bool fenetreRActiveA(ZtCourse course, DateTime instantReference) {
  final depart = course.heureDateTime;
  if (depart.year == kAnneeSentinelleHeureDepart) return false;
  final diff = depart.difference(instantReference).inMinutes;
  return diff >= 0 && diff <= kFenetreActiveCritereRMinutes;
}

/// Sélectionne, pour [numero], le mouvement DERNIER ACQUIS AVANT OU À la
/// limite T−10, parmi les preuves réellement disponibles pour [courseKey].
///
/// ── CE QUE CETTE FONCTION NE FAIT PAS ────────────────────────────────────
///   • elle ne lit aucune horloge : [instantReference] est FOURNI ;
///   • elle ne recalcule aucun score : `MouvementCote.scoreIA` est lu ;
///   • elle ne compose aucun mouvement : elle en CHOISIT un ;
///   • elle n'écrit rien ;
///   • elle n'interroge pas le réseau.
///
/// ── POURQUOI UNE SÉLECTION ET PAS UN FILTRE DU DERNIER CONNU ─────────────
///   L'ARB-51 §3 l'exige : « Si un mouvement admissible a été suivi d'un
///   mouvement hors délai, la nouvelle information ne doit pas écraser la
///   preuve admissible nécessaire au pronostic verrouillé. » La sélection
///   parcourt donc TOUTES les entrées retenues pour ce numéro et retient la
///   plus RÉCENTE dont `dernierSnap` respecte la limite.
MouvementAdmissibleR selectionnerMouvementAdmissibleR({
  required String courseKey,
  required String numero,
  required ZtCourse course,
  required DateTime instantReference,
}) {
  // ── 1. Le départ est-il déterminable ? Sans lui, aucune borne, donc
  //    AUCUNE admissibilité. On ne présente pas la donnée comme admissible.
  final limite = limiteVerrouillageT10(course);
  if (limite == null) {
    return MouvementAdmissibleR(
      numero: numero,
      admissibilite: AdmissibiliteMouvementR.indetermine,
      score: null,
      dernierSnap: null,
      variationPct: null,
      motif: 'heure de départ indéterminée : aucune borne T−10 calculable, '
          'donc aucune admissibilité établie',
    );
  }

  // ── 2. La fenêtre historique de R est-elle ouverte à l'instant de
  //    référence ? Hors fenêtre, le critère est neutre par contrat
  //    historique : aucune preuve de mouvement n'est alors « admissible
  //    pour le calcul », et ce n'est pas une exclusion pour cause de retard.
  if (!fenetreRActiveA(course, instantReference)) {
    return MouvementAdmissibleR(
      numero: numero,
      admissibilite: AdmissibiliteMouvementR.indetermine,
      score: null,
      dernierSnap: null,
      variationPct: null,
      motif: 'fenêtre d\'activation du critère R fermée à l\'instant de '
          'référence (départ − instant hors [0, $kFenetreActiveCritereRMinutes'
          '] min) : critère neutre par contrat historique',
    );
  }

  // ── 3. Preuves réellement retenues pour ce numéro. Source UNIQUE : le
  //    cache existant, jamais une collecte nouvelle.
  final tous = CoteTrackerService.instance.mouvementsPourCourse(courseKey);
  final duNumero = <MouvementCote>[
    for (final m in tous)
      if (m.numero == numero) m,
  ];

  if (duNumero.isEmpty) {
    return MouvementAdmissibleR(
      numero: numero,
      admissibilite: AdmissibiliteMouvementR.indetermine,
      score: null,
      dernierSnap: null,
      variationPct: null,
      motif: 'aucune preuve de mouvement retenue pour ce numéro',
    );
  }

  // ── 4. Recevabilité intrinsèque de chaque preuve. Un mouvement dont les
  //    horodatages sont incohérents (ou antérieurs à l'époque Unix) ne porte
  //    pas de preuve temporelle exploitable : il est écarté, et si aucune
  //    preuve ne subsiste, le verdict est `indetermine`.
  final recevables = <MouvementCote>[
    for (final m in duNumero)
      if (m.dernierSnap.millisecondsSinceEpoch > 0 &&
          !m.dernierSnap.isBefore(m.premierSnap))
        m,
  ];
  final nbIncoherents = duNumero.length - recevables.length;

  if (recevables.isEmpty) {
    return MouvementAdmissibleR(
      numero: numero,
      admissibilite: AdmissibiliteMouvementR.indetermine,
      score: null,
      dernierSnap: null,
      variationPct: null,
      motif: 'preuve(s) de mouvement à horodatage incohérent ou absent '
          '($nbIncoherents sur ${duNumero.length}) : aucune preuve '
          'temporelle exploitable',
    );
  }

  // ── 4 bis. ★ ARBITRAGE A14 (25/12/2026) — LES DEUX BORNES, SIMULTANÉMENT.
  //
  //   DÉFAUT MESURÉ (sonde `zz_a14_residuel_probe_test.dart`, T−12 vs ref
  //   T−20) : seule la borne T−10 ABSOLUE était appliquée. Une preuve acquise
  //   à T−12 — donc avant le verrou, mais APRÈS l'instant de référence —
  //   était déclarée `admissible` avec son différentiel PLEIN
  //   (`poidsEffectif × 40`) dans une analyse référencée à T−20, alors que
  //   l'en-tête de ce fichier promet qu'« aucune information acquise après
  //   cet instant n'intervient ». Elle intervenait.
  //
  //   L'arbitrage rendu le 25/12/2026 est explicite :
  //     • une information acquise après l'instant de référence d'une analyse
  //       ne doit jamais influencer cette analyse ;
  //     • pour tout chemin soumis au verrou T−10, les DEUX bornes s'appliquent
  //       simultanément : `dernierSnap <= instantReference` ET
  //       `dernierSnap <= limiteVerrouillageT10` ;
  //     • la BORNE EFFECTIVE est donc la plus restrictive des deux.
  //
  //   ⚠️ L'instant de référence est bien l'instant de DISPONIBILITÉ des
  //      informations pour le chemin concerné : c'est le temps du marché auquel
  //      l'analyse prétend être produite (PersistanceActualisationT0 §2 :
  //      « le temps du marché auquel on prétend produire l'état B » ;
  //      `raccordement_cycle_t0.dart` ARB-52 : « instant de l'analyse »). Ce
  //      n'est ni une horloge technique, ni l'instant de persistance.
  //
  //   ⚠️ ÉGALITÉ ADMISE AUX DEUX BORNES : `!isAfter(borne)` — la preuve
  //      acquise EXACTEMENT à l'instant de référence est disponible à cet
  //      instant, et celle acquise exactement à T−10 est admise (PMU-7).
  //
  //   ⚠️ AUCUNE FORMULE N'EST TOUCHÉE : ni le barème `MouvementCote.scoreIA`,
  //      ni le poids de R, ni la fenêtre de 30 min, ni la formule composite.
  //      Seule la SÉLECTION d'une preuve est bornée par ce qu'elle prétend
  //      décrire.
  final DateTime borneEffective =
      instantReference.isBefore(limite) ? instantReference : limite;

  // ── 5. Le DERNIER mouvement acquis AVANT OU À la borne effective.
  //    Égalité admise. `recevables` est déjà trié du plus récent au plus ancien.
  recevables.sort((a, b) => b.dernierSnap.compareTo(a.dernierSnap));
  MouvementCote? retenu;
  for (final m in recevables) {
    if (!m.dernierSnap.isAfter(borneEffective)) {
      retenu = m;
      break;
    }
  }

  // ── 6. Aucun mouvement admissible : la ou les preuves disponibles sont
  //    POSTÉRIEURES à la borne effective. Elles sont EXCLUES, et le motif le
  //    dit — on ne les remplace pas silencieusement par la valeur neutre.
  if (retenu == null) {
    final plusRecent = recevables.first;
    final bool horsReference =
        instantReference.isBefore(limite) &&
        plusRecent.dernierSnap.isAfter(instantReference);
    return MouvementAdmissibleR(
      numero: numero,
      admissibilite: AdmissibiliteMouvementR.exclu,
      score: null,
      dernierSnap: plusRecent.dernierSnap,
      variationPct: plusRecent.variationPct,
      motif: horsReference
          ? 'preuve acquise après l\'instant de référence '
              '(${plusRecent.dernierSnap.toIso8601String()} > '
              '${instantReference.toIso8601String()}) : elle n\'était pas '
              'disponible pour une analyse référencée à cet instant, elle est '
              'donc exclue du calcul (borne effective = la plus restrictive '
              'des deux : instant de référence et limite T−10 '
              '${limite.toIso8601String()})'
          : 'preuve acquise après la limite T−10 '
              '(${plusRecent.dernierSnap.toIso8601String()} > '
              '${limite.toIso8601String()}) : exclue du calcul verrouillé',
      // La borne effectivement appliquée, exposée pour être vérifiable.
      borneEffective: borneEffective,
      horsInstantReference: horsReference,
    );
  }

  // ── 7. Étaiement : un mouvement d'un cycle peut avoir été écrasé par un
  //    mouvement postérieur. On le SIGNALE sans le corriger ici, parce que
  //    la correction relève de la rétention (cf. `LimiteRetentionMouvements`).
  final nbEcartes = recevables.length - 1;
  final suffixe = nbEcartes == 0
      ? ''
      : ' (${recevables.length} preuves, $nbEcartes plus récente(s) '
          'postérieure(s) au verrou : écartée(s), la preuve admissible est '
          'conservée)';

  return MouvementAdmissibleR(
    numero: numero,
    admissibilite: AdmissibiliteMouvementR.admissible,
    score: retenu.scoreIA,
    dernierSnap: retenu.dernierSnap,
    variationPct: retenu.variationPct,
    motif: 'preuve acquise à ${retenu.dernierSnap.toIso8601String()}, '
        'au plus tard à la borne effective '
        '(${borneEffective.toIso8601String()}'
        '${borneEffective == limite ? ' = limite T−10' : ' = instant de '
            'référence, plus restrictive que la limite T−10 '
            '${limite.toIso8601String()}'})$suffixe',
    borneEffective: borneEffective,
  );
}

/// Valeur à injecter dans le calcul du contrôle pour un partant.
///
/// ── POLITIQUE DE NEUTRALISATION, DÉCLARÉE EN UN SEUL ENDROIT ─────────────
///   • `admissible`   ⇒ le score RETENU ;
///   • `exclu`        ⇒ `50.0`, la valeur neutre du contrat historique
///                      (`cote_tracker_service.dart:361`,
///                      `zt_models.dart` `scoreMouvementCote = 50.0`) ;
///   • `indetermine`  ⇒ `50.0` également, MAIS `admissibilite` reste
///                      `indetermine` et le motif est conservé : le calcul
///                      utilise la même valeur neutre, la trace ne prétend
///                      pas que la donnée était admissible.
///
/// ⚠️ Cette valeur neutre n'est PAS une admissibilité. C'est exactement la
///    distinction que l'ARB-51 §3 impose de tenir.
double mouvCoteAdmissibleOuNeutre(MouvementAdmissibleR m) =>
    m.scoreOuNull ?? 50.0;

/// Mesure de la LIMITE DE RÉTENTION des preuves de mouvement.
///
/// ⚠️ CONSTAT, PAS UNE EXCUSE. `_calculerMouvements`
///    (`cote_tracker_service.dart:602`) écrit `_mouvements[courseKey] =
///    mouvements` : la liste est REMPLACÉE à chaque cycle de polling, pas
///    enrichie. Pour un numéro donné il n'existe donc, en fonctionnement
///    normal, qu'UNE seule preuve : le composite du dernier cycle.
///
///    CONSÉQUENCE MESURÉE : si le dernier cycle a lieu APRÈS T−10, la preuve
///    admissible de T−10 a été écrasée et n'est plus retrouvable. Le moteur
///    de contrôle ne peut alors RIEN affirmer : il rend `exclu` (ou
///    `indetermine`), jamais une valeur reconstruite. C'est le comportement
///    correct — mais il est IMPORTANT DE LE DIRE, parce qu'il rend
///    l'exploitation de R en actualisation CONDITIONNELLE à la date du
///    dernier cycle de polling avant le verrou.
///
///    CORRECTION ADDITIVE MINIMALE NÉCESSAIRE (NON APPLIQUÉE ICI, car elle
///    toucherait `CoteTrackerService`, explicitement protégé par l'ARB-51) :
///    conserver, par `(courseKey, numero)`, la DERNIÈRE preuve dont
///    `dernierSnap <= heureDepart − 10 min`, dans une structure séparée
///    écrite par le même cycle de polling. Aucune collecte nouvelle, aucun
///    horodatage inventé : la donnée existe déjà, elle est simplement
///    écrasée.
class LimiteRetentionMouvements {
  /// Vrai si le cache ne retient qu'un composite par course.
  final bool compositeUniqueParCourse;

  /// Nombre de preuves observées pour la course mesurée.
  final int nbPreuvesObservees;

  /// Nombre de numéros distincts couverts par ces preuves.
  final int nbNumerosDistincts;

  /// Explication lisible, jamais vide.
  final String constat;

  const LimiteRetentionMouvements({
    required this.compositeUniqueParCourse,
    required this.nbPreuvesObservees,
    required this.nbNumerosDistincts,
    required this.constat,
  });
}

/// Mesure la structure de rétention réellement observable pour [courseKey].
///
/// Lecture seule stricte : ne modifie ni `_mouvements`, ni `_historique`.
LimiteRetentionMouvements mesurerRetentionMouvements(String courseKey) {
  final preuves = CoteTrackerService.instance.mouvementsPourCourse(courseKey);
  final numeros = <String>{for (final m in preuves) m.numero};
  final compositeUnique = preuves.length <= numeros.length;
  return LimiteRetentionMouvements(
    compositeUniqueParCourse: compositeUnique,
    nbPreuvesObservees: preuves.length,
    nbNumerosDistincts: numeros.length,
    constat: compositeUnique
        ? 'UNE preuve composite par numéro : le cycle de polling REMPLACE la '
            'liste (cote_tracker_service.dart:602). Une preuve admissible '
            'peut avoir été écrasée par un cycle postérieur au verrou.'
        : 'PLUSIEURS preuves par numéro : la sélection retient la plus récente '
            'dont dernierSnap respecte la limite T−10.',
  );
}
