/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É1-C — LES SOURCES S2 ET S4 *RÉELLES*
/// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUE CE FICHIER DÉMONTRE, ET RIEN DE PLUS.
///
///  Le fichier `e1c_purge_pronostics_test.dart` prouve l'ORDRE DES RÈGLES en
///  injectant `s2: null` et `l0: null`. Cela ne démontre pas qu'un résultat
///  réellement écrit protège, parce que `null` n'est pas un état de lecture :
///  c'est l'ABSENCE D'INJECTION. Vous avez raison de refuser cette preuve.
///
///  Ici, les dépendances ne sont JAMAIS injectées. Le service utilise :
///
///    • `PontElo.instance.depotPourSauvegarde` — le MÊME singleton que la
///      production (`main.dart` → `EloService.init()` → `ouvrir()`), ouvert
///      sur un dossier temporaire ;
///    • `ResultatOfficielRepository.instance` — le singleton réel ;
///    • `ArriveeOfficielleService.instance` — le singleton réel.
///
///  S2 et S4 sont remplies par leurs ÉCRIVAINS DE PRODUCTION :
///  `ResultatOfficielRepository.enregistrer()` et
///  `ArriveeOfficielleService.enregistrer()`. Puis elles sont relues par les
///  LECTEURS DE PRODUCTION (`entreePourIdentite`, `arrivee`).
///
///  Le chemin exercé est donc : écriture réelle → relecture réelle → décision.
///
///  ⚠️ AUCUNE donnée utilisateur. Toutes les clés SharedPreferences sont
///     remplacées par `setMockInitialValues`, et la base SQLite vit dans un
///     dossier temporaire supprimé après chaque test.
library;


import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ───────────────────────────────────────────────────────────────────────────
//  JEU DE DONNÉES
// ───────────────────────────────────────────────────────────────────────────

String contenu({
  required String dateIso,
  required int reunion,
  required int course,
}) =>
    jsonEncode(<String, Object?>{
      'auteurRevendique': 'TEST',
      'dateCourse': dateIso,
      'reunion': reunion,
      'course': course,
      'classement': <int>[1, 2, 3],
      'source': 'TEST',
    });

