// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — LOT 2 / É2 : INSTANTANÉ T₀ (modèle pur)
// ═══════════════════════════════════════════════════════════════════════════
//
//  OBJET
//  ------
//  Porter la référence T₀ d'un pronostic IA : le PREMIER pronostic authentique
//  produit pour une course. Cet objet est une DONNÉE DE MESURE, jamais une
//  entrée d'apprentissage.
//
//  ⚠️ INTERDIT ABSOLU : reconstruire un score brut depuis un score normalisé.
//     Les bruts sont CAPTURÉS à la source (retour de
//     `_calculerScoreBrutEtCriteres`), jamais inversés. `score-normalise` ne
//     porte aucun paramètre permettant l'inversion, et ce fichier n'expose
//     aucune fonction de ce type.
//
//  ⚠️ Ce modèle est PUR : aucune dépendance à `IaMemoryService`, aucun accès
//     à `ia_poids_v3`, aucune écriture. Il ne peut donc pas contaminer
//     l'apprentissage, par construction.
//
//  CORRESPONDANCE AVEC LE SCHÉMA c56_* (É4, déjà réalisée)
//  ------------------------------------------------------
//  `InstantaneT0`   → `c56_pronostic_initial` (+ `contenu` JSON)
//  `ParametresFigesT0` → `c56_parametre_fige`
//  `ScoreBrutT0`    → `c56_score_brut`
//  `ScoreNormaliseT0` → `c56_score_normalise`
//
//  ⚠️ IMMUABILITÉ : tous les champs sont `final`. Aucun `copyWith` n'est
//     fourni : une correction produit un NOUVEL instantané, ce qui préserve
//     la règle « le premier instantané gagne ».
//
//  ⚠️ Pas de `clamp` dans la sérialisation (exigence C-PT:760). Les valeurs
//     sont restituées telles qu'elles ont été mesurées.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

// ★ ARB-A11 — Diagnostic de probabilités (lecture seule, hors empreinte).
import 'diagnostic_probabilites_ia.dart';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../models/zt_models.dart';
// ⚠️ `ia_memory_models.dart` est un FRÈRE dans `lib/services/`. Via
//    `packageUri: lib/`, un URI `package:` ne porte AUCUN segment : les `..`
//    sont absorbés à la racine du paquet. Donc `../` (une seule remontée) sort
//    de `lib/` et ne résout rien (`dart analyze` : uri_does_not_exist), tandis
//    que `../../` désigne `lib/` — même règle que pour `../../models/`.
//    Convention mesurée dans le projet : `'ia_memory_models.dart'`.
import 'ia_memory_models.dart' show ScoresCriteres;

/// Version du format de l'instantané. Toute évolution incompatible l'incrémente.
const String kVersionFormatInstantaneT0 = 't0-v1';

/// Version du moteur qui a produit le pronostic.
/// Constante explicite : elle permet de refuser un instantané produit par un
/// moteur dont la formule a changé sans que la référence soit requalifiée.
const String kVersionMoteurIaPronostic = 'ia-pronostic-v9.93';

// ═══════════════════════════════════════════════════════════════════════════
//  1. PARAMÈTRES FIGÉS À T₀
// ═══════════════════════════════════════════════════════════════════════════

/// Paramètres réellement utilisés pour produire le pronostic initial.
///
/// ⚠️ Ce sont les VALEURS EFFECTIVES, pas les valeurs courantes. É5 s'appuie
///    exclusivement sur elles pour produire le contrôle : relire `ia_poids_v3`
///    produirait une fuite du présent dans le passé.
class ParametresFigesT0 {
  /// Poids effectifs de la discipline, tels que consommés par le calcul.
  /// 19 clés attendues (voir `IaPoidsAdaptatifs.poidsEffectifsPourDiscipline`).
  final Map<String, double> poidsEffectifs;

  /// Photographie complète des poids adaptatifs au moment de T₀.
  /// Sert à reproduire un état adaptatif, sans jamais y réécrire.
  final Map<String, dynamic> poidsComplets;

  /// Indice de calibration au moment de T₀.
  final double calibration;

  /// Extrema et amplitude observés sur les scores BRUTS, AVANT normalisation.
  /// `null` lorsque la normalisation n'a pas eu lieu (sortie anticipée).
  final double? minS;
  final double? maxS;
  final double? rangeS;

  /// Ratio de normalisation effectivement appliqué (0.40 / 0.60 / 0.75).
  /// `null` lorsque la normalisation n'a pas eu lieu.
  final double? ratioNorme;

  /// `1` si la normalisation a été appliquée, `0` sinon.
  final int normalisationEffectuee;

  /// Motif de la sortie anticipée, lorsque `normalisationEffectuee == 0`.
  /// Exemples mesurés dans `_normaliserScores` : moins de 3 partants, ou
  /// `range <= 1.0`. Jamais `null` quand la normalisation est absente.
  final String? motifSortie;

