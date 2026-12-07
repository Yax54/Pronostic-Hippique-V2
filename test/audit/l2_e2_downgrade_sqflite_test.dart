// ★ ARB-46 — §3 de la consigne : CARACTÉRISATION DU COMPORTEMENT DE DOWNGRADE
//
//   OBJET DE CE FICHIER — et il faut le dire AVANT les tests, parce que c'est
//   précisément ce que la consigne demande de ne pas confondre :
//
//     « Ne pas confondre un comportement interne possible de sqflite avec un
//       défaut effectivement accessible dans notre application. »
//
//   Ce fichier MESURE, dans cet ordre :
//     1. ce que fait sqflite dans le CHEMIN DE PRODUCTION RÉEL
//        (`DepotSqlite.ouvrir()`, c'est-à-dire exactement l'appel que fait
//        l'application) quand le fichier porte une version SUPÉRIEURE ;
//     2. les CINQ conséquences nommées par la consigne : `PRAGMA user_version`,
//        `meta.version_schema`, le CONTENU des tables, l'INTÉGRITÉ
//        structurelle, et l'ouverture d'une base de version future ;
//     3. après correction, que le refus est bien en place et NON DESTRUCTIF.
//
//   ⚠️ CE QUI N'EST PAS UN DÉFAUT DE PRODUCTION, ET QU'IL NE FAUT PAS
//      REVENDIQUER COMME TEL : que sqflite expose `onDatabaseDowngradeDelete`
//      et ne l'appelle jamais ici. Le dépôt ne le passe nulle part — c'est
//      mesuré par le LOT 1 (§8.8-F1) et re-mesuré ici. Le comportement gênant
//      n'est donc pas « sqflite supprime » mais « sqflite ne dit rien ».
//
//   ⚠️ MESURE DE LA SOURCE, pas supposition : dans
//      `sqflite_common-2.5.6/lib/src/database_mixin.dart`, le bloc
//      `else if (options.version! < oldVersion)` (l.1145) n'exécute
//      `onDowngrade` QUE s'il est non nul ; puis, INCONDITIONNELLEMENT,
//      `if (oldVersion != options.version) await setVersion(options.version!)`
//      (l.1159) réécrit la version. Aucune exception n'est levée si
//      `onDowngrade` est nul. C'est la cause exacte, lue dans la source.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Version FUTURE, celle qu'écrirait une APK plus récente que ce code.
///
/// Elle n'est pas choisie au hasard : elle vaut `kVersionSchema + 1`, donc
/// elle exerce exactement la branche `version < oldVersion` de sqflite.
final int kVersionFuture = kVersionSchema + 1;

