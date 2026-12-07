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

  /// `1` si la production a appliqué son `clamp(0.0, 100.0)` sur le score
  /// affiché, `0` sinon.
  ///
  /// ⚠️ NÉCESSAIRE À LA LECTURE HONNÊTE DE [normalises]. `analyserCourse`
  ///    écrit `scoreIA = (scores[num] ?? 0).clamp(0.0, 100.0)` avant de rendre
  ///    le partant, donc le normalisé capturé peut être un score RAMENÉ DANS
  ///    [0,100] et non la sortie directe de `_normaliserScores`. Sans ce
  ///    drapeau, un rejeu croirait lire une valeur non écrêtée. Le drapeau
  ///    DÉCLARE l'écrêtage, il ne le défait pas : aucune inversion n'est
  ///    tentée (interdit absolu du chantier).
  final int scoreNormaliseClampe;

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
    required this.scoreNormaliseClampe,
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
        'score_normalise_clampe': scoreNormaliseClampe,
      };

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
      scoreNormaliseClampe: (j['score_normalise_clampe'] as num).toInt(),
    );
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

/// SHA-256 en hexadécimal, implémenté localement pour ne dépendre d'aucun
/// paquet supplémentaire (`crypto` n'est pas une dépendance du projet).
///
/// ⚠️ POINT DE MESURE. Cette implémentation est écrite à la main : tant qu'elle
///    n'est pas confrontée à des vecteurs de référence, sa correction est une
///    ASSERTION NON PROUVÉE. [sha256HexPourTest] expose le calcul pour que le
///    test L2-2.1 le confronte à des sorties attendues connues (chaîne vide,
///    « abc », longueurs de bloc 55/56/64, message multi-blocs).
String _sha256Hex(List<int> octets) {
  const k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];
  final h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  final message = <int>[...octets, 0x80];
  while (message.length % 64 != 56) {
    message.add(0);
  }
  final longueurBits = octets.length * 8;
  for (var i = 7; i >= 0; i--) {
    message.add((longueurBits >> (8 * i)) & 0xff);
  }
  int rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;
  for (var bloc = 0; bloc < message.length; bloc += 64) {
    final w = List<int>.filled(64, 0);
    for (var i = 0; i < 16; i++) {
      w[i] = (message[bloc + i * 4] << 24) |
          (message[bloc + i * 4 + 1] << 16) |
          (message[bloc + i * 4 + 2] << 8) |
          message[bloc + i * 4 + 3];
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }
    var a = h[0], b = h[1], c = h[2], d = h[3];
    var e = h[4], f = h[5], g = h[6], hh = h[7];
    for (var i = 0; i < 64; i++) {
      final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final t1 = (hh + s1 + ch + k[i] + w[i]) & 0xffffffff;
      final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final t2 = (s0 + maj) & 0xffffffff;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & 0xffffffff;
    }
    h[0] = (h[0] + a) & 0xffffffff;
    h[1] = (h[1] + b) & 0xffffffff;
    h[2] = (h[2] + c) & 0xffffffff;
    h[3] = (h[3] + d) & 0xffffffff;
    h[4] = (h[4] + e) & 0xffffffff;
    h[5] = (h[5] + f) & 0xffffffff;
    h[6] = (h[6] + g) & 0xffffffff;
    h[7] = (h[7] + hh) & 0xffffffff;
  }
  final sb = StringBuffer();
  for (final v in h) {
    sb.write(v.toRadixString(16).padLeft(8, '0'));
  }
  return sb.toString();
}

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

  const CaptureT0({
    required this.partants,
    required this.instantane,
    required this.motifSansCapture,
  });

  bool get capturee => instantane != null;
}

/// Motif de refus : la clé de course n'est pas déterminable.
const String kMotifCaptureCleCourseIndeterminee = 'cle_course_indeterminee';

/// Clé canonique d'une course, DÉRIVÉE de la règle de production réelle
/// `IaPronosticEngine._buildCourseKey` (`ia_pronostic_engine.dart:1190-1221).
///
/// Forme de référence : `R{nR}C{nC}_{ddmmyyyy}`.
///
/// ⚠️ DIVERGENCE DÉLIBÉRÉE, MESURÉE ET DOCUMENTÉE.
///    La production (`_buildCourseKey`) comporte DEUX replis :
///      (1) si `anchor` n'est pas exploitable → clé VIDE ;
///      (2) si `dateStr` n'a pas 8 caractères → `_dateDuJourDdmmyyyy()`.
///    Le repli (2) est NON DÉTERMINISTE : la clé d'une même course changerait
///    de valeur au passage de minuit. Une identité T₀ ne peut pas dépendre de
///    l'horloge : l'idempotence « le premier instantané gagne » deviendrait
///    inopérante (deux captures de la même course produiraient deux identités
///    distinctes). Cette fonction REFUSE donc le repli (2) et rend une chaîne
///    VIDE, ce qui force l'appelant à refuser la capture plutôt qu'à écrire une
///    référence dont l'identité est fausse.
///
///    Le repli (1) est CONSERVÉ à l'identique : aucune convention inventée.
///
/// ⚠️ Cette fonction ne remplace NI ne modifie `_buildCourseKey` : le moteur
///    reste à zéro ligne modifiée. La conformité sur les cas nominaux est
///    vérifiée par le test d'identité (L2-2.6) contre
///    `IaPronosticEngine.cleCourseMouvements`, accès `@visibleForTesting` qui
///    rend la clé de production elle-même.
String cleCourseCanonique(ZtCourse course) {
  // (1) Numéro de réunion : LU dans `anchor` (« R3C5 » → « 3 »), jamais supposé.
  final m = RegExp(r'^R(\d+)C\d+$').firstMatch(course.anchor.trim());
  if (m == null) return '';
  final nR = int.tryParse(m.group(1)!);
  if (nR == null || nR <= 0) return '';

  // (2) Date : EXIGÉE au format ddmmyyyy. Aucun repli sur l'horloge.
  final dateStr = course.dateStr;
  if (dateStr.length != 8) return '';
  // Contrôle de forme : 8 chiffres. `dateStr` vient de l'API et n'est pas
  // validé en amont ; une valeur non numérique produirait une clé silencieuse-
  // ment fausse, donc deux courses distinctes partageant la même identité.
  if (!RegExp(r'^\d{8}$').hasMatch(dateStr)) return '';

  return 'R${nR}C${course.numCourse}_$dateStr';
}
