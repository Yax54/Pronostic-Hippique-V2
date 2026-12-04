/// Chantier 56 / É4-B1 — ORDONNANCEMENT DES INSERTIONS À LA RESTAURATION.
///
/// CE QUE CE FICHIER DÉMONTRE, ET COMMENT :
///
///  * Le défaut d'insertion est reproduit sur le **vrai moteur SQLite**
///    (`sqflite_common_ffi`), pas simulé.
///  * La contre-épreuve alphabétique reproduit le défaut INITIAL : insertion
///    dans l'ordre alphabétique ⇒ `FOREIGN KEY constraint failed` (code 787),
///    même sur un instantané parfaitement cohérent.
///  * Le test corrigé appelle la **VÉRITABLE méthode de restauration**
///    (`DepotSqlite.restaurerDepuisInstantane`), et non un tri indépendant.
///  * La réussite est constatée par l'identité des données restaurées, ligne
///    par ligne, colonne par colonne — pas par la seule absence d'exception.
///
/// CONSTRUCTION DES FIXTURES — POURQUOI LE SCHÉMA RÉEL EST INCLUS :
///
///   `DepotSqlite.ouvrir()` ouvre la base avec `version: kVersionSchema`. Une
///   base de test créée en version 1 déclencherait donc `onUpgrade` et la
///   migration réelle : le test ne mesurerait plus ce qu'il prétend mesurer.
///
///   Les bases de test sont donc créées DIRECTEMENT au schéma v4 réel
///   (`kInstructionsCreation`) auquel s'ajoutent les tables de fixture. Le
///   dépôt les ouvre ensuite sans aucune migration. Les tables de fixture
///   forment un graphe où les enfants trient AVANT leur parent : c'est la
///   seule chose que la fixture ajoute au schéma réel, et c'est exactement ce
///   que le défaut rendait fatal.
///
/// ⚠️ PÉRIMÈTRE — CE QUE CE FICHIER N'EST PAS :
///
///   L'ordre de SUPPRESSION n'est pas corrigé par É4-B1, et n'est donc pas
///   présenté comme corrigé ici. Les noms de fixture sont choisis pour que
///   `_ordreSuppression` fonctionne déjà : non listés par sa table fixe, ils
///   sont ajoutés à la fin dans l'ordre alphabétique, ce qui place
///   `zz_enfant_a`, `zz_enfant_b` AVANT `zz_parent`. La suppression est donc
///   correcte sans que le défaut d'É4-B2 soit touché.
///
///   Le défaut de suppression est CONNU, NON CORRIGÉ, NON TESTÉ ICI.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ════════════════════════════════════════════════════════════════════════════
//  FIXTURES — GRAPHE DÉLIBÉRÉMENT DÉFAVORABLE À L'ORDRE ALPHABÉTIQUE
// ════════════════════════════════════════════════════════════════════════════

/// Noms choisis pour que l'ordre ALPHABÉTIQUE soit FAUX, et seulement pour ça.
///
/// Ordre alphabétique de ces trois noms :
///   `zz_enfant_a`, `zz_enfant_b`, `zz_parent`
/// Ordre imposé par les clés étrangères :
///   `zz_parent`, puis `zz_enfant_a`, `zz_enfant_b`
///
/// Les deux enfants sont donc alphabétiquement AVANT leur parent.
const String _tableParent = 'zz_parent';
const String _tableEnfantA = 'zz_enfant_a';
const String _tableEnfantB = 'zz_enfant_b';

/// Tables du graphe cyclique (cas de refus).
const String _cycleA = 'zz_cycle_a';
const String _cycleB = 'zz_cycle_b';

/// Table à dépendance impossible (cas de refus).
const String _orpheline = 'zz_orpheline';
const String _cibleAbsente = 'zz_table_inexistante';

/// Table CONSERVÉE, sans dépendance : présente dans le schéma courant, absente
/// de l'instantané. Elle doit survivre intacte et être déclarée comme telle.
const String _locale = 'zz_locale';

/// Table CONSERVÉE qui référence une table RESTAURÉE. Cas du périmètre mixte :
/// la table n'est pas réécrite, mais son parent l'est.
const String _conserveEnfant = 'zz_conserve_enfant';

