// ═══════════════════════════════════════════════════════════════════════════
//  G.70 — ANOMALIE 7 (D7-C) : LES COTES AUTHENTIQUES D'UNE RÉFÉRENCE PMU
//
//  ── LE DÉFAUT MESURÉ QUE CE MODULE FERME ─────────────────────────────────
//
//  La matrice comparative `3 modes × 4 références` publie, pour chaque case,
//  une probabilité de victoire. Pour les références IA (`iaInitialeT0`,
//  `iaPmuT10`) la grandeur existe : le classement porte des `scoreIA`, et
//  `probabilitesVictoireEchelle` les convertit en distribution.
//
//  Pour les références PMU (`pmuT0`, `pmuT10`) IL N'Y A AUCUN SCORE IA.
//  `EtatPronostic.classement` est construit par `_partant(numero:)` — mesuré :
//  `scoreIA` vaut `0.0` pour TOUS les partants. Le Softmax appliqué à ces
//  scores rend donc une distribution UNIFORME, ou rien. Sonde exécutée :
//
//      pmuT0 top1 = null          mode ③ / pmuT0 top1 = null
//
//  Autrement dit, depuis PC-19 la moitié « PMU » du tableau comparatif ne
//  publiait AUCUNE probabilité — et il ne FALLAIT pas qu'elle en publiât par
//  un Softmax : une référence PMU se décrit par des COTES, pas par des scores.
//
//  ── CE QUE CE MODULE FAIT, ET RIEN DE PLUS ───────────────────────────────
//
//  Il lit les cotes AUTHENTIQUES déjà conservées, pour LA référence demandée,
//  et pour elle seule :
//
//      pmuT0  ← c56_pronostic_initial.contenu['cotes_t0']
//               (l'instantané T₀, scellé — source PC-21, déjà éprouvée)
//
//      pmuT10 ← c56_actualisation.contenu['cotes']
//               de la ligne que le VERROU T−10 retient, ET SEULEMENT si sa
//               provenance et son rattachement sont DÉMONTRÉS
//
//  ── LA RÈGLE DE DOMAINE, DÉCIDÉE ─────────────────────────────────────────
//
//  Décision de chantier : « les cotes `cotes_t0` alimentent EXCLUSIVEMENT
//  `pmuT0` ». Substituer les cotes de T₀ à la référence T−10 ferait croire
//  qu'un marché tardif était connu tôt : c'est exactement la fuite que la
//  règle temporelle de `lireReferencePmu` interdit. Ici, l'absence de cote
//  T−10 authentique rend `pmuT10` SANS cotes, et le consommateur publie
//  `distributionIndisponible` avec un motif explicite.
//
//  ⚠️ CE MODULE N'INVENTE JAMAIS DE COTE. Une cote illisible est OMISE (elle
//     n'est pas remplacée) ; une provenance non démontrée rend la table VIDE ;
//     une ligne d'actualisation non retenue par le verrou n'est pas lue.
//
//  ⚠️ Il n'écrit RIEN, ne lit aucune horloge, ne décide d'aucun pari, et
//     n'importe pas `recalibration_dynamique.dart` (R-13.1 reste à CINQ
//     importateurs : la garde E.2 le vérifie).
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import '../instantane_t0.dart'
    show CoteT0, InstantaneT0, kProvenanceCoteProgramme;

/// ★★ G.70 — provenance : les cotes viennent de l'instantané T₀ scellé
///    (`c56_pronostic_initial.contenu['cotes_t0']`).
///
/// ⚠️ Ce n'est PAS un dividende officiel d'après-course : c'est le
///    multiplicateur brut du Simple Gagnant tel que consommé À T₀.
///
/// ⚠️ Définie ICI, et nulle part ailleurs : `statistiques_comparatives.dart`
///    la RÉEXPORTE. Deux définitions de la même provenance finiraient par
///    diverger, et une provenance qui diverge ne prouve plus rien.
const String kProvenanceCotesInstantaneT0 = 'instantane_t0_cotes_t0';

/// ★★ G.70 — provenance : les cotes viennent de la ligne d'actualisation
///    retenue par le verrou T−10 (`c56_actualisation.contenu['cotes']`), avec
///    provenance ET instant de calcul VÉRIFIÉS.
const String kProvenanceCotesActualisationT10 = 'actualisation_t10_cotes';

/// Motif : la course ne porte aucune cote conservée pour cet instant.
const String kMotifCoteNonConservee = 'cote_non_conservee_pour_cette_reference';

/// Motif : la cote existe mais son texte n'est pas un multiplicateur lisible.
const String kMotifCoteIllisible = 'cote_conservee_illisible';

/// Motif : la provenance de l'actualisation n'est pas celle attendue.
const String kMotifProvenanceCotesNonDemontree = 'provenance_des_cotes_non_demontree';

/// Motif : l'instantané d'actualisation ne correspond pas à la ligne retenue.
const String kMotifRattachementActualisationNonDemontre =
    'rattachement_actualisation_non_demontre';

