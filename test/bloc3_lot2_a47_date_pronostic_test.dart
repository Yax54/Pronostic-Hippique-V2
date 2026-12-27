// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §4 A47 : AUCUNE DATE ARTIFICIELLE DANS `datePronostic`
//
//  PISTE DEMANDÉE : « ia_memory_service.dart : vérifier que datePronostic ne
//  transporte pas une date artificielle et que ses consommateurs ne
//  confondent pas date de rattachement et heure de départ. »
//
//  DÉFAUT MESURÉ (A47-I1, AVANT correction) :
//    `invaliderEtRecalculer(..., idx < 0)` — pronostic ABSENT de la mémoire —
//    construisait `datePronostic` depuis `course.heureSurDateProgramme`, qui
//    vaut `DateTime(2000,1,1,h,m)` quand `dateStr` est vide.
//    [MESURÉ] heure='13:45', dateStr='' ⇒ datePronostic = 2000-01-01 13:45
//    ⇒ `_purgerVieuxPronostics` le juge « > 90 jours sans résultat » et le
//    SUPPRIME dans la même transaction : `🧹 Purge : 1 pronostics supprimés`.
//    Une connaissance réelle était donc détruite par une date fabriquée.
//
//  LES QUATRE TÉMOINS OBLIGATOIRES DU §4 SONT COUVERTS ICI :
//    1. date valide + heure absente/illisible (I1, I2)
//    2. date impossible (I3)
//    3. départ après minuit (I4)
//    4. conservation historique + absence de suppression injustifiée (I1, I5)
//
//  ⚠️ AUCUN mécanisme IA n'est modifié : ni `_poids`, ni `_seuils`, ni le
//     gradient, ni le TOP 3, ni `analyseJourneeComplete()`. Seule la VALEUR
//     d'un champ de date cesse d'être une sentinelle.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

String _ddmmyyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

List<ZtPartant> _partants() => List.generate(
      6,
      (int i) => ZtPartant(
        numero: '${i + 1}',
        nom: 'CHEVAL ${i + 1}',
        driver: 'DRIVER',
        entraineur: 'ENTRAINEUR',
        proprietaire: 'PROPRIETAIRE',
        gains: '1000',
        record: '1a',
        musique: '1a',
        cote: '5.0',
        ageSexe: 'H5',
        scoreIA: 70.0 - i,
      ),
    );

ScoresCriteres _criteres() => const ScoresCriteres(
      forme: 71,
      gains: 62,
      record: 55,
      cote: 48,
      constance: 60,
      victoires: 66,
      discipline: 58,
    );

ZtCourse _course({required String dateStr, required String heure}) => ZtCourse(
      numCourse: 1,
      anchor: 'R1C1',
      nom: 'PRIX A47 DATE',
      heure: heure,
      distance: '2100',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Cendrée',
      categorie: 'Course D',
      isQuinte: false,
      pronosticZt: const <int>[],
      partants: _partants(),
      dateStr: dateStr,
    );