  const ParametresFigesT0({
    required this.poidsEffectifs,
    required this.poidsComplets,
    required this.calibration,
    required this.minS,
    required this.maxS,
    required this.rangeS,
    required this.ratioNorme,
    required this.normalisationEffectuee,
    required this.motifSortie,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'poids_effectifs': poidsEffectifs,
        'poids_complets': poidsComplets,
        'calibration': calibration,
        'min_s': minS,
        'max_s': maxS,
        'range_s': rangeS,
        'ratio_norme': ratioNorme,
        'normalisation_effectuee': normalisationEffectuee,
        'motif_sortie': motifSortie,
      };

  /// Désérialisation SYMÉTRIQUE de [toJson] : aucune valeur n'est `clamp`ée,
  /// aucun défaut n'est inventé. Une valeur absente reste absente.
  factory ParametresFigesT0.fromJson(Map<String, dynamic> j) =>
      ParametresFigesT0(
        poidsEffectifs: <String, double>{
          for (final e in (j['poids_effectifs'] as Map).entries)
            e.key as String: (e.value as num).toDouble(),
        },
        poidsComplets:
            Map<String, dynamic>.from(j['poids_complets'] as Map),
        calibration: (j['calibration'] as num).toDouble(),
        minS: (j['min_s'] as num?)?.toDouble(),
        maxS: (j['max_s'] as num?)?.toDouble(),
        rangeS: (j['range_s'] as num?)?.toDouble(),
        ratioNorme: (j['ratio_norme'] as num?)?.toDouble(),
        normalisationEffectuee: (j['normalisation_effectuee'] as num).toInt(),
        motifSortie: j['motif_sortie'] as String?,
      );
}

// ═══════════════════════════════════════════════════════════════════════════
//  2. SCORES — BRUTS ET NORMALISÉS
// ═══════════════════════════════════════════════════════════════════════════

/// Score BRUT d'un partant : la sortie directe de
/// `_calculerScoreBrutEtCriteres`, AVANT toute normalisation.
///
/// ⚠️ C'est cette valeur, et elle seule, qui rend T₀ reproductible. Un score
///    normalisé ne permet pas de retrouver le brut sans les extrema, et les
///    extrema ne permettent pas de retrouver un brut individuel avec certitude
///    quand la normalisation a mélangé brut et normalisé.
class ScoreBrutT0 {
  final String numero;
  final double scoreBrut;

  /// Les 19 critères réellement calculés pour ce partant, tels que retournés
  /// par le moteur. Aucune valeur n'est recalculée ici.
  final ScoresCriteres criteres;

  const ScoreBrutT0({
    required this.numero,
    required this.scoreBrut,
    required this.criteres,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'numero': numero,
        'score_brut': scoreBrut,
        'criteres': criteres.toJson(),
      };

  factory ScoreBrutT0.fromJson(Map<String, dynamic> j) => ScoreBrutT0(
        numero: j['numero'] as String,
        scoreBrut: (j['score_brut'] as num).toDouble(),
        criteres: ScoresCriteres.fromJson(
            Map<String, dynamic>.from(j['criteres'] as Map)),
      );
}

/// Score NORMALISÉ et rang initial d'un partant.
/// ★ FS-04 (12/12/2026) — L'ELO AUTHENTIQUEMENT UTILISÉ À T₀, PAR PARTANT.
///
/// CONSTAT MESURÉ (`e10_formule_s_equivalence_test.dart`, FS-04) : le calcul de
/// contrôle relisait l'ELO COURANT (`EloService.enrichirAvecElo`). Une arrivée
/// enregistrée entre T₀ et t modifiait donc `C(t)` sans qu'aucune donnée PMU
/// n'ait changé (écart mesuré : 0,7134) : le différentiel `C(t) − B`
/// attribuait à l'actualisation un effet de l'apprentissage ELO.
///
/// CE QUI EST CONSERVÉ : les trois valeurs portées par le partant AU MOMENT où
/// `B` a été calculé — celles que `_calculerScoreBrutEtCriteres` a lues. Rien
/// n'est recalculé, rien n'est déduit d'un score.
///
/// ⚠️ HORS EMPREINTE, VOLONTAIREMENT : `calculerEmpreinte` n'est pas modifiée,
///    les empreintes historiques restent valides. L'intégrité est néanmoins
///    vérifiable : le critère ELO que ces valeurs produisent doit être celui
///    figé dans `bruts[].criteres.elo`, qui est dans l'empreinte (voir
///    `controlerCourseT0`).
/// ⚠️ L'ELO GÉNÉRAL N'EST PAS GELÉ : `EloService` continue d'apprendre. Seul
///    le calcul de contrôle d'UNE course relit la valeur qu'il avait à T₀.
class EloFigeT0 {
  final String numero;
  final double rating;
  final int nbCourses;
  final double variationMois;

  const EloFigeT0({
    required this.numero,
    required this.rating,
    required this.nbCourses,
    required this.variationMois,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'numero': numero,
        'rating': rating,
        'nb_courses': nbCourses,
        'variation_mois': variationMois,
      };

  /// Rend `null` si l'entrée n'est pas lisible : une valeur ELO illisible
  /// n'est jamais remplacée par un nombre par défaut.
  static EloFigeT0? lire(Object? brut) {
    if (brut is! Map) return null;
    final Object? n = brut['numero'];
    final Object? r = brut['rating'];
    final Object? c = brut['nb_courses'];
    final Object? v = brut['variation_mois'];
    if (n is! String || n.isEmpty) return null;
    if (r is! num || c is! int || v is! num) return null;
    final double rating = r.toDouble();
    final double variation = v.toDouble();
    if (!rating.isFinite || !variation.isFinite) return null;
    return EloFigeT0(
        numero: n, rating: rating, nbCourses: c, variationMois: variation);
  }
}

/// ★ PC-21 (12/12/2026) — provenance des cotes conservées : le champ `cote`
/// du partant, tel que le programme l'a fourni au calcul.
const String kProvenanceCoteProgramme = 'programme (ZtPartant.cote)';

/// ★ PC-21 — LA COTE AUTHENTIQUEMENT CONSOMMÉE PAR LE CALCUL, PAR PARTANT.
///
/// DÉFAUT : la cote n'était conservée nulle part comme donnée. À T₀ elle ne
/// se retrouvait que par inversion de la note du critère cote, et seulement
/// sous 20,8 ; à T−10 elle n'était pas retrouvable. Aucune étude « l'IA
/// apporte-t-elle quelque chose au-delà du marché » n'était donc possible.
///
/// CE QUI EST CONSERVÉ : le TEXTE de la cote, exactement tel que le calcul
/// l'a lu (`p.cote`) — ni converti, ni arrondi, ni complété. Une cote absente
/// reste la chaîne vide : c'est ce que le calcul a consommé.
///
/// ⚠️ HORS EMPREINTE : `calculerEmpreinte` n'est pas modifiée, les empreintes
///    historiques restent valides. La concordance avec le calcul reste
///    vérifiable : la note que ce texte produit doit être celle figée dans
///    `bruts[].criteres.cote`, qui est dans l'empreinte
///    (`IaPronosticEngine.cotesT0Coherentes`).
/// ⚠️ INSTANT : celui où le calcul a consommé la cote (T₀). L'heure à
///    laquelle la source l'a publiée n'est pas portée par le partant ; elle
///    n'est donc PAS conservée, et elle n'est pas inventée.
/// ⚠️ Un instantané antérieur n'a pas de cote conservée : rien n'est
///    reconstitué, pas même par inversion de la note.
class CoteT0 {
  final String numero;

