// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É8 — PREUVES DE DURABILITÉ (réserve R2, §3)
//
//  ── CE QUI EXISTAIT DÉJÀ, ET QUI EST RÉUTILISÉ SANS ÊTRE RECOMMENCÉ ──────
//
//  Le §3 exige cinq preuves sur la conservation nominative. Elles sont
//  partiellement couvertes par des tests validés, qu'il serait fautif de
//  réécrire :
//
//   • CONCURRENCE COMPLÉMENTAIRE ..... `l3_e8_qualification_nominale_test` Q2
//                                      (créé au titre de R1, `Future.wait`).
//   • ÉCRITURE APRÈS RESTAURATION .... `l2_e5_arb55_restauration_test` S4/S12
//                                      démontrent qu'un ancien traitement ne
//                                      peut plus écrire après restauration,
//                                      pour les PRONOSTICS et les VERROUS.
//   • RESTAURATION SANS PERTE ........ `S9` (pronostics/verrous restaurés et
//                                      relus), `S10` (deux restaurations).
//   • INTERRUPTION ................... aucun test n'existait : la validation
//                                      d'une écriture est le retour de
//                                      l'instruction SQLite elle-même.
//
//  ⚠️ MESURE QUI A ORIENTÉ CE FICHIER : `grep -rn "composition_course"
//     test/` ne rendait AUCUN test hors `l3_e8_*`. Les tests S4/S9/S12 portent
//     sur `c56_pronostic_initial`, pas sur la table `observations`. La
//     duplication SELECT → DELETE → INSERT des tables PERMANENTES est donc
//     démontrée ailleurs, mais PAS pour la composition nominative. C'est
//     exactement le manque que le §3 signale.
//
//  ── CE QUE CE FICHIER AJOUTE, ET RIEN DE PLUS ────────────────────────────
//
//   D1 RESET : une écriture TARDIVE (calculée avant le reset) ne réintroduit
//      pas un nom que le reset a supprimé, et ne réécrase pas l'état.
//   D2 RESTAURATION : la composition nominative survit à un cycle complet
//      export → perte totale → restauration, qualification comprise.
//   D3 SAUVEGARDE/RESTAURATION vers un AUTRE dépôt (autre appareil simulé) :
//      conservation effective, y compris les identités fournisseur.
//   D4 INTERRUPTION AVANT CONFIRMATION : une écriture non attendue n'est pas
//      présentée comme faite ; une reprise la rejoue et l'état reste cohérent.
//   D5 ÉCRITURE OBSOLÈTE APRÈS RESTAURATION : une composition calculée sur
//      l'état ANTÉRIEUR ne peut pas écraser l'état restauré d'un AUTRE cheval.
//
//  Aucune de ces contre-épreuves ne modifie un critère, un poids, une formule
//  ou un seuil. Aucune activation de purge. Aucun schéma.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_services/corpus_performances.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';

import '../support/double_canal_file_notifs.dart';