/// Lecture de `PRAGMA user_version` — au niveau supérieur, pour être résolue
/// depuis toutes les closures de ce fichier (une fonction locale à `main`
/// n'est pas visible depuis les closures imbriquées).
Future<int> _versionUtilisateur(Database db) async {
  final l = await db.rawQuery('PRAGMA user_version');
  return (l.first.values.first as int?) ?? 0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dossier;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() {
    dossier = Directory.systemTemp.createTempSync('l2_downgrade_');
  });

  tearDown(() {
    if (dossier.existsSync()) {
      dossier.deleteSync(recursive: true);
    }
  });

  /// Construit une base SAINE au schéma courant, puis la fait passer en
  /// version FUTURE comme le ferait une APK plus récente.
  ///
  /// ⚠️ On ne fabrique PAS un fichier à la main : on part d'une base réellement
  ///    produite par `DepotSqlite`, puis on monte sa version. C'est le seul
  ///    moyen d'obtenir une base dont les DONNÉES sont authentiques, ce que la
  ///    consigne exige de préserver.
  Future<String> baseEnVersionFuture({required bool avecDonnees}) async {
    final chemin = '${dossier.path}/pronostic.db';

    final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
    await depot.ouvrir();
    if (avecDonnees) {
      await depot.executerSqlBrut(
        "INSERT INTO c56_contenu_parametres "
        "(empreinte_contenu, contenu, version_contenu, cree_le) "
        "VALUES ('e1','{\"format\":\"t0-v1\",\"w\":126}','t0-v1',"
        "'2026-01-01T00:00:00.000Z')",
      );
    }
    await depot.fermer();

    // Montée vers la version future, par le MÊME registre d'ouverture que la
    // production : si ce chemin ne fonctionnait pas, la fixture serait fausse.
    final montee = await databaseFactoryFfi.openDatabase(
      chemin,
      options: OpenDatabaseOptions(
        version: kVersionFuture,
        onUpgrade: (db, ancienne, nouvelle) async {},
      ),
    );
    expect(
      await _versionUtilisateur(montee),
      kVersionFuture,
      reason: 'la fixture doit réellement porter la version future',
    );
    await montee.close();

    return chemin;
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  D1 — LE COMPORTEMENT NU : ce que sqflite fait SANS `onDowngrade`
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  Ce groupe ne teste PAS le code de production : il isole la CAUSE.
  //  Il est conservé après correctif parce qu'il documente le comportement de
  //  la dépendance, que nous ne maîtrisons pas — et qu'une montée de version
  //  de sqflite pourrait changer. Si un jour ce test échoue, c'est que la
  //  dépendance a changé de politique : il faudra relire la correction.
  group('D1 — comportement de sqflite SANS `onDowngrade` (cause isolée)', () {
    test('D1.a — sans onDowngrade : AUCUNE exception, et la version est RÉÉCRITE',
        () async {
      final chemin = '${dossier.path}/nouveau.db';
      final cree = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionFuture,
          onCreate: (db, v) async {
            await db.execute('CREATE TABLE t (x INTEGER)');
          },
        ),
      );
      await cree.close();

      // Réouverture en version PLUS BASSE, sans `onDowngrade` : c'est
      // exactement le contrat que le dépôt de production passait avant
      // correction.
      late Object? leve;
      // `late` est initialisé explicitement à null : sans affectation, la
      // LECTURE lèverait `LateInitializationError` et masquerait justement le
      // cas mesuré (aucune exception levée par sqflite).
      leve = null;
      try {
        final bas = await databaseFactoryFfi.openDatabase(
          chemin,
          options: OpenDatabaseOptions(version: kVersionSchema),
        );
        await bas.close();
      } catch (e) {
        leve = e;
      }

      expect(
        leve,
        isNull,
        reason: '★ MESURÉ : sans `onDowngrade`, sqflite ne lève RIEN. '
            'Si ce test casse, la dépendance a changé : relire la correction.',
      );

      final relu = await databaseFactoryFfi.openDatabase(chemin);
      expect(
        await _versionUtilisateur(relu),
        kVersionSchema,
        reason: '★ MESURÉ : la version a été RÉÉCRITE silencieusement '
            '($kVersionFuture -> $kVersionSchema).',
      );
      await relu.close();
    });

    test('D1.b — avec un `onDowngrade` qui LÈVE : exception propagée, '
        'version INCHANGÉE, table INTACTE', () async {
      final chemin = '${dossier.path}/protege.db';
      final cree = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionFuture,
          onCreate: (db, v) async {
            await db.execute('CREATE TABLE t (x INTEGER)');
            await db.insert('t', {'x': 42});
          },
        ),
      );
      await cree.close();

      await expectLater(
        databaseFactoryFfi.openDatabase(
          chemin,
          options: OpenDatabaseOptions(
            version: kVersionSchema,
            onDowngrade: (db, ancienne, nouvelle) async {
              throw StateError('refus de downgrade (sonde)');
            },
          ),
        ),
        throwsA(isA<StateError>()),
      );

      final relu = await databaseFactoryFfi.openDatabase(chemin);
      expect(
        await _versionUtilisateur(relu),
        kVersionFuture,
        reason: '★ MESURÉ : un `onDowngrade` qui lève laisse la version '
            'INTACTE — c\'est la transaction de sqflite qui annule `setVersion`.',
      );
      expect(
        (await relu.rawQuery('SELECT x FROM t')).first['x'],
        42,
        reason: '★ MESURÉ : la donnée est intacte après refus.',
      );
      await relu.close();
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D2 — LE CHEMIN DE PRODUCTION RÉEL : `DepotSqlite.ouvrir()`
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  Ces preuves sont celles qui COMPTENT : elles n'ouvrent pas une base à la
  //  main, elles appellent exactement la méthode que l'application appelle au
  //  démarrage. Les cinq conséquences nommées par la consigne sont mesurées
  //  une par une, dans l'ordre où elle les énumère.
  group('D2 — chemin de production : `DepotSqlite.ouvrir()` sur base future', () {
    test('D2.a — l\'ouverture est REFUSÉE (elle ne passait pas inaperçue)',
        () async {
      final chemin = await baseEnVersionFuture(avecDonnees: true);

      await expectLater(
        DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi).ouvrir(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('v$kVersionFuture'),
              contains('v$kVersionSchema'),
            ),
          ),
        ),
        reason: '★ MESURÉ : le refus est explicite et NOMME les deux versions, '
            'donc il est diagnosticable.',
      );
    });

    test('D2.b — `PRAGMA user_version` n\'est PAS réécrit', () async {
      final chemin = await baseEnVersionFuture(avecDonnees: false);

      await expectLater(
        DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi).ouvrir(),
        throwsA(isA<StateError>()),
      );

      final relu = await databaseFactoryFfi.openDatabase(chemin);
      expect(
        await _versionUtilisateur(relu),
        kVersionFuture,
        reason: '★ MESURÉ : la version reste celle du fichier. Avant correctif, '
            'elle était réécrite à $kVersionSchema.',
      );
      await relu.close();
    });

    test('D2.c — `meta.version_schema` reste cohérent avec le fichier',
        () async {
      final chemin = await baseEnVersionFuture(avecDonnees: false);

      await expectLater(
        DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi).ouvrir(),
        throwsA(isA<StateError>()),
      );

      final relu = await databaseFactoryFfi.openDatabase(chemin);
      final lignes = await relu.rawQuery(
        "SELECT valeur FROM meta WHERE cle = 'version_schema'",
      );
      // `meta.version_schema` valait 6 (écrit lors de la création) tandis que
      // le fichier a été monté en 7. Ce qui importe ici : la métadonnée n'a
      // PAS été modifiée par la tentative refusée.
      expect(
        lignes.first['valeur'],
        '$kVersionSchema',
        reason: '★ MESURÉ : `meta.version_schema` n\'est pas réécrit par la '
            'tentative d\'ouverture refusée.',
      );
      await relu.close();
    });

    test('D2.d — le CONTENU des tables est intact, ligne par ligne', () async {
      final chemin = await baseEnVersionFuture(avecDonnees: true);

      // Empreinte AVANT la tentative.
      final avant = await databaseFactoryFfi.openDatabase(chemin);
      final avantLignes =
          await avant.rawQuery('SELECT * FROM c56_contenu_parametres');
      expect(avantLignes, hasLength(1));
      await avant.close();

      await expectLater(
        DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi).ouvrir(),
        throwsA(isA<StateError>()),
      );

      final apres = await databaseFactoryFfi.openDatabase(chemin);
      final apresLignes =
          await apres.rawQuery('SELECT * FROM c56_contenu_parametres');
      expect(
        apresLignes,
        avantLignes,
        reason: '★ MESURÉ : aucune ligne perdue, aucune ligne réécrite, aucune '
            'ligne fusionnée. Le refus est NON DESTRUCTIF.',
      );
      await apres.close();
    });

    test('D2.e — l\'INTÉGRITÉ structurelle est intacte après refus', () async {
      final chemin = await baseEnVersionFuture(avecDonnees: true);

      await expectLater(
        DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi).ouvrir(),
        throwsA(isA<StateError>()),
      );

      final relu = await databaseFactoryFfi.openDatabase(chemin);
      final integrite = await relu.rawQuery('PRAGMA integrity_check');
      expect(
        integrite.first.values.first,
        'ok',
        reason: '★ MESURÉ : la base reste structurellement saine.',
      );
      final fk = await relu.rawQuery('PRAGMA foreign_key_check');
      expect(fk, isEmpty, reason: '★ MESURÉ : aucune référence orpheline.');
      await relu.close();
    });

    test('D2.f — CONTRE-ÉPREUVE : une base de la version courante s\'ouvre '
        'normalement', () async {
      // Anti-tautologie : le refus ne doit pas être un refus GÉNÉRAL. Une base
      // à la version courante — cas normal de toute installation à jour —
      // doit s'ouvrir sans rien lever. Si ce test tombait, D2.a à D2.e
      // passeraient en ne démontrant rien.
      final chemin = '${dossier.path}/courante.db';
      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      expect(await depot.versionSchema(), kVersionSchema);
      await depot.fermer();

      final reouverture =
          DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await reouverture.ouvrir();
      expect(await reouverture.versionSchema(), kVersionSchema);
      await reouverture.fermer();
    });
  });
}
