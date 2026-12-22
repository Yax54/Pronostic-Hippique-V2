// ═══════════════════════════════════════════════════════════════════════════
//  AFFICHAGE UNIFIÉ DES PROBABILITÉS — §5 « RÉUSSITE DU PARI : XX,X % »
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── CE QUE CE MODULE REND, ET RIEN DE PLUS ────────────────────────────────
//
//  Une probabilité par TYPE DE PARI : celle de la RÉUSSITE COMPLÈTE du pari
//  concerné, avec les chevaux EFFECTIVEMENT sélectionnés. C'est la grandeur
//  affichée sous la ligne « Pronostic IA ».
//
//  ── LA RÈGLE ABSOLUE : AUCUNE FORMULE NOUVELLE ────────────────────────────
//
//  Ce module N'INVENTE ni formule ni coefficient. Il se contente de :
//    ① appeler `probabilitesPourPari` (§9 N1–N6) pour obtenir la probabilité
//       Harville EXACTE de l'événement, ordre/désordre selon le type ;
//    ② lui appliquer le recalage Platt de SON événement, quand la table §8.4
//       en porte un (`appliquerRecalage`).
//
//  ⚠️ On n'applique JAMAIS le recalage d'un autre événement. La table ne
//     contient que SEPT recalages, ajustés sur SEPT événements précis :
//
//        simple_gagnant          le 1er IA gagne
//        simple_place_gp         le 1er IA est payé au Placé
//        couple_gagnant          les 2 premiers IA aux 2 premières places
//        couple_place            les 2 premiers IA dans les 3 premiers
//        tierce_critere          ≥ 2 des 3 premiers IA dans les 3 premiers
//        trio_reel               les 3 premiers IA dans les 3 premiers
//        quarte_plus_critere     ≥ 3 des 4 premiers IA dans les 4 premiers
//
//  En conséquence, les types dont l'événement COMPLET n'est couvert par AUCUN
//  de ces sept recalages rendent **« Non disponible »** — jamais un chiffre de
//  remplacement, jamais la probabilité d'un autre pari. C'est l'exigence
//  littérale du §5 : « Si aucune probabilité validée ne correspond à la
//  réussite complète du pari, afficher “Non disponible” plutôt qu'inventer. »
//
//  ── LA DISTINCTION COMPLÈTE / PARTIELLE ────────────────────────────────────
//
//  Pour le Gagnant+Placé et le Quarté+, une probabilité VALIDÉE existe, mais
//  elle mesure un événement PARTIEL :
//
//    · Gagnant+Placé : `simple_place_gp` mesure « payé au Placé », c'est-à-dire
//      le paiement d'UNE composante. La réussite COMPLÈTE du G+P est que les
//      DEUX composantes soient payées. La consigne interdit nommément de
//      présenter le paiement Placé comme la réussite complète (« à distinguer
//      d'un paiement Placé uniquement »).
//    · Quarté+ : `quarte_plus_critere` mesure « ≥ 3 des 4 premiers », critère
//      de l'application. La réussite du pari exige les 4 chevaux.
//
//  Ces deux grandeurs PARTIELLES sont publiées sous un NOM QUI DIT ce qu'elles
//  mesurent (`probabilitePartielle` + `libelleGrandeurPartielle`), et elles ne
//  prennent JAMAIS la place de la probabilité de réussite complète.
//
//  ── CE QUE CE MODULE NE FAIT PAS ──────────────────────────────────────────
//
//  · il ne recalcule aucune distribution : elle vient de
//    `ProbabilitesDecisionnelles`, produite par le producteur UNIQUE
//    (`contexteD4PourCourse`) ;
//  · il ne modifie aucun seuil D4, aucun poids, aucun score, aucune décision ;
//  · il n'écrit rien, ne lit aucune horloge, n'importe ni `recalibration_
//    dynamique.dart` ni `calibration_probabilites.dart` (R-13.1 intacte) ;
//  · il ne calcule AUCUNE espérance de rendement ni aucune probabilité de
//    bénéfice : ce sont d'autres grandeurs, nommées autrement.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'probabilites_pari_ia.dart';
import 'raccordement_seuils_d4.dart'
    show
        MotifIndisponibiliteDecision,
        ProbabilitesDecisionnelles,
        appliquerRecalage, placementCoherent;