  /// Texte de la cote tel que consommé par le calcul.
  final String texte;

  const CoteT0({required this.numero, required this.texte});

  Map<String, dynamic> toJson() =>
      <String, dynamic>{'numero': numero, 'cote': texte};

  static CoteT0? lire(Object? brut) {
    if (brut is! Map) return null;
    final Object? n = brut['numero'];
    final Object? c = brut['cote'];
    if (n is! String || n.isEmpty || c is! String) return null;
    return CoteT0(numero: n, texte: c);
  }
}

/// ★ FS-04 (suite, 12/12/2026) — STATISTIQUES ENTRAÎNEUR UTILISÉES À T₀.
///
/// Les statistiques entraîneur d'un partant ne viennent pas du PMU : elles
/// sont lues dans le corpus interne de l'application
/// (`CorpusPerformancesService.statsEntraineurCsv`), qui s'enrichit course
/// après course. Comme l'ELO, c'est une connaissance INTERNE qui évolue entre
/// T₀ et t sans qu'aucun fait de la course n'ait changé. Elle est donc
/// conservée telle que le calcul de T₀ l'a lue, et relue par le contrôle.
///
/// Le NOM de l'entraîneur est conservé avec elle : si le PMU annonce un autre
/// entraîneur à l'instant t, c'est un FAIT de la course qui a changé, et la
/// valeur de T₀ n'est alors pas réinjectée.
///
/// Les statistiques jockey, hippodrome et terrain viennent, elles, des
/// données PMU du partant : ce sont des faits admissibles, non figés.
class EntraineurFigeT0 {
  final String numero;
  final String entraineur;

  /// Texte `statsEntraineurCsv` tel que le calcul de T₀ l'a lu.
  final String stats;

  const EntraineurFigeT0({
    required this.numero,
    required this.entraineur,
    required this.stats,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'numero': numero,
        'entraineur': entraineur,
        'stats': stats,
      };

  static EntraineurFigeT0? lire(Object? brut) {
    if (brut is! Map) return null;
    final Object? n = brut['numero'];
    final Object? e = brut['entraineur'];
    final Object? st = brut['stats'];
    if (n is! String || n.isEmpty || e is! String || st is! String) {
      return null;
    }
    return EntraineurFigeT0(numero: n, entraineur: e, stats: st);
  }
}

/// ★ Version du scellement des métadonnées ajoutées à l'instantané (ELO,
/// cotes, statistiques entraîneur de T₀).
///
/// POURQUOI UN SCELLEMENT SÉPARÉ : ces métadonnées sont HORS de l'empreinte
/// historique (`calculerEmpreinte` n'est pas modifiée, les empreintes déjà
/// conservées restent valides). Sans protection propre, une valeur altérée
/// mais plausible passerait pour authentique : la concordance avec la note
/// figée ne distingue pas deux cotes de même note (150 et 200), ni un nombre
/// de courses ELO modifié.
///
/// CE QUE LE SCELLEMENT GARANTIT : le contenu relu est, à l'octet près, celui
/// qui a été écrit à la capture, et il appartient à CET instantané (il est lié
/// à son empreinte). CE QU'IL NE GARANTIT PAS : c'est une empreinte sans clé
/// secrète, comme l'empreinte historique. Elle détecte une altération
/// accidentelle ou une retouche d'une valeur ; elle ne résiste pas à quelqu'un
/// qui recalculerait aussi le scellement.
const String kVersionScellementMetaT0 = 'meta-v1';

class ScoreNormaliseT0 {
  final String numero;
  final double scoreNormalise;
  final int rangInitial;

  const ScoreNormaliseT0({
    required this.numero,
    required this.scoreNormalise,
    required this.rangInitial,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'numero': numero,
        'score_normalise': scoreNormalise,
        'rang_initial': rangInitial,
      };

  factory ScoreNormaliseT0.fromJson(Map<String, dynamic> j) => ScoreNormaliseT0(
        numero: j['numero'] as String,
        scoreNormalise: (j['score_normalise'] as num).toDouble(),
        rangInitial: (j['rang_initial'] as num).toInt(),
      );
}

// ═══════════════════════════════════════════════════════════════════════════
//  3. CHAMP ANALYSÉ (Q5)
// ═══════════════════════════════════════════════════════════════════════════

/// État d'un partant au moment de T₀.
///
/// ⚠️ Conserve le champ EXACT : les numéros analysés, leur nombre, et l'état
///    des non-partants. Un cheval non partant n'est pas « absent » : il est
///    explicitement marqué comme tel. Confondre les deux ferait croire à un
///    changement de champ lors d'une comparaison ultérieure.
class ChampT0 {
  /// Numéros réellement analysés, dans l'ordre de `course.partants`.
  final List<String> numerosAnalyses;

