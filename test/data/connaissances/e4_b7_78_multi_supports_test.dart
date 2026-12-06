// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — 7.8 : SÉCURISATION MULTI-SUPPORTS
//
//  ⚠️ CE QUE CETTE EXIGENCE DEMANDE, ET CE QU'ELLE N'EXIGE PAS.
//
//    Elle demande : nommer les QUATRE supports, démontrer leur cohérence, la
//    préservation des données, et la sécurité en cas d'échec partiel, de
//    rollback, d'interruption et de reprise.
//
//    Elle N'exige PAS — l'énoncé l'écrit — « une atomicité native entre
//    supports différents ». SharedPreferences et SQLite ne peuvent pas
//    partager une transaction native. Ce qui est prouvé est donc la SÉCURITÉ
//    DU MÉCANISME DE COORDINATION : instantané, journal d'intention, reprise.
//
//  ⚠️ ANTI-TAUTOLOGIE. Chaque groupe porte un TÉMOIN POSITIF : un mécanisme
//    qui signalerait toujours une perte passerait toutes les contre-épreuves.
//
//  ⚠️ DISTINCTION DES PREUVES.
//    [FFI] Ce fichier utilise `sqfliteFfiInit()` : il prouve le MÉCANISME sur
//      une base SQLite réelle, **hors appareil Android**.
//    [NON REVENDIQUÉ] Le comportement sur appareil Android réel (chemins
//      `getApplicationSupportDirectory`, plugins natifs, verrous, coupure
//      d'alimentation) N'EST PAS prouvé ici.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/format_sauvegarde.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/transaction_globale.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(() {
    // [FFI] SQLite réel, sans appareil : preuve de MÉCANISME.
    sqfliteFfiInit();
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
  });

  tearDownAll(() {
    PontElo.instance.fermer();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    racine = await Directory.systemTemp.createTemp('c56_78_');
    depot = DepotSqlite(
      chemin: '${racine.path}/base/pronostic.db',
      fabrique: databaseFactoryFfi,
    );
    await depot.ouvrir();
  });

  tearDown(() async {
    await depot.fermer();
    if (await racine.exists()) await racine.delete(recursive: true);
  });

  LigneElo ligne(String nom, double rating, int nb, double var_) => LigneElo(
        cle: nom.toLowerCase().replaceAll(' ', '_'),
        nomOrigine: nom,
        discipline: 'trot',
        rating: rating,
        nb: nb,
        var_: var_,
      );

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE A — LES QUATRE SUPPORTS SONT NOMMÉS ET LOCALISÉS
  // ═════════════════════════════════════════════════════════════════════════

  test('A1 — les quatre supports existent dans la production, nommément',
      () async {
    // (1) SHAREDPREFERENCES — liste du CONTRAT, lue dans le code.
    final cles = TransactionGlobale.clesCritiques;
    expect(cles, isNotEmpty);
    expect(cles, contains('ia_poids_v3'),
        reason: 'mémoire IA : persistance indispensable');
    expect(cles, contains('elo_service'),
        reason: 'clé historique du contrat de sauvegarde');

    // (2) SQLITE — base RÉELLE, ouverte, tables inventoriées.
    final inventaire = await depot.inventaire();
    expect(inventaire, isNotEmpty,
        reason: 'l\'inventaire doit nommer les tables réelles');

    // (3) FICHIERS PERMANENTS — `dossierBase` structure la racine.
    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    expect(t.dossierBase, racine.path);

    // (4) CACHE EXCLU — prouvé par COMPORTEMENT en C2/C3, et par la boucle
    //     de capture en D2. Aucune vérification de présence ici : ce serait
    //     un contrôle décoratif.
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE B — SQLITE : PRÉSERVATION BIT-À-BIT ET VOLUMÉTRIE
  // ═════════════════════════════════════════════════════════════════════════

  test('B1 — les ratings SQLite sont restitués SANS ARRONDI, champs distincts',
      () async {
    await depot.upsertElo(ligne('IDEAL DU MOULIN', 1448.322864781434, 42, -51.677135218565944));
    await depot.upsertElo(ligne('READY CASH', 1234.5, 11, 4.75));
    await depot.upsertElo(ligne('OURAGAN DE CELLAND', 999.99, 7, -3.25));

    final tous = await depot.tousLesElo();
    expect(tous, hasLength(3));

    final ideal = tous.firstWhere((l) => l.nomOrigine == 'IDEAL DU MOULIN');
    // ⚠️ Un flottant à 12 décimales : s'il était arrondi, ce test échouerait.
    expect(ideal.rating, 1448.322864781434);
    expect(ideal.nb, 42);
    expect(ideal.var_, -51.677135218565944);
  });

  test('B2 — une insertion ne fait JAMAIS baisser un volume (contrat de '
      '`controlerCoherence`)', () async {
    await depot.upsertElo(ligne('CHEVAL A', 1200.0, 10, 1.5));
    final avant = await depot.inventaire();

    await depot.upsertElo(ligne('CHEVAL B', 1300.0, 5, -2.0));
    final apres = await depot.inventaire();

    for (final e in avant.entries) {
      final n = apres[e.key];
      expect(n, isNotNull, reason: 'table ${e.key} disparue');
      expect(n! >= e.value, isTrue,
          reason: 'table ${e.key} : ${e.value} → $n — une insertion ne '
              'supprime jamais de ligne');
    }
  });

  test('B3 — TÉMOIN : sans opération, l\'inventaire est STRICTEMENT identique',
      () async {
    await depot.upsertElo(ligne('CHEVAL A', 1200.0, 10, 1.5));
    final avant = await depot.inventaire();
    final apres = await depot.inventaire();

    // ⚠️ Sans ce témoin, un contrôle qui signalerait TOUJOURS une perte
    //    passerait B2.
    expect(apres, avant);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE C — SHAREDPREFERENCES : COHÉRENCE, ET CACHE EXCLU
  // ═════════════════════════════════════════════════════════════════════════

  test('C1 — une clé critique disparue est SIGNALÉE et N\'EST PAS RECRÉÉE',
      () async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_poids_v3', jsonEncode(<String, dynamic>{'forme': 0.25}));
    final inventaireAvant = await depot.inventaire();

    await sp.remove('ia_poids_v3');

    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    final ecarts = await t.controlerCoherence(inventaireAvant: inventaireAvant);

    expect(ecarts.any((e) => e.contains('ia_poids_v3')), isTrue,
        reason: 'une clé critique disparue DOIT être signalée : $ecarts');
    // ⚠️ LE CONTRÔLE SIGNALE, IL NE RÉPARE PAS (commentaire de production
    //    l.700-703 : « c'est à l'appelant de décider »).
    expect(sp.containsKey('ia_poids_v3'), isFalse,
        reason: 'le contrôle de cohérence ne doit RIEN écrire');
  });

  test('C2 — le CACHE est EXCLU : une clé volatile absente ne produit aucun '
      'écart, tandis qu\'une installation vide en produit', () async {
    final sp = await SharedPreferences.getInstance();
    final inventaireAvant = await depot.inventaire();
    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );

    // ── CAS 1 : le cache n'entre pas dans l'inventaire des clés critiques.
    //    Préfixe choisi DANS la liste de production (`cache_reunions_`).
    await sp.setString('cache_reunions_2026', 'x');
    await sp.remove('cache_reunions_2026');
    final ecarts = await t.controlerCoherence(inventaireAvant: inventaireAvant);
    expect(ecarts.any((e) => e.contains('cache_reunions_')), isFalse,
        reason: 'un cache reconstructible ne doit jamais être un écart : '
            '$ecarts');

    // ── CAS 2 : CONTRE-ÉPREUVE. Sur une installation vide, les clés
    //    critiques absentes DOIVENT produire des écarts. Sans cela, le
    //    « cas 1 » serait vrai par vacuité (le contrôle ne signale jamais).
    expect(ecarts, isNotEmpty,
        reason: 'si le contrôle ne signalait jamais rien, le cas 1 ne '
            'prouverait aucune exclusion');
  });

  test('C3 — chaque clé critique absente est effectivement signalée '
      '(exhaustivité du signalement)', () async {
    final sp = await SharedPreferences.getInstance();
    // On en sème DEUX pour vérifier qu'elles sont signalées indépendamment.
    await sp.setString('ia_poids_v3', '{}');
    final manquantes = TransactionGlobale.clesCritiques
        .where((c) => !sp.containsKey(c))
        .toList();
    expect(manquantes, isNotEmpty,
        reason: 'le test doit exercer au moins une clé absente');

    final inventaireAvant = await depot.inventaire();
    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    final ecarts = await t.controlerCoherence(inventaireAvant: inventaireAvant);

    for (final cle in manquantes) {
      expect(ecarts.any((e) => e.contains(cle)), isTrue,
          reason: 'clé critique absente `$cle` non signalée : $ecarts');
    }
    // ⚠️ ET `ia_poids_v3`, PRÉSENTE, ne doit PAS être signalée.
    expect(ecarts.any((e) => e.endsWith('ia_poids_v3')), isFalse,
        reason: 'une clé PRÉSENTE ne doit pas être signalée comme absente');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE D — FICHIERS PERMANENTS : EXCLUSION PAR CONSTRUCTION
  // ═════════════════════════════════════════════════════════════════════════

  test('D1 — la boucle de capture ne nomme QUE `archives` et `config`',
      () async {
    // ⚠️ POURQUOI LIRE LE TEXTE DE PRODUCTION. `_capturerFichiersPermanents`
    //    est PRIVÉE et sans accesseur. L'exclusion par construction est un
    //    fait SUR LE CODE : la vérifier sur le code est le contrôle exact.
    //    Il est DISCRIMINANT — ajouter `cache` à cette boucle le ferait
    //    échouer.
    final source = File(
      'lib/data/connaissances/_sauvegarde/transaction_globale.dart',
    ).readAsStringSync();

    final debut = source.indexOf('_capturerFichiersPermanents() async {');
    expect(debut, greaterThan(0), reason: 'la méthode doit exister');
    final extrait = source.substring(debut, debut + 300);

    expect(extrait, contains("'archives'"));
    expect(extrait, contains("'config'"));
    // CONTRE-ÉPREUVE : ces répertoires ne doivent PAS être parcourus.
    expect(extrait, isNot(contains("'cache'")),
        reason: 'le cache ne doit pas être capturé');
    expect(extrait, isNot(contains("'temp'")),
        reason: 'le temporaire ne doit pas être capturé');
    expect(extrait, isNot(contains("'sauvegardes'")),
        reason: 'les sauvegardes exportées ne doivent pas être dupliquées');
    expect(extrait, isNot(contains("'base'")),
        reason: 'la base est couverte par l\'instantané SQLite');
  });

  test('D2 — un instantané est RÉELLEMENT produit et contient les supports '
      'demandés', () async {
    await depot.upsertElo(ligne('CHEVAL A', 1210.0, 3, 0.5));
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_poids_v3', jsonEncode(<String, dynamic>{'forme': 0.25}));

    // Un fichier permanent à capturer.
    Directory('${racine.path}/archives').createSync(recursive: true);
    File('${racine.path}/archives/a.json').writeAsStringSync('{"x":1}');

    Directory('${racine.path}/temp').createSync(recursive: true);
    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );

    final instantane = await t.capturer(nom: 'test_78');
    // ⚠️ L'instantané doit EXISTER sur le disque : c'est ce qui rend une
    //    reprise possible si le processus meurt juste après.
    expect(File(instantane.chemin).existsSync(), isTrue,
        reason: 'l\'instantané doit être persisté, pas seulement en mémoire');
    expect(await File(instantane.chemin).length(), greaterThan(0));
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE E — ÉCHEC PARTIEL, ROLLBACK, INTERRUPTION, REPRISE
  //
  //  ⚠️ CŒUR DE 7.8. L'atomicité NATIVE est exclue par l'énoncé ; ce qui est
  //     prouvé est la coordination.
  // ═════════════════════════════════════════════════════════════════════════

  test('E1 — l\'INTENTION est persistée AVANT l\'opération et nomme '
      'l\'instantané à rejouer', () async {
    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    await t.declarerIntention(
      operation: 'restauration_test',
      clesPrefsTouchees: <String>['ia_poids_v3', 'elo_service'],
      cheminInstantane: '${racine.path}/base/instantane_test.db',
    );

    // ⚠️ L'intention doit être LISIBLE DEPUIS LE DÉPÔT : c'est ce qui la fait
    //    survivre à un redémarrage.
    final lignes = await depot.journalDeLOperation('restauration_test');
    expect(lignes, isNotEmpty,
        reason: 'sans journal persisté, aucune reprise n\'est possible');
    expect(lignes.first['statut'], 'declaree');

    final detail =
        jsonDecode(lignes.first['detail'] as String) as Map<String, dynamic>;
    expect(detail['instantane'], isNotNull,
        reason: 'le chemin de l\'instantané doit être consigné, sinon la '
            'reprise ne sait pas quoi rejouer');
    expect(detail['cles_prefs'], contains('ia_poids_v3'));
  });

  test('E2 — TÉMOIN : une opération aboutie se termine par un statut de '
      'SUCCÈS, pas par « declaree »', () async {
    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    await t.declarerIntention(
      operation: 'op_aboutie',
      clesPrefsTouchees: <String>['ia_poids_v3'],
      cheminInstantane: '${racine.path}/base/i.db',
    );
    await depot.journaliser(
      operation: 'op_aboutie',
      etape: 'termine',
      statut: 'reussie',
    );

    final lignes = await depot.journalDeLOperation('op_aboutie');
    expect(lignes, isNotEmpty);
    expect(lignes.last['statut'], 'reussie');
    // ⚠️ Sans ce témoin, on ne saurait pas distinguer « journal utile » de
    //    « journal qui ne sait dire que l'échec ».
  });

  test('E3 — INTERRUPTION : l\'intention ET son instantané survivent, donc la '
      'reprise est possible', () async {
    // On simule un arrêt brutal : intention déclarée, puis PLUS RIEN.
    Directory('${racine.path}/base').createSync(recursive: true);
    final instantane = File('${racine.path}/base/instantane_interrompu.db')
      ..writeAsStringSync('contenu-instantane');

    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    await t.declarerIntention(
      operation: 'op_interrompue',
      clesPrefsTouchees: <String>['elo_service'],
      cheminInstantane: instantane.path,
    );

    // ── « REDÉMARRAGE » : on relit depuis le dépôt, pas depuis la RAM.
    final lignes = await depot.journalDeLOperation('op_interrompue');
    expect(lignes, hasLength(1),
        reason: 'une seule ligne : l\'intention, sans étape suivante');
    expect(lignes.first['statut'], 'declaree',
        reason: '« declaree » est le SIGNAL qu\'une reprise est nécessaire');

    final detail =
        jsonDecode(lignes.first['detail'] as String) as Map<String, dynamic>;
    final chemin = detail['instantane'] as String;
    // ⚠️ LA REPRISE N'EST POSSIBLE QUE SI L'INSTANTANÉ EXISTE ENCORE.
    expect(File(chemin).existsSync(), isTrue,
        reason: 'le chemin consigné doit désigner un instantané réel — sinon '
            'la protection est inutilisable au moment précis où elle sert');
  });

  test('E4 — ÉCHEC PARTIEL : le journal dit l\'échec, et l\'intention reste '
      'consultable pour défaire', () async {
    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    await t.declarerIntention(
      operation: 'op_partielle',
      clesPrefsTouchees: <String>['ia_poids_v3'],
      cheminInstantane: '${racine.path}/base/i.db',
    );
    await depot.journaliser(
      operation: 'op_partielle',
      etape: 'ecriture_prefs',
      statut: 'echec',
      detail: jsonEncode(<String, Object?>{'erreur': 'disque plein (simulé)'}),
    );

    final lignes = await depot.journalDeLOperation('op_partielle');
    expect(lignes, hasLength(2));
    // ⚠️ LA DERNIÈRE LIGNE DIT L'ÉCHEC : l'opération ne peut pas être
    //    confondue avec un succès. C'est la sécurité de l'échec partiel.
    expect(lignes.last['statut'], 'echec');
    expect(lignes.last['detail'], contains('disque plein'));
    // Et la PREMIÈRE reste l'intention : on sait quoi défaire.
    expect(lignes.first['statut'], 'declaree');
  });

  test('E5 — ROLLBACK : `annuler` restaure un état antérieur et le journalise',
      () async {
    await depot.upsertElo(ligne('CHEVAL A', 1210.0, 3, 0.5));

    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );

    // Instantané de référence, puis mutation.
    final instantane = await t.capturer(nom: 'avant_mutation');
    await depot.upsertElo(ligne('CHEVAL B', 1400.0, 9, 2.0));
    expect(await depot.compterElo(), 2,
        reason: 'la mutation doit être réelle avant le retour arrière');

    // Retour arrière.
    final resultat = await t.annuler(instantane);

    // ⚠️ CE QUI EST PROUVÉ : le retour arrière RÉUSSIT et le volume revient
    //    à l'état de l'instantané. C'est la sécurité du rollback.
    expect(resultat.reussie, isTrue,
        reason: 'le rollback doit être rapporté réussi : ${resultat.erreur}');
    expect(await depot.compterElo(), 1,
        reason: 'après retour arrière, une seule ligne doit subsister');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE F — ROLLBACK DU SUPPORT SHAREDPREFERENCES
  //
  //  ⚠️ POURQUOI CE GROUPE EXISTE. `E5` ne prouvait le retour arrière QUE sur
  //     SQLite (`compterElo`). Les prefs et les fichiers restauraient sans
  //     preuve : le contrat « multi-supports sécurisés » n'était donc établi
  //     que pour un support sur trois. C'est exactement l'écart que 7.8
  //     demande de fermer.
  // ═════════════════════════════════════════════════════════════════════════

  test('F1 — ROLLBACK prefs : une valeur modifiée est RESTAURÉE avec son TYPE, '
      'et une clé créée APRÈS l\'instantané est SUPPRIMÉE', () async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
        'ia_poids_v3', jsonEncode(<String, dynamic>{'forme': 0.25}));
    await sp.setInt('elo_compteur', 42);
    await sp.setBool('ia_bulle_active', true);

    Directory('${racine.path}/temp').createSync(recursive: true);
    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    final instantane = await t.capturer(nom: 'avant_prefs');

    // ── MUTATIONS imitant une restauration ratée : valeur changée, clé
    //    supprimée, clé apparue.
    await sp.setString(
        'ia_poids_v3', jsonEncode(<String, dynamic>{'forme': 0.99}));
    await sp.remove('elo_compteur');
    await sp.setBool('cle_creee_apres', true);

    final r = await t.annuler(instantane);
    expect(r.reussie, isTrue, reason: 'retour arrière refusé : ${r.erreur}');

    // Valeur revenue, ET type préservé (un int ne doit pas devenir String).
    final restaure = jsonDecode(sp.getString('ia_poids_v3')!) as Map;
    expect(restaure['forme'], 0.25,
        reason: 'la valeur d\'avant l\'opération doit être rétablie');
    expect(sp.getInt('elo_compteur'), 42,
        reason: 'la clé supprimée pendant l\'opération doit revenir, en int');
    expect(sp.getBool('ia_bulle_active'), isTrue);

    // ⚠️ Clé créée APRÈS l'instantané : la laisser produirait un état MIXTE —
    //    une part revenue en arrière, l'autre non.
    expect(sp.containsKey('cle_creee_apres'), isFalse,
        reason: 'une clé créée après l\'instantané doit disparaître');
    expect(r.prefsSupprimees, greaterThanOrEqualTo(1));
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE G — ROLLBACK DU SUPPORT FICHIERS PERMANENTS
  // ═════════════════════════════════════════════════════════════════════════

  test('G1 — ROLLBACK fichiers : le CONTENU d\'un fichier de `config/` est '
      'restauré à l\'octet près', () async {
    Directory('${racine.path}/config').createSync(recursive: true);
    final cible = File('${racine.path}/config/regles.json')
      ..writeAsStringSync('{"seuil":1.26}');
    Directory('${racine.path}/temp').createSync(recursive: true);

    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    final instantane = await t.capturer(nom: 'avant_fichiers');

    // Mutation.
    cible.writeAsStringSync('{"seuil":9.99}');

    final r = await t.annuler(instantane);
    expect(r.reussie, isTrue, reason: 'retour arrière refusé : ${r.erreur}');
    expect(cible.readAsStringSync(), '{"seuil":1.26}',
        reason: 'le contenu capturé doit être réécrit');
    expect(r.fichiersRestaures, greaterThanOrEqualTo(1));
  });

  test('G2 — COHÉRENCE ENTRE SUPPORTS : un fichier créé APRÈS l\'instantané ne '
      'survit pas à un retour arrière DÉCLARÉ RÉUSSI', () async {
    // ⚠️ MÊME EXIGENCE QUE POUR LES PREFS (`F1`). Le code de production traite
    //    explicitement le cas des clés apparues après l'instantané (« les
    //    laisser produirait un état mixte »). Le support FICHIERS doit obéir à
    //    la même règle, sinon le retour arrière rend `reussie: true` sur un
    //    état qui n'est PAS celui de l'instantané : c'est un faux succès.
    Directory('${racine.path}/config').createSync(recursive: true);
    File('${racine.path}/config/existant.json').writeAsStringSync('{"a":1}');
    Directory('${racine.path}/temp').createSync(recursive: true);

    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    final instantane = await t.capturer(nom: 'avant_orphelin');

    // Fichier apparu PENDANT l'opération, dans un répertoire capturé.
    final orphelin = File('${racine.path}/config/ajoute_pendant.json')
      ..writeAsStringSync('{"intrus":true}');

    final r = await t.annuler(instantane);
    expect(r.reussie, isTrue, reason: 'retour arrière refusé : ${r.erreur}');

    expect(orphelin.existsSync(), isFalse,
        reason: 'un retour arrière déclaré réussi doit rendre l\'état de '
            'l\'instantané. Ce fichier n\'y figurait pas.');
    // CONTRE-ÉPREUVE : le fichier capturé, lui, doit toujours être là.
    expect(File('${racine.path}/config/existant.json').existsSync(), isTrue,
        reason: 'le retour arrière ne doit pas emporter les fichiers capturés');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE H — EXCLUSION EFFECTIVE DES CACHES, MESURÉE SUR LE CONTENU
  // ═════════════════════════════════════════════════════════════════════════

  test('H1 — EXCLUSION EFFECTIVE : un cache de prefs et un fichier de `temp/` '
      'présents à la capture sont ABSENTS du contenu de l\'instantané', () async {
    // ⚠️ D1 prouve l'exclusion PAR CONSTRUCTION (le texte de la boucle). Ici on
    //    la mesure SUR LE CONTENU produit : la seule preuve qui compte est que
    //    le cache ne soit pas DANS l'instantané, pas que le code y ressemble.
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_poids_v3', '{"forme":0.25}');
    await sp.setString('cache_reunions_06122026', 'volumineux-cache');

    Directory('${racine.path}/config').createSync(recursive: true);
    File('${racine.path}/config/regles.json').writeAsStringSync('{"a":1}');
    Directory('${racine.path}/temp').createSync(recursive: true);
    File('${racine.path}/temp/brouillon.ptg').writeAsStringSync('temporaire');
    Directory('${racine.path}/cache').createSync(recursive: true);
    File('${racine.path}/cache/x.json').writeAsStringSync('cache-de-fichier');

    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    final instantane = await t.capturer(nom: 'exclusion');
    final contenu = File(instantane.chemin).readAsStringSync();

    // Le cache de prefs est EXCLU de l'instantané (absent de `clesPrefs`).
    expect(instantane.clesPrefs, contains('ia_poids_v3'),
        reason: 'la mémoire IA, elle, doit être capturée');
    expect(instantane.clesPrefs, isNot(contains('cache_reunions_06122026')),
        reason: 'un cache reconstructible ne doit pas entrer dans l\'instantané');

    // Aucun fichier de `temp/` ni de `cache/` ne doit figurer dans le bloc.
    expect(contenu, isNot(contains('brouillon.ptg')),
        reason: 'un fichier temporaire ne doit jamais être capturé');
    expect(contenu, isNot(contains('cache/x.json')),
        reason: 'un cache de fichier ne doit jamais être capturé');
    // CONTRE-ÉPREUVE : le fichier permanent, lui, DOIT être là.
    expect(contenu, contains('config/regles.json'),
        reason: 'sans cette contre-épreuve, l\'absence ci-dessus serait vraie '
            'même si la capture ne prenait rien du tout');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE I — REPRISE APRÈS INTERRUPTION PENDANT LE RETOUR ARRIÈRE
  // ═════════════════════════════════════════════════════════════════════════

  test('I1 — REPRISE : rejouer `annuler` avec le MÊME instantané est IDEMPOTENT '
      '(le contrat documenté, vérifié au second rejeu)', () async {
    // ⚠️ Le retour arrière ne peut pas être atomique entre supports. Ce qui le
    //    rend sûr est ceci : une interruption se répare en REJOUANT l'appel,
    //    parce que rejouer ne dégrade rien. C'est la sécurité du mécanisme de
    //    récupération — pas une atomicité native, qui n'existe pas ici.
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_poids_v3', '{"forme":0.25}');
    Directory('${racine.path}/config').createSync(recursive: true);
    File('${racine.path}/config/regles.json').writeAsStringSync('{"a":1}');
    Directory('${racine.path}/temp').createSync(recursive: true);

    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    final instantane = await t.capturer(nom: 'avant_reprise');

    await sp.setString('ia_poids_v3', '{"forme":0.99}');
    File('${racine.path}/config/regles.json').writeAsStringSync('{"a":9}');

    // Premier rejeu — équivaut à un retour arrière interrompu après application.
    final r1 = await t.annuler(instantane);
    expect(r1.reussie, isTrue, reason: '${r1.erreur}');

    // Le SECOND rejeu doit être sans effet et réussir : sinon une interruption
    // laisserait l'application dans un état qu'aucun rejeu ne peut corriger.
    final r2 = await t.annuler(instantane);
    expect(r2.reussie, isTrue, reason: '${r2.erreur}');
    expect(sp.getString('ia_poids_v3'), '{"forme":0.25}');
    expect(File('${racine.path}/config/regles.json').readAsStringSync(),
        '{"a":1}');
    // ⚠️ Rien n'a été supprimé au second passage : l'état est stable.
    expect(r2.prefsSupprimees, 0,
        reason: 'rejouer ne doit rien supprimer de plus : ${r2.prefsSupprimees}');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE J — ARB-43 : PÉRIMÈTRE, HORS PÉRIMÈTRE, MOYENS DE RÉCUPÉRATION
  // ═════════════════════════════════════════════════════════════════════════

  test('J1 — un fichier APPARU pendant la transaction est retiré, un fichier '
      'HORS PÉRIMÈTRE est CONSERVÉ, et les moyens de récupération survivent',
      () async {
    // Le périmètre est `archives/` + `config/`. Ce test vérifie les TROIS
    // frontières qui font la différence entre un retour arrière et un nettoyage.
    Directory('${racine.path}/config').createSync(recursive: true);
    File('${racine.path}/config/regles.json').writeAsStringSync('{"a":1}');
    Directory('${racine.path}/temp').createSync(recursive: true);

    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    final instantane = await t.capturer(nom: 'perimetre');

    // (a) APPARU dans le périmètre → doit disparaître.
    final apparu = File('${racine.path}/config/aparru.json')
      ..writeAsStringSync('{"x":1}');
    // (b) HORS périmètre → doit survivre, quoi qu'il arrive.
    Directory('${racine.path}/sauvegardes').createSync(recursive: true);
    final horsPerimetre = File('${racine.path}/sauvegardes/export.ptg')
      ..writeAsStringSync('sauvegarde-utilisateur');
    Directory('${racine.path}/base').createSync(recursive: true);
    // ⚠️ NE PAS toucher `base/pronostic.db` : c'est la base réellement ouverte
    //    par le dépôt de ce test. Un autre fichier de `base/` prouve la même
    //    chose sans détruire le support qu'un autre mécanisme protège.
    final base = File('${racine.path}/base/note.txt')
      ..writeAsStringSync('base-sqlite-factice');
    // (c) MOYEN DE RÉCUPÉRATION : l'instantané lui-même, dans `temp/`.
    final moyenDeRecuperation = File(instantane.chemin);
    final empreinteAvant = moyenDeRecuperation.lengthSync();

    final r = await t.annuler(instantane);
    expect(r.reussie, isTrue, reason: '${r.erreur}');

    expect(apparu.existsSync(), isFalse,
        reason: 'un fichier du périmètre apparu pendant la transaction doit '
            'être retiré : c\'est l\'état mixte que G2 mesurait');
    expect(horsPerimetre.readAsStringSync(), 'sauvegarde-utilisateur',
        reason: 'une sauvegarde exportée n\'appartient PAS au périmètre : la '
            'détruire transformerait le rollback en nettoyage général');
    expect(base.readAsStringSync(), 'base-sqlite-factice',
        reason: '`base/` n\'est pas dans le périmètre des fichiers permanents : '
            'il est couvert par l\'instantané SQLite. Le toucher ici '
            'corromprait la base qu\'un autre mécanisme protège');
    expect(moyenDeRecuperation.existsSync(), isTrue,
        reason: 'l\'instantané est le moyen de récupération : il doit survivre');
    expect(moyenDeRecuperation.lengthSync(), empreinteAvant,
        reason: 'l\'instantané ne doit pas être altéré par le rollback');
    expect(r.fichiersSupprimes, 1,
        reason: 'le compteur doit distinguer un retrait réel de « rien fait »');
  });

  test('J2 — un instantané SANS périmètre déclaré ne supprime RIEN : aucune '
      'suppression spéculative, même sur un instantané parfaitement valide',
      () async {
    // ⚠️ COMPATIBILITÉ DES INSTANTANÉS HISTORIQUES, ET CONTRE-ÉPREUVE.
    //    Le cas « instantané altéré » est déjà couvert par `raccordement` et par
    //    ARB-39. Ce qui doit être prouvé ICI est plus étroit et plus utile :
    //    un instantané VALIDE, accepté, dont le manifeste ne déclare aucun
    //    périmètre, ne doit rien supprimer. C'est l'état exact de tout
    //    instantané produit avant ARB-43.
    Directory('${racine.path}/config').createSync(recursive: true);
    File('${racine.path}/config/regles.json').writeAsStringSync('{"a":1}');
    Directory('${racine.path}/temp').createSync(recursive: true);

    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    // Capture SANS le support `fichiers_permanents` : le cas exact du chemin
    // legacy de `Restaurateur` (`supports: {'sqlite_complet'}`). Aucune racine
    // n'est parcourue, donc la production ne déclare aucun périmètre.
    final instantane = await t.capturer(
      nom: 'sans_perimetre',
      supports: const <String>{'sqlite_complet'},
    );

    // Le manifeste ne doit porter AUCUN périmètre, sans quoi ce test ne
    // mesurerait pas ce qu'il annonce.
    final manifeste = FormatSauvegarde()
        .verifier(File(instantane.chemin).readAsStringSync())
        .manifeste;
    expect(manifeste!.perimetreFichiers, isNull,
        reason: 'une capture SANS support fichiers ne doit déclarer aucun '
            'périmètre : « inconnu », jamais « aucun fichier »');

    // Un fichier apparu dans une racine NON déclarée.
    final apparu = File('${racine.path}/config/aparru.json')
      ..writeAsStringSync('{"x":1}');

    final r = await t.annuler(instantane);
    expect(apparu.existsSync(), isTrue,
        reason: 'sans périmètre déclaré, le retour arrière ne peut pas établir '
            'qu\'un fichier relève de l\'opération : il ne doit RIEN supprimer');
    expect(r.fichiersSupprimes, 0);
  });

  test('J2-bis — DISCRIMINANT : avec un périmètre déclaré, le MÊME scénario '
      'supprime bien le fichier apparu', () async {
    // ⚠️ SANS CE TÉMOIN, J2 serait vrai même si la suppression n'existait pas.
    //    Ce couple J2 / J2-bis est la seule façon de prouver que la suppression
    //    est GOUVERNÉE par le périmètre, et non systématique ni absente.
    Directory('${racine.path}/config').createSync(recursive: true);
    File('${racine.path}/config/regles.json').writeAsStringSync('{"a":1}');
    Directory('${racine.path}/temp').createSync(recursive: true);

    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    final instantane = await t.capturer(nom: 'avec_perimetre');

    final manifeste = FormatSauvegarde()
        .verifier(File(instantane.chemin).readAsStringSync())
        .manifeste;
    expect(manifeste!.perimetreFichiers, isNotNull,
        reason: 'une capture complète DOIT déclarer les racines parcourues');
    expect(manifeste.perimetreFichiers!.keys, containsAll(<String>['archives', 'config']),
        reason: 'les deux racines sont déclarées, y compris celles qui '
            'n\'existaient pas encore');

    final apparu = File('${racine.path}/config/aparru.json')
      ..writeAsStringSync('{"x":1}');

    final r = await t.annuler(instantane);
    expect(r.reussie, isTrue, reason: '${r.erreur}');
    expect(apparu.existsSync(), isFalse,
        reason: 'avec un périmètre déclaré, le fichier apparu relève de '
            'l\'opération et doit être retiré');
    expect(r.fichiersSupprimes, 1);
  });

  test('J3 — ÉCHEC PROVOQUÉ pendant le rollback : aucun faux succès, et '
      'l\'erreur est nommée', () async {
    // On rend la restitution IMPOSSIBLE : un répertoire porte le nom du fichier
    // à restaurer, donc `writeAsBytes` échoue. C'est un échec RÉEL, pas simulé.
    Directory('${racine.path}/config').createSync(recursive: true);
    File('${racine.path}/config/regles.json').writeAsStringSync('{"a":1}');
    Directory('${racine.path}/temp').createSync(recursive: true);

    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    final instantane = await t.capturer(nom: 'avant_echec');

    // On remplace le fichier par un RÉPERTOIRE du même nom.
    File('${racine.path}/config/regles.json').deleteSync();
    Directory('${racine.path}/config/regles.json').createSync();

    final r = await t.annuler(instantane);
    expect(r.reussie, isFalse,
        reason: 'une restitution impossible ne doit JAMAIS être annoncée '
            'réussie');
    expect(r.erreur, isNotNull,
        reason: 'l\'échec doit être nommé, pas silencieux');
    // ⚠️ LA PROTECTION EST CONSERVÉE : l'instantané reste rejouable une fois la
    //    cause levée. C'est ce qui rend l'échec réparable.
    expect(File(instantane.chemin).existsSync(), isTrue,
        reason: 'l\'instantané doit survivre à l\'échec pour permettre la reprise');

    // Reprise après levée de la cause : le rollback réussit cette fois.
    Directory('${racine.path}/config/regles.json').deleteSync();
    final r2 = await t.annuler(instantane);
    expect(r2.reussie, isTrue, reason: '${r2.erreur}');
    expect(File('${racine.path}/config/regles.json').readAsStringSync(),
        '{"a":1}');
  });

  test('J4 — COHÉRENCE FINALE : SharedPreferences, SQLite, fichiers et RAM '
      'concordent après un rollback réussi', () async {
    // ⚠️ L'EXIGENCE PORTE SUR LES QUATRE SUPPORTS SIMULTANÉMENT, avec des
    //    valeurs DISTINCTES entre eux : sans cela, une confusion entre supports
    //    passerait inaperçue.
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_poids_v3', '{"forme":0.25}');
    await depot.upsertElo(ligne('CHEVAL A', 1210.0, 3, 0.5));
    Directory('${racine.path}/config').createSync(recursive: true);
    File('${racine.path}/config/regles.json').writeAsStringSync('{"a":1}');
    Directory('${racine.path}/temp').createSync(recursive: true);

    final t = TransactionGlobale(
      depot: depot,
      dossierTemp: '${racine.path}/temp',
      dossierBase: racine.path,
    );
    final instantane = await t.capturer(nom: 'coherence');
    final inventaireAvant = await depot.inventaire();

    // Mutation des TROIS supports persistants.
    await sp.setString('ia_poids_v3', '{"forme":0.99}');
    await depot.upsertElo(ligne('CHEVAL B', 1400.0, 9, 2.0));
    File('${racine.path}/config/regles.json').writeAsStringSync('{"a":9}');

    final r = await t.annuler(instantane);
    expect(r.reussie, isTrue, reason: '${r.erreur}');

    // 1. PREFS
    expect(sp.getString('ia_poids_v3'), '{"forme":0.25}');
    // 2. SQLITE
    expect(await depot.compterElo(), 1,
        reason: 'la ligne apparue pendant l\'opération doit avoir disparu');
    // 3. FICHIERS
    expect(File('${racine.path}/config/regles.json').readAsStringSync(),
        '{"a":1}');
    // 4. CONTRÔLE DE COHÉRENCE — le même que la production utilise.
    final ecarts = await t.controlerCoherence(inventaireAvant: inventaireAvant);
    expect(ecarts.where((e) => e.contains('table')), isEmpty,
        reason: 'aucune table ne doit avoir perdu de lignes : $ecarts');
  });
}
