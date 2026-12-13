// ═══════════════════════════════════════════════════════════════════════════
//  VARIANTE ISOLÉE — « bon conseil » d'un pari Placé selon le règlement
//  É10 renforcée. NON BRANCHÉE SUR L'APPRENTISSAGE.
//
//  CONSTAT (mesuré, `test/e10_place_memoire_ia_test.dart`)
//  `IaMemoryService._estBonConseilParType` (fichier protégé, NON modifié)
//  compte un « Simple Placé » et un « Gagnant+Placé » comme réussis dès que le
//  favori IA est dans les TROIS premiers, quel que soit le nombre d'inscrits.
//  Le règlement ne paie que DEUX places de 4 à 7 inscrits. Un favori 3e dans un
//  champ de 5 à 7 chevaux est donc compté réussi alors que le PMU ne le paie
//  pas.
//
//  CE QUE CONTIENT CE FICHIER
//    • la même décision, rendue selon le règlement, par la règle déjà
//      centralisée dans `verdict_simple_place.dart` ;
//    • une MESURE en lecture seule de l'écart entre les deux règles.
//
//  CE QUE CE FICHIER NE FAIT PAS
//    • il n'est appelé par aucun chemin d'apprentissage, de statistique, de
//      calendrier ni de verdict ;
//    • il n'écrit rien, ne recalcule aucun pronostic, ne touche à aucun seuil ;
//    • il ne décide pas des remboursements (moteur officiel).
//  Le brancher à la place de la règle historique changerait les statistiques
//  par type, la série, le calendrier, l'ajustement des seuils et le Δ3 des
//  poids d'indices : c'est une décision de l'utilisateur (voir ARB-57).
// ═══════════════════════════════════════════════════════════════════════════

import 'arrivee_officielle_service.dart';
import 'ia_memory_models.dart';
import 'ia_memory_service.dart';
import 'resultat_officiel_repository.dart';
import 'verdict_simple_place.dart';

/// Types de pari dont la réussite dépend d'une place payée au Simple Placé.
const Set<String> kTypesPariPlace = <String>{'Simple Placé', 'Gagnant+Placé'};

/// Nombre de chevaux INSCRITS connu pour cette course, ou `null`.
///
/// Sources, dans l'ordre : `nombreDeclaresPartants` conservé avec l'arrivée
/// officielle (L0), puis le nombre de participants du résultat officiel
/// conservé. Aucune valeur n'est déduite de la longueur de l'arrivée ni du
/// nombre de chevaux notés par l'IA (les non-partants en sont absents).
int? nbInscritsConnus(String courseKey) {
  final l0 = ArriveeOfficielleService.instance.declares(courseKey);
  if (l0 != null && l0 > 0) return l0;
  final repo = ResultatOfficielRepository.instance;
  if (!repo.estCharge) return null;
  final n = repo.entreePourCourseKey(courseKey)?.statutsPartants?.length;
  return (n != null && n > 0) ? n : null;
}

/// Le favori IA est-il classé à une place PAYÉE au Simple Placé ?
///
/// `null` quand la question n'a pas de réponse : type non concerné, résultat
/// absent, favori illisible, ou nombre d'inscrits inconnu. `null` n'est jamais
/// converti en échec.
bool? estBonConseilPlaceReglementaire(
  IaPronostic p,
  String typePari, {
  required int? nbInscrits,
  List<List<int>>? groupes,
}) {
  if (!kTypesPariPlace.contains(typePari)) return null;
  final arrivee = p.arriveeReelle;
  final favori = int.tryParse(p.favoriIA ?? '');
  if (arrivee == null || arrivee.isEmpty || favori == null) return null;
  if (nbInscrits == null || nbInscrits <= 0) return null;
  return estClassePlaceSimplePlace(
    numero: favori,
    arrivee: arrivee,
    groupes: groupes,
    nbInscrits: nbInscrits,
  );
}

/// Résultat de la mesure d'écart entre la règle historique et le règlement.
class EcartPlaceMemoireIa {
  /// Pronostics Simple Placé / Gagnant+Placé résolus examinés.
  final int nbExamines;

  /// Comptés réussis par la règle historique (rang ≤ 3).
  final int nbBonsHistorique;

  /// Classés à une place payée selon le règlement (parmi les vérifiables).
  final int nbBonsReglement;

  /// Nombre d'inscrits inconnu : aucune comparaison possible.
  final int nbNonVerifiables;

  /// Clés des courses comptées réussies alors que la place n'est pas payée.
  final List<String> reussisNonPayes;

  const EcartPlaceMemoireIa({
    required this.nbExamines,
    required this.nbBonsHistorique,
    required this.nbBonsReglement,
    required this.nbNonVerifiables,
    required this.reussisNonPayes,
  });
}

/// Mesure, en LECTURE SEULE, l'écart entre les deux règles sur [pronostics].
EcartPlaceMemoireIa mesurerEcartPlaceMemoireIa(
    Iterable<IaPronostic> pronostics) {
  var examines = 0, bonsHist = 0, bonsRegl = 0, inconnus = 0;
  final divergents = <String>[];
  for (final p in pronostics) {
    final type = p.typePariConseille ?? '';
    if (!p.resultatsReels || !kTypesPariPlace.contains(type)) continue;
    examines++;
    final hist = IaMemoryService.instance.estBonConseil(p, type);
    if (hist) bonsHist++;
    final regl = estBonConseilPlaceReglementaire(
      p,
      type,
      nbInscrits: nbInscritsConnus(p.courseKey),
      groupes: ArriveeOfficielleService.instance.arrivee(p.courseKey),
    );
    if (regl == null) {
      inconnus++;
      continue;
    }
    if (regl) bonsRegl++;
    if (hist && !regl) divergents.add(p.courseKey);
  }
  return EcartPlaceMemoireIa(
    nbExamines: examines,
    nbBonsHistorique: bonsHist,
    nbBonsReglement: bonsRegl,
    nbNonVerifiables: inconnus,
    reussisNonPayes: List<String>.unmodifiable(divergents),
  );
}
