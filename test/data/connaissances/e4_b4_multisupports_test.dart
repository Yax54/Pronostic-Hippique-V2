/// Chantier 56 / É4-B4 — SÉCURISATION MULTI-SUPPORTS ET PROPRIÉTÉ DES
/// CONNEXIONS.
///
/// ★ CE QUE CE FICHIER DÉMONTRE, ET SUR QUELLE MESURE
///
///   Les trois faits ci-dessous ont été MESURÉS sur `sqflite_common_ffi`
///   avant d'écrire la moindre ligne de correction :
///
///     1. `openDatabase(<même chemin>)` rend **la MÊME instance** :
///        `identical(a, b) == true`. Deux appels ne produisent donc PAS deux
///        connexions indépendantes.
///     2. Cette unicité vaut **même avec `readOnly: true`** : ouvrir en
///        lecture seule un chemin déjà ouvert en écriture rend l'instance en
///        écriture. `readOnly` est alors **ignoré**, ce qui est le point le
///        plus dangereux et le moins intuitif.
///     3. `close()` sur l'une **ferme la connexion partagée** : l'autre
///        devient inutilisable, et toute requête échoue en `database_closed`.
///
///   C'est le défaut que ce fichier protège : un `fermer()` ordinaire sur un
///   dépôt pendant qu'un autre s'en sert casse le second.
///
/// ⚠️ PÉRIMÈTRE — CE QUE CE FICHIER N'EST PAS
///
///   Le décompte de propriété est **intra-processus**. Il ne protège pas
///   contre un AUTRE processus écrivant le même fichier : cela relève du
///   verrou de fichier de SQLite, pas de ce code. Aucune affirmation de
///   transaction inter-processus n'est faite ici.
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
    dossier = Directory.systemTemp.createTempSync('e4b4_');
  });

  tearDown(() {
    if (dossier.existsSync()) dossier.deleteSync(recursive: true);
  });

  // ══════════════════════════════════════════════════════════════════════
  // C — propriété des connexions
  // ══════════════════════════════════════════════════════════════════════

  group('C — propriété des connexions partagées par chemin', () {
    test('C1 — deux dépôts sur le MÊME chemin partagent une connexion ; '
        'fermer l\'un ne casse pas l\'autre', () async {
      final chemin = '${dossier.path}/c1.db';
      await _creerBaseV4(chemin);

      final a = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      final b = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await a.ouvrir();
      await b.ouvrir();

      await a.ecrireMeta('temoin', 'vivant');

      // ★ Fermeture du PREMIER pendant que le SECOND travaille.
      await a.fermer();

      // Avant correction : `database_closed`, car la connexion est partagée.
      await b.ecrireMeta('temoin2', 'vivant2');
      final lu = await b.requeteBrute('SELECT cle FROM meta ORDER BY cle');
      await b.fermer();

      final cles = lu.map((e) => '${e['cle']}').toList();
      expect(cles, contains('temoin'));
      expect(cles, contains('temoin2'));
    });

    test('C2 — le décompte de propriétaires est exact', () async {
      final chemin = '${dossier.path}/c2.db';
      await _creerBaseV4(chemin);
      expect(DepotSqlite.proprietairesPourTest(chemin), 0);

      final a = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await a.ouvrir();
      expect(DepotSqlite.proprietairesPourTest(chemin), 1);

      final b = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await b.ouvrir();
      expect(DepotSqlite.proprietairesPourTest(chemin), 2);

      await a.fermer();
      expect(DepotSqlite.proprietairesPourTest(chemin), 1,
          reason: 'la connexion doit rester ouverte pour b');
      await b.fermer();
      expect(DepotSqlite.proprietairesPourTest(chemin), 0,
          reason: 'au dernier détenteur, la connexion est réellement fermée');
    });

    test('C3 — après fermeture du dernier détenteur, une nouvelle ouverture '
        'repart d\'une base utilisable', () async {
      final chemin = '${dossier.path}/c3.db';
      await _creerBaseV4(chemin);

      final a = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await a.ouvrir();
      await a.ecrireMeta('k', 'v1');
      await a.fermer();
      expect(DepotSqlite.proprietairesPourTest(chemin), 0);

      final b = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await b.ouvrir();
      expect(await b.lireMeta('k'), 'v1');
      await b.ecrireMeta('k', 'v2');
      expect(await b.lireMeta('k'), 'v2');
      await b.fermer();
    });

    test('C4 — un instantané est une connexion RÉELLEMENT distincte de la '
        'base locale', () async {
      final chemin = '${dossier.path}/c4.db';
      final instantane = '${dossier.path}/c4.snap';
      await _creerBaseV4(chemin);
      await _prendreInstantane(chemin, instantane);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      // L'instantané est un AUTRE chemin : le dépôt ne le détient pas.
      expect(DepotSqlite.proprietairesPourTest(instantane), 0);

      // La restauration ouvre l'instantané en lecture seule : cette
      // connexion ne doit pas être comptée comme détenue par le dépôt.
      await depot.restaurerDepuisInstantane(instantane);
      expect(DepotSqlite.proprietairesPourTest(instantane), 0,
          reason: 'une connexion de lecture sur un instantané n\'est pas une '
              'propriété du dépôt et ne doit pas fausser le décompte');

      // Le dépôt fonctionne toujours après la restauration.
      await depot.ecrireMeta('apres', 'ok');
      expect(await depot.lireMeta('apres'), 'ok');
      await depot.fermer();
    });

    test('C5 — deux dépôts qui restaurent en parallèle depuis le MÊME '
        'instantané ne se ferment pas mutuellement', () async {
      final chemin1 = '${dossier.path}/c5a.db';
      final chemin2 = '${dossier.path}/c5b.db';
      final instantane = '${dossier.path}/c5.snap';
      await _creerBaseV4(chemin1);
      await _creerBaseV4(chemin2);
      await _prendreInstantane(chemin1, instantane);

      final a = DepotSqlite(chemin: chemin1, fabrique: databaseFactoryFfi);
      final b = DepotSqlite(chemin: chemin2, fabrique: databaseFactoryFfi);
      await a.ouvrir();
      await b.ouvrir();

      await Future.wait(<Future<void>>[
        a.restaurerDepuisInstantane(instantane),
        b.restaurerDepuisInstantane(instantane),
      ]);

      // Les deux bases restent utilisables : aucune n'a fermé la connexion
      // partagée de l'instantané sous les pieds de l'autre.
      await a.ecrireMeta('x', '1');
      await b.ecrireMeta('x', '2');
      expect(await a.lireMeta('x'), '1');
      expect(await b.lireMeta('x'), '2');

      await a.fermer();
      await b.fermer();
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  // R — refus de servir sur un état partiellement restauré
  // ══════════════════════════════════════════════════════════════════════

  group('R — prévention du fonctionnement sur un état partiellement restauré',
      () {
    test('R1 — état sain : le garde laisse passer', () async {
      final chemin = '${dossier.path}/r1.db';
      await _creerBaseV4(chemin);
      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      expect(await depot.etatRestaurationSuspendu(), isNull);
      await depot.exigerEtatSain(usage: 'test');
      await depot.fermer();
    });

    test('R2 — restauration EN COURS : le garde refuse avec un diagnostic '
        'nommant le protocole de reprise', () async {
      final chemin = '${dossier.path}/r2.db';
      await _creerBaseV4(chemin);
      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      await depot.ecrireMeta('restauration_en_cours', '/data/snap.db');

      expect(await depot.etatRestaurationSuspendu(), '/data/snap.db');
      await expectLater(
        () => depot.exigerEtatSain(usage: 'liste des pronostics'),
        throwsA(isA<StateError>()),
      );
      await depot.fermer();
    });

    test('R3 — le message du refus nomme l\'instantané et la reprise à '
        'exécuter', () async {
      final chemin = '${dossier.path}/r3.db';
      await _creerBaseV4(chemin);
      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.ecrireMeta('restauration_en_cours', '/x/y.db');

      try {
        await depot.exigerEtatSain(usage: 'ouverture');
        fail('le garde aurait dû refuser');
      } on StateError catch (e) {
        final m = e.message.toString();
        expect(m, contains('/x/y.db'));
        expect(m, contains('EN COURS'));
        expect(m, contains('reprendre'));
        expect(m, contains('ouverture'));
      }
      await depot.fermer();
    });

    test('R4 — marqueur VIDE : état considéré sain (protocole terminé)',
        () async {
      final chemin = '${dossier.path}/r4.db';
      await _creerBaseV4(chemin);
      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      // `restaurateur.dart` efface le marqueur en écrivant `''`.
      await depot.ecrireMeta('restauration_en_cours', '');

      expect(await depot.etatRestaurationSuspendu(), isNull);
      await depot.exigerEtatSain();
      await depot.fermer();
    });
  });
}