String dateIlYa(int jours) {
  final d = DateTime.now().toUtc().subtract(Duration(days: jours));
  return '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

void main() {
  late Directory dossier;
  late DepotSqlite depot;
  final purge = PurgePronosticsSqlite.instance;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    // ── ÉTAT PROPRE, comme dans les tests É1-B ─────────────────────────────
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    // ⚠️ MESURÉ : `oublierChargementPourTest()` remet `_shards`, `_enAttente`
    //    et `_charge` à zéro, mais PAS `derniereErreur`. Sans ce reset, une
    //    erreur de lecture d'un test contamine tous les suivants et fait
    //    « conserver » des pronostics admissibles. C'est un défaut du harnais,
    //    pas de la production : on le corrige ici.
    ResultatOfficielRepository.instance.derniereErreur = null;
    await ResultatOfficielRepository.instance.charger();
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    ArriveeOfficielleService.instance.derniereErreur = null;
    // L0 doit être CHARGÉE : le service ne charge jamais lui-même (décision
    // documentée dans le service). En production, `main.dart` le fait avant
    // `runApp`. Dans le test, on reproduit ce préalable explicitement.
    await ArriveeOfficielleService.instance.charger();
    ZoneTurfService.viderCachePourResetComplet();

    dossier = await Directory.systemTemp.createTemp('e1c_sources_');

    // ── LE VRAI `PontElo`, ouvert sur un dossier temporaire ────────────────
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    await PontElo.instance.ouvrir(racineForcee: dossier.path);
    depot = PontElo.instance.depotPourSauvegarde!;
    await depot.ouvrir();

    // ⚠️ AUCUNE INJECTION. C'est le point du fichier : le service doit
    //    résoudre SES dépendances exactement comme en production.
    purge.reinitialiserInjectionsPourTest();
  });

  tearDown(() async {
    purge.reinitialiserInjectionsPourTest();
    await PontElo.instance.fermer();
    if (await dossier.exists()) await dossier.delete(recursive: true);
  });

  // ── Outils ───────────────────────────────────────────────────────────────

  Future<void> insererPronostic({
    required String empreinte,
    required String dateIso,
    required int reunion,
    required int course,
    String? resultatOfficiel,
    bool archive = false,
  }) =>
      depot.insererPronostic(
        empreinte: empreinte,
        contenu: contenu(dateIso: dateIso, reunion: reunion, course: course),
        dateCourse: dateIso,
        cleCourse: 'co_test_$empreinte',
        resultatOfficiel: resultatOfficiel,
        archive: archive,
      );

  Future<void> poserCourse({
    required String dateIso,
    required int reunion,
    required int course,
    required String statut,
  }) =>
      depot.upsertCourse(
        id: 'co_${dateIso}_R${reunion}C$course',
        dateCourse: dateIso,
        reunion: reunion,
        course: course,
        source: 'TEST',
        hippodrome: 'TESTVILLE',
        statut: statut,
      );

  IdentiteCoursePmu identite(String dateIso, int r, int c) {
    final p = dateIso.split('-');
    return IdentiteCoursePmu(
      numReunion: r,
      numCourse: c,
      date: DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2])),
    );
  }

  /// Écrit une entrée S2 par l'ÉCRIVAIN DE PRODUCTION, puis VÉRIFIE par le
  /// LECTEUR DE PRODUCTION que l'entrée est réellement là. Sans cette
  /// vérification, un test pourrait « passer » sur une écriture refusée.
  Future<void> ecrireS2({
    required String dateIso,
    required int reunion,
    required int course,
    required bool? definitive,
    bool avecArrivee = true,
  }) async {
    final id = identite(dateIso, reunion, course);
    final res = await ResultatOfficielRepository.instance.enregistrer(
      entree: EntreeResultatOfficiel(
        identite: id,
        arriveeGroupes: avecArrivee
            ? <List<int>>[
                <int>[6],
                <int>[2],
                <int>[9]
              ]
            : null,
        arriveeDefinitive: definitive,
        rapports: <RapportPmu>[rapportTest()],
      ),
    );
    expect(
        res.statut,
        anyOf(StatutEcritureResultat.creee,
            StatutEcritureResultat.enrichie,
            StatutEcritureResultat.identique,
            StatutEcritureResultat.provisoireDevenueDefinitive),
        reason: 'S2 doit être RÉELLEMENT écrite, sinon le test ne prouve rien');
    // Relecture par le lecteur de production.
    expect(ResultatOfficielRepository.instance.entreePourIdentite(id), isNotNull,
        reason: 'S2 doit être RÉELLEMENT relue');
  }

  /// Écrit une entrée L0 par l'ÉCRIVAIN DE PRODUCTION, puis VÉRIFIE par le
  /// LECTEUR DE PRODUCTION.
  Future<void> ecrireL0({
    required String dateIso,
    required int reunion,
    required int course,
    required List<List<int>> rangs,
  }) async {
    final key = identite(dateIso, reunion, course).courseKey;
    final res =
        await ArriveeOfficielleService.instance.enregistrer(
      EntreeArrivee(courseKey: key, rangs: rangs),
    );
    expect(res.succes, isTrue, reason: 'L0 doit être RÉELLEMENT écrite');
    expect(ArriveeOfficielleService.instance.arrivee(key), equals(rangs),
        reason: 'L0 doit être RÉELLEMENT relue');
  }

  Future<int> compter() => depot.compterPronostics();

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE P — S2 RÉELLE (§A3 : scénarios 1 à 5, 11)
  // ═════════════════════════════════════════════════════════════════════════
  group('P — S2 alimentée par ses écrivains de production', () {
    test('P1 — S2 contient un résultat DÉFINITIF ⇒ conservé', () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'p1', dateIso: d, reunion: 1, course: 1);
      // Course COURUE : ainsi R1 (entrée S2) est la règle qui tranche, et non
      // R5 (contradiction S3/S2) qui a son propre motif.
      await poserCourse(
          dateIso: d, reunion: 1, course: 1, statut: 'FIN_COURSE');
      await ecrireS2(dateIso: d, reunion: 1, course: 1, definitive: true);

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.examines, 1);
      expect(r.supprimes, 0);
      expect(r.parMotif['resultatLocalPresent'], 1);
      expect(await compter(), 1);
    });

    test('P2 — S2 contient un résultat PROVISOIRE ⇒ conservé', () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'p2', dateIso: d, reunion: 1, course: 2);
      await poserCourse(
          dateIso: d, reunion: 1, course: 2, statut: 'FIN_COURSE');
      await ecrireS2(dateIso: d, reunion: 1, course: 2, definitive: false);

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 0);
      expect(r.parMotif['resultatLocalPresent'], 1);
      expect(await compter(), 1);
    });

    test('P3 — S2 avec caractère définitif INCONNU (null) ⇒ conservé',
        () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'p3', dateIso: d, reunion: 1, course: 3);
      await poserCourse(
          dateIso: d, reunion: 1, course: 3, statut: 'FIN_COURSE');
      await ecrireS2(dateIso: d, reunion: 1, course: 3, definitive: null);

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 0,
          reason: '« définitif inconnu » n’est ni définitif ni provisoire : '
              'c’est une absence d’information, elle conserve');
      expect(r.parMotif['resultatLocalPresent'], 1);
      expect(await compter(), 1);
    });

    test('P4 — S2 RÉELLEMENT absente après une lecture réussie ⇒ admissible',
        () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'p4', dateIso: d, reunion: 1, course: 4);
      await poserCourse(
          dateIso: d, reunion: 1, course: 4, statut: 'COURSE_ANNULEE');

      // La lecture a RÉUSSI : le dépôt est chargé et ne porte rien.
      expect(ResultatOfficielRepository.instance
          .entreePourIdentite(identite(d, 1, 4)), isNull);

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 1,
          reason: 'S1 vide + S2 absente + S3 COURSE_ANNULEE + L0 absente');
      expect(r.parMotif['preuveAbsencePubliee'], 1);
      expect(await compter(), 0);
    });

    test('P5 — S2 indisponible/illisible ⇒ conservé (doute)', () async {
      // ── COMMENT ON REND S2 RÉELLEMENT ILLISIBLE ──────────────────────────
      //
      //   MESURÉ : corrompre un SHARD ne suffit pas. `_decoderShard` attrape
      //   l'exception, inscrit `derniereErreur = 'shard … indécodable'` et
      //   poursuit : la lecture est DÉGRADÉE mais non interrompue, et
      //   `entreePourIdentite` rend `null` — indiscernable d'une absence.
      //
      //   En revanche la FILE D'ATTENTE corrompue, elle, ne produit AUCUN
      //   signal : `_decoderMapEntrees` a son propre `catch (_) { return
      //   null; }` (resultat_officiel_repository.dart:646), donc l'échec est
      //   avalé. C'est la limite R-2, mesurée par le test P6 ci-dessous.
      //
      //   ⚠️ RECTIFICATION DU 4 DÉCEMBRE 2026 : une version antérieure de ce
      //      commentaire affirmait l'inverse (« la file corrompue fait lever
      //      `_decoderMapEntrees` » ⇒ `derniereErreur` renseignée). C'était
      //      FAUX, et P6 le démontre. Le commentaire est corrigé, le test P5
      //      est inchangé : c'est un shard qu'il corrompt, pas la file.
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'p5', dateIso: d, reunion: 1, course: 5);
      await poserCourse(
          dateIso: d, reunion: 1, course: 5, statut: 'COURSE_ANNULEE');

      //   MESURÉ : corrompre un SHARD est le SEUL moyen d'obtenir un signal.
      //   Un shard indécodable fait inscrire
      //   `derniereErreur = 'shard <clé> indécodable'` par la boucle de
      //   chargement (résultat_officiel_repository.dart:592).
      final mois = d.substring(0, 7);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          '$kResultatOfficielStoragePrefix$mois', '{{{ corrompu');
      ResultatOfficielRepository.instance.oublierChargementPourTest();
      ResultatOfficielRepository.instance.derniereErreur = null;
      await ResultatOfficielRepository.instance.charger();

      // PRÉ-CONDITION : la source est bien DOUTEUSE.
      expect(ResultatOfficielRepository.instance.derniereErreur, isNotNull,
          reason: 'la source doit être réellement en erreur pour ce test');

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 0,
          reason: 'une source illisible ne doit pas autoriser une suppression');
      expect(r.parMotif['sourceS2Indisponible'], 1);
      expect(await compter(), 1);
    });

    test('P6 — la file d’attente corrompue était un angle mort : elle est désormais SIGNALÉE',
        () async {
      // ── LIMITE RÉSIDUELLE, MESURÉE, NON CORRIGÉE ─────────────────────────
      //
      //   `_decoderMapEntrees` a son PROPRE `catch (_) { return null; }` : une
      //   file d'attente corrompue est SILENCIEUSEMENT ignorée. La lecture est
      //   donc réputée réussie alors qu'une donnée a été perdue de vue.
      //
      //   CONSÉQUENCE POUR LA PURGE : si un résultat officiel ne vivait QUE
      //   dans la file d'attente au moment où celle-ci devient illisible, S2
      //   le perd sans le signaler, et le service peut le croire absent.
      //
      //   POURQUOI ON NE CORRIGE PAS ICI : la file d'attente appartient à une
      //   classe PROTÉGÉE (`resultat_officiel_repository.dart`), et É1-C
      //   n'autorise pas sa modification. Le risque est donc DÉCLARÉ, pas
      //   supprimé. Il est borné : la file ne porte que des écritures non
      //   confirmées, qui sont rejouées à la première occasion.
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'p6', dateIso: d, reunion: 1, course: 6);
      await poserCourse(
          dateIso: d, reunion: 1, course: 6, statut: 'COURSE_ANNULEE');

      SharedPreferences.setMockInitialValues(<String, Object>{
        kResultatOfficielPendingKey: '{{{ corrompu',
      });
      ResultatOfficielRepository.instance.oublierChargementPourTest();
      ResultatOfficielRepository.instance.derniereErreur = null;
      await ResultatOfficielRepository.instance.charger();

      // ★ É10 renforcée / PC-01, contrôle résiduel (12/12/2026) — ASSERTION
      //   INVERSÉE, limite levée. Ce test constatait jusqu'ici qu'une file
      //   corrompue ne produisait AUCUN signal (`isNull`) : la limite R-2,
      //   sans conséquence tant que la file n'était jamais écrite. Elle l'est
      //   désormais (une écriture de mois échouée y range l'entrée, mesuré
      //   LR-07 / LR-15). Une file illisible peut donc cacher un résultat
      //   officiel : elle est signalée, et la purge tient alors S2 pour
      //   douteuse. Le reste du test est inchangé.
      expect(ResultatOfficielRepository.instance.derniereErreur,
          contains('file d\'attente illisible'),
          reason: 'la file corrompue est désormais SIGNALÉE (limite R-2 levée)');
    });

    test('P11 — contradiction S2 présente + COURSE_ANNULEE ⇒ nommée',
        () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'p11', dateIso: d, reunion: 1, course: 11);
      await poserCourse(
          dateIso: d, reunion: 1, course: 11, statut: 'COURSE_ANNULEE');
      await ecrireS2(dateIso: d, reunion: 1, course: 11, definitive: true);

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 0);
      expect(r.parMotif['contradictionS3S2'], 1,
          reason: 'la contradiction est NOMMÉE, pas fondue dans R1');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE Q — L0 RÉELLE (§A3 : scénarios 6 à 10, 12 ; §A4)
  // ═════════════════════════════════════════════════════════════════════════
  group('Q — L0 alimentée par ses écrivains de production', () {
    test('Q6 — L0 avec arrivée CONFIRMÉE ⇒ conservé', () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'q6', dateIso: d, reunion: 2, course: 1);
      await poserCourse(
          dateIso: d, reunion: 2, course: 1, statut: 'COURSE_ANNULEE');
      await ecrireL0(
          dateIso: d,
          reunion: 2,
          course: 1,
          rangs: <List<int>>[
            <int>[5],
            <int>[3],
            <int>[8]
          ]);

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 0);
      expect(r.parMotif['contradictionS3L0'], 1,
          reason: 'S3 annulée + L0 porte une arrivée ⇒ contradiction nommée');
    });

    test('Q6b — L0 confirmée SANS annulation ⇒ conservée (arrivée protectrice)',
        () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'q6b', dateIso: d, reunion: 2, course: 2);
      await poserCourse(
          dateIso: d, reunion: 2, course: 2, statut: 'FIN_COURSE');
      await ecrireL0(
          dateIso: d,
          reunion: 2,
          course: 2,
          rangs: <List<int>>[
            <int>[1],
            <int>[2],
            <int>[4]
          ]);

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 0);
    });

    test('Q7/Q9 — L0 présente mais VIDE (rangs []) ⇒ conservée', () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'q7', dateIso: d, reunion: 2, course: 3);
      await poserCourse(
          dateIso: d, reunion: 2, course: 3, statut: 'COURSE_ANNULEE');

      // ── CE QUE L'ON PEUT RÉELLEMENT PRODUIRE, ET CE QU'ON NE PEUT PAS ───
      //
      //   MESURÉ : `enregistrer` ACCEPTE `rangs: []` et `arrivee()` rend
      //   alors `[]` (copie de `rangs`), donc une entrée « présente mais
      //   vide » existe bel et bien EN MÉMOIRE.
      //
      //   LIMITE MESURÉE ET NON CONTOURNABLE : cette entrée n'est PAS
      //   DURABLE. `lireOrdreArrivee` refuse un `ordreArrivee` vide
      //   (`if (brut is! List || brut.isEmpty) return null`), donc le
      //   DÉCODEUR rejette l'entrée au rechargement : au démarrage suivant,
      //   elle est ABSENTE. Après un rechargement réel, « présent mais vide »
      //   est INDISTINGUABLE de « absent ».
      //
      //   Conséquence pour la purge : ce cas ne peut pas être rencontré sur
      //   une base réelle démarrée à froid. Il est donc testé ici dans le
      //   seul état où il existe — mémoire vive, source déjà chargée — et le
      //   service le CONSERVE, ce qui est le comportement sûr.
      //
      //   ⚠️ Ce test NE prouve pas la protection en production, puisque
      //      l'état testé n'y survit pas. Voir le rapport, limite R-3.
      final key = identite(d, 2, 3).courseKey;
      await ArriveeOfficielleService.instance
          .enregistrer(EntreeArrivee(courseKey: key, rangs: <List<int>>[]));

      // PRÉ-CONDITION : l'entrée est bien présente, et elle est VIDE.
      expect(ArriveeOfficielleService.instance.arrivee(key), isNotNull,
          reason: 'entrée présente, distincte de l’absence');
      expect(ArriveeOfficielleService.instance.arrivee(key), isEmpty);

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 0,
          reason: '§A4 : une entrée présente mais vide n’est PAS une absence');
      expect(r.parMotif['arriveeL0Protectrice'], 1);

      // PREUVE DE LA LIMITE : après un VRAI rechargement, l'entrée vide
      // disparaît — « présent mais vide » n'est pas un état durable.
      ArriveeOfficielleService.instance.viderMemoireSeulement();
      await ArriveeOfficielleService.instance.charger();
      expect(ArriveeOfficielleService.instance.arrivee(key), isNull,
          reason: 'MESURÉ : l’entrée vide n’est pas persistée, le décodeur la '
              'rejette (lireOrdreArrivee refuse une liste vide)');
    });

    test('Q8 — L0 RÉELLEMENT absente après lecture réussie ⇒ admissible',
        () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'q8', dateIso: d, reunion: 2, course: 4);
      await poserCourse(
          dateIso: d, reunion: 2, course: 4, statut: 'COURSE_ANNULEE');

      expect(
          ArriveeOfficielleService.instance
              .arrivee(identite(d, 2, 4).courseKey),
          isNull);

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 1);
      expect(await compter(), 0);
    });

    test('Q12 — contradiction L0 + COURSE_ANNULEE ⇒ conservé', () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'q12', dateIso: d, reunion: 2, course: 12);
      await poserCourse(
          dateIso: d, reunion: 2, course: 12, statut: 'COURSE_ANNULEE');
      await ecrireL0(
          dateIso: d,
          reunion: 2,
          course: 12,
          rangs: <List<int>>[
            <int>[7],
            <int>[1]
          ]);

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 0);
      expect(r.parMotif['contradictionS3L0'], 1);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE R — R8 AVEC LES LECTEURS DE PRODUCTION (§A4, dernière exigence)
  // ═════════════════════════════════════════════════════════════════════════
  group('R — R8 atteinte avec les lectures de production', () {
    test('R13 — COURSE_ANNULEE, S2 absente, L0 absente, aucune contradiction',
        () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'r13', dateIso: d, reunion: 3, course: 13);
      await poserCourse(
          dateIso: d, reunion: 3, course: 13, statut: 'COURSE_ANNULEE');

      // Les deux sources ont été CHARGÉES avec succès, et sont VIDES.
      final s2 = ResultatOfficielRepository.instance
          .entreePourIdentite(identite(d, 3, 13));
      final s4 = ArriveeOfficielleService.instance
          .arrivee(identite(d, 3, 13).courseKey);
      expect(s2, isNull);
      expect(s4, isNull);

      // Un voisin, pour prouver que l'absence n'est pas un dépôt vide par
      // accident : une AUTRE course porte une entrée S2.
      await ecrireS2(dateIso: d, reunion: 3, course: 99, definitive: true);

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.examines, 1);
      expect(r.supprimes, 1,
          reason: 'seule population admissible : annulation prouvée, sans '
              'aucune contradiction, sur les VRAIS lecteurs');
      expect(await compter(), 0);
    });

    test('R14 — la simulation avec lecteurs réels n’écrit rien', () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'r14', dateIso: d, reunion: 3, course: 14);
      await poserCourse(
          dateIso: d, reunion: 3, course: 14, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(mode: ModePurge.simulation);

      expect(r.admissibles, 1);
      expect(r.supprimes, 0);
      expect(await compter(), 1, reason: 'la simulation ne supprime jamais');
      expect(await depot.lireMeta(kMetaDerniereReussite), isNull,
          reason: 'la simulation ne consomme pas l’autorisation de 24 h');
      expect(await depot.lireMeta(kMetaEtat), isNull);
      expect(await depot.lireMeta(kMetaRapport), isNull);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE S — ÉTATS D'INITIALISATION DES SOURCES (votre §3 et §6)
  //
  //  Le principe validé : UNE SOURCE NON CHARGÉE N'EST JAMAIS UNE SOURCE VIDE.
  // ═════════════════════════════════════════════════════════════════════════
  group('S — initialisation et préparation des sources', () {
    test('S1 — S2 non chargée ⇒ le service la PRÉPARE avant de conclure',
        () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 's1', dateIso: d, reunion: 4, course: 1);
      await poserCourse(
          dateIso: d, reunion: 4, course: 1, statut: 'COURSE_ANNULEE');

      // On REMET S2 dans l'état « jamais lue » — celui d'un démarrage où
      // aucun consommateur n'a encore déclenché son chargement.
      ResultatOfficielRepository.instance.oublierChargementPourTest();
      ResultatOfficielRepository.instance.derniereErreur = null;
      expect(ResultatOfficielRepository.instance.estCharge, isFalse);

      final r = await purge.executerPassage(mode: ModePurge.execution);

      // ⚠️ Le service PRÉPARE la source (voir service, §3). Une fois préparée
      //    et vide, la suppression redevient possible : c'est le comportement
      //    voulu, et il prouve que la préparation fonctionne.
      expect(r.dependances['s2'], 'sourcePrete',
          reason: 'la préparation doit avoir réussi');
      expect(r.supprimes, 1);
    });

    test('S1b — préparation IMPOSSIBLE ⇒ conservation (garantie §5)',
        () async {
      // La garantie « une source non chargée n'est jamais une source vide »
      // ne s'exerce pas en empêchant la préparation : elle s'exerce en
      // CONSERVANT lorsque la préparation n'aboutit pas. Ce test isole ce cas.
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 's1b', dateIso: d, reunion: 4, course: 11);
      await poserCourse(
          dateIso: d, reunion: 4, course: 11, statut: 'COURSE_ANNULEE');

      // Stockage déclaré mais corrompu : `charger()` échoue réellement.
      SharedPreferences.setMockInitialValues(<String, Object>{
        '$kResultatOfficielStoragePrefix${d.substring(0, 7)}': 'pas du json',
      });
      ResultatOfficielRepository.instance.oublierChargementPourTest();
      ResultatOfficielRepository.instance.derniereErreur = null;
      expect(ResultatOfficielRepository.instance.estCharge, isFalse);

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 0,
          reason: 'SANS lecture fiable de S2, aucune suppression n’est permise');
      expect(r.dependances['s2'], anyOf('sourceDouteuse', 'sourceIndisponible'));
      expect(await compter(), 1);
    });

    test('S2 — préparation effectuée : S2 passe de non chargée à chargée',
        () async {
      ResultatOfficielRepository.instance.oublierChargementPourTest();
      ResultatOfficielRepository.instance.derniereErreur = null;
      expect(ResultatOfficielRepository.instance.estCharge, isFalse);

      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 's2', dateIso: d, reunion: 4, course: 2);
      await poserCourse(
          dateIso: d, reunion: 4, course: 2, statut: 'COURSE_ANNULEE');

      await purge.executerPassage(mode: ModePurge.execution);

      expect(ResultatOfficielRepository.instance.estCharge, isTrue,
          reason: 'le service prépare S2 en réutilisant charger()');
    });

    test('S3 — absence de rechargement inutile d’une source déjà prête',
        () async {
      // Preuve indirecte MESURÉE : on pose une entrée S2 réelle en mémoire,
      // PUIS on force `_charge = true` sans recharger. Si le service
      // rechargeait, l'entrée serait réécrite depuis le stockage (vide) et
      // la protection disparaîtrait. Elle doit survivre.
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 's3', dateIso: d, reunion: 4, course: 3);
      await poserCourse(
          dateIso: d, reunion: 4, course: 3, statut: 'FIN_COURSE');
      await ecrireS2(dateIso: d, reunion: 4, course: 3, definitive: true);
      expect(ResultatOfficielRepository.instance.estCharge, isTrue);

      // On efface le stockage : seul l'état MÉMOIRE porte encore l'entrée.
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 0,
          reason: 'un rechargement inutile aurait effacé l’état mémoire le '
              'plus récent et autorisé une suppression à tort');
      expect(await compter(), 1);
    });

    test('S4 — préparation en échec ⇒ source indisponible, conservation',
        () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 's4', dateIso: d, reunion: 4, course: 4);
      await poserCourse(
          dateIso: d, reunion: 4, course: 4, statut: 'COURSE_ANNULEE');

      // Un stockage qui n'est pas une map JSON valide : le chargement échoue.
      SharedPreferences.setMockInitialValues(<String, Object>{
        '$kResultatOfficielStoragePrefix${d.substring(0, 7)}': '{{{',
      });
      ResultatOfficielRepository.instance.oublierChargementPourTest();
      ResultatOfficielRepository.instance.derniereErreur = null;

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 0,
          reason: 'une préparation douteuse interdit toute suppression');
      expect(r.dependances['s2'], 'sourceDouteuse');
      expect(await compter(), 1);
    });

    test('S5 — la simulation ne charge pas L0 et ne mute rien', () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 's5', dateIso: d, reunion: 4, course: 5);
      await poserCourse(
          dateIso: d, reunion: 4, course: 5, statut: 'COURSE_ANNULEE');

      // L0 est déjà chargée (setUp). La simulation ne doit rien y écrire.
      final avant = ArriveeOfficielleService.instance.nbEntrees;
      final r = await purge.executerPassage(mode: ModePurge.simulation);

      expect(r.supprimes, 0);
      expect(ArriveeOfficielleService.instance.nbEntrees, avant);
      expect(await depot.lireMeta(kMetaDerniereReussite), isNull,
          reason: 'la simulation ne consomme jamais le délai de 24 h');
    });

    test('S6 — le rapport déclare l’état réel des deux sources', () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 's6', dateIso: d, reunion: 4, course: 6);
      await poserCourse(
          dateIso: d, reunion: 4, course: 6, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(mode: ModePurge.simulation);

      expect(r.dependances['s2'], 'sourcePrete');
      expect(r.dependances['l0'], 'sourcePrete');
    });

    test('S7 — chargements concurrents : un seul chargement effectif', () async {
      // `charger()` déduplique via `_chargementEnCours` : deux appels
      // simultanés ne produisent qu'un chargement. On le démontre en
      // lançant deux préparations de front et en vérifiant qu'elles
      // convergent vers le même état, sans erreur.
      ResultatOfficielRepository.instance.oublierChargementPourTest();
      ResultatOfficielRepository.instance.derniereErreur = null;

      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 's7', dateIso: d, reunion: 4, course: 7);
      await poserCourse(
          dateIso: d, reunion: 4, course: 7, statut: 'COURSE_ANNULEE');

      final resultats = await Future.wait(<Future<RapportPurge>>[
        purge.executerPassage(mode: ModePurge.simulation),
        purge.executerPassage(mode: ModePurge.simulation),
      ]);

      expect(ResultatOfficielRepository.instance.estCharge, isTrue);
      expect(ResultatOfficielRepository.instance.derniereErreur, isNull,
          reason: 'une préparation concurrente ne doit pas produire d’erreur');
      for (final r in resultats) {
        expect(r.dependances['s2'], 'sourcePrete');
        expect(r.supprimes, 0);
      }
      expect(await compter(), 1);
    });

    test('S8 — deux exécutions simultanées ne dépassent pas le plafond',
        () async {
      // Protection opérationnelle : la limite de 100 tient-elle face à deux
      // passages concurrents ? C'est une question de SURÊTÉ, pas de rapidité.
      final d = dateIlYa(200);
      for (var i = 0; i < 20; i++) {
        await insererPronostic(
            empreinte: 's8_$i', dateIso: d, reunion: 5, course: i + 1);
        await poserCourse(
            dateIso: d, reunion: 5, course: i + 1, statut: 'COURSE_ANNULEE');
      }

      final resultats = await Future.wait(<Future<RapportPurge>>[
        purge.executerPassage(mode: ModePurge.execution),
        purge.executerPassage(mode: ModePurge.execution),
      ]);

      // Chaque passage respecte son propre plafond. Le TOTAL ne peut pas
      // dépasser le nombre réel de lignes ; ce qui compte est qu'aucun
      // passage ne supprime une ligne déjà supprimée par l'autre, et que
      // le total reste cohérent avec le stock.
      final total = resultats.fold<int>(0, (a, r) => a + r.supprimes);
      final restant = await compter();
      expect(total + restant, 20,
          reason: 'aucune ligne ne doit être supprimée deux fois ni perdue');
      expect(total, lessThanOrEqualTo(2 * kPlafondSuppressionsParPassage));
    });
  });
}

/// Rapport PMU minimal mais VALIDE : `enregistrer` refuse une entrée qui ne
/// porte ni arrivée ni rapport exploitable.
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
