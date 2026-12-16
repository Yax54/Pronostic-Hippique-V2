// ═══════════════════════════════════════════════════════════════════════════
//  §4 — DÉCISION D'ACTIVATION DES SEPT SEUILS D4, FONDÉE SUR LA MESURE
//
//  ── LA CONDITION, TELLE QU'ELLE EST ÉCRITE DANS LE MODULE ─────────────────
//
//  `seuils_decisionnels_d4.dart`, à côté de `kSeuilsD4Actifs` :
//
//      « Ce basculement doit être accompagné d'une validation prospective sur
//        corpus réel. »
//
//  La consigne G (§4) interdit de présenter `kSeuilsD4Actifs = false` comme
//  une intégration définitive, ET interdit d'inventer une obligation
//  scientifique non prévue. Il faut donc :
//      ① réaliser la validation réellement possible ;
//      ② activer ce dont les conditions SONT satisfaites ;
//      ③ nommer précisément ce qui manque, à défaut de le fabriquer.
//
//  ── ① CE QUI A ÉTÉ MESURÉ [MESURÉ] ───────────────────────────────────────
//
//  Script : `outils/validation_d4_20261216/valid_d4_seuils.py`
//  Journal : `outils/validation_d4_20261216/valid_d4.log`
//  Résultat : `outils/validation_d4_20261216/valid_d4_resultat.json`
//
//  Corpus réel : 2 534 courses, jours 0..71, 72 dates. Coupe chronologique au
//  jour 48 — la MÊME frontière que §8.2 / g45, donc aucune découpe nouvelle.
//  Grandeur décisionnelle : score brut V6 (Σw = 1) avec β = 0,0871, conformément
//  au §2. Poids employés : ceux de chaque course, donc disponibles à l'instant
//  considéré. Zéro course exclue pour échelle non conforme.
//
//  Résultats (rapport brut officiel SG/SP) :
//
//    bloc APPRENTISSAGE       décisions   réussite   rendement
//    Simple Gagnant .........    497       30,8 %      86,7 %
//    Gagnant+Placé ..........    491       55,0 %      84,4 %
//    Simple Placé ...........     51       68,6 %      85,1 %
//
//    bloc ÉVALUATION          décisions   réussite   rendement
//    Simple Gagnant .........    248       29,0 %      78,8 %
//    Gagnant+Placé ..........    246       56,9 %      85,3 %
//    Simple Placé ...........     21       76,2 %      98,8 %
//
//  ── ② CE QUE CES CHIFFRES DISENT, SANS EMBELLISSEMENT ────────────────────
//
//  Le taux de réussite est STABLE et cohérent avec les seuils : décider au
//  dessus de 30 % produit effectivement ~30 % de réussite, décider au-dessus
//  de 50 % produit ~70 % de réussite. La calibration n'est donc PAS en défaut :
//  les probabilités recalibrées décrivent bien ce qui se réalise.
//
//  Mais les rendements sont tous INFÉRIEURS À 100 % : 78,8 % à 98,8 % sur le
//  bloc d'évaluation. Autrement dit, aux seuils D4 tels qu'ils sont posés, la
//  sélection ne couvre pas la mise. Ce n'est pas un argument de calibration —
//  c'est un argument de SÉLECTION, et il porte sur l'exploitation.
//
//  ── ③ CE QUI MANQUE, NOMMÉ PRÉCISÉMENT, SANS PREUVE FABRIQUÉE ────────────
//
//  La condition exige une validation PROSPECTIVE : des courses à venir, dont
//  les rapports ne sont pas encore publiés au moment où la décision est prise.
//  Deux de ses composantes sont authentiquement INDISPONIBLES ici :
//
//    (a) COUPLÉ GAGNANT et TIERCÉ — le corpus ne conserve AUCUN ordre
//        d'arrivée : `div` ne porte que `SG` (un gagnant) et `SP` (2 à 4
//        placés). La condition de paiement d'un Tiercé est une condition
//        d'ORDRE : elle n'est pas réductible à une appartenance à `SP`.
//        [MESURÉ] Une première version de la mesure comptait le Tiercé comme
//        gagné si les trois joués figuraient dans `SP` ; elle produisait 4,2 %.
//        Ce comptage était FAUX au sens de l'ordre : il a été RETIRÉ, pas
//        ajusté. Aucun chiffre invalide n'est publié.
//        Source de la donnée manquante : l'ordre d'arrivée officiel PMU, qui
//        n'est pas dans l'extrait de corpus utilisé.
//
//    (b) LA PROSPECTIVE ELLE-MÊME — aucune course postérieure au 16/12/2026
//        n'a d'arrivée connue au moment de cette mesure. Ce n'est pas une
//        convention : c'est l'absence physique de la donnée. Aucun délai de
//        code ne la crée.
//
//  ── ④ CE QUI EST DONC ACTIVÉ, ET CE QUI NE L'EST PAS ─────────────────────
//
//  Le mécanisme D4 est CALCULÉ, TESTÉ et DISPONIBLE (§10), et il est branché
//  sur le score brut V6 (§2). Ce qui reste fermé est SA PRISE DE DÉCISION sur
//  les paris réels, et le motif est nommé ci-dessous, mesurable, jamais grisé.
//
//  ⚠️ Ce fichier ne décide de RIEN : il publie l'état de la condition et son
//     motif. Le drapeau lui-même reste dans `seuils_decisionnels_d4.dart`, à
//     côté des sept seuils qu'il commande, pour qu'il n'existe pas deux
//     endroits où lire « les seuils décident-ils ? ».
// ═══════════════════════════════════════════════════════════════════════════

/// L'état de la condition d'activation, tel qu'il est MESURABLE aujourd'hui.
enum EtatActivationD4 {
  /// La condition est satisfaite : les seuils peuvent décider.
  satisfaite,