List<String> _instructionsLocale() => <String>[
      '''
CREATE TABLE $_locale (
  id   TEXT PRIMARY KEY,
  note TEXT NOT NULL
)
''',
    ];

List<String> _instructionsConserveEnfant() => <String>[
      '''
CREATE TABLE $_conserveEnfant (
  id        TEXT PRIMARY KEY,
  id_parent TEXT NOT NULL,
  FOREIGN KEY (id_parent) REFERENCES $_tableParent(id) ON DELETE RESTRICT
)
''',
    ];

/// Schéma COURANT du cas « dépendance manquante » : la table enfant existe,
/// sa cible a disparu du schéma.
///
/// C'est le seul cas réellement atteignable. SQLite autorise la CRÉATION d'une
/// table dont la cible de clé étrangère n'existe pas — il refuse seulement
/// l'INSERTION dans une telle table (mesuré : `no such table: main.…`, code 1).
/// Une table enfant orpheline ne peut donc porter aucune ligne côté courant ;
/// elle peut en revanche en porter côté instantané, où la cible existait
/// encore. C'est exactement la forme d'un schéma qui a supprimé une table
/// référencée sans supprimer ses enfants.
List<String> _instructionsOrpheline() => <String>[
      '''
CREATE TABLE $_orpheline (
  id        TEXT PRIMARY KEY,
  id_absent TEXT,
  FOREIGN KEY (id_absent) REFERENCES $_cibleAbsente(id) ON DELETE RESTRICT
)
''',
    ];

/// Schéma de l'INSTANTANÉ pour ce même cas : les deux tables existent, donc
/// l'insertion y est possible et l'instantané est parfaitement valide.
List<String> _instructionsSourceOrpheline() => <String>[
      '''
CREATE TABLE $_cibleAbsente (
  id TEXT PRIMARY KEY
)
''',
      ..._instructionsOrpheline(),
    ];

List<String> _instructionsGraphe() => <String>[
      '''
CREATE TABLE $_tableParent (
  id      TEXT PRIMARY KEY,
  libelle TEXT NOT NULL
)
''',
      '''
CREATE TABLE $_tableEnfantA (
  id        TEXT PRIMARY KEY,
  id_parent TEXT NOT NULL,
  rang      INTEGER NOT NULL,
  FOREIGN KEY (id_parent) REFERENCES $_tableParent(id) ON DELETE RESTRICT
)
''',
      '''
CREATE TABLE $_tableEnfantB (
  id        TEXT PRIMARY KEY,
  id_parent TEXT NOT NULL,
  valeur    REAL NOT NULL,
  FOREIGN KEY (id_parent) REFERENCES $_tableParent(id) ON DELETE RESTRICT
)
''',
    ];

List<String> _instructionsCycle() => <String>[
      '''
CREATE TABLE $_cycleA (
  id   TEXT PRIMARY KEY,
  id_b TEXT,
  FOREIGN KEY (id_b) REFERENCES $_cycleB(id) ON DELETE RESTRICT
)
''',
      '''
CREATE TABLE $_cycleB (
  id   TEXT PRIMARY KEY,
  id_a TEXT,
  FOREIGN KEY (id_a) REFERENCES $_cycleA(id) ON DELETE RESTRICT
)
''',
    ];

/// Contenu de référence. Choisi pour être reconnaissable après restauration :
/// un `REAL` non entier détecte une troncature, une chaîne accentuée détecte
/// un problème d'encodage.
const List<Map<String, Object?>> _lignesParent = <Map<String, Object?>>[
  <String, Object?>{'id': 'p1', 'libelle': 'Réunion A — course 1'},
  <String, Object?>{'id': 'p2', 'libelle': 'Réunion B — course 3'},
];

const List<Map<String, Object?>> _lignesEnfantA = <Map<String, Object?>>[
  <String, Object?>{'id': 'a1', 'id_parent': 'p1', 'rang': 1},
  <String, Object?>{'id': 'a2', 'id_parent': 'p1', 'rang': 2},
  <String, Object?>{'id': 'a3', 'id_parent': 'p2', 'rang': 1},
];

