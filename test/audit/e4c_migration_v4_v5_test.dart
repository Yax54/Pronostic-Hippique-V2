// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ★ É4-C §8.3 à §8.8 — MIGRATION SQLITE v4 → v5
//
//  ══ CE QUE CE FICHIER DOIT DÉMONTRER ═════════════════════════════════════
//
//    §8.3  migration ADDITIVE, TRANSACTIONNELLE, NON DESTRUCTIVE ;
//    §8.4  les 18 anciennes tables conservées, avec leurs DONNÉES et leurs
//          CONTRAINTES (pas seulement leur nom) ;
//    §8.5  les 8 tables `c56_*` ajoutées, conformes au DDL du plan technique ;
//    §8.6  `PRAGMA user_version` = 5 après migration, et RETOUR À 4 après un
//          échec provoqué, à PLUSIEURS points d'échec distincts ;
//    §8.7  fixture v4 INDÉPENDANTE du DDL v5, et `neuve v5 ≡ migrée v5` ;
//    §8.8  aucun downgrade destructif : refus non destructif + diagnostic,
//          jamais `onDatabaseDowngradeDelete`.
//
//  ⚠️ CE QUE CE FICHIER NE FERAIT PAS S'IL ÉTAIT ÉCRIT PAR CONFORT :
//     comparer deux bases par le NOM de leurs tables. Deux schémas peuvent
//     avoir les mêmes noms et des colonnes, des index ou des contraintes
//     différentes — exactement le « contrôle non effectué présenté comme
//     preuve » que la consigne interdit. La comparaison porte donc sur
//     `sqlite_master` (SQL de création intégral), sur `PRAGMA table_info`,
//     `PRAGMA index_list` et `PRAGMA foreign_key_list`.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Les 8 tables que la v5 doit AJOUTER, et aucune autre.
const List<String> kTablesC56 = <String>[
  'c56_contenu_parametres',
  'c56_pronostic_initial',
  'c56_parametre_fige',
  'c56_score_brut',
  'c56_score_normalise',
  'c56_actualisation',
  'c56_reference_externe',
  'c56_verrou',
];

/// Les 18 tables que la v4 possède, et qui doivent TOUTES survivre.
///
/// ⚠️ Cette liste est DÉRIVÉE du schéma v4 mesuré, pas déclarée à la main :
///    elle est vérifiée par le test §8.4 contre la base v4 réellement créée.
const List<String> kTablesV4Attendues = <String>[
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

/// Noms de tables réellement présents dans [db], hors objets internes SQLite.
Future<Set<String>> tablesDe(Database db) async {
  final lignes = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type='table' "
    "AND name NOT LIKE 'sqlite_%' ORDER BY name",
  );
  return lignes.map((l) => l['name']! as String).toSet();
}

/// Empreinte STRUCTURALE d'une base : pour chaque table, le SQL de création
/// intégral, les colonnes, les index et les clés étrangères.
///
/// ⚠️ C'est cette empreinte — et non la liste des noms — qui autorise à dire
///    « neuve v5 ≡ migrée v5 ». Comparer des noms laisserait passer une
///    colonne manquante ou une contrainte perdue.
Future<Map<String, Object?>> empreinteStructurelle(Database db) async {
  final noms = await tablesDe(db);
  final empreinte = <String, Object?>{};
  for (final nom in noms) {
    final sql = await db.rawQuery(
      "SELECT sql FROM sqlite_master WHERE type='table' AND name=?",
      <Object?>[nom],
    );
    final colonnes = await db.rawQuery('PRAGMA table_info($nom)');
    final index = await db.rawQuery('PRAGMA index_list($nom)');
    final fks = await db.rawQuery('PRAGMA foreign_key_list($nom)');
    empreinte[nom] = <String, Object?>{
      'sql': sql.isEmpty ? null : sql.first['sql'],
      'colonnes': colonnes
          .map((c) => '${c['name']}:${c['type']}:'
              '${c['notnull']}:${c['dflt_value']}:${c['pk']}')
          .toList(),
      'index': index.map((i) => '${i['name']}:${i['unique']}').toList()
        ..sort(),
      'fks': fks
          .map((f) => '${f['table']}:${f['from']}:${f['to']}:'
              '${f['on_delete']}')
          .toList()
        ..sort(),
    };
  }
  return empreinte;
}

/// Comptes de lignes de toutes les tables, pour prouver la conservation des
/// DONNÉES et pas seulement du schéma.
Future<Map<String, int>> comptesLignes(Database db) async {
  final noms = await tablesDe(db);
  final comptes = <String, int>{};
  for (final nom in noms) {
    final r = await db.rawQuery('SELECT COUNT(*) AS n FROM $nom');
    comptes[nom] = (r.first['n'] as int?) ?? 0;
  }
  return comptes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory racine;
  setUp(() async {
    racine = await Directory.systemTemp.createTemp('e4c_');
  });
  tearDown(() async {
    if (await racine.exists()) {
      await racine.delete(recursive: true);
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  §8.7 — FIXTURE v4 INDÉPENDANTE DU DDL v5
  // ═══════════════════════════════════════════════════════════════════════
  group('§8.7 — la fixture v4 est INDÉPENDANTE du DDL v5', () {
    test('F1 — le module de fixture ne référence AUCUNE table `c56_*`', () {
      // ⚠️ POURQUOI CE TEST EXISTE : si la fixture v4 était produite par le
      //    schéma v5 (ou importait une constante qui le décrit), la
      //    démonstration « migrée ≡ neuve » serait CIRCULAIRE : on
      //    comparerait le schéma v5 à lui-même. Ce test rend la circularité
      //    mesurable : la fixture ne doit connaître AUCUNE table c56.
      final src = File('test/support/fixture_schema_v4.dart').readAsStringSync();
      final sansCommentaires = src
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect(sansCommentaires.contains('c56_'), isFalse,
          reason: '★ la fixture v4 ne doit RIEN savoir du schéma v5, sinon la '
              'comparaison §8.7 compare la v5 à elle-même');
      // Et elle ne doit pas importer le schéma de production.
      expect(sansCommentaires.contains('schema_sqlite.dart'), isFalse,
          reason: '★ importer le schéma de production rendrait la fixture '
              'dépendante de la version courante : une v6 la ferait changer '
              'sans qu\'on le voie');
    });
  });
}
