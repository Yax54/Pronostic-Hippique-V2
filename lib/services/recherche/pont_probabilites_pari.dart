// ═══════════════════════════════════════════════════════════════════════════
//  §9 — RACCORDEMENT DE PRODUCTION : DES SCORES IA AUX PROBABILITÉS DE PARI
//
//  ── RÔLE EXACT ────────────────────────────────────────────────────────────
//
//  Ce fichier est le PONT entre une `ZtCourse` réelle et le module PUR
//  `probabilites_pari_ia.dart`. Il ne calcule lui-même AUCUNE probabilité : il
//  réunit les entrées (distribution de victoire, effectif, rapport officiel,
//  mise) puis délègue. Toute la mathématique reste dans les modules purs, où
//  elle est testée séparément.
//
//  ── CE QUE CE PONT NE FAIT PAS ────────────────────────────────────────────
//
//  · il ne décide d'AUCUN pari : le type est fourni par l'appelant ;
//  · il ne modifie AUCUN seuil, AUCUN poids, AUCUN score ;
//  · il n'invente AUCUN rapport : sans rapport publié, l'espérance est `null`;
//  · il ne lit aucune cote pour en fabriquer un dividende d'un pari complexe
//    (cf. `estimation_best_bet.dart` : la cote Gagnant n'est JAMAIS le rapport
//    d'un Couplé, d'un Tiercé, d'un Quarté+ ni d'un Quinté+).
// ═══════════════════════════════════════════════════════════════════════════

import '../../models/zt_models.dart';
import 'calibration_probabilites.dart';
import 'probabilites_pari_ia.dart';
import 'probabilites_paris_complexes.dart';

/// Distribution de victoire d'une course, calculée à partir des scores IA.
///
/// ⚠️ DEUX ÉCHELLES EXISTENT DANS LE DÉPÔT, ET ELLES NE SE MÉLANGENT PAS :
///    · [kBetaMesure20261216] pour les scores AFFICHÉS (`scoreIA`) — c'est
///      celle employée ici, car `ZtPartant.scoreIA` est un score affiché ;
///    · [kBetaScoreBrut20261216] pour les scores BRUTS.
///    Utiliser le β du brut sur une échelle affichée produirait un Softmax
///    dont la température ne correspond à aucune mesure.
///
/// Rend une table VIDE si la course n'a aucun partant : jamais une
/// distribution uniforme inventée sur un champ inexistant.
Map<String, double> distributionVictoireDepuisScores(
  ZtCourse course, {
  double beta = kBetaMesure20261216,
}) {
  final Map<String, double> scores = <String, double>{
    for (final ZtPartant p in course.partants)
      if (!p.estHorsCourse) p.numero: p.scoreIA,
  };
  if (scores.isEmpty) return const <String, double>{};
  return probabilitesVictoireEchelle(scores, beta: beta);
}

/// Les [n] premiers numéros du classement IA — la sélection que l'application
/// engage réellement sur un pari à n chevaux.
///
/// ⚠️ On lit `partantsParRangIA` (le classement de l'application) et NON un
///    tri par cote : la sélection doit être celle que l'IA propose, sinon le
///    pari dont on mesure la probabilité n'est pas celui qui est conseillé.
List<String> selectionIA(ZtCourse course, int n) {
  if (n <= 0) return const <String>[];
  return course.partantsParRangIA
      .where((ZtPartant p) => !p.estHorsCourse)
      .take(n)
      .map((ZtPartant p) => p.numero)
      .toList();
}

/// Profondeur officielle d'un type de pari, ou `null` si le type n'a pas de
/// profondeur définie.
int? profondeurPourTypePari(String typePari) {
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
      return 3;
    case 'Quarté+':
      return 4;
    case 'Quinté+':
      return 5;
    default:
      return null;
  }
}

/// Le ticket demande-t-il l'ordre EXACT pour ce libellé ?
///
/// ⚠️ Seuls les libellés qui le disent explicitement sont dans l'ordre. Un
///    « Tiercé » nu est joué en DÉSORDRE : c'est la convention du dépôt
///    (`referentiel_paris_pmu.dart`, `ordreImposeALaSaisie`), et l'inverser
///    changerait la nature du pari mesuré.
bool ordreImposePourTypePari(String typePari) =>
    typePari == 'Tiercé Ordre';

/// Règle de l'opérateur pour un COUPLÉ.
///
/// ⚠️ Le PMU ne publie qu'UN rapport de Couplé : l'ordre exact y est donc
///    inclus dans le désordre. Déclarer cette règle une seule fois, ici, rend
///    impossible qu'un appelant en choisisse une autre par inadvertance.
const RegleOrdrePmu kRegleOrdreCouplePmu = RegleOrdrePmu.ordreInclus;

/// Calcule les quatre probabilités du §9 pour un TYPE DE PARI donné sur une
/// course réelle, en engageant les [profondeurPourTypePari] premiers du
/// classement IA.
///
/// [typePari]        : libellé exact de l'application.
/// [rapportOfficiel] : rapport publié pour CETTE catégorie, s'il existe.
/// [miseUnitaire]    : mise d'une combinaison.
/// [beta]            : température du Softmax (par défaut la β mesurée sur
///                     l'échelle affichée).
ProbabilitesPariIa probabilitesDuPariConseille({
  required ZtCourse course,
  required String typePari,
  double? rapportOfficiel,
  double? miseUnitaire,
  double beta = kBetaMesure20261216,
}) {
  final int? profondeur = profondeurPourTypePari(typePari);
  if (profondeur == null) {
    return ProbabilitesPariIa.inexploitable(
      typePari: typePari,
      numeros: const <String>[],
      motif: 'type de pari sans profondeur définie',
    );
  }
  final List<String> numeros = selectionIA(course, profondeur);
  if (numeros.length < profondeur) {
    return ProbabilitesPariIa.inexploitable(
      typePari: typePari,
      numeros: numeros,
      motif: 'sélection incomplète : ${numeros.length} cheval(s) pour '
          '$profondeur demandé(s)',
    );
  }
  return probabilitesPourPari(
    typePari: typePari,
    numeros: numeros,
    probabilitesVictoireBrutes:
        distributionVictoireDepuisScores(course, beta: beta),
    nbPartants: course.partants.where((ZtPartant p) => !p.estHorsCourse).length,
    avecOrdre: ordreImposePourTypePari(typePari),
    rapportOfficiel: rapportOfficiel,
    miseUnitaire: miseUnitaire,
    // ⚠️ Le PMU publie UN rapport de désordre pour les Couplés : l'ordre
    //    exact y est donc inclus, et jamais payé deux fois.
    regleOrdre: kRegleOrdreCouplePmu,
  );
}