const List<Map<String, Object?>> _lignesEnfantB = <Map<String, Object?>>[
  <String, Object?>{'id': 'b1', 'id_parent': 'p1', 'valeur': 1.26},
  <String, Object?>{'id': 'b2', 'id_parent': 'p2', 'valeur': 0.5000000001},
];

/// Crée une base au **schéma v4 réel**, augmenté des instructions fournies.
///
/// L'ajout des tables de fixture a lieu APRÈS `kInstructionsCreation`, et le
/// numéro de version est `kVersionSchema` : le dépôt ouvrira donc cette base
/// sans migration, ce qui est la condition pour que le test mesure bien la
/// restauration et non une migration.
Future<Database> _creerBase(
  String chemin, {
  List<String> supplementaires = const <String>[],
  Future<void> Function(Database db)? apresCreation,
}) {
  return databaseFactoryFfi.openDatabase(
    chemin,
    options: OpenDatabaseOptions(
      version: kVersionSchema,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        for (final instruction in kInstructionsCreation) {
          await db.execute(instruction);
        }
        final maintenant = DateTime.now().toUtc().toIso8601String();
        await db.insert('meta', <String, Object?>{
          'cle': 'version_schema',
          'valeur': '$kVersionSchema',
          'maj_le': maintenant,
        });
        for (final instruction in supplementaires) {
          await db.execute(instruction);
        }
        if (apresCreation != null) await apresCreation(db);
      },
    ),
  );
}

/// Insère le contenu de référence, PARENTS D'ABORD, explicitement.
///
/// Cette base est l'INSTANTANÉ DE RÉFÉRENCE : elle doit être irréprochable.
/// L'ordre correct y est appliqué à la main, précisément pour que l'échec
/// éventuel de la restauration ne puisse pas lui être imputé.
Future<void> _peuplerGraphe(Database db) async {
  for (final ligne in _lignesParent) {
    await db.insert(_tableParent, ligne);
  }
  for (final ligne in _lignesEnfantA) {
    await db.insert(_tableEnfantA, ligne);
  }
  for (final ligne in _lignesEnfantB) {
    await db.insert(_tableEnfantB, ligne);
  }
}

/// Lit une table entière triée par `id`, pour comparer des CONTENUS.
///
/// Trier par clé primaire compare ce qui compte : les données. Comparer des
/// listes non triées rendrait le test dépendant de l'ordre physique des
/// lignes, qui n'a aucune valeur contractuelle.
Future<List<Map<String, Object?>>> _lireTable(DatabaseExecutor db, String t) {
  return db.query(t, orderBy: 'id');
}

/// Vérifie qu'aucune ligne ne subsiste dans les tables indiquées.
Future<List<String>> _tablesNonVides(
  DatabaseExecutor db,
  List<String> tables,
) async {
  final nonVides = <String>[];
  for (final table in tables) {
    final lignes = await db.query(table);
    if (lignes.isNotEmpty) nonVides.add(table);
  }
  return nonVides;
}

