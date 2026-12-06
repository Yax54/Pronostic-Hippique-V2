/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É1-C — CHAÎNE RÉELLE PMU → SQLITE → PURGE (groupe Y)
/// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUE CE FICHIER DÉMONTRE, ET COMMENT.
///
///  La contestation portait sur un point précis : ma conclusion « R8 est
///  inatteignable en production » reposait sur un `grep`, pas sur une exécution.
///  Ce fichier ne cherche PAS à obtenir un test positif : il exécute la chaîne
///  réelle et rapporte ce qu'elle produit.
///
///    1. La réponse PMU est la FIXTURE ORIGINALE, octet pour octet :
///       `test/fixtures/recherche_pmu/multi/prog_18112026.json`.
///       Ni sa date, ni son identité, ni ses statuts ne sont modifiés.
///    2. Le producteur est le VÉRITABLE `ZoneTurfService.chargerProgramme`.
///       Le réseau est substitué par `http.runWithClient` + `MockClient`,
///       dispositif DÉJÀ UTILISÉ par 10 fichiers de test du dépôt
///       (`bl3_a23_a24_...`, `l1_capture_officielle_test.dart`, …).
///       ⚠️ AUCUNE modification de production n'est nécessaire ni effectuée.
///    3. La persistance est la VÉRITABLE `DepotSqlite.upsertCourse`, atteinte
///       par `_persisterCourse`. Elle n'est JAMAIS appelée à la main.
///    4. La demande de suppression est le VÉRITABLE
///       `PurgePronosticsSqlite.executerPassage`, sur une base temp isolée.
///
///  ── LA DIFFICULTÉ TECHNIQUE ASSUMÉE : LA SYNCHRONISATION ────────────────
///
///  `zone_turf_service.dart:721` écrit la course via `unawaited(...)`. La fin de
///  `chargerProgramme()` ne signifie donc PAS que l'écriture SQLite est achevée.
///  Aucune sonde d'écriture n'existe dans `DepotSqlite` (mesuré : aucun
///  `nbEcritures` / `derniereEcriture` / compteur de transactions).
///
///  → On attend donc une CONDITION OBSERVABLE, jamais un délai fixe :
///    la ligne attendue est-elle réellement relisible par le lecteur de
///    production `chargerCoursesParDate` ? Chaque attente mesure son nombre
///    d'itérations et sa durée, et ÉCHOUE si la condition ne se réalise pas.
///
///  ── CE QUE CE FICHIER NE PRÉTEND PAS ────────────────────────────────────
///
///  · Les participants ne viennent pas de la fixture : elle n'en publie aucun
///    pour ces courses (mesuré : `participants: []` sur les 7 annulées). Le
///    harnais répond `{"participants": []}`, ce qui reproduit exactement ce que
///    la fixture déclare. C'est DÉCLARÉ, pas supposé.
///  · Aucune donnée utilisateur : `setMockInitialValues({})` et base temp.
///  · Aucune formule, aucun poids, aucun seuil n'est touché.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart'
    show kVersionSchema;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ───────────────────────────────────────────────────────────────────────────
//  LA FIXTURE — ORIGINALE, NON MODIFIÉE
// ───────────────────────────────────────────────────────────────────────────

const String kCheminFixture =
    'test/fixtures/recherche_pmu/multi/prog_18112026.json';

/// Date de la fixture. Elle n'est PAS modifiée : elle est LUE.
/// `dateReunion = 1794956400000` ⇒ 2026-11-17T23:00Z ; les `heureDepart` des
/// courses tombent le 2026-11-18. La date de course persistée est donc
/// `2026-11-18`, produite par le producteur lui-même.
const String kDateCourse = '2026-11-18';

/// Réunion dont le statut PMU est `ANNULEE` et dont les 7 courses portent
/// `COURSE_ANNULEE` avec `participants: []` (mesuré sur la fixture).
const int kReunionAnnulee = 4;

Map<String, dynamic> chargerFixture() =>
    jsonDecode(File(kCheminFixture).readAsStringSync())
        as Map<String, dynamic>;

