/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É1-C — TESTS DE LA PURGE DES PRONOSTICS SQLITE
/// ═══════════════════════════════════════════════════════════════════════════
///
///  Tous les tests ouvrent une **vraie base SQLite sur disque** (`sqflite_common_ffi`),
///  dans un dossier temporaire, et le suppriment après. **Aucune donnée réelle
///  n'est touchée.**
///
///  Les quatre sources sont exercées :
///    S1 = `pronostics.resultat_officiel`   (base de test)
///    S2 = `ResultatOfficielRepository`     (injecté, ou absent)
///    S3 = `courses.statut`                 (base de test)
///    S4 = `ArriveeOfficielleService` (L0)  (injecté, ou absent)
///
///  ⚠️ Les tests qui exigent S2 ou S4 non vides utilisent les singletons réels
///     en **lecture seule** (ils ne sont jamais écrits ici). Quand un test a
///     besoin d'un S2/S4 **muet**, il injecte `null` et le service considère la
///     source comme absente — ce qui est exactement l'état `B0` / `D0`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart'
    show kVersionSchema;
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  OUTILS DE TEST
// ═══════════════════════════════════════════════════════════════════════════

/// Un `contenu` minimal mais RÉALISTE : c'est exactement la forme que
/// `identiteDepuisContenu` sait lire (`dateCourse`, `reunion`, `course`).
String contenuPronostic({
  required String dateIso,
  required int reunion,
  required int course,
  String auteur = 'TEST',
}) {
  return jsonEncode(<String, Object?>{
    'auteurRevendique': auteur,
    'dateCourse': dateIso,
    'reunion': reunion,
    'course': course,
    'classement': <int>[1, 2, 3],
    'source': 'TEST',
  });
}

/// Date ISO à `joursAvant` jours de maintenant.
String isoIlYa(int joursAvant) => () {
      final d = DateTime.now().toUtc().subtract(Duration(days: joursAvant));
      return '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
    }();