  /// Nombre de partants au moment de T₀ (longueur de `numerosAnalyses`).
  final int nombrePartants;

  /// Numéros déclarés non partants au moment de T₀. Peut être vide.
  final List<String> numerosNonPartants;

  const ChampT0({
    required this.numerosAnalyses,
    required this.nombrePartants,
    required this.numerosNonPartants,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'numeros_analyses': numerosAnalyses,
        'nombre_partants': nombrePartants,
        'numeros_non_partants': numerosNonPartants,
      };

  factory ChampT0.fromJson(Map<String, dynamic> j) => ChampT0(
        numerosAnalyses: (j['numeros_analyses'] as List)
            .map((e) => e as String)
            .toList(growable: false),
        nombrePartants: (j['nombre_partants'] as num).toInt(),
        numerosNonPartants: (j['numeros_non_partants'] as List)
            .map((e) => e as String)
            .toList(growable: false),
      );
}

// ═══════════════════════════════════════════════════════════════════════════
//  4. L'INSTANTANÉ
// ═══════════════════════════════════════════════════════════════════════════

/// Référence T₀ complète d'une course. Immuable.
class InstantaneT0 {
  // ── Identité ────────────────────────────────────────────────────────────
  /// Identifiant stable de l'instantané (clé primaire de `c56_pronostic_initial`).
  final String id;

  /// Clé canonique de la course (`R{nR}C{nC}_{date}`).
  final String cleCourse;

  /// Clé d'identité : deux instantanés de MÊME identité ne peuvent coexister.
  /// Porte l'idempotence « le premier gagne » au niveau applicatif, le schéma
  /// ne portant pas d'unicité sur `cle_course`.
  final String cleIdentite;

  /// Empreinte de contenu de l'instantané, unique en base.
  final String empreinte;

  // ── Temps ───────────────────────────────────────────────────────────────
  /// Instant RÉEL de production du pronostic. Jamais reconstruit.
  final DateTime instantT0;

  /// Heure de départ connue, si elle l'était à T₀. `null` sinon.
  final DateTime? heureDepart;

  // ── Course ──────────────────────────────────────────────────────────────
  final String discipline;
  final String disciplineNormalisee;
  final ChampT0 champ;

  /// Arrivée éventuellement déjà connue à T₀ (cas d'un rejeu). `null` sinon.
  final String? arriveeGroupes;
  final bool? arriveeDefinitive;
  final String? statutCourse;

  // ── Versions ────────────────────────────────────────────────────────────
  final String versionMoteur;
  final int versionSchema;

  // ── Contenus ────────────────────────────────────────────────────────────
  final ParametresFigesT0 parametres;
  final List<ScoreBrutT0> bruts;
  final List<ScoreNormaliseT0> normalises;

  /// ★ FS-04 — ELO utilisé à T₀, par partant. `null` pour un instantané
  /// antérieur à cette conservation : la valeur n'est alors PAS reconstituée,
  /// et le calcul de contrôle le déclare (`ResultatControleT0.eloFige`).
  final List<EloFigeT0>? eloT0;

  /// ★ PC-21 — cotes consommées à T₀, par partant. `null` pour un instantané
  /// antérieur à cette conservation : rien n'est reconstitué.
  final List<CoteT0>? cotesT0;

  /// ★ FS-04 (suite) — statistiques entraîneur lues à T₀, par partant. `null`
  /// pour un instantané antérieur : rien n'est reconstitué.
  final List<EntraineurFigeT0>? entraineursT0;

  /// ★ Scellement (`kVersionScellementMetaT0`) des métadonnées ci-dessus.
  /// `null` si l'instantané n'en porte aucune, ou s'il n'a pas été scellé.
  final String? scellementMeta;

  const InstantaneT0({
    required this.id,
    required this.cleCourse,
    required this.cleIdentite,
    required this.empreinte,
    required this.instantT0,
    required this.heureDepart,
    required this.discipline,
    required this.disciplineNormalisee,
    required this.champ,
    required this.arriveeGroupes,
    required this.arriveeDefinitive,
    required this.statutCourse,
    required this.versionMoteur,
    required this.versionSchema,
    required this.parametres,
    required this.bruts,
    required this.normalises,
    this.eloT0,
    this.cotesT0,
    this.entraineursT0,
    this.scellementMeta,
  });

  // ── Sérialisation ───────────────────────────────────────────────────────

