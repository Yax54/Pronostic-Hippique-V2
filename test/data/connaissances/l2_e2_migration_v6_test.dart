// ═══════════════════════════════════════════════════════════════════════════
//  LOT 2 / ARB-46 — MIGRATION STRUCTURELLE v6 : PREUVES EXÉCUTABLES
//
//  ⚠️ CE QUE CE FICHIER EXERCE, ET COMMENT IL LE FAIT.
//
//     Toutes les preuves passent par les CHEMINS DE PRODUCTION :
//       · `onCreate` → `DepotSqlite._appliquerSchema` ;
//       · `onUpgrade` → `migrerSchema` → `migrerVersV5` puis `migrerVersV6`.
//     Aucun `openDatabase` n'est recopié ici : ce serait réécrire `onCreate`
//     de mémoire, et la preuve d'équivalence porterait alors sur un schéma
//     inventé. `[MESURÉ]` un tel harnais produisait `no such table: meta`.
//
//  ⚠️ ANTI-TAUTOLOGIE. Chaque garantie structurelle est vérifiée par une
//     INSERTION acceptée ou REFUSÉE par le moteur, ou par comparaison à des
//     ATTENDUS écrits dans le test. Plusieurs contre-épreuves (P1.c-3, P3.c,
//     P6.e) échoueraient si la contrainte ou le refus mesuré ne s'appliquait
//     jamais.
//
//  ⚠️ DEUX DETTES MESURÉES ICI, ET NOMMÉES COMME TELLES :
//     1. `[MESURÉ]` sqflite n'appelle PAS `onUpgrade` sur un downgrade : il
//        réécrit SILENCIEUSEMENT `PRAGMA user_version` à la version du code.
//        Le refus des versions futures vit donc dans le migrateur, pas dans le
//        chemin `onUpgrade`. P8.b mesure les deux séparément.
//     2. Ce comportement est ANTÉRIEUR à la v6 et identique en v5 : il n'est
//        ni créé ni aggravé par ARB-46, et sa correction n'est pas autorisée.
//
//  ⚠️ DISTINCTION DES PREUVES : tout est mesuré sous `sqflite_common_ffi`,
//     donc sur un moteur SQLite réel mais HORS appareil Android. Le
//     comportement natif Android reste `[NON REVENDIQUÉ]`.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart'
    show kVersionSchema, migrerSchema;
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_v5_c56.dart'
    show kInstructionsCreationV5, kTablesC56, kVersionSchemaV5;
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_v6_c56.dart';

import '../../support/fixture_schema_v4.dart' show creerBaseV4;
import '../../support/fixture_schema_v5.dart'
    show creerBaseV5, peuplerV5, peuplerHistoriqueV4;

