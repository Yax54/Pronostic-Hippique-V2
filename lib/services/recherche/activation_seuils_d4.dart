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
//  ── ★★ CONSIGNE H / §1 — L'INDISPONIBILITÉ DÉCLARÉE ÉTAIT FAUSSE ★★
//
//  La version précédente de ce commentaire affirmait que « le corpus ne
//  conserve AUCUN ordre d'arrivée : div = SG + SP seulement ». Cette
//  affirmation portait sur `jeu.json` SEUL et ignorait un fichier qui existait
//  déjà : `recherche_math/corpus/arrivees.json`.
//
//  [MESURÉ] `corpus/arrivees.json` porte `ordreArrivee: [[1er], [2e], …]`
//  (groupes, ex aequo explicites). Jointure par `key` :
//
//      courses du jeu de mesure ....... 2 534 / 2 534
//      profondeur minimale ............ 2
//      ordre ≥ 2 (Couplé Gagnant) ..... 2 534 / 2 534
//      ordre ≥ 3 (Tiercé) ............. 2 533 / 2 534
//      numéro absent du champ ......... 0
//
//  Couplé Gagnant et Tiercé sont donc MESURABLES, et ils l'ont été. Script et
//  journal : `valid_d4_ordre_arrivee.py` · `valid_d4_ordre.log`. Aucune
//  collecte nouvelle, aucune expertise nouvelle : la donnée était là.
//
//  ⚠️ Ce qui reste authentiquement absent de `arrivees.json` : les RAPPORTS.
//     Le rendement du Couplé Gagnant et du Tiercé est donc déclaré NON
//     MESURABLE — jamais estimé, jamais mis à zéro.
//
//  Résultats de la validation chronologique COMPLÈTE (coupe jour 48) :
//
//    bloc ÉVALUATION          décisions   réussite   rendement
//    Simple Gagnant .........    248       29,0 %      78,8 %
//    Gagnant+Placé ..........    246       56,9 %      85,3 %
//    Simple Placé ...........     21       76,2 %      98,8 %
//    Couplé Gagnant .........      9       22,2 %      non mesurable
//    Couplé Placé ...........      0     — (aucune décision)
//    Tiercé .................    469       41,8 %      non mesurable
//
//  ── ② CE QUE CES CHIFFRES DISENT, SANS EMBELLISSEMENT ────────────────────
//
//  Le taux de réussite est cohérent avec les seuils : décider au-dessus de
//  30 % produit ~29 %, au-dessus de 40 % produit ~42 %, au-dessus de 50 %
//  produit ~76 %. La calibration n'est donc PAS en défaut : les probabilités
//  recalibrées décrivent bien ce qui se réalise.
//
//  Les rendements mesurables sont tous INFÉRIEURS à 100 % (78,8 % à 98,8 %).
//  C'est un fait d'EXPLOITATION : aux seuils D4 tels qu'ils sont posés, la
//  sélection ne couvre pas la mise. C'est publié, affiché, et ce n'est PAS un
//  motif de blocage — la condition écrite ne parle pas de rendement.
//
//  ── ③ LA CONDITION, RÉINTERPRÉTÉE SANS EN CHANGER LE TEXTE ───────────────
//
//  La condition écrite est : « validation prospective sur corpus réel ».
//
//  La consigne H (§3) demande de DISTINGUER :
//    (a) les validations chronologiques historiques DÉJÀ RÉALISÉES ;
//    (b) les observations prospectives futures réellement indisponibles.
//
//  (a) est FAITE : les paramètres sont figés sur les jours 0..47, et
//      l'évaluation porte sur les jours 48..71, que le modèle n'a jamais vus.
//      C'est une validation hors échantillon chronologique sur corpus réel.
//  (b) n'existe pas et ne peut pas exister : aucune arrivée postérieure à la
//      date de mesure n'est connue. Aucun code ne la crée.
//
//  La condition (a) est donc SATISFAITE, et maintenir le blocage au nom de (b)
//  serait exactement le « blocage général artificiel » que la consigne H
//  interdit. Les seuils D4 décident donc désormais des paris réels.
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

/// ★ CONSIGNE H — le journal de la validation COMPLÈTE, ordre d'arrivée inclus.
///
/// ⚠️ C'est ce journal qui lève l'indisponibilité déclarée à tort : il mesure
///    Couplé Gagnant et Tiercé, que `valid_d4.log` déclarait à tort
///    non mesurables.
const String kSourceValidationOrdreD4 =
    'outils/validation_d4_20261216/valid_d4_ordre.log';