/// Libellé imposé quand aucune probabilité validée ne correspond à l'événement.
///
/// ⚠️ LITTÉRAL DE LA CONSIGNE (§5). On ne l'écrit qu'à un seul endroit du
///    dépôt, pour qu'aucun écran ne puisse en inventer une variante.
const String kReussiteNonDisponible = 'Non disponible';

/// Pourquoi la réussite complète n'est pas publiée.
enum MotifReussiteIndisponible {
  /// Le type de pari n'a aucun recalage validé pour son événement COMPLET.
  evenementNonCalibre,

  /// Le type n'est pas couvert par le §9 (pari combiné, libellé inconnu).
  typeNonCouvert,

  /// Aucune distribution de victoire n'a été produite (champ vide, effectif
  /// insuffisant, échelle de poids non conforme).
  distributionIndisponible,

  /// La sélection ne correspond à aucune combinaison jouable (effectif
  /// insuffisant, numéro absent ou répété).
  selectionInexploitable,

  /// L'événement possède bien un recalage, mais la probabilité brute est
  /// dégénérée (exactement 0 ou 1) : le recalage Platt n'y est pas défini et
  /// on ne publie pas la valeur brute non recalée à sa place.
  recalageNonApplicable,

  /// ★ G.67 — ANOMALIE 4. Ce pari dépend des PLACES PAYÉES (Simple Placé,
  /// Gagnant+Placé) et l'effectif RÉGLEMENTAIRE est indéterminé : les inscrits
  /// sont inconnus ET moins de 8 chevaux ne sont analysés (ARB-57.7).
  ///
  /// ⚠️ On ne publie alors AUCUNE probabilité de placement. Le repli
  ///    silencieux sur le nombre de chevaux analysés — que `probabilitesPourPari`
  ///    fait quand on ne lui passe pas `placesReglementaires` — présenterait
  ///    « 2 places » comme un fait du règlement alors que c'est une simple
  ///    borne inférieure non démontrée. La probabilité de VICTOIRE reste
  ///    publiée par le module d'affichage (elle ne dépend d'aucune place).
  effectifReglementaireIndetermine,
}

/// Libellé lisible d'un motif d'indisponibilité. Un motif n'est JAMAIS un vide.
String libelleMotifReussiteIndisponible(MotifReussiteIndisponible m) {
  switch (m) {
    case MotifReussiteIndisponible.evenementNonCalibre:
      return 'aucune calibration validée pour l\'événement complet de ce pari';
    case MotifReussiteIndisponible.typeNonCouvert:
      return 'type de pari non couvert par les probabilités de pari';
    case MotifReussiteIndisponible.distributionIndisponible:
      return 'distribution de victoire indisponible';
    case MotifReussiteIndisponible.selectionInexploitable:
      return 'sélection impossible à évaluer';
    case MotifReussiteIndisponible.recalageNonApplicable:
      return 'probabilité brute dégénérée : recalage non applicable';
    case MotifReussiteIndisponible.effectifReglementaireIndetermine:
      return 'effectif réglementaire indéterminé : places payées inconnaissables';
  }
}

/// La probabilité de RÉUSSITE COMPLÈTE d'un pari, avec sa définition exacte.
///
/// ⚠️ `probabilite` vaut `null` dès qu'aucune calibration validée ne couvre
///    l'événement complet. Un `0,0` ne signifie JAMAIS « non disponible » : il
///    signifie « l'événement est impossible », ce qui est une autre affirmation.
class ReussitePari {
  const ReussitePari({
    required this.typePari,
    required this.numeros,
    required this.probabilite,
    required this.definitionEvenement,
    this.libelleGrandeurPartielle,
    this.probabilitePartielle,
    this.motifIndisponibilite,
    this.evenementCalibre,
  });

  final String typePari;

  /// Les chevaux EFFECTIVEMENT engagés dans l'événement mesuré.
  final List<String> numeros;

  /// La probabilité de réussite COMPLÈTE, ou `null` si elle n'est pas validée.
  final double? probabilite;

  /// Définition en clair de l'événement mesuré. Toujours renseignée, y compris
  /// quand la probabilité est indisponible : elle dit alors ce qui manque.
  final String definitionEvenement;

  /// Nom exact de la grandeur partielle, quand il en existe une.
  final String? libelleGrandeurPartielle;

  /// La grandeur partielle elle-même, sous son nom exact.
  final double? probabilitePartielle;

  final MotifReussiteIndisponible? motifIndisponibilite;

  /// La clé d'événement de la table §8.4 effectivement employée, ou `null`.
  final String? evenementCalibre;

