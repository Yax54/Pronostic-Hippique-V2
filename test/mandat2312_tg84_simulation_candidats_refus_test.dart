// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT 24/12 — TG84 : pistes de simulation (Labo IA) — refus d'écriture
//
//  SITES COUVERTS (classification du 24/12)
//    n°54  lib/services/simulation_candidate_service.dart :: saveCandidate
//    n°55  lib/services/simulation_candidate_service.dart :: deleteCandidate
//    n°56  lib/services/simulation_candidate_service.dart :: clearCandidates
//
//  DÉFAUT : les trois écritures jetaient le booléen du magasin. Un refus
//  (false, SANS exception) laissait l'écran annoncer « ✅ Piste enregistrée »
//  alors que rien n'était persisté, ou faire réapparaître une piste supprimée.
//
//  CORRECTIF : `Future<bool>` + compteur `nbRefuseesStockage` +
//  `derniereErreurEcriture` ; les trois appelants de `simulation_screen.dart`
//  (enregistrement, suppression, « Tout effacer ») consomment le booléen et
//  signalent le refus.
//
//  ⚠️ AUCUN poids IA, aucune formule n'est touché : seule la liste des pistes
//     (clé `simulation_candidates_v1`, 50 max) est concernée.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/simulation_candidate_model.dart';
import 'package:pronostic_hippique/services/simulation_candidate_service.dart';

import 'support/store_refuseur.dart';

const String kCle = 'simulation_candidates_v1';

SimulationCandidate _piste(String id) => SimulationCandidate(
      id: id,
      createdAt: DateTime(2026, 12, 24, 10),
      discipline: 'PLAT',
      label: 'TG84',
      coefficients: const <String, double>{'forme': 1.1},
      top1Avant: 30,
      top1Apres: 32,
      top3Avant: 55,
      top3Apres: 58,
      top5Avant: 70,
      top5Apres: 72,
      roiAvant: 0.9,
      roiApres: 1.0,
      gainNetAvant: 10,
      gainNetApres: 12,
      outsidersAvant: 20,
      outsidersApres: 22,
      scoreConfiance: 60,
      verdict: 'Test',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur();
  });

  test('TG84-a — saveCandidate() sur magasin qui REFUSE : rend false, '
      'la piste n\'est pas sur le disque, le refus est compté', () async {
    store.refuser(<String>[kCle]);
    final svc = SimulationCandidateService();

    // La piste reste en cache du greffon malgré le refus : on simule un
    // redémarrage pour lire le VRAI disque.
    final bool ok = await svc.saveCandidate(_piste('simu_tg84a'));
    simulerRedemarrage();

    final bool surDisque = store.contient(kCle);
    // ignore: avoid_print
    print('[TG84-a] ok=$ok | surDisque=$surDisque | '
        'nbRefus=${svc.nbRefuseesStockage} | '
        'erreur=${svc.derniereErreurEcriture}');

    expect(ok, isFalse);
    expect(surDisque, isFalse);
    expect(svc.nbRefuseesStockage, 1);
    expect(svc.derniereErreurEcriture, isNotNull);
  });

  test('TG84-b — deleteCandidate() sur magasin qui REFUSE : rend false, '
      'la piste survit sur le disque', () async {
    final svc0 = SimulationCandidateService();
    store = installerStoreRefuseur();
    // Deux pistes réellement écrites d'abord.
    expect(await svc0.saveCandidate(_piste('simu_tg84b1')), isTrue);
    expect(await svc0.saveCandidate(_piste('simu_tg84b2')), isTrue);
    store.refuser(<String>[kCle]);

    final svc = SimulationCandidateService();
    final bool ok = await svc.deleteCandidate('simu_tg84b1');
    simulerRedemarrage();

    final int restantes = (await SimulationCandidateService()
            .listCandidates())
        .length;
    // ignore: avoid_print
    print('[TG84-b] ok=$ok | restantesSurDisque=$restantes | '
        'nbRefus=${svc.nbRefuseesStockage}');

    expect(ok, isFalse);
    expect(restantes, 2);
    expect(svc.nbRefuseesStockage, 1);
  });

  test('TG84-c — clearCandidates() sur magasin qui REFUSE : rend false, '
      'les pistes survivent après redémarrage', () async {
    store = installerStoreRefuseur();
    await SimulationCandidateService().saveCandidate(_piste('simu_tg84c'));
    store.refuser(<String>[kCle]);

    final svc = SimulationCandidateService();
    final bool ok = await svc.clearCandidates();
    simulerRedemarrage();

    final int restantes =
        (await SimulationCandidateService().listCandidates()).length;
    // ignore: avoid_print
    print('[TG84-c] ok=$ok | restantesApresRedemarrage=$restantes | '
        'nbRefus=${svc.nbRefuseesStockage}');

    expect(ok, isFalse);
    expect(restantes, 1);
    expect(svc.nbRefuseesStockage, 1);
  });
}
