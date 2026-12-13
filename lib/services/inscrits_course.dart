// ═══════════════════════════════════════════════════════════════════════════
//  Données officielles CONSERVÉES d'une course, en lecture seule — É10.
//
//  Deux sources, dans l'ordre : l'arrivée officielle conservée (L0), puis le
//  résultat officiel conservé par la chaîne financière. Rien n'est déduit de
//  la longueur d'une arrivée ni du nombre de chevaux notés par l'IA.
// ═══════════════════════════════════════════════════════════════════════════

import 'arrivee_officielle_service.dart';
import 'resultat_officiel_repository.dart';

/// Nombre de chevaux INSCRITS connu pour cette course, ou `null`.
int? nbInscritsConnus(String courseKey) {
  final l0 = ArriveeOfficielleService.instance.declares(courseKey);
  if (l0 != null && l0 > 0) return l0;
  final repo = ResultatOfficielRepository.instance;
  if (!repo.estCharge) return null;
  final n = repo.entreePourCourseKey(courseKey)?.statutsPartants?.length;
  return (n != null && n > 0) ? n : null;
}

/// Groupes d'arrivée officiels connus (ex æquo conservés), ou `null`.
List<List<int>>? groupesOfficielsConnus(String courseKey) {
  final l0 = ArriveeOfficielleService.instance.arrivee(courseKey);
  if (l0 != null && l0.isNotEmpty) return l0;
  final repo = ResultatOfficielRepository.instance;
  if (!repo.estCharge) return null;
  final g = repo.entreePourCourseKey(courseKey)?.arriveeGroupes;
  return (g != null && g.isNotEmpty) ? g : null;
}
