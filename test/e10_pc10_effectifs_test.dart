// É10 renforcée — PC-10, second temps : EFFECTIFS du ROI.
//
// DÉFAUT REPRODUIT PAR LE CHEMIN DE PRODUCTION. `cotesPmuParNumero` est rempli
// depuis le bloc E_SIMPLE_GAGNANT des rapports (`analyserRapportsPmu`), qui ne
// publie que le GAGNANT. Un favori battu n'a donc aucune « cote » : l'ancien
// code l'écartait du ROI (`if (cote == null) continue`). Seules les courses où
// le favori IA avait gagné entraient dans « Paris ROI », dans les gagnants /
// perdants, dans le taux de réussite et dans le ROI.
//
//   EF-01  ROI/Value : un Simple Gagnant perdu compte comme une mise perdue ;
//   EF-02  ROI/Value : un Simple Placé réussi (favori 2e) reste dans l'effectif ;
//   EF-03  Laboratoire : le favori simulé battu compte dans « Courses ROI »
//          (résultat officiel conservé → moteur officiel) ;
//   EF-04  Laboratoire : même décompte sans résultat officiel conservé
//          (repli sur le dividende Gagnant relevé avec le pronostic).
//
// Captures authentiques : R1C6 du 15/11/2026 (arrivée 9-4-15-10-1, Gagnant
// 7,50 €), R1C1 du 16/11/2026 (arrivée 6-4-13-10-14, Gagnant 7,60 €), R1C4 du
// 17/11/2026 (arrivée 8-1-14-2-7, Gagnant 6,00 €).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/roi_value_models.dart';
import 'package:pronostic_hippique/models/simulation_models.dart';
import 'package:pronostic_hippique/services/arrivee_pmu_ordonnee.dart';
import 'package:pronostic_hippique/services/finance_simulateur_officiel.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/roi_value_service.dart';
import 'package:pronostic_hippique/services/simulation_service.dart';

import 'support/harnais_pmu_officiel.dart';