Future<void> _recalculer({
  required String courseKey,
  required ZtCourse course,
}) async {
  final List<ZtPartant> p = course.partants;
  await IaMemoryService.instance.invaliderEtRecalculer(
    courseKey: courseKey,
    course: course,
    partantsClasses: p,
    scoresCriteres: <String, ScoresCriteres>{
      for (final ZtPartant q in p) q.numero: _criteres()
    },
    confiance: 66.0,
    raisonInvalidation: 'temoin A47',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
  });

  // ── 1 ────────────────────────────────────────────────────────────────────
  test('A47-I1 — CONTRE-ÉPREUVE : `dateStr` vide + heure lisible ⇒ AUCUNE '
      'date artificielle, aucune suppression injustifiée', () async {
    final DateTime maintenant = DateTime.now();
    final String aujourdhui = _ddmmyyyy(maintenant);

    // La course porte une heure mais AUCUNE date de programme.
    final ZtCourse course = _course(dateStr: '', heure: '13:45');

    // La sentinelle existe bien — c'est la source du défaut.
    expect(course.heureSurDateProgramme.year, 2000,
        reason: 'la sentinelle 2000 est bien ce que produisait l\'ancien code');
    expect(course.jourDuProgramme, isNull,
        reason: 'aucune date de programme connue');
    expect(course.instantDepartEtabli, isNull,
        reason: 'aucun instant de départ établi');

    // La clé porte la date du jour : c'est elle, l'autorité d'identité.
    await _recalculer(courseKey: 'R1C1_$aujourdhui', course: course);

    final IaPronostic? pr =
        IaMemoryService.instance.getPronostic('R1C1_$aujourdhui');

    // ignore: avoid_print
    print('[MESURE A47-I1] pronostic=${pr != null} '
        'datePronostic=${pr?.datePronostic} '
        'nb=${IaMemoryService.instance.pronostics.length}');

    expect(pr, isNotNull,
        reason: '★ le pronostic N\'EST PLUS DÉTRUIT par la purge : la date '
            'vient de la clé, pas de la sentinelle');
    expect(pr!.datePronostic.year, isNot(2000),
        reason: '★ aucune date artificielle dans datePronostic');
    expect(pr.datePronostic.year, maintenant.year);
    expect(pr.datePronostic.month, maintenant.month);
    expect(pr.datePronostic.day, maintenant.day,
        reason: '★ la date de rattachement est le jour certain, pas 2000');
  });

  // ── 2 ────────────────────────────────────────────────────────────────────
  test('A47-I2 — CONTRE-ÉPREUVE : date valide + heure ILLISIBLE ⇒ jour '
      'certain conservé, aucune heure prétendue', () async {
    final DateTime maintenant = DateTime.now();
    final String aujourdhui = _ddmmyyyy(maintenant);

    final ZtCourse course = _course(dateStr: aujourdhui, heure: '?');

    await _recalculer(courseKey: 'R1C1_$aujourdhui', course: course);

    final IaPronostic? pr =
        IaMemoryService.instance.getPronostic('R1C1_$aujourdhui');
    expect(pr, isNotNull);
    // ignore: avoid_print
    print('[MESURE A47-I2] datePronostic=${pr!.datePronostic}');

    expect(pr.datePronostic.year, maintenant.year);
    expect(pr.datePronostic.month, maintenant.month);
    expect(pr.datePronostic.day, maintenant.day,
        reason: '★ le jour civil est juste');
    expect(pr.datePronostic.hour, 0,
        reason: '★ et l\'heure n\'est pas prétendue : minuit = jour seul, '
            'aucune heure publiée n\'est inventée');
  });

  // ── 3 ────────────────────────────────────────────────────────────────────
  test('A47-I3 — CONTRE-ÉPREUVE : date IMPOSSIBLE ⇒ aucune fiche créée '
      '(on n\'invente pas une date pour écrire)', () async {
    final ZtCourse course = _course(dateStr: '32022026', heure: '13:45');

    expect(course.jourDuProgramme, isNull);
    expect(course.instantDepartEtabli, isNull);

    await _recalculer(courseKey: 'R1C1_MESURE', course: course);

    // ignore: avoid_print
    print('[MESURE A47-I3] nb=${IaMemoryService.instance.pronostics.length}');

    expect(IaMemoryService.instance.getPronostic('R1C1_MESURE'), isNull,
        reason: '★ « ne rien écrire plutôt que d\'inventer » : la clé ne porte '
            'pas de date et la course n\'en a pas de valide');
  });

  // ── 4 ────────────────────────────────────────────────────────────────────
  test('A47-I4 — TÉMOIN : un départ PUBLIÉ après minuit garde son instant, '
      'et la date reste le jour du programme', () async {
    final DateTime maintenant = DateTime.now();
    final DateTime hier = maintenant.subtract(const Duration(days: 1));
    final String hierStr = _ddmmyyyy(hier);

    final ZtCourse course = _course(dateStr: hierStr, heure: '00:15');

    expect(course.instantDepartEtabli, DateTime(hier.year, hier.month, hier.day, 0, 15),
        reason: '★ un « 00:15 » publié est un instant établi — préservé');

    await _recalculer(courseKey: 'R1C1_$hierStr', course: course);

    final IaPronostic? pr =
        IaMemoryService.instance.getPronostic('R1C1_$hierStr');
    expect(pr, isNotNull);
    // ignore: avoid_print
    print('[MESURE A47-I4] datePronostic=${pr!.datePronostic}');

    expect(pr.datePronostic.day, hier.day,
        reason: '★ la fiche reste rattachée au jour du PROGRAMME');
    expect(pr.datePronostic.hour, 0);
    expect(pr.datePronostic.minute, 15,
        reason: '★ et l\'heure publiée est conservée telle quelle');
  });

  // ── 5 ────────────────────────────────────────────────────────────────────
  test('A47-I5 — TÉMOIN : un pronostic HISTORIQUE (idx >= 0) conserve sa '
      'date d\'origine au caractère près', () async {
    final DateTime maintenant = DateTime.now();
    final String aujourdhui = _ddmmyyyy(maintenant);

    // Première écriture : la fiche existe désormais en mémoire.
    final ZtCourse course = _course(dateStr: aujourdhui, heure: '13:45');
    await _recalculer(courseKey: 'R1C1_$aujourdhui', course: course);
    final DateTime? dateOrigine =
        IaMemoryService.instance.getPronostic('R1C1_$aujourdhui')?.datePronostic;
    expect(dateOrigine, isNotNull);

    // Second recalcul : la date d'origine doit être CONSERVÉE.
    await _recalculer(courseKey: 'R1C1_$aujourdhui', course: course);
    final DateTime? dateApres =
        IaMemoryService.instance.getPronostic('R1C1_$aujourdhui')?.datePronostic;

    // ignore: avoid_print
    print('[MESURE A47-I5] origine=$dateOrigine apres=$dateApres');

    expect(dateApres, dateOrigine,
        reason: '★ un recalcul ne réécrit pas la date d\'origine');
    expect(dateOrigine!.hour, 13);
    expect(dateOrigine.minute, 45);
  });
}