  /// Contenu complet, tel que stocké dans `c56_pronostic_initial.contenu`.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'format': kVersionFormatInstantaneT0,
        'id': id,
        'cle_course': cleCourse,
        'cle_identite': cleIdentite,
        'empreinte': empreinte,
        'instant_t0': instantT0.toUtc().toIso8601String(),
        'heure_depart': heureDepart?.toUtc().toIso8601String(),
        'discipline': discipline,
        'discipline_normalisee': disciplineNormalisee,
        'champ': champ.toJson(),
        'arrivee_groupes': arriveeGroupes,
        'arrivee_definitive': arriveeDefinitive,
        'statut_course': statutCourse,
        'version_moteur': versionMoteur,
        'version_schema': versionSchema,
        'parametres': parametres.toJson(),
        'bruts': bruts.map((e) => e.toJson()).toList(growable: false),
        'normalises': normalises.map((e) => e.toJson()).toList(growable: false),
        // ★ FS-04 / PC-21 : clés ABSENTES (et non `null`) quand rien n'a été
        //   conservé, pour qu'un instantané historique se resérialise à
        //   l'identique. Le contenu vient de `_metaJson`, qui sert aussi au
        //   scellement : ce qui est écrit est exactement ce qui est scellé.
        ..._metaJson(),
        if (scellementMeta != null)
          'scellement_meta': <String, dynamic>{
            'version': kVersionScellementMetaT0,
            'empreinte': scellementMeta,
          },
      };

  /// Les métadonnées ajoutées à l'instantané, telles qu'écrites et scellées.
  Map<String, dynamic> _metaJson() => <String, dynamic>{
        if (eloT0 != null)
          'elo_t0': eloT0!.map((e) => e.toJson()).toList(growable: false),
        if (cotesT0 != null)
          'cotes_t0': <String, dynamic>{
            'provenance': kProvenanceCoteProgramme,
            // ★ PC-21 — TROIS INSTANTS DISTINCTS, jamais confondus :
            //   · calcul : celui où le calcul a consommé la cote (T₀) ;
            //   · acquisition : celui où l'application a reçu la cote ;
            //   · publication : celui où la source l'a publiée.
            //   Les deux derniers ne sont PAS portés par le partant : ils
            //   valent `null` (« non disponible »), et ne sont pas inventés.
            'instant_calcul': instantT0.toUtc().toIso8601String(),
            'instant_acquisition': null,
            'instant_publication_source': null,
            'valeurs':
                cotesT0!.map((e) => e.toJson()).toList(growable: false),
          },
        if (entraineursT0 != null)
          'entraineurs_t0':
              entraineursT0!.map((e) => e.toJson()).toList(growable: false),
      };

  /// Vrai si l'instantané porte au moins une métadonnée ajoutée.
  bool get porteDesMetadonnees =>
      eloT0 != null || cotesT0 != null || entraineursT0 != null;

  String _scellementAttendu() => empreinteDe(<String, dynamic>{
        'version': kVersionScellementMetaT0,
        'empreinte_instantane': empreinte,
        'meta': _metaJson(),
      });

  /// ★ Les métadonnées sont-elles celles qui ont été écrites à la capture ?
  ///   · `null`  : l'instantané n'en porte aucune (instantané historique) —
  ///               il n'y a rien à vérifier, et rien n'est affirmé ;
  ///   · `false` : des métadonnées existent mais leur scellement est absent
  ///               ou ne correspond pas : elles ne sont PAS tenues pour
  ///               authentiques ;
  ///   · `true`  : le scellement correspond.
  bool? get metadonneesIntegres {
    if (!porteDesMetadonnees) return null;
    if (scellementMeta == null) return false;
    return _scellementAttendu() == scellementMeta;
  }

  /// Rend le même instantané, métadonnées SCELLÉES. À n'appeler qu'à la
  /// capture : sceller un contenu relu reviendrait à l'authentifier soi-même.
  InstantaneT0 scelle() => !porteDesMetadonnees
      ? this
      : InstantaneT0(
          id: id,
          cleCourse: cleCourse,
          cleIdentite: cleIdentite,
          empreinte: empreinte,
          instantT0: instantT0,
          heureDepart: heureDepart,
          discipline: discipline,
          disciplineNormalisee: disciplineNormalisee,
          champ: champ,
          arriveeGroupes: arriveeGroupes,
          arriveeDefinitive: arriveeDefinitive,
          statutCourse: statutCourse,
          versionMoteur: versionMoteur,
          versionSchema: versionSchema,
          parametres: parametres,
          bruts: bruts,
          normalises: normalises,
          eloT0: eloT0,
          cotesT0: cotesT0,
          entraineursT0: entraineursT0,
          scellementMeta: _scellementAttendu(),
        );

