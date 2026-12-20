// ═══════════════════════════════════════════════════════════════════════════
//  G.69 — ANOMALIE 6 : LA GÉNÉRATION DE DONNÉES, TELLE QUE LE DÉCLENCHEMENT
//         DE RECALIBRATION LA LIT
//
//  ── LE DÉFAUT MESURÉ QUE CE MODULE FERME ─────────────────────────────────
//
//  La barrière de réinitialisation n'était consultée qu'AVANT le lancement du
//  calcul (`resetEnCours()`). Or `resetEnCours` est une barrière TEMPORAIRE :
//  elle retombe quand la réinitialisation se termine. Un calcul commencé avant
//  une réinitialisation, et terminé après sa fermeture, ne voyait donc AUCUNE
//  barrière — et persistait un résultat calculé sur un état ABOLI.
//
//  `DataRefreshService.generationCache` est le verrou DÉFINITIF : il ne
//  redescend jamais. Comparer sa valeur avant et après le calcul détecte donc
//  une réinitialisation survenue PENDANT le travail, même si la barrière
//  temporaire s'est déjà refermée.
//
//  ── POURQUOI UN MODULE SÉPARÉ ─────────────────────────────────────────────
//
//  Le gestionnaire de déclenchement (`declenchement_recalibration_production
//  .dart`) est délibérément LÉGER : il ne connaît ni le moteur, ni les services
//  de données. Il reçoit une fonction déjà liée (`generation`), exactement
//  comme il reçoit `executer`. Ce module-ci est le propriétaire légitime de
//  cette liaison : c'est lui qui sait QUELLE génération fait foi.
//
//  ⚠️ Ce module n'importe AUCUN module de recherche : ni
//     `recalibration_dynamique.dart`, ni `calibration_probabilites.dart`.
//     La garde R-13.1 (liste EXACTE des cinq importateurs du moteur) reste
//     donc intacte.
//
//  ⚠️ Lecture PURE : aucune écriture, aucune horloge, aucune décision.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'coordination_restauration.dart';
import 'data_refresh_service.dart';
import 'ia_memory_service.dart';

/// L'identifiant OPAQUE de la génération de données courante.
///
/// Il combine les TROIS verrous définitifs qui existent déjà dans le projet —
/// aucun mécanisme nouveau n'est introduit :
///
///   · `DataRefreshService.generationCache` : incrémenté par une
///     réinitialisation complète (il encadre la boucle d'effacement) ;
///   · `IaMemoryService.generationCache`        : incrémenté par la
///     réinitialisation de la mémoire IA ;
///   · `CoordinationRestauration.generationPeriode` : incrémenté à CHAQUE
///     ouverture de période critique, donc à chaque restauration.
///
/// ⚠️ Aucun de ces trois compteurs ne redescend jamais. Une valeur différente
///    entre deux lectures signifie donc, sans ambiguïté possible, qu'un état
///    a été aboli ou remplacé entre les deux.
String generationDonneesRecalibration() {
  final int generationRefresh = DataRefreshService.instance.generationCache;
  final int generationMemoire = IaMemoryService.instance.generationCache;
  final int generationRestauration =
      CoordinationRestauration.instance.generationPeriode;
  return '$generationRefresh:$generationMemoire:$generationRestauration';
}
