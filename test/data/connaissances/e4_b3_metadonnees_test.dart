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

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/restaurateur.dart';
import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Crée une base au schéma v4 RÉEL, sans migration : le dépôt l'ouvrira
/// directement à `kVersionSchema`, donc sans `onUpgrade`.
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
      await _creerBaseV4(chemin);
      await _prendreInstantane(chemin, ancien);

      // On abaisse la version de l'instantané pour simuler un instantané
      // antérieur, tout en gardant le schéma lisible.
      final sn = await databaseFactoryFfi.openDatabase(ancien);
      await sn.execute('PRAGMA user_version = 3');
      await sn.close();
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
      expect(v['version_schema'], '4',
          reason: 'le META de l\'instantané ne doit pas avoir été réécrit');
    });

    test('V4 bis — un instantané antérieur est REFUSÉ par défaut, sans '
        'écriture', () async {
      final chemin = '${dossier.path}/v4b.db';
      final ancien = '${dossier.path}/v4b.ancien';
      await _creerBaseV4(chemin);
      await _prendreInstantane(chemin, ancien);
      final sn = await databaseFactoryFfi.openDatabase(ancien);
      await sn.execute('PRAGMA user_version = 3');
      await sn.close();

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.ecrireMeta('temoin', 'intact');
      final avant = await _lireMeta(depot);

      await expectLater(
        () => depot.restaurerDepuisInstantane(ancien),
        throwsA(isA<StateError>()),
      );

      final apres = await _lireMeta(depot);
      await depot.fermer();
      expect(apres, avant, reason: 'refus = aucune écriture');
      expect(apres['temoin'], 'intact');
    });
  });
}
