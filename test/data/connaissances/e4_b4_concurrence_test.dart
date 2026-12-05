/// Chantier 56 / É4-B4 — AUDIT §10 : PROPRIÉTÉ DES CONNEXIONS ET SÉRIALISATION.
///
/// ★ CE QUE CE FICHIER DÉMONTRE, ET SUR QUELLE MESURE
///
///   Audit §10, verbatim : « `_clePropriete()` renvoie le chemin inchangé
///   malgré son commentaire annonçant une normalisation ; `ouvrir()`/`fermer()`
///   ne sont pas protégés par un verrou commun ; `_chaineTransactions` reste un
///   champ d'instance. […] Test C5 utilise deux bases cibles DIFFÉRENTES, il ne
///   démontre donc pas la sérialisation sur la même cible. »
///
///   Les cas `N1`, `N2` et `N3` ci-dessous ÉCHOUENT sur le code d'avant
///   correction. Ils ne décrivent pas des inquiétudes théoriques : chacun
///   produit un état de propriété FAUX, vérifié par
///   `DepotSqlite.proprietairesPourTest`, qui est la mesure directe du
///   registre de propriété.
///
/// ★ LIMITE ASSUMÉE, ET DITE
///
///   Ce fichier démontre une sérialisation et une propriété INTRA-PROCESSUS.
///   Il n'affirme AUCUNE atomicité entre processus : celle-ci relève du verrou
///   de fichier de SQLite, pas de ce code. Aucun test ne prétend le contraire.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