  /// Vrai si la réussite complète est publiée.
  bool get disponible => probabilite != null && motifIndisponibilite == null;

  /// Vrai si seule une grandeur partielle est publiée.
  bool get aUneGrandeurPartielle => probabilitePartielle != null;

  @override
  String toString() => 'ReussitePari($typePari ${numeros.join("-")} : '
      '${disponible ? probabilite!.toStringAsFixed(4) : "NON DISPONIBLE"}'
      '${evenementCalibre == null ? "" : " via $evenementCalibre"})';
}

/// Profondeur de sélection d'un type de pari, telle que l'application la joue.
///
/// ⚠️ Ce n'est PAS une règle nouvelle : c'est la lecture du tableau du §6
///    (« Simple Gagnant 1, Simple Placé 1, G+P 1, Couplé 2, Tiercé/Trio 3,
///    Quarté+ 4, Quinté+ 5 »). Aucune valeur n'est inventée.
int? profondeurSelectionPourType(String typePari) {
  switch (typePari) {
    case 'Simple Gagnant':
    case 'Simple Placé':
    case 'Gagnant+Placé':
      return 1;
    case 'Couplé Gagnant':
    case 'Couplé Placé':
      return 2;
    case 'Tiercé':
    case 'Tiercé Ordre':
    case 'Tiercé Désordre':
    case 'Trio':
      return 3;
    case 'Quarté+':
      return 4;
    case 'Quinté+':
      return 5;
    default:
      return null;
  }
}

/// L'événement COMPLET de chaque type de pari, en clair.
///
/// ⚠️ Ce texte est AFFICHÉ. Il dit exactement ce que le nombre mesure, et il
///    est le même pour tous les écrans — la consigne l'exige (§7 : « Cette
///    convention doit être identique dans tous les écrans concernés »).
String definitionEvenementPourType(String typePari) {
  switch (typePari) {
    case 'Simple Gagnant':
      return 'Le cheval sélectionné termine premier.';
    case 'Simple Placé':
      return 'Le cheval sélectionné termine dans une place rémunérée.';
    case 'Gagnant+Placé':
      return 'Les deux composantes du pari sont payées : le cheval est '
          'premier (la composante Placé est alors nécessairement acquise).';
    case 'Couplé Gagnant':
      return 'Les deux chevaux sélectionnés occupent les deux premières '
          'places, dans n\'importe quel ordre.';
    case 'Couplé Placé':
      return 'Les deux chevaux sélectionnés figurent parmi les trois '
          'premiers.';
    case 'Tiercé':
    case 'Tiercé Désordre':
    case 'Trio':
      return 'Les trois chevaux sélectionnés occupent les trois premières '
          'places, dans n\'importe quel ordre.';
    case 'Tiercé Ordre':
      return 'Les trois chevaux sélectionnés occupent les trois premières '
          'places dans l\'ordre exact joué.';
    case 'Quarté+':
      return 'Les quatre chevaux sélectionnés occupent les quatre premières '
          'places, dans n\'importe quel ordre.';
    case 'Quinté+':
      return 'Les cinq chevaux sélectionnés occupent les cinq premières '
          'places, dans n\'importe quel ordre.';
    default:
      return 'Événement correspondant exactement à la sélection effective.';
  }
}

