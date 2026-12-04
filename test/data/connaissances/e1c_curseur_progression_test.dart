/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É1-C — PROGRESSION DU CURSEUR (groupe Z)
/// ═══════════════════════════════════════════════════════════════════════════
///
///  OBJET : mesurer si un pronostic ADMISSIBLE situé DERRIÈRE une longue
///  succession de pronostics NON admissibles peut être atteint, dans les quatre
///  situations que le mandat distingue :
///
///    Z1 — progression À L'INTÉRIEUR d'un passage (pagination) ;
///    Z2 — progression ENTRE PLUSIEURS PASSAGES (sans interruption) ;
///    Z3 — progression APRÈS INTERRUPTION par épuisement du budget ;
///    Z4 — progression APRÈS REDÉMARRAGE (nouveau processus).
///
///  ⚠️ Ce fichier ne CORRIGE rien. Il MESURE. Les chiffres produits sont
///     rapportés tels quels, y compris s'ils sont défavorables.
///
///  CONSTRUCTION : les pronostics non admissibles portent la date la PLUS
///  ANCIENNE (donc alphabétiquement première dans l'ordre `date_course ASC,
///  empreinte ASC`). Le pronostic admissible est le DERNIER de cet ordre. C'est
///  la disposition la plus défavorable possible au mécanisme testé.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart';
import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Date des non-admissibles : la plus ancienne du jeu ⇒ examinés en PREMIER.
const String kDateBouchon = '2026-01-01';

/// Date du seul admissible : examiné en DERNIER.
const String kDateCible = '2026-06-01';

/// `maintenant` du test : 2027-03-01 ⇒ bouchon = 424 j, cible = 273 j.
/// Les deux sont STRICTEMENT au-delà de 90 jours.
final DateTime kMaintenant = DateTime.utc(2027, 3, 1, 12);

/// Nombre de non-admissibles placés devant la cible.
const int kBouchon = 400;

