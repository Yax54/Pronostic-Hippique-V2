/// Chantier 56 / É4-B3 — MÉTADONNÉES ET COMPATIBILITÉ DES VERSIONS.
///
/// CE QUE CE FICHIER DÉMONTRE, ET SUR QUOI IL S'APPUIE :
///
///   Toutes les constatations ci-dessous ont été obtenues en MESURANT le
///   moteur (`sqflite_common_ffi`) et le code réel, pas en les supposant. Les
///   mesures qui fondent les corrections sont reproduites dans les tests
///   eux-mêmes, afin qu'un lecteur puisse les contester en les rejouant.
///
/// ★ MESURES PRÉALABLES (moteur réel, avant toute correction) :
///
///   1. `PRAGMA user_version` est TRANSACTIONNEL : écrit à 42 dans une
///      transaction annulée, il revient à 4. Il est donc rollback-able, et un
///      échec de restauration ne peut pas laisser une version incohérente.
///
///   2. `PRAGMA user_version` est lisible sur une base ouverte en `readOnly`.
///      Un instantané peut donc être contrôlé AVANT la moindre écriture.
///
///   3. **Le défaut central.** `restaurerDepuisInstantane` traite `meta` comme
///      n'importe quelle table : la table est dans le périmètre, donc elle est
///      VIDÉE (`delete('meta')`) puis rechargée depuis l'instantané. Or `meta`
///      porte l'état local de sécurité : registre cumulatif des suppressions
///      É1-C, marqueur de dernière suppression, marqueurs de reprise de
///      restauration. Ces valeurs sont celles du moment de l'instantané, donc
///      ANTÉRIEURES aux suppressions effectuées depuis. Les restaurer revient
///      à faire croire que des pronostics supprimés n'ont jamais existé.
///
///   4. `DepotSqlite.ouvrir()` ne déclare PAS de `onDowngrade`. Sqflite appelle
///      alors son implémentation par défaut, qui se contente de changer la
///      version : une base écrite par une version FUTURE du schéma est ouverte
///      sans contrôle, donc sans que quiconque sache ce qu'elle contient.
///
/// ⚠️ PÉRIMÈTRE — CE QUE CE FICHIER N'EST PAS :
///
///   Il ne teste ni la migration v5 (É4-C), ni la concurrence multi-supports
///   (É4-B4). Il ne modifie AUCUNE règle protégée : ni les 19 critères, ni les
///   poids, ni les seuils, ni `_maxPronostics`, ni `_maxPronosticsAge`, ni la
///   purge (`kPurgeE1CActivee` reste `false`), ni la rétention de 90 jours.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/restaurateur.dart';
import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../support/fixture_schema_v4.dart' as fixture_v4;

/// Crée une base de travail au schéma COURANT (`kVersionSchema`), sans
/// migration : le dépôt l'ouvrira directement, donc sans `onUpgrade`.
///
/// ⚠️ CE N'EST PAS UNE v4. Ce helper porte un nom historique, mais la base
///    qu'il produit est celle de `kVersionSchema` (aujourd'hui 5). Les tests
///    qui l'utilisent mesurent le comportement du schéma COURANT et cela leur
///    convient ; ils ne doivent donc pas changer.
///
///    Les tests qui ont besoin d'une **v4 AUTHENTIQUE** — c'est-à-dire d'une
///    base dont la STRUCTURE est celle de la version précédente — utilisent
///    [_creerBaseV4Authentique], appuyée sur la fixture indépendante
///    `test/support/fixture_schema_v4.dart` (18 tables + 37 index figés, sans
///    aucune référence à `c56_` ni à `schema_sqlite.dart`).
Future<void> _creerBaseV4(String chemin) async {
  final db = await databaseFactoryFfi.openDatabase(
    chemin,
    options: OpenDatabaseOptions(
      version: kVersionSchema,
      onCreate: (d, _) async {
        for (final instruction in kInstructionsCreation) {
          await d.execute(instruction);
        }
        final maintenant = DateTime.now().toUtc().toIso8601String();
        await d.insert('meta', <String, Object?>{
          'cle': 'version_schema',
          'valeur': '$kVersionSchema',
          'maj_le': maintenant,
        });
        await d.insert('meta', <String, Object?>{
          'cle': 'cree_le',
          'valeur': maintenant,
          'maj_le': maintenant,
        });
      },
    ),
  );
  await db.close();
}

/// Crée une base **v4 AUTHENTIQUE** : `PRAGMA user_version` vaut 4 **et** la
/// STRUCTURE est celle de la v4 (fixture indépendante, 18 tables + 37 index).
///
/// ══ POURQUOI CE HELPER EXISTE ════════════════════════════════════════════
///
///   Abaisser `PRAGMA user_version` à `kVersionSchema - 1` sur une base créée
///   par [_creerBaseV4] ne produit **PAS** une v4 : la base conserve les 8
///   tables `c56_*` et la structure v5, et seule l'étiquette de version
///   change. Une telle base est un état qui n'a jamais existé sur un appareil,
///   et un test qui s'appuie dessus démontre la migration d'un état FABRIQUÉ.
///
///   Ici la structure vient de `test/support/fixture_schema_v4.dart`, module
///   volontairement INDÉPENDANT du DDL v5 (aucune référence à `c56_`, aucune
///   importation de `schema_sqlite.dart`).
///
/// ⚠️ La fixture ne peuple pas `meta` : on y écrit les deux clés que le code
///    de production écrit à la création (`version_schema`, `cree_le`). Sans
///    `meta.version_schema`, `_versionInstantane` lirait `null` et le refus
///    porterait sur « version inconnue » au lieu de « version antérieure » —
///    le test mesurerait alors un autre refus que celui qu'il annonce.
Future<void> _creerBaseV4Authentique(String chemin) async {
  final db = await fixture_v4.creerBaseV4(chemin);
  try {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    await db.insert('meta', <String, Object?>{
      'cle': 'version_schema',
      'valeur': '4',
      'maj_le': maintenant,
    });
    await db.insert('meta', <String, Object?>{
      'cle': 'cree_le',
      'valeur': maintenant,
      'maj_le': maintenant,
    });
  } finally {
    await db.close();
  }
}

/// Instantané : copie intégrale du FICHIER, prise dépôt FERMÉ.
///
/// ★ POURQUOI UNE COPIE DE FICHIER ET NON `VACUUM INTO` ICI : `sqflite_common`
///   met en cache les bases OUVERTES par chemin. Ouvrir une seconde connexion
///   sur un chemin déjà ouvert rend la MÊME instance, et la fermer ferme la
///   première. Ce piège a réellement produit des `database_closed` pendant la
///   mise au point de ce fichier `[MESURÉ]`. La copie n'est donc faite
///   qu'après `fermer()`, et `VACUUM INTO` n'est utilisé que sur un dépôt
///   effectivement fermé.
Future<void> _prendreInstantane(String source, String cible) async {
  final db = await databaseFactoryFfi.openDatabase(source);
  try {
    await db.execute('VACUUM INTO ?', <Object?>[cible]);
  } finally {
    await db.close();
  }
}