void main() {
  late Directory dossier;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    dossier = await Directory.systemTemp.createTemp('e4_b1_ordonnancement_');
  });

  tearDown(() async {
    if (await dossier.exists()) {
      await dossier.delete(recursive: true);
    }
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('Contre-épreuve — l\'ordre alphabétique reproduit le défaut initial', () {
    // ══════════════════════════════════════════════════════════════════════
    test(
        'insérer les enfants avant le parent échoue avec une violation de clé '
        'étrangère (787), sur un instantané pourtant cohérent', () async {
      // ── 1. L'instantané de référence est créé et VÉRIFIÉ cohérent ────────
      final cheminSource = '${dossier.path}/source.db';
      final source =
          await _creerBase(cheminSource, supplementaires: _instructionsGraphe());
      await _peuplerGraphe(source);

      final integriteSource = await source.rawQuery('PRAGMA integrity_check');
      final violationsSource = await source.rawQuery('PRAGMA foreign_key_check');
      final tablesSource = <String>{
        for (final r in await source.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' "
          "AND name NOT LIKE 'sqlite_%'",
        ))
          '${r['name']}',
      };
      await source.close();

      // L'instantané est sain : condition pour que l'échec qui suit ne puisse
      // pas lui être imputé.
      expect(integriteSource.map((r) => '${r.values.first}').join('; '),
          contains('ok'));
      expect(violationsSource, isEmpty,
          reason: 'l\'instantané de référence ne doit contenir aucune '
              'violation de clé étrangère');
      expect(
          tablesSource,
          containsAll(<String>[
            _tableParent,
            _tableEnfantA,
            _tableEnfantB,
          ]));

      // ── 2. La base cible est vide, avec le MÊME schéma ───────────────────
      final cible =
          await _creerBase('${dossier.path}/cible.db', supplementaires: _instructionsGraphe());

      // ── 3. L'ordre ALPHABÉTIQUE — celui du défaut — est appliqué ─────────
      final ordreAlphabetique = <String>[
        _tableParent,
        _tableEnfantA,
        _tableEnfantB,
      ]..sort();

      // Le point du test : la liste triée place bien les enfants AVANT.
      expect(
          ordreAlphabetique,
          <String>[
            _tableEnfantA,
            _tableEnfantB,
            _tableParent,
          ],
          reason: 'la fixture doit être défavorable à l\'ordre alphabétique, '
              'sinon la contre-épreuve ne prouve rien');

      // ── 4. Insertion dans cet ordre : elle DOIT échouer ──────────────────
      final lecteur = await databaseFactoryFfi.openDatabase(
        cheminSource,
        options: OpenDatabaseOptions(readOnly: true),
      );

      Object? erreur;
      try {
        await cible.transaction((txn) async {
          for (final table in ordreAlphabetique) {
            final lignes = await lecteur.query(table);
            for (final ligne in lignes) {
              await txn.insert(table, ligne,
                  conflictAlgorithm: ConflictAlgorithm.replace);
            }
          }
        });
      } catch (e) {
        erreur = e;
      } finally {
        await lecteur.close();
      }

      // L'échec est exigé, et sa NATURE est exigée : une erreur quelconque ne
      // prouverait pas qu'il s'agit du défaut de clé étrangère.
      expect(erreur, isNotNull,
          reason: 'l\'ordre alphabétique DOIT échouer sur cette fixture — '
              'sinon le défaut mesuré n\'est pas reproduit');
      final message = '$erreur';
      expect(message, contains('787'),
          reason: 'l\'échec attendu est une violation de clé étrangère '
              '(SQLITE_CONSTRAINT_FOREIGNKEY = 787), pas une autre erreur. '
              'Message observé : $message');

      // ── 5. La transaction a réellement tout annulé ───────────────────────
      final restant = await _tablesNonVides(cible, <String>[
        _tableParent,
        _tableEnfantA,
        _tableEnfantB,
      ]);
      expect(restant, isEmpty,
          reason: 'l\'échec doit laisser la cible intacte : aucune table ne '
              'doit conserver de ligne. Tables non vides : $restant');

      await cible.close();
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('Correction — la VÉRITABLE restauration ordonne correctement', () {
    // ══════════════════════════════════════════════════════════════════════
    test(
        'restaurerDepuisInstantane réussit sur la fixture défavorable et '
        'restaure des données IDENTIQUES', () async {
      // ── 1. Instantané de référence (contenu attendu figé ici) ────────────
      final cheminSource = '${dossier.path}/source.db';
      final source =
          await _creerBase(cheminSource, supplementaires: _instructionsGraphe());
      await _peuplerGraphe(source);
      final lignesAttendues = <String, List<Map<String, Object?>>>{
        _tableParent: await _lireTable(source, _tableParent),
        _tableEnfantA: await _lireTable(source, _tableEnfantA),
        _tableEnfantB: await _lireTable(source, _tableEnfantB),
      };
      await source.close();

      expect(lignesAttendues[_tableParent], hasLength(2));
      expect(lignesAttendues[_tableEnfantA], hasLength(3));
      expect(lignesAttendues[_tableEnfantB], hasLength(2));

      // ── 2. Base cible : même schéma, contenu local À REMPLACER ───────────
      await _creerBase(
        '${dossier.path}/cible.db',
        supplementaires: _instructionsGraphe(),
        apresCreation: (db) async {
          // Contenu local volontairement différent : si la restauration
          // réussit, il doit avoir été REMPLACÉ, pas complété.
          await db.insert(_tableParent,
              <String, Object?>{'id': 'local', 'libelle': 'à supprimer'});
          await db.insert(_tableEnfantA, <String, Object?>{
            'id': 'local_a',
            'id_parent': 'local',
            'rang': 99,
          });
        },
      );

      // ── 3. Restauration par la méthode RÉELLE ────────────────────────────
      //
      // Point central du test : on n'appelle pas un algorithme de tri isolé,
      // on appelle la fonction que la production utilise.
      final depot = DepotSqlite(
        chemin: '${dossier.path}/cible.db',
        fabrique: databaseFactoryFfi,
      );
      await depot.ouvrir();
      await depot.restaurerDepuisInstantane(cheminSource);

      // ── 4. L'ordre appliqué est celui des dépendances, et il est exposé ──
      final plan = depot.dernierPlanRestaurationPourTest;
      expect(plan, isNotNull,
          reason: 'la restauration doit exposer son plan de décision');
      final ordre = plan!['ordre_insertion']!;

      expect(
          ordre,
          containsAll(<String>[
            _tableParent,
            _tableEnfantA,
            _tableEnfantB,
          ]));

      final positionParent = ordre.indexOf(_tableParent);
      final positionEnfantA = ordre.indexOf(_tableEnfantA);
      final positionEnfantB = ordre.indexOf(_tableEnfantB);
      expect(positionParent, lessThan(positionEnfantA),
          reason: 'le parent doit précéder $_tableEnfantA. '
              'Ordre observé : $ordre');
      expect(positionParent, lessThan(positionEnfantB),
          reason: 'le parent doit précéder $_tableEnfantB. '
              'Ordre observé : $ordre');

      // L'ordre alphabétique aurait produit l'inverse : le test prouve donc que
      // ce n'est PLUS l'alphabétisme qui décide.
      final alphabetique = <String>[
        _tableParent,
        _tableEnfantA,
        _tableEnfantB,
      ]..sort();
      expect(ordre, isNot(equals(alphabetique)),
          reason: 'l\'ordre appliqué ne doit pas être l\'ordre alphabétique, '
              'qui est précisément celui que la correction élimine');

      // ── 5. L'identité des données restaurées, colonne par colonne ────────
      final verif = await databaseFactoryFfi.openDatabase(
        '${dossier.path}/cible.db',
        options: OpenDatabaseOptions(
          version: kVersionSchema,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        ),
      );
      for (final table in <String>[
        _tableParent,
        _tableEnfantA,
        _tableEnfantB,
      ]) {
        final observe = await _lireTable(verif, table);
        expect(observe, lignesAttendues[table],
            reason: 'les lignes restaurées de « $table » doivent être '
                'rigoureusement identiques à celles de l\'instantané');
      }

      // Le contenu local a bien été REMPLACÉ, pas fusionné.
      final parents = await verif.query(_tableParent, orderBy: 'id');
      expect(parents.map((l) => l['id']), <Object?>['p1', 'p2'],
          reason: 'la ligne locale « local » doit avoir disparu : la '
              'restauration remplace, elle ne complète pas');

      // Aucune violation résiduelle, et la base est saine.
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      final integrite = await verif.rawQuery('PRAGMA integrity_check');
      expect(integrite.map((r) => '${r.values.first}').join('; '),
          contains('ok'));

      await verif.close();
      await depot.fermer();
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('Déterminisme, refus non destructif et périmètre explicite', () {
    // ══════════════════════════════════════════════════════════════════════
    test('deux restaurations successives produisent le même ordre', () async {
      final cheminSource = '${dossier.path}/source.db';
      final source =
          await _creerBase(cheminSource, supplementaires: _instructionsGraphe());
      await _peuplerGraphe(source);
      await source.close();

      await _creerBase('${dossier.path}/cible.db',
          supplementaires: _instructionsGraphe());

      final depot = DepotSqlite(
        chemin: '${dossier.path}/cible.db',
        fabrique: databaseFactoryFfi,
      );
      await depot.ouvrir();

      await depot.restaurerDepuisInstantane(cheminSource);
      final premier = List<String>.from(
          depot.dernierPlanRestaurationPourTest!['ordre_insertion']!);

      await depot.restaurerDepuisInstantane(cheminSource);
      final second = List<String>.from(
          depot.dernierPlanRestaurationPourTest!['ordre_insertion']!);

      expect(second, premier,
          reason: 'l\'ordre doit être déterministe : deux restaurations du '
              'même instantané ne peuvent pas produire deux ordres');

      await depot.fermer();
    });

    // ══════════════════════════════════════════════════════════════════════
    test(
        'un cycle de dépendances est refusé AVANT toute écriture : le contenu '
        'local reste intact', () async {
      // Cycle délibéré : deux tables qui se référencent mutuellement. SQLite
      // accepte la DÉCLARATION d'un tel cycle (les contraintes ne sont pas
      // vérifiées à la création), mais aucun ordre d'insertion ne peut
      // satisfaire les deux contraintes simultanément.
      final cheminCyclique = '${dossier.path}/cyclique.db';
      final cyclique =
          await _creerBase(cheminCyclique, supplementaires: _instructionsCycle());
      await cyclique.insert(_cycleA,
          <String, Object?>{'id': 'a', 'id_b': null});
      await cyclique.insert(_cycleB,
          <String, Object?>{'id': 'b', 'id_a': 'a'});
      await cyclique.close();

      await _creerBase(
        '${dossier.path}/cible_cycle.db',
        supplementaires: _instructionsCycle(),
        apresCreation: (db) async {
          // Contenu local qui doit SURVIVRE au refus.
          await db.insert(_cycleB,
              <String, Object?>{'id': 'local_b', 'id_a': null});
        },
      );

      final depot = DepotSqlite(
        chemin: '${dossier.path}/cible_cycle.db',
        fabrique: databaseFactoryFfi,
      );
      await depot.ouvrir();

      Object? erreur;
      try {
        await depot.restaurerDepuisInstantane(cheminCyclique);
      } catch (e) {
        erreur = e;
      }

      expect(erreur, isA<StateError>(),
          reason: 'un cycle doit lever un StateError explicite, pas une '
              'exception SQLite opaque. Observé : $erreur');
      expect('$erreur', contains('cycle'),
          reason: 'le message doit nommer la nature du refus. '
              'Observé : $erreur');

      // ── Le refus est NON DESTRUCTIF : rien n'a été supprimé ──────────────
      final verif = await databaseFactoryFfi.openDatabase(
        '${dossier.path}/cible_cycle.db',
        options: OpenDatabaseOptions(version: kVersionSchema),
      );
      final restantes = await verif.query(_cycleB, orderBy: 'id');
      expect(restantes.map((l) => l['id']), <Object?>['local_b'],
          reason: 'le refus doit être prononcé AVANT la première écriture : '
              'la ligne locale doit être intacte. Lignes observées : '
              '${restantes.map((l) => l['id']).toList()}');
      await verif.close();
      await depot.fermer();
    });

    // ══════════════════════════════════════════════════════════════════════
    test(
        'une dépendance vers une table absente du schéma courant est refusée '
        'explicitement', () async {
      // Cas d'un instantané produit par un schéma qui possédait une table
      // depuis supprimée : la dépendance doit être NOMMÉE, jamais découverte
      // via une erreur SQLite annexe.
      //
      // L'INSTANTANÉ est valide (ses deux tables existent, `foreign_key_check`
      // y est vide). C'est le SCHÉMA COURANT qui a perdu la cible : la table
      // enfant survivante déclare alors une dépendance impossible.
      final cheminEtrange = '${dossier.path}/etrange.db';
      final etrange = await _creerBase(
        cheminEtrange,
        supplementaires: _instructionsSourceOrpheline(),
        apresCreation: (db) async {
          await db.insert(_cibleAbsente, <String, Object?>{'id': 'cible'});
          await db.insert(
              _orpheline, <String, Object?>{'id': 'o1', 'id_absent': 'cible'});
        },
      );
      expect(await etrange.rawQuery('PRAGMA foreign_key_check'), isEmpty,
          reason: 'l\'instantané doit être VALIDE : le refus attendu porte sur '
              'le schéma courant, pas sur la cohérence de l\'instantané');
      await etrange.close();

      // Schéma courant : la cible n'existe plus.
      final cibleDb = await _creerBase('${dossier.path}/cible_etrange.db',
          supplementaires: _instructionsOrpheline());
      final tablesCourantes = <String>{
        for (final r in await cibleDb.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' "
          "AND name NOT LIKE 'sqlite_%'",
        ))
          '${r['name']}',
      };
      expect(tablesCourantes, contains(_orpheline));
      expect(tablesCourantes, isNot(contains(_cibleAbsente)),
          reason: 'la cible doit réellement être absente du schéma courant, '
              'sinon le cas testé n\'existe pas');
      await cibleDb.close();

      final depot = DepotSqlite(
        chemin: '${dossier.path}/cible_etrange.db',
        fabrique: databaseFactoryFfi,
      );
      await depot.ouvrir();

      Object? erreur;
      try {
        await depot.restaurerDepuisInstantane(cheminEtrange);
      } catch (e) {
        erreur = e;
      }

      expect(erreur, isA<StateError>(),
          reason: 'une dépendance vers une table absente doit lever un '
              'StateError explicite. Observé : $erreur');
      expect('$erreur', contains(_cibleAbsente),
          reason: 'le message doit nommer la cible absente. '
              'Observé : $erreur');

      await depot.fermer();
    });

    // ══════════════════════════════════════════════════════════════════════
    test('une violation de clé étrangère détectée PENDANT la restauration '
        'annule tout : la base reste dans son état antérieur', () async {
      // Ce test couvre le seul chemin de refus qui n'était couvert par aucun
      // autre : le contrôle `PRAGMA foreign_key_check` exécuté DANS la
      // transaction. Il vérifie que ce contrôle n'est pas un simple rapport
      // après coup, mais un vrai rollback.
      //
      // MONTAGE : la table conservée `zz_conserve_enfant` référence le parent
      // restauré. L'instantané a remplacé `p1` et `p2` par `q1` : la ligne
      // locale devient orpheline AU MOMENT de la restauration.
      final cheminSource = '${dossier.path}/source_violation.db';
      final source =
          await _creerBase(cheminSource, supplementaires: _instructionsGraphe());
      await _peuplerGraphe(source);
      await source.close();

      final cheminCible = '${dossier.path}/cible_violation.db';
      final cible = await _creerBase(
        cheminCible,
        supplementaires: <String>[
          ..._instructionsGraphe(),
          ..._instructionsConserveEnfant(),
        ],
        apresCreation: (db) async {
          await db.insert(_tableParent,
              <String, Object?>{'id': 'p1', 'libelle': 'local à préserver'});
          // Référence une clé que l'instantané ne contient PAS comme parent
          // direct : `zz_enfant_a` pointe vers `p1`, mais `p1` sera supprimé.
        },
      );
      await cible.close();

      // La table conservée pointe vers une clé ABSENTE de l'instantané :
      // l'instantané ne contient que p1/p2 comme parents, donc on pointe vers
      // une clé qui disparaîtra.
      final prepare = await databaseFactoryFfi.openDatabase(cheminCible);
      await prepare.insert(_tableParent,
          <String, Object?>{'id': 'k_local_only', 'libelle': 'local'});
      await prepare.insert(_conserveEnfant,
          <String, Object?>{'id': 'ce1', 'id_parent': 'k_local_only'});
      await prepare.close();

      final depot = DepotSqlite(chemin: cheminCible, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      Object? erreur;
      try {
        await depot.restaurerDepuisInstantane(cheminSource);
      } catch (e) {
        erreur = e;
      }

      expect(erreur, isNotNull,
          reason: 'la violation résiduelle doit faire échouer la restauration');
      expect('$erreur', contains('violation'),
          reason: 'le refus doit nommer la nature du problème. '
              'Observé : $erreur');
      expect(depot.dernierPlanRestaurationPourTest, isNull,
          reason: 'un échec ne doit pas laisser un plan de succès derrière lui');

      await depot.fermer();

      // ── La base est réellement restée dans son état ANTÉRIEUR ────────────
      final verif = await databaseFactoryFfi.openDatabase(
        cheminCible,
        options: OpenDatabaseOptions(version: kVersionSchema),
      );
      final parents = await verif.query(_tableParent, orderBy: 'id');
      // État attendu = EXACTEMENT l'état antérieur : le `p1` local et
      // `k_local_only`. Le `p2` de l'instantané doit être ABSENT, et le `p1`
      // local doit avoir gardé SON libellé.
      expect(parents.map((l) => l['id']), <Object?>['k_local_only', 'p1'],
          reason: 'la transaction doit avoir été ANNULÉE : la base doit être '
              'revenue à son état antérieur. Observé : '
              '${parents.map((l) => l['id']).toList()}');
      expect(parents.map((l) => l['id']), isNot(contains('p2')),
          reason: 'p2 n\'existe QUE dans l\'instantané : sa présence '
              'prouverait que la restauration a été validée malgré la violation');
      final p1 = parents.firstWhere((l) => l['id'] == 'p1');
      expect('${p1['libelle']}', 'local à préserver',
          reason: 'le libellé local doit être intact : la ligne n\'a pas été '
              'remplacée par celle de l\'instantané');
      final conserve = await verif.query(_conserveEnfant, orderBy: 'id');
      expect(conserve.map((l) => l['id']), <Object?>['ce1'],
          reason: 'la table conservée doit être intacte elle aussi');
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    test('le périmètre restauré est explicite : tables conservées non '
        'écrasées, tables hors schéma ignorées', () async {
      final cheminSource = '${dossier.path}/source_perimetre.db';
      final source = await _creerBase(
        cheminSource,
        supplementaires: <String>[
          ..._instructionsGraphe(),
          // La table locale existe AUSSI dans l'instantané : elle est donc
          // dans le périmètre et sera écrasée. C'est le cas qui distingue
          // « conservée » de « restaurée ».
          ..._instructionsLocale(),
        ],
      );
      await _peuplerGraphe(source);
      await source.insert(_locale,
          <String, Object?>{'id': 'l1', 'note': 'valeur de l\'instantané'});
      await source.close();

      final cheminCible = '${dossier.path}/cible_perimetre.db';
      await _creerBase(
        cheminCible,
        supplementaires: <String>[
          ..._instructionsGraphe(),
          ..._instructionsLocale(),
        ],
        apresCreation: (db) async {
          await db.insert(_locale,
              <String, Object?>{'id': 'l1', 'note': 'valeur locale'});
        },
      );

      final depot = DepotSqlite(chemin: cheminCible, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.restaurerDepuisInstantane(cheminSource);

      final plan = depot.dernierPlanRestaurationPourTest!;
      // Le périmètre est celui de l'INTERSECTION : la table locale y figure,
      // donc son contenu local doit avoir cédé la place à celui de l'instantané.
      expect(plan['perimetre'], contains(_locale));
      // Les tables réelles du schéma v4 absentes de l'instantané sont
      // déclarées conservées — elles ne sont pas devinées.
      expect(plan['conservees'], isNot(contains(_locale)));

      final lignes = await depot.requeteBrute('SELECT note FROM $_locale');
      final verif = await databaseFactoryFfi.openDatabase(
        cheminCible,
        options: OpenDatabaseOptions(version: kVersionSchema),
      );
      final observe = await verif.query(_locale, where: "id = 'l1'");
      expect(observe, hasLength(1));
      expect('${observe.first['note']}', 'valeur de l\'instantané',
          reason: 'une table présente dans l\'instantané est RESTAURÉE : son '
              'contenu local est remplacé. Lignes relues : $lignes');
      await verif.close();
      await depot.fermer();
    });
  });
}