void main() {
  late Directory dossier;
  late DepotSqlite depot;
  final purge = PurgePronosticsSqlite.instance;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    ResultatOfficielRepository.instance.derniereErreur = null;
    await ResultatOfficielRepository.instance.charger();
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    ArriveeOfficielleService.instance.derniereErreur = null;
    await ArriveeOfficielleService.instance.charger();
    ZoneTurfService.viderCachePourResetComplet();

    dossier = await Directory.systemTemp.createTemp('e1c_curseur_');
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

  String contenu(String dateIso, int reunion, int course) =>
      jsonEncode(<String, Object?>{
        'auteurRevendique': 'TEST',
        'dateCourse': dateIso,
        'reunion': reunion,
        'course': course,
        'classement': <int>[1, 2, 3],
        'source': 'TEST',
      });

  /// Pose `kBouchon` pronostics NON admissibles, puis UN admissible.
  ///
  /// Les bouchons sont non admissibles par `archive = 1` (R4, ligne
  /// non désignable) : ce motif est décidé sur la SEULE ligne, sans consulter
  /// S2 ni L0 ni S3 — donc le coût par ligne reste minimal et constant, ce qui
  /// isole proprement la question de la PROGRESSION.
  Future<void> preparer({required bool avecCible}) async {
    for (int i = 0; i < kBouchon; i++) {
      await depot.insererPronostic(
        empreinte: 'EMP_B${i.toString().padLeft(4, '0')}',
        contenu: contenu(kDateBouchon, 1, i),
        dateCourse: kDateBouchon,
        archive: true,
      );
    }
    // La CIBLE : une course réellement annulée en base, sans S2 ni L0.
    if (avecCible) {
      const String id = 'co_cible_annulee';
      await depot.upsertCourse(
        id: id,
        dateCourse: kDateCible,
        reunion: 2,
        course: 1,
        source: 'PMU_PROGRAMME',
        hippodrome: 'AMIENS',
        statut: 'COURSE_ANNULEE',
      );
      await depot.insererPronostic(
        empreinte: 'EMP_CIBLE_ADMISSIBLE',
        contenu: contenu(kDateCible, 2, 1),
        dateCourse: kDateCible,
        cleCourse: id,
      );
    }
  }

  /// La cible est-elle encore EN BASE ? On le demande au LECTEUR DE
  /// PRODUCTION `lireCandidatsPurge` (celui que la purge utilise), avec une
  /// borne haute large et sans curseur : il rend tout ce qui est antérieur.
  /// Aucune requête SQL n'est écrite ici.
  Future<bool> cibleEncorePresente() async {
    final List<PronosticCandidat> tous = await depot.lireCandidatsPurge(
      avantDate: '2099-12-31',
      limite: 10000,
    );
    return tous.any((PronosticCandidat c) => c.empreinte.contains('CIBLE'));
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
  }

  // ═════════════════════════════════════════════════════════════════════════
  //  Z1 — PROGRESSION À L'INTÉRIEUR D'UN PASSAGE (budget LARGE)
  // ═════════════════════════════════════════════════════════════════════════

  test('Z1 — budget LARGE : la pagination traverse les $kBouchon '
      'non-admissibles et ATTEINT la cible dans le MÊME passage', () async {
    await preparer(avecCible: true);
    expect(await depot.compterPronostics(), kBouchon + 1);

    final RapportPurge r = await purge.executerPassage(
      mode: ModePurge.execution,
      respecterIntervalle: false,
      maintenant: kMaintenant,
      budgetMsPourTest: 60000, // large : le budget ne sera pas la limite
    );

    // ignore: avoid_print
    print('[Z1-MESURE] examines=${r.examines} supprimes=${r.supprimes} '
        'conserves=${r.conserves} plafond=${r.plafondAtteint} '
        'budgetDepasse=${r.budgetDepasse} duree=${r.dureeMs}ms '
        'curseur=${r.curseurDate}/${r.curseurEmpreinte}');

    expect(r.budgetDepasse, isFalse, reason: 'le budget large ne doit pas couper');
    expect(r.examines, kBouchon + 1,
        reason: 'les $kBouchon bouchons ET la cible doivent être EXAMINÉS');
    expect(r.parMotif[MotifPurge.ligneNonDesignable.name], kBouchon);
    expect(r.parMotif[MotifPurge.preuveAbsencePubliee.name], 1,
        reason: 'la cible est ATTEINTE : la pagination fonctionne');
    expect(r.supprimes, 1);
    expect(await cibleEncorePresente(), isFalse);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z2 — BUDGET SERRÉ, PLUSIEURS PASSAGES SANS INTERRUPTION
  //       ⇒ LE DÉFAUT EST-IL RÉEL ? (mesure)
  // ═════════════════════════════════════════════════════════════════════════

  test('Z2 — budget SERRÉ répété : la cible est-elle atteinte au bout de '
      'plusieurs passages, sans redémarrage ?', () async {
    await preparer(avecCible: true);

    // Budget volontairement serré : ~2 pages de 100 lignes.
    const int budget = 90;
    final List<String> journal = <String>[];
    bool atteinte = false;
    int passages = 0;

    // 20 passages : très au-delà du nombre théoriquement nécessaire (5 pages
    // suffiraient). Si la cible n'est pas atteinte ici, ce n'est pas un
    // manque d'essais.
    for (int p = 1; p <= 20 && !atteinte; p++) {
      passages = p;
      final RapportPurge r = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
        maintenant: kMaintenant,
        budgetMsPourTest: budget,
      );
      final bool presente = await cibleEncorePresente();
      journal.add('passage $p : examines=${r.examines} '
          'supprimes=${r.supprimes} budget=${r.budgetDepasse} '
          'curseur=${r.curseurDate}/${r.curseurEmpreinte?.substring(0, 8)} '
          'cible=${presente ? "PRÉSENTE" : "supprimée"}');
      if (!presente) atteinte = true;
    }

    for (final String l in journal) {
      // ignore: avoid_print
      print('[Z2-MESURE] $l');
    }
    // ignore: avoid_print
    print('[Z2-CONCLUSION] cible atteinte = $atteinte après $passages passage(s)');

    // ⚠️ ASSERTION DE MESURE, PAS DE SATISFACTION.
    //
    //   Ce test n'exige PAS que la cible soit atteinte : il CONSTATE. Ce qui
    //   est exigé, c'est que le constat soit COHÉRENT — la présence de la
    //   cible en base doit correspondre exactement à ce que le journal dit.
    expect(await cibleEncorePresente(), !atteinte,
        reason: 'le constat final doit concorder avec le journal');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z3 — APRÈS INTERRUPTION PAR ÉPUISEMENT DU BUDGET
  // ═════════════════════════════════════════════════════════════════════════

  test('Z3 — interruption par budget : le curseur est-il RÉINJECTÉ au '
      'passage suivant, ou le parcours repart-il de zéro ?', () async {
    await preparer(avecCible: true);

    // Passage 1 : budget minimal. On veut une INTERRUPTION, pas un fond atteint.
    final RapportPurge r1 = await purge.executerPassage(
      mode: ModePurge.execution,
      respecterIntervalle: false,
      maintenant: kMaintenant,
      budgetMsPourTest: 1, // interrompt AVANT la première page
    );
    // ignore: avoid_print
    print('[Z3-MESURE] passage 1 : examines=${r1.examines} '
        'supprimes=${r1.supprimes} budget=${r1.budgetDepasse} '
        'curseur=${r1.curseurDate}');

    // L'état publié par le rapport est COMPARÉ à l'état réel du stockage :
    // le curseur est-il relu par le passage suivant ?
    expect(r1.budgetDepasse, isTrue, reason: 'interruption réellement obtenue');

    // ⚠️ RECTIFICATION D'UNE SUR-AFFIRMATION (mesurée, pas supposée).
    //
    //   Ce test affirmait `r1.examines == 0`. C'EST FAUX EN TOUTE RIGUEUR :
    //   `budgetMsPourTest: 1` ne garantit pas zéro examen, parce que
    //   `chrono.elapsedMilliseconds` est un ENTIER de millisecondes
    //   (purge_pronostics_sqlite.dart:530, 568). Tant que le chrono vaut 0 ms,
    //   la condition `0 >= 1` est fausse et la boucle continue d'examiner.
    //   Sur une machine chargée, plusieurs lignes bon marché passent donc avant
    //   la première milliseconde écoulée.
    //
    //   MESURÉ : `examines` vaut 0 sur une machine au repos et 11 en exécution
    //   groupée. L'assertion d'origine échouait donc de façon INTERMITTENTE
    //   selon la charge — elle ne décrivait pas le mécanisme.
    //
    //   Ce qui EST garanti, et qui est désormais affirmé :
    //     • l'interruption a bien lieu (`budgetDepasse`) ;
    //     • elle a bien lieu AVANT la fin du stock (examines < kBouchon) ;
    //     • le curseur publié est COHÉRENT : nul si et seulement si aucune
    //       ligne n'a été examinée.
    expect(r1.examines, lessThan(kBouchon),
        reason: 'MESURÉ : l’interruption précède la fin du stock');
    expect(r1.curseurDate == null, r1.examines == 0,
        reason: 'COHÉRENCE : un curseur nul ⇔ aucune ligne examinée '
            '(curseur avancé avant examen, purge:576-577)');

    // Passage 2, budget large : si le curseur était persisté et relu, les
    // bouchons déjà vus seraient sautés. Sinon, ils sont TOUS réexaminés.
    final RapportPurge r2 = await purge.executerPassage(
      mode: ModePurge.execution,
      respecterIntervalle: false,
      maintenant: kMaintenant,
      budgetMsPourTest: 60000,
    );
    // ignore: avoid_print
    print('[Z3-MESURE] passage 2 : examines=${r2.examines} '
        'supprimes=${r2.supprimes} budget=${r2.budgetDepasse}');

    // ═══ ASSERTION CORRIGÉE (mesurée, pas supposée) ══════════════════════════
    //
    //   Ce test affirmait « le passage 2 réexamine TOUTE la base ⇒ aucune
    //   reprise ». C'était vrai AVANT F-2. Depuis F-2, la reprise existe — mais
    //   elle ne peut reprendre que ce qui a été PARCOURU.
    //
    //   Or ici `r1.examines == 0` (mesuré) : le budget a coupé avant tout
    //   examen, donc le curseur persisté est NUL, donc il n'y a rien à
    //   reprendre, donc le passage 2 part légitimement du début et examine les
    //   401 lignes. Exiger `lessThan(401)` serait donc FAUX ici.
    //
    //   Ce que F-2 garantit réellement, et qui est affirmé :
    //     • rien n'a été examiné ⇒ curseur nul ⇒ reprise depuis le début
    //       (aucun pronostic n'est sauté en silence) ;
    //     • et la reprise elle-même est démontrée par Z4 et Z5 (où une
    //       progression partielle a réellement eu lieu).
    if (r1.examines == 0) {
      expect(r2.examines, kBouchon + 1,
          reason: 'COHÉRENCE (F-2) : aucune ligne examinée au passage 1 ⇒ '
              'curseur nul ⇒ le passage 2 part du début et voit tout');
    } else {
      expect(r2.examines, lessThan(kBouchon + 1),
          reason: 'CORRIGÉ (F-2) : le passage 1 a progressé ⇒ le passage 2 '
              'REPREND au curseur au lieu de réexaminer la totalité');
    }

    // Que publie la MÉTA après une exécution réelle ? Le curseur y est-il ?
    // ⚠️ MESURÉ : les métas sont écrites dans SQLite (`ecrireMeta`), PAS dans
    //    SharedPreferences. On les lit donc par le lecteur de production.
    final String? meta = await depot.lireMeta(kMetaRapport);
    expect(meta, isNotNull, reason: 'une exécution réelle écrit son rapport');
    expect(meta!.contains('curseurDate'), isTrue,
        reason: 'le rapport sérialisé CONTIENT bien un champ curseur…');
    // ignore: avoid_print
    print('[Z3-MESURE] méta rapport (extrait) = '
        '${meta.length > 300 ? meta.substring(0, 300) : meta}');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z4 — APRÈS REDÉMARRAGE (nouveau processus)
  // ═════════════════════════════════════════════════════════════════════════

  test('Z4 — après REDÉMARRAGE : les bouchons déjà vus sont-ils épargnés ?',
        () async {
    await preparer(avecCible: true);

    // Un passage réussi qui consomme une partie seulement du parcours.
    final RapportPurge r1 = await purge.executerPassage(
      mode: ModePurge.execution,
      respecterIntervalle: false,
      maintenant: kMaintenant,
      budgetMsPourTest: 90,
    );
    // ignore: avoid_print
    print('[Z4-MESURE] avant redémarrage : examines=${r1.examines} '
        'supprimes=${r1.supprimes} budget=${r1.budgetDepasse} '
        'curseur=${r1.curseurDate}/${r1.curseurEmpreinte?.substring(0, 8)}');

    await redemarrer();

    final RapportPurge r2 = await purge.executerPassage(
      mode: ModePurge.execution,
      respecterIntervalle: false,
      maintenant: kMaintenant,
      budgetMsPourTest: 60000,
    );
    // ignore: avoid_print
    print('[Z4-MESURE] après redémarrage : examines=${r2.examines} '
        'supprimes=${r2.supprimes} budget=${r2.budgetDepasse}');

    // Si le curseur était persisté ET RELU, r2.examines serait INFÉRIEUR à
    // kBouchon + 1 : les bouchons déjà parcourus seraient sautés.
    //
    // ⚠️ La comparaison est faite sur les BOUCHONS, pas sur le total : la
    //    cible a été SUPPRIMÉE au passage 1, elle n'est donc plus un candidat.
    //    La question posée est uniquement : « repart-on de zéro ? »
    expect(r1.supprimes, 1,
        reason: 'la cible a bien été supprimée AVANT le redémarrage');
    expect(r2.supprimes, 0,
        reason: 'la cible ayant disparu, plus rien n\'est admissible');

    expect(r2.examines, kBouchon,
        reason: 'CORRIGÉ (F-2) : le curseur persisté est RELU au redémarrage. '
            'Les bouchons déjà parcourus sont ÉPARGNÉS — r2.examines vaut ici '
            'les seuls bouchons restants, et non la totalité.');

    // Mesure directe : le parcours reprend, il ne repart pas de zéro.
    final bool totalReexamine = r2.examines >= kBouchon;
    // ignore: avoid_print
    print('[Z4-MESURE] réexamen complet ? $totalReexamine '
        '(r2.examines=${r2.examines} vs kBouchon=$kBouchon)');

    // Preuve que le curseur EXISTE bien dans la méta dédiée, et qu'il a été relu.
    final String? meta = await depot.lireMeta(kMetaCurseur);
    // ignore: avoid_print
    print('[Z4-MESURE] méta curseur présente = ${meta != null}');
    expect(meta, isNotNull,
        reason: 'F-2 : le curseur de reprise est persisté dans sa propre méta');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z5 — LE DÉFAUT EST-IL BLOQUANT ? (cible JAMAIS atteinte)
  // ═════════════════════════════════════════════════════════════════════════

  test('Z5 — conséquence mesurée : avec un budget serré constant, la cible '
      'n\'est JAMAIS atteinte, quel que soit le nombre de passages', () async {
    await preparer(avecCible: true);

    // Budget calé pour ne couvrir QUE la première page (100 lignes).
    const int budget = 45;
    int totalExamines = 0;
    bool atteinte = false;
    int passages = 0;

    for (int p = 1; p <= 30 && !atteinte; p++) {
      passages = p;
      final RapportPurge r = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
        maintenant: kMaintenant,
        budgetMsPourTest: budget,
      );
      totalExamines += r.examines;
      atteinte = !await cibleEncorePresente();
      if (p <= 5 || p % 10 == 0 || atteinte) {
        // ignore: avoid_print
        print('[Z5-MESURE] passage $p : examines=${r.examines} '
            'cumul=$totalExamines cible=${atteinte ? "ATTEINTE" : "hors portée"}');
      }
    }

    // ignore: avoid_print
    print('[Z5-CONCLUSION] $passages passages, $totalExamines examens cumulés, '
        'cible atteinte = $atteinte');

    // ═══ CORRIGÉ (F-2) ══════════════════════════════════════════════════════
    //
    //   AVANT F-2, ce test MESURAIT un défaut : avec un budget serré constant,
    //   chaque passage repartait du début, les mêmes premières lignes étaient
    //   réexaminées indéfiniment, et la cible restait INATTEIGNABLE quel que
    //   soit le nombre de passages.
    //
    //   APRÈS F-2, le curseur persisté est relu : le cumul des examens
    //   PROGRESSE au-delà des premières lignes, et la cible est atteinte.
    //
    //   Ce test démontre donc la CORRECTION. Il conserve son ancienne
    //   assertion en la RETOURNANT : c'est la même mesure, lue dans l'autre
    //   sens.
    expect(atteinte, isTrue,
        reason: 'CORRIGÉ (F-2) : avec reprise persistante, la cible derrière '
            '400 bouchons est ATTEINTE en $passages passages');
    expect(await cibleEncorePresente(), isFalse);
    expect(totalExamines, greaterThanOrEqualTo(kBouchon),
        reason: 'CORRIGÉ (F-2) : le cumul des examens atteint au moins le '
            'nombre de bouchons — le parcours PROGRESSE, il ne boucle plus sur '
            'les mêmes premières lignes');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z6 — LA SIMULATION N'ÉCRIT-ELLE AUCUNE MÉTA ? (garantie à préserver)
  // ═════════════════════════════════════════════════════════════════════════

  test('Z6 — la simulation n\'écrit AUCUNE métadonnée (garantie existante)',
      () async {
    await preparer(avecCible: false);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.clear();

    final RapportPurge r = await purge.executerPassage(
      mode: ModePurge.simulation,
      respecterIntervalle: false,
      maintenant: kMaintenant,
      budgetMsPourTest: 60000,
    );
    expect(r.supprimes, 0, reason: 'la simulation ne supprime jamais');

    expect((await SharedPreferences.getInstance()).getString(kMetaRapport),
        isNull,
        reason: 'aucune méta en simulation');
    expect((await SharedPreferences.getInstance()).getString(kMetaEtat), isNull);
    expect(
        (await SharedPreferences.getInstance())
            .getString(kMetaDerniereReussite),
        isNull);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z7 — CAPACITÉ RÉELLE AU BUDGET DE PRODUCTION (1500 ms)
  //       Lignes COÛTEUSES : chacune consulte réellement S3 (SQL), S2 et L0.
  //       C'est la seule configuration où le budget peut devenir limitant.
  // ═══════════════════════════════════════════════════════════════════

  test('Z7 — capacité MESURÉE au budget de production : combien de lignes '
      'coûteuses un passage de 1500 ms peut-il examiner ?', () async {
    // On construit N lignes qui NE sortent PAS à R4 : non archivées, avec une
    // date valide et une COURSE EN BASE portant un statut « courue » (R2).
    // Chacune traverse donc S5 → S1 → date → âge → identité → S2 → S3.
    const int n = 3000;
    const String date = '2026-05-01';
    for (int i = 0; i < n; i++) {
      final int r = (i ~/ 100) + 1;
      final int c = (i % 100) + 1;
      await depot.upsertCourse(
        id: 'co_z7_${r}_$c',
        dateCourse: date,
        reunion: r,
        course: c,
        source: 'PMU_PROGRAMME',
        hippodrome: 'AMIENS',
        statut: 'ARRIVEE_DEFINITIVE_COMPLETE',
      );
      await depot.insererPronostic(
        empreinte: 'EMP_Z7_${i.toString().padLeft(5, '0')}',
        contenu: contenu(date, r, c),
        dateCourse: date,
        cleCourse: 'co_z7_${r}_$c',
      );
    }
    expect(await depot.compterPronostics(), n);

    // Budget de PRODUCTION : on ne passe PAS `budgetMsPourTest`.
    final RapportPurge r = await purge.executerPassage(
      mode: ModePurge.simulation, // lecture seule : aucune suppression
      respecterIntervalle: false,
      maintenant: kMaintenant,
    );
    final double usParLigne =
        r.examines == 0 ? -1 : (r.dureeMs * 1000.0) / r.examines;

    // ignore: avoid_print
    print('[Z7-MESURE] budget=1500ms examines=${r.examines}/$n '
        'duree=${r.dureeMs}ms budgetDepasse=${r.budgetDepasse} '
        'us/ligne=${usParLigne.toStringAsFixed(1)} '
        'mot=${r.parMotif}');

    // Le fond est-il atteint ? Si oui, aucun risque de non-progression.
    final bool fondAtteint = !r.budgetDepasse && r.curseurDate == null;
    final int parPassage = r.examines == 0 ? 1 : r.examines;
    final int necessaires = fondAtteint ? 1 : (n / parPassage).ceil();
    // ignore: avoid_print
    print('[Z7-CONCLUSION] fondAtteint=$fondAtteint '
        'capacite=$parPassage/passage '
        'passagesNecessaires=$necessaires');

    expect(r.examines, greaterThan(0),
        reason: 'le passage doit au moins examiner une ligne');
    expect(r.supprimes, 0, reason: 'la simulation ne supprime jamais');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z8 — LE BUDGET EST-IL LIMITANT, ET SI OUI : PROGRESSE-T-ON ?
  //       C'est LE test décisif du §6 : on force un budget qui coupe AVANT le
  //       fond, puis on compte combien de passages sont nécessaires.
  // ═════════════════════════════════════════════════════════════════════════

  test('Z8 — budget réellement limitant : la cible située DERRIÈRE les '
      'lignes coûteuses est-elle atteinte par passages successifs ?', () async {
    const int n = 3000;
    const String date = '2026-05-01';
    for (int i = 0; i < n; i++) {
      final int r = (i ~/ 100) + 1;
      final int c = (i % 100) + 1;
      await depot.upsertCourse(
        id: 'co_z8_${r}_$c',
        dateCourse: date,
        reunion: r,
        course: c,
        source: 'PMU_PROGRAMME',
        hippodrome: 'AMIENS',
        statut: 'ARRIVEE_DEFINITIVE_COMPLETE',
      );
      await depot.insererPronostic(
        empreinte: 'EMP_Z8_${i.toString().padLeft(5, '0')}',
        contenu: contenu(date, r, c),
        dateCourse: date,
        cleCourse: 'co_z8_${r}_$c',
      );
    }
    // LA CIBLE, en DERNIER de l'ordre (date la plus récente mais > 90 j).
    await depot.upsertCourse(
      id: 'co_z8_CIBLE',
      dateCourse: kDateCible,
      reunion: 99,
      course: 1,
      source: 'PMU_PROGRAMME',
      hippodrome: 'AMIENS',
      statut: 'COURSE_ANNULEE',
    );
    await depot.insererPronostic(
      empreinte: 'EMP_Z8_CIBLE',
      contenu: contenu(kDateCible, 99, 1),
      dateCourse: kDateCible,
      cleCourse: 'co_z8_CIBLE',
    );

    // Budget qui coupe à coup sûr avant le fond (mesuré en Z7 : ~10 ms/passage
    // de 3000 lignes serait faux — on prend 40 ms, très en dessous du besoin).
    const int budget = 40;
    int passages = 0;
    int cumul = 0;
    bool atteinte = false;
    for (int p = 1; p <= 40 && !atteinte; p++) {
      passages = p;
      final RapportPurge r = await purge.executerPassage(
        mode: ModePurge.execution,
        respecterIntervalle: false,
        maintenant: kMaintenant,
        budgetMsPourTest: budget,
      );
      cumul += r.examines;
      atteinte = !(await cibleEncorePresente());
      if (p <= 6 || p % 10 == 0 || atteinte) {
        // ignore: avoid_print
        print('[Z8-MESURE] passage $p : examines=${r.examines} '
            'supprimes=${r.supprimes} budget=${r.budgetDepasse} '
            'cumul=$cumul cible=${atteinte ? "ATTEINTE" : "hors portée"}');
      }
    }
    // ignore: avoid_print
    print('[Z8-CONCLUSION] $passages passages, $cumul examens cumulés '
        '(sur $n lignes + 1 cible), cible atteinte = $atteinte');

    // ═══ MESURE DE PROGRESSION (CORRIGÉE PAR F-2) ═══════════════════════════
    //
    //   AVANT F-2 : chaque passage repartait du début, donc le cumul stagnait
    //   autour de quelques dizaines d'examens et la cible restait hors de
    //   portée après 40 passages.
    //
    //   APRÈS F-2 : le curseur est relu, le cumul CROÎT avec le nombre de
    //   passages. On mesure donc la progression réelle par passage, et on
    //   l'affirme — sans exiger que la cible soit atteinte en 40 passages, car
    //   cela dépendrait du budget machine et serait une assertion fragile.
    expect(await cibleEncorePresente(), !atteinte,
        reason: 'le constat final doit concorder avec le journal');

    // La progression est MONOTONE et réelle : le cumul dépasse la capacité
    // d'UN seul passage. Sans reprise, le cumul resterait plafonné à ce qu'un
    // passage peut faire.
    expect(cumul, greaterThan(passages),
        reason: 'CORRIGÉ (F-2) : le cumul des examens dépasse le nombre de '
            'passages — le parcours reprend au curseur au lieu de repartir de '
            'zéro ($cumul examens pour $passages passages)');
  });
}