  /// Désérialisation symétrique. Aucune valeur n'est inventée ni corrigée.
  factory InstantaneT0.fromJson(Map<String, dynamic> j) {
    final format = j['format'] as String?;
    if (format != kVersionFormatInstantaneT0) {
      throw FormatException(
          'Format d\'instantané non reconnu : « $format » '
          '(attendu « $kVersionFormatInstantaneT0 »)');
    }
    return InstantaneT0(
      id: j['id'] as String,
      cleCourse: j['cle_course'] as String,
      cleIdentite: j['cle_identite'] as String,
      empreinte: j['empreinte'] as String,
      instantT0: DateTime.parse(j['instant_t0'] as String).toLocal(),
      heureDepart: j['heure_depart'] == null
          ? null
          : DateTime.parse(j['heure_depart'] as String).toLocal(),
      discipline: j['discipline'] as String,
      disciplineNormalisee: j['discipline_normalisee'] as String,
      champ: ChampT0.fromJson(Map<String, dynamic>.from(j['champ'] as Map)),
      arriveeGroupes: j['arrivee_groupes'] as String?,
      arriveeDefinitive: j['arrivee_definitive'] as bool?,
      statutCourse: j['statut_course'] as String?,
      versionMoteur: j['version_moteur'] as String,
      versionSchema: (j['version_schema'] as num).toInt(),
      parametres: ParametresFigesT0.fromJson(
          Map<String, dynamic>.from(j['parametres'] as Map)),
      bruts: (j['bruts'] as List)
          .map((e) => ScoreBrutT0.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(growable: false),
      normalises: (j['normalises'] as List)
          .map((e) =>
              ScoreNormaliseT0.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(growable: false),
      eloT0: _lireEloT0(j['elo_t0']),
      cotesT0: _lireCotesT0(j['cotes_t0']),
      entraineursT0: _lireEntraineursT0(j['entraineurs_t0']),
      scellementMeta: _lireScellement(j['scellement_meta']),
    );
  }

  /// Lecture TOUT OU RIEN, comme pour l'ELO et les cotes.
  static List<EntraineurFigeT0>? _lireEntraineursT0(Object? brut) {
    if (brut is! List) return null;
    final List<EntraineurFigeT0> lus = <EntraineurFigeT0>[];
    final Set<String> vus = <String>{};
    for (final Object? e in brut) {
      final EntraineurFigeT0? v = EntraineurFigeT0.lire(e);
      if (v == null || !vus.add(v.numero)) return null;
      lus.add(v);
    }
    return List<EntraineurFigeT0>.unmodifiable(lus);
  }

  /// Un scellement d'une version inconnue n'est pas interprété : `null`.
  static String? _lireScellement(Object? brut) {
    if (brut is! Map) return null;
    if (brut['version'] != kVersionScellementMetaT0) return null;
    final Object? e = brut['empreinte'];
    return e is String && e.isNotEmpty ? e : null;
  }

  /// ★ PC-21 — LECTEUR PUBLIC DE LA SOURCE CANONIQUE DES COTES.
  ///
  /// Rend les cotes conservées d'un instantané T₀, telles quelles, ou `null`
  /// si l'entrée est illisible. C'est LE chemin par lequel tout consommateur
  /// qui a besoin des cotes avant-course doit passer : aucune seconde
  /// collection n'est créée, aucune valeur n'est reconstituée.
  ///
  /// [brut] est la valeur de la clé `cotes_t0` d'un `contenu` d'instantané.
  static List<CoteT0>? lireCotesT0(Object? brut) => _lireCotesT0(brut);

  /// ★ PC-21 — lecture TOUT OU RIEN : une entrée illisible ou un numéro
  /// répété rend l'ensemble indisponible (`null`).
  static List<CoteT0>? _lireCotesT0(Object? brut) {
    if (brut is! Map) return null;
    final Object? valeurs = brut['valeurs'];
    if (valeurs is! List) return null;
    final List<CoteT0> lues = <CoteT0>[];
    final Set<String> vus = <String>{};
    for (final Object? e in valeurs) {
      final CoteT0? v = CoteT0.lire(e);
      if (v == null || !vus.add(v.numero)) return null;
      lues.add(v);
    }
    return List<CoteT0>.unmodifiable(lues);
  }

  /// ★ FS-04 — lecture TOUT OU RIEN : une seule entrée illisible ou un numéro
  /// répété rend l'ensemble indisponible (`null`). Un ELO figé partiel ferait
  /// calculer une partie du champ avec l'ELO de T₀ et l'autre avec le courant.
  static List<EloFigeT0>? _lireEloT0(Object? brut) {
    if (brut is! List) return null;
    final List<EloFigeT0> lus = <EloFigeT0>[];
    final Set<String> vus = <String>{};
    for (final Object? e in brut) {
      final EloFigeT0? v = EloFigeT0.lire(e);
      if (v == null || !vus.add(v.numero)) return null;
      lus.add(v);
    }
    return List<EloFigeT0>.unmodifiable(lus);
  }

  // ── Empreinte et intégrité ──────────────────────────────────────────────

  /// Calcule l'empreinte de contenu de cet instantané.
  ///
  /// La méthode est DÉTERMINISTE : elle sérialise une vue canonique (clés
  /// triées, listes ordonnées par numéro) puis en prend le SHA-256 via
  /// [empreinteDe]. Deux instantanés de même contenu produisent la même
  /// empreinte, quel que soit l'ordre d'insertion.
  String calculerEmpreinte() => empreinteDe(<String, dynamic>{
        'cle_course': cleCourse,
        'cle_identite': cleIdentite,
        'instant_t0': instantT0.toUtc().toIso8601String(),
        'heure_depart': heureDepart?.toUtc().toIso8601String(),
        'discipline_normalisee': disciplineNormalisee,
        'champ': <String, dynamic>{
          'numeros_analyses': List<String>.from(champ.numerosAnalyses)..sort(),
          'numeros_non_partants': List<String>.from(champ.numerosNonPartants)
            ..sort(),
        },
        'version_moteur': versionMoteur,
        'parametres': parametres.toJson(),
        'bruts': (List<ScoreBrutT0>.from(bruts)
              ..sort((a, b) => a.numero.compareTo(b.numero)))
            .map((e) => e.toJson())
            .toList(growable: false),
      });

  /// Vérifie que l'empreinte portée correspond au contenu.
  /// Un instantané dont l'empreinte ne correspond pas est CORROMPU : il doit
  /// être refusé (contre-épreuve CE5), jamais utilisé comme référence.
  bool integre() => calculerEmpreinte() == empreinte;

  @override
  String toString() => 'InstantaneT0($cleCourse, ${champ.nombrePartants} '
      'partants, ${bruts.length} bruts, normalisation='
      '${parametres.normalisationEffectuee})';
}

// ═══════════════════════════════════════════════════════════════════════════
//  5. OUTILS D'EMPREINTE
// ═══════════════════════════════════════════════════════════════════════════

/// Empreinte SHA-256 d'une structure JSON, canonisée (clés triées).
///
/// Fonction PURE, sans état, sans dépendance à un service. Elle est utilisée
/// pour l'empreinte de contenu des instantanés et pour la vérification
/// d'intégrité à la relecture.
String empreinteDe(Map<String, dynamic> contenu) {
  final canonique = _canoniser(contenu);
  return _sha256Hex(utf8.encode(canonique));
}

/// Canonisation récursive : clés de map triées, listes laissées dans leur ordre.
String _canoniser(Object? valeur) {
  if (valeur == null) return 'null';
  if (valeur is Map) {
    final cles = valeur.keys.map((e) => e.toString()).toList()..sort();
    final parties = <String>[];
    for (final c in cles) {
      parties.add('${jsonEncode(c)}:${_canoniser(valeur[c])}');
    }
    return '{${parties.join(',')}}';
  }
  if (valeur is List) {
    return '[${valeur.map(_canoniser).join(',')}]';
  }
  if (valeur is num || valeur is bool) return valeur.toString();
  return jsonEncode(valeur);
}

/// SHA-256 en hexadécimal.
///
/// ⚠️ RÉUTILISE LE PAQUET `crypto` DÉJÀ PRÉSENT DANS LE PROJET
///    (`pubspec.yaml:33`, `crypto: ^3.0.8`) et déjà employé par
///    `identifiants.dart` pour les clés de course.
///
///    DÉFAUT PROPRE CORRIGÉ : une implémentation manuelle avait d'abord été
///    écrite ici, au motif — FAUX et non vérifié — que « `crypto` n'est pas une
///    dépendance du projet ». Une seconde implémentation cryptographique
///    inutile est un risque : elle peut diverger de la référence sans que rien
///    ne le signale. Elle est donc supprimée, pas conservée « au cas où ».
String _sha256Hex(List<int> octets) => sha256.convert(octets).toString();

/// Accès de MESURE au calcul SHA-256 interne.
///
/// Aucun code de production ne l'appelle. Elle existe uniquement pour que le
/// test L2-2.1 puisse confronter l'implémentation locale à des sorties
/// attendues publiées, afin que la correction ne soit pas une assertion.
/// Elle ne peut pas servir à contourner une vérification : elle ne fait que
/// rendre le même calcul, sans effet de bord.
@visibleForTesting
String sha256HexPourTest(String texte) => _sha256Hex(utf8.encode(texte));

/// Identifiant stable dérivé d'une empreinte : les 32 premiers caractères.
/// Utilisé comme clé primaire textuelle des lignes c56.
String idDepuisEmpreinte(String empreinte) => empreinte.substring(0, 32);

// ═══════════════════════════════════════════════════════════════════════════
//  6. PARAMÈTRES DE NORMALISATION — DÉRIVÉS DES SEULS BRUTS
// ═══════════════════════════════════════════════════════════════════════════

/// Motifs de sortie anticipée de `_normaliserScores`.
///
/// ⚠️ Ces libellés sont DÉCLARÉS par ce fichier, ils ne sont pas produits par
///    le moteur : `_normaliserScores` ne retourne rien et ne journalise rien.
///    Ils sont dérivés de ses trois conditions de sortie, recopiées ici pour
///    mémoire (mesurées dans `ia_pronostic_engine.dart:226-233`) :
///      • `vals.length < 3`  → il faut au moins 3 scores ;
///      • `range <= 1.0`     → écart insuffisant pour normaliser.
const String kMotifSortieMoinsDeTroisScores = 'moins_de_trois_scores';
const String kMotifSortieRangeInexploitable = 'range <= 1.0';

/// Ratio de normalisation appliqué par le moteur selon la taille du champ.
///
/// Recopie EXACTE de la règle mesurée (`ia_pronostic_engine.dart:236`) :
/// `n <= 6 ? 0.40 : n <= 12 ? 0.60 : 0.75`.
///
/// ⚠️ La formule de `_normaliserScores` N'EST PAS reproduite ici et ne doit
///    jamais l'être : cette fonction ne sert qu'à DÉCLARER, dans l'instantané,
///    le paramètre que le moteur a effectivement utilisé. Si le moteur change
///    ce ratio, le test L2-2.12 doit échouer bruyamment.
double? ratioNormalisationAttendu(int nombreScores) {
  if (nombreScores < 3) return null;
  return nombreScores <= 6 ? 0.40 : nombreScores <= 12 ? 0.60 : 0.75;
}

/// Dérive les paramètres de normalisation **à partir des seuls scores BRUTS**,
/// sans jamais exécuter ni dupliquer la normalisation.
///
/// ⚠️ INTERDIT ABSOLU : reconstruire un brut depuis un normalisé. Cette
///    fonction va exclusivement des BRUTS vers les PARAMÈTRES. Elle ne lit
///    aucun score normalisé — elle n'en reçoit même pas.
///
/// Le calcul est strictement celui des trois conditions de sortie mesurées :
///   • moins de 3 scores            → pas de normalisation, motif dédié ;
///   • `maxS - minS <= 1.0`         → pas de normalisation, motif dédié ;
///   • sinon                        → `normalisation_effectuee = 1` + ratio.
ParametresFigesT0 deriverParametresDepuisBruts({
  required Map<String, double> bruts,
  required Map<String, double> poidsEffectifs,
  required Map<String, dynamic> poidsComplets,
  required double calibration,
}) {
  final vals = bruts.values.toList();
  final motif = vals.length < 3
      ? kMotifSortieMoinsDeTroisScores
      : (() {
          final mn = vals.reduce((a, b) => a < b ? a : b);
          final mx = vals.reduce((a, b) => a > b ? a : b);
          return (mx - mn) <= 1.0 ? kMotifSortieRangeInexploitable : null;
        })();

  if (motif != null) {
    return ParametresFigesT0(
      poidsEffectifs: Map<String, double>.from(poidsEffectifs),
      poidsComplets: Map<String, dynamic>.from(poidsComplets),
      calibration: calibration,
      // Aucune valeur inventée : les extrema n'ont pas été « observés pour
      // normaliser » puisque la normalisation n'a pas eu lieu.
      minS: null,
      maxS: null,
      rangeS: null,
      ratioNorme: null,
      normalisationEffectuee: 0,
      motifSortie: motif,
    );
  }

  final mn = vals.reduce((a, b) => a < b ? a : b);
  final mx = vals.reduce((a, b) => a > b ? a : b);
  return ParametresFigesT0(
    poidsEffectifs: Map<String, double>.from(poidsEffectifs),
    poidsComplets: Map<String, dynamic>.from(poidsComplets),
    calibration: calibration,
    minS: mn,
    maxS: mx,
    rangeS: mx - mn,
    ratioNorme: ratioNormalisationAttendu(vals.length),
    normalisationEffectuee: 1,
    motifSortie: null,
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  7. CAPTURE — RÉSULTAT DE LA MÉTHODE SŒUR
// ═══════════════════════════════════════════════════════════════════════════

/// Résultat de `IaPronosticEngine.analyserCourseAvecBruts`.
///
/// Il porte DEUX choses distinctes, qui ne doivent jamais être confondues :
///   • [partants] : ce que `analyserCourse` aurait rendu — mêmes `ZtPartant`,
///     mêmes scores affichés, mêmes rangs (test d'identité L2-2.6) ;
///   • [instantane] : la référence T₀, DONNÉE DE MESURE, jamais une entrée
///     d'apprentissage.
class CaptureT0 {
  /// Partants classés, identiques à ceux d'`analyserCourse`.
  final List<ZtPartant> partants;

  /// Référence T₀. `null` lorsque la course ne peut pas être identifiée de
  /// façon déterministe (ancre ou date inexploitable → clé vide). Dans ce cas
  /// AUCUNE capture n'est produite : on ne fabrique pas d'identité.
  final InstantaneT0? instantane;

  /// Motif du refus de capture, lorsque [instantane] est `null`.
  /// `null` quand la capture a eu lieu.
  final String? motifSansCapture;

  /// Diagnostic lisible du refus, produit par l'adaptateur d'identité.
  /// `null` quand la capture a eu lieu.
  final String? diagnosticSansCapture;

  /// ★ ARB-A11 (14/12/2026) — DIAGNOSTIC DE PROBABILITÉS, LECTURE SEULE.
  ///
  /// Calculé à la CAPTURE, à partir des bruts déjà figés, et jamais lu par une
  /// décision. `null` quand la capture n'a pas eu lieu, ou pour une capture
  /// antérieure à cette version : on ne fabrique pas un diagnostic rétroactif.
  ///
  /// ⚠️ HORS EMPREINTE, comme `eloT0` et `cotesT0` : il est ENTIÈREMENT dérivé
  ///    de `bruts`, qui est dans l'empreinte. Le recalculer à la lecture
  ///    redonnerait le même nombre ; le figer serait un second chemin.
  final DiagnosticProbabilites? diagnosticProbabilites;

  /// ★ ARB-A11 — contre-épreuve : la lecture HISTORIQUE `scoreAffiche / 100`.
  ///
  /// ⚠️ Ce n'est PAS une probabilité (somme mesurée 5,42 par course). Ce champ
  ///    existe pour que l'erreur de calibration reste MESURABLE dans le
  ///    Laboratoire, au lieu d'être corrigée en silence et de disparaître.
  final DiagnosticProbabilites? diagnosticLectureHistorique;

  const CaptureT0({
    required this.partants,
    required this.instantane,
    required this.motifSansCapture,
    this.diagnosticSansCapture,
    this.diagnosticProbabilites,
    this.diagnosticLectureHistorique,
  });

  bool get capturee => instantane != null;
}

/// Motif de refus : l'identité canonique de la course n'est pas déterminable
/// (date absente ou non calendaire, ancre illisible, contradiction entre les
/// sources, numéro non strictement positif). Aucune identité n'est inventée.
const String kMotifCaptureIdentiteIndeterminee = 'identite_indeterminee';

/// Motif de refus : la course n'a AUCUN partant. Il n'y a rien à mesurer, donc
/// aucune référence T₀ n'est produite — plutôt qu'un instantané vide qui
/// prétendrait décrire un champ qui n'existe pas.
const String kMotifCaptureChampVide = 'champ_vide';

// ⚠️ AUCUNE FONCTION DE CLÉ DE COURSE N'EST DÉFINIE ICI.
//
//  Un premier jet avait introduit `cleCourseCanonique()`, qui REPRODUISAIT le
//  format `R{n}C{n}_{ddmmyyyy}` et lisait même des champs inexistants
//  (`ZtCourse.date`, `ZtCourse.numReunion`). C'était une TROISIÈME convention
//  d'identification des courses, exactement ce que le contrat interdit.
//
//  Elle est SUPPRIMÉE. L'identité est désormais produite exclusivement par
//  `adaptateur_identite_t0.dart`, qui réutilise `cleCourseIdentite()` et
//  `cleCourse()` de `identifiants.dart` sans en reproduire l'algorithme.
