// ═══════════════════════════════════════════════════════════════════════════
//  RÉFÉRENCE EXPÉRIMENTALE HISTORIQUE — « bon conseil » d'un pari Placé
//  É10 renforcée. ISOLÉE DU CHEMIN DE PRODUCTION.
//
//  ── ÉTAT APRÈS ARB-57 (14/12/2026) ───────────────────────────────────────
//  La PRODUCTION applique désormais, et uniquement, le verdict RÉGLEMENTAIRE :
//  `IaMemoryService._estBonConseilParType` route vers
//  `verdictPlaceAvecBorneInferieure`. Il n'existe donc plus qu'UNE règle en
//  production, appliquée dès le premier pronostic d'une installation neuve.
//
//  CE FICHIER CONSERVE LA RÈGLE HISTORIQUE, FIGÉE, COMME RÉFÉRENCE
//  SCIENTIFIQUE. Décision explicite de l'utilisateur (option B) : cela permet
//  de continuer à mesurer l'écart que la correction a supprimé, sans jamais
//  réintroduire un second chemin de calcul en production.
//
//  ⚠️ LA RÈGLE HISTORIQUE EST DÉSORMAIS DÉFINIE ICI, EN DUR (`rang <= 3`).
//     Elle n'est PLUS obtenue en appelant `IaMemoryService.estBonConseil` :
//     cette méthode applique maintenant la règle réglementaire, et l'appeler
//     pour représenter « l'ancienne méthode » aurait comparé la règle à
//     elle-même — un écart nul par construction, donc une mesure vidée de son
//     sens. La référence est donc figée localement, explicitement, et n'a
//     aucun effet sur les verdicts, les recommandations ni l'apprentissage.
//
//  CE QUE CE FICHIER NE FAIT PAS
//    • il n'est appelé par aucun chemin d'apprentissage, de statistique, de
//      calendrier ni de verdict de production ;
//    • il n'écrit rien, ne recalcule aucun pronostic, ne touche à aucun seuil ;
//    • il ne décide pas des remboursements (moteur officiel).
// ═══════════════════════════════════════════════════════════════════════════

import 'arrivee_officielle_service.dart';
import 'ia_memory_models.dart';
import 'inscrits_course.dart';
import 'verdict_simple_place.dart';

export 'inscrits_course.dart' show nbInscritsConnus;

/// Types de pari dont la réussite dépend d'une place payée au Simple Placé.
const Set<String> kTypesPariPlace = <String>{'Simple Placé', 'Gagnant+Placé'};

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

/// ★ RÉFÉRENCE HISTORIQUE FIGÉE — règle `rang <= 3`, EN DUR.
///
/// C'est la règle qui était en production AVANT ARB-57. Elle est reproduite
/// ici à l'identique et **délibérément**, pour que la mesure d'écart reste
/// possible maintenant que la production applique le règlement.
///
/// ⚠️ Cette fonction n'est appelée par AUCUN chemin de production. Elle
///    n'existe que pour [mesurerEcartPlaceMemoireIa].
///
/// `null` quand le type n'est pas un pari « placé » ou quand le résultat
/// manque : la référence historique n'a rien à dire dans ces cas.
bool? bonConseilPlaceReferenceHistorique(IaPronostic p, String typePari) {
  if (!kTypesPariPlace.contains(typePari)) return null;
  if (!p.resultatsReels) return null;
  final rang = p.rangFavoriIaDansArrivee;
  return rang != null && rang <= 3;
}

/// Mesure, en LECTURE SEULE, l'écart entre la RÉFÉRENCE HISTORIQUE figée
/// (`rang <= 3`, ci-dessus) et le verdict RÉGLEMENTAIRE.
EcartPlaceMemoireIa mesurerEcartPlaceMemoireIa(
    Iterable<IaPronostic> pronostics) {
  var examines = 0, bonsHist = 0, bonsRegl = 0, inconnus = 0;
  final divergents = <String>[];
  for (final p in pronostics) {
    final type = p.typePariConseille ?? '';
    if (!p.resultatsReels || !kTypesPariPlace.contains(type)) continue;
    examines++;
    // ★ Référence HISTORIQUE FIGÉE, pas `IaMemoryService.estBonConseil` :
    //   la production appliquant désormais le règlement, l'appeler ici
    //   comparerait la règle à elle-même (écart nul par construction).
    final hist = bonConseilPlaceReferenceHistorique(p, type) ?? false;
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