/// Client PMU : distingue les endpoints par le NOMBRE de segments après
/// « programme ». C'est la méthode déjà employée par `bl3_a23_a24_...` et
/// `b1_a22_...` — un test sur `path.contains('R4')` ne distinguerait
/// structurellement pas `/programme/{date}` de
/// `/programme/{date}/R4/C1/participants`.
http.Client clientFixture(Map<String, dynamic> programme) =>
    MockClient((http.Request req) async {
      final int i = req.url.pathSegments.indexOf('programme');
      final List<String> apres =
          i >= 0 ? req.url.pathSegments.sublist(i + 1) : const <String>[];
      const Map<String, String> entetes = <String, String>{
        'content-type': 'application/json',
      };
      if (apres.length <= 1) {
        return http.Response(json.encode(programme), 200, headers: entetes);
      }
      // Tous les autres endpoints (participants, performances détaillées) :
      // la fixture ne publie aucun partant pour ces courses — `participants`
      // y vaut `[]`. On reproduit CETTE donnée, on n'en invente pas d'autre.
      return http.Response(
        json.encode(<String, dynamic>{'participants': <dynamic>[]}),
        200,
        headers: entetes,
      );
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, dynamic> fixture;
  late Directory dossier;
  late DepotSqlite depot;
  final purge = PurgePronosticsSqlite.instance;

  setUpAll(() {
    sqfliteFfiInit();
    fixture = chargerFixture();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    ResultatOfficielRepository.instance.derniereErreur = null;
    await ResultatOfficielRepository.instance.charger();
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    ArriveeOfficielleService.instance.derniereErreur = null;
    await ArriveeOfficielleService.instance.charger();
    ZoneTurfService.viderCachePourResetComplet();

    dossier = await Directory.systemTemp.createTemp('e1c_chaine_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    await PontElo.instance.ouvrir(racineForcee: dossier.path);
    depot = PontElo.instance.depotPourSauvegarde!;
    await depot.ouvrir();
    purge.reinitialiserInjectionsPourTest();
  });

  tearDown(() async {
    purge.reinitialiserInjectionsPourTest();
    await PontElo.instance.fermer();
    if (await dossier.exists()) await dossier.delete(recursive: true);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  OUTILS
  // ═════════════════════════════════════════════════════════════════════════

  /// Exécute le PRODUCTEUR RÉEL sur la FIXTURE RÉELLE.
  Future<List<ZtReunion>> produire() async {
    final DateTime date = DateTime(2026, 11, 18);
    late List<ZtReunion> sortie;
    await http.runWithClient(() async {
      sortie = await ZoneTurfService.chargerProgramme(
        forceRefresh: true,
        date: date,
      );
    }, () => clientFixture(fixture));
    return sortie;
  }

  /// ATTENTE BORNÉE fondée sur une CONDITION OBSERVABLE.
  ///
  /// La condition est : « la ligne est RÉELLEMENT relisible par le lecteur de
  /// production ». Ce n'est pas un délai fixe. Chaque appel mesure son nombre
  /// d'itérations et sa durée, et ÉCHOUE si la condition ne se réalise pas.
  Future<Map<String, Object?>> attendreCourse({
    required int reunion,
    required int course,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final Stopwatch chrono = Stopwatch()..start();
    int iterations = 0;
    int dernierNb = -1;
    while (chrono.elapsed < timeout) {
      iterations++;
      final List<Map<String, Object?>> lignes =
          await depot.chargerCoursesParDate(kDateCourse);
      dernierNb = lignes.length;
      for (final Map<String, Object?> l in lignes) {
        final Object? r = l['reunion'];
        final Object? n = l['course'];
        final int? ri = r is num ? r.toInt() : null;
        final int? ni = n is num ? n.toInt() : null;
        if (ri == reunion && ni == course) {
          chrono.stop();
          // ignore: avoid_print
          print('[ATTENTE] R${reunion}C$course observée après '
              '$iterations itération(s), ${chrono.elapsedMilliseconds} ms');
          return l;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('PERSISTANCE NON OBSERVÉE — R${reunion}C$course absente de '
        '`courses` après ${chrono.elapsedMilliseconds} ms et $iterations '
        'itération(s) (dernier compte de lignes du jour : $dernierNb). '
        'Le test ÉCHOUE : il ne suppose rien.');
  }

  /// Attend la QUIESCENCE des écritures avant de fermer le dépôt : le nombre de
  /// lignes doit être identique sur plusieurs échantillons consécutifs.
  /// Échoue si la stabilité n'est pas atteinte (tâches résiduelles).
  Future<void> attendreQuiescence({
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final Stopwatch chrono = Stopwatch()..start();
    int iterations = 0;
    int stables = 0;
    String? prec;
    while (chrono.elapsed < timeout) {
      iterations++;
      final String courant = '${await depot.compterCourses()}/'
          '${await depot.compterPronostics()}';
      if (courant == prec) {
        stables++;
        if (stables >= 5) {
          chrono.stop();
          // ignore: avoid_print
          print('[QUIESCENCE] stable ($courant) après $iterations '
              'itération(s), ${chrono.elapsedMilliseconds} ms');
          return;
        }
      } else {
        stables = 0;
        prec = courant;
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('TÂCHES RÉSIDUELLES — les compteurs ne se sont pas stabilisés après '
        '${chrono.elapsedMilliseconds} ms ($iterations itérations).');
  }

  String contenu({
    required int reunion,
    required int course,
  }) =>
      jsonEncode(<String, Object?>{
        'auteurRevendique': 'TEST',
        'dateCourse': kDateCourse,
        'reunion': reunion,
        'course': course,
        'classement': <int>[1, 2, 3],
        'source': 'TEST',
      });

  Future<void> insererPronostic({
    required String empreinte,
    required int reunion,
    required int course,
    String? cleCourse,
  }) =>
      depot.insererPronostic(
        empreinte: empreinte,
        contenu: contenu(reunion: reunion, course: course),
        dateCourse: kDateCourse,
        cleCourse: cleCourse,
      );

  RapportPmu rapportTest() => const RapportPmu(
        typePari: 'E_TIERCE',
        combinaison: '6-2-9',
        dividende: 100.0,
        estOrdre: true,
        libelleOfficiel: 'e-Tiercé Ordre',
        codePariOfficiel: 'E_TIERCE',
        rangCombinaisonPayable: 1,
        miseBaseCentimes: 100,
        dividendeUnite: 'PourUnEuro',
      );

  Future<void> ecrireS2({required int reunion, required int course}) async {
    final IdentiteCoursePmu id = IdentiteCoursePmu(
      numReunion: reunion,
      numCourse: course,
      date: DateTime(2026, 11, 18),
    );
    final res = await ResultatOfficielRepository.instance.enregistrer(
      entree: EntreeResultatOfficiel(
        identite: id,
        arriveeGroupes: <List<int>>[
          <int>[6],
          <int>[2],
          <int>[9],
        ],
        arriveeDefinitive: true,
        rapports: <RapportPmu>[rapportTest()],
      ),
    );
    expect(
        res.statut,
        anyOf(StatutEcritureResultat.creee, StatutEcritureResultat.enrichie,
            StatutEcritureResultat.identique),
        reason: 'S2 doit être RÉELLEMENT écrite');
    expect(ResultatOfficielRepository.instance.entreePourIdentite(id),
        isNotNull,
        reason: 'S2 doit être RÉELLEMENT relue');
  }

  Future<void> redemarrer() async {
    await PontElo.instance.fermer();
    await PontElo.instance.ouvrir(racineForcee: dossier.path);
    depot = PontElo.instance.depotPourSauvegarde!;
    await depot.ouvrir();
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    ResultatOfficielRepository.instance.derniereErreur = null;
    await ResultatOfficielRepository.instance.charger();
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    ArriveeOfficielleService.instance.derniereErreur = null;
    await ArriveeOfficielleService.instance.charger();
    ZoneTurfService.viderCachePourResetComplet();
  }

  // ═════════════════════════════════════════════════════════════════════════
  //  Y0 — CONTRÔLE DU CORPUS (ce sur quoi porte la preuve)
  // ═════════════════════════════════════════════════════════════════════════

  test('Y0 — la fixture contient exactement 7 COURSE_ANNULEE, toutes dans '
      'la réunion 4 dont le statut est ANNULEE', () {
    final List<dynamic> reunions =
        (fixture['programme'] as Map<String, dynamic>)['reunions'] as List<dynamic>;

    final List<String> annulees = <String>[];
    String? statutReunion4;
    for (final dynamic r in reunions) {
      final Map<String, dynamic> rm = r as Map<String, dynamic>;
      for (final dynamic c in (rm['courses'] as List<dynamic>)) {
        final Map<String, dynamic> cm = c as Map<String, dynamic>;
        if (cm['statut'] == 'COURSE_ANNULEE') {
          annulees.add('R${rm['numOfficiel']}C${cm['numOrdre']}');
          if (rm['numOfficiel'] == kReunionAnnulee) {
            statutReunion4 = rm['statut'] as String?;
          }
          // Ce que la fixture DIT de ces courses — aucune extrapolation.
          expect(cm['participants'], isEmpty,
              reason: 'la fixture publie participants: [] pour une annulée');
          expect(cm.containsKey('ordreArrivee'), isFalse,
              reason: 'une course annulée ne publie AUCUNE arrivée');
        }
      }
    }

    // ignore: avoid_print
    print('[Y0-MESURE] COURSE_ANNULEE = $annulees');
    // ignore: avoid_print
    print('[Y0-MESURE] statut de la réunion $kReunionAnnulee = $statutReunion4');

    expect(annulees, hasLength(7), reason: 'les 7 fixtures réelles identifiées');
    expect(statutReunion4, 'ANNULEE',
        reason: 'statut de RÉUNION — valeur DISTINCTE de COURSE_ANNULEE');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Y1 — LE PRODUCTEUR RÉEL PERSISTE-T-IL LES 7 COURSES ANNULÉES ?
  //       (question explicite : « une course annulée sans participant n'est
  //        pas ignorée par une condition située en amont de la persistance »)
  // ═════════════════════════════════════════════════════════════════════════

  test('Y1 — le producteur réel persiste les 7 courses annulées sans '
      'participant : aucun filtre en amont ne les élimine', () async {
    final List<ZtReunion> reunions = await produire();

    // TÉMOIN : le producteur a bien produit des réunions.
    expect(reunions, isNotEmpty,
        reason: 'TÉMOIN — le programme simulé doit produire des réunions');

    // Le filtre hippodrome écarte les réunions étrangères : c'est un
    // comportement ATTENDU et documenté, pas un contournement.
    final List<int> numsProduits =
        reunions.map((ZtReunion r) => int.parse(r.code.substring(1))).toList()
          ..sort();
    // ignore: avoid_print
    print('[Y1-MESURE] réunions produites (françaises) = $numsProduits');
    expect(numsProduits, contains(kReunionAnnulee),
        reason: 'la réunion annulée d\'AMIENS est FRANÇAISE : elle passe');

    final ZtReunion r4 =
        reunions.firstWhere((ZtReunion r) => r.code == 'R$kReunionAnnulee');
    expect(r4.courses, hasLength(7),
        reason: 'les 7 courses annulées doivent être CONSTRUITES');
    for (final ZtCourse c in r4.courses) {
      expect(c.partants, isEmpty,
          reason: 'aucun partant publié : la course est conservée quand même');
    }

    // ── LA PERSISTANCE, OBSERVÉE ET NON SUPPOSÉE ─────────────────────────
    for (int numC = 1; numC <= 7; numC++) {
      final Map<String, Object?> ligne =
          await attendreCourse(reunion: kReunionAnnulee, course: numC);
      expect(ligne['statut'], 'COURSE_ANNULEE',
          reason: 'R${kReunionAnnulee}C$numC : statut PERSISTÉ, tel que le PMU '
              'le publie — non normalisé, non inventé');
      expect(ligne['date_course'], kDateCourse,
          reason: 'date produite par le producteur, pas par le test');
    }

    await attendreQuiescence();
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Y2 — S4 (L0) EST-ELLE RÉELLEMENT ABSENTE POUR UNE COURSE ANNULÉE ?
  //       Et S4 est-elle PRÉSENTE pour une course courue ? (contrôle croisé :
  //       sans lui, « S4 absente » pourrait n'être qu'un producteur aveugle)
  // ═════════════════════════════════════════════════════════════════════════

  test('Y2 — contrôle croisé : S4 absente pour l\'annulée, S4 PRÉSENTE pour '
      'la course courue de la même fixture', () async {
    await produire();

    final Map<String, Object?> annulee =
        await attendreCourse(reunion: kReunionAnnulee, course: 1);

    // La même fixture contient des réunions TERMINEE : elles DOIVENT produire
    // une archive L0. Si elles n'en produisaient pas, l'absence observée sur
    // l'annulée ne prouverait rien.
    final Map<String, Object?> courue =
        await attendreCourse(reunion: 1, course: 1);
    await attendreQuiescence();

    final String cleAnnulee = 'R${kReunionAnnulee}C1_18112026';
    final String cleCourue = 'R1C1_18112026';

    final List<List<int>>? l0Annulee =
        ArriveeOfficielleService.instance.arrivee(cleAnnulee);
    final List<List<int>>? l0Courue =
        ArriveeOfficielleService.instance.arrivee(cleCourue);

    // ignore: avoid_print
    print('[Y2-MESURE] statut annulée  = ${annulee['statut']} ; '
        'L0($cleAnnulee) = $l0Annulee');
    // ignore: avoid_print
    print('[Y2-MESURE] statut courue   = ${courue['statut']} ; '
        'L0($cleCourue) = ${l0Courue?.length} groupe(s)');

    expect(l0Annulee, isNull,
        reason: 'aucune arrivée ne peut exister pour une course annulée');
    expect(l0Courue, isNotNull,
        reason: 'TÉMOIN — la capture L0 fonctionne sur cette même fixture ; '
            'sans ce témoin, l\'absence ci-dessus serait ininterprétable');
    expect(l0Courue, isNotEmpty);
    expect(ArriveeOfficielleService.instance.derniereErreur, isNull,
        reason: 'aucune erreur de chargement L0 ne doit peser sur le verdict');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Y3 — R8 EST-IL RÉELLEMENT ACCESSIBLE ? (suppression effective)
  // ═════════════════════════════════════════════════════════════════════════

  test('Y3 — chaîne complète : R8 est ATTEIGNABLE et la suppression est '
      'RÉELLEMENT effectuée sur base isolée', () async {
    await produire();
    final Map<String, Object?> ligne =
        await attendreCourse(reunion: kReunionAnnulee, course: 1);
    await attendreQuiescence();

    // Le pronostic porte EXACTEMENT l'identité de la course persistée par le
    // producteur : elle est LUE depuis la ligne, jamais reconstruite.
    final String? cle = ligne['id'] as String?;
    expect(cle, isNotNull);

    await insererPronostic(
      empreinte: 'EMP_R4C1_ANNULEE',
      reunion: kReunionAnnulee,
      course: 1,
      cleCourse: cle,
    );
    expect(await depot.compterPronostics(), 1);

    // Toutes les autres conditions sont réunies : > 90 jours, aucun résultat
    // officiel, non archivé, S2 absente, S4 absente.
    final RapportPurge rapport = await purge.executerPassage(
      mode: ModePurge.execution,
      respecterIntervalle: false,
      maintenant: DateTime.utc(2027, 3, 1, 12),
    );

    // ignore: avoid_print
    print('[Y3-MESURE] examines=${rapport.examines} '
        'admissibles=${rapport.admissibles} supprimes=${rapport.supprimes} '
        'conserves=${rapport.conserves} parMotif=${rapport.parMotif} '
        'dependances=${rapport.dependances}');

    expect(rapport.erreur, isNull);
    expect(rapport.dependances['s2'], anyOf('sourcePrete', 'sourcePreteInjectee'));
    expect(rapport.dependances['l0'], anyOf('sourcePrete', 'sourcePreteInjectee'));
    expect(rapport.examines, 1);
    expect(rapport.admissibles, 1,
        reason: 'R8 doit être la branche retenue');
    expect(rapport.parMotif[MotifPurge.preuveAbsencePubliee.name], 1,
        reason: 'motif MESURÉ, pas déduit');
    expect(rapport.supprimes, 1, reason: 'SUPPRESSION RÉELLE sur base isolée');
    expect(await depot.compterPronostics(), 0,
        reason: 'la ligne a réellement disparu de SQLite');

    // INTÉGRITÉ : la table `courses` est intacte et le schéma inchangé.
    expect(await depot.compterCourses(), greaterThan(0));
    // ⚠️ CORRIGÉ APRÈS É4-C : le littéral `4` mesurait « le socle est en v4 ».
    //    É4-C l'a porté à 5 (exigence 8.1). Le CONTRAT visé ici reste entier et
    //    devient même plus strict : une SUPPRESSION DE LIGNES ne doit entraîner
    //    AUCUNE migration de schéma. On compare donc à `kVersionSchema`.
    expect(await depot.versionSchema(), kVersionSchema,
        reason: 'une purge de lignes ne doit jamais faire bouger la version du '
            'schéma');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Y4 — SIMULATION TEMPORELLE : LA FRONTIÈRE DES 90 JOURS
  // ═════════════════════════════════════════════════════════════════════════

  test('Y4 — bornes temporelles MESURÉES sur la date réelle de la fixture '
      '(2026-11-18), sans jamais la modifier', () async {
    await produire();
    final Map<String, Object?> ligne =
        await attendreCourse(reunion: kReunionAnnulee, course: 1);
    await attendreQuiescence();
    await insererPronostic(
      empreinte: 'EMP_R4C1_TEMPS',
      reunion: kReunionAnnulee,
      course: 1,
      cleCourse: ligne['id'] as String?,
    );

    // ── Cas 1 : au 4 décembre 2026 (16 jours) ⇒ conservation ─────────────
    RapportPurge r = await purge.executerPassage(
      mode: ModePurge.execution,
      respecterIntervalle: false,
      maintenant: DateTime.utc(2026, 12, 4, 15),
    );
    // ignore: avoid_print
    print('[Y4-MESURE] 2026-12-04 : examines=${r.examines} '
        'supprimes=${r.supprimes} mot=$r.parMotif');
    expect(r.supprimes, 0, reason: '16 jours : aucune suppression');
    expect(await depot.compterPronostics(), 1);

    // ── Cas 2 : à EXACTEMENT 90 jours (2027-02-16T23:59:59Z) ⇒ conservé ──
    // `kAgeMinimumJoursPurge = 90` et le test est `age <= 90 ⇒ tropRecent`.
    // La borne SQL est `date_course < now - 90 j` : la ligne est encore
    // HORS de la fenêtre, donc non candidate. Les deux mécanismes concordent.
    r = await purge.executerPassage(
      mode: ModePurge.execution,
      respecterIntervalle: false,
      maintenant: DateTime.utc(2027, 2, 16, 23, 59, 59),
    );
    // ignore: avoid_print
    print('[Y4-MESURE] 2027-02-16T23:59:59Z : examines=${r.examines} '
        'supprimes=${r.supprimes} mot=$r.parMotif');
    expect(r.supprimes, 0, reason: 'exactement 90 jours : conservation');
    expect(await depot.compterPronostics(), 1);

    // ── Cas 3 : au-delà (2027-02-17T00:00Z = 91 jours) ⇒ admissible ──────
    r = await purge.executerPassage(
      mode: ModePurge.execution,
      respecterIntervalle: false,
      maintenant: DateTime.utc(2027, 2, 17, 0, 0, 0),
    );
    // ignore: avoid_print
    print('[Y4-MESURE] 2027-02-17T00:00Z : examines=${r.examines} '
        'supprimes=${r.supprimes} mot=$r.parMotif');
    expect(r.supprimes, 1, reason: '91 jours : la borne est franchie');
    expect(await depot.compterPronostics(), 0);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Y5 — UNE INFORMATION OFFICIELLE CONTRADICTOIRE EMPÊCHE LA SUPPRESSION
  // ═════════════════════════════════════════════════════════════════════════

  test('Y5 — S2 présente sur une course annulée : contradictionS3S2, '
      'conservation, y compris après REDÉMARRAGE', () async {
    await produire();
    final Map<String, Object?> ligne =
        await attendreCourse(reunion: kReunionAnnulee, course: 1);
    await attendreQuiescence();

    await insererPronostic(
      empreinte: 'EMP_R4C1_CONTRADICTION',
      reunion: kReunionAnnulee,
      course: 1,
      cleCourse: ligne['id'] as String?,
    );
    await ecrireS2(reunion: kReunionAnnulee, course: 1);

    Future<void> verifier(String phase) async {
      final RapportPurge r = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
        maintenant: DateTime.utc(2027, 3, 1, 12),
      );
      // ignore: avoid_print
      print('[Y5-MESURE] $phase : supprimes=${r.supprimes} '
          'mot=${r.parMotif}');
      expect(r.supprimes, 0, reason: '$phase : une contradiction conserve');
      expect(r.parMotif[MotifPurge.contradictionS3S2.name], 1,
          reason: '$phase : la contradiction est NOMMÉE, pas fondue dans R1');
      expect(await depot.compterPronostics(), 1);
    }

    await verifier('avant redémarrage');
    await redemarrer();
    await verifier('après redémarrage');

    // Et si l'on retire l'information contradictoire, R8 redevient
    // accessible : la protection venait bien de la présence S2.
    ResultatOfficielRepository.instance.viderPourTest();
    await ResultatOfficielRepository.instance.charger();
    final RapportPurge r = await purge.executerPassage(
      mode: ModePurge.execution,
      respecterIntervalle: false,
      maintenant: DateTime.utc(2027, 3, 1, 12),
    );
    // ignore: avoid_print
    print('[Y5-MESURE] après retrait de S2 : supprimes=${r.supprimes} '
        'mot=${r.parMotif}');
    expect(r.supprimes, 1);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Y6 — MODIFICATION DU STATUT APRÈS COUP
  // ═════════════════════════════════════════════════════════════════════════

  test('Y6 — si le statut persisté cesse d\'être COURSE_ANNULEE, R8 devient '
      'inatteignable et le pronostic est CONSERVÉ', () async {
    await produire();
    final Map<String, Object?> ligne =
        await attendreCourse(reunion: kReunionAnnulee, course: 1);
    await attendreQuiescence();

    await insererPronostic(
      empreinte: 'EMP_R4C1_STATUT',
      reunion: kReunionAnnulee,
      course: 1,
      cleCourse: ligne['id'] as String?,
    );

    // Nouvelle acquisition officielle : la course est finalement COURUE.
    await depot.upsertCourse(
      id: ligne['id'] as String,
      dateCourse: kDateCourse,
      reunion: kReunionAnnulee,
      course: 1,
      source: 'PMU_PROGRAMME',
      hippodrome: 'AMIENS',
      statut: 'ARRIVEE_DEFINITIVE_COMPLETE',
    );

    final RapportPurge r = await purge.executerPassage(
      mode: ModePurge.execution,
      respecterIntervalle: false,
      maintenant: DateTime.utc(2027, 3, 1, 12),
    );
    // ignore: avoid_print
    print('[Y6-MESURE] statut écrasé : supprimes=${r.supprimes} '
        'mot=${r.parMotif}');
    expect(r.supprimes, 0, reason: 'la course a été courue : conservation');
    expect(r.parMotif[MotifPurge.courseCourue.name], 1);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Y7 — REPRODUCTIBILITÉ : TROIS EXÉCUTIONS INDÉPENDANTES DE LA CHAÎNE
  // ═════════════════════════════════════════════════════════════════════════

  test('Y7 — reproductibilité : 3 exécutions indépendantes produisent le '
      'même statut persisté pour les 7 courses', () async {
    for (int essai = 1; essai <= 3; essai++) {
      // Réinitialisation COMPLÈTE entre les essais : base neuve, cache vidé.
      await PontElo.instance.fermer();
      if (await dossier.exists()) await dossier.delete(recursive: true);
      dossier = await Directory.systemTemp.createTemp('e1c_chaine_r$essai');
      await PontElo.instance.ouvrir(racineForcee: dossier.path);
      depot = PontElo.instance.depotPourSauvegarde!;
      await depot.ouvrir();
      ZoneTurfService.viderCachePourResetComplet();
      ArriveeOfficielleService.instance.viderMemoireSeulement();
      ArriveeOfficielleService.instance.derniereErreur = null;
      await ArriveeOfficielleService.instance.charger();

      await produire();
      final List<String> statuts = <String>[];
      for (int numC = 1; numC <= 7; numC++) {
        final Map<String, Object?> l =
            await attendreCourse(reunion: kReunionAnnulee, course: numC);
        statuts.add('${l['statut']}');
      }
      await attendreQuiescence();

      // ignore: avoid_print
      print('[Y7-MESURE] essai $essai : $statuts');
      expect(statuts, List<String>.filled(7, 'COURSE_ANNULEE'),
          reason: 'essai $essai : résultat identique aux précédents');
    }
  });
}
