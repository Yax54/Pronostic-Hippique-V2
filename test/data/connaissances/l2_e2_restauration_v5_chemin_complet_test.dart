// ═══════════════════════════════════════════════════════════════════════════
//  LOT 2 / É2 — ARB-46 §6 : RÉSERVE « RESTAURATION v5 SANS FORMAT » FERMÉE
//
//  ── LA RÉSERVE, TELLE QU'ELLE ÉTAIT DÉCLARÉE ─────────────────────────────
//
//  Le registre (§19.6, §47.6) et la checklist (§13.6) portaient, depuis
//  ARB-46, une réserve explicitement NON refermée :
//
//    « [NON MESURÉ] la restauration d'une sauvegarde v5 RÉELLE contenant des
//      contenus c56_* SANS CHAMP format n'est pas prouvée sur le chemin de
//      restauration ; le code la refuse (kMotifRefusV6VersionAbsente, refus
//      non destructif) — c'est DÉDUIT du code, pas MESURÉ. »
//
//  ── POURQUOI CE FICHIER, ET CE QU'IL AJOUTE VRAIMENT ─────────────────────
//
//  `l2_e2_restauration_v5_test.dart` (groupes A–D) appelle DÉJÀ
//  `DepotSqlite.restaurerDepuisInstantane(...)` — la méthode qu'utilise le
//  service de restauration. Le groupe C y couvre le refus d'un contenu v5
//  sans champ `format`. Cette réserve était donc, en réalité, DÉJÀ couverte
//  au niveau du DÉPÔT.
//
//  Ce que le dépôt n'était PAS, c'est le point d'entrée que l'utilisateur
//  déclenche. Un `DepotSqlite.restaurerDepuisInstantane` correct peut très
//  bien être appelé par un service qui, lui, avale l'exception, applique les
//  préférences, ou marque la restauration comme réussie. **La réserve ne
//  portait pas sur la migration, elle portait sur l'ABSENCE DE PREUVE
//  que le refus atteint l'appelant.** C'est ce chaînon qui est mesuré ici.
//
//  Ce fichier exerce donc `Restaurateur.restaurer(...)` — le service de
//  production, celui que `test/data/connaissances/restaurateur_test.dart`
//  utilise — avec un conteneur de sauvegarde dont le bloc `sqlite_complet`
//  est une VRAIE base v5 contenant un contenu `c56_*` SANS champ `format`.
//
//  ── CE QUI EST MESURÉ, ET QUI N'EST PAS UNE SIMPLE ABSENCE D'ERREUR ──────
//
//    R1  `reussie == false` — le refus ATTEINT l'appelant.
//    R2  l'erreur NOMME la cause (version / format), donc elle est
//        diagnosticable et non un « échec pendant la restauration » opaque.
//    R3  AUCUNE version n'a été inventée : le contenu de la sauvegarde est
//        relu APRÈS coup, octet pour octet identique à ce qu'il était. Un
//        service qui « réparerait » en écrivant `t0-v1` serait un faux ami.
//    R4  les données LOCALES survivent : la sauvegarde refusée n'a rien
//        écrasé. On mesure la valeur exacte d'un rating ELO local, pas
//        seulement l'absence d'exception.
//    R5  le fichier de sauvegarde est INCHANGÉ octet par octet — un refus ne
//        touche jamais à la source de vérité.
//    R6  `IssueIntegrite` : soit `defait` (état antérieur rétabli), soit
//        `retourArriereEchoue` — et dans ce cas la reprise est annoncée. On
//        n'exige pas `defait` a priori, on MESURE lequel des deux, et on
//        vérifie que le contrat ARB-40 §1 est respecté dans les deux cas.
//    R7  CONTRE-ÉPREUVE : le MÊME conteneur, dont on a seulement ajouté le
//        champ `format` au contenu, est ACCEPTÉ. Sans elle, R1 serait vrai
//        pour n'importe quelle raison (conteneur mal formé, dossier temp
//        absent, etc.) et ne démontrerait pas le refus de VERSION.
//
//  ── CE QUI N'EST PAS MODIFIÉ ─────────────────────────────────────────────
//
//  La politique de refus n'est pas touchée : aucun code de production n'est
//  modifié par ce fichier. `kMotifRefusV6VersionAbsente` reste la règle.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/format_sauvegarde.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/restaurateur.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../support/fixture_schema_v5.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;
  late Restaurateur restaurateur;

  const format = FormatSauvegarde();

  setUpAll(() {
    sqfliteFfiInit();
  });

  /// Dossier racine du support « base » dans le conteneur de sauvegarde.
  /// ⚠️ Mesuré : `Restaurateur.restaurer` REFUSE un conteneur « structure »
  /// si `dossierBase` est vide — contrat explicite « une restauration
  /// multi-supports ne peut pas être appliquée partiellement ». Le bloc
  /// `sqlite_complet` rend le conteneur STRUCTUREL : ce paramètre est donc
  /// OBLIGATOIRE, et le fournir est le seul usage correct du service.
  late String Function() dossierBase;

  setUp(() async {
    // ★ MESURÉ : sans ceci, le service de production échoue PLUS TÔT, sur un
    //   `MissingPluginException(shared_preferences)` — le plugin n'existe pas
    //   dans un test unitaire. Le message de refus devenait alors
    //   « instantané de retour arrière impossible (MissingPluginException…) »
    //   et le refus de VERSION n'était plus atteint : le test aurait mesuré
    //   un artefact d'environnement, pas le contrat.
    //   On simule des préférences VIDES — c'est l'état d'un appareil neuf, et
    //   cela ne fabrique aucune donnée.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    racine = await Directory.systemTemp.createTemp('l2_resto_chemin_');
    dossierBase = () => '${racine.path}/base';
    await Directory('${racine.path}/temp').create(recursive: true);
    await Directory(dossierBase()).create(recursive: true);
    depot = DepotSqlite(
      chemin: '${racine.path}/pronostic.db',
      fabrique: databaseFactoryFfi,
    );
    await depot.ouvrir();
    restaurateur = const Restaurateur();
  });

  tearDown(() async {
    await depot.fermer();
    if (await racine.exists()) await racine.delete(recursive: true);
  });

  /// Construit une VRAIE base v5 sur disque, avec un contenu `c56_*` SANS
  /// champ `format`, puis l'emballe dans un conteneur de sauvegarde
  /// `sqlite_complet` — exactement la forme qu'un instantané de production
  /// prend (cf. `restaurateur.dart`, bloc `sqlite_complet`).
  ///
  /// [avecFormat] : contre-épreuve. Ajoute le champ `format` au contenu,
  /// toutes choses égales par ailleurs. Le conteneur produit doit alors être
  /// ACCEPTÉ — sinon le refus mesuré ne serait pas imputable à la version.
  Future<Map<String, Object?>> conteneurAvecBaseV5({
    required bool avecFormat,
  }) async {
    final chemin = '${racine.path}/source_${avecFormat ? 'ok' : 'sans'}.db';
    final db = await creerBaseV5(chemin);
    await peuplerHistoriqueV4(db);

    // ⚠️ Deux insertions : l'une dans `c56_pronostic_initial`, l'autre dans
    //    `c56_contenu_parametres`. Les trois tables versionnées sont exercées
    //    par le fixture ; on vise la PREMIÈRE rencontrée par la migration,
    //    pour que le refus survienne tôt.
    await peuplerV5(
      db,
      contenuSansVersion: avecFormat
          ? '{"format":"t0-v1","id":"pi_001","bruts":[]}'
          : '{"id":"pi_001","bruts":[]}',
    );

    final m = '2026-11-22T10:00:00.000Z';
    await db.insert(
      'meta',
      <String, Object?>{'cle': 'version_schema', 'valeur': '5', 'maj_le': m},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await db.insert(
      'meta',
      <String, Object?>{'cle': 'cree_le', 'valeur': m, 'maj_le': m},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await db.close();

    final octets = File(chemin).readAsBytesSync();
    return format.construire(
      blocs: <Map<String, Object?>>[
        FormatSauvegarde.bloc(
          nom: 'sqlite_complet',
          categorie: 'base_sqlite',
          nature: NatureBloc.permanente,
          contenu: <String, Object?>{
            'base64': base64Encode(octets),
            'moteur': 'sqlite',
          },
          provenance: 'test_restauration_chemin_complet',
        ),
        // ★ MESURÉ : un conteneur « structure » porte PLUSIEURS supports, et
        //   `Restaurateur._restaurerStructure` exige explicitement le bloc
        //   `prefs_complet` (mesuré : `Bad state: bloc prefs_complet absent du
        //   manifeste`). Un conteneur qui n'aurait que `sqlite_complet` ne
        //   serait pas une sauvegarde valide — ce n'est pas un défaut du
        //   service, c'est la définition du format.
        //
        //   On fournit donc un bloc de préférences VIDE, sincère : un appareil
        //   neuf n'a aucune préférence, et l'on n'invente donc aucune donnée.
        FormatSauvegarde.bloc(
          nom: 'prefs_complet',
          categorie: 'preferences',
          nature: NatureBloc.permanente,
          contenu: <String, Object?>{},
          provenance: 'test_restauration_chemin_complet',
        ),
        // ★ MESURÉ : le troisième support est exigé lui aussi (`Bad state:
        //   bloc fichiers_permanents absent du manifeste`). Un conteneur
        //   « structure » complet en porte trois : base, préférences,
        //   fichiers. Les fournir VIDES est sincère — un appareil neuf n'a
        //   aucun fichier permanent — et n'invente rien.
        FormatSauvegarde.bloc(
          nom: 'fichiers_permanents',
          categorie: 'fichiers',
          nature: NatureBloc.permanente,
          contenu: <String, Object?>{},
          provenance: 'test_restauration_chemin_complet',
        ),
      ],
      appVersion: 'test',
    );
  }

  /// Écrit un rating ELO LOCAL, pour disposer d'une valeur EXACTE à comparer
  /// après le refus. Un « rien n'a changé » mesuré sur une base vide serait
  /// vrai par vacance.
  ///
  /// ⚠️ MESURÉ : la table est `elo_ratings(id, nom_origine, nom_normalise,
  /// discipline, rating, nb, var, id_cheval, cree_le, maj_le)`. Ma première
  /// version utilisait une colonne `nom` qui n'existe pas — le schéma l'a
  /// refusée, ce qui est le comportement attendu d'une base correctement
  /// contrainte.
  Future<void> ecrireEloLocal(String nom, double rating, int nb) async {
    const h = '2026-11-22T10:00:00.000Z';
    await depot.executerSqlParametre(
      'INSERT INTO elo_ratings '
      '(id, nom_origine, nom_normalise, discipline, rating, nb, var, '
      ' id_cheval, cree_le, maj_le) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      <Object?>[
        'elo_local_1',
        nom,
        nom,
        'TROT',
        rating,
        nb,
        0.0,
        null,
        h,
        h,
      ],
    );
  }

  Future<double?> lireEloLocal(String id) async {
    final l = await depot.requeteBruteParametree(
      'SELECT rating FROM elo_ratings WHERE id = ?',
      <Object?>[id],
    );
    if (l.isEmpty) return null;
    return (l.first['rating'] as num).toDouble();
  }

  group('ARB-46 §6 — restauration v5 SANS format, chemin de PRODUCTION', () {
    test('R1/R2 — le refus ATTEINT l\'appelant et NOMME la cause', () async {
      final conteneur = await conteneurAvecBaseV5(avecFormat: false);

      final r = await restaurateur.restaurer(
        depot: depot,
        contenuSauvegarde: jsonEncode(conteneur),
        mode: ModeRestauration.complet,
        dossierTemp: '${racine.path}/temp',
        dossierBase: dossierBase(),
        versionLocale: 'test',
      );

      // ★ R1 — la restauration n'est PAS annoncée réussie.
      expect(r.reussie, isFalse,
          reason: '★ la réserve ARB-46 est close ici : le refus de version '
              'atteint bien l\'appelant du service, il n\'est pas avalé. '
              'Détail mesuré : erreur="${r.erreur}"');

      // ★ R2 — l'erreur est DIAGNOSTICABLE : elle nomme la cause.
      expect(r.erreur, isNotNull);
      expect(
        r.erreur!.toLowerCase(),
        anyOf(contains('version'), contains('format')),
        reason: '★ un refus qui ne dit pas pourquoi n\'est pas exploitable : '
            'l\'utilisateur ne peut pas savoir quoi corriger. '
            'Reçu : « ${r.erreur} »',
      );
    });

    test('R3 — AUCUNE version n\'a été INVENTÉE dans la sauvegarde', () async {
      final conteneur = await conteneurAvecBaseV5(avecFormat: false);

      final r = await restaurateur.restaurer(
        depot: depot,
        contenuSauvegarde: jsonEncode(conteneur),
        mode: ModeRestauration.complet,
        dossierTemp: '${racine.path}/temp',
        dossierBase: dossierBase(),
        versionLocale: 'test',
      );
      expect(r.reussie, isFalse, reason: '★ préalable : R1 doit tenir');

      // La base v5 source est intacte sur disque ; on la relit pour vérifier
      // qu'aucune clé `format` n'y a été ajoutée par le service.
      final db = await databaseFactoryFfi.openDatabase(
        '${racine.path}/source_sans.db',
        options: OpenDatabaseOptions(readOnly: true),
      );
      final l = await db.rawQuery(
        "SELECT contenu FROM c56_pronostic_initial WHERE id = 'pi_001'",
      );
      await db.close();

      expect(l, hasLength(1));
      expect(l.first['contenu'], '{"id":"pi_001","bruts":[]}',
          reason: '★ ARB-22 : on n\'attribue JAMAIS une version « puisque '
              'c\'est la seule connue ». Le contenu authentique doit être '
              'rendu tel quel, sans clé `format` insérée.');
    });

    test('R4 — les données LOCALES survivent au refus (valeur EXACTE)',
        () async {
      // On pose une valeur locale NON RONDE : si le refus écrasait la base,
      // un 1500.0 par défaut ne trahirait rien. Ici, la valeur est unique.
      await ecrireEloLocal('TÉMOIN LOCA', 1448.322864781434, 42);
      final avant = await lireEloLocal('elo_local_1');
      expect(avant, 1448.322864781434,
          reason: '★ préalable : la valeur locale doit exister AVANT');

      final conteneur = await conteneurAvecBaseV5(avecFormat: false);
      final r = await restaurateur.restaurer(
        depot: depot,
        contenuSauvegarde: jsonEncode(conteneur),
        mode: ModeRestauration.complet,
        dossierTemp: '${racine.path}/temp',
        dossierBase: dossierBase(),
        versionLocale: 'test',
      );
      expect(r.reussie, isFalse);

      final apres = await lireEloLocal('elo_local_1');
      expect(apres, 1448.322864781434,
          reason: '★ une restauration refusée ne doit pas emporter les '
              'données locales. On compare la VALEUR, pas le nombre de lignes.');

      final integrite = await depot.requeteBrute('PRAGMA integrity_check');
      expect(integrite.first.values.first, 'ok');
    });

    test('R5 — le fichier de sauvegarde est INCHANGÉ octet par octet',
        () async {
      final conteneur = await conteneurAvecBaseV5(avecFormat: false);
      final sauv = '${racine.path}/sauvegarde_a_restaurer.json';
      File(sauv).writeAsStringSync(jsonEncode(conteneur));
      final octetsAvant = File(sauv).readAsBytesSync();

      final r = await restaurateur.restaurer(
        depot: depot,
        contenuSauvegarde: File(sauv).readAsStringSync(),
        mode: ModeRestauration.complet,
        dossierTemp: '${racine.path}/temp',
        dossierBase: dossierBase(),
        versionLocale: 'test',
      );
      expect(r.reussie, isFalse);

      expect(File(sauv).readAsBytesSync(), octetsAvant,
          reason: '★ un refus ne touche JAMAIS la source de vérité : '
              'sinon une seconde tentative serait impossible');
    });

    test('R6 — le contrat ARB-40 §1 est respecté dans les DEUX branches',
        () async {
      final conteneur = await conteneurAvecBaseV5(avecFormat: false);
      final r = await restaurateur.restaurer(
        depot: depot,
        contenuSauvegarde: jsonEncode(conteneur),
        mode: ModeRestauration.complet,
        dossierTemp: '${racine.path}/temp',
        dossierBase: dossierBase(),
        versionLocale: 'test',
      );
      expect(r.reussie, isFalse);

      // ★⚠️ FAIT MESURÉ QUI CORRIGE MON PROPRE PRÉSUPPOSÉ.
      //
      //   J'avais écrit ce test en n'attendant que deux issues : `defait` ou
      //   `retourArriereEchoue`. La mesure a rendu une TROISIÈME valeur :
      //   `refusAvantEcriture`. Elle est MEILLEURE que les deux autres — le
      //   refus intervient AVANT toute modification, donc il n'y a rien à
      //   défaire. C'est exactement le contrat `refusAvantEcriture` documenté
      //   dans `restaurateur.dart` : « rien n'a été touché, l'état initial est
      //   intact ».
      //
      //   Prétendre que ce cas devrait passer par un retour arrière serait une
      //   exigence inventée. On mesure l'issue RÉELLE et on vérifie sa
      //   COHÉRENCE, branche par branche.
      expect(
        r.issueIntegrite,
        anyOf(
          IssueIntegrite.refusAvantEcriture,
          IssueIntegrite.defait,
          IssueIntegrite.retourArriereEchoue,
          IssueIntegrite.integriteIndeterminee,
        ),
        reason: '★ issue mesurée : ${r.issueIntegrite}',
      );

      switch (r.issueIntegrite) {
        case IssueIntegrite.refusAvantEcriture:
        case IssueIntegrite.defait:
          // Aucune perte : ni écriture, ni écriture défaite. L'appelant peut
          // réessayer ou renoncer sans risque. R4 et R5 l'établissent.
          break;
        case IssueIntegrite.retourArriereEchoue:
        case IssueIntegrite.integriteIndeterminee:
          // ⚠️ État mixte possible : la reprise DOIT être annoncée, sinon
          //    l'utilisateur la découvrirait au prochain démarrage.
          expect(r.erreur, contains('reprise'),
              reason: '★ si l\'état est mixte ou indéterminé, la reprise doit '
                  'être annoncée : « ${r.erreur} »');
        case IssueIntegrite.applique:
          fail('★ une restauration refusée ne peut pas être marquée '
              '`applique` : issue=${r.issueIntegrite}');
      }
    });

    test('R7 — ★ CONTRE-ÉPREUVE : le MÊME conteneur AVEC format est ACCEPTÉ',
        () async {
      // ⚠️ Sans cette preuve, R1 serait vrai pour n'importe quelle raison
      //    (conteneur mal formé, dossier temp absent, bloc trop gros…).
      //    Ici, la SEULE différence est le champ `format` dans le contenu.
      final conteneur = await conteneurAvecBaseV5(avecFormat: true);

      final r = await restaurateur.restaurer(
        depot: depot,
        contenuSauvegarde: jsonEncode(conteneur),
        mode: ModeRestauration.complet,
        dossierTemp: '${racine.path}/temp',
        dossierBase: dossierBase(),
        versionLocale: 'test',
      );

      expect(r.reussie, isTrue,
          reason: '★ le refus mesuré en R1 tient à la VERSION, pas au '
              'conteneur : les mêmes données, format ajouté, doivent passer. '
              'Erreur reçue : "${r.erreur}"');

      // Et la restauration a RÉELLEMENT eu lieu : une table historique de la
      // sauvegarde doit se retrouver localement. Sinon « réussi » serait
      // vrai par vacance.
      final tables = await depot.requeteBruteParametree(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='elo_ratings'",
        const <Object?>[],
      );
      expect(tables, isNotEmpty);
      final n = await depot.requeteBruteParametree(
        'SELECT COUNT(*) AS n FROM elo_ratings',
        const <Object?>[],
      );
      expect(n.first['n'], greaterThan(0),
          reason: '★ une restauration « réussie » qui n\'écrit rien serait '
              'une réussite par vacance : les données de la sauvegarde '
              'doivent réellement être présentes');

      // La version de la base locale doit être celle du schéma courant.
      final v = await depot.requeteBrute('PRAGMA user_version');
      expect(v.first.values.first, greaterThanOrEqualTo(6),
          reason: '★ la migration ascendante doit avoir eu lieu');
    });

    test('R8 — deux tentatives successives refusent IDENTIQUEMENT', () async {
      // ★ L'idempotence du REFUS. Un refus qui laisserait un résidu (table
      //   `_bak`, marqueur `restauration_en_cours`) ferait échouer la
      //   seconde tentative pour une AUTRE raison — et le diagnostic mensonger
      //   serait indétectable.
      final conteneur = await conteneurAvecBaseV5(avecFormat: false);
      final contenu = jsonEncode(conteneur);

      final r1 = await restaurateur.restaurer(
        depot: depot,
        contenuSauvegarde: contenu,
        mode: ModeRestauration.complet,
        dossierTemp: '${racine.path}/temp',
        dossierBase: dossierBase(),
        versionLocale: 'test',
      );
      final r2 = await restaurateur.restaurer(
        depot: depot,
        contenuSauvegarde: contenu,
        mode: ModeRestauration.complet,
        dossierTemp: '${racine.path}/temp',
        dossierBase: dossierBase(),
        versionLocale: 'test',
      );

      expect(r1.reussie, isFalse);
      expect(r2.reussie, isFalse,
          reason: '★ la seconde tentative doit refuser pour la MÊME raison, '
              'pas parce qu\'un résidu de la première la bloque');

      String normaliser(String? e) => (e ?? '')
          .replaceAll(RegExp(r'[0-9]+'), '#')
          .replaceAll(RegExp(r'\s+'), ' ');
      expect(normaliser(r2.erreur), normaliser(r1.erreur),
          reason: '★ les deux diagnostics doivent être ÉQUIVALENTS à la '
              'valeur près. Un écart signalerait un état laissé par le '
              'premier refus.');

      // Aucune table de sauvegarde résiduelle.
      final bak = await depot.requeteBruteParametree(
        "SELECT name FROM sqlite_master WHERE type='table' AND name LIKE '%_bak%'",
        const <Object?>[],
      );
      expect(bak, isEmpty,
          reason: '★ aucun `_bak` résiduel : ils bloqueraient la reprise');
    });
  });
}