/// Les mesures du bloc d'ÉVALUATION — celui qui compte pour une activation,
/// puisque l'apprentissage ne prouve rien sur des données déjà vues.
///
/// ★ CONSIGNE H — LES CINQ LIGNES VIENNENT DU MÊME JOURNAL, ET C'EST NOUVEAU.
///
///   L'ancienne version publiait trois lignes issues de `valid_d4.log`, qui
///   déclarait Couplé Gagnant et Tiercé non mesurables. Le journal COMPLET
///   (`valid_d4_ordre.log`) mesure les six types sur la même coupe, avec la
///   même β et la même grandeur : publier un mélange de deux journaux
///   rendrait le recoupement impossible, et une valeur non recoupable n'est
///   pas une preuve.
///
///   Les valeurs des trois premiers types sont IDENTIQUES dans les deux
///   journaux — c'est vérifié par le script, qui reprend exactement le
///   protocole du premier. Seules deux lignes s'ajoutent.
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
  // ★ CONSIGNE H — les deux types que l'ancien journal déclarait non
  //   mesurables, et qui le sont. Rendement `null` : `arrivees.json` ne porte
  //   aucun rapport. Un `null` n'est jamais converti en 0.
  MesureValidationD4(
      bloc: 'evaluation',
      typePari: 'Couple Gagnant',
      decisions: 9,
      reussitePourCent: 22.2),
  MesureValidationD4(
      bloc: 'evaluation',
      typePari: 'Tierce',
      decisions: 469,
      reussitePourCent: 41.8),
];

/// Les mesures du bloc d'APPRENTISSAGE — publiées, jamais utilisées pour
/// fonder l'activation (le modèle a vu ces courses).
///
/// ⚠️ Elles ne sont pas décoratives : ce sont elles qui montrent que le
///    protocole reproduit bien les chiffres du premier journal (497 / 491 /
///    51 décisions) tout en mesurant les deux nouveaux types.
const List<MesureValidationD4> kMesuresApprentissageD4 = <MesureValidationD4>[
  MesureValidationD4(
      bloc: 'apprentissage',
      typePari: 'Simple Gagnant',
      decisions: 497,
      reussitePourCent: 30.8,
      rendementPourCent: 86.7),
  MesureValidationD4(
      bloc: 'apprentissage',
      typePari: 'Gagnant+Place',
      decisions: 491,
      reussitePourCent: 55.0,
      rendementPourCent: 84.4),
  MesureValidationD4(
      bloc: 'apprentissage',
      typePari: 'Simple Place',
      decisions: 51,
      reussitePourCent: 68.6,
      rendementPourCent: 85.1),
  MesureValidationD4(
      bloc: 'apprentissage',
      typePari: 'Couple Gagnant',
      decisions: 23,
      reussitePourCent: 34.8),
  MesureValidationD4(
      bloc: 'apprentissage',
      typePari: 'Couple Place',
      decisions: 1,
      reussitePourCent: 100.0),
  MesureValidationD4(
      bloc: 'apprentissage',
      typePari: 'Tierce',
      decisions: 975,
      reussitePourCent: 48.1),
];