/// Calcule la probabilité de RÉUSSITE COMPLÈTE du pari conseillé.
///
/// [typePari] : libellé EXACT de l'application.
/// [numeros]  : les chevaux EFFECTIVEMENT sélectionnés. Absent, la sélection
///              est lue dans les champs `coupleGagnant` / `tierce` / etc. de
///              [probabilites], c'est-à-dire celle que D4 a examinée.
/// [probabilites] : les probabilités décisionnelles de la course, produites
///              par le producteur UNIQUE. Elles portent la distribution de
///              victoire ET la table de calibration qui va avec.
///
/// Rend TOUJOURS un objet : soit une probabilité, soit un motif nommé.
ReussitePari reussiteCompleteDuPari({
  required String typePari,
  required ProbabilitesDecisionnelles probabilites,
  List<String>? numeros,
}) {
  final String definition = definitionEvenementPourType(typePari);

  // ── 1. La distribution de victoire est-elle disponible ? ─────────────────
  final Map<String, double> distribution = probabilites.distributionVictoire;
  if (!probabilites.disponible || distribution.isEmpty) {
    return ReussitePari(
      typePari: typePari,
      numeros: numeros ?? const <String>[],
      probabilite: null,
      definitionEvenement: definition,
      motifIndisponibilite:
          MotifReussiteIndisponible.distributionIndisponible,
    );
  }

  // ── 2. La sélection effective ────────────────────────────────────────────
  final List<String> selection = numeros ?? _selectionParDefaut(typePari, probabilites);
  final int? profondeur = profondeurSelectionPourType(typePari);
  if (profondeur == null) {
    return ReussitePari(
      typePari: typePari,
      numeros: selection,
      probabilite: null,
      definitionEvenement: definition,
      motifIndisponibilite: MotifReussiteIndisponible.typeNonCouvert,
    );
  }
  if (selection.length < profondeur) {
    return ReussitePari(
      typePari: typePari,
      numeros: selection,
      probabilite: null,
      definitionEvenement: definition,
      motifIndisponibilite: MotifReussiteIndisponible.selectionInexploitable,
    );
  }

  final int nbPartants = distribution.length;
  final bool avecOrdre = typePari == 'Tiercé Ordre';

  // ── 2 bis. ★★ G.67 — L'EFFECTIF RÉGLEMENTAIRE, SOURCE CANONIQUE UNIQUE ────
  //
  //   ⚠️ ANOMALIE 4. `distribution.length` est la longueur de l'UNIVERS
  //      PROBABILISTE, pas l'effectif réglementaire : le règlement PMU compte
  //      les INSCRITS (`nombreDeclaresPartants`, ARB-57), non-partants
  //      compris. La résolution se fait ICI, une seule fois, par la fonction
  //      canonique — jamais en réécrivant la marche « 8 ⇒ 3, sinon 2 ».
  //
  //   `placesPayeesRetenues` est la valeur DÉJÀ résolue par D4 (elle vient de
  //   `course.nombreDeclaresPartants`) ; à défaut on refait la résolution
  //   canonique à partir de l'effectif analysé, qui n'est qu'une BORNE
  //   INFÉRIEURE des inscrits (ARB-57.7).
  final int? placesReglementaires = probabilites.placesPayeesRetenues ??
      placesPayeesReglementaires(
        nbInscrits: probabilites.nbInscritsReglementaires,
        nbPartantsAnalyses: nbPartants,
      );

  //   Les types dont la grandeur dépend EXACTEMENT des PLACES PAYÉES — ceux
  //   que `probabilitesPourPari` calcule avec `nbPremieres: places`. Pour eux,
  //   un effectif réglementaire indéterminé interdit de publier un chiffre :
  //   on ne remplace JAMAIS l'inconnue par le nombre de chevaux analysés.
  //   (Le Couplé Placé n'en fait pas partie : son événement est « les deux
  //   chevaux parmi les TROIS premiers », constant, indépendant de `places`.)
  final bool dependDesPlaces =
      typePari == 'Simple Placé' || typePari == 'Gagnant+Placé';
  if (dependDesPlaces && placesReglementaires == null) {
    return ReussitePari(
      typePari: typePari,
      numeros: selection,
      probabilite: null,
      definitionEvenement: definition,
      motifIndisponibilite:
          MotifReussiteIndisponible.effectifReglementaireIndetermine,
    );
  }

  if (dependDesPlaces && (selection.length != 1 ||
      selection.first != (probabilites.numeroPlace ?? probabilites.numeroGagnant))) {
    return ReussitePari(typePari: typePari, numeros: selection,
        probabilite: null, definitionEvenement: definition,
        motifIndisponibilite: MotifReussiteIndisponible.recalageNonApplicable);
  }

  // ── 3. La probabilité Harville EXACTE de l'événement complet ─────────────
  //
  //   ⚠️ `probabilitesPourPari` est le module du §9 : la convention de
  //      réussite et les N1–N6 n'y sont écrits QU'UNE FOIS. On ne les
  //      réécrit pas ici, on les appelle.
  final ProbabilitesPariIa calcul = probabilitesPourPari(
    typePari: typePari == 'Trio' ? 'Tiercé' : typePari,
    numeros: selection,
    probabilitesVictoireBrutes: distribution,
    nbPartants: nbPartants,
    placesReglementaires: placesReglementaires,
    avecOrdre: avecOrdre,
  );
  if (!calcul.exploitable) {
    return ReussitePari(
      typePari: typePari,
      numeros: selection,
      probabilite: null,
      definitionEvenement: definition,
      motifIndisponibilite: MotifReussiteIndisponible.selectionInexploitable,
    );
  }

  // ── 4. L'événement et SA calibration ─────────────────────────────────────
  //
  //   `h` est la probabilité de l'événement COMPLET, sans recalage. Le
  //   recalage éventuel est celui de CET événement, jamais d'un autre.
  final String? evenement;
  final double h;
  switch (typePari) {
    case 'Simple Gagnant':
      evenement = 'simple_gagnant';
      h = calcul.probabiliteReussitePari;
    case 'Simple Placé':
      evenement = 'simple_place_gp';
      h = calcul.probabiliteReussitePari;
    case 'Gagnant+Placé':
      //   ⚠️ AUCUNE calibration de l'événement COMPLET n'existe. La table ne
      //      porte que `simple_place_gp`, qui mesure le paiement de la
      //      composante Placé SEULE. On refuse donc de publier le paiement
      //      Placé comme la réussite complète — c'est l'interdit littéral du
      //      §5 — et on le publie sous son nom exact.
      evenement = null;
      h = calcul.probabiliteReussitePari;
    case 'Couplé Gagnant':
      evenement = 'couple_gagnant';
      h = calcul.probabiliteReussitePari;
    case 'Couplé Placé':
      evenement = 'couple_place';
      h = calcul.probabiliteReussitePari;
    case 'Tiercé':
    case 'Tiercé Désordre':
    case 'Trio':
      //   L'événement « les 3 chevaux dans les 3 premiers, ordre indifférent »
      //   est exactement celui que g45 a calibré sous la clé `trio_reel`.
      evenement = 'trio_reel';
      h = calcul.probabiliteReussitePari;
    case 'Tiercé Ordre':
      //   L'ordre exact est un SOUS-événement strict de `trio_reel`. Appliquer
      //      le recalage de `trio_reel` à l'ordre exact serait un recalage
      //      d'un autre événement : refusé, donc « Non disponible ».
      evenement = null;
      h = calcul.probabiliteReussitePari;
    case 'Quarté+':
      evenement = null;
      h = calcul.probabiliteReussitePari;
    case 'Quinté+':
      evenement = null;
      h = calcul.probabiliteReussitePari;
    default:
      return ReussitePari(
        typePari: typePari,
        numeros: selection,
        probabilite: null,
        definitionEvenement: definition,
        motifIndisponibilite: MotifReussiteIndisponible.typeNonCouvert,
      );
  }

  // ── 5. Application du recalage de l'événement, s'il existe ───────────────
  if (evenement != null) {
    final estimation = appliquerRecalage(probabilites.table, evenement, h);
    final double? recalifie = evenement == 'simple_place_gp'
        ? placementCoherent(placement: estimation, victoire: distribution[selection.first],
            victoireCalibree: selection.first == probabilites.numeroGagnant
                ? probabilites.probabiliteSimpleGagnant : null)
        : estimation;
    if (recalifie != null) {
      return ReussitePari(
        typePari: typePari,
        numeros: selection,
        probabilite: recalifie,
        definitionEvenement: definition,
        evenementCalibre: evenement,
      );
    }
  }

  // ── 6. Aucun recalage pour l'événement COMPLET : « Non disponible » ──────
  //
  //   On joint la grandeur PARTIELLE quand elle existe, sous son nom exact.
  final (String?, double?) partielle = _grandeurPartielle(
    typePari: typePari,
    probabilites: probabilites,
    selection: selection,
    nbPartants: nbPartants,
    placesReglementaires: placesReglementaires,
  );
  return ReussitePari(
    typePari: typePari,
    numeros: selection,
    probabilite: null,
    definitionEvenement: definition,
    libelleGrandeurPartielle: partielle.$1,
    probabilitePartielle: partielle.$2,
    motifIndisponibilite: evenement == null
        ? MotifReussiteIndisponible.evenementNonCalibre
        : MotifReussiteIndisponible.recalageNonApplicable,
  );
}