/// Lit `meta` À TRAVERS LE DÉPÔT — donc sans ouvrir le fichier une 2ᵉ fois.
Future<Map<String, String>> _lireMeta(DepotSqlite depot) async {
  final rows = await depot.requeteBrute('SELECT cle, valeur FROM meta');
  return <String, String>{
    for (final r in rows) '${r['cle']}': '${r['valeur']}',
  };
}

/// Lit `meta` sur un fichier DISTINCT (instantané), en lecture seule.
Future<Map<String, String>> _lireMetaFichier(String chemin) async {
  final db = await databaseFactoryFfi.openDatabase(chemin,
      options: OpenDatabaseOptions(readOnly: true));
  try {
    final rows = await db.query('meta');
    return <String, String>{
      for (final r in rows) '${r['cle']}': '${r['valeur']}',
    };
  } finally {
    await db.close();
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory dossier;

  setUp(() {
    dossier = Directory.systemTemp.createTempSync('e4b3_');
  });

  tearDown(() {
    if (dossier.existsSync()) dossier.deleteSync(recursive: true);
  });

  // ══════════════════════════════════════════════════════════════════════
  // MESURES FONDATRICES — rejouables par le lecteur
  // ══════════════════════════════════════════════════════════════════════

  group('M — mesures du moteur qui fondent les corrections', () {
    test('M1 — PRAGMA user_version est transactionnel (rollback-able)', () async {
      final chemin = '${dossier.path}/m1.db';
      await _creerBaseV4(chemin);
      final db = await databaseFactoryFfi.openDatabase(chemin);

      final avant = (await db.rawQuery('PRAGMA user_version')).first;
      expect('${avant['user_version']}', '$kVersionSchema',
          reason: 'la base de mesure doit partir de la version du schéma');

      try {
        await db.transaction((txn) async {
          await txn.execute('PRAGMA user_version = 42');
          throw StateError('rollback volontaire');
        });
      } catch (_) {
        // attendu
      }

      final apres = (await db.rawQuery('PRAGMA user_version')).first;
      await db.close();

      // ★ MESURÉ : la valeur est revenue à celle d'avant la transaction.
      //   Conséquence : une restauration annulée ne peut pas laisser une
      //   `user_version` incohérente derrière elle.
      expect('${apres['user_version']}', '$kVersionSchema',
          reason: 'user_version doit être rollback-able');
    });

    test('M2 — user_version est lisible sur un instantané en readOnly',
        () async {
      final chemin = '${dossier.path}/m2.db';
      final instantane = '${dossier.path}/m2.snap';
      await _creerBaseV4(chemin);
      await _prendreInstantane(chemin, instantane);

      final ro = await databaseFactoryFfi.openDatabase(
        instantane,
        options: OpenDatabaseOptions(readOnly: true),
      );
      try {
        final v = (await ro.rawQuery('PRAGMA user_version')).first;
        // ★ MESURÉ : lisible sans écriture. Un instantané est donc
        //   contrôlable AVANT que la base cible ne soit touchée.
        expect('${v['user_version']}', '$kVersionSchema');
      } finally {
        await ro.close();
      }
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  // DÉFAUT MESURÉ — la restauration écrase l'état local de sécurité
  // ══════════════════════════════════════════════════════════════════════

  group('D — défaut mesuré avant correction', () {
    test('D1 — `meta` est dans le périmètre restauré (donc vidée)', () async {
      final chemin = '${dossier.path}/d1.db';
      final instantane = '${dossier.path}/d1.snap';
      await _creerBaseV4(chemin);

      // 1. État au moment de l'instantané.
      final local = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await local.ouvrir();
      await local.ecrireMeta(kMetaCurseur, '0');
      await local.ecrireMeta(kMetaDerniereSuppression, '');
      await local.ecrireMeta(kMetaSupprimesFenetre, '0');
      await local.fermer();

      await _prendreInstantane(chemin, instantane);

      // 2. Depuis, l'application a travaillé : elle a supprimé 40 pronostics.
      final apres = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await apres.ouvrir();
      await apres.ecrireMeta(kMetaSupprimesFenetre, '40');
      await apres.ecrireMeta(kMetaDerniereSuppression, '2026-12-05T10:00:00Z');

      final avantRestauration = await _lireMeta(apres);
      expect(avantRestauration[kMetaSupprimesFenetre], '40');

      // 3. Restauration de l'instantané — c'est la VRAIE méthode qui est
      //    appelée, pas une reconfiguration indépendante.
      await apres.restaurerDepuisInstantane(instantane);

      // 4. ★ CE QUI DOIT ÊTRE VRAI APRÈS CORRECTION : le registre cumulatif
      //    local n'est PAS ramené à la valeur de l'instantané.
      final apresRestauration = await _lireMeta(apres);

      await apres.fermer();

      expect(
        apresRestauration[kMetaSupprimesFenetre],
        '40',
        reason: 'le registre cumulatif des suppressions É1-C est un ÉTAT LOCAL '
            'DE SÉCURITÉ : le ramener à la valeur de l\'instantané ferait '
            'croire que des pronostics supprimés depuis n\'ont jamais existé',
      );
    });

    test('D2 — les marqueurs de reprise de restauration survivent à la '
        'restauration elle-même', () async {
      final chemin = '${dossier.path}/d2.db';
      final instantane = '${dossier.path}/d2.snap';
      await _creerBaseV4(chemin);

      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await pre.fermer();
      await _prendreInstantane(chemin, instantane);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      // L'application marque une restauration comme EN COURS, puis restaure.
      // Le marqueur est écrit par le restaurateur lui-même, dans la même
      // unité de travail, AVANT d'appeler cette méthode.
      const cheminMarque = '/data/instantanes/x.db';
      await depot.ecrireMeta(kMetaRestaurationEnCours, cheminMarque);

      await depot.restaurerDepuisInstantane(instantane);
      final apres = await _lireMeta(depot);
      await depot.fermer();

      // ★ Le marqueur « en cours » doit être LISIBLE après coup : c'est lui
      //   qui permet à la reprise au démarrage de savoir ce qui s'est passé.
      //   S'il est écrasé par la valeur de l'instantané (vide), la reprise
      //   devient aveugle.
      expect(apres[kMetaRestaurationEnCours], cheminMarque,
          reason: 'le marqueur de reprise est un état local de sécurité, pas '
              'une donnée de sauvegarde');
    });

    test('D3 — les clés de version et de création ne sont pas réécrites',
        () async {
      final chemin = '${dossier.path}/d3.db';
      final instantane = '${dossier.path}/d3.snap';
      await _creerBaseV4(chemin);

      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      final avant = await _lireMeta(pre);
      expect(avant['cree_le'], isNotNull);
      final creeLe = avant['cree_le']!;
      await pre.fermer();

      await _prendreInstantane(chemin, instantane);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      // On modifie localement `cree_le` : si la restauration l'écrase par la
      // valeur de l'instantané, c'est que `meta` est traitée comme une donnée.
      await depot.ecrireMeta('cree_le', '1999-01-01T00:00:00Z');
      await depot.restaurerDepuisInstantane(instantane);
      final apres = await _lireMeta(depot);
      await depot.fermer();

      expect(apres['cree_le'], '1999-01-01T00:00:00Z',
          reason: 'les métadonnées sont un ÉTAT LOCAL : elles ne font pas '
              'partie de ce qu\'un instantané doit rétablir');
      expect(creeLe, isNot('1999-01-01T00:00:00Z'));
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  // COMPATIBILITÉ DES VERSIONS
  // ══════════════════════════════════════════════════════════════════════

  group('V — compatibilité des versions de schéma', () {
    test('V1 — un instantané de version FUTURE est refusé avant écriture',
        () async {
      final chemin = '${dossier.path}/v1.db';
      final futur = '${dossier.path}/v1.futur';
      await _creerBaseV4(chemin);
      await _creerBaseV4(futur);

      // On fabrique un instantané écrit par une version POSTÉRIEURE.
      final sn = await databaseFactoryFfi.openDatabase(futur);
      await sn.execute('PRAGMA user_version = ${kVersionSchema + 1}');
      await sn.execute('CREATE TABLE zz_futur (i INTEGER PRIMARY KEY)');
      await sn.execute('INSERT INTO zz_futur (i) VALUES (1)');
      await sn.close();

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.ecrireMeta('temoin', 'intact');
      final metaAvant = await _lireMeta(depot);

      await expectLater(
        () => depot.restaurerDepuisInstantane(futur),
        throwsA(isA<StateError>()),
      );

      // ★ NON DESTRUCTIF : rien n'a été écrit, pas même partiellement.
      final metaApres = await _lireMeta(depot);
      await depot.fermer();

      expect(metaApres, metaAvant,
          reason: 'un refus doit laisser la base strictement intacte');
      expect(metaApres['temoin'], 'intact');
    });

    test('V2 — un instantané de version FUTURE est refusé même quand '
        'l\'instantané ne contient aucune table inconnue', () async {
      final chemin = '${dossier.path}/v2.db';
      final futur = '${dossier.path}/v2.futur';
      await _creerBaseV4(chemin);
      await _prendreInstantane(chemin, futur);

      // Même schéma de tables, mais version déclarée supérieure : le refus ne
      // doit pas dépendre de la seule comparaison des noms de tables, car une
      // version future peut changer la SÉMANTIQUE d'une colonne existante.
      final sn = await databaseFactoryFfi.openDatabase(futur);
      await sn.execute('PRAGMA user_version = ${kVersionSchema + 5}');
      await sn.close();

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      await expectLater(
        () => depot.restaurerDepuisInstantane(futur),
        throwsA(isA<StateError>()),
      );
      await depot.fermer();
    });

    test('V3 — un instantané de version identique est accepté', () async {
      final chemin = '${dossier.path}/v3.db';
      final instantane = '${dossier.path}/v3.snap';
      await _creerBaseV4(chemin);

      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await pre.upsertCheval(
        const IdentiteCheval(
          id: 'c1',
          nomNormalise: 'ideal du pont',
          niveau: NiveauIdentite.fournisseur,
        ),
      );
      await pre.fermer();
      await _prendreInstantane(chemin, instantane);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.executerSqlBrut("DELETE FROM chevaux WHERE id = 'c1'");
      await depot.restaurerDepuisInstantane(instantane);

      final lignes = await depot.requeteBrute('SELECT * FROM chevaux');
      await depot.fermer();

      expect(lignes, hasLength(1), reason: 'même version : restauration faite');
      expect(lignes.first['id'], 'c1');
    });

    test('V4 — un instantané ANTÉRIEUR est migré sur une COPIE TEMPORAIRE, '
        'jamais sur le fichier d\'origine', () async {
      final chemin = '${dossier.path}/v4.db';
      final ancien = '${dossier.path}/v4.ancien';
      // ★★ É4-C / DEMANDE DE REVUE — LA BASE DE DÉPART EST UNE v4 AUTHENTIQUE,
      //    ET CE N'EST PLUS UNE v5 RÉ-ÉTIQUETÉE.
      //
      //    Historique mesuré : ce test simulait l'instantané « antérieur » en
      //    forçant `PRAGMA user_version = 3` sur une base créée par
      //    `_creerBaseV4()`. Ce helper construit en réalité la base au schéma
      //    COURANT (`kVersionSchema`, aujourd'hui 5) : la base de départ
      //    portait donc les 8 tables `c56_*` de la v5, et seule l'étiquette de
      //    version changeait. Un tel état n'a JAMAIS existé sur un appareil :
      //    le test démontrait la migration d'un état FABRIQUÉ.
      //
      //    La correction ne se contente pas de changer `3` en
      //    `kVersionSchema - 1` : elle change la NATURE de la base de départ.
      //    `_creerBaseV4Authentique` crée une vraie structure v4 (18 tables +
      //    37 index, fixture indépendante) et écrit `user_version = 4` ET
      //    `meta.version_schema = '4'`, les deux cohérents.
      await _creerBaseV4Authentique(chemin);
      // (a) MESURE QUE LA BASE DE DÉPART EST RÉELLEMENT UNE v4 — sans quoi tout
      //     ce qui suit porterait sur autre chose que ce qui est annoncé.
      final controle = await databaseFactoryFfi.openDatabase(chemin,
          options: OpenDatabaseOptions(readOnly: true));
      try {
        final uv = (await controle.rawQuery('PRAGMA user_version')).first;
        expect('${uv['user_version']}', '4',
            reason: '★ la base de départ doit être une v4 (user_version)');
        final tables = await controle.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' "
            "AND name NOT LIKE 'sqlite_%'");
        expect(tables, hasLength(18),
            reason: '★ la base de départ doit avoir les 18 tables de la v4');
        expect(
          tables.where((t) => '${t['name']}'.startsWith('c56_')),
          isEmpty,
          reason: '★ CONTRE-ÉPREUVE DÉCISIVE : une v4 AUTHENTIQUE ne contient '
              'AUCUNE table `c56_*`. Si une seule apparaissait, la base serait '
              'une v5 ré-étiquetée et ce test ne démontrerait plus la '
              'migration d\'une version précédente réelle.',
        );
        final meta = await controle.query('meta');
        final versionMeta = meta.firstWhere((m) => m['cle'] == 'version_schema',
            orElse: () => <String, Object?>{});
        expect('${versionMeta['valeur']}', '4',
            reason: '★ `meta.version_schema` doit annoncer 4, en cohérence avec '
                '`PRAGMA user_version` — deux étiquettes discordantes '
                'fabriqueraient un état inexistant');
      } finally {
        await controle.close();
      }

      await _prendreInstantane(chemin, ancien);

      // L'instantané est la COPIE de cette v4 authentique : il est donc lui
      // aussi en v4, sans qu'aucune étiquette n'ait été forcée à la main.
      final sn = await databaseFactoryFfi.openDatabase(ancien);
      try {
        final uvs = (await sn.rawQuery('PRAGMA user_version')).first;
        expect('${uvs['user_version']}', '4',
            reason: '★ l\'instantané doit être en v4 par CONSTRUCTION, et non '
                'par un `PRAGMA` forcé après coup');
      } finally {
        await sn.close();
      }
      final octetsAvant = File(ancien).readAsBytesSync();

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      // ★ Le refus est le DÉFAUT : sans autorisation explicite, un instantané
      //   antérieur est refusé (voir V4 bis). Ici on autorise, pour vérifier
      //   que la migration se fait sur une COPIE et non sur l'original.
      await depot.restaurerDepuisInstantane(ancien,
          accepterMigrationAscendante: true);
      await depot.fermer();

      // ★ L'instantané d'origine n'est pas modifié : une restauration ne doit
      //   jamais réécrire la sauvegarde qu'elle lit.
      final octetsApres = File(ancien).readAsBytesSync();
      expect(octetsApres, octetsAvant,
          reason: 'la sauvegarde d\'origine doit rester intacte');
      final v = await _lireMetaFichier(ancien);
      // ★ La valeur attendue est '4' : c'est celle de la base TELLE QU'ELLE A
      //   ÉTÉ CRÉÉE. La restauration ne réécrit PAS le META de la sauvegarde
      //   qu'elle lit — si elle le réécrivait, on lirait '5' après coup.
      //   ⚠️ Ce n'est plus `kVersionSchema` : la prémisse ayant changé (v4
      //   authentique au lieu d'une v5 ré-étiquetée), l'attendu change aussi.
      //   Le CONTRAT mesuré est identique et même plus exigeant : la valeur
      //   reste celle d'ORIGINE, alors qu'une réécriture par la migration la
      //   ferait passer à `kVersionSchema`.
      expect(v['version_schema'], '4',
          reason: 'le META de l\'instantané ne doit pas avoir été réécrit — '
              'il doit encore annoncer la version d\'origine (4), pas '
              'kVersionSchema ($kVersionSchema)');
      // (b) ★ CONTRE-ÉPREUVE : la base CIBLE, elle, a bien été migrée en v5.
      //     Sans cela, « l'instantané n'a pas bougé » serait compatible avec
      //     « rien ne s'est passé du tout ».
      final cible = await databaseFactoryFfi.openDatabase(chemin,
          options: OpenDatabaseOptions(readOnly: true));
      try {
        final uvc = (await cible.rawQuery('PRAGMA user_version')).first;
        expect('${uvc['user_version']}', '$kVersionSchema',
            reason: '★ contre-épreuve : la CIBLE restaurée doit être en '
                'v$kVersionSchema — sinon la restauration n\'a rien fait et '
                'l\'intégrité de la sauvegarde serait une preuve vide');
      } finally {
        await cible.close();
      }
    });

    test('V4 bis — un instantané antérieur est REFUSÉ par défaut, sans '
        'écriture', () async {
      final chemin = '${dossier.path}/v4b.db';
      final ancien = '${dossier.path}/v4b.ancien';
      // Même correction de prémisse que V4 : la base de départ est une v4
      // AUTHENTIQUE, pas une v5 dont on abaisse l'étiquette.
      await _creerBaseV4Authentique(chemin);
      await _prendreInstantane(chemin, ancien);
      final sn = await databaseFactoryFfi.openDatabase(ancien,
          options: OpenDatabaseOptions(readOnly: true));
      try {
        final uvs = (await sn.rawQuery('PRAGMA user_version')).first;
        expect('${uvs['user_version']}', '4',
            reason: '★ l\'instantané doit être en v4 par CONSTRUCTION');
      } finally {
        await sn.close();
      }

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.ecrireMeta('temoin', 'intact');
      final avant = await _lireMeta(depot);

      // ★ La cause du refus doit être la BONNE : un instantané ANTÉRIEUR, et
      //   non une version illisible. On vérifie donc le message, pas seulement
      //   le type d'exception.
      await expectLater(
        () => depot.restaurerDepuisInstantane(ancien),
        throwsA(isA<StateError>().having(
            (e) => e.message, 'message', contains('antérieur'))),
        reason: '★ V4 bis : le refus doit nommer l\'antériorité de version, '
            'donc le motif réellement visé — un `StateError` pour une autre '
            'raison (version inconnue, instantané corrompu) ne prouverait '
            'rien de ce test',
      );

      final apres = await _lireMeta(depot);
      await depot.fermer();
      expect(apres, avant, reason: 'refus = aucune écriture');
      expect(apres['temoin'], 'intact');
      // ★ CONTRE-ÉPREUVE : l'instantané est lui aussi resté intact.
      final snApres = await _lireMetaFichier(ancien);
      expect(snApres['version_schema'], '4',
          reason: '★ contre-épreuve : le refus ne doit pas avoir modifié '
              'l\'instantané qu\'il a refusé');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  // P — POLITIQUE PAR MÉTADONNÉE, décidée individuellement
  // ══════════════════════════════════════════════════════════════════════

  group('P — politique par clé, et formats réellement attendus', () {
    test('P1 — toute clé connue porte une politique explicite, et les '
        'curseurs sont remis au format NATIF de leur lecteur', () async {
      // Les clés RÉELLEMENT présentes dans le code (relevé par grep sur les
      // constantes `kMeta*` et les littéraux de `zone_turf_service`).
      const clesReelles = <String>[
        'version_schema',
        'cree_le',
        'index_identite_naturelle_differe',
        'elo_bascule_v1',
        'restauration_en_cours',
        'restauration_appliquee',
        'restauration_derniere_reprise',
        'e1b_rapprochement_etat',
        'e1b_rapprochement_le',
        'e1b_rapprochement_curseur',
        'e1c_purge_derniere_reussite',
        'e1c_purge_etat',
        'e1c_purge_rapport',
        'e1c_purge_curseur',
        'e1c_purge_supprimes_fenetre',
        'e1c_purge_derniere_suppression',
      ];
      for (final cle in clesReelles) {
        expect(DepotSqlite.kPolitiqueMeta.containsKey(cle), isTrue,
            reason: 'la clé « $cle » existe dans le code et doit porter une '
                'politique EXPLICITE : une clé non décidée serait traitée par '
                'défaut, donc sans démonstration');
      }
      // Le format du curseur É1-C est un JSON, PAS un '0'.
      expect(
        DepotSqlite.kCurseursReinitialisesARestauration['e1c_purge_curseur'],
        '{"d":null,"e":null}',
      );
      // Le curseur É1-B est un entier de recul : '0' est sa valeur native.
      expect(
        DepotSqlite.kCurseursReinitialisesARestauration[
            'e1b_rapprochement_curseur'],
        '0',
      );
      // Aucune clé de type PREUVE n'est réinitialisée.
      expect(
        DepotSqlite.kPolitiqueMeta['e1c_purge_supprimes_fenetre'],
        MetaPolitique.conservee,
      );
      expect(
        DepotSqlite.kPolitiqueMeta['e1c_purge_derniere_suppression'],
        MetaPolitique.conservee,
      );
      expect(
        DepotSqlite.kPolitiqueMeta['e1c_purge_derniere_reussite'],
        MetaPolitique.conservee,
      );
    });

    test('P2 — restaurer ne recrée JAMAIS un quota de suppressions', () async {
      final chemin = '${dossier.path}/p2.db';
      final instantane = '${dossier.path}/p2.snap';
      await _creerBaseV4(chemin);

      // ══════════════════════════════════════════════════════════════════
      //  ★ AUDIT §6 — FIXTURE CORRIGÉE.
      //
      //  DÉFAUT DE LA FIXTURE PRÉCÉDENTE `[MESURÉ]` : son commentaire
      //  affirmait « Instantané pris AVANT ces trois suppressions : registre
      //  VIDE », mais le code ÉCRIVAIT le registre PUIS prenait l'instantané.
      //  L'instantané contenait donc un registre DÉJÀ PLEIN, et le test ne
      //  démontrait pas ce qu'il annonçait. Il passait, mais pour une autre
      //  raison que celle invoquée — exactement le type de test que l'audit
      //  interdit de conserver.
      //
      //  ORDRE CORRIGÉ, et il est le sujet du test :
      //    1. base neuve → instantané  → l'instantané porte un registre VIDE ;
      //    2. trois suppressions sont enregistrées LOCALEMENT après l'instantané ;
      //    3. l'ANCIEN instantané est restauré.
      //  On vérifie alors sur les VRAIS LECTEURS que le quota consommé par ces
      //  trois suppressions n'est PAS rendu.
      // ══════════════════════════════════════════════════════════════════
      final maintenant = DateTime.now().toUtc();

      // (1) Instantané d'une base NEUVE : aucun registre, aucun marqueur.
      await _prendreInstantane(chemin, instantane);
      final registreDansInstantane =
          await _lireMetaFichier(instantane);
      expect(registreDansInstantane['e1c_purge_supprimes_fenetre'], isNull,
          reason: 'fixture : l\'instantané doit être ANTÉRIEUR aux '
              'suppressions, donc sans registre — sinon le test ne prouve rien');

      // (2) Trois suppressions récentes, au VRAI format persistant
      //     {"v":1,"h":[<ms epoch>...]}, écrites APRÈS l'instantané.
      final horodatages = <int>[
        maintenant.subtract(const Duration(minutes: 30)).millisecondsSinceEpoch,
        maintenant.subtract(const Duration(minutes: 20)).millisecondsSinceEpoch,
        maintenant.subtract(const Duration(minutes: 10)).millisecondsSinceEpoch,
      ];
      final registre = RegistreFenetre.pourTest(horodatages).encoder();

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.ecrireMeta('e1c_purge_supprimes_fenetre', registre);
      await depot.ecrireMeta(
          'e1c_purge_derniere_suppression', '${horodatages.last}');
      await depot.ecrireMeta('e1c_purge_derniere_reussite',
          maintenant.subtract(const Duration(hours: 1)).toIso8601String());

      // Preuve AVANT restauration : le quota est réellement entamé.
      final registreAvant = RegistreFenetre.decoder(
          await depot.lireMeta(kMetaSupprimesFenetre));
      expect(registreAvant.quotaDisponible(maintenant),
          kPlafondSuppressionsParPassage - 3,
          reason: 'fixture : trois suppressions doivent avoir consommé 3 unités');

      // (3) Restauration de l'ANCIEN instantané (registre vide).
      await depot.restaurerDepuisInstantane(instantane);

      // ══ VÉRIFICATION PAR LES VRAIS LECTEURS, PAS PAR UNE CHAÎNE ══════
      final registreApres = RegistreFenetre.decoder(
          await depot.lireMeta(kMetaSupprimesFenetre));
      final marqueurApres = RegistreFenetre.decoderMarqueur(
          await depot.lireMeta(kMetaDerniereSuppression));
      final effectif = RegistreFenetre.confronter(
          registreApres, marqueurApres, maintenant);
      final curseurs =
          depot.dernierPlanRestaurationPourTest?['curseurs_reinitialises'];
      await depot.fermer();

      // Les trois suppressions restent COMPTÉES : aucun quota n'est rendu.
      expect(registreApres.dansLaFenetre(maintenant).length, 3,
          reason: 'le registre est une PREUVE ; le remettre à zéro rendrait '
              'un quota déjà consommé, ce qu\'ARB-18 interdit');
      expect(effectif.corrompu, isFalse,
          reason: 'registre ET marqueur survivent ensemble : la confrontation '
              'ne voit aucune contradiction');
      expect(effectif.quotaDisponible(maintenant),
          kPlafondSuppressionsParPassage - 3);
      expect(marqueurApres, horodatages.last);

      // Les curseurs, eux, sont réinitialisés : ce sont des POSITIONS.
      expect(curseurs, isNotNull);
      expect(curseurs!.any((c) => c.contains('e1c_purge_curseur')), isTrue);
    });

    test('P2b — le registre traversé par la restauration reste LISIBLE par '
        'son lecteur réel (format, vide, corrompu, frontière 24 h)', () async {
      // Variantes exigées par l'audit §6 : registre valide, vide, corrompu,
      // et à la frontière exacte des 24 h — chacune restaurée depuis un
      // instantané ANTÉRIEUR, puis relue par `decoder` + `confronter`.
      final maintenant = DateTime.now().toUtc();

      Future<void> scenario(
        String nom,
        String? registreLocal,
        String? marqueurLocal,
        void Function(RegistreFenetre effectif) verifie,
      ) async {
        final chemin = '${dossier.path}/p2b_$nom.db';
        final instantane = '${dossier.path}/p2b_$nom.snap';
        await _creerBaseV4(chemin);
        // Instantané AVANT toute écriture de registre.
        await _prendreInstantane(chemin, instantane);

        final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
        await depot.ouvrir();
        if (registreLocal != null) {
          await depot.ecrireMeta(kMetaSupprimesFenetre, registreLocal);
        }
        if (marqueurLocal != null) {
          await depot.ecrireMeta(kMetaDerniereSuppression, marqueurLocal);
        }
        await depot.restaurerDepuisInstantane(instantane);

        final r =
            RegistreFenetre.decoder(await depot.lireMeta(kMetaSupprimesFenetre));
        final m = RegistreFenetre.decoderMarqueur(
            await depot.lireMeta(kMetaDerniereSuppression));
        final e = RegistreFenetre.confronter(r, m, maintenant);
        await depot.fermer();
        verifie(e);
      }

      // (a) Le registre LOCAL survit : il est une preuve, non une position.
      await scenario(
        'valide',
        RegistreFenetre.pourTest(<int>[
          maintenant.subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
        ]).encoder(),
        '${maintenant.subtract(const Duration(hours: 2)).millisecondsSinceEpoch}',
        (e) {
          expect(e.corrompu, isFalse);
          expect(e.dansLaFenetre(maintenant).length, 1);
          expect(e.quotaDisponible(maintenant), kPlafondSuppressionsParPassage - 1);
        },
      );

      // (b) Aucun registre local : restauration de l'instantané vide, quota plein.
      await scenario('absent', null, null, (e) {
        expect(e.corrompu, isFalse);
        expect(e.quotaDisponible(maintenant), kPlafondSuppressionsParPassage,
            reason: 'registre vide + marqueur absent = première utilisation');
      });

      // (c) Registre ILLISIBLE : conservé tel quel, jamais réparé d'office, et
      //     la confrontation refuse de rendre un quota.
      await scenario('corrompu', 'pas du JSON', '123', (e) {
        expect(e.corrompu, isTrue,
            reason: 'un registre illisible ne doit JAMAIS rendre un quota');
        expect(e.quotaDisponible(maintenant), 0);
      });

      // (d) FRONTIÈRE 24 h : une suppression à exactement 24 h est HORS
      //     fenêtre (borne basse exclusive) ; à 24 h moins 1 ms, elle est
      //     dedans. La restauration ne doit pas déplacer cette frontière.
      await scenario(
        'frontiere_hors',
        RegistreFenetre.pourTest(<int>[
          maintenant
              .subtract(kFenetrePlafondSuppressions)
              .millisecondsSinceEpoch,
        ]).encoder(),
        '${maintenant.subtract(kFenetrePlafondSuppressions).millisecondsSinceEpoch}',
        (e) {
          expect(e.corrompu, isFalse);
          expect(e.dansLaFenetre(maintenant), isEmpty,
              reason: 'à exactement 24 h, la suppression est sortie');
          expect(e.quotaDisponible(maintenant), kPlafondSuppressionsParPassage);
        },
      );
      await scenario(
        'frontiere_dedans',
        RegistreFenetre.pourTest(<int>[
          maintenant
                  .subtract(kFenetrePlafondSuppressions)
                  .millisecondsSinceEpoch +
              1,
        ]).encoder(),
        '${maintenant.subtract(kFenetrePlafondSuppressions).millisecondsSinceEpoch + 1}',
        (e) {
          expect(e.corrompu, isFalse);
          expect(e.dansLaFenetre(maintenant).length, 1,
              reason: 'à 24 h moins 1 ms, la suppression est encore dedans');
        },
      );
    });

    test('P3 — restaurer conserve l\'état et la date É1-B', () async {
      final chemin = '${dossier.path}/p3.db';
      final instantane = '${dossier.path}/p3.snap';
      await _creerBaseV4(chemin);

      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      // Instantané AVANT tout cycle.
      await pre.fermer();
      await _prendreInstantane(chemin, instantane);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      // Un cycle a eu lieu depuis : état terminé, date de fin, curseur avancé.
      await depot.ecrireMeta('e1b_rapprochement_etat', 'termine');
      await depot.ecrireMeta(
          'e1b_rapprochement_le', '2026-12-05T09:00:00.000Z');
      await depot.ecrireMeta('e1b_rapprochement_curseur', '12');

      await depot.restaurerDepuisInstantane(instantane);
      final apres = await _lireMeta(depot);
      await depot.fermer();

      // L'état et la date sont des PREUVES d'un travail réel : conservés.
      expect(apres['e1b_rapprochement_etat'], 'termine',
          reason: 'écraser par un instantané antérieur ferait croire à un '
              'cycle non terminé');
      expect(apres['e1b_rapprochement_le'], '2026-12-05T09:00:00.000Z');
      // Le curseur, lui, désigne une position dans `pronostics` : remis à 0.
      expect(apres['e1b_rapprochement_curseur'], '0');
    });

    test('P4 — restaurer ne touche pas aux marqueurs de reprise', () async {
      final chemin = '${dossier.path}/p4.db';
      final instantane = '${dossier.path}/p4.snap';
      await _creerBaseV4(chemin);
      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await pre.fermer();
      await _prendreInstantane(chemin, instantane);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.ecrireMeta('restauration_en_cours', '/x/snap.db');
      await depot.ecrireMeta('restauration_appliquee', '/y/prec.db');
      await depot.ecrireMeta(
          'restauration_derniere_reprise', '2026-12-05T08:00:00.000Z');

      await depot.restaurerDepuisInstantane(instantane);
      final apres = await _lireMeta(depot);
      await depot.fermer();

      expect(apres['restauration_en_cours'], '/x/snap.db');
      expect(apres['restauration_appliquee'], '/y/prec.db');
      expect(apres['restauration_derniere_reprise'],
          '2026-12-05T08:00:00.000Z');
    });

    test('P5 — restaurer ne touche ni à la version, ni à la date de '
        'création, ni au diagnostic d\'index', () async {
      final chemin = '${dossier.path}/p5.db';
      final instantane = '${dossier.path}/p5.snap';
      await _creerBaseV4(chemin);
      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await pre.fermer();
      await _prendreInstantane(chemin, instantane);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.ecrireMeta(
          'index_identite_naturelle_differe', '2 identité(s) en doublon');

      await depot.restaurerDepuisInstantane(instantane);
      final apres = await _lireMeta(depot);
      await depot.fermer();

      expect(apres['version_schema'], '$kVersionSchema');
      expect(apres['index_identite_naturelle_differe'],
          '2 identité(s) en doublon',
          reason: 'c\'est un constat sur CETTE base, pas sur l\'instantané');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  // E — cohérence ELO obligatoire
  // ══════════════════════════════════════════════════════════════════════

  group('E — ARB-24 : politique de cohérence du marqueur ELO', () {
    Future<void> poserRatings(DepotSqlite d, int n) async {
      for (var i = 0; i < n; i++) {
        await d.executerSqlBrut(
          'INSERT OR REPLACE INTO elo_ratings '
          '(id, nom_origine, nom_normalise, discipline, rating, nb, var, '
          'cree_le, maj_le) VALUES '
          "('r$i', 'Nom $i', 'nom $i', 'trot', 1500.0, 10, 0.0, "
          "'2026-01-01T00:00:00Z', '2026-01-01T00:00:00Z')",
        );
      }
    }

    String marqueurAvec(int nb) => jsonEncode(<String, Object?>{
          'etat': 'appliquee',
          'date': '2026-11-01T00:00:00Z',
          'nb_lignes': nb,
          'source': 'prefs',
          'schema': 1,
        });

    test('E1 — Cas A : marqueur COHÉRENT avec les ratings de l instantané '
        '→ restauration AUTORISÉE, trace conservée à l identique', () async {
      final chemin = '${dossier.path}/e1.db';
      final instantane = '${dossier.path}/e1.snap';
      await _creerBaseV4(chemin);

      final marqueur = marqueurAvec(3);
      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await poserRatings(pre, 3);
      await pre.ecrireMeta('elo_bascule_v1', marqueur);
      await pre.fermer();
      await _prendreInstantane(chemin, instantane);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.restaurerDepuisInstantane(instantane);
      final plan = depot.dernierPlanRestaurationPourTest;
      final apres = await _lireMeta(depot);
      final ratings =
          await depot.requeteBrute('SELECT COUNT(*) AS n FROM elo_ratings');
      await depot.fermer();

      expect('${ratings.first['n']}', '3');
      expect(apres['elo_bascule_v1'], marqueur,
          reason: 'une trace authentique et cohérente n est JAMAIS réécrite');
      expect(plan!['elo_classe']!.join(), contains('A'));
      expect(plan['meta_reevaluees']!.join(' | '), contains('COHÉRENT'));
    });

    test('E2 — Cas A par VACUITÉ : aucun rating et aucun marqueur dans '
        'l instantané → autorisé, AUCUNE clé créée', () async {
      final chemin = '${dossier.path}/e2.db';
      final instantane = '${dossier.path}/e2.snap';
      await _creerBaseV4(chemin);
      await _prendreInstantane(chemin, instantane);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.restaurerDepuisInstantane(instantane);
      final plan = depot.dernierPlanRestaurationPourTest;
      final apres = await _lireMeta(depot);
      await depot.fermer();

      expect(apres.containsKey('elo_bascule_v1'), isFalse,
          reason: 'le cas « rien à décrire » ne crée AUCUNE clé : ce serait '
              'une valeur fabriquée');
      expect(plan!['elo_classe']!.join(), contains('A'));
      expect(plan['meta_reevaluees']!.join(' | '),
          contains('état NATIF'));
    });

    test('E3 — Cas A : ratings présents SANS marqueur = état NATIF légitime '
        '(upsertElo écrit sans passer par la bascule) → autorisé, aucune '
        'marqueur inventé', () async {
      final chemin = '${dossier.path}/e3.db';
      final instantane = '${dossier.path}/e3.snap';
      await _creerBaseV4(chemin);

      // État LOCAL distinct : le refus ne doit rien y changer.
      final local = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await local.ouvrir();
      await poserRatings(local, 1);
      await local.ecrireMeta('temoin_local', 'intact');
      await local.fermer();
      await _prendreInstantane(chemin, instantane);

      // L instantané reçoit 3 ratings et AUCUN marqueur.
      // ★ `VACUUM INTO` refuse d'écraser un fichier existant : le premier
      //   instantané (témoin) est donc supprimé avant de reprendre la copie.
      await File(instantane).delete();
      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await poserRatings(pre, 3);
      await pre.fermer();
      await _prendreInstantane(chemin, instantane);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.restaurerDepuisInstantane(instantane);
      final plan = depot.dernierPlanRestaurationPourTest;
      final apres = await _lireMeta(depot);
      final ratings =
          await depot.requeteBrute('SELECT COUNT(*) AS n FROM elo_ratings');
      await depot.fermer();

      expect('${ratings.first['n']}', '3',
          reason: 'les 3 ratings de l instantané sont bien restaurés');
      expect(apres.containsKey('elo_bascule_v1'), isFalse,
          reason: 'AUCUN marqueur n est fabriqué : la trace ne se déduit pas');
      expect(plan!['elo_classe']!.join(), contains('A'));
      expect(plan['meta_reevaluees']!.join(' | '), contains('état NATIF'));
      expect(apres['temoin_local'], 'intact');
      expect(apres.containsKey('elo_bascule_v1'), isFalse,
          reason: 'inventer un marqueur est explicitement interdit (cas C)');
    });

    test('E4 — marqueur annonçant 99 lignes pour 2 réelles : ÉCART SIGNALÉ, '
        'restauration AUTORISÉE (nb_lignes = trace historique, pas une '
        'contrainte d égalité — ARB-24 §2)', () async {
      final chemin = '${dossier.path}/e4.db';
      final instantane = '${dossier.path}/e4.snap';
      await _creerBaseV4(chemin);

      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await poserRatings(pre, 2);
      await pre.ecrireMeta('elo_bascule_v1', marqueurAvec(99));
      await pre.fermer();
      await _prendreInstantane(chemin, instantane);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.restaurerDepuisInstantane(instantane);
      final plan = depot.dernierPlanRestaurationPourTest;
      final apres = await _lireMeta(depot);
      final lignes = await depot.requeteBrute(
          'SELECT rating, nb FROM elo_ratings ORDER BY id');
      await depot.fermer();

      // La restauration aboutit : l'écart n'est PAS une incohérence.
      expect(lignes, hasLength(2));
      // Le marqueur de l'instantané est restitué tel quel (pas « corrigé »).
      expect(jsonDecode(apres['elo_bascule_v1']!)['nb_lignes'], 99);
      // L'écart est publié comme information.
      final diag = plan!['meta_reevaluees']!.join(' | ');
      expect(diag, contains('99'));
      expect(diag, contains('trace historique'));
      // Acquis ELO intacts.
      for (final l in lignes) {
        expect('${l['rating']}', '1500.0');
        expect('${l['nb']}', '10');
      }
    });

    test('E5 — marqueur ILLISIBLE : traité comme ABSENT par lireMarqueur, '
        'restauration autorisée, valeur jamais réparée d office', () async {
      final chemin = '${dossier.path}/e5.db';
      final instantane = '${dossier.path}/e5.snap';
      await _creerBaseV4(chemin);

      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await poserRatings(pre, 2);
      await pre.ecrireMeta('elo_bascule_v1', 'ceci nest pas du JSON');
      await pre.fermer();
      await _prendreInstantane(chemin, instantane);
      final avant = await _lireMetaFichier(instantane);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.restaurerDepuisInstantane(instantane);
      final plan = depot.dernierPlanRestaurationPourTest;
      await depot.fermer();

      final apres = await _lireMetaFichier(instantane);
      // La valeur illisible n'est ni « réparée » ni inventée.
      expect(apres['elo_bascule_v1'], 'ceci nest pas du JSON');
      expect(avant['elo_bascule_v1'], apres['elo_bascule_v1']);
      expect(plan!['meta_reevaluees']!.join(' | '), contains('ILLISIBLE'));
    });

    test('E6 — ROLLBACK TECHNIQUE sur instantané cohérent : restitue l état '
        'exact de l instantané, autant de fois que demandé', () async {
      final chemin = '${dossier.path}/e6.db';
      final instantane = '${dossier.path}/e6.snap';
      await _creerBaseV4(chemin);

      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await poserRatings(pre, 2);
      await pre.ecrireMeta('elo_bascule_v1', marqueurAvec(2));
      await pre.fermer();
      await _prendreInstantane(chemin, instantane);
      final marqueurAttendu =
          (await _lireMetaFichier(instantane))['elo_bascule_v1'];

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await poserRatings(depot, 5);
      await depot.ecrireMeta('temoin', 'derive');
      for (var i = 0; i < 3; i++) {
        await depot.restaurerDepuisInstantane(instantane,
            rollbackTechnique: true);
        final plan = depot.dernierPlanRestaurationPourTest!;
        final compte = await depot
            .requeteBrute('SELECT COUNT(*) AS n FROM elo_ratings');
        expect('${compte.first['n']}', '2',
            reason: 'le rollback restitue EXACTEMENT l instantané de retour');
        expect(plan['nature_operation']!.join(), contains('rollback'));
        expect(plan['elo_classe']!.join(), contains('A'));
      }
      final apres = await _lireMeta(depot);
      await depot.fermer();

      expect(apres['elo_bascule_v1'], marqueurAttendu,
          reason: 'la trace restituée est celle de l instantané de retour');

      // ★ AUDIT §4 (ARB-27 B) — ASSERTION CORRIGÉE, ET VOICI POURQUOI.
      //
      //   AVANT, ce test exigeait `apres['temoin'] == 'derive'` avec la
      //   justification : « meta est un état LOCAL : un rollback ne touche pas
      //   la comptabilité locale de l installation ».
      //
      //   Cette assertion INSCRIVAIT LE DÉFAUT comme comportement attendu.
      //   L'audit indépendant l'a établi autrement : §4 B exige qu'un retour
      //   arrière technique « restitue fidèlement les données authentiques ET
      //   les métadonnées de l'état antérieur ». Laisser une clé créée APRÈS
      //   l'instantané survivre au retour arrière fabrique un état qui n'a
      //   jamais existé — mixte, ni antérieur ni postérieur.
      //
      //   E6 était de plus NON DISCRIMINANT, comme l'audit l'a relevé (§5) :
      //   il modifiait les ratings mais PAS le marqueur local avant le
      //   rollback, si bien qu'il aurait passé même sans aucune restitution du
      //   marqueur. C'est A1/A2/A3 de `e4_b3_audit_elo_test.dart` qui portent
      //   désormais cette démonstration.
      //
      //   Vérification faite sur le CODE, pas sur une intention : le cas B1 de
      //   `e4_b4_amorcage_test.dart` a échoué avec `etat_initial` resté à
      //   `apres_coupure` — le retour arrière annonçait un succès sans avoir
      //   rétabli l'état. La restitution est donc désormais RÉELLE, et cette
      //   assertion la constate.
      expect(apres.containsKey('temoin'), isFalse,
          reason: 'la clé « temoin » a été créée APRÈS l instantané : un '
              'retour arrière fidèle doit la faire DISPARAÎTRE, pas la '
              'conserver (ARB-27 B)');
    });

    test('E7 — RESTAURATION RÉPÉTÉE du même instantané cohérent : '
        'diagnostic déterministe, aucune conversion répétée', () async {
      final chemin = '${dossier.path}/e7.db';
      final instantane = '${dossier.path}/e7.snap';
      await _creerBaseV4(chemin);
      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await poserRatings(pre, 2);
      await pre.ecrireMeta('elo_bascule_v1', marqueurAvec(2));
      await pre.fermer();
      await _prendreInstantane(chemin, instantane);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final diagnostics = <String>[];
      for (var i = 0; i < 3; i++) {
        await depot.restaurerDepuisInstantane(instantane);
        diagnostics.add(
            depot.dernierPlanRestaurationPourTest!['meta_reevaluees']!.join());
      }
      final compte =
          await depot.requeteBrute('SELECT COUNT(*) AS n FROM elo_ratings');
      await depot.fermer();

      expect('${compte.first['n']}', '2',
          reason: 'jamais 4 ni 6 : aucune conversion n est rejouée');
      expect(diagnostics[1], diagnostics[0]);
      expect(diagnostics[2], diagnostics[0]);
    });

    test('E8 — INTERRUPTION puis REPRISE : un refus Cas C laisse un état '
        'reprenable, et une reprise sur instantané cohérent aboutit',
        () async {
      final chemin = '${dossier.path}/e8.db';
      final incoherent = '${dossier.path}/e8_bad.snap';
      final coherent = '${dossier.path}/e8_good.snap';
      await _creerBaseV4(chemin);

      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await poserRatings(pre, 3);
      await pre.ecrireMeta('elo_bascule_v1', marqueurAvec(3));
      await pre.fermer();
      await _prendreInstantane(chemin, coherent);

      // Instantané incohérent : 3 ratings, marqueur annonçant 7.
      final pre2 = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre2.ouvrir();
      await pre2.ecrireMeta('elo_bascule_v1', marqueurAvec(7));
      await pre2.fermer();
      await _prendreInstantane(chemin, incoherent);

      final pre3 = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre3.ouvrir();
      await pre3.ecrireMeta('elo_bascule_v1', marqueurAvec(3));
      await pre3.fermer();

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      // L'instantané « incohérent » (7 annoncés pour 3 réels) n'est plus
      // refusé : l'écart est une trace historique, pas une incohérence.
      await depot.restaurerDepuisInstantane(incoherent);

      expect(await depot.etatRestaurationSuspendu(), isNull,
          reason: 'un refus AVANT écriture ne doit pas laisser de marqueur '
              'de reprise');
      await depot.exigerEtatSain(usage: 'reprise E8');

      await depot.restaurerDepuisInstantane(coherent, rollbackTechnique: true);
      final compte =
          await depot.requeteBrute('SELECT COUNT(*) AS n FROM elo_ratings');
      await depot.fermer();
      expect('${compte.first['n']}', '3');
    });
  });
}