/// Enregistre le résultat comme le fait la production : arrivée officielle +
/// cotes extraites des rapports par `analyserRapportsPmu`, **et l'effectif
/// réglementaire officiel**.
///
/// ★ RECTIFICATION 14/12/2026 — CAUSE MESURÉE D'EF-02.
///   Ce helper n'alimentait ni `nbParticipantsDeclares` ni l'effectif analysé.
///   Or ARB-57 s'applique désormais dès le premier pronostic (la date de
///   rupture et la borne d'activation ont été supprimées, l'installation
///   repartant neuve). Sans effectif, `verdictPlaceAvecBorneInferieure` rend
///   `indetermine`, et l'indéterminé est — à juste titre — exclu du
///   dénominateur : le pari n'était donc plus compté du tout.
///
///   Ce n'était PAS une régression de la règle, c'était un défaut du témoin :
///   la production transmet `nombreDeclaresPartants` (`ia_memory_service`
///   l.3583, 3776, 7309). Le helper fait désormais de même, avec la valeur
///   authentique lue au programme PMU.
Future<void> enregistrerCommeEnProduction(String date, int r, int c) async {
  final rapports =
      json.decode(rapportsAuthentiques(date, r, c)!) as List<dynamic>;
  final cotes = analyserRapportsPmu(rapports).cotes;
  expect(cotes.length, 1,
      reason: 'témoin : les rapports ne publient que le dividende du gagnant');
  final effectif = courseDuProgramme(date, r, c)!['nombreDeclaresPartants'] as int;
  final ok = await IaMemoryService.instance.enregistrerResultat(
    courseKey: 'R${r}C${c}_$date',
    arriveeReelle: arriveeAuthentique(date, r, c),
    cotesPmuParNumero: cotes,
    nbParticipantsDeclares: effectif,
  );
  expect(ok, isTrue, reason: 'témoin : résultat enregistré');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const delai = Timeout(Duration(seconds: 120));

  test('EF-01 — un Simple Gagnant perdu est une mise perdue, pas un pari absent',
      () async {
    await amorcerMemoireEtDepotVides([
      pronosticEnAttente('R1C6_15112026',
          typePari: 'Simple Gagnant', ordreIA: [9, 4, 15, 10, 1, 11]),
      pronosticEnAttente('R1C1_16112026',
          typePari: 'Simple Gagnant', ordreIA: [4, 6, 13, 10, 14, 8]),
    ]);
    await enregistrerCommeEnProduction('15112026', 1, 6); // favori 9 : 1er
    await enregistrerCommeEnProduction('16112026', 1, 1); // favori 4 : 2e

    final s = RoiValueService.instance.calculerResume(const RoiValueFilters());
    expect(s.nbCourses, 2);
    expect(s.nbParisRoi, 2, reason: 'ancien code : 1 (le pari perdu disparaît)');
    expect(s.gagnants, 1);
    expect(s.perdants, 1, reason: 'ancien code : 0');
    expect(s.tauxReussite, closeTo(50.0, 1e-9), reason: 'ancien code : 100 %');
    expect(s.nbParisChiffrables, 2);
    expect(s.misesChiffrables, 2.0);
    expect(s.retours, closeTo(7.5, 1e-9));
    expect(s.roi, closeTo((7.5 - 2) / 2 * 100, 1e-9),
        reason: 'ancien code : (7,5 − 1)/1 = +650 %');
  }, timeout: delai);

  test('EF-02 — un Simple Placé réussi sans dividende conservé reste compté',
      () async {
    await amorcerMemoireEtDepotVides([
      pronosticEnAttente('R1C4_17112026',
          typePari: 'Simple Placé', ordreIA: [1, 8, 14, 2, 7, 4]),
    ]);
    await enregistrerCommeEnProduction('17112026', 1, 4); // favori 1 : 2e

    final s = RoiValueService.instance.calculerResume(const RoiValueFilters());
    expect(s.nbCourses, 1);
    expect(s.nbParisRoi, 1, reason: 'ancien code : 0 (aucune cote du favori)');
    expect(s.gagnants, 1);
    expect(s.tauxReussite, closeTo(100.0, 1e-9));
    expect(s.roiChiffrable, isFalse,
        reason: 'aucun montant sur cote pour un Simple Placé');
  }, timeout: delai);

  test('EF-03 — Laboratoire : le favori simulé battu compte dans le ROI',
      () async {
    await amorcerMemoireEtDepotVides([
      pronosticEnAttente('R1C6_15112026',
          typePari: 'Simple Gagnant', ordreIA: [9, 4, 15, 10, 1, 11]),
      pronosticEnAttente('R1C1_16112026',
          typePari: 'Simple Gagnant', ordreIA: [4, 6, 13, 10, 14, 8]),
    ]);
    await enregistrerCommeEnProduction('15112026', 1, 6);
    await enregistrerCommeEnProduction('16112026', 1, 1);
    // Le dépôt des résultats officiels est alimenté par la chaîne officielle.
    await sousCapturesAuthentiques(() async {
      for (final k in ['R1C6_15112026', 'R1C1_16112026']) {
        await FinanceSimulateurOfficiel.simulerPari(
            courseKey: k,
            typePari: 'Simple Gagnant',
            numerosJoues: const [1],
            mise: 1);
      }
    });

    // ignore: await_only_futures
    final r = await SimulationService.instance.simuler(const SimulationParams());
    expect(r.apres.nbCourses, 2);
    expect(r.apres.top1, closeTo(50.0, 1e-9));
    expect(r.apres.nbCoursesRoi, 2,
        reason: 'ancien code : 1 (seule la course gagnée a un dividende)');
    expect(r.apres.gainNet, closeTo(7.5 - 2, 1e-9));
    expect(r.apres.roi, closeTo((7.5 - 2) / 2 * 100, 1e-9),
        reason: 'ancien code : +650 %');
  }, timeout: delai);

  test('EF-04 — Laboratoire sans résultat officiel conservé : même décompte',
      () async {
    await amorcerMemoireEtDepotVides([
      pronosticEnAttente('R1C6_15112026',
          typePari: 'Simple Gagnant', ordreIA: [9, 4, 15, 10, 1, 11]),
      pronosticEnAttente('R1C1_16112026',
          typePari: 'Simple Gagnant', ordreIA: [4, 6, 13, 10, 14, 8]),
      pronosticEnAttente('R1C4_17112026',
          typePari: 'Simple Gagnant', ordreIA: [1, 8, 14, 2, 7, 4]),
    ]);
    await enregistrerCommeEnProduction('15112026', 1, 6);
    await enregistrerCommeEnProduction('16112026', 1, 1);
    // Résultat enregistré SANS dividende (voie des alertes et du
    // rafraîchissement) : aucun montant n'est connu pour cette course.
    expect(
        await IaMemoryService.instance.enregistrerResultat(
            courseKey: 'R1C4_17112026',
            arriveeReelle: arriveeAuthentique('17112026', 1, 4)),
        isTrue);

    // ignore: await_only_futures
    final r = await SimulationService.instance.simuler(const SimulationParams());
    expect(r.apres.nbCourses, 3, reason: 'témoin : trois courses simulées');
    expect(r.apres.nbCoursesRoi, 2,
        reason: 'ancien code : 1 ; la course sans dividende relevé reste '
            'hors ROI (ni gain ni perte inventés)');
    expect(r.apres.gainNet, closeTo(7.5 - 2, 1e-9));
  }, timeout: delai);
}