/// La sélection que D4 a examinée pour ce type, quand l'appelant n'en fournit
/// pas. Aucune valeur n'est inventée : ces listes viennent du producteur.
List<String> _selectionParDefaut(
  String typePari,
  ProbabilitesDecisionnelles p,
) {
  switch (typePari) {
    case 'Simple Gagnant':
    case 'Simple Placé':
    case 'Gagnant+Placé':
      return p.numeroGagnant == null
          ? const <String>[]
          : <String>[p.numeroGagnant!];
    case 'Couplé Gagnant':
    case 'Couplé Placé':
      return p.coupleGagnant;
    case 'Tiercé':
    case 'Tiercé Ordre':
    case 'Tiercé Désordre':
    case 'Trio':
    case 'Quarté+':
    case 'Quinté+':
      return p.tierce;
    default:
      return const <String>[];
  }
}

/// La grandeur PARTIELLE validée d'un type, avec son nom exact.
///
/// Rend `(null, null)` quand il n'en existe aucune. Ne recopie jamais la
/// probabilité d'un autre pari.
(String?, double?) _grandeurPartielle({
  required String typePari,
  required ProbabilitesDecisionnelles probabilites,
  required List<String> selection,
  required int nbPartants,
  required int? placesReglementaires,
}) {
  final Map<String, double> distribution = probabilites.distributionVictoire;
  if (distribution.isEmpty) return (null, null);

  switch (typePari) {
    case 'Gagnant+Placé':
      //   La seule grandeur que la calibration SP/G+P mesure : le paiement de
      //   la composante Placé. Elle est publiée SOUS CE NOM.
      final ProbabilitesPariIa sp = probabilitesPourPari(
        typePari: 'Simple Placé',
        numeros: selection,
        probabilitesVictoireBrutes: distribution,
        nbPartants: nbPartants,
        placesReglementaires: placesReglementaires,
      );
      if (!sp.exploitable) return (null, null);
      final double? p = placementCoherent(
          victoire: distribution[selection.first],
          victoireCalibree: selection.first == probabilites.numeroGagnant
              ? probabilites.probabiliteSimpleGagnant : null,
          placement: appliquerRecalage(
              probabilites.table, 'simple_place_gp', sp.probabiliteReussitePari));
      return (
        'Paiement de la composante Placé uniquement (calibration SP/G+P)',
        p,
      );
    case 'Quarté+':
      //   La calibration `quarte_plus_critere` mesure le critère de
      //   l'application : au moins 3 des 4 premiers. C'est un événement
      //   PARTIEL du Quarté+ — jamais sa réussite.
      final ProbabilitesPariIa q = probabilitesPourPari(
        typePari: 'Quarté+',
        numeros: selection,
        probabilitesVictoireBrutes: distribution,
        nbPartants: nbPartants,
        placesReglementaires: placesReglementaires,
      );
      if (!q.exploitable) return (null, null);
      final double? p = appliquerRecalage(probabilites.table,
          'quarte_plus_critere', q.probabiliteReussitePronostic);
      return (
        'Critère de l\'application : au moins 3 des 4 premiers '
            '(calibration quarte_plus_critere)',
        p,
      );
    case 'Tiercé':
    case 'Tiercé Ordre':
    case 'Tiercé Désordre':
    case 'Trio':
      //   Pour le Tiercé ORDRE, la calibration `tierce_critere` (≥ 2 des 3)
      //   est publiée comme grandeur partielle : elle est plus large que
      //   l'ordre exact, et son nom le dit.
      if (typePari != 'Tiercé Ordre') return (null, null);
      final ProbabilitesPariIa t = probabilitesPourPari(
        typePari: 'Tiercé',
        numeros: selection,
        probabilitesVictoireBrutes: distribution,
        nbPartants: nbPartants,
        placesReglementaires: placesReglementaires,
      );
      if (!t.exploitable) return (null, null);
      final double? p = appliquerRecalage(
          probabilites.table, 'tierce_critere', t.probabiliteReussitePronostic);
      return (
        'Critère de l\'application : au moins 2 des 3 premiers '
            '(calibration tierce_critere)',
        p,
      );
    default:
      return (null, null);
  }
}

/// Motif D4 correspondant, quand la distribution vient de D4.
///
/// ⚠️ Simple TABLE DE LECTURE : ce module ne décide rien, il traduit le motif
///    déjà porté par `ProbabilitesDecisionnelles` pour qu'un écran puisse
///    l'afficher sans importer l'énumération de D4.
String? libelleMotifDistribution(MotifIndisponibiliteDecision? motif) {
  if (motif == null) return null;
  switch (motif) {
    case MotifIndisponibiliteDecision.champVide:
      return 'champ vide';
    case MotifIndisponibiliteDecision.effectifInsuffisant:
      return 'effectif insuffisant';
    case MotifIndisponibiliteDecision.coteInconnue:
      return 'cote inconnue';
    case MotifIndisponibiliteDecision.horsPerimetreD4:
      return 'hors périmètre D4';
    case MotifIndisponibiliteDecision.distributionIndisponible:
      return 'distribution indisponible';
  }
}
