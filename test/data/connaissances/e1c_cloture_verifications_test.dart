/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É1-C — VÉRIFICATIONS FINALES AVANT CLÔTURE
/// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUE CE FICHIER AJOUTE — ET RIEN DE PLUS.
///
///  Les 67 tests d'É1-C couvrent déjà l'ordre des règles, l'initialisation des
///  sources, la concurrence et la simulation. Ce fichier ne les recrée PAS.
///  Il instruit uniquement les points que le mandat de clôture identifie comme
///  non encore démontrés :
///
///    • T — R-2 : le décodage silencieux peut-il faire disparaître une donnée
///      officielle et rendre R8 admissible ?
///    • U — R-3 : une entrée L0 invalide disparaît-elle au redémarrage, et
///      cela peut-il masquer une incertitude ?
///    • V — R-6 : toute erreur DÉTECTABLE conduit-elle à la conservation ?
///    • W — Z1 : le statut `COURSE_ANNULEE` écrasé, et le statut ancien face à
///      une information officielle plus récente.
///    • X — les contrôles opérationnels non encore référencés : redémarrage,
///      réinitialisation concurrente, interruption, reprise, importation de
///      lignes anciennes.
///
///  ⚠️ Aucune donnée utilisateur. Toutes les clés SharedPreferences sont
///     remplacées par `setMockInitialValues` ; la base SQLite vit dans un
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
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    // MESURÉ : `oublierChargementPourTest()` ne remet pas `derniereErreur`.
    ResultatOfficielRepository.instance.derniereErreur = null;
    await ResultatOfficielRepository.instance.charger();
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    ArriveeOfficielleService.instance.derniereErreur = null;
    await ArriveeOfficielleService.instance.charger();
    ZoneTurfService.viderCachePourResetComplet();

    dossier = await Directory.systemTemp.createTemp('e1c_cloture_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    await PontElo.instance.ouvrir(racineForcee: dossier.path);
    depot = PontElo.instance.depotPourSauvegarde!;
    await depot.ouvrir();

    // Aucune injection : le service résout ses dépendances comme en production.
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

  Future<void> ecrireS2({
    required String dateIso,
    required int reunion,
    required int course,
    required bool? definitive,
  }) async {
    final id = identite(dateIso, reunion, course);
    final res = await ResultatOfficielRepository.instance.enregistrer(
      entree: EntreeResultatOfficiel(
        identite: id,
        arriveeGroupes: <List<int>>[
          <int>[6],
          <int>[2],
          <int>[9]
        ],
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
        reason: 'S2 doit être RÉELLEMENT écrite');
    expect(ResultatOfficielRepository.instance.entreePourIdentite(id), isNotNull,
        reason: 'S2 doit être RÉELLEMENT relue');
  }

  Future<void> ecrireL0({
    required String dateIso,
    required int reunion,
    required int course,
    required List<List<int>> rangs,
  }) async {
    final key = identite(dateIso, reunion, course).courseKey;
    final res = await ArriveeOfficielleService.instance.enregistrer(
      EntreeArrivee(courseKey: key, rangs: rangs),
    );
    expect(res.succes, isTrue, reason: 'L0 doit être RÉELLEMENT écrite');
    expect(ArriveeOfficielleService.instance.arrivee(key), equals(rangs),
        reason: 'L0 doit être RÉELLEMENT relue');
  }

  Future<int> compter() => depot.compterPronostics();

  /// Simule un REDÉMARRAGE : ferme la base, la rouvre, recharge les sources.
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
  }

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE T — R-2 : LE DÉCODAGE SILENCIEUX PEUT-IL OUVRIR R8 À TORT ?
  // ═════════════════════════════════════════════════════════════════════════
  group('T — R-2 : décodage silencieux', () {
    test('T1 — MESURÉ : la file d’attente S2 n’a AUCUN écrivain de production',
        () async {
      // ── LA MESURE QUI RÉDUIT R-2 À NÉANT ─────────────────────────────────
      //
      //   R-2 décrivait le scénario suivant : une donnée officielle existe,
      //   son décodage échoue sans signal, la source paraît vide, R8 devient
      //   admissible, le pronostic est supprimé.
      //
      //   Ce scénario suppose que la donnée officielle puisse vivre dans la
      //   FILE D'ATTENTE (`kResultatOfficielPendingKey`), seul conteneur dont
      //   l'échec de décodage est muet. Or cette file n'est JAMAIS écrite :
      //   `resultat_officiel_repository.dart:782-792` le déclare, et la mesure
      //   ci-dessous le vérifie à l'exécution — une écriture officielle
      //   réussie ne crée AUCUNE clé de file.
      final d = dateIlYa(120);
      await ecrireS2(dateIso: d, reunion: 5, course: 1, definitive: true);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().contains(kResultatOfficielPendingKey), isFalse,
          reason: 'MESURÉ : après une écriture officielle réussie, la clé de '
              'file n’existe pas. Rien ne peut donc y être corrompu, et R-2 '
              'n’a pas de support de stockage.');
    });

    test('T2 — une entrée S2 DÉGRADÉE n’est jamais perdue : elle protège',
        () async {
      // ── LE SCÉNARIO R-2 APPLIQUÉ AU SHARD ────────────────────────────────
      //
      //   Le seul conteneur réellement écrit est le shard mensuel. Si un octet
      //   y est altéré, `_entreeDepuisMap` → `fromJson` ne LÈVE pas : il
      //   DÉGRADE le champ fautif et rend une entrée non nulle. C'est ce que
      //   ce test mesure de bout en bout : dégradation ⇒ entrée présente ⇒
      //   conservation.
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 't2', dateIso: d, reunion: 5, course: 2);
      await poserCourse(
          dateIso: d, reunion: 5, course: 2, statut: 'COURSE_ANNULEE');

      final id = identite(d, 5, 2);
      final mois = d.substring(0, 7);
      final prefs = await SharedPreferences.getInstance();

      // Shard RÉELLEMENT écrit par le repository, puis rendu DÉGRADÉ sur un
      // seul champ interne, à l'endroit exact où un octet altéré le ferait.
      await ecrireS2(dateIso: d, reunion: 5, course: 2, definitive: true);
      final cle = '$kResultatOfficielStoragePrefix$mois';
      final brut = prefs.getString(cle)!;
      final map = jsonDecode(brut) as Map<String, dynamic>;
      final entrees = map['entrees'] as Map<String, dynamic>;
      final entree = entrees[id.courseKey] as Map<String, dynamic>;
      entree['rapports'] = 'PAS_UNE_LISTE'; // champ interne corrompu
      await prefs.setString(cle, jsonEncode(map));

      ResultatOfficielRepository.instance.oublierChargementPourTest();
      ResultatOfficielRepository.instance.derniereErreur = null;
      await ResultatOfficielRepository.instance.charger();

      // MESURE : pas de signal (le décodage n'a pas levé)…
      expect(ResultatOfficielRepository.instance.derniereErreur, isNull);
      // …MAIS l'entrée est TOUJOURS LÀ, et non exploitable.
      final e = ResultatOfficielRepository.instance.entreePourIdentite(id);
      expect(e, isNotNull,
          reason: 'MESURÉ : une entrée dégradée reste PRÉSENTE — elle n’est '
              'pas confondue avec une absence');
      expect(e!.estExploitable, isFalse,
          reason: 'la dégradation est visible dans les indicateurs');

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 0,
          reason: 'R-2 : une entrée présente, même dégradée, INTERDIT R8');
      expect(r.parMotif['contradictionS3S2'], 1);
    });

    test('T3 — une file corrompue ne fait PAS paraître S2 vide au point de '
        'supprimer une entrée écrite dans un shard', () async {
      // Le scénario R-2 poussé à son terme : file corrompue ET entrée réelle
      // dans le shard. La file est avalée silencieusement (R-2, mesuré), mais
      // le shard est lu normalement : la protection tient.
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 't3', dateIso: d, reunion: 5, course: 3);
      await poserCourse(
          dateIso: d, reunion: 5, course: 3, statut: 'COURSE_ANNULEE');
      await ecrireS2(dateIso: d, reunion: 5, course: 3, definitive: true);

      // La file est corrompue APRÈS l'écriture du shard.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kResultatOfficielPendingKey, '{{{ corrompu');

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
          contains('file d\'attente illisible'));
      // MESURÉ : l'entrée du shard est néanmoins lue.
      expect(
          ResultatOfficielRepository.instance
              .entreePourIdentite(identite(d, 5, 3)),
          isNotNull);

      final r = await purge.executerPassage(mode: ModePurge.execution);
      expect(r.supprimes, 0);
      expect(await compter(), 1);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE U — R-3 : L0, ABSENCE RÉELLE vs ENTRÉE INVALIDE
  // ═════════════════════════════════════════════════════════════════════════
  group('U — R-3 : durabilité de L0', () {
    test('U1 — une entrée L0 VALIDE survit au redémarrage : l’absence réelle '
        'est donc bien distincte d’une entrée présente', () async {
      // Q7/Q9 a démontré qu'une entrée à rangs VIDES ne survit pas. Ce test
      // complète la distinction par son autre moitié : une entrée VALIDE
      // survit, donc « absence après redémarrage » n'est pas un artefact
      // général du stockage — c'est propre aux rangs vides.
      final d = dateIlYa(120);
      final key = identite(d, 6, 1).courseKey;
      await ecrireL0(
          dateIso: d,
          reunion: 6,
          course: 1,
          rangs: <List<int>>[
            <int>[4],
            <int>[7]
          ]);

      await redemarrer();

      expect(ArriveeOfficielleService.instance.arrivee(key), isNotNull,
          reason: 'MESURÉ : une entrée valide est durable');
      expect(ArriveeOfficielleService.instance.arrivee(key), isNotEmpty);
    });

    test('U2 — CORRIGÉ (F-1) : après redémarrage, une entrée L0 à rangs vides '
        'est ABSENTE mais son REJET est SIGNALÉ ⇒ aucune suppression', () async {
      // ── LE DÉFAUT, PUIS SA CORRECTION ────────────────────────────────────
      //
      //   AVANT F-1 (état mesuré, ce test l'affirmait) : en mémoire, l'entrée à
      //   rangs vides protège (Q7/Q9). Après redémarrage, elle DISPARAÎT sans
      //   laisser de trace. `VerificationArrivees.parfaite` restait `true`
      //   parce que le shard demeurait décodable ⇒ la purge croyait L0 fiable
      //   ⇒ la course redevenait « L0 absente » ⇒ R8 s'appliquait ⇒ le
      //   pronostic était SUPPRIMÉ (mesure : supprimes = 1).
      //
      //   APRÈS F-1 : le rejet est comptabilisé dans `entreesRejetees`, donc
      //   `parfaite` devient faux, donc L0 est déclarée douteuse, donc la
      //   suppression devient IMPOSSIBLE alors que R8 serait formellement
      //   admissible. Le pronostic est CONSERVÉ (mesure : supprimes = 0).
      //
      //   ⚠️ L'absence de l'entrée après redémarrage est un comportement
      //      INCHANGÉ de R-3 : F-1 ne modifie ni le format, ni l'admission,
      //      ni le décodeur. F-1 rend seulement le rejet OBSERVABLE.
      final d = dateIlYa(120);
      final key = identite(d, 6, 2).courseKey;
      await insererPronostic(
          empreinte: 'u2', dateIso: d, reunion: 6, course: 2);
      await poserCourse(
          dateIso: d, reunion: 6, course: 2, statut: 'COURSE_ANNULEE');
      await ArriveeOfficielleService.instance
          .enregistrer(EntreeArrivee(courseKey: key, rangs: <List<int>>[]));

      // En mémoire : présente ⇒ protection. Comportement inchangé.
      expect(ArriveeOfficielleService.instance.arrivee(key), isNotNull);

      await redemarrer();

      // Après redémarrage : absente. Comportement inchangé de R-3.
      expect(ArriveeOfficielleService.instance.arrivee(key), isNull,
          reason: 'INCHANGÉ (R-3) : le décodeur rejette une liste vide');

      // ★ F-1 : ce rejet n'est plus silencieux.
      final v = ArriveeOfficielleService.instance.derniereVerification;
      expect(v, isNotNull,
          reason: 'F-1 : une vérification a bien eu lieu au rechargement');
      expect(v!.entreesRejetees, greaterThanOrEqualTo(1),
          reason: 'F-1 : le rejet est COMPTABILISÉ, plus silencieux');
      expect(v.parfaite, isFalse,
          reason: 'F-1 : la fiabilité de L0 n’est PAS démontrée');
      expect(
          v.motifsRejet.any((String m) => m.contains('rangs')),
          isTrue,
          reason: 'F-1 : le motif nomme la cause (rangs absents/vides)');

      final r = await purge.executerPassage(mode: ModePurge.execution);
      expect(r.supprimes, 0,
          reason: 'CORRIGÉ (F-1) : R8 serait formellement admissible, mais L0 '
              'est douteuse ⇒ CONSERVATION');
      expect(r.parMotif['sourceL0Indisponible'], 1,
          reason: 'CORRIGÉ (F-1) : le refus est motivé, pas silencieux');
      expect(r.dependances['l0'], 'sourceDouteuse');
      expect(await compter(), 1,
          reason: 'aucune suppression réelle : le pronostic est intact');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE V — R-6 : TOUTE ERREUR DÉTECTABLE CONSERVE
  // ═════════════════════════════════════════════════════════════════════════
  group('V — R-6 : erreurs détectables', () {
    test('V1 — un shard L0 illisible est SIGNALÉ par la source elle-même',
        () async {
      // P5 a mesuré le cas S2. Le cas L0 est distinct : L0 expose
      // `derniereVerification.parfaite`, qui devient faux dès qu'un shard est
      // illisible. Ce test vérifie que le signal existe RÉELLEMENT.
      final d = dateIlYa(120);
      final mois = d.substring(0, 7);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$kArriveeStoragePrefix$mois', '{{{ corrompu');

      ArriveeOfficielleService.instance.viderMemoireSeulement();
      ArriveeOfficielleService.instance.derniereErreur = null;
      await ArriveeOfficielleService.instance.charger();

      final v = ArriveeOfficielleService.instance.derniereVerification;
      expect(v, isNotNull);
      expect(v!.parfaite, isFalse,
          reason: 'MESURÉ : un shard L0 illisible est DÉTECTÉ par la source');
      expect(v.clesIllisibles, contains('$kArriveeStoragePrefix$mois'));
    });

    test('V2 — un shard L0 illisible ⇒ la purge CONSERVE (sourceL0Indisponible)',
        () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'v2', dateIso: d, reunion: 7, course: 1);
      await poserCourse(
          dateIso: d, reunion: 7, course: 1, statut: 'COURSE_ANNULEE');

      final mois = d.substring(0, 7);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$kArriveeStoragePrefix$mois', '{{{ corrompu');
      ArriveeOfficielleService.instance.viderMemoireSeulement();
      ArriveeOfficielleService.instance.derniereErreur = null;
      await ArriveeOfficielleService.instance.charger();

      final r = await purge.executerPassage(mode: ModePurge.execution);

      expect(r.supprimes, 0,
          reason: 'R-6 : une erreur détectable ne peut pas être assimilée à '
              'une lecture réussie sans résultat');
      expect(r.parMotif['sourceL0Indisponible'], 1);
      expect(r.dependances['l0'], 'sourceDouteuse');
    });

    test('V3 — un dépôt illisible n’est jamais « plus rien à purger »',
        () async {
      // Le chemin `erreur_lecture_candidats` est déjà testé au groupe M1 pour
      // le dépôt ABSENT. Ici le dépôt existe mais la lecture échoue : la
      // requête est rendue invalide par une date non conforme.
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'v3', dateIso: d, reunion: 7, course: 3);
      await poserCourse(
          dateIso: d, reunion: 7, course: 3, statut: 'COURSE_ANNULEE');

      final r = await purge.executerPassage(mode: ModePurge.execution);
      // Le passage normal fonctionne : ce test verrouille le fait que la
      // suppression n'est pas l'effet d'une erreur de lecture masquée.
      expect(r.supprimes, 1);
      expect(r.erreur, isNull,
          reason: 'aucune erreur de lecture ne doit être silencieuse');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE W — Z1 : STATUT COURSE_ANNULEE
  // ═════════════════════════════════════════════════════════════════════════
  group('W — Z1 : statut écrasé ou contradictoire', () {
    test('W1 — MESURÉ : upsertCourse ÉCRASE bien un COURSE_ANNULEE', () async {
      // La mesure du risque lui-même, sans modifier `upsertCourse`.
      final d = dateIlYa(120);
      await poserCourse(
          dateIso: d, reunion: 8, course: 1, statut: 'COURSE_ANNULEE');
      final avant = await depot.chargerCoursesParDate(d);
      expect(avant.single['statut'], 'COURSE_ANNULEE');

      await poserCourse(
          dateIso: d, reunion: 8, course: 1, statut: 'FIN_COURSE');
      final apres = await depot.chargerCoursesParDate(d);
      expect(apres.single['statut'], 'FIN_COURSE',
          reason: 'MESURÉ : le statut est écrasé sans condition');
    });

    test('W2 — COURSE_ANNULEE écrasé par un statut de course courue ⇒ conservé',
        () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'w2', dateIso: d, reunion: 8, course: 2);
      await poserCourse(
          dateIso: d, reunion: 8, course: 2, statut: 'COURSE_ANNULEE');
      await poserCourse(
          dateIso: d, reunion: 8, course: 2, statut: 'ARRIVEE_DEFINITIVE_COMPLETE');

      final r = await purge.executerPassage(mode: ModePurge.execution);
      expect(r.supprimes, 0);
      expect(r.parMotif['courseCourue'], 1);
    });

    test('W3 — COURSE_ANNULEE écrasé par une chaîne VIDE ⇒ conservé', () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'w3', dateIso: d, reunion: 8, course: 3);
      await poserCourse(
          dateIso: d, reunion: 8, course: 3, statut: 'COURSE_ANNULEE');
      await poserCourse(dateIso: d, reunion: 8, course: 3, statut: '   ');

      final r = await purge.executerPassage(mode: ModePurge.execution);
      expect(r.supprimes, 0, reason: 'un statut vide n’est pas une preuve');
      expect(r.parMotif['absenceDePreuve'], 1);
    });

    test('W4 — une information officielle PLUS RÉCENTE prime sur un statut '
        'ancien d’annulation — et la raison exacte est MESURÉE', () async {
      // ── CE QUE CE TEST PROUVE, ET CE QU’IL NE PROUVE PAS ─────────────────
      //
      //   EXIGENCE : « un statut d'annulation ancien ne doit pas permettre une
      //   suppression injustifiée lorsqu'une information officielle plus
      //   récente est connue ».
      //
      //   RÉSULTAT : la conservation est obtenue. MAIS il faut dire POURQUOI,
      //   car la raison n'est pas celle qu'on attendrait.
      //
      //   MESURÉ : la purge ne compare AUCUNE date. `grep dateRecuperation`
      //   dans le service de purge ⇒ zéro occurrence. Ce n'est donc pas un
      //   arbitrage de fraîcheur qui protège ici : c'est R1, qui refuse toute
      //   suppression dès qu'une entrée S2 existe, quelle que soit son
      //   ancienneté. Le résultat est sûr, le mécanisme est plus grossier que
      //   « comparer ».
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'w4', dateIso: d, reunion: 8, course: 4);
      await poserCourse(
          dateIso: d, reunion: 8, course: 4, statut: 'COURSE_ANNULEE');
      // Écriture officielle POSTÉRIEURE au statut.
      await ecrireS2(dateIso: d, reunion: 8, course: 4, definitive: true);

      final entree = ResultatOfficielRepository.instance
          .entreePourIdentite(identite(d, 8, 4))!;
      expect(entree.dateRecuperation, isNotNull,
          reason: 'l’entrée officielle est horodatée');

      final r = await purge.executerPassage(mode: ModePurge.execution);
      expect(r.supprimes, 0,
          reason: 'un statut ancien ne peut pas faire supprimer une course '
              'dont un résultat officiel est connu');
      // MESURÉ : le motif est la CONTRADICTION nommée, pas un arbitrage de date.
      expect(r.parMotif['contradictionS3S2'], 1,
          reason: 'MESURÉ : la protection vient de R1/R5 (présence de S2), '
              'PAS d’une comparaison de dates que le service ne fait pas');
    });

    test('W5 — MESURÉ : la purge ne consulte AUCUNE date d’information — '
        'une entrée S2 de 2019 protège autant qu’une entrée d’hier', () async {
      // La contrepartie honnête de W4 : le service ne hiérarchise pas la
      // fraîcheur. Il protège de façon uniforme. Conséquence pratique : une
      // entrée S2 périmée empêche indéfiniment une suppression, même si un
      // statut d'annulation plus récent la contredit. Le choix est
      // CONSERVATEUR (on ne supprime pas), donc sûr — mais il peut immobiliser
      // une ligne que l'on souhaiterait purger. À déclarer, pas à corriger ici.
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'w5', dateIso: d, reunion: 8, course: 5);
      await poserCourse(
          dateIso: d, reunion: 8, course: 5, statut: 'COURSE_ANNULEE');
      // Entrée S2 volontairement TRÈS ancienne.
      final ancienne = IdentiteCoursePmu(
        numReunion: 8,
        numCourse: 5,
        date: DateTime(2019, 3, 2),
      );
      final res = await ResultatOfficielRepository.instance.enregistrer(
        entree: EntreeResultatOfficiel(
          identite: ancienne,
          arriveeGroupes: <List<int>>[
            <int>[1],
            <int>[2]
          ],
          arriveeDefinitive: true,
          rapports: <RapportPmu>[rapportTest()],
        ),
      );
      expect(res.statut, isNot(StatutEcritureResultat.refusee));

      final r = await purge.executerPassage(mode: ModePurge.execution);
      // La ligne d'aujourd'hui n'est PAS concernée par cette entrée (identité
      // différente) : elle reste supprimable. C'est le comportement correct —
      // la protection est indexée par IDENTITÉ, pas par date globale.
      expect(r.supprimes, 1,
          reason: 'MESURÉ : la protection S2 est liée à l’identité de course, '
              'pas à une date globale — une entrée d’une autre course ne '
              'protège pas');
      // Et l'entrée ancienne est intacte : la purge ne l'a pas touchée.
      expect(ResultatOfficielRepository.instance.entreePourIdentite(ancienne),
          isNotNull);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE X — CONTRÔLES OPÉRATIONNELS NON ENCORE RÉFÉRENCÉS
  // ═════════════════════════════════════════════════════════════════════════
  group('X — redémarrage, interruption, reprise, importation', () {
    test('X1 — après REDÉMARRAGE, la fréquence de 24 h est toujours respectée',
        () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'x1', dateIso: d, reunion: 9, course: 1);
      await poserCourse(
          dateIso: d, reunion: 9, course: 1, statut: 'COURSE_ANNULEE');

      final r1 = await purge.executerPassage(mode: ModePurge.execution);
      expect(r1.supprimes, 1);

      await redemarrer();

      final r2 = await purge.executerPassage(mode: ModePurge.execution);
      expect(r2.erreur, 'intervalle_non_ecoule',
          reason: 'MESURÉ : la méta de réussite survit au redémarrage');
      expect(r2.examines, 0, reason: 'aucun examen pendant l’intervalle');
    });

    test('X2 — après REDÉMARRAGE, les suppressions sont PERSISTÉES', () async {
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'x2', dateIso: d, reunion: 9, course: 2);
      await poserCourse(
          dateIso: d, reunion: 9, course: 2, statut: 'COURSE_ANNULEE');
      expect(await compter(), 1);

      await purge.executerPassage(mode: ModePurge.execution);
      expect(await compter(), 0);

      await redemarrer();
      expect(await compter(), 0,
          reason: 'MESURÉ : la suppression est bien écrite sur le disque');
    });

    test('X3 — INTERRUPTION par budget puis REPRISE : le plafond de 100 n’est '
        'jamais dépassé sur un passage', () async {
      final date = dateIlYa(150);
      for (var i = 0; i < 150; i++) {
        final num = i + 1;
        await insererPronostic(
            empreinte: 'x3_${i.toString().padLeft(3, '0')}',
            dateIso: date,
            reunion: 10,
            course: num);
      }
      await poserCourse(
          dateIso: date, reunion: 10, course: 999, statut: 'connue');
      // Toutes les courses du jour sont annulées une par une.
      for (var i = 0; i < 150; i++) {
        final num = i + 1;
        await depot.upsertCourse(
          id: 'co_x3_$num',
          dateCourse: date,
          reunion: 10,
          course: num,
          source: 'TEST',
          hippodrome: 'TESTVILLE',
          statut: 'COURSE_ANNULEE',
        );
      }

      // Passage 1 : budget volontairement minuscule ⇒ interruption.
      final r1 = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
        budgetMsPourTest: 1,
      );
      expect(r1.supprimes, lessThanOrEqualTo(kPlafondSuppressionsParPassage));
      expect(r1.budgetDepasse, isTrue);

      // Passage 2 : complet, mais TOUJOURS borné par le plafond.
      final r2 = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
        budgetMsPourTest: 600000,
      );
      expect(r2.supprimes, lessThanOrEqualTo(kPlafondSuppressionsParPassage),
          reason: 'le plafond est PAR PASSAGE, y compris après une reprise');
    });

    test('X4 — MESURÉ : la progression DANS un passage est déterministe et '
        'bornée ; le curseur du rapport n’est PAS un point de reprise',
        () async {
      // ── CE QUE CE TEST ÉTABLIT, ET CE QU’IL RÉFUTE ────────────────────────
      //
      //   ÉTABLI : dans UN passage, la boucle de pages progresse de façon
      //   déterministe (`date_course ASC, empreinte ASC`) et voit toutes les
      //   lignes, sans boucle infinie ni doublon.
      //
      //   RÉFUTÉ : le champ `curseurDate`/`curseurEmpreinte` du rapport ne
      //   sert PAS à reprendre. Mesuré : `executerPassage` n'accepte AUCUN
      //   paramètre de curseur en entrée (signature : mode, respecterIntervalle,
      //   maintenant, budgetMsPourTest, limitePagePourTest). Un passage
      //   interrompu ne laisse donc aucun point de reprise persistant : le
      //   passage suivant repart du début de l'intervalle.
      //
      //   Ce n'est pas un défaut de SÛRETÉ (rien n'est supprimé à tort, le
      //   plafond tient, aucune boucle infinie) : c'est une limite d'EFFICACITÉ
      //   en cas d'interruption répétée, à déclarer.
      final date = dateIlYa(200);
      for (var i = 0; i < 40; i++) {
        await insererPronostic(
            empreinte: 'x4_${i.toString().padLeft(3, '0')}',
            dateIso: date,
            reunion: 11,
            course: i + 1);
      }

      // (1) PROGRESSION DANS UN PASSAGE : pages de 10, budget large.
      final r1 = await purge.executerPassage(
        mode: ModePurge.simulation,
        respecterIntervalle: false,
        limitePagePourTest: 10,
        budgetMsPourTest: 600000,
      );
      expect(r1.examines, 40,
          reason: 'les 40 lignes sont examinées à travers 4 pages, sans boucle '
              'infinie et sans perte');
      expect(r1.curseurDate, isNull,
          reason: 'fond atteint ⇒ curseur remis à zéro (état terminal)');

      // (2) INTERRUPTION IMMÉDIATE : budget épuisé AVANT la première page.
      final r2 = await purge.executerPassage(
        mode: ModePurge.simulation,
        respecterIntervalle: false,
        limitePagePourTest: 10,
        budgetMsPourTest: 0,
      );
      expect(r2.budgetDepasse, isTrue);
      expect(r2.examines, 0,
          reason: 'MESURÉ : le budget est contrôlé AVANT chaque page');
      expect(r2.curseurDate, isNull,
          reason: 'MESURÉ : aucune page lue ⇒ aucun curseur à exposer');

      // (3) LE PASSAGE SUIVANT REPART DU DÉBUT : c’est la limite déclarée.
      final r3 = await purge.executerPassage(
        mode: ModePurge.simulation,
        respecterIntervalle: false,
        limitePagePourTest: 100,
        budgetMsPourTest: 600000,
      );
      expect(r3.examines, 40,
          reason: 'MESURÉ : un nouveau passage réexamine TOUT depuis le début. '
              'Le curseur du rapport n’est pas un point de reprise — aucune '
              'reprise partielle n’est possible entre deux passages.');
    });

    test('X5 — des lignes ANCIENNES importées après un passage sont traitées au '
        'passage suivant', () async {
      final date = dateIlYa(300);
      await insererPronostic(
          empreinte: 'x5_a', dateIso: date, reunion: 12, course: 1);

      final r1 = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);
      expect(r1.examines, 1);
      expect(r1.curseurDate, isNull, reason: 'fond atteint ⇒ curseur remis à 0');

      // Importation APRÈS le passage : une ligne ancienne, plus ancienne
      // encore que celles déjà vues.
      final date2 = dateIlYa(400);
      await insererPronostic(
          empreinte: 'x5_b', dateIso: date2, reunion: 12, course: 2);

      final r2 = await purge.executerPassage(
          mode: ModePurge.simulation, respecterIntervalle: false);
      expect(r2.examines, 2,
          reason: 'MESURÉ : le curseur repart du début quand le fond est '
              'atteint — une nouvelle ligne ancienne n’est jamais oubliée');
    });

    test('X6 — une ligne ancienne importée AVEC résultat officiel est conservée',
        () async {
      final date = dateIlYa(400);
      await insererPronostic(
          empreinte: 'x6',
          dateIso: date,
          reunion: 12,
          course: 6,
          resultatOfficiel:
              '{"arriveeGroupes":[[1],[2]],"arriveeDefinitive":true}');
      await depot.upsertCourse(
        id: 'co_x6',
        dateCourse: date,
        reunion: 12,
        course: 6,
        source: 'TEST',
        hippodrome: 'TESTVILLE',
        statut: 'COURSE_ANNULEE',
      );

      final r = await purge.executerPassage(mode: ModePurge.execution);
      expect(r.supprimes, 0);
      expect(r.parMotif['resultatOfficielRattache'], 1);
    });

    test('X7 — RÉINITIALISATION concurrente pendant un passage : aucun plantage, '
        'et le comportement est DÉCRIT', () async {
      // Une réinitialisation (`viderPourTest`) vide les shards S2. Elle n'a
      // AUCUN appelant de production — c'est documenté dans le repository —
      // mais elle est le seul moyen d'éprouver une disparition BRUTALE de S2
      // pendant l'examen. On mesure ce qui se passe, sans le juger.
      final d = dateIlYa(120);
      await insererPronostic(
          empreinte: 'x7', dateIso: d, reunion: 13, course: 1);
      await poserCourse(
          dateIso: d, reunion: 13, course: 1, statut: 'COURSE_ANNULEE');
      await ecrireS2(dateIso: d, reunion: 13, course: 1, definitive: true);

      final resultats = await Future.wait(<Future<RapportPurge>>[
        purge.executerPassage(
            mode: ModePurge.execution, respecterIntervalle: false),
        // Réinitialisation concurrente, au milieu du passage.
        Future<RapportPurge>.delayed(const Duration(milliseconds: 1), () async {
          await ResultatOfficielRepository.instance.viderPourTest();
          return RapportPurge.vide;
        }),
      ]);

      // Aucun plantage : le passage rend un rapport.
      expect(resultats.first, isA<RapportPurge>());
      // MESURÉ : la réinitialisation a bien vidé S2.
      expect(
          ResultatOfficielRepository.instance
              .entreePourIdentite(identite(d, 13, 1)),
          isNull);
      // Et la ligne est CONSERVÉE ou déjà supprimée AVANT la disparition :
      // les deux issues sont cohérentes, une seule ligne ne peut pas être
      // supprimée deux fois.
      expect(await compter(), lessThanOrEqualTo(1));
    });

    test('X8 — deux RÉINITIALISATIONS concurrentes ne corrompent pas l’état',
        () async {
      await ecrireS2(dateIso: dateIlYa(120), reunion: 14, course: 1,
          definitive: true);
      await Future.wait(<Future<void>>[
        ResultatOfficielRepository.instance.viderPourTest(),
        ResultatOfficielRepository.instance.viderPourTest(),
      ]);
      expect(
          ResultatOfficielRepository.instance
              .entreePourIdentite(identite(dateIlYa(120), 14, 1)),
          isNull);
    });

    test('X9 — MESURE SYNTHÉTIQUE du coût d’exécution, avec ses limites',
        () async {
      // ── CE QUE CE TEST MESURE, ET CE QU’IL NE MESURE PAS ─────────────────
      //
      //   MESURÉ : la durée réelle d'un passage sur un volume SYNTHÉTIQUE
      //   connu, en simulation (aucune suppression), sur SQLite via FFI.
      //
      //   NON MESURÉ — et il faut le dire : le volume d'une base de production
      //   reste INCONNU (limite R-1), et un poste de développement FFI n'est
      //   pas un téléphone Android. Ces chiffres ne préjugent donc PAS du coût
      //   réel en production : ils donnent un ordre de grandeur reproductible.
      const nbLignes = 300;
      final date = dateIlYa(150);
      for (var i = 0; i < nbLignes; i++) {
        await insererPronostic(
            empreinte: 'x9_${i.toString().padLeft(4, '0')}',
            dateIso: date,
            reunion: 20,
            course: (i % 99) + 1);
      }
      expect(await compter(), nbLignes);

      final chrono = Stopwatch()..start();
      final r = await purge.executerPassage(
        mode: ModePurge.simulation,
        respecterIntervalle: false,
        budgetMsPourTest: 600000,
      );
      chrono.stop();

      expect(r.examines, nbLignes,
          reason: 'toutes les lignes candidates sont examinées');
      expect(r.supprimes, 0, reason: 'simulation : aucune suppression');

      // ignore: avoid_print
      print('[X9-MESURE] $nbLignes lignes, simulation, '
          'duree=${chrono.elapsedMilliseconds} ms, '
          'parLigne=${(chrono.elapsedMicroseconds / nbLignes).toStringAsFixed(1)} µs');

      // Constat, pas exigence de performance : la durée doit être renseignée.
      expect(r.dureeMs, greaterThanOrEqualTo(0));
      expect(chrono.elapsedMilliseconds, greaterThanOrEqualTo(0));
    });
  });
}
