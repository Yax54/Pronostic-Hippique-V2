// É10 renforcée — NA-19 : outsiders et barème de mise.
//
//   OU-01  un cheval SANS cote n'est pas un outsider (la sentinelle 99 de
//          `coteDecimale` passait le seuil « cote ≥ 8 » et recevait le
//          maximum de points de cote) ;
//   OU-02  un cheval hors course n'est pas proposé ;
//   OU-03  un vrai outsider (ELO, cote, musique) reste détecté, avec les mêmes
//          points qu'avant ;
//   OU-04  garde de source : plus aucune affirmation de rentabilité non
//          mesurée, ni dans le service ni à l'écran ;
//   MS-01  le barème de mise n'est plus présenté comme une « confiance » en
//          pourcentage ; ses valeurs sont inchangées.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/outsider_service.dart';

ZtPartant partant(
  String numero, {
  required String cote,
  double elo = 1800,
  String musique = '1a2a3a1a2a4a',
  String statut = 'PARTANT',
}) =>
    ZtPartant(
      numero: numero,
      nom: 'CHEVAL $numero',
      driver: '',
      entraineur: '',
      proprietaire: '',
      gains: '',
      record: '',
      musique: musique,
      cote: cote,
      ageSexe: '',
      statutPmu: statut,
      eloRating: elo,
    );

ZtCourse course(List<ZtPartant> partants) => ZtCourse(
      numCourse: 1,
      anchor: '',
      nom: 'PRIX TEST',
      heure: '13h50',
      distance: '2100',
      prix: '',
      type: 'Attelé',
      piste: '',
      categorie: '',
      isQuinte: false,
      pronosticZt: const [],
      partants: partants,
    );

String code(String source) => source
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  test('OU-01 — un cheval sans cote n\'est pas un outsider', () {
    final c = course([
      partant('1', cote: ''), // cote absente → coteDecimale = 99 (sentinelle)
      partant('2', cote: 'abc'), // cote illisible
    ]);
    expect(c.partants.first.coteDecimale, 99.0);
    final r = OutsiderService.instance.detecterDansCourse(c);
    expect(r, isEmpty,
        reason: 'une cote absente n\'est pas une cote de 99 contre 1');
  });

  test('OU-02 — un cheval hors course n\'est pas proposé', () {
    final c = course([
      partant('1', cote: '12.0', statut: 'NON_PARTANT'),
    ]);
    expect(OutsiderService.instance.detecterDansCourse(c), isEmpty);
  });

  test('OU-03 — un vrai outsider reste détecté, points inchangés', () {
    // ELO 1800 → (200/400) × 40 = 20 ; cote 14 → (6/12) × 30 = 15 ;
    // musique 1a2a3a1a2a4a → 5 top 3 sur 6 = 0,8333 → plafonné à 30.
    final c = course([
      partant('1', cote: '14.0'),
      partant('2', cote: '3.0'), // favori : sous le seuil de cote
      partant('3', cote: '14.0', elo: 1500), // ELO sous le seuil
    ]);
    final r = OutsiderService.instance.detecterDansCourse(c);
    expect(r.length, 1);
    expect(r.single.nomCheval, 'CHEVAL 1');
    expect(r.single.coteMoyenne, 14.0);
    expect(r.single.nbCourses, 6);
    expect(r.single.tauxTop3, closeTo(5 / 6, 1e-12));
    expect(r.single.scoreOpportunite, closeTo(65.0, 1e-9));
  });

  test('OU-04 — aucune affirmation de rentabilité non mesurée', () {
    final service = File('lib/services/outsider_service.dart').readAsStringSync();
    final ecran = File('lib/screens/course_detail_screen.dart').readAsStringSync();
    expect(service.contains('les plus rentables'), isFalse);
    expect(service.contains('compense largement'), isFalse);
    expect(code(ecran).contains('les plus rentables'), isFalse);
    expect(code(ecran).contains('sous-estime systématiquement'), isFalse);
    expect(code(ecran).contains('rentabilité n\\\'a pas été mesurée') ||
            code(ecran).contains('rentabilité n\'a pas été mesurée'),
        isTrue);
  });

  test('MS-01 — le barème de mise ne se présente plus comme une probabilité',
      () {
    final onglet = code(File('lib/widgets/profile/profile_progression_tab.dart')
        .readAsStringSync());
    for (final ancien in [
      'Confiance < 60%',
      'Confiance 60–75%',
      'Confiance 75–88%',
      'Confiance ≥ 88%',
    ]) {
      expect(onglet.contains(ancien), isFalse, reason: ancien);
    }
    expect(onglet.contains('Score IA ≥ 88'), isTrue);
    expect(onglet.contains('n\\\'est pas une probabilité de gain') ||
            onglet.contains('n\'est pas une probabilité de gain'),
        isTrue);
  });
}