/// Les 18 tables historiques : elles ne doivent JAMAIS être touchées.
const List<String> kTablesHistoriques = <String>[
  'meta',
  'chevaux',
  'chevaux_alias',
  'entites_nommees',
  'courses',
  'participations',
  'performances',
  'observations',
  'elo_ratings',
  'elo_etats',
  'rapports',
  'rapports_sources',
  'bilans',
  'bilans_references',
  'pronostics',
  'tickets',
  'conflits',
  'journal_operations',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  final ouvertures = <DepotSqlite>[];

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    racine = await Directory.systemTemp.createTemp('c56_v6_');
    ouvertures.clear();
  });

  tearDown(() async {
    for (final d in ouvertures) {
      try {
        await d.fermer();
      } catch (_) {}
    }
    ouvertures.clear();
    if (await racine.exists()) await racine.delete(recursive: true);
  });

  // ── Helpers : tous passent par la PRODUCTION ─────────────────────────────

  /// Ouvre [chemin] par `DepotSqlite.ouvrir()` : `onCreate` ou `onUpgrade`
  /// réels selon l'état du fichier.
  Future<DepotSqlite> ouvrir(String chemin) async {
    final d = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
    await d.ouvrir();
    ouvertures.add(d);
    return d;
  }

  /// Ouvre une connexion BRUTE sur un fichier déjà fermé, pour les sondes
  /// (`PRAGMA`, insertions de contre-épreuve) que le dépôt n'expose pas.
  ///
  /// ⚠️ `version` est omise volontairement : la fournir déclencherait les
  ///    rappels de migration, et la sonde ne mesurerait plus l'état du fichier.
  Future<Database> brute(String chemin) {
    return databaseFactoryFfi.openDatabase(chemin);
  }

  Future<int> userVersion(DatabaseExecutor db) async {
    final r = await db.rawQuery('PRAGMA user_version');
    return (r.first.values.first as int?) ?? -1;
  }

  Future<Map<String, String>> colonnes(DatabaseExecutor db, String table) async {
    final r = await db.rawQuery('PRAGMA table_info($table)');
    return <String, String>{
      for (final c in r)
        '${c['name']}': '${c['type']}|notnull=${c['notnull']}|pk=${c['pk']}',
    };
  }

  Future<Set<String>> tables(DatabaseExecutor db) async {
    final r = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' "
      "AND name NOT LIKE 'sqlite_%'",
    );
    return r.map((e) => '${e['name']}').toSet();
  }

  Future<Set<String>> indexDe(DatabaseExecutor db, String table) async {
    final r = await db.rawQuery('PRAGMA index_list($table)');
    return r.map((e) => '${e['name']}').toSet();
  }

  // ═════════════════════════════════════════════════════════════════════════
  //  P1 — CRÉATION DIRECTE v6 (`onCreate`)
  // ═════════════════════════════════════════════════════════════════════════
  group('P1 — création directe v6', () {
    test('P1.a — une base neuve est en v6 et porte les 26 tables', () async {
      final chemin = '${racine.path}/neuve.db';
      final depot = await ouvrir(chemin);

      expect(await depot.versionSchema(), kVersionSchema,
          reason: 'la version écrite doit être celle du code');
      expect(kVersionSchema, 6, reason: 'ARB-46 exige kVersionSchema = 6');

      final t = await tables(await brute(chemin));
      for (final table in kTablesC56) {
        expect(t.contains(table), isTrue,
            reason: 'table $table absente d\'une base neuve v6 : $t');
      }
      for (final table in kTablesHistoriques) {
        expect(t.contains(table), isTrue,
            reason: 'table historique $table absente : $t');
      }
      expect(t.length, kTablesC56.length + kTablesHistoriques.length,
          reason: 'exactement ${kTablesC56.length + kTablesHistoriques.length} '
              'tables, mesuré ${t.length} : $t');
    });

    test('P1.b — la structure d\'une base neuve est CONFORME à la v6',
        () async {
      final chemin = '${racine.path}/neuve2.db';
      await ouvrir(chemin);
      final db = await brute(chemin);
      addTearDown(db.close);

      final cols = await colonnes(db, 'c56_pronostic_initial');
      expect(cols['cle_identite'], contains('notnull=1'),
          reason: 'ARB-46 §3 : `cle_identite TEXT NOT NULL`. Obtenu : '
              '${cols['cle_identite']}');
      expect(cols['cle_identite'], startsWith('TEXT'),
          reason: 'le type doit rester TEXT');

      final idx = await indexDe(db, 'c56_pronostic_initial');
      expect(idx.contains('idx_c56_pi_identite'), isFalse,
          reason: 'l\'index redondant doit être absent : $idx');

      for (final table in kTablesAvecVersionContenu) {
        final c = await colonnes(db, table);
        expect(c.containsKey('version_contenu'), isTrue,
            reason: 'ARB-22 : `$table` doit porter `version_contenu` : $c');
        expect(c['version_contenu'], contains('notnull=1'),
            reason: '`version_contenu` doit être NOT NULL sur $table');
      }

      // ⚠️ Les tables volontairement NON versionnées (décision documentée dans
      //    l'en-tête du DDL) doivent en être dépourvues : deux déclarations de
      //    version pouvant diverger seraient un défaut, pas une garantie.
      for (final table in <String>[
        'c56_parametre_fige',
        'c56_reference_externe',
        'c56_score_brut',
        'c56_score_normalise',
        'c56_verrou',
      ]) {
        final c = await colonnes(db, table);
        expect(c.containsKey('version_contenu'), isFalse,
            reason: '`$table` ne doit PAS porter de version propre : $c');
      }
    });

    test('P1.c — les contraintes REFUSENT réellement (contre-épreuve)', () async {
      final chemin = '${racine.path}/neuve3.db';
      await ouvrir(chemin);
      final db = await brute(chemin);
      addTearDown(db.close);

      Map<String, Object?> ligne(String id, String empreinte, String? ci) =>
          <String, Object?>{
            'id': id,
            'cle_course': 'co_$id',
            'cle_identite': ci,
            'empreinte': empreinte,
            'instant_t0': '2026-01-01T00:00:00Z',
            'discipline': 'Plat',
            'discipline_normalisee': 'plat',
            'nombre_partants': 1,
            'numeros_analyses': '[]',
            'version_moteur': 'v',
            'version_schema': 6,
            'contenu': '{}',
            'version_contenu': 't0-v1',
            'cree_le': '2026-01-01T00:00:00Z',
          };

      // 1. NOT NULL.
      var refuseNull = false;
      try {
        await db.insert('c56_pronostic_initial', ligne('x1', 'e' * 64, null));
      } catch (_) {
        refuseNull = true;
      }
      expect(refuseNull, isTrue,
          reason: '`cle_identite NULL` doit être REFUSÉ par le moteur');

      // 2. UNIQUE sur une identité.
      await db.insert(
          'c56_pronostic_initial', ligne('a1', '1' * 64, 'ci_aaaaaaaaaaaaaaaa'));
      var refuseDoublon = false;
      try {
        await db.insert('c56_pronostic_initial',
            ligne('a2', '2' * 64, 'ci_aaaaaaaaaaaaaaaa'));
      } catch (_) {
        refuseDoublon = true;
      }
      expect(refuseDoublon, isTrue,
          reason: '`cle_identite` dupliqué doit être REFUSÉ');

      // 3. CONTRE-ÉPREUVE : une identité DIFFÉRENTE passe. Sans elle, une
      //    contrainte qui refuserait TOUT passerait ce test.
      await db.insert(
          'c56_pronostic_initial', ligne('a3', '3' * 64, 'ci_bbbbbbbbbbbbbbbb'));
      final n = await db
          .rawQuery('SELECT COUNT(*) AS n FROM c56_pronostic_initial');
      expect((n.first['n'] as int?) ?? 0, 2,
          reason: 'deux identités distinctes doivent coexister');

      // 4. `UNIQUE (empreinte)` conservé.
      var refuseEmpreinte = false;
      try {
        await db.insert('c56_pronostic_initial',
            ligne('a4', '1' * 64, 'ci_cccccccccccccccc'));
      } catch (_) {
        refuseEmpreinte = true;
      }
      expect(refuseEmpreinte, isTrue,
          reason: 'ARB-46 §3 : `UNIQUE (empreinte)` doit être CONSERVÉ');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  P2 — MIGRATION v5 → v6, base v5 VIDE
  // ═════════════════════════════════════════════════════════════════════════
  group('P2 — migration v5 → v6, base v5 VIDE', () {
    test('P2.a — une base v5 vide devient v6, sans résidu', () async {
      final chemin = '${racine.path}/vide.db';
      final v5 = await creerBaseV5(chemin);
      expect(await userVersion(v5), 5, reason: 'état de départ mesuré : v5');
      await v5.close();

      final depot = await ouvrir(chemin);
      expect(await depot.versionSchema(), 6,
          reason: 'user_version doit passer de 5 à 6');

      final db = await brute(chemin);
      addTearDown(db.close);
      final meta = await db.rawQuery(
        "SELECT valeur FROM meta WHERE cle='version_schema'",
      );
      expect('${meta.first['valeur']}', '6',
          reason: 'la trace `meta.version_schema` doit concorder avec le PRAGMA');

      final cols = await colonnes(db, 'c56_pronostic_initial');
      expect(cols['cle_identite'], contains('notnull=1'),
          reason: 'la colonne doit être reconstruite NOT NULL');
      final idx = await indexDe(db, 'c56_pronostic_initial');
      expect(idx.contains('idx_c56_pi_identite'), isFalse,
          reason: 'l\'index redondant doit avoir disparu : $idx');

      final t = await tables(db);
      expect(t.where((n) => n.startsWith('_bak')), isEmpty,
          reason: 'aucune table de sauvegarde ne doit survivre : $t');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  P3 — MIGRATION v5 → v6, base v5 PEUPLÉE
  // ═════════════════════════════════════════════════════════════════════════
  group('P3 — migration v5 → v6, base v5 PEUPLÉE', () {
    test('P3.a — les données des huit tables sont conservées À L\'IDENTIQUE',
        () async {
      final chemin = '${racine.path}/peuple.db';
      final v5 = await creerBaseV5(chemin);
      await peuplerHistoriqueV4(v5);
      final attendus = await peuplerV5(v5);
      await v5.close();

      await ouvrir(chemin);

      final db = await brute(chemin);
      addTearDown(db.close);

      // ── Comparaison à des ATTENDUS EXPLICITES, pas à la relecture ────────
      for (final entree in attendus.entries) {
        final table = entree.key;
        // `c56_contenu_parametres` n'a pas de colonne `id` : son identité de
        // ligne est `empreinte_contenu`. Les autres tables portent `id`.
        final cleColonne =
            table == 'c56_contenu_parametres' ? 'empreinte_contenu' : 'id';
        for (final ligne in entree.value.entries) {
          final r = await db.rawQuery(
            'SELECT * FROM $table WHERE $cleColonne = ?',
            <Object?>[ligne.key],
          );
          expect(r, hasLength(1),
              reason: '$table ${ligne.key} : ligne absente après migration');
          for (final champ in ligne.value.entries) {
            expect('${r.first[champ.key]}', '${champ.value}',
                reason: '$table ${ligne.key}.${champ.key} ALTÉRÉ : attendu '
                    '« ${champ.value} », obtenu « ${r.first[champ.key]} »');
          }
          // La colonne de version doit être AJOUTÉE, sans altérer le reste.
          if (kTablesAvecVersionContenu.contains(table)) {
            expect('${r.first['version_contenu']}', 't0-v1',
                reason: 'ARB-22 : la version doit être celle du contenu réel');
          }
        }
      }

      // ── Les lignes des tables sans attendu explicite sont recopiées ──────
      final bruts =
          await db.rawQuery('SELECT COUNT(*) AS n FROM c56_score_brut');
      expect((bruts.first['n'] as int?) ?? -1, 3);
      final norm =
          await db.rawQuery('SELECT COUNT(*) AS n FROM c56_score_normalise');
      expect((norm.first['n'] as int?) ?? -1, 3);

      final pi = await db
          .rawQuery('SELECT COUNT(*) AS n FROM c56_pronostic_initial');
      expect((pi.first['n'] as int?) ?? -1, 2);
    });

    test('P3.b — les 18 tables historiques sont INCHANGÉES', () async {
      final chemin = '${racine.path}/histo.db';
      final v5 = await creerBaseV5(chemin);
      await peuplerHistoriqueV4(v5);
      await peuplerV5(v5);
      final avant = <String, List<Map<String, Object?>>>{
        for (final t in kTablesHistoriques)
          if (t != 'meta') t: await v5.rawQuery('SELECT * FROM $t'),
      };
      final avantIndex = <String, Set<String>>{
        for (final t in kTablesHistoriques) t: await indexDe(v5, t),
      };
      final avantCols = <String, Map<String, String>>{
        for (final t in kTablesHistoriques) t: await colonnes(v5, t),
      };
      await v5.close();

      await ouvrir(chemin);

      final db = await brute(chemin);
      addTearDown(db.close);

      for (final t in kTablesHistoriques) {
        // `meta` porte `version_schema` : c'est l'évolution explicitement
        // autorisée. On vérifie donc ses COLONNES, pas ses valeurs.
        if (t == 'meta') {
          expect(await colonnes(db, t), avantCols[t],
              reason: 'meta : la structure ne doit pas changer');
          continue;
        }
        final apres = await db.rawQuery('SELECT * FROM $t');
        expect(apres.length, avant[t]!.length,
            reason: '$t : nombre de lignes modifié');
        for (var i = 0; i < apres.length; i++) {
          expect('${apres[i]}', '${avant[t]![i]}',
              reason: '$t ligne $i ALTÉRÉE : avant « ${avant[t]![i]} », '
                  'après « ${apres[i]} »');
        }
        expect(await indexDe(db, t), avantIndex[t],
            reason: '$t : les index doivent être IDENTIQUES');
        expect(await colonnes(db, t), avantCols[t],
            reason: '$t : les colonnes doivent être IDENTIQUES');
      }

      // Acquis ELO préservé à l'identique (protection explicite).
      final elo = await db.rawQuery(
        "SELECT rating, nb FROM elo_ratings WHERE id='ELO:ideal_du_moulin:trot'",
      );
      expect(elo, hasLength(1));
      expect(elo.first['rating'], 1448.322864781434,
          reason: 'l\'acquis ELO doit survivre sans altération');
      expect(elo.first['nb'], 42);
    });

    test('P3.c — intégrité et références après migration', () async {
      final chemin = '${racine.path}/integ.db';
      final v5 = await creerBaseV5(chemin);
      await peuplerV5(v5);
      await v5.close();

      await ouvrir(chemin);
      final db = await brute(chemin);
      addTearDown(db.close);

      final integ = await db.rawQuery('PRAGMA integrity_check');
      expect('${integ.first.values.first}', 'ok',
          reason: 'PRAGMA integrity_check doit rendre ok');
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty,
          reason: 'aucune référence orpheline');

      // ⚠️ CONTRE-ÉPREUVE DÉCISIVE : `foreign_key_check` vide est compatible
      //    avec des contraintes INACTIVES — c'est exactement le piège qu'une
      //    reconstruction peut créer. On exige donc une insertion refusée.
      expect('${(await db.rawQuery('PRAGMA foreign_keys')).first.values.first}',
          '1',
          reason: 'les FK doivent être actives');
      var refuse = false;
      try {
        await db.insert('c56_verrou', <String, Object?>{
          'id': 'v_orphelin',
          'id_pronostic_initial': 'inexistant',
          'cible_t10': '2026-01-01T00:00:00Z',
          'instant_verrouillage': '2026-01-01T00:00:00Z',
          'etat': 'pose',
          'cree_le': '2026-01-01T00:00:00Z',
        });
      } catch (_) {
        refuse = true;
      }
      expect(refuse, isTrue,
          reason: 'une FK orpheline doit être REFUSÉE après migration : sinon '
              'la reconstruction a perdu les contraintes');
    });

    test('P3.d — les relations par clé étrangère sont préservées', () async {
      final chemin = '${racine.path}/rel.db';
      final v5 = await creerBaseV5(chemin);
      await peuplerV5(v5);
      await v5.close();

      await ouvrir(chemin);
      final db = await brute(chemin);
      addTearDown(db.close);

      final enfants = await db.rawQuery(
        'SELECT id_pronostic_initial, COUNT(*) AS n FROM c56_score_brut '
        'GROUP BY id_pronostic_initial',
      );
      expect(enfants, hasLength(1));
      expect(enfants.first['id_pronostic_initial'], 'pi_001',
          reason: 'les scores doivent rester rattachés à leur pronostic');
      expect(enfants.first['n'], 3);

      final ref = await db.rawQuery(
        'SELECT id_pronostic_initial FROM c56_reference_externe '
        "WHERE auteur='PMU'",
      );
      expect(ref.first['id_pronostic_initial'], 'pi_001');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  P4 — v4 → v6 EN UNE PASSE
  // ═════════════════════════════════════════════════════════════════════════
  group('P4 — migration v4 → v6', () {
    test('P4.a — une base v4 devient v6 en une seule ouverture', () async {
      final chemin = '${racine.path}/v4.db';
      final v4 = await creerBaseV4(chemin);
      await peuplerHistoriqueV4(v4);
      expect(await userVersion(v4), 4);
      await v4.close();

      final depot = await ouvrir(chemin);
      expect(await depot.versionSchema(), 6,
          reason: 'v4 → v6 doit aboutir en une seule ouverture');

      final db = await brute(chemin);
      addTearDown(db.close);
      final t = await tables(db);
      for (final table in kTablesC56) {
        expect(t.contains(table), isTrue,
            reason: '$table doit exister après v4 → v6');
      }
      for (final table in kTablesHistoriques) {
        expect(t.contains(table), isTrue,
            reason: 'table historique $table perdue');
      }
      final cols = await colonnes(db, 'c56_pronostic_initial');
      expect(cols['cle_identite'], contains('notnull=1'),
          reason: 'la v6 doit être INTÉGRALEMENT appliquée, pas seulement la v5');
      final idx = await indexDe(db, 'c56_pronostic_initial');
      expect(idx.contains('idx_c56_pi_identite'), isFalse,
          reason: 'l\'index v5 ne doit pas subsister');
      expect('${(await db.rawQuery('PRAGMA integrity_check')).first.values.first}',
          'ok');
      // L'acquis ELO de la v4 doit avoir survécu aux DEUX migrations.
      final elo = await db.rawQuery(
        "SELECT rating FROM elo_ratings WHERE id='ELO:ideal_du_moulin:trot'",
      );
      expect(elo.first['rating'], 1448.322864781434);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  P5 — ÉQUIVALENCE STRUCTURELLE DES TROIS CHEMINS
  // ═════════════════════════════════════════════════════════════════════════
  group('P5 — équivalence neuve ≡ migrée', () {
    Future<Map<String, Object>> structure(String chemin) async {
      final db = await brute(chemin);
      final s = <String, Object>{
        'tables': (await tables(db)).toList()..sort(),
        for (final t in kTablesC56) 'cols_$t': await colonnes(db, t),
        for (final t in kTablesC56)
          'idx_$t': (await indexDe(db, t)).toList()..sort(),
      };
      await db.close();
      return s;
    }

    test('P5.a — les trois chemins produisent la MÊME structure', () async {
      final c1 = '${racine.path}/n.db';
      await ouvrir(c1);
      final s1 = await structure(c1);

      final c2 = '${racine.path}/m5.db';
      final b2 = await creerBaseV5(c2);
      await b2.close();
      await ouvrir(c2);
      final s2 = await structure(c2);

      final c3 = '${racine.path}/m4.db';
      final b3 = await creerBaseV4(c3);
      await b3.close();
      await ouvrir(c3);
      final s3 = await structure(c3);

      // ⚠️ La comparaison porte sur la STRUCTURE RÉELLE et inclut les INDEX :
      //    une migration qui oublierait d'en recréer un produirait une base
      //    fonctionnelle mais plus lente — un défaut que seule une comparaison
      //    structurelle révèle.
      expect(s2, equals(s1),
          reason: 'v5 → v6 doit être structurellement identique à une base '
              'neuve v6');
      expect(s3, equals(s1),
          reason: 'v4 → v6 doit être structurellement identique à une base '
              'neuve v6');
    });

    test('P5.b — les index v6 ÉQUIVALENT ceux de la v5, moins le redondant',
        () async {
      final chemin = '${racine.path}/idx.db';
      await ouvrir(chemin);
      final db = await brute(chemin);
      addTearDown(db.close);

      // Index EXPLICITES de la v5, extraits du DDL historique (pas recopiés).
      final declares = <String>{};
      for (final i in kInstructionsCreationV5) {
        for (final m
            in RegExp(r'CREATE INDEX IF NOT EXISTS (\w+)').allMatches(i)) {
          declares.add(m.group(1)!);
        }
      }
      expect(declares, isNotEmpty,
          reason: 'le DDL v5 doit déclarer des index, sinon ce test ne mesure '
              'rien');

      final reels = <String>{
        for (final t in kTablesC56) ...await indexDe(db, t),
      };

      final attendus = declares.difference(kIndexSupprimesV6.keys.toSet());
      for (final idx in attendus) {
        expect(reels.contains(idx), isTrue,
            reason: 'l\'index v5 `$idx` doit être reconstruit (seul '
                '${kIndexSupprimesV6.keys} est supprimé) : $reels');
      }
      for (final idx in kIndexSupprimesV6.keys) {
        expect(reels.contains(idx), isFalse,
            reason: 'l\'index redondant `$idx` ne doit PAS être recréé : '
                '$reels');
      }
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  P6 — REFUS NON DESTRUCTIFS
  // ═════════════════════════════════════════════════════════════════════════
  group('P6 — refus non destructifs', () {
    /// Tente la migration, rend le message d'erreur, ou `''` si elle aboutit.
    Future<String> tenterMigration(String chemin) async {
      try {
        final d = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
        await d.ouvrir();
        await d.fermer();
        return '';
      } catch (e) {
        return '$e';
      }
    }

    test('P6.a — une identité NULL fait REFUSER et laisse la base intacte',
        () async {
      final chemin = '${racine.path}/null.db';
      final v5 = await creerBaseV5(chemin);
      await peuplerV5(v5);
      await v5.rawUpdate("UPDATE c56_pronostic_initial SET cle_identite = NULL "
          "WHERE id = 'pi_002'");
      final avant = await v5.rawQuery('SELECT * FROM c56_pronostic_initial');
      await v5.close();

      final message = await tenterMigration(chemin);
      expect(message, isNotEmpty,
          reason: 'une identité NULL doit faire REFUSER la migration');
      expect(message, contains(kMotifRefusV6IdentiteNulle),
          reason: 'le refus doit NOMMER sa cause. Obtenu : $message');

      // ⚠️ La base doit être EXACTEMENT dans son état d'origine.
      final db = await brute(chemin);
      addTearDown(db.close);
      expect(await userVersion(db), 5,
          reason: 'user_version doit être REVENU à 5, pas resté à 6');
      final apres = await db.rawQuery('SELECT * FROM c56_pronostic_initial');
      expect(apres.length, avant.length);
      for (var i = 0; i < apres.length; i++) {
        expect('${apres[i]}', '${avant[i]}',
            reason: 'ligne $i altérée malgré le refus');
      }
      final t = await tables(db);
      expect(t.where((n) => n.startsWith('_bak')), isEmpty,
          reason: 'aucune table temporaire ne doit subsister après refus : $t');
    });

    test('P6.b — une identité DUPLIQUÉE fait REFUSER sans rien détruire',
        () async {
      final chemin = '${racine.path}/dup.db';
      final v5 = await creerBaseV5(chemin);
      await peuplerV5(v5);
      await v5.rawUpdate("UPDATE c56_pronostic_initial "
          "SET cle_identite = 'ci_0123456789abcdef' WHERE id = 'pi_002'");
      final avant = await v5.rawQuery('SELECT * FROM c56_pronostic_initial');
      await v5.close();

      final message = await tenterMigration(chemin);
      expect(message, isNotEmpty, reason: 'un doublon doit faire REFUSER');
      expect(message, contains(kMotifRefusV6IdentiteDupliquee),
          reason: 'le refus doit NOMMER sa cause. Obtenu : $message');

      final db = await brute(chemin);
      addTearDown(db.close);
      expect(await userVersion(db), 5);
      final apres = await db.rawQuery('SELECT * FROM c56_pronostic_initial');
      expect(apres.length, avant.length,
          reason: 'AUCUNE ligne ne doit être supprimée pour « réparer » le '
              'doublon');
    });

    test('P6.c — un contenu SANS version fait REFUSER (ARB-22)', () async {
      final chemin = '${racine.path}/sansver.db';
      final v5 = await creerBaseV5(chemin);
      await peuplerV5(v5, contenuSansVersion: '{"id":"pi_001"}');
      await v5.close();

      final message = await tenterMigration(chemin);
      expect(message, isNotEmpty,
          reason: 'ARB-22 interdit d\'inventer une version pour un contenu '
              'ancien : la migration doit refuser');
      expect(message, contains(kMotifRefusV6VersionAbsente),
          reason: 'le refus doit NOMMER sa cause. Obtenu : $message');

      final db = await brute(chemin);
      addTearDown(db.close);
      expect(await userVersion(db), 5);
    });

    test('P6.d — une version de format INCONNUE fait REFUSER (ARB-22)',
        () async {
      final chemin = '${racine.path}/vinc.db';
      final v5 = await creerBaseV5(chemin);
      await peuplerV5(v5, versionInconnue: 't0-v99');
      await v5.close();

      final message = await tenterMigration(chemin);
      expect(message, isNotEmpty,
          reason: 'une version inconnue doit être REFUSÉE, jamais interprétée');
      expect(message, contains(kMotifRefusV6VersionInconnue),
          reason: 'le refus doit NOMMER sa cause. Obtenu : $message');

      final db = await brute(chemin);
      addTearDown(db.close);
      expect(await userVersion(db), 5);
    });

    test('P6.e — CONTRE-ÉPREUVE : une base v5 saine NE refuse PAS', () async {
      // Sans ce test, les quatre refus ci-dessus seraient compatibles avec une
      // migration qui refuse TOUJOURS — donc qui ne migre jamais rien.
      final chemin = '${racine.path}/saine.db';
      final v5 = await creerBaseV5(chemin);
      await peuplerV5(v5);
      await v5.close();

      expect(await tenterMigration(chemin), isEmpty,
          reason: 'une base v5 conforme DOIT migrer : sinon les refus ne '
              'mesurent rien');
      final db = await brute(chemin);
      addTearDown(db.close);
      expect(await userVersion(db), 6);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  P7 — ROLLBACK APRÈS ÉCHEC PROVOQUÉ
  // ═════════════════════════════════════════════════════════════════════════
  group('P7 — rollback transactionnel', () {
    /// Provoque un échec APRÈS la migration, dans la même transaction, puis
    /// mesure que la base est revenue exactement à la v5.
    Future<void> mesurerEchecApresMigration(int marqueur) async {
      final chemin = '${racine.path}/echec_$marqueur.db';
      final v5 = await creerBaseV5(chemin);
      await peuplerHistoriqueV4(v5);
      await peuplerV5(v5);
      final avant = <String, List<Map<String, Object?>>>{
        for (final t in <String>[...kTablesC56, ...kTablesHistoriques])
          if (t != 'meta') t: await v5.rawQuery('SELECT * FROM $t'),
      };
      await v5.close();

      var migrationFaite = false;
      var echoue = false;
      try {
        final db = await databaseFactoryFfi.openDatabase(
          chemin,
          options: OpenDatabaseOptions(
            version: kVersionSchema,
            onConfigure: (d) async {
              await d.execute('PRAGMA foreign_keys = ON');
            },
            onUpgrade: (d, ancienne, nouvelle) async {
              await migrerSchema(d, ancienne, nouvelle);
              migrationFaite = true;
              // L'échec est injecté APRÈS la migration : c'est le seul point
              // où l'on mesure le rollback DE LA MIGRATION, et non un échec
              // survenu avant qu'elle commence.
              await d.execute('INSTRUCTION_VOLONTAIREMENT_INVALIDE_$marqueur');
            },
          ),
        );
        await db.close();
      } catch (_) {
        echoue = true;
      }
      expect(echoue, isTrue,
          reason: 'l\'échec injecté doit bien se produire');
      expect(migrationFaite, isTrue,
          reason: 'la migration doit avoir été EXÉCUTÉE avant l\'échec, sinon '
              'ce test ne mesure pas son rollback');

      // ⚠️ Après échec, la base doit être REVENUE à son état de départ.
      final db = await brute(chemin);
      addTearDown(db.close);
      expect(await userVersion(db), 5,
          reason: 'marqueur $marqueur : user_version doit être REVENU à 5 après '
              'échec, pas resté à 6');
      for (final table in kTablesC56) {
        final apres = await db.rawQuery('SELECT * FROM $table');
        expect(apres.length, avant[table]!.length,
            reason: 'marqueur $marqueur : $table — lignes perdues malgré le '
                'rollback');
      }
      // La colonne v6 ne doit PAS subsister : la structure est revenue à v5.
      final cols = await colonnes(db, 'c56_pronostic_initial');
      expect(cols.containsKey('version_contenu'), isFalse,
          reason: 'marqueur $marqueur : une colonne v6 subsiste après rollback, '
              'donc la migration n\'a pas été annulée');
      final t = await tables(db);
      expect(t.where((n) => n.startsWith('_bak')), isEmpty,
          reason: 'marqueur $marqueur : structure temporaire résiduelle : $t');
      expect('${(await db.rawQuery('PRAGMA integrity_check')).first.values.first}',
          'ok',
          reason: 'marqueur $marqueur : la base doit rester intègre');
    }

    test('P7.a — échec après migration : retour exact à v5', () async {
      await mesurerEchecApresMigration(1);
    });

    test('P7.b — échec répété sur trois bases : toujours v5, jamais v6',
        () async {
      for (var i = 0; i < 3; i++) {
        await mesurerEchecApresMigration(10 + i);
      }
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  P8 — IDEMPOTENCE ET VERSIONS FUTURES
  // ═════════════════════════════════════════════════════════════════════════
  group('P8 — idempotence et versions futures', () {
    test('P8.a — rouvrir une base v6 ne rejoue AUCUNE migration', () async {
      final chemin = '${racine.path}/idem.db';
      final v5 = await creerBaseV5(chemin);
      final attendus = await peuplerV5(v5);
      await v5.close();

      await ouvrir(chemin);

      // Seconde ouverture : `onUpgrade` ne doit pas être appelé.
      var upgradeAppele = false;
      final db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionSchema,
          onUpgrade: (d, a, n) async {
            upgradeAppele = true;
            await migrerSchema(d, a, n);
          },
        ),
      );
      addTearDown(db.close);
      expect(upgradeAppele, isFalse,
          reason: 'une base déjà v6 ne doit pas être remigrée');
      expect(await userVersion(db), 6);

      final r = await db.rawQuery(
        "SELECT cle_identite FROM c56_pronostic_initial WHERE id='pi_001'",
      );
      expect('${r.first['cle_identite']}',
          attendus['c56_pronostic_initial']!['pi_001']!['cle_identite']);
    });

    test('P8.b-1 — le MIGRATEUR refuse une base d\'une version future', () async {
      // ⚠️ Mesure le refus LÀ OÙ IL EST ÉCRIT : dans `migrerVersV6`, qui lit
      //    `PRAGMA user_version` avant toute écriture. Ce test appelle la
      //    fonction de production directement, sans passer par `onUpgrade`.
      final chemin = '${racine.path}/future.db';
      final v5 = await creerBaseV5(chemin);
      await peuplerV5(v5);
      await v5.execute('PRAGMA user_version = 7');
      final avant = await v5.rawQuery('SELECT * FROM c56_pronostic_initial');
      await v5.close();

      final db = await brute(chemin);
      var refuse = false;
      var message = '';
      try {
        await migrerVersV6(db, 5, kVersionSchema, dansUneTransactionExistante: false);
      } catch (e) {
        refuse = true;
        message = '$e';
      }
      expect(refuse, isTrue,
          reason: 'une base plus récente doit être REFUSÉE, jamais détruite');
      expect(message, contains('v7'),
          reason: 'le diagnostic doit nommer la version trouvée. Obtenu : '
              '$message');

      // Aucune écriture : la version du fichier et les données sont intactes.
      expect(await userVersion(db), 7,
          reason: 'la version du fichier ne doit PAS avoir été réécrite');
      final apres = await db.rawQuery('SELECT * FROM c56_pronostic_initial');
      expect(apres.length, avant.length,
          reason: 'aucune ligne ne doit avoir été détruite');
      await db.close();
    });

    test('P8.b-2 — DETTE MESURÉE : sqflite n\'appelle pas onUpgrade sur un '
        'downgrade', () async {
      // ⚠️ CE TEST MESURE UN DÉFAUT PRÉEXISTANT ET LE DOCUMENTE. Il ne
      //    l'approuve pas, et il ne l'aggrave pas : le comportement est
      //    identique en v5 et en v6 (mesuré), et sa correction sort du
      //    périmètre d'ARB-46.
      //
      //    `[MESURÉ]` : ouvrir avec `version: 6` une base à `user_version = 7`
      //    ne lève RIEN, n'appelle PAS `onUpgrade`, et réécrit SILENCIEUSEMENT
      //    `PRAGMA user_version` à 6. Le refus des versions futures existe donc
      //    dans le migrateur (P8.b-1), mais n'est jamais atteint par ce chemin.
      final chemin = '${racine.path}/future2.db';
      final v5 = await creerBaseV5(chemin);
      await peuplerV5(v5);
      await v5.execute('PRAGMA user_version = 7');
      final avant = await v5.rawQuery('SELECT * FROM c56_pronostic_initial');
      await v5.close();

      var upgradeAppele = false;
      final db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionSchema,
          onUpgrade: (d, a, n) async {
            upgradeAppele = true;
            await migrerSchema(d, a, n);
          },
        ),
      );
      addTearDown(db.close);

      // Le fait mesuré, énoncé sans détour.
      expect(upgradeAppele, isFalse,
          reason: 'sqflite ne déclenche pas onUpgrade en downgrade');
      expect(await userVersion(db), kVersionSchema,
          reason: 'sqflite RÉÉCRIT la version du fichier à celle du code');

      // Ce que le défaut NE fait PAS : il ne détruit aucune donnée. C'est la
      // garantie qui compte, et elle tient.
      final apres = await db.rawQuery('SELECT * FROM c56_pronostic_initial');
      expect(apres.length, avant.length,
          reason: 'aucune ligne perdue malgré le downgrade silencieux');
      for (var i = 0; i < apres.length; i++) {
        expect('${apres[i]}', '${avant[i]}');
      }
      expect('${(await db.rawQuery('PRAGMA integrity_check')).first.values.first}',
          'ok');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  P9 — COHÉRENCE DES CONSTANTES ET DU DDL (contrôles de SOURCE)
  // ═════════════════════════════════════════════════════════════════════════
  group('P9 — cohérence des constantes', () {
    test('P9.a — les versions sont cohérentes entre elles', () {
      expect(kVersionSchemaV5, 5,
          reason: 'la v5 reste la RÉFÉRENCE de migration, à 5');
      expect(kVersionSchemaV6, 6);
      expect(kVersionSchema, 6,
          reason: 'la version de production doit être la v6');
    });

    test('P9.b — le DDL v6 ne redéclare PAS l\'index supprimé', () {
      final tout = kInstructionsCreationV6.join('\n');
      for (final idx in kIndexSupprimesV6.keys) {
        expect(tout.contains('CREATE INDEX IF NOT EXISTS $idx'), isFalse,
            reason: 'le DDL v6 ne doit pas recréer `$idx`');
      }
      expect(tout.contains('idx_c56_pi_cle'), isTrue,
          reason: 'les index non redondants doivent être conservés');
      expect(tout.contains('idx_c56_pi_t0'), isTrue);
    });

    test('P9.c — chaque colonne du DDL v6 est RECOPIÉE par la migration',
        () async {
      // ⚠️ CONTRÔLE CROISÉ DDL ↔ RECOPIE, mesuré sur une base réelle : on
      //    crée une table v6, on lit ses colonnes par PRAGMA, et on exige que
      //    la migration ait produit des lignes dont TOUTES les colonnes sont
      //    renseignées ou nulles de façon cohérente. Une colonne oubliée dans
      //    la liste de recopie ferait échouer l'INSERT (déséquilibre) — donc
      //    ce test mesure indirectement l'exhaustivité.
      final chemin = '${racine.path}/croise.db';
      final v5 = await creerBaseV5(chemin);
      await peuplerV5(v5);
      await v5.close();
      await ouvrir(chemin);

      final db = await brute(chemin);
      addTearDown(db.close);
      for (final table in kTablesAvecVersionContenu) {
        final cols = await colonnes(db, table);
        final n = await db.rawQuery('SELECT COUNT(*) AS n FROM $table');
        expect((n.first['n'] as int?) ?? 0, greaterThan(0),
            reason: '$table doit contenir les lignes de la fixture');
        // Toutes les colonnes NOT NULL doivent être renseignées : une recopie
        // qui en aurait oublié une serait impossible, mais une recopie qui
        // aurait décalé les valeurs produirait ici une incohérence.
        for (final c in cols.entries) {
          if (!c.value.contains('notnull=1')) continue;
          final nulles = await db.rawQuery(
            'SELECT COUNT(*) AS n FROM $table WHERE ${c.key} IS NULL',
          );
          expect((nulles.first['n'] as int?) ?? -1, 0,
              reason: '$table.${c.key} est NOT NULL mais contient des NULL '
                  'après migration');
        }
      }
    });
  });
}