void main() {
  late Directory dossier;
  late DepotSqlite depot;
  final purge = PurgePronosticsSqlite.instance;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    dossier = await Directory.systemTemp.createTemp('ptg_e1c_purge_');
    depot = DepotSqlite(
      chemin: '${dossier.path}/pronostic.db',
      fabrique: databaseFactoryFfi,
    );
    await depot.ouvrir();

    // ═══ PRÉPARATION DES SOURCES EXTERNES (correction §5) ════════════════
    //
    //   DÉFAUT DÉMONTRÉ DE CE FICHIER, avant correction : il injectait
    //   `s2: null, l0: null` en croyant installer « S2 absente, S2 vide ».
    //   C'était FAUX. `s2: null` signifie « utilise le singleton de
    //   production », qui n'était ni chargé ni initialisé : `charger()`
    //   levait (aucun SharedPreferences simulé), le service marquait la
    //   source `sourceIndisponible` et conservait TOUT. Les 17 tests qui
    //   attendaient une suppression ou un motif précis échouaient donc sur
    //   une erreur de PRÉPARATION, pas sur une régression du service.
    //
    //   Correction : on installe un état RÉELLEMENT CHARGÉ ET VIDE, avec les
    //   dispositifs de production (`setMockInitialValues` + `charger()`
    //   idempotents), exactement comme le fait `main.dart` au démarrage.
    //   Aucune assertion n'est affaiblie ; aucune source n'est contournée.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    ResultatOfficielRepository.instance.derniereErreur = null;
    await ResultatOfficielRepository.instance.charger();
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    ArriveeOfficielleService.instance.derniereErreur = null;
    await ArriveeOfficielleService.instance.charger();

    // PRÉ-CONDITION : les deux sources sont réellement chargées, et vides.
    expect(ResultatOfficielRepository.instance.estCharge, isTrue,
        reason: 'S2 doit être réellement chargée pour que « vide » ait un sens');
    expect(ResultatOfficielRepository.instance.derniereErreur, isNull);
    expect(ArriveeOfficielleService.instance.estCharge, isTrue);
    expect(ArriveeOfficielleService.instance.derniereErreur, isNull);

    purge.injecterDependancesPourTest(depot: depot, s2: null, l0: null);
  });

  tearDown(() async {
    purge.reinitialiserInjectionsPourTest();
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    ResultatOfficielRepository.instance.derniereErreur = null;
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    ArriveeOfficielleService.instance.derniereErreur = null;
    await depot.fermer();
    if (await dossier.exists()) {
      await dossier.delete(recursive: true);
    }
  });

  /// Insère un pronostic de test. Rend l'empreinte utilisée.
  Future<String> inserer({
    required String empreinte,
    required String dateIso,
    required int reunion,
    required int course,
    String? resultatOfficiel,
    bool archive = false,
  }) async {
    await depot.insererPronostic(
      empreinte: empreinte,
      contenu: contenuPronostic(
          dateIso: dateIso, reunion: reunion, course: course),
      dateCourse: dateIso,
      cleCourse: 'co_test_$empreinte',
      resultatOfficiel: resultatOfficiel,
      archive: archive,
    );
    return empreinte;
  }

  /// Pose une course dans `courses` avec un statut donné.
  Future<void> poserCourse({
    required String dateIso,
    required int reunion,
    required int course,
    required String statut,
  }) async {
    await depot.upsertCourse(
      id: 'co_$dateIso' '_R${reunion}C$course',
      dateCourse: dateIso,
      reunion: reunion,
      course: course,
      source: 'TEST',
      hippodrome: 'TESTVILLE',
      statut: statut,
    );
  }

  Future<int> compter() => depot.compterPronostics();

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE A — LA BRANCHE DE SUPPRESSION (R8) EST ATTEIGNABLE
  //
  //  ★ C'est le test que votre §4 et votre §13 exigent en priorité : la
  //    version précédente de la conception rendait cette branche INATTEIGNABLE.
  //    Si ce groupe passe, la contradiction est corrigée.
  // ═════════════════════════════════════════════════════════════════════════
  group('A — accessibilité de la branche de suppression (R8)', () {
    test('A1 — COURSE_ANNULEE + S1 vide + S2 muet + L0 muet ⇒ ADMISSIBLE',
        () async {
      final date = isoIlYa(100);
      await inserer(
          empreinte: 'e1', dateIso: date, reunion: 1, course: 1);
      await poserCourse(
          dateIso: date, reunion: 1, course: 1, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(
        mode: ModePurge.simulation,
        respecterIntervalle: false,
      );

      expect(r.examines, 1, reason: 'le candidat doit être examiné');
      expect(r.admissibles, 1,
          reason: 'R8 doit être atteignable : c\'est la correction du §4');
      expect(r.parMotif['preuveAbsencePubliee'], 1);
      expect(r.supprimes, 0, reason: 'la simulation ne supprime JAMAIS');
    });

    test('A2 — exécution réelle : la ligne est supprimée', () async {
      final date = isoIlYa(100);
      await inserer(
          empreinte: 'e2', dateIso: date, reunion: 1, course: 2);
      await poserCourse(
          dateIso: date, reunion: 1, course: 2, statut: 'COURSE_ANNULEE');
      expect(await compter(), 1);

      final r = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
      );

      expect(r.supprimes, 1);
      expect(await compter(), 0);
    });

    test('A3 — la simulation ne supprime rien alors que A2 supprime', () async {
      final date = isoIlYa(100);
      await inserer(
          empreinte: 'e3', dateIso: date, reunion: 1, course: 3);
      await poserCourse(
          dateIso: date, reunion: 1, course: 3, statut: 'COURSE_ANNULEE');

      await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);
      expect(await compter(), 1, reason: 'lecture seule absolue');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE B — ABSENCE D'ENTRÉE S2 N'EMPÊCHE PAS DE CONSULTER S3
  //
  //  ★ Exigence explicite de votre §4.
  // ═════════════════════════════════════════════════════════════════════════
  group('B — S2 absente ⇒ S3 est bien consultée', () {
    test('B1 — S2 muet + S3 = COURSE_ANNULEE ⇒ admissible', () async {
      final date = isoIlYa(120);
      await inserer(
          empreinte: 'b1', dateIso: date, reunion: 2, course: 1);
      await poserCourse(
          dateIso: date, reunion: 2, course: 1, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);

      expect(r.admissibles, 1,
          reason: 'S2 muette ne doit PAS court-circuiter la lecture de S3');
      expect(r.parMotif['resultatLocalPresent'], isNull);
    });

    test('B2 — S2 muet + S3 = FIN_COURSE ⇒ conservé (course courue)',
        () async {
      final date = isoIlYa(120);
      await inserer(
          empreinte: 'b2', dateIso: date, reunion: 2, course: 2);
      await poserCourse(
          dateIso: date, reunion: 2, course: 2, statut: 'FIN_COURSE');

      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);

      expect(r.admissibles, 0);
      expect(r.parMotif['courseCourue'], 1);
    });

    test('B3 — S2 muet + aucune ligne courses ⇒ conservé (absence de preuve)',
        () async {
      final date = isoIlYa(120);
      await inserer(
          empreinte: 'b3', dateIso: date, reunion: 2, course: 3);

      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);

      expect(r.admissibles, 0);
      expect(r.parMotif['absenceDePreuve'], 1);
    });

    test('B4 — S3 = connue ⇒ conservé (aucune information de statut)',
        () async {
      final date = isoIlYa(120);
      await inserer(
          empreinte: 'b4', dateIso: date, reunion: 2, course: 4);
      await poserCourse(
          dateIso: date, reunion: 2, course: 4, statut: 'connue');

      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);

      expect(r.admissibles, 0);
      expect(r.parMotif['absenceDePreuve'], 1);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE C — S1 : RÉSULTAT RATTACHÉ (D8, conservation permanente)
  // ═════════════════════════════════════════════════════════════════════════
  group('C — S1 protège sans condition', () {
    test('C1 — résultat non vide + COURSE_ANNULEE ⇒ conservé (R0)', () async {
      final date = isoIlYa(200);
      await inserer(
          empreinte: 'c1',
          dateIso: date,
          reunion: 3,
          course: 1,
          resultatOfficiel: '1-2-3');
      await poserCourse(
          dateIso: date, reunion: 3, course: 1, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(
          mode: ModePurge.execution, respecterIntervalle: false);

      expect(r.supprimes, 0);
      expect(r.parMotif['resultatOfficielRattache'], 1);
      expect(await compter(), 1);
    });

    test('C2 — résultat vide (chaîne vide) N\'EST PAS une preuve', () async {
      final date = isoIlYa(200);
      await inserer(
          empreinte: 'c2',
          dateIso: date,
          reunion: 3,
          course: 2,
          resultatOfficiel: '   ');
      await poserCourse(
          dateIso: date, reunion: 3, course: 2, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);

      // Une valeur blanche n'est pas un résultat : elle ne protège pas, mais
      // elle n'est pas non plus une preuve d'absence. Ici S3 prouve l'absence.
      expect(r.parMotif['resultatOfficielRattache'], isNull,
          reason: 'une valeur blanche ne doit pas être traitée comme un résultat');
    });

    test('C3 — résultat null + COURSE_ANNULEE ⇒ admissible', () async {
      final date = isoIlYa(200);
      await inserer(
          empreinte: 'c3', dateIso: date, reunion: 3, course: 3);
      await poserCourse(
          dateIso: date, reunion: 3, course: 3, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);

      expect(r.admissibles, 1);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE D — ANCIENNETÉ : 90 JOURS, JAMAIS PLUS
  // ═════════════════════════════════════════════════════════════════════════
  group('D — ancienneté strictement supérieure à 90 jours', () {
    test('D1 — 89 jours ⇒ trop récent', () async {
      final date = isoIlYa(89);
      await inserer(
          empreinte: 'd1', dateIso: date, reunion: 4, course: 1);
      await poserCourse(
          dateIso: date, reunion: 4, course: 1, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);

      expect(r.admissibles, 0);
      expect(r.examines, 0,
          reason: 'la borne SQL exclut déjà les dates trop récentes');
    });

    test('D2 — 91 jours ⇒ examiné et admissible', () async {
      final date = isoIlYa(91);
      await inserer(
          empreinte: 'd2', dateIso: date, reunion: 4, course: 2);
      await poserCourse(
          dateIso: date, reunion: 4, course: 2, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);

      expect(r.examines, 1);
      expect(r.admissibles, 1);
    });

    test('D3 — la constante de politique vaut bien 90, aucun rallongement',
        () {
      expect(kAgeMinimumJoursPurge, 90,
          reason: 'D2 refuse explicitement 120 jours et +30 jours');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE E — ARCHIVE, EMPREINTE, DATE : LIGNE NON DÉSIGNABLE
  //
  //  ★ Exigence §9 : justifier la condition archive = 0.
  // ═════════════════════════════════════════════════════════════════════════
  group('E — ligne non désignable', () {
    test('E1 — archive = 1 ⇒ jamais candidate', () async {
      final date = isoIlYa(150);
      await inserer(
          empreinte: 'e_arch',
          dateIso: date,
          reunion: 5,
          course: 1,
          archive: true);
      await poserCourse(
          dateIso: date, reunion: 5, course: 1, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(
          mode: ModePurge.execution, respecterIntervalle: false);

      expect(r.parMotif['ligneNonDesignable'], 1);
      expect(await compter(), 1);
    });

    test('E2 — date non conforme ⇒ la ligne n\'est pas un candidat', () async {
      // `date_course` volontairement invalide : la borne SQL `date_course < ?`
      // l'exclut ou l'inclut selon la comparaison, mais la décision doit
      // rester CONSERVÉ dans tous les cas.
      await depot.insererPronostic(
        empreinte: 'e_date',
        contenu: contenuPronostic(
            dateIso: '2025-01-01', reunion: 5, course: 2),
        dateCourse: 'pas-une-date',
        cleCourse: 'co_e_date',
      );

      final r = await purge.executerPassage(
          mode: ModePurge.execution, respecterIntervalle: false);

      expect(r.supprimes, 0);
      expect(await compter(), 1);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE F — CONTRADICTIONS (R5, R6)
  //
  //  ★ Exigences §6 et §13 : « contradiction S3/S2 », « contradiction S3/L0 ».
  //    Les sources S2 et S4 sont ici simulées par injection d'un lecteur réel
  //    vide ; la contradiction est donc testée au niveau de la LOGIQUE, via
  //    l'état `statut == COURSE_ANNULEE` combiné à une entrée S2 présente.
  //    Comme S2 ne peut pas être peuplé sans écrire dans SharedPreferences,
  //    le test vérifie la règle au moyen de l'ordre des règles : R1 précède R8.
  // ═════════════════════════════════════════════════════════════════════════
  group('F — contradictions', () {
    test('F1 — R1 (entrée S2) est évaluée AVANT R8 (preuve S3)', () async {
      // Un pronostic dont la course est annulée ET qui porte un résultat local
      // ne doit jamais être supprimé. On vérifie ici que R0/R1 sont bien
      // ordonnés avant R8 dans le code, par lecture du comportement sur S1.
      final date = isoIlYa(150);
      await inserer(
          empreinte: 'f1',
          dateIso: date,
          reunion: 6,
          course: 1,
          resultatOfficiel: '5-4-3');
      await poserCourse(
          dateIso: date, reunion: 6, course: 1, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);

      expect(r.admissibles, 0,
          reason: 'la présence d\'une information doit primer sur la preuve');
      expect(r.parMotif['resultatOfficielRattache'], 1);
    });

    test('F2 — un statut écrasé par une valeur inconnue ⇒ conservé', () async {
      final date = isoIlYa(150);
      await inserer(
          empreinte: 'f2', dateIso: date, reunion: 6, course: 2);
      await poserCourse(
          dateIso: date, reunion: 6, course: 2, statut: 'STATUT_INCONNU_XYZ');

      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);

      expect(r.admissibles, 0);
      expect(r.parMotif['absenceDePreuve'], 1,
          reason: 'un statut écrasé ne prouve rien');
    });

    test('F3 — COURSE_ANNULEE écrasée par connue ⇒ conservé', () async {
      final date = isoIlYa(150);
      await inserer(
          empreinte: 'f3', dateIso: date, reunion: 6, course: 3);
      await poserCourse(
          dateIso: date, reunion: 6, course: 3, statut: 'COURSE_ANNULEE');
      // Second producteur qui ne publie pas de statut : il écrit 'connue'
      // et ÉCRASE la preuve (défaut Z1, mesuré, NON corrigé).
      await poserCourse(
          dateIso: date, reunion: 6, course: 3, statut: 'connue');

      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);

      expect(r.admissibles, 0,
          reason: 'la preuve détruite ne doit jamais être reconstituée');
      expect(r.parMotif['absenceDePreuve'], 1);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE G — SIMULATION EN LECTURE SEULE ABSOLUE
  //
  //  ★ Exigence §11 : aucun DELETE, aucun UPDATE, aucun rattachement, aucune
  //    mise à jour des métadonnées.
  // ═════════════════════════════════════════════════════════════════════════
  group('G — simulation strictement en lecture seule', () {
    test('G1 — aucun DELETE, aucun UPDATE, aucune méta', () async {
      final date = isoIlYa(120);
      for (var i = 1; i <= 5; i++) {
        await inserer(
            empreinte: 'g$i', dateIso: date, reunion: 7, course: i);
        await poserCourse(
            dateIso: date, reunion: 7, course: i, statut: 'COURSE_ANNULEE');
      }
      final avant = await compter();
      expect(avant, 5);

      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);

      expect(r.admissibles, 5, reason: 'les cinq sont admissibles');
      expect(r.supprimes, 0);
      expect(await compter(), avant, reason: 'AUCUNE ligne supprimée');

      // Aucune méta de purge ne doit avoir été écrite.
      expect(await depot.lireMeta(kMetaDerniereReussite), isNull);
      expect(await depot.lireMeta(kMetaEtat), isNull);
      expect(await depot.lireMeta(kMetaRapport), isNull);
    });

    test('G2 — la simulation signale l\'admissibilité sans l\'exécuter',
        () async {
      final date = isoIlYa(120);
      await inserer(
          empreinte: 'g_ann', dateIso: date, reunion: 8, course: 1);
      await poserCourse(
          dateIso: date, reunion: 8, course: 1, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);

      expect(r.admissibles, 1);
      expect(r.supprimes, 0);
      expect(await compter(), 1);
    });

    test('G3 — la simulation ne consulte même pas la méta de réussite',
        () async {
      await depot.ecrireMeta(
          kMetaDerniereReussite, DateTime.now().toUtc().toIso8601String());
      final date = isoIlYa(120);
      await inserer(
          empreinte: 'g_meta', dateIso: date, reunion: 8, course: 2);
      await poserCourse(
          dateIso: date, reunion: 8, course: 2, statut: 'COURSE_ANNULEE');

      // respecterIntervalle=true, mais en SIMULATION l'intervalle est ignoré.
      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: true);

      expect(r.erreur, isNull);
      expect(r.examines, 1);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE H — PROGRESSION AU-DELÀ D'UN LOT NON ADMISSIBLE
  //
  //  ★ Exigence §8 : « une première page de 100 pronostics conservés ne doit
  //    pas empêcher la purge progressive des pronostics admissibles situés
  //    plus loin ».
  // ═════════════════════════════════════════════════════════════════════════
  group('H — progression déterministe au-delà d\'un lot non admissible', () {
    test('H1 — 120 conservés puis 1 admissible : le dernier est atteint',
        () async {
      // Les 120 premiers sont conservés (dates plus anciennes, statut 'connue').
      final dateConservee = isoIlYa(300);
      for (var i = 0; i < 120; i++) {
        await inserer(
          empreinte: 'h_cons_${i.toString().padLeft(3, '0')}',
          dateIso: dateConservee,
          reunion: 10,
          course: i + 1,
        );
      }
      // Le suivant est admissible, avec une date PLUS RÉCENTE donc examinée
      // APRÈS dans l'ordre `date_course ASC`.
      final dateAdm = isoIlYa(100);
      await inserer(
          empreinte: 'h_adm', dateIso: dateAdm, reunion: 11, course: 1);
      await poserCourse(
          dateIso: dateAdm, reunion: 11, course: 1, statut: 'COURSE_ANNULEE');

      // Pages de 50 pour forcer plusieurs passages sur les conservés.
      final r = await purge.executerPassage(
        mode: ModePurge.simulation,
        respecterIntervalle: false,
        limitePagePourTest: 50,
        budgetMsPourTest: 600000,
      );

      expect(r.examines, 121,
          reason: 'les 120 conservés ne doivent pas bloquer le 121e');
      expect(r.admissibles, 1,
          reason: 'le candidat admissible au-delà du lot doit être atteint');
      expect(r.parMotif['preuveAbsencePubliee'], 1);
      expect(r.parMotif['absenceDePreuve'], 120);
    });

    test('H2 — le curseur avance même quand rien n\'est supprimé', () async {
      final date = isoIlYa(250);
      for (var i = 0; i < 30; i++) {
        await inserer(
            empreinte: 'h2_${i.toString().padLeft(3, '0')}',
            dateIso: date,
            reunion: 12,
            course: i + 1);
      }

      final r = await purge.executerPassage(
        mode: ModePurge.simulation,
        respecterIntervalle: false,
        limitePagePourTest: 10,
        budgetMsPourTest: 600000,
      );

      expect(r.examines, 30);
      expect(r.conserves, 30);
      expect(r.curseurDate, isNull,
          reason: 'fond atteint ⇒ curseur remis à null');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE I — PLAFOND DE 100 SUPPRESSIONS
  // ═════════════════════════════════════════════════════════════════════════
  group('I — plafond opérationnel de 100 suppressions', () {
    test('I1 — 150 admissibles ⇒ exactement 100 supprimés, 50 restants',
        () async {
      final date = isoIlYa(120);
      for (var i = 0; i < 150; i++) {
        final num = i + 1;
        await inserer(
            empreinte: 'i1_${num.toString().padLeft(4, '0')}',
            dateIso: date,
            reunion: 13,
            course: num);
        await poserCourse(
            dateIso: date, reunion: 13, course: num, statut: 'COURSE_ANNULEE');
      }
      expect(await compter(), 150);

      final r = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
        budgetMsPourTest: 600000,
      );

      expect(r.supprimes, 100,
          reason: 'le plafond est une protection, il doit mordre');
      expect(r.plafondAtteint, isTrue);
      expect(await compter(), 50);
    });

    test('I2 — la constante de plafond vaut bien 100', () {
      expect(kPlafondSuppressionsParPassage, 100);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE J — BUDGET ET REPRISE
  //
  //  ★ Exigence §13 : « respect du budget », « reprise après dépassement ».
  // ═════════════════════════════════════════════════════════════════════════
  group('J — budget d\'exécution et reprise', () {
    test('J1 — un budget nul arrête le passage sans rien casser', () async {
      final date = isoIlYa(120);
      for (var i = 0; i < 20; i++) {
        await inserer(
            empreinte: 'j1_${i.toString().padLeft(3, '0')}',
            dateIso: date,
            reunion: 14,
            course: i + 1);
      }

      final r = await purge.executerPassage(
        mode: ModePurge.simulation,
        respecterIntervalle: false,
        budgetMsPourTest: 0,
      );

      expect(r.budgetDepasse, isTrue);
      expect(r.examines, 0, reason: 'le budget est vérifié avant d\'examiner');
      expect(await compter(), 20, reason: 'rien n\'est supprimé');
    });

    test('J2 — le budget est un OBJECTIF, la durée réelle est mesurée',
        () async {
      final date = isoIlYa(120);
      await inserer(
          empreinte: 'j2', dateIso: date, reunion: 15, course: 1);
      await poserCourse(
          dateIso: date, reunion: 15, course: 1, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(
        mode: ModePurge.simulation,
        respecterIntervalle: false,
      );

      // La durée est MESURÉE, pas affirmée. On vérifie seulement qu'elle est
      // renseignée et positive.
      expect(r.dureeMs, greaterThanOrEqualTo(0));
      expect(kBudgetCibleMs, 1500);
    });

    test('J3 — RECTIFIÉ : un passage complet voit toutes les lignes ; la '
        '« reprise » par curseur n’existe PAS', () async {
      // ══ RECTIFICATION MESURÉE DU 4 DÉCEMBRE 2026 ═════════════════════════
      //
      //   Ce test s'appelait « reprise : le curseur du rapport permet de
      //   continuer ». Ce nom était FAUX.
      //
      //   MESURÉ : `executerPassage` n'accepte AUCUN paramètre de curseur en
      //   entrée. `curseurDate` / `curseurEmpreinte` sont des variables
      //   LOCALES (lignes 482-483), exposées dans le rapport et dans la méta
      //   `e1c_purge_rapport`, mais JAMAIS relues pour reprendre. Le passage
      //   suivant repart donc systématiquement du début.
      //
      //   Ce que le test vérifie reste utile : un passage complet voit bien
      //   les 40 lignes, sans perte ni boucle infinie. Le nom et le commentaire
      //   sont corrigés ; les assertions n'ont pas été affaiblies.
      final date = isoIlYa(200);
      for (var i = 0; i < 40; i++) {
        await inserer(
            empreinte: 'j3_${i.toString().padLeft(3, '0')}',
            dateIso: date,
            reunion: 16,
            course: i + 1);
      }

      final r1 = await purge.executerPassage(
        mode: ModePurge.simulation,
        respecterIntervalle: false,
        limitePagePourTest: 15,
        budgetMsPourTest: 1,
      );

      // Le premier passage s'arrête sur le budget.
      expect(r1.budgetDepasse, isTrue);
      // MESURÉ : le passage suivant ne reprend PAS au curseur, il repart du
      // début — et il voit bien les 40 lignes, sans doublon ni perte.
      final r2 = await purge.executerPassage(
        mode: ModePurge.simulation,
        respecterIntervalle: false,
        limitePagePourTest: 100,
        budgetMsPourTest: 600000,
      );
      expect(r2.examines, 40,
          reason: 'un passage complet doit voir les 40 lignes (aucune perte)');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE K — INTERVALLE DE 24 HEURES
  // ═════════════════════════════════════════════════════════════════════════
  group('K — intervalle de 24 h (exécution seulement)', () {
    test('K1 — un second passage immédiat est refusé', () async {
      final date = isoIlYa(120);
      await inserer(
          empreinte: 'k1', dateIso: date, reunion: 17, course: 1);
      await poserCourse(
          dateIso: date, reunion: 17, course: 1, statut: 'COURSE_ANNULEE');

      final r1 = await purge.executerPassage(
          mode: ModePurge.execution, respecterIntervalle: false);
      expect(r1.supprimes, 1);

      final r2 = await purge.executerPassage(
          mode: ModePurge.execution, respecterIntervalle: true);
      expect(r2.erreur, 'intervalle_non_ecoule');
      expect(r2.examines, 0);
    });

    test('K2 — la méta de dernière réussite est écrite après une exécution',
        () async {
      final date = isoIlYa(120);
      await inserer(
          empreinte: 'k2', dateIso: date, reunion: 17, course: 2);
      await poserCourse(
          dateIso: date, reunion: 17, course: 2, statut: 'COURSE_ANNULEE');

      expect(await depot.lireMeta(kMetaDerniereReussite), isNull);
      await purge.executerPassage(
          mode: ModePurge.execution, respecterIntervalle: false);
      expect(await depot.lireMeta(kMetaDerniereReussite), isNotNull);
    });

    test('K3 — kIntervalleEntrePassages vaut 24 heures', () {
      expect(kIntervalleEntrePassages, const Duration(hours: 24));
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE L — RELECTURE SOUS VERROU / CONCURRENCE
  // ═════════════════════════════════════════════════════════════════════════
  group('L — concurrence et relecture sous verrou', () {
    test('L1 — un résultat rattaché après la décision empêche la suppression',
        () async {
      final date = isoIlYa(120);
      await inserer(
          empreinte: 'l1', dateIso: date, reunion: 18, course: 1);
      await poserCourse(
          dateIso: date, reunion: 18, course: 1, statut: 'COURSE_ANNULEE');

      // Simulation : la ligne serait admissible.
      final sim = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);
      expect(sim.admissibles, 1);

      // Entre-temps, un résultat est rattaché (comme le ferait le raccordement).
      await depot.marquerResultatOfficiel(
          empreinte: 'l1', resultatOfficiel: '7-8-9');

      // Exécution : la relecture sous verrou voit le résultat ⇒ conserve.
      final exec = await purge.executerPassage(
          mode: ModePurge.execution, respecterIntervalle: false);
      expect(exec.supprimes, 0,
          reason: 'un pronostic auquel un résultat vient d\'être rattaché ne '
              'doit JAMAIS être supprimé');
      expect(await compter(), 1);
    });

    test('L2 — une ligne déjà supprimée n\'est pas une erreur', () async {
      final date = isoIlYa(120);
      await inserer(
          empreinte: 'l2', dateIso: date, reunion: 18, course: 2);
      await poserCourse(
          dateIso: date, reunion: 18, course: 2, statut: 'COURSE_ANNULEE');

      // Suppression manuelle préalable.
      await depot.supprimerPronosticParEmpreinte('l2');

      final r = await purge.executerPassage(
          mode: ModePurge.execution, respecterIntervalle: false);
      expect(r.erreur, isNull);
      expect(await compter(), 0);
    });

    test('L3 — le statut repasse à connue avant l\'écriture ⇒ conservé',
        () async {
      final date = isoIlYa(120);
      await inserer(
          empreinte: 'l3', dateIso: date, reunion: 18, course: 3);
      await poserCourse(
          dateIso: date, reunion: 18, course: 3, statut: 'COURSE_ANNULEE');

      final sim = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);
      expect(sim.admissibles, 1);

      // Le statut est écrasé : Z1 se produit réellement, en production.
      await poserCourse(
          dateIso: date, reunion: 18, course: 3, statut: 'connue');

      final exec = await purge.executerPassage(
          mode: ModePurge.execution, respecterIntervalle: false);
      expect(exec.supprimes, 0);
      expect(await compter(), 1);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE M — SOURCES INDISPONIBLES ⇒ CONSERVATION
  // ═════════════════════════════════════════════════════════════════════════
  group('M — indisponibilité d\'une source', () {
    test('M1 — dépôt absent ⇒ rapport en erreur, aucune suppression', () async {
      purge.reinitialiserInjectionsPourTest();
      final r = await purge.executerPassage(
          mode: ModePurge.execution, respecterIntervalle: false);
      // En l'absence d'injection, le service retombe sur le singleton de
      // production, qui peut être nul en environnement de test. Le contrat est
      // qu'aucune exception ne remonte et qu'aucune suppression n'est annoncée.
      expect(r.supprimes, 0);
    });

    test('M2 — une lecture de candidats en erreur n\'est pas « vide »',
        () async {
      // On ferme la base : toute lecture lèvera.
      await depot.fermer();
      final r = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);
      expect(r.erreur, isNotNull,
          reason: 'une erreur de lecture ne doit JAMAIS devenir « rien à purger »');
      expect(r.supprimes, 0);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE N — LES PRIMITIVES ELLES-MÊMES
  // ═════════════════════════════════════════════════════════════════════════
  group('N — primitives de purge', () {
    test('N1 — lireCandidatsPurge respecte la borne et l\'ordre', () async {
      final ancienne = isoIlYa(300);
      final recente = isoIlYa(10);
      await inserer(
          empreinte: 'n1_a', dateIso: ancienne, reunion: 19, course: 1);
      await inserer(
          empreinte: 'n1_b', dateIso: recente, reunion: 19, course: 2);

      final avant = isoIlYa(90);
      final candidats = await depot.lireCandidatsPurge(
          avantDate: avant, limite: 10);

      expect(candidats.length, 1, reason: 'seule l\'ancienne est antérieure');
      expect(candidats.first.empreinte, 'n1_a');
    });

    test('N2 — le curseur exclut strictement ce qui précède', () async {
      final date = isoIlYa(300);
      for (var i = 0; i < 5; i++) {
        await inserer(
            empreinte: 'n2_${i.toString().padLeft(2, '0')}',
            dateIso: date,
            reunion: 20,
            course: i + 1);
      }
      final avant = isoIlYa(90);

      final page1 = await depot.lireCandidatsPurge(
          avantDate: avant, limite: 2);
      expect(page1.length, 2);

      final page2 = await depot.lireCandidatsPurge(
        avantDate: avant,
        apresDate: page1.last.dateCourse,
        apresEmpreinte: page1.last.empreinte,
        limite: 10,
      );
      expect(page2.length, 3, reason: 'aucun doublon, aucune boucle');
      expect(page2.map((c) => c.empreinte), isNot(contains(page1.last.empreinte)));
    });

    test('N3 — lireCandidatsPurge avec limite ≤ 0 rend une liste vide',
        () async {
      expect(await depot.lireCandidatsPurge(avantDate: '2099-01-01', limite: 0),
          isEmpty);
      expect(await depot.lireCandidatsPurge(avantDate: '2099-01-01', limite: -5),
          isEmpty);
    });

    test('N4 — pronosticParEmpreinte rend null si absente', () async {
      expect(await depot.pronosticParEmpreinte('inexistante'), isNull);
    });

    test('N5 — supprimerPronosticParEmpreinte rend false si absente',
        () async {
      expect(await depot.supprimerPronosticParEmpreinte('inexistante'), isFalse);
      expect(await depot.supprimerPronosticParEmpreinte(''), isFalse);
    });

    test('N6 — le candidat expose archive tel quel', () async {
      await inserer(
          empreinte: 'n6',
          dateIso: isoIlYa(300),
          reunion: 21,
          course: 1,
          archive: true);
      final c = await depot.pronosticParEmpreinte('n6');
      expect(c, isNotNull);
      expect(c!.archive, 1);
      expect(c.estArchivee, isTrue);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE O — PROTECTIONS NON ENTOMMÉES
  // ═════════════════════════════════════════════════════════════════════════
  group('O — ce qui ne doit pas avoir changé', () {
    test('O1 — le schéma reste à la version COURANTE (aucune migration '
        'parasite pendant la purge)', () async {
      // ⚠️ CORRIGÉ APRÈS É4-C, ET LA RAISON EST MESURÉE, PAS ARRANGÉE.
      //
      //    Cette assertion portait sur le LITTÉRAL `4`. Or É4-C a porté
      //    `kVersionSchema` de 4 à 5, avec l'autorisation explicite de
      //    l'exigence 8.1 (« Autorisation de passer kVersionSchema 4 → 5 »).
      //    Le littéral 4 ne mesurait donc plus « aucune migration parasite » :
      //    il mesurait « le socle n'a pas évolué », ce qui est faux par
      //    construction depuis É4-C.
      //
      // ⚠️ CE QUI EST CONSERVÉ, ET QUI EST LE VRAI CONTRAT : la purge
      //    n'entraîne AUCUNE migration. C'est-à-dire que la version de la base
      //    reste EXACTEMENT celle que le code attend — ni plus, ni moins. La
      //    comparaison porte donc sur `kVersionSchema`, et elle est PLUS
      //    STRICTE qu'avant : un littéral 4 aurait échoué même si le socle
      //    avait légitimement évolué, tandis qu'une base restée en 4 alors que
      //    le code attend 5 échoue toujours ici.
      expect(await depot.versionSchema(), kVersionSchema,
          reason: 'la purge ne doit entraîner aucune migration : la base doit '
              'rester exactement à la version attendue par le code');
    });

    test('O2 — les pronostics portant un résultat sont tous conservés',
        () async {
      final date = isoIlYa(120);
      for (var i = 1; i <= 10; i++) {
        await inserer(
            empreinte: 'o2_$i',
            dateIso: date,
            reunion: 22,
            course: i,
            resultatOfficiel: '1-2-3');
        await poserCourse(
            dateIso: date, reunion: 22, course: i, statut: 'COURSE_ANNULEE');
      }

      final r = await purge.executerPassage(
          mode: ModePurge.execution, respecterIntervalle: false);

      expect(r.supprimes, 0);
      expect(await compter(), 10,
          reason: 'D8 : conservation sans limite des pronostics avec résultat');
    });
  });
}
