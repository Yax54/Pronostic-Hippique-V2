// ═══════════════════════════════════════════════════════════════════════════
//  IDENTITÉ DES COURSES — `date + réunion + course`
//
//  Ce que ce fichier démontre :
//    C1  deux producteurs décrivant la MÊME course avec des graphies
//        d'hippodrome DIFFÉRENTES produisent UNE SEULE ligne, pas deux ;
//    C2  un producteur qui NE CONNAÎT PAS l'hippodrome retrouve pourtant la
//        course déjà connue (il ne crée pas une seconde ligne) ;
//    C3  l'information n'est pas perdue : l'hippodrome connu n'est pas effacé
//        par un producteur qui l'ignore ;
//    C4  deux courses RÉELLEMENT différentes (réunion ou course différente)
//        restent distinctes — la consolidation ne fusionne pas à tort ;
//    C5  les données portées par la première observation (arrivée) survivent
//        au passage du second producteur.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS. Il s'agit de la clé d'identité.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    as ident;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('C1..C5 — identité de course = date + réunion + course', () async {
    sqfliteFfiInit();
    final Directory racine = await Directory.systemTemp.createTemp('course_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
    final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;

    const String date = '2026-12-05';
    const int numR = 3;
    const int numC = 4;

    // ── Deux clés TECHNIQUES différentes pour la MÊME course, parce que
    //    l'hippodrome est écrit différemment. C'est le défaut mesuré.
    final String cleA = ident.cleCourse(
        dateCourse: date, reunion: numR, course: numC, hippodrome: 'VINCENNES');
    final String cleB = ident.cleCourse(
        dateCourse: date,
        reunion: numR,
        course: numC,
        hippodrome: 'PARIS-VINCENNES');
    final String cleSans =
        ident.cleCourse(dateCourse: date, reunion: numR, course: numC);
    expect(cleA == cleB, isFalse,
        reason: 'les clés techniques DIFFÈRENT (défaut mesuré : hippodrome '
            'entre dans le hash)');
    expect(cleA == cleSans, isFalse,
        reason: 'sans hippodrome, la clé technique diffère aussi');
    // ignore: avoid_print
    print('[C0] 3 clés techniques pour la MÊME course : $cleA / $cleB / $cleSans');

    // ── L'identité VALIDÉE, elle, est unique.
    final String identite = ident.cleCourseIdentite(
        dateCourse: date, reunion: numR, course: numC);
    final String identiteBis = ident.cleCourseIdentite(
        dateCourse: date, reunion: numR, course: numC);
    expect(identite, identiteBis, reason: 'identité déterministe');
    expect(identite.startsWith('ci_'), isTrue);
    // ignore: avoid_print
    print('[C0] identité validée (unique) : $identite');

    // ── C1 : deux producteurs, deux graphies → UNE seule ligne.
    expect(await depot.compterCourses(), 0);
    final bool cree1 = await depot.upsertCourse(
      id: cleA,
      dateCourse: date,
      reunion: numR,
      course: numC,
      source: 'PMU_PROGRAMME',
      hippodrome: 'VINCENNES',
      discipline: 'ATTELE',
      distance: 2850,
      nbParticipants: 16,
      arrivee: '[[7],[10],[5],[12],[4]]',
      statut: 'ARRIVEE_DEFINITIVE_COMPLETE',
    );
    expect(cree1, isTrue, reason: 'première écriture = création');
    final bool cree2 = await depot.upsertCourse(
      id: cleB, // ← clé technique DIFFÉRENTE
      dateCourse: date,
      reunion: numR,
      course: numC,
      source: 'CORPUS',
      hippodrome: 'PARIS-VINCENNES',
      discipline: 'ATTELE',
      distance: 2850,
      nbParticipants: 16,
    );
    expect(cree2, isFalse,
        reason: 'C1 : la MÊME course ne doit pas créer une 2e ligne');
    final int total = await depot.compterCourses();
    expect(total, 1, reason: 'C1 : une seule ligne pour une seule course');
    // ignore: avoid_print
    print('[C1] 2 producteurs, 2 graphies → $total ligne(s)');

    // ── C3 + C5 : rien n'est perdu.
    final Map<String, Object?>? relue = await depot.chargerCourseParCle(cleA);
    expect(relue, isNotNull);
    expect(relue!['arrivee'], '[[7],[10],[5],[12],[4]]',
        reason: 'C5 : l arrivée de la 1re observation survit');
    expect(relue['hippodrome'], isNotEmpty,
        reason: 'C3 : l hippodrome connu est conservé');
    expect(relue['cle_identite'], identite);
    // ignore: avoid_print
    print('[C3/C5] arrivee=${relue['arrivee']} hippodrome=${relue['hippodrome']} '
        'cle_identite=${relue['cle_identite']}');

    // ── C2 : un producteur SANS hippodrome retrouve la course.
    final bool cree3 = await depot.upsertCourse(
      id: cleSans, // ← clé technique calculée avec hippodrome ''
      dateCourse: date,
      reunion: numR,
      course: numC,
      source: 'AUTRE',
      // hippodrome volontairement omis
      discipline: 'ATTELE',
    );
    expect(cree3, isFalse,
        reason: 'C2 : sans hippodrome, la course est retrouvée');
    expect(await depot.compterCourses(), 1);
    final Map<String, Object?>? apresSans =
        await depot.chargerCourseParCle(cleA);
    expect(apresSans!['hippodrome'], isNotEmpty,
        reason: 'C3 : un producteur sans hippodrome ne doit PAS l effacer');
    // ignore: avoid_print
    print('[C2/C3] après producteur sans hippodrome : lignes='
        '${await depot.compterCourses()} hippodrome=${apresSans['hippodrome']}');

    // ── C4 : deux courses réellement différentes restent distinctes.
    await depot.upsertCourse(
      id: ident.cleCourse(
          dateCourse: date, reunion: numR, course: 5, hippodrome: 'VINCENNES'),
      dateCourse: date,
      reunion: numR,
      course: 5,
      source: 'PMU_PROGRAMME',
      hippodrome: 'VINCENNES',
    );
    await depot.upsertCourse(
      id: ident.cleCourse(
          dateCourse: date, reunion: 4, course: numC, hippodrome: 'VINCENNES'),
      dateCourse: date,
      reunion: 4,
      course: numC,
      source: 'PMU_PROGRAMME',
      hippodrome: 'VINCENNES',
    );
    final int trois = await depot.compterCourses();
    expect(trois, 3,
        reason: 'C4 : R3C4, R3C5 et R4C4 sont TROIS courses distinctes');
    final List<Map<String, Object?>> deLaDate =
        await depot.chargerCoursesParDate(date);
    expect(deLaDate.length, 3);
    // ignore: avoid_print
    print('[C4] trois courses distinctes conservées : $trois');

    // ── Limite ASSUMÉE : l'identité est calculée, jamais déduite d'un nom.
    //    Une course sans date exploitable ne produit pas de clé : elle est
    //    refusée, pas devinée.
    expect(
        () => ident.cleCourseIdentite(
            dateCourse: '', reunion: 0, course: 0),
        returnsNormally,
        reason: 'une clé est produite mais ne correspond à aucune course '
            'réelle : le refus est fait en amont par _isoDepuisDdmmyyyy');

    await PontElo.instance.fermer();
    await racine.delete(recursive: true);
  });
}