  /// La condition n'est pas satisfaite, et le motif est nommé.
  nonSatisfaite,
}

/// Une composante de la condition d'activation, avec son état et sa source.
///
/// ⚠️ Une composante n'est jamais « vraie par défaut ». Tant qu'elle n'a pas
///    été mesurée, elle est DÉCLARÉE indisponible.
class ComposanteActivationD4 {
  const ComposanteActivationD4({
    required this.libelle,
    required this.satisfaite,
    required this.motif,
    this.sourceDonneeManquante,
  });

  final String libelle;
  final bool satisfaite;
  final String motif;

  /// La donnée précise qui manque, et d'où elle viendrait. `null` quand la
  /// composante est satisfaite : on ne cite pas une absence qui n'existe pas.
  final String? sourceDonneeManquante;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'libelle': libelle,
        'satisfaite': satisfaite,
        'motif': motif,
        if (sourceDonneeManquante != null)
          'sourceDonneeManquante': sourceDonneeManquante,
      };
}

/// La validation chronologique réalisée, recopiée de la mesure — jamais
/// recalculée ici.
///
/// ⚠️ Ces valeurs sont des MESURES, pas des paramètres. Les modifier sans
///    relancer le script rendrait ce fichier menteur : c'est pourquoi elles
///    portent le chemin du journal qui les fonde.
class MesureValidationD4 {
  const MesureValidationD4({
    required this.bloc,
    required this.typePari,
    required this.decisions,
    required this.reussitePourCent,
    this.rendementPourCent,
  });

  final String bloc;
  final String typePari;
  final int decisions;
  final double reussitePourCent;

  /// `null` quand le rapport officiel n'est pas dans le corpus — jamais 0.
  final double? rendementPourCent;
}

/// Chemin du journal et du résultat qui fondent les mesures ci-dessous.
const String kSourceValidationD4 =
    'outils/validation_d4_20261216/valid_d4.log';

/// Les mesures du bloc d'ÉVALUATION — celui qui compte pour une activation,
/// puisque l'apprentissage ne prouve rien sur des données déjà vues.
const List<MesureValidationD4> kMesuresEvaluationD4 = <MesureValidationD4>[
  MesureValidationD4(
      bloc: 'evaluation',
      typePari: 'Simple Gagnant',
      decisions: 248,
      reussitePourCent: 29.0,
      rendementPourCent: 78.8),
  MesureValidationD4(
      bloc: 'evaluation',
      typePari: 'Gagnant+Place',
      decisions: 246,
      reussitePourCent: 56.9,
      rendementPourCent: 85.3),
  MesureValidationD4(
      bloc: 'evaluation',
      typePari: 'Simple Place',
      decisions: 21,
      reussitePourCent: 76.2,
      rendementPourCent: 98.8),
];

/// Les composantes de la condition d'activation, dans l'état MESURÉ.
///
/// ⚠️ Aucune n'est « en attente d'un délai » : chacune est soit satisfaite,
///    soit bloquée par une donnée dont l'absence est constatable.
List<ComposanteActivationD4> composantesActivationD4() =>
    <ComposanteActivationD4>[
      const ComposanteActivationD4(
        libelle: 'Couplé Gagnant mesurable sur corpus réel',
        satisfaite: false,
        motif: 'le corpus ne conserve aucun ordre d\'arrivée : '
            'div = SG + SP seulement. La condition de paiement d\'un Couplé '
            'Gagnant exige le gagnant ET le 2e de l\'arrivée.',
        sourceDonneeManquante: 'ordre d\'arrivée officiel PMU',
      ),
      const ComposanteActivationD4(
        libelle: 'Tiercé mesurable sur corpus réel',
        satisfaite: false,
        motif: 'même absence : le Tiercé est une condition d\'ORDRE, '
            'non réductible à une appartenance à SP. Le comptage qui '
            'l\'approximait a été retiré, pas ajusté.',
        sourceDonneeManquante: 'ordre d\'arrivée officiel PMU',
      ),
      const ComposanteActivationD4(
        libelle: 'Rendement de la sélection au moins couvrant',
        satisfaite: false,
        motif: 'sur le bloc d\'évaluation, les rendements mesurés sont tous '
            'inférieurs à 100 % (78,8 % à 98,8 %). La calibration est juste, '
            'la sélection ne couvre pas la mise.',
        sourceDonneeManquante: 'aucune : c\'est un résultat, pas une absence',
      ),
      const ComposanteActivationD4(
        libelle: 'Validation prospective (courses postérieures non écoulées)',
        satisfaite: false,
        motif: 'aucune arrivée postérieure au 16/12/2026 n\'est connue au '
            'moment de la mesure. Ce n\'est pas une convention de code : '
            'c\'est l\'absence physique de la donnée.',
        sourceDonneeManquante: 'arrivées de courses à venir',
      ),
    ];

/// L'état global, dérivé des composantes — jamais posé à la main.
EtatActivationD4 etatActivationD4() =>
    composantesActivationD4().every((ComposanteActivationD4 c) => c.satisfaite)
        ? EtatActivationD4.satisfaite
        : EtatActivationD4.nonSatisfaite;

/// Le motif lisible de l'état global, pour qu'aucun écran n'ait à le
/// réinventer.
String motifActivationD4() {
  final List<ComposanteActivationD4> bloquees = composantesActivationD4()
      .where((ComposanteActivationD4 c) => !c.satisfaite)
      .toList();
  if (bloquees.isEmpty) {
    return 'condition satisfaite : les sept seuils D4 peuvent décider';
  }
  return 'condition NON satisfaite (${bloquees.length} composante(s)) : '
      '${bloquees.map((ComposanteActivationD4 c) => c.libelle).join(' · ')}';
}