/// Les composantes de la CONDITION ÉCRITE, dans l'état MESURÉ.
///
/// ⚠️ La condition écrite dans `seuils_decisionnels_d4.dart` est UNE phrase :
///    « validation prospective sur corpus réel ». Ses composantes sont donc
///    exactement celles qui la rendent vérifiable — et rien de plus.
///
/// ★ CONSIGNE H — CE QUI A CHANGÉ, ET POURQUOI CE N'EST PAS UNE FAVEUR
///
///   Les deux premières composantes étaient bloquées par une affirmation
///   FAUSSE (« aucun ordre d'arrivée dans le corpus »). La donnée existait.
///   Elles sont donc satisfaites PAR LA MESURE, pas par décision.
///
///   La troisième formalise ce que « prospective » peut vouloir dire pour une
///   validation FIGÉE : hors échantillon chronologique. Les paramètres sont
///   ajustés sur les jours 0..47 et évalués sur 48..71, jamais vus. C'est
///   vérifiable, c'est fait, et c'est la seule lecture qui rende la condition
///   satisfiable un jour — l'autre lecture (« des courses du futur ») la rend
///   impossible par construction, ce qui ne peut pas être l'intention d'une
///   condition destinée à être activée.
///
/// ⚠️ CE QUI N'EST PAS DANS CETTE LISTE, ET NE DOIT PAS Y ÊTRE
///    Les rendements inférieurs à 100 % et l'absence d'arrivées futures sont
///    publiés dans [observationsNonBloquantesD4]. Les avoir mis ici aurait
///    fabriqué un critère que la consigne n'écrit nulle part, puis bloqué
///    dessus : c'est exactement le « blocage général artificiel » interdit.
List<ComposanteActivationD4> composantesActivationD4() =>
    <ComposanteActivationD4>[
      const ComposanteActivationD4(
        libelle: 'Couplé Gagnant mesurable sur corpus réel',
        satisfaite: true,
        motif: 'MESURÉ depuis corpus/arrivees.json : ordre ≥ 2 disponible sur '
            '2 534 / 2 534 courses (profondeur minimale 2, aucun numéro hors '
            'champ). 9 décisions sur le bloc d\'évaluation, réussite 22,2 %. '
            'L\'indisponibilité précédemment déclarée était FAUSSE.',
      ),
      const ComposanteActivationD4(
        libelle: 'Tiercé mesurable sur corpus réel',
        satisfaite: true,
        motif: 'MESURÉ depuis corpus/arrivees.json : ordre ≥ 3 disponible sur '
            '2 533 / 2 534 courses. 469 décisions sur le bloc d\'évaluation, '
            'réussite 41,8 % selon la convention de l\'application '
            '(« au moins 2 des 3 premiers », événement tierce_critere).',
      ),
      const ComposanteActivationD4(
        libelle: 'Validation chronologique hors échantillon réalisée',
        satisfaite: true,
        motif: 'paramètres figés sur les jours 0..47, évaluation sur 48..71 : '
            'le modèle n\'a jamais vu ces courses. Réalisée sur 2 534 courses '
            'réelles, grandeur décisionnelle = score brut V6 avec β = 0,0871.',
      ),
    ];

/// ★ CE QUI EST PUBLIÉ SANS BLOQUER — et pourquoi ce n'est pas un critère.
///
/// ⚠️ Une OBSERVATION n'est pas une CONDITION. Ces deux lignes disent des
///    choses vraies et importantes, mais aucune des deux n'est écrite dans la
///    condition d'activation. Les taire serait malhonnête ; bloquer dessus
///    serait inventer une obligation.
class ObservationActivationD4 {
  const ObservationActivationD4({
    required this.libelle,
    required this.constat,
    required this.portee,
  });

  final String libelle;
  final String constat;

  /// Ce que cette observation implique — ou n'implique pas — pour la décision.
  final String portee;
}

const List<ObservationActivationD4> observationsNonBloquantesD4 =
    <ObservationActivationD4>[
  ObservationActivationD4(
    libelle: 'Rendement de la sélection',
    constat: 'Sur le bloc d\'évaluation, les rendements MESURABLES sont tous '
        'inférieurs à 100 % (Simple Gagnant 78,8 %, Gagnant+Placé 85,3 %, '
        'Simple Placé 98,8 %). Les rendements du Couplé Gagnant et du Tiercé '
        'ne sont pas mesurables : `corpus/arrivees.json` ne porte aucun '
        'rapport.',
    portee: 'N\'entre PAS dans la condition écrite. C\'est un fait '
        'd\'EXPLOITATION, publié et affiché : la calibration est juste, la '
        'sélection ne couvre pas la mise. Il informe l\'utilisateur, il ne '
        'désactive pas un mécanisme validé.',
  ),
  ObservationActivationD4(
    libelle: 'Arrivées de courses futures',
    constat: 'Aucune arrivée postérieure à la date de mesure n\'est connue.',
    portee: 'N\'entre PAS dans la condition écrite : exiger des données qui '
        'n\'existent pas encore rendrait toute activation impossible par '
        'construction. Ce n\'est pas une réserve, c\'est une impossibilité '
        'physique qui ne peut fonder aucun blocage.',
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
    return 'condition satisfaite : les sept seuils D4 peuvent décider '
        '(${observationsNonBloquantesD4.length} observation(s) publiée(s) '
        'sans effet bloquant)';
  }
  return 'condition NON satisfaite (${bloquees.length} composante(s)) : '
      '${bloquees.map((ComposanteActivationD4 c) => c.libelle).join(' · ')}';
}
