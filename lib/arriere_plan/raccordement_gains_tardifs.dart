// ═══════════════════════════════════════════════════════════════════════════
//  LOT 4 — RACCORDEMENT DU RATTRAPAGE DES GAINS TARDIFS AU MOTEUR D'ARRIÈRE-PLAN
// ═══════════════════════════════════════════════════════════════════════════
//
//  OBJET : exécuter UN cycle de `ServiceGainsTardifs` dans le moteur Dart
//  secondaire créé par `HippiqueWorker` — c'est-à-dire application fermée.
//
//  CE QUE CE FICHIER FAIT, ET RIEN DE PLUS
//    • il construit le MÊME service que l'application (ServiceGainsTardifs.creer),
//      donc les MÊMES règles, les MÊMES marqueurs durables, la MÊME coordination ;
//    • il exécute `executerCycle()` UNE fois ;
//    • il rend un rapport de diagnostic à Kotlin.
//
//  CE QU'IL NE FAIT PAS
//    • aucune règle financière : le calcul appartient au moteur B-3, la
//      décision à `deciderGainTardif`, l'écriture à
//      `appliquerVerdictGainPredictionSecurise` ;
//    • aucune planification : c'est `HippiqueWorker` qui décide quand ;
//    • aucune suppression de marqueur, aucun contournement de barrière.
//
//  ⚠️ CE QUI N'EST PAS PROUVÉ ICI : l'exécution réelle sur un appareil (Doze,
//     restrictions constructeur, processus tué). Le rapport porte un champ
//     `etape` et `erreur` pour que cet échec soit VISIBLE — jamais silencieux.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/pmu_provider.dart';
import '../data/connaissances/_adapters/pont_elo.dart';
import '../services/alert_service.dart';
import '../services/service_gains_tardifs.dart';

/// Résultat d'un cycle d'arrière-plan. Tous les champs sont des DIAGNOSTICS.
@immutable
class RapportCycleArrierePlan {
  const RapportCycleArrierePlan({
    required this.etape,
    this.tickets = 0,
    this.detections = 0,
    this.cyclesRefusesParBail = 0,
    this.ecrituresRefuseesObsoletes = 0,
    this.erreur,
  });

  final String etape;
  final int tickets;
  final int detections;
  final int cyclesRefusesParBail;
  final int ecrituresRefuseesObsoletes;
  final String? erreur;

  Map<String, Object?> toJson() => <String, Object?>{
        'etape': etape,
        'tickets': tickets,
        'detections': detections,
        'cyclesRefusesParBail': cyclesRefusesParBail,
        'ecrituresRefuseesObsoletes': ecrituresRefuseesObsoletes,
        if (erreur != null) 'erreur': erreur,
      };
}

/// Exécute UN cycle du rattrapage, hors interface.
///
/// Aucune exception ne remonte : un moteur d'arrière-plan qui lève ne serait
/// journalisé nulle part. L'erreur est RENDUE dans le rapport.
Future<RapportCycleArrierePlan> executerCycleArrierePlan() async {
  try {
    // Les services ont besoin d'un état chargé : les mêmes appels qu'au
    // démarrage de l'application, dans le même ordre utile.
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    // Une restauration interrompue est traitée au démarrage normal.
    // Ne jamais lancer ici une récupération ou une écriture concurrente.
    if (!await PontElo.instance.ouvrir()) {
      return const RapportCycleArrierePlan(etape: 'bloque');
    }
    final depot = PontElo.instance.depotPourSauvegarde;
    if (depot == null || await depot.etatRestaurationSuspendu() != null) {
      return const RapportCycleArrierePlan(etape: 'bloque');
    }
    final PmuProvider pmu = PmuProvider(chargerProgramme: false);
    await pmu.reloadPredictions();

    // `AlertService` porte le réglage « résultats » et la déduplication des
    // notifications : sans son chargement, `activerResultats` reprendrait sa
    // valeur par défaut — donc un utilisateur ayant COUPÉ les résultats
    // recevrait quand même une notification.
    await AlertService.instance.recharger();

    final ServiceGainsTardifs svc = await ServiceGainsTardifs.creer(pmu, confirmerPriseEnChargeNative: true);
    final BilanRattrapage bilan = await svc.executerCycle();
    await pmu.sauvegardeTerminee();

    return RapportCycleArrierePlan(
      etape: svc.ecrasementsEvites > 0 ? 'erreur' : 'termine',
      erreur: svc.ecrasementsEvites > 0
          ? 'Photographie des tickets non vérifiable'
          : null,
      tickets: bilan.tickets.length,
      detections: bilan.detections.length,
      cyclesRefusesParBail: svc.cyclesRefusesParBail,
      ecrituresRefuseesObsoletes: svc.ecrituresRefuseesObsoletes,
    );
  } catch (e) {
    debugPrint('[arriere-plan] cycle en échec : $e');
    return RapportCycleArrierePlan(etape: 'erreur', erreur: e.toString());
  } finally {
    // Le propriétaire natif n'est relâché qu'après réception de ce rapport.
    await AlertService.instance.attendreFinEmissions();
    await PontElo.instance.fermer();
  }
}