/// Le résultat d'une lecture de cotes : soit une table exploitable, soit
/// l'absence MOTIVÉE.
class LectureCotesReference {
  const LectureCotesReference.disponible(
    this.cotes, {
    required this.provenance,
    this.illisibles = const <String>{},
  }) : motifIndisponibilite = null;

  const LectureCotesReference.indisponible(
    String this.motifIndisponibilite, {
    this.illisibles = const <String>{},
  })  : cotes = const <String, double>{},
        provenance = null;

  /// `numero → multiplicateur BRUT du Simple Gagnant`. Vide si indisponible.
  final Map<String, double> cotes;

  /// La provenance réellement constatée, ou `null` si indisponible.
  final String? provenance;

  /// Numéros COTÉS mais dont le texte ne se lit pas (PC-21 : illisible ≠
  /// absente). Jamais mêlés aux « absentes ».
  final Set<String> illisibles;

  /// Motif d'indisponibilité, ou `null` si la table est exploitable.
  final String? motifIndisponibilite;

  bool get estDisponible => motifIndisponibilite == null;
}

/// Décode une table de cotes depuis la forme conservée (`valeurs` : liste de
/// `{numero, cote}`).
///
/// ⚠️ RÉUTILISE `InstantaneT0.lireCotesT0` — la règle « TOUT OU RIEN » (CT-08)
///    vit là-bas, et un second décodeur pourrait en diverger. Ce module ne
///    réimplémente donc RIEN : il convertit seulement les textes en nombres.
///
/// ⚠️ Une entrée illisible est OMISE de la table exploitable et CONSIGNÉE dans
///    `illisibles`. Elle n'est JAMAIS remplacée par une valeur de repli.
LectureCotesReference decoderCotesConservees(
  Object? brutValeurs, {
  required String provenance,
}) {
  final List<CoteT0>? cotes = InstantaneT0.lireCotesT0(brutValeurs);
  if (cotes == null) {
    return const LectureCotesReference.indisponible(kMotifCoteNonConservee);
  }
  final Map<String, double> exploitables = <String, double>{};
  final Set<String> illisibles = <String>{};
  for (final CoteT0 c in cotes) {
    final String texte = c.texte.trim();
    if (texte.isEmpty) {
      //   TEXTE VIDE = cote ABSENTE au sens de §3.3 : le PMU n'a rien publié
      //   pour ce numéro. Ce n'est pas une corruption, donc pas « illisible ».
      continue;
    }
    final double? v = double.tryParse(
      texte.replaceAll(',', '.').replaceAll(' ', ''),
    );
    if (v == null || v.isNaN || v.isInfinite || v <= 0.0 || v > 999.0) {
      illisibles.add(c.numero);
      continue;
    }
    if (exploitables.containsKey(c.numero)) {
      return const LectureCotesReference.indisponible(kMotifCoteIllisible);
    }
    exploitables[c.numero] = v;
  }
  if (exploitables.isEmpty) {
    return LectureCotesReference.indisponible(
      illisibles.isEmpty ? kMotifCoteNonConservee : kMotifCoteIllisible,
      illisibles: illisibles,
    );
  }
  return LectureCotesReference.disponible(
    Map<String, double>.unmodifiable(exploitables),
    provenance: provenance,
    illisibles: Set<String>.unmodifiable(illisibles),
  );
}

/// Lit les cotes de `c56_pronostic_initial.contenu['cotes_t0']`.
///
/// C'est la source de `pmuT0`, et d'ELLE SEULE.
///
/// ⚠️ Les DIVIDENDES officiels d'après-course (`cotesPmuParNumero`) ne sont
///    jamais lus ici : ce sont deux natures de données différentes.
bool blocCotesT0Rattache(Object? bloc, DateTime instantT0) {
  if (bloc is! Map || bloc['provenance'] != kProvenanceCoteProgramme) return false;
  final Object? brut = bloc['instant_calcul'];
  final DateTime? instant = brut is String ? DateTime.tryParse(brut) : null;
  return instant != null && instant.isAtSameMomentAs(instantT0);
}

LectureCotesReference lireCotesInstantaneT0(Object? contenuBrut, {DateTime? instantT0}) {
  if (contenuBrut is! String || contenuBrut.trim().isEmpty) {
    return const LectureCotesReference.indisponible(kMotifCoteNonConservee);
  }
  final Object? decode;
  try {
    decode = jsonDecode(contenuBrut);
  } catch (_) {
    //   Contenu illisible : ce n'est pas une absence de cote, mais la lecture
    //   n'a rien produit. On le dit, sans exception propagée.
    return const LectureCotesReference.indisponible(kMotifCoteIllisible);
  }
  if (decode is! Map) {
    return const LectureCotesReference.indisponible(kMotifCoteNonConservee);
  }
  if (instantT0 != null && decode['cotes_t0'] != null &&
      !blocCotesT0Rattache(decode['cotes_t0'], instantT0)) {
    return const LectureCotesReference.indisponible(kMotifProvenanceCotesNonDemontree);
  }
  return decoderCotesConservees(
    decode['cotes_t0'],
    provenance: kProvenanceCotesInstantaneT0,
  );
}

