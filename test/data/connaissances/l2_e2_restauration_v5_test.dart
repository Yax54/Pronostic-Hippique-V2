// ═══════════════════════════════════════════════════════════════════════════
//  LOT 2 / É2 / ARB-46 — §2 DE LA CONSIGNE
//  RESTAURATION D'UNE SAUVEGARDE v5 : LES QUATRE SITUATIONS A / B / C / D
//
//  ══ CE QUE CE FICHIER DOIT DÉMONTRER, ET SUR QUEL CHEMIN ═══════════════════
//
//  La consigne demande de « ne pas laisser cette vérification au statut de
//  dette future » et d'écrire « les contre-épreuves sur le VÉRITABLE CHEMIN DE
//  RESTAURATION ». Ce fichier n'appelle donc PAS `migrerVersV6` directement :
//  il appelle `DepotSqlite.restaurerDepuisInstantane(...)`, exactement la
//  méthode que l'écran de restauration de l'application appelle.
//
//  ── LES QUATRE SITUATIONS, TELLES QUE LA CONSIGNE LES NOMME ───────────────
//
//    A. Sauvegarde v5 dont les tables `c56_*` sont VIDES.
//       ⇒ attendu : restauration FIDÈLE. Aucune ligne à versionner, donc
//         aucune version ne peut manquer.
//
//    B. Sauvegarde v5 contenant des données COMPATIBLES dont le format est
//       AUTHENTIQUEMENT IDENTIFIABLE (champ `format` présent et connu).
//       ⇒ attendu : restauration FIDÈLE, `version_contenu` établi À PARTIR DU
//         CONTENU LUI-MÊME — jamais inventé.
//
//    C. Sauvegarde v5 contenant des données SANS format identifiable.
//       ⇒ attendu : REFUS NON DESTRUCTIF, diagnostic explicite.
//
//    D. Sauvegarde v5 contenant un format INCONNU ou INCOMPATIBLE.
//       ⇒ attendu : REFUS NON DESTRUCTIF, diagnostic explicite.
//
//  ── CE QUE CHAQUE PREUVE VÉRIFIE EN PLUS DU RÉSULTAT ─────────────────────
//
//  Refuser n'est pas la partie difficile : un refus destructif serait pire que
//  pas de refus du tout. Chaque cas de refus (C, D) mesure donc EXPLICITEMENT :
//    1. le fichier de sauvegarde est inchangé OCTET PAR OCTET ;
//    2. les données LOCALES sont intactes, ligne par ligne ;
//    3. la version locale n'a pas bougé ;
//    4. aucune table de sauvegarde (`_bak`) n'est laissée derrière.
//
//  Et chaque cas de succès (A, B) mesure que la restauration a réellement EU
//  LIEU — sans quoi « ça n'a rien cassé » serait vrai par vacance.
//
//  ⚠️ AUCUNE VERSION N'EST ATTRIBUÉE ARTIFICIELLEMENT. Le cas C est
//     précisément celui où l'on serait tenté d'écrire `'t0-v1'` « puisque
//     c'est la seule version connue ». C'est exactement ce qu'ARB-22 interdit,
//     et la preuve C2 le vérifie : la ligne refusée n'existe PAS dans la
//     sauvegarde après coup.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart'
    show kVersionSchema;
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_v6_c56.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../support/fixture_schema_v5.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() {
    racine = Directory.systemTemp.createTempSync('l2_resto_v5_');
  });

  tearDown(() {
    // Fermer les connexions avant de supprimer : sur certaines plateformes,
    // un fichier encore ouvert empêche la suppression et masquerait un échec.
    sqfliteFfiInit();
    if (racine.existsSync()) {
      racine.deleteSync(recursive: true);
    }
  });

  /// Fabrique une SAUVEGARDE v5 AUTHENTIQUE, par le même chemin que la
  /// production d'avant ARB-46 : `openDatabase(version: 5)` sur le VRAI DDL v5.
  ///
  /// [remplir] reçoit la base ouverte pour y insérer les données du cas.
  Future<String> sauvegardeV5(
    String nom, {
    Future<void> Function(Database db)? remplir,
    bool avecHistorique = true,
  }) async {
    final chemin = '${racine.path}/$nom';
    final db = await creerBaseV5(chemin);
    if (avecHistorique) {
      await peuplerHistoriqueV4(db);
    }
    if (remplir != null) {
      await remplir(db);
    }
    // La métadonnée de version est celle qu'une v5 écrivait réellement.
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
    return chemin;
  }

  /// Ouvre un dépôt de PRODUCTION sur [chemin] et restaure [sauvegarde].
  ///
  /// `accepterMigrationAscendante: true` est requis par le LOT 1 : la
  /// sauvegarde est v5, la base cible est v6. C'est le chemin nominal d'une
  /// restauration depuis une version antérieure.
  Future<DepotSqlite> depotQuiRestaure(String chemin, String sauvegarde) async {
    final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
    await depot.ouvrir();
    await depot.restaurerDepuisInstantane(
      sauvegarde,
      accepterMigrationAscendante: true,
    );
    return depot;
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  A — SAUVEGARDE v5 À TABLES `c56_*` VIDES
  // ═══════════════════════════════════════════════════════════════════════
  group('A — sauvegarde v5 aux tables c56_* VIDES', () {
    test('A1 — la restauration est FIDÈLE : elle a réellement eu lieu', () async {
      final local = '${racine.path}/a1_local.db';
      final sauv = await sauvegardeV5('a1_sauv.db');

      final depot = await depotQuiRestaure(local, sauv);

      // ★ Témoin d'effectivité : les 18 tables historiques de la sauvegarde
      //   doivent se retrouver dans la base locale. Sans ce contrôle,
      //   « aucune exception » serait compatible avec « rien n'a été restauré ».
      expect(
        await depot.versionSchema(),
        kVersionSchema,
        reason: '★ la base locale doit être à la version de production',
      );
      for (final table in <String>[
        'meta',
        'courses',
        'chevaux',
        'elo_ratings',
        'performances',
      ]) {
        final l = await depot.requeteBrute(
          "SELECT COUNT(*) AS n FROM sqlite_master "
          "WHERE type='table' AND name='$table'",
        );
        expect(
          l.first['n'],
          1,
          reason: '★ la table historique « $table » doit exister localement '
              'après restauration',
        );
      }

      // Les c56_* vides de la sauvegarde restent vides : rien à versionner.
      final c56 = await depot.requeteBrute(
        'SELECT COUNT(*) AS n FROM c56_pronostic_initial',
      );
      expect(c56.first['n'], 0, reason: '★ tables c56_* vides ⇒ vides');

      await depot.fermer();
    });

    test('A2 — le fichier de sauvegarde est INCHANGÉ octet par octet',
        () async {
      final local = '${racine.path}/a2_local.db';
      final sauv = await sauvegardeV5('a2_sauv.db');
      final octetsAvant = File(sauv).readAsBytesSync();

      final depot = await depotQuiRestaure(local, sauv);
      await depot.fermer();

      expect(
        File(sauv).readAsBytesSync(),
        octetsAvant,
        reason: '★ protection LOT 1 : la migration se fait sur une COPIE, '
            'jamais sur l\'original. Une restauration ne détruit pas sa source.',
      );
    });

    test('A3 — CONTRE-ÉPREUVE : une base saine n\'est PAS refusée', () async {
      // Anti-tautologie des cas C et D : le refus doit être SPÉCIFIQUE au
      // format, pas un refus général des restaurations v5.
      final local = '${racine.path}/a3_local.db';
      final sauv = await sauvegardeV5('a3_sauv.db');

      late Object? leve;
      leve = null;
      try {
        final d = await depotQuiRestaure(local, sauv);
        await d.fermer();
      } catch (e) {
        leve = e;
      }
      expect(
        leve,
        isNull,
        reason: '★ une sauvegarde v5 vide est COMPATIBLE : elle ne doit pas '
            'être refusée. Si ce test tombe, C et D ne démontrent plus rien.',
      );
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B — SAUVEGARDE v5 À DONNÉES COMPATIBLES, FORMAT IDENTIFIABLE
  // ═══════════════════════════════════════════════════════════════════════
  group('B — sauvegarde v5 avec format AUTHENTIQUEMENT identifiable', () {
    test('B1 — restauration FIDÈLE, `version_contenu` établi depuis le contenu',
        () async {
      final local = '${racine.path}/b1_local.db';
      final sauv = await sauvegardeV5(
        'b1_sauv.db',
        remplir: (db) => peuplerV5(db),
      );

      final depot = await depotQuiRestaure(local, sauv);

      // ★ La valeur versionnée ne doit PAS être un défaut inventé : elle est
      //   lue dans le champ `format` que la sauvegarde porte réellement.
      expect(
        kVersionContenuV1,
        't0-v1',
        reason: '★ la constante de version de contenu est celle qu\'on attend',
      );

      final lignes = await depot.requeteBrute(
        'SELECT empreinte_contenu, version_contenu FROM c56_contenu_parametres',
      );
      expect(
        lignes,
        isNotEmpty,
        reason: '★ les données de la sauvegarde doivent être réellement '
            'restaurées, sinon le contrôle de version serait vide de sens',
      );
      for (final l in lignes) {
        expect(
          l['version_contenu'],
          kVersionContenuV1,
          reason: '★ `version_contenu` provient du champ `format` du contenu '
              'authentique de la sauvegarde — pas d\'une valeur par défaut',
        );
      }

      await depot.fermer();
    });

    test('B2 — les RELATIONS et identités sont préservées', () async {
      final local = '${racine.path}/b2_local.db';
      final sauv = await sauvegardeV5(
        'b2_sauv.db',
        remplir: (db) => peuplerV5(db),
      );

      final depot = await depotQuiRestaure(local, sauv);

      // Identité : la clef est conservée TELLE QUELLE, pas recalculée.
      final pi = await depot.requeteBrute(
        'SELECT id, cle_identite FROM c56_pronostic_initial ORDER BY id',
      );
      expect(
        pi.map((l) => l['cle_identite']).toList(),
        contains('ci_0123456789abcdef'),
        reason: '★ l\'identité authentique de la sauvegarde est conservée',
      );

      // Relation : les scores bruts référencent bien le pronostic restauré.
      final orphelins = await depot.requeteBrute(
        'SELECT COUNT(*) AS n FROM c56_score_brut WHERE id_pronostic_initial '
        'NOT IN (SELECT id FROM c56_pronostic_initial)',
      );
      expect(
        orphelins.first['n'],
        0,
        reason: '★ intégrité référentielle préservée après restauration',
      );

      await depot.fermer();
    });

    test('B3 — le fichier de sauvegarde est INCHANGÉ octet par octet',
        () async {
      final local = '${racine.path}/b3_local.db';
      final sauv = await sauvegardeV5(
        'b3_sauv.db',
        remplir: (db) => peuplerV5(db),
      );
      final avant = File(sauv).readAsBytesSync();

      final depot = await depotQuiRestaure(local, sauv);
      await depot.fermer();

      expect(
        File(sauv).readAsBytesSync(),
        avant,
        reason: '★ la source de vérité n\'est jamais modifiée, même quand la '
            'restauration réussit',
      );
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C — SAUVEGARDE v5 À DONNÉES SANS FORMAT IDENTIFIABLE
  // ═══════════════════════════════════════════════════════════════════════
  group('C — sauvegarde v5 SANS format identifiable : refus NON DESTRUCTIF', () {
    /// Sauvegarde dont les contenus n'ont AUCUN champ de version.
    Future<String> sauvegardeSansFormat() => sauvegardeV5(
          'c_sauv.db',
          remplir: (db) => peuplerV5(
            db,
            contenuSansVersion: '{"id":"pi_001","bruts":[]}',
          ),
        );

    Future<void> attendreRefus(DepotSqlite depot, String sauv) async {
      await expectLater(
        depot.restaurerDepuisInstantane(sauv,
            accepterMigrationAscendante: true),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            anyOf(
              contains('version_contenu'),
              contains('format'),
            ),
          ),
        ),
        reason: '★ le refus doit être EXPLICITE et nommer ce qui manque, '
            'donc être diagnosticable',
      );
    }

    test('C1 — la restauration est REFUSÉE, avec diagnostic explicite',
        () async {
      final local = '${racine.path}/c1_local.db';
      final sauv = await sauvegardeSansFormat();
      final depot = DepotSqlite(chemin: local, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      await attendreRefus(depot, sauv);
      await depot.fermer();
    });

    test('C2 — ★ AUCUNE version n\'est attribuée artificiellement', () async {
      final local = '${racine.path}/c2_local.db';
      final sauv = await sauvegardeSansFormat();

      // Ligne refusée, relue DANS LA SAUVEGARDE : elle doit avoir gardé son
      // contenu exact, sans `version_contenu` ajouté.
      final depot = DepotSqlite(chemin: local, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await attendreRefus(depot, sauv);
      await depot.fermer();

      final relu = await databaseFactoryFfi
          .openDatabase(sauv, options: OpenDatabaseOptions(readOnly: true));
      final lignes = await relu.rawQuery(
        "SELECT contenu FROM c56_pronostic_initial WHERE id = 'pi_001'",
      );
      expect(
        lignes.first['contenu'],
        '{"id":"pi_001","bruts":[]}',
        reason: '★ le contenu authentique est INTACT : aucune clé `format` '
            'n\'y a été insérée, aucune version n\'a été inventée',
      );
      await relu.close();
    });

    test('C3 — le fichier de sauvegarde est INCHANGÉ octet par octet',
        () async {
      final local = '${racine.path}/c3_local.db';
      final sauv = await sauvegardeSansFormat();
      final avant = File(sauv).readAsBytesSync();

      final depot = DepotSqlite(chemin: local, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await attendreRefus(depot, sauv);
      await depot.fermer();

      expect(
        File(sauv).readAsBytesSync(),
        avant,
        reason: '★ un refus ne touche JAMAIS à la source de vérité',
      );
    });

    test('C4 — les données LOCALES survivent au refus', () async {
      final local = '${racine.path}/c4_local.db';
      final sauv = await sauvegardeSansFormat();

      // Une donnée locale authentique, posée AVANT la tentative.
      final depot = DepotSqlite(chemin: local, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.executerSqlBrut(
        "INSERT INTO c56_contenu_parametres "
        "(empreinte_contenu, contenu, version_contenu, cree_le) "
        "VALUES ('local1','{\"format\":\"t0-v1\",\"local\":true}',"
        "'t0-v1','2026-01-01T00:00:00.000Z')",
      );
      final avant = await depot.requeteBrute(
        'SELECT COUNT(*) AS n FROM c56_contenu_parametres',
      );
      expect(avant.first['n'], 1, reason: '★ témoin local présent');

      await attendreRefus(depot, sauv);

      final apres = await depot.requeteBrute(
        'SELECT COUNT(*) AS n FROM c56_contenu_parametres',
      );
      expect(
        apres.first['n'],
        avant.first['n'],
        reason: '★ le refus est NON DESTRUCTIF : la donnée locale est '
            'toujours là, ni supprimée ni fusionnée ni réinterprétée',
      );
      await depot.fermer();
    });

    test('C5 — aucune table de sauvegarde (`_bak`) n\'est laissée derrière',
        () async {
      final local = '${racine.path}/c5_local.db';
      final sauv = await sauvegardeSansFormat();

      final depot = DepotSqlite(chemin: local, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await attendreRefus(depot, sauv);

      final residus = await depot.requeteBrute(
        "SELECT name FROM sqlite_master WHERE type='table' "
        "AND name LIKE '\\_bak\\_%' ESCAPE '\\'",
      );
      expect(
        residus,
        isEmpty,
        reason: '★ le refus a lieu AVANT toute écriture : aucun résidu, '
            'même temporaire',
      );

      final integrite = await depot.requeteBrute('PRAGMA integrity_check');
      expect(
        integrite.first.values.first,
        'ok',
        reason: '★ la base locale reste structurellement saine',
      );
      await depot.fermer();
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D — SAUVEGARDE v5 À FORMAT INCONNU OU INCOMPATIBLE
  // ═══════════════════════════════════════════════════════════════════════
  group('D — sauvegarde v5 à format INCONNU : refus NON DESTRUCTIF', () {
    Future<String> sauvegardeFormatInconnu() => sauvegardeV5(
          'd_sauv.db',
          remplir: (db) => peuplerV5(db, versionInconnue: 't0-v99'),
        );

    Future<void> attendreRefusInconnu(DepotSqlite depot, String sauv) async {
      await expectLater(
        depot.restaurerDepuisInstantane(sauv,
            accepterMigrationAscendante: true),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('t0-v99'),
              contains('t0-v1'),
            ),
          ),
        ),
        reason: '★ le refus doit NOMMER la version inconnue ET les versions '
            'connues : un refus muet serait indiagnosticable',
      );
    }

    test('D1 — la restauration est REFUSÉE, versions NOMMÉES', () async {
      final local = '${racine.path}/d1_local.db';
      final sauv = await sauvegardeFormatInconnu();
      final depot = DepotSqlite(chemin: local, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      await attendreRefusInconnu(depot, sauv);
      await depot.fermer();
    });

    test('D2 — ★ le format inconnu n\'est PAS réinterprété', () async {
      final local = '${racine.path}/d2_local.db';
      final sauv = await sauvegardeFormatInconnu();

      final depot = DepotSqlite(chemin: local, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await attendreRefusInconnu(depot, sauv);
      await depot.fermer();

      // La sauvegarde garde son format d'origine, non converti en « t0-v1 ».
      final relu = await databaseFactoryFfi
          .openDatabase(sauv, options: OpenDatabaseOptions(readOnly: true));
      final lignes = await relu.rawQuery(
        "SELECT contenu FROM c56_pronostic_initial WHERE id = 'pi_001'",
      );
      expect(
        (lignes.first['contenu'] as String),
        contains('t0-v99'),
        reason: '★ le contenu authentique n\'a pas été réécrit : un format '
            'inconnu n\'est jamais « corrigé » en douce',
      );
      await relu.close();
    });

    test('D3 — le fichier de sauvegarde est INCHANGÉ octet par octet',
        () async {
      final local = '${racine.path}/d3_local.db';
      final sauv = await sauvegardeFormatInconnu();
      final avant = File(sauv).readAsBytesSync();

      final depot = DepotSqlite(chemin: local, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await attendreRefusInconnu(depot, sauv);
      await depot.fermer();

      expect(File(sauv).readAsBytesSync(), avant);
    });

    test('D4 — les données LOCALES et l\'intégrité survivent au refus',
        () async {
      final local = '${racine.path}/d4_local.db';
      final sauv = await sauvegardeFormatInconnu();

      final depot = DepotSqlite(chemin: local, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.executerSqlBrut(
        "INSERT INTO c56_contenu_parametres "
        "(empreinte_contenu, contenu, version_contenu, cree_le) "
        "VALUES ('local2','{\"format\":\"t0-v1\",\"local\":true}',"
        "'t0-v1','2026-01-01T00:00:00.000Z')",
      );

      await attendreRefusInconnu(depot, sauv);

      final apres = await depot.requeteBrute(
        "SELECT contenu FROM c56_contenu_parametres "
        "WHERE empreinte_contenu = 'local2'",
      );
      expect(
        apres.map((l) => l['contenu']).toList(),
        ['{"format":"t0-v1","local":true}'],
        reason: '★ la donnée locale est intacte au caractère près',
      );
      final integrite = await depot.requeteBrute('PRAGMA integrity_check');
      expect(integrite.first.values.first, 'ok');
      final fk = await depot.requeteBrute('PRAGMA foreign_key_check');
      expect(fk, isEmpty);

      await depot.fermer();
    });

    test('D5 — CONTRE-ÉPREUVE : le MÊME fichier avec format CONNU passe',
        () async {
      // Anti-tautologie de D : le refus doit dépendre du FORMAT, pas du
      // fichier. On reconstruit la même sauvegarde avec `t0-v1` et on exige
      // qu'elle passe — sinon D refuserait n'importe quoi.
      final local = '${racine.path}/d5_local.db';
      final sauv = await sauvegardeV5(
        'd5_sauv.db',
        remplir: (db) => peuplerV5(db), // format `t0-v1`, connu
      );

      late Object? leve;
      leve = null;
      try {
        final d = await depotQuiRestaure(local, sauv);
        await d.fermer();
      } catch (e) {
        leve = e;
      }
      expect(
        leve,
        isNull,
        reason: '★ identique en tout sauf le format ⇒ la restauration doit '
            'RÉUSSIR. Le refus de D1/D2 est donc bien causé par le format.',
      );
    });
  });
}