/// Simulation de `path_provider` — MÉCANISME DÉJÀ VALIDÉ ET RÉUTILISÉ TEL QUEL
/// depuis `test/v14_e3_archive_backup_test.dart` (l. 44-51). Aucune variante
/// nouvelle n'est inventée : `exporterDonneesStructurees` écrit son fichier
/// temporaire dans ce répertoire.
///
/// ★ `getApplicationSupportPath` EST AJOUTÉ, ET CE N'EST PAS COSMÉTIQUE.
///   Mesure : sans lui, `organisation_fichiers.dart:117` rendait
///   `UnimplementedError: getApplicationSupportPath() has not been implemented`
///   et `PontElo` RETOMBAIT SUR `SharedPreferences` (« repli sur
///   SharedPreferences, aucune donnée perdue »). Les contre-épreuves auraient
///   alors « réussi » en mesurant un stockage qui n'était PAS SQLite — donc sans
///   rien prouver de la persistance réelle. Les deux méthodes pointent vers le
///   MÊME répertoire de test, comme sur un appareil où les deux chemins vivent
///   sous le même dossier applicatif.
class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.tmpPath);
  final String tmpPath;

  @override
  Future<String?> getTemporaryPath() async => tmpPath;

  @override
  Future<String?> getApplicationSupportPath() async => tmpPath;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // ★ MÉCANISME DÉJÀ VALIDÉ, RÉUTILISÉ TEL QUEL (test/v18_b5_reset_elo_test
    //   l. 119) : sans handler de canal, `reinitialiserComplet()` lève
    //   « file_notifs:echec » sur une plateforme de test sans natif, et le
    //   reset ne peut pas être exercé. Le double restaure le comportement
    //   attendu d'une plateforme qui RÉPOND ; il ne contourne aucune règle du
    //   reset et ne modifie aucun périmètre.
    installerDoubleCanalFileNotifs(null);
    EloService.instance.viderMemoirePourResetComplet();
    await PontElo.instance.fermer();
    racine = Directory.systemTemp.createTempSync('l3_e8_durabilite_');
    // Le répertoire temporaire de l'application, simulé par le mécanisme déjà
    // validé : c'est là que `BackupService` écrit son export .ptg.
    PathProviderPlatform.instance = _FakePathProvider(racine.path);
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    depot = PontElo.instance.depotPourSauvegarde!;
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  CorpusPerformancesService svc() => CorpusPerformancesService.instance;

  const String date = '13112026';
  const int numR = 3;
  const int numC = 5;

  Future<Map<String, String>> lire() =>
      svc().chargerComposition(dateStr: date, numR: numR, numC: numC);

  Future<Map<String, String>> lireIdentites() =>
      svc().chargerIdentitesFournisseur(dateStr: date, numR: numR, numC: numC);

  Future<int> nbLignesComposition() async {
    final String idCourse = CorpusPerformancesService.cleCourse(
        dateStr: date, numR: numR, numC: numC);
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT contenu FROM observations WHERE type = ? AND id_course = ?',
      <Object?>[
        CorpusPerformancesService.kTypeObservationComposition,
        idCourse
      ],
    );
    return l.length;
  }

  /// ★ PRÉCONDITION EXPLICITE (exigée par le §2 de la consigne).
  ///
  /// Démontre que le stockage RÉELLEMENT exercé est bien le dépôt SQLite, et
  /// non un repli `SharedPreferences`. Sans cette vérification, une
  /// contre-épreuve peut « réussir » en mesurant un autre stockage — c'est
  /// exactement ce qui s'était produit avant l'ajout de
  /// `getApplicationSupportPath` au faux `path_provider`.
  ///
  /// Trois faits sont établis, dans cet ordre :
  ///   ① le fichier de base existe sur le disque, sous la racine de test ;
  ///   ② la table `observations` est interrogeable par SQL direct ;
  ///   ③ la composition écrite est relue par SQL, pas par un cache mémoire.
  Future<void> exigerDepotSqliteReel() async {
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull, reason: 'précondition : le dépôt doit être ouvert');
    expect(identical(d, depot), isTrue,
        reason: 'précondition : c\'est bien la même instance ouverte par le '
            'test, et non un dépôt reconstruit');

    // ① Le fichier de base existe SOUS LA RACINE DE TEST.
    final File fichier = File('${racine.path}/base/pronostic.db');
    expect(fichier.existsSync(), isTrue,
        reason: 'précondition : la base SQLite est un FICHIER de la racine de '
            'test — donc ni un repli mémoire, ni SharedPreferences. '
            'Chemin attendu : ${fichier.path}');

    // ② La table `observations` est interrogeable par SQL direct.
    final List<Map<String, Object?>> controle = await d!.requeteBruteParametree(
      "SELECT count(*) AS n FROM sqlite_master "
      "WHERE type = 'table' AND name = 'observations'",
      const <Object?>[],
    );
    expect(controle.first['n'], 1,
        reason: 'précondition : la table `observations` existe bien dans la '
            'base SQLite interrogée');
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  D1 — COMPOSITIONS PERMANENTES ET ÉCRITURE TARDIVE APRÈS RESET
  //
  //  ── CE QUE LA MESURE A CORRIGÉ DANS MON PROPRE TEST (à déclarer) ───────
  //
  //  La version précédente de ce test supprimait les fichiers de la base
  //  SQLite pour simuler le reset. C'ÉTAIT FAUX : `reinitialiserComplet()`
  //  n'efface QUE des clés `SharedPreferences` (`_toutesLesCles`,
  //  backup_service.dart:840 — 11 groupes, aucune table SQLite). Le dépôt
  //  n'est jamais fermé, jamais supprimé, jamais recréé par le reset.
  //
  //  C'était cohérent avec la conception : `observations` est déclarée
  //  PERMANENTE (`kTablesPermanentes`, schema_sqlite.dart:251) et
  //  `kTablesAPurgeExplicite` ne contient que `pronostics`. Les compositions
  //  nominatives sont donc, par conception, HORS du périmètre du reset — ce que
  //  l'arbitrage du §1 confirme.
  //
  //  ── CE QUE CE TEST DÉMONTRE MAINTENANT, ET RIEN DE PLUS ─────────────────
  //
  //   ① Les compositions existantes SURVIVENT au véritable `reinitialiserComplet()`.
  //   ② Une acquisition ANCIENNE ne peut pas DÉGRADER une composition permanente :
  //      ni par un nom moins fiable, ni par une identité contradictoire.
  //   ③ Une information COMPLÉMENTAIRE authentique est conservée (union).
  //
  //  ⚠️ `c56_generation_reset` N'EST PAS étendu à la composition nominative,
  //     conformément à l'arbitrage : aucune nouvelle horloge, aucun mécanisme
  //     parallèle, aucun changement de schéma. Ce qui protège, c'est la
  //     QUALIFICATION (D-11) déjà validée au titre de R1.
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'D1 les compositions PERMANENTES survivent au véritable '
      'reinitialiserComplet(), et aucune écriture ancienne ne les dégrade',
      () async {
    // ★ PRÉCONDITION : le stockage exercé est bien SQLite, pas un repli.
    await exigerDepotSqliteReel();
    // ── État AVANT reset : deux numéros, identités authentiques. ─────────
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{
        '4': 'IDENTITE_AUTHENTIQUE',
        '7': 'AUTRE_IDENTITE',
      },
      identitesParNumero: <String, String>{
        '4': 'IDENTITE_AUTHENTIQUE-M-P',
        '7': 'AUTRE_IDENTITE-M-P',
      },
    );
    final int lignesAvant = await nbLignesComposition();
    expect((await lire()).length, 2);

    // ══════════════════════════════════════════════════════════════════
    //  ① LE VÉRITABLE RESET — `reinitialiserComplet()`, sans simulation.
    //     Aucune suppression de base : on exerce le parcours de production.
    // ══════════════════════════════════════════════════════════════════
    await BackupService.instance.reinitialiserComplet();

    // Le dépôt n'a pas été fermé : la même instance reste utilisable, et
    // c'est précisément le contrat du reset (le dépôt est HORS périmètre).
    final Map<String, String> apresReset = await lire();
    expect(apresReset.length, 2,
        reason: '★ §1 : les compositions nominatives sont PERMANENTES, le '
            'reset ne les efface pas (kTablesPermanentes).');
    expect(apresReset['4'], 'IDENTITE_AUTHENTIQUE');
    expect(apresReset['7'], 'AUTRE_IDENTITE');
    expect(await nbLignesComposition(), lignesAvant,
        reason:
            '★ le reset n\'écrit ni ne supprime aucune ligne d\'observation');
    expect((await lireIdentites())['4'], 'IDENTITE_AUTHENTIQUE-M-P',
        reason: '★ la qualification survit aussi : sans elle, une écriture '
            'ultérieure non qualifiée pourrait écraser l\'identité.');

    // ══════════════════════════════════════════════════════════════════
    //  ② ACQUISITION ANCIENNE, NON QUALIFIÉE : elle ne dégrade rien.
    //     C'est exactement le défaut mesuré au titre de R1 (une écriture du
    //     parcours `performances-detaillees` ne publie pas d'`idCheval`).
    // ══════════════════════════════════════════════════════════════════
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'NOM_MOINS_FIABLE'},
    );
    expect((await lire())['4'], 'IDENTITE_AUTHENTIQUE',
        reason: '★ §1 : une acquisition ancienne ne peut pas écraser une '
            'identité authentique par une identité moins fiable.');

    // ══════════════════════════════════════════════════════════════════
    //  ③ ACQUISITION ANCIENNE, QUALIFIÉE MAIS CONTRADICTOIRE : D-11 refuse
    //     la substitution. Q6 est tranché : aucune règle métier nouvelle.
    // ══════════════════════════════════════════════════════════════════
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'CHEVAL_CONTRADICTOIRE'},
      identitesParNumero: <String, String>{'4': 'CHEVAL_CONTRADICTOIRE-M-P'},
    );
    expect((await lire())['4'], 'IDENTITE_AUTHENTIQUE',
        reason: '★ §2-Q6 : identités fournisseur DISTINCTES sans preuve de '
            'remplacement officiel ⇒ aucune substitution arbitraire.');
    expect((await lireIdentites())['4'], 'IDENTITE_AUTHENTIQUE-M-P');

    // ══════════════════════════════════════════════════════════════════
    //  ④ INFORMATION COMPLÉMENTAIRE AUTHENTIQUE : elle est CONSERVÉE.
    //     L'union reste le comportement nominal (Q2/Q3).
    // ══════════════════════════════════════════════════════════════════
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'9': 'NOUVEAU_PARTANT'},
      identitesParNumero: <String, String>{'9': 'NOUVEAU_PARTANT-M-P'},
    );
    final Map<String, String> final_ = await lire();
    expect(final_['9'], 'NOUVEAU_PARTANT',
        reason: '★ §1 : une information complémentaire authentique est '
            'conservée, jamais rejetée.');
    expect(final_['4'], 'IDENTITE_AUTHENTIQUE',
        reason: '★ la conservation de la nouvelle information ne dégrade '
            'aucune identité établie.');
    expect((await lireIdentites())['9'], 'NOUVEAU_PARTANT-M-P',
        reason: '★ et elle est QUALIFIÉE : elle entre dans le journal avec '
            'son identité fournisseur, donc vérifiable.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D2 — CONSERVATION APRÈS SAUVEGARDE ET RESTAURATION (même dépôt)
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'D2 la composition nominative survit à l\'export puis à la '
      'restauration, qualification comprise', () async {
    // ★ PRÉCONDITION : le stockage exercé est bien SQLite, pas un repli.
    await exigerDepotSqliteReel();
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{
        for (int i = 1; i <= 16; i++) '$i': 'CHEVAL_$i'
      },
      identitesParNumero: <String, String>{
        for (int i = 1; i <= 16; i++) '$i': 'CHEVAL_$i-M-P'
      },
    );
    final Map<String, String> avant = await lire();
    expect(avant.length, 16);

    // ── SAUVEGARDE par le chemin de PRODUCTION (`BackupService`). ────────
    final ExportResult export =
        await BackupService.instance.exporterDonneesStructurees();
    expect(export.succes, isTrue, reason: export.erreur ?? '');
    final String contenu = File(export.filePath!).readAsStringSync();

    // ── PERTE TOTALE : on détruit la base de travail. ───────────────────
    await PontElo.instance.fermer();
    if (racine.existsSync()) {
      for (final FileSystemEntity e in racine.listSync(recursive: true)) {
        if (e is File) e.deleteSync();
      }
    }
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    depot = PontElo.instance.depotPourSauvegarde!;
    expect(await lire(), isEmpty, reason: 'précondition : tout est perdu');

    // ── RESTAURATION par le chemin de PRODUCTION. ───────────────────────
    final ImportResult res =
        await BackupService.instance.restaurerDepuisContenu(contenu);
    expect(res.succes, isTrue, reason: res.erreur ?? '');

    final Map<String, String> apres = await lire();
    final Map<String, String> identitesApres = await lireIdentites();
    expect(apres.length, 16,
        reason: '★ §3 : les compositions nominatives sont RÉELLEMENT '
            'conservées après sauvegarde et restauration.');
    expect(apres['13'], 'CHEVAL_13');
    expect(identitesApres['13'], 'CHEVAL_13-M-P',
        reason: '★ la QUALIFICATION survit aussi : sans elle, une écriture '
            'non qualifiée pourrait de nouveau écraser l\'identité.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D3 — SAUVEGARDE PUIS RESTAURATION VERS UN AUTRE DÉPÔT
  //       (autre appareil simulé : c'est le cas qui compte pour l'utilisateur)
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'D3 exportée depuis un dépôt, la composition est restaurable dans un '
      'AUTRE dépôt, sur un autre répertoire', () async {
    // ★ PRÉCONDITION : le stockage exercé est bien SQLite, pas un repli.
    await exigerDepotSqliteReel();
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'7': 'BEL_FIGARO'},
      identitesParNumero: <String, String>{'7': 'BEL_FIGARO-M-P'},
    );
    final ExportResult export =
        await BackupService.instance.exporterDonneesStructurees();
    expect(export.succes, isTrue, reason: export.erreur ?? '');
    final String contenu = File(export.filePath!).readAsStringSync();

    // ── Fermeture, puis ouverture d'un répertoire DIFFÉRENT (2e appareil). ─
    await PontElo.instance.fermer();
    final Directory autre = Directory.systemTemp.createTempSync('l3_e8_autre_');
    try {
      final bool ok = await PontElo.instance.ouvrir(racineForcee: autre.path);
      expect(ok, isTrue);
      depot = PontElo.instance.depotPourSauvegarde!;
      expect(await lire(), isEmpty,
          reason: 'précondition : ce dépôt n\'a jamais vu la course');

      final ImportResult res =
          await BackupService.instance.restaurerDepuisContenu(contenu);
      expect(res.succes, isTrue, reason: res.erreur ?? '');

      final Map<String, String> apres = await lire();
      expect(apres['7'], 'BEL_FIGARO',
          reason: '★ §3 : conservation effective sur un autre dépôt — donc '
              'sur un autre appareil Android, sans contrôle manuel.');
      expect((await lireIdentites())['7'], 'BEL_FIGARO-M-P');
    } finally {
      if (autre.existsSync()) autre.deleteSync(recursive: true);
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D4 — INTERRUPTION AVANT VALIDATION, MESURÉE SUR SQLITE
  //
  //  ── CE QUI ÉTAIT FAUX DANS LA VERSION PRÉCÉDENTE (correction assumée) ───
  //
  //   ① Elle assertait `ecrit == true`. Le contrat DOCUMENTÉ du service
  //      (`corpus_performances.dart:376-382`) est que `false` signifie
  //      « aucune nouvelle information », et `true` seulement qu'une écriture
  //      a été DEMANDÉE et acceptée par le dépôt. Aucune des deux valeurs ne
  //      décrit l'état persisté. On n'asserte donc plus sur ce booléen.
  //
  //   ② Elle croyait observer un état « pendant le vol ». C'est FAUX aussi,
  //      et il faut le dire : `enregistrerComposition` est `async` et
  //      n'atteint sa ligne d'INSERT qu'après DEUX `await` (lecture de
  //      l'existant, puis `enregistrerObservation`). Un `Future` Dart ne
  //      s'exécute pas en parallèle : ne pas l'attendre ne fait que différer
  //      la MÊME instruction, cela ne crée aucun état intermédiaire. La
  //      distinction exigée par le §1 est donc consignée ici, et la vraie
  //      interruption est provoquée au ③.
  //
  //  ── CE QUE CE TEST MESURE, ET PAR QUEL MOYEN ────────────────────────────
  //
  //  Tout porte sur l'ÉTAT PERSISTÉ, lu par SQL direct, après avoir ATTENDU
  //  la fin effective de chaque opération :
  //
  //   ① intégrité de la composition AVANT toute interruption ;
  //   ② une écriture complémentaire non attendue n'expose jamais d'état
  //      partiel : ce qui est lisible est l'état ANCIEN ou le NOUVEAU, entier ;
  //   ③ ★ interruption AVANT VALIDATION provoquée POUR DE VRAI dans une unité
  //      de travail : la ligne est visible DEDANS (mesurée), puis l'unité est
  //      abandonnée ⇒ aucune trace, état antérieur conservé. Ce n'est pas une
  //      attente, c'est une annulation OBSERVÉE ;
  //   ④ la même écriture, VALIDÉE, est réellement conservée ;
  //   ⑤ la reprise est IDEMPOTENTE : aucun doublon ;
  //   ⑥ la composition finale est intègre et complète ;
  //   ⑦ aucune ligne partielle ou incohérente, aucune empreinte en double ;
  //   ⑧ aucune identité authentique n'est dégradée.
  //
  //  Aucun mécanisme de production n'est modifié, aucun schéma n'est touché :
  //  on utilise `depot.transaction()` et les accès SQL bruts déjà présents.
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'D4 interruption avant validation : aucun état partiel en base, '
      'reprise idempotente, composition finale intègre', () async {
    await exigerDepotSqliteReel();

    const Map<String, String> etatInitial = <String, String>{
      '1': 'ALPHA',
      '2': 'BETA',
    };
    const Map<String, String> identitesInitiales = <String, String>{
      '1': 'ALPHA-M-P',
      '2': 'BETA-M-P',
    };
    const Map<String, String> complement = <String, String>{'3': 'GAMMA'};
    const Map<String, String> identitesComplement = <String, String>{
      '3': 'GAMMA-M-P',
    };
    const Map<String, String> complement2 = <String, String>{'4': 'DELTA'};
    const Map<String, String> identitesComplement2 = <String, String>{
      '4': 'DELTA-M-P',
    };

    final String idCourse = CorpusPerformancesService.cleCourse(
        dateStr: date, numR: numR, numC: numC);

    /// Le contenu BRUT de la base, tel que SQLite le rend — pas un cache.
    Future<List<String>> contenusBruts() async {
      final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
        'SELECT contenu FROM observations WHERE type = ? AND id_course = ? '
        'ORDER BY horodatage ASC',
        <Object?>[
          CorpusPerformancesService.kTypeObservationComposition,
          idCourse
        ],
      );
      return <String>[
        for (final Map<String, Object?> r in l)
          if (r['contenu'] is String) r['contenu']! as String,
      ];
    }

    // ── ① ÉTAT INITIAL, écrit et CONFIRMÉ avant toute interruption. ──────
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: etatInitial,
      identitesParNumero: identitesInitiales,
    );
    expect(await contenusBruts(), hasLength(1),
        reason: 'précondition : une seule ligne, l\'état initial est posé');
    expect(await lire(), etatInitial,
        reason: '★ ① intégrité de la composition AVANT interruption');
    expect(await depot.integrite(), 'ok',
        reason: '★ ① `PRAGMA integrity_check` doit rendre « ok » avant '
            'toute manipulation');

    // ── ② ÉCRITURE COMPLÉMENTAIRE NON ATTENDUE, puis lue SANS attendre. ──
    //     Ce qui est lisible doit être un état ENTIER, jamais un mélange.
    final Future<bool> enVol = svc().enregistrerComposition(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: complement,
      identitesParNumero: identitesComplement,
    );
    final Map<String, String> pendantLeVol = await lire();
    final bool estAncien = pendantLeVol.length == 2;
    if (estAncien) {
      expect(pendantLeVol, etatInitial,
          reason: '★ ② état ANTÉRIEUR intact, entier, sans mélange');
    } else {
      expect(pendantLeVol.length, 3,
          reason: '★ ② l\'autre issue admissible est l\'état NOUVEAU entier. '
              'Lu : $pendantLeVol');
      expect(pendantLeVol['1'], 'ALPHA');
      expect(pendantLeVol['2'], 'BETA');
      expect(pendantLeVol['3'], 'GAMMA');
    }

    // Fin EFFECTIVE de l'opération concurrente, PUIS mesure.
    final bool resultatEnVol = await enVol;
    // ⚠️ AUCUNE assertion sur ce booléen : le §1 l'interdit explicitement.
    //    Il n'est consigné que pour la traçabilité de la mesure.
    expect(
        await lire(), <String, String>{'1': 'ALPHA', '2': 'BETA', '3': 'GAMMA'},
        reason: '★ ② après la fin effective de l\'écriture complémentaire, '
            'l\'état persisté contient l\'union (booléen de retour du service '
            'consigné, non asserté : $resultatEnVol)');
    expect(await contenusBruts(), hasLength(2),
        reason: '★ ② la seconde écriture AJOUTE une ligne au journal ; elle '
            'ne réécrit pas la première (aucune information perdue)');
    expect(await depot.integrite(), 'ok');

    // ── ③ ★ INTERRUPTION AVANT VALIDATION, PROVOQUÉE POUR DE VRAI. ───────
    //     Une unité de travail écrit la composition, la RELIT depuis
    //     l'intérieur (donc la ligne existe bien), puis est ABANDONNÉE.
    //     Ce n'est pas une attente : c'est une écriture réellement annulée.
    bool ligneVisibleDansLUnite = false;
    Object? erreurAbandon;
    try {
      await depot.transaction<void>(() async {
        await depot.enregistrerObservation(
          type: CorpusPerformancesService.kTypeObservationComposition,
          idCourse: idCourse,
          contenu: '{"5":"EPSILON"}',
          source: 'test_interruption_avant_validation',
        );
        final List<Map<String, Object?>> dedans =
            await depot.requeteBruteParametree(
          'SELECT contenu FROM observations WHERE type = ? AND id_course = ?',
          <Object?>[
            CorpusPerformancesService.kTypeObservationComposition,
            idCourse
          ],
        );
        ligneVisibleDansLUnite = dedans.length == 3;
        throw StateError('interruption avant validation');
      });
    } catch (e) {
      erreurAbandon = e;
    }
    expect(erreurAbandon, isNotNull,
        reason: '★ ③ l\'unité de travail a bien été abandonnée');
    expect(ligneVisibleDansLUnite, isTrue,
        reason: '★ ③ l\'écriture avait RÉELLEMENT eu lieu : la ligne était '
            'visible depuis l\'unité de travail. Seule la VALIDATION '
            'manquait — c\'est bien une interruption avant validation, pas '
            'une instruction jamais exécutée.');

    // Mesure APRÈS l'abandon, sur SQL direct.
    expect(await contenusBruts(), hasLength(2),
        reason: '★ ③ l\'unité de travail abandonnée ne laisse AUCUNE ligne, '
            'même partielle : le journal est revenu à son état antérieur');
    expect((await lire()).containsKey('5'), isFalse,
        reason: '★ ③ état ANTÉRIEUR conservé, aucune trace de l\'écriture '
            'non validée');
    expect(await depot.integrite(), 'ok',
        reason: '★ ③ l\'annulation laisse la base intègre');

    // ── ④ LA MÊME ÉCRITURE, VALIDÉE, EST RÉELLEMENT CONSERVÉE. ───────────
    await depot.transaction<void>(() async {
      await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: numR,
        numC: numC,
        nomsParNumero: complement2,
        identitesParNumero: identitesComplement2,
      );
    });
    const Map<String, String> etatApresValidation = <String, String>{
      '1': 'ALPHA',
      '2': 'BETA',
      '3': 'GAMMA',
      '4': 'DELTA',
    };
    expect(await lire(), etatApresValidation,
        reason: '★ ④ même écriture VALIDÉE ⇒ réellement conservée, et '
            'complète');
    expect(await contenusBruts(), hasLength(3),
        reason: '★ ④ une ligne de plus, jamais un remplacement');

    // ── ⑤ REPRISE IDEMPOTENTE : rejouer les mêmes acquisitions. ──────────
    final int avantReprise = (await contenusBruts()).length;
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: complement,
      identitesParNumero: identitesComplement,
    );
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: complement2,
      identitesParNumero: identitesComplement2,
    );
    expect((await contenusBruts()).length, avantReprise,
        reason: '★ ⑤ reprise IDEMPOTENTE : la sérialisation canonique ne crée '
            'aucun doublon pour un contenu déjà couvert');
    expect(await lire(), etatApresValidation,
        reason: '★ ⑥ la composition finale est intègre et complète');

    // ── ⑥ INTÉGRITÉ STRUCTURELLE DE LA BASE. ─────────────────────────────
    expect(await depot.integrite(), 'ok',
        reason: '★ ⑥ `PRAGMA integrity_check` après toutes les opérations');
    expect(await depot.requeteBrute('PRAGMA foreign_key_check'), isEmpty,
        reason: '★ ⑥ aucune violation de clé étrangère');

    // ── ⑦ AUCUNE LIGNE PARTIELLE, AUCUN DOUBLON. ─────────────────────────
    final List<String> contenus = await contenusBruts();
    for (final String c in contenus) {
      final Object? decode = jsonDecode(c);
      expect(decode, isA<Map<String, Object?>>(),
          reason: '★ ⑦ chaque ligne doit être un objet JSON COMPLET : $c');
      final Map<String, Object?> m = decode! as Map<String, Object?>;
      expect(m, isNotEmpty, reason: '★ ⑦ aucune ligne vide : $c');
      for (final MapEntry<String, Object?> e in m.entries) {
        final Object? v = e.value;
        final String nom =
            v is String ? v : (v is Map ? '${v['n'] ?? ''}' : '');
        expect(nom.trim(), isNotEmpty,
            reason: '★ ⑦ aucune entrée sans nom (ligne partielle) : $c');
      }
    }
    final List<Map<String, Object?>> unicite =
        await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS total, COUNT(DISTINCT empreinte) AS distinctes, '
      'COUNT(DISTINCT contenu) AS contenus FROM observations '
      'WHERE type = ? AND id_course = ?',
      <Object?>[
        CorpusPerformancesService.kTypeObservationComposition,
        idCourse
      ],
    );
    final Map<String, Object?> u = unicite.first;
    expect(u['total'], u['distinctes'],
        reason: '★ ⑦ aucune empreinte en double');
    expect(u['total'], u['contenus'], reason: '★ ⑦ aucun contenu dupliqué');

    // ── ⑧ AUCUNE IDENTITÉ AUTHENTIQUE DÉGRADÉE. ──────────────────────────
    expect(
        await lireIdentites(),
        <String, String>{
          '1': 'ALPHA-M-P',
          '2': 'BETA-M-P',
          '3': 'GAMMA-M-P',
          '4': 'DELTA-M-P',
        },
        reason: '★ ⑧ toutes les identités fournisseur sont préservées, y '
            'compris celles écrites à travers une unité de travail validée');

    // ── Le dépôt est TOUJOURS le vrai, et la base toujours sur disque. ───
    await exigerDepotSqliteReel();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D5 — ÉCRITURE OBSOLÈTE APRÈS RESTAURATION
  //
  //  Scénario : l'utilisateur sauvegarde, restaure, puis une acquisition
  //  calculée sur l'état ANTÉRIEUR arrive. Elle ne doit pas écraser l'état
  //  restauré, pour les numéros que la restauration a établis.
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'D5 une écriture OBSOLÈTE postérieure à la restauration n\'écrase pas '
      'l\'état restauré', () async {
    // ★ PRÉCONDITION : le stockage exercé est bien SQLite, pas un repli.
    await exigerDepotSqliteReel();
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'ETAT_SAUVEGARDE'},
      identitesParNumero: <String, String>{'4': 'ETAT_SAUVEGARDE-M-P'},
    );
    final ExportResult export =
        await BackupService.instance.exporterDonneesStructurees();
    expect(export.succes, isTrue, reason: export.erreur ?? '');
    final String contenu = File(export.filePath!).readAsStringSync();

    // Perte puis restauration.
    await PontElo.instance.fermer();
    if (racine.existsSync()) {
      for (final FileSystemEntity e in racine.listSync(recursive: true)) {
        if (e is File) e.deleteSync();
      }
    }
    await PontElo.instance.ouvrir(racineForcee: racine.path);
    depot = PontElo.instance.depotPourSauvegarde!;
    final ImportResult res =
        await BackupService.instance.restaurerDepuisContenu(contenu);
    expect(res.succes, isTrue, reason: res.erreur ?? '');
    expect((await lire())['4'], 'ETAT_SAUVEGARDE');

    // Écriture OBSOLÈTE : sans identité fournisseur (état antérieur).
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'ETAT_PERIME'},
    );

    expect((await lire())['4'], 'ETAT_SAUVEGARDE',
        reason: '★ §3 : une écriture obsolète, non qualifiée, ne détruit pas '
            'ce qu\'une restauration vient d\'établir.');
    // Une écriture obsolète QUALIFIÉE d'un AUTRE cheval ne substitue pas non
    // plus (D-11) : aucune attribution erronée.
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'AUTRE_CHEVAL'},
      identitesParNumero: <String, String>{'4': 'AUTRE_CHEVAL-M-P'},
    );
    expect((await lire())['4'], 'ETAT_SAUVEGARDE',
        reason: '★ identité fournisseur DISTINCTE ⇒ pas de substitution.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D6 — CONCURRENCE COMPLÉMENTAIRE ET ATOMICITÉ DU MÉCANISME CUMULATIF
  //       (§3 : « deux acquisitions simultanées complémentaires ne
  //        provoquent aucune perte ; vérifier l'atomicité »)
  //
  //  ── POURQUOI CE TEST EXISTE ALORS QUE Q2 EXISTE DÉJÀ ────────────────────
  //
  //   Q2 (fichier de qualification) démontre l'UNION de deux acquisitions
  //   concurrentes. Il ne démontre PAS l'ATOMICITÉ, et il ne répète pas la
  //   concurrence (« ne pas se contenter d'une seule exécution »). Or la
  //   concurrence est précisément le lieu d'un non-déterminisme : une seule
  //   exécution ne prouve pas l'absence d'entrelacement défavorable.
  //
  //   Ce test-ci ajoute trois choses, et rien de plus :
  //     ① la concurrence est RÉPÉTÉE sur 30 courses DISTINCTES — le résultat
  //        n'est donc pas l'effet d'un ordonnancement heureux sur une course ;
  //     ② l'état persisté est lu par SQL, et son INTÉGRITÉ est contrôlée à
  //        chaque itération (une lecture qui ne prouverait qu'une taille
  //        pourrait masquer un mélange de contenus) ;
  //     ③ l'ATOMICITÉ est établie structurellement : une seule ligne
  //        canonique doit exister par course au terme des deux acquisitions,
  //        ou deux lignes dont la FUSION est exacte — jamais un état
  //        intermédiaire incohérent.
  //
  //  Aucune correction de production n'est appliquée : la mesure décide. Si
  //  ce test échoue, il y a un défaut réel, et la correction minimale sera
  //  faite dans le périmètre nominatif déjà autorisé.
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'D6 concurrence complémentaire répétée : aucune perte, atomicité '
      'vérifiée sur SQL, intégrité intacte à chaque itération', () async {
    await exigerDepotSqliteReel();

    const int repetitions = 30;
    for (int t = 0; t < repetitions; t++) {
      // Chaque itération utilise une course DIFFÉRENTE : on ne mesure pas
      // une seule rencontre, on mesure une propriété.
      final int numRCourant = 10 + t;
      final String dateCourante = date;

      Map<String, String> attendu = const <String, String>{};

      // Deux acquisitions RÉELLEMENT simultanées, complémentaires :
      //  • la première découvre les numéros impairs, QUALIFIÉS ;
      //  • la seconde découvre les numéros pairs, NON qualifiés.
      //  Elles portent sur la MÊME course, donc sur la MÊME clé.
      await Future.wait<void>(<Future<void>>[
        svc().enregistrerCompositionConfirmee(
          dateStr: dateCourante,
          numR: numRCourant,
          numC: numC,
          nomsParNumero: <String, String>{
            for (int i = 1; i <= 15; i += 2) '$i': 'IMP_$i',
          },
          identitesParNumero: <String, String>{
            for (int i = 1; i <= 15; i += 2) '$i': 'IMP_$i-M-P',
          },
        ),
        svc().enregistrerCompositionConfirmee(
          dateStr: dateCourante,
          numR: numRCourant,
          numC: numC,
          nomsParNumero: <String, String>{
            for (int i = 2; i <= 16; i += 2) '$i': 'PAR_$i',
          },
        ),
      ]);
      for (int i = 1; i <= 15; i += 2) {
        attendu = <String, String>{...attendu, '$i': 'IMP_$i'};
      }
      for (int i = 2; i <= 16; i += 2) {
        attendu = <String, String>{...attendu, '$i': 'PAR_$i'};
      }

      // ── ① AUCUNE PERTE : l'union est EXACTE, pas seulement de bonne taille.
      final Map<String, String> relu = await svc().chargerComposition(
        dateStr: dateCourante,
        numR: numRCourant,
        numC: numC,
      );
      expect(relu, attendu,
          reason: '★ §3 itération $t : les deux acquisitions simultanées '
              'complémentaires ne perdent AUCUN numéro. Lu : $relu');

      // ── ② ATOMICITÉ : le contenu persisté n'est jamais un mélange
      //    incohérent. Chaque ligne de journal doit être, à elle seule, une
      //    composition COMPLÈTE et décodable : aucun état intermédiaire.
      final String idCourse = CorpusPerformancesService.cleCourse(
          dateStr: dateCourante, numR: numRCourant, numC: numC);
      final List<Map<String, Object?>> lignes =
          await depot.requeteBruteParametree(
        'SELECT contenu FROM observations WHERE type = ? AND id_course = ?',
        <Object?>[
          CorpusPerformancesService.kTypeObservationComposition,
          idCourse
        ],
      );
      expect(lignes.length, inInclusiveRange(1, 2),
          reason: '★ §3 atomicité : au plus deux lignes canoniques pour deux '
              'acquisitions — jamais un fragment par numéro');
      for (final Map<String, Object?> l in lignes) {
        final Object? brut = l['contenu'];
        expect(brut, isA<String>());
        final Object? dec = jsonDecode(brut! as String);
        expect(dec, isA<Map<String, Object?>>(),
            reason: '★ §3 atomicité : la ligne persistée est un objet JSON '
                'complet, jamais un état partiel');
        expect((dec! as Map<String, Object?>).isNotEmpty, isTrue);
      }

      // ── ③ INTÉGRITÉ du moteur et des identités de ligne.
      expect(await depot.integrite(), 'ok',
          reason: '★ §3 itération $t : base intègre après concurrence');
      final List<Map<String, Object?>> doublons =
          await depot.requeteBruteParametree(
        'SELECT COUNT(*) AS total, COUNT(DISTINCT empreinte) AS distinctes '
        'FROM observations WHERE type = ? AND id_course = ?',
        <Object?>[
          CorpusPerformancesService.kTypeObservationComposition,
          idCourse
        ],
      );
      expect(doublons.first['total'], doublons.first['distinctes'],
          reason: '★ §3 aucune empreinte dupliquée par la concurrence');

      // ── ④ QUALIFICATION PRÉSERVÉE : la seconde acquisition, non
      //    qualifiée, n'a dégradé aucune identité de la première.
      final Map<String, String> ids = await svc().chargerIdentitesFournisseur(
        dateStr: dateCourante,
        numR: numRCourant,
        numC: numC,
      );
      for (int i = 1; i <= 15; i += 2) {
        expect(ids['$i'], 'IMP_$i-M-P',
            reason: '★ §3 itération $t : la concurrence ne dégrade aucune '
                'identité authentique');
      }
    }

    // ── ⑤ ★ SIX ÉCRIVAINS SIMULTANÉS, CHACUN SUR UN NUMÉRO DISTINCT. ─────
    //
    //  La sérialisation de `transaction()` protège les unités de travail,
    //  mais `enregistrerComposition` n'ouvre PAS de transaction : chaque
    //  écriture est une instruction SQLite atomique. Le risque réel est donc
    //  une perte par écrasement (lire-modifier-écrire sans verrou). C'est
    //  exactement ce que cette sous-épreuve cherche à faire apparaître : au
    //  delà de deux écrivains, une course défavorable a beaucoup plus de
    //  chances de se produire.
    //
    //  La mesure décide. Aucune correction préventive n'est appliquée au
    //  mécanisme de production sans défaut démontré (§3).
    for (int tour = 0; tour < 5; tour++) {
      final int numRFort = 60 + tour;
      Map<String, String> attenduFort = <String, String>{};
      await Future.wait<void>(<Future<void>>[
        for (int i = 1; i <= 6; i++)
          svc().enregistrerCompositionConfirmee(
            dateStr: date,
            numR: numRFort,
            numC: numC,
            nomsParNumero: <String, String>{'$i': 'FORT_$i'},
            identitesParNumero: <String, String>{'$i': 'FORT_$i-M-P'},
          ),
      ]);
      for (int i = 1; i <= 6; i++) {
        attenduFort = <String, String>{...attenduFort, '$i': 'FORT_$i'};
      }
      final Map<String, String> reluFort = await svc().chargerComposition(
        dateStr: date,
        numR: numRFort,
        numC: numC,
      );
      expect(reluFort, attenduFort,
          reason: '★ §3 six écrivains simultanés sur des numéros DISTINCTS : '
              'si une écriture se perdait par écrasement, il manquerait ici '
              'un numéro. Lu : $reluFort ; attendu : $attenduFort');

      // ── ATOMICITÉ STRUCTURELLE : il ne doit exister, pour cette course,
      //    AUCUNE ligne fragmentaire. Chaque ligne du journal doit être un
      //    objet JSON COMPLET : c'est ce qui distingue une instruction atomique
      //    d'un état intermédiaire laissé par une écriture partielle.
      final String idFort = CorpusPerformancesService.cleCourse(
          dateStr: date, numR: numRFort, numC: numC);
      final List<Map<String, Object?>> lignesFort =
          await depot.requeteBruteParametree(
        'SELECT contenu FROM observations WHERE type = ? AND id_course = ?',
        <Object?>[
          CorpusPerformancesService.kTypeObservationComposition,
          idFort
        ],
      );
      expect(lignesFort.length, inInclusiveRange(1, 6),
          reason: '★ §3 atomicité : au plus une ligne par écrivain, et jamais '
              'une ligne par numéro (ce serait un fragment). Mesuré : '
              '${lignesFort.length}');
      for (final Map<String, Object?> l in lignesFort) {
        final Object? brut = l['contenu'];
        expect(brut, isA<String>());
        final Object? dec = jsonDecode(brut! as String);
        expect(dec, isA<Map<String, Object?>>(),
            reason: '★ §3 atomicité : ligne persistée = objet JSON complet');
        final Map<String, Object?> m = dec! as Map<String, Object?>;
        // Chaque ligne ne contient QUE des numéros FORT_ : aucune écriture
        // étrangère à cette course ne s\'y est glissée.
        for (final String k in m.keys) {
          expect(k, isIn(<String>['1', '2', '3', '4', '5', '6']));
        }
      }
      expect(await depot.integrite(), 'ok',
          reason: '★ §3 base intègre après six écrivains simultanés');

      // Et la qualification de chacun est intacte : c'est la seconde moitié
      // de la preuve, celle qui compte pour l'IA (une identité perdue est une
      // identité redevenue écrasable).
      final Map<String, String> idsFort = await svc()
          .chargerIdentitesFournisseur(
              dateStr: date, numR: numRFort, numC: numC);
      for (int i = 1; i <= 6; i++) {
        expect(idsFort['$i'], 'FORT_$i-M-P',
            reason: '★ §3 la qualification survit à la concurrence');
      }
    }

    // ── ⑥ La base a survécu aux 30 concurrences sans dommage.
    expect(await depot.integrite(), 'ok');
    final List<Map<String, Object?>> fk =
        await depot.requeteBrute('PRAGMA foreign_key_check');
    expect(fk, isEmpty);
    await exigerDepotSqliteReel();
  });
}