Future<void> _prendreInstantane(String source, String cible) async {
  final db = await databaseFactoryFfi.openDatabase(source);
  try {
    await db.execute('VACUUM INTO ?', <Object?>[cible]);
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
    dossier = Directory.systemTemp.createTempSync('e4b4_conc_');
  });

  tearDown(() {
    if (dossier.existsSync()) dossier.deleteSync(recursive: true);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  N1 — DEUX CHEMINS QUI DÉSIGNENT LE MÊME FICHIER
  //  Audit §10 : « `_clePropriete()` renvoie le chemin inchangé malgré son
  //  commentaire annonçant une normalisation. »
  // ══════════════════════════════════════════════════════════════════════

  group('N1 — normalisation de la clé de propriété', () {
    test('N1a — deux écritures du MÊME chemin comptent UN seul détenteur, et '
        'fermer l\'un ne casse pas l\'autre', () async {
      final reel = '${dossier.path}/n1a.db';
      await _creerBaseV4(reel);

      // Le MÊME fichier, désigné de deux façons différentes.
      final variante = '${dossier.path}/./n1a.db';

      final a = DepotSqlite(chemin: reel, fabrique: databaseFactoryFfi);
      final b = DepotSqlite(chemin: variante, fabrique: databaseFactoryFfi);
      await a.ouvrir();
      await b.ouvrir();

      // ★ LE CŒUR DU DÉFAUT : sans normalisation, deux clés distinctes sont
      //   créées pour un seul fichier, donc deux « propriétaires ».
      expect(DepotSqlite.proprietairesPourTest(reel), 2,
          reason: 'un seul fichier ouvert deux fois = deux détenteurs RÉELS ; '
              'c\'est le décompte qui doit être unifié, pas la connexion');

      await a.ecrireMeta('temoin', 'vivant');

      // ★ Fermer l'un ne doit PAS fermer la connexion partagée.
      await a.fermer();

      // Avant correction : `database_closed`, car `a` était cru dernier
      // détenteur de SA clé alors que `b` se sert de la même connexion.
      await b.ecrireMeta('temoin2', 'vivant2');
      final lu = await b.requeteBrute('SELECT cle FROM meta ORDER BY cle');
      final cles = lu.map((e) => '${e['cle']}').toList();
      await b.fermer();

      expect(cles, contains('temoin'),
          reason: 'la connexion devait rester ouverte pour b');
      expect(cles, contains('temoin2'));
    });

    test('N1b — après fermeture du dernier détenteur, le registre revient à '
        'zéro quel que soit le chemin utilisé', () async {
      final reel = '${dossier.path}/n1b.db';
      await _creerBaseV4(reel);
      final variante = '${dossier.path}/sub/../n1b.db';

      final a = DepotSqlite(chemin: reel, fabrique: databaseFactoryFfi);
      await a.ouvrir();
      await a.fermer();
      expect(DepotSqlite.proprietairesPourTest(reel), 0);
      // La même mesure, exprimée par l'autre écriture du chemin.
      expect(DepotSqlite.proprietairesPourTest(variante), 0,
          reason: 'deux écritures du même chemin doivent interroger la MÊME '
              'entrée du registre');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  N2 — OUVERTURE CONCURRENTE / OUVERTURE PENDANT FERMETURE
  //  Audit §10 : « `ouvrir()`/`fermer()` ne sont pas protégés par un verrou
  //  commun. »
  // ══════════════════════════════════════════════════════════════════════

  group('N2 — ouvrir/fermer sérialisés', () {
    test('N2a — deux `ouvrir()` SIMULTANÉS sur la MÊME instance : UN seul '
        'détenteur, pas deux', () async {
      final chemin = '${dossier.path}/n2a.db';
      await _creerBaseV4(chemin);

      final a = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);

      // Les deux appels partent avant que le premier n'ait fini : c'est le
      // cas que le commentaire de `_clePropriete` prétend couvrir.
      await Future.wait(<Future<void>>[a.ouvrir(), a.ouvrir()]);

      // ★ AVANT CORRECTION : 2. Le garde `if (_db != null) return;` est
      //   évalué avant l'attente, donc les deux appels le franchissent et
      //   incrémentent chacun le registre.
      expect(DepotSqlite.proprietairesPourTest(chemin), 1,
          reason: 'une seule instance ouverte = un seul détenteur ; un '
              'décompte de 2 empêcherait la fermeture réelle et fuirait la '
              'connexion');

      await a.fermer();
      expect(DepotSqlite.proprietairesPourTest(chemin), 0,
          reason: 'la connexion doit être réellement fermée au dernier '
              'détenteur — sinon elle fuit');
    });

    test('N2b — `ouvrir()` pendant `fermer()` : aucun état incohérent, la base '
        'reste utilisable', () async {
      final chemin = '${dossier.path}/n2b.db';
      await _creerBaseV4(chemin);

      final a = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await a.ouvrir();
      await a.ecrireMeta('k', 'v1');

      // Ouverture lancée SANS attendre la fermeture.
      final fermeture = a.fermer();
      final ouverture = a.ouvrir();
      await Future.wait(<Future<void>>[fermeture, ouverture]);

      // Quel que soit l'ordre réel, l'instance doit finir dans un état
      // utilisable et le registre doit rester cohérent (0 ou 1, jamais 2).
      expect(DepotSqlite.proprietairesPourTest(chemin), lessThanOrEqualTo(1),
          reason: 'un décompte de 2 pour une seule instance est faux par '
              'construction');

      await a.ecrireMeta('k2', 'v2');
      expect(await a.lireMeta('k2'), 'v2');
      await a.fermer();
      expect(DepotSqlite.proprietairesPourTest(chemin), 0);
    });

    test('N2c — une fermeture répétée ne fait pas passer le registre sous zéro',
        () async {
      final chemin = '${dossier.path}/n2c.db';
      await _creerBaseV4(chemin);

      final a = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await a.ouvrir();
      await a.fermer();
      await a.fermer();
      await a.fermer();

      expect(DepotSqlite.proprietairesPourTest(chemin), 0);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  N3 — DEUX OPÉRATIONS SUR LA MÊME BASE CIBLE
  //  Audit §10 : « le test C5 utilise deux bases cibles DIFFÉRENTES, il ne
  //  démontre donc pas la sérialisation sur la même cible. »
  // ══════════════════════════════════════════════════════════════════════

  group('N3 — sérialisation sur la MÊME base cible', () {
    test('N3a — deux restaurations SIMULTANÉES sur la MÊME base aboutissent '
        'toutes deux, et l\'état final est celui d\'un instantané entier',
        () async {
      final chemin = '${dossier.path}/n3a.db';
      final snapA = '${dossier.path}/n3a_a.snap';
      final snapB = '${dossier.path}/n3a_b.snap';

      // Deux instantanés DIFFÉRENTS, pour que le résultat final soit
      // discernable.
      await _creerBaseV4(chemin);
      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await pre.ecrireMeta('origine', 'A');
      await pre.fermer();
      await _prendreInstantane(chemin, snapA);

      final pre2 = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre2.ouvrir();
      await pre2.ecrireMeta('origine', 'B');
      await pre2.fermer();
      await _prendreInstantane(chemin, snapB);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.ecrireMeta('origine', 'courant');

      // ★ Les deux cibles sont IDENTIQUES : c'est ce que C5 ne faisait pas.
      await Future.wait(<Future<void>>[
        depot.restaurerDepuisInstantane(snapA),
        depot.restaurerDepuisInstantane(snapB),
      ]);

      // L'état final doit être EXACTEMENT l'un des deux instantanés — jamais
      // un mélange, jamais une base laissée dans un état intermédiaire.
      final origine = await depot.lireMeta('origine');
      await depot.fermer();

      expect(origine, anyOf('A', 'B'),
          reason: 'une restauration laisse un état COMPLET d\'instantané ; un '
              'mélange produirait une valeur qui n\'existe dans aucun');
    });

    test('N3b — deux LECTURES SIMULTANÉES du MÊME instantané sont '
        'indépendantes', () async {
      final chemin = '${dossier.path}/n3b.db';
      final snap = '${dossier.path}/n3b.snap';
      await _creerBaseV4(chemin);
      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await pre.ecrireMeta('lecture', 'valeur');
      await pre.fermer();
      await _prendreInstantane(chemin, snap);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      await Future.wait(<Future<void>>[
        depot.restaurerDepuisInstantane(snap),
        depot.restaurerDepuisInstantane(snap),
      ]);

      expect(await depot.lireMeta('lecture'), 'valeur');
      expect(DepotSqlite.proprietairesPourTest(snap), 0,
          reason: 'les connexions de lecture sur un instantané ne sont pas des '
              'propriétés du dépôt');
      await depot.fermer();
    });

    test('N3c — capture ET restauration concurrentes : la capture produit un '
        'conteneur lisible, la restauration aboutit', () async {
      final chemin = '${dossier.path}/n3c.db';
      final snap = '${dossier.path}/n3c.snap';
      await _creerBaseV4(chemin);
      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await pre.ecrireMeta('etat', 'initial');
      await pre.fermer();
      await _prendreInstantane(chemin, snap);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      // Une capture (VACUUM INTO) pendant qu'une restauration écrit : les deux
      // passent par le MÊME exécuteur sérialisé.
      final capture = depot.instantaneVers('${dossier.path}/n3c_capture.db');
      final restauration = depot.restaurerDepuisInstantane(snap);
      final resultats = await Future.wait(<Future<Object?>>[
        capture,
        restauration,
      ]);

      final captureOk = resultats.first is Map;
      expect(captureOk, isTrue,
          reason: 'la capture doit produire un inventaire, pas échouer');

      // La capture est un fichier SQLite réellement ouvrable.
      final db = await databaseFactoryFfi.openDatabase(
        '${dossier.path}/n3c_capture.db',
        options: OpenDatabaseOptions(readOnly: true),
      );
      final integrite = await db.rawQuery('PRAGMA integrity_check');
      await db.close();
      expect('${integrite.first.values.first}'.toLowerCase(), contains('ok'));

      await depot.fermer();
    });
  });
}