/// Lit les cotes de `c56_actualisation.contenu['cotes']`.
///
/// ── POURQUOI CE N'EST PAS SYMÉTRIQUE DE `pmuT0` ─────────────────────────
/// Une actualisation est une LIGNE, pas un état unique. Trois conditions sont
/// donc exigées AVANT de lire, et aucune n'est supposée :
///
///   ① L'INSTANT DE CALCUL EST CELUI DE LA LIGNE RETENUE. Le contenu porte
///      `instant_reference` ET la colonne porte `instant_actualisation` : ils
///      doivent désigner le même instant. Une cote recopiée d'une autre ligne
///      ne peut pas passer pour celle-ci.
///
///   ② LA PROVENANCE EST CELLE DU PRODUCTEUR (`kProvenanceCoteProgramme`) —
///      un bloc `cotes` sans provenance déclarée est refusé, jamais adopté.
///
///   ③ L'INSTANT EST ANTÉRIEUR OU ÉGAL AU VERROU T−10 démontré
///      — même règle que `lireDernierEtatS`, appliquée ici sur les cotes.
///
/// ⚠️ Si l'une des trois manque, la table rendue est VIDE et le motif est
///    EXPLICITE. Le consommateur publiera `distributionIndisponible`.
LectureCotesReference lireCotesActualisationT10({
  required Object? contenuBrut,
  required String? instantActualisation,
  required String? instantReferenceAttendu,
  required String? cibleT10,
  String? idInitialAttendu,
}) {
  if (contenuBrut is! String || contenuBrut.trim().isEmpty) {
    return const LectureCotesReference.indisponible(kMotifCoteNonConservee);
  }
  final Object? decode;
  try {
    decode = jsonDecode(contenuBrut);
  } catch (_) {
    return const LectureCotesReference.indisponible(kMotifCoteIllisible);
  }
  if (decode is! Map) {
    return const LectureCotesReference.indisponible(kMotifCoteNonConservee);
  }

  // ── ① rattachement à la ligne retenue ───────────────────────────────────
  final Object? bloc = decode['cotes'];
  if (bloc is! Map) {
    return const LectureCotesReference.indisponible(kMotifCoteNonConservee);
  }
  DateTime? lireInstant(Object? v) =>
      v is String ? DateTime.tryParse(v.trim()) : null;
  final DateTime? instant = lireInstant(decode['instant_reference']);
  final DateTime? calcul = lireInstant(bloc['instant_calcul']);
  final DateTime? ligne = lireInstant(instantActualisation);
  final DateTime? attendu = lireInstant(instantReferenceAttendu);
  final DateTime? limite = lireInstant(cibleT10);
  if (instant == null || ligne == null || limite == null ||
      calcul == null || !instant.isAtSameMomentAs(calcul) ||
      !instant.isAtSameMomentAs(ligne) || instant.isAfter(limite) ||
      (instantReferenceAttendu != null &&
          (attendu == null || !instant.isAtSameMomentAs(attendu)))) {
    return const LectureCotesReference.indisponible(
      kMotifRattachementActualisationNonDemontre,
    );
  }
  if (idInitialAttendu != null) {
    final DateTime? cibleEcrite = lireInstant(decode['cible_t10']);
    if (decode['id_pronostic_initial'] != idInitialAttendu ||
        cibleEcrite == null || !cibleEcrite.isAtSameMomentAs(limite)) {
      return const LectureCotesReference.indisponible(
        kMotifRattachementActualisationNonDemontre,
      );
    }
  }
  final Object? prov = bloc['provenance'];
  if (prov is! String || prov != kProvenanceCoteProgramme) {
    return const LectureCotesReference.indisponible(
      kMotifProvenanceCotesNonDemontree,
    );
  }

  //   Le bloc d'actualisation porte `valeurs` sous forme de MAP
  //   (`numero → texte`), et non d'une liste `{numero, cote}` comme
  //   l'instantané T₀ : mesuré dans `_construireContenu`
  //   (`'valeurs': controle.cotesConsommees`, un `Map<String,String>`).
  final Object? valeurs = bloc['valeurs'];
  if (valeurs is! Map) {
    return const LectureCotesReference.indisponible(kMotifCoteNonConservee);
  }
  final List<Map<String, Object?>> enListe = <Map<String, Object?>>[
    for (final MapEntry<Object?, Object?> e in valeurs.entries)
      <String, Object?>{
        'numero': e.key.toString(),
        'cote': e.value is String ? e.value : '',
      },
  ];
  return decoderCotesConservees(
    <String, Object?>{'valeurs': enListe},
    provenance: kProvenanceCotesActualisationT10,
  );
}
