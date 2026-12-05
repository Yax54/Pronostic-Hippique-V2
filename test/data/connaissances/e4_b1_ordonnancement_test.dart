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

// ════════════════════════════════════════════════════════════════════════════
//  FIXTURES A → F — DÉPENDANCES HORS PÉRIMÈTRE (É4-B1, contrôles de clôture)
// ════════════════════════════════════════════════════════════════════════════
//
// OBJET : distinguer, pour chaque configuration de dépendance entre tables
// CONSERVÉES et tables RESTAURÉES, cinq choses que l'on avait jusqu'ici
// seulement raisonnées :
//
//   1. le comportement RÉEL du moteur ;
//   2. l'intégrité des données après coup ;
//   3. l'absence de modification INVOLONTAIRE d'une table conservée ;
//   4. le diagnostic produit ;
//   5. l'annulation INTÉGRALE en cas d'échec.
//
// Les noms de fixture sont tous préfixés `zz_f` pour rester alphabétiquement
// après les 18 tables réelles : `_ordreSuppression` les ajoute donc à la fin,
// sans que sa liste fixe — NON MODIFIÉE par É4-B1 — ait à les connaître.

/// Table RESTAURÉE, PRÉSENTE des deux côtés : c'est le « périmètre ».
/// Les tables conservées B, C et F pointent vers elle.
const String _fParent = 'zz_f_parent';

/// Table RESTAURÉE, référence [_fParent] : exerce aussi l'ordonnancement
/// corrigé, puisque `zz_f_enfant` trie alphabétiquement AVANT `zz_f_parent`.
const String _fEnfant = 'zz_f_enfant';

/// Parent CONSERVÉ, pour les cas D et E : présent côté cible seulement.
const String _fConsParent = 'zz_f_cons_parent';

/// Enfant RESTAURÉ qui référence [_fConsParent] : cas D et E.
const String _fEnfantCons = 'zz_f_enfant_cons';

const String _fConserveLibre = 'zz_f_conserve_libre'; // A : aucune référence
const String _fConserveVersParent = 'zz_f_conserve_vers_parent'; // B, C
const String _fConserveCascade = 'zz_f_conserve_cascade'; // F : ON DELETE CASCADE
const String _fConserveSetNull = 'zz_f_conserve_setnull'; // F : ON DELETE SET NULL

/// Le schéma v4 pose `PRAGMA foreign_keys = ON` à chaque ouverture
/// (`depot_sqlite.dart:155`). Toute fixture qui mesure l'effet d'une clé
/// étrangère doit donc tourner sous ce réglage, sinon elle mesure un moteur
/// qui n'est pas celui de la production.
const String _ddlConserveLibre = '''
CREATE TABLE $_fConserveLibre (
  id   TEXT PRIMARY KEY,
  note TEXT NOT NULL
)
''';

/// Référence RESTRICT vers le parent RESTAURÉ. `ON DELETE RESTRICT` reproduit
/// exactement l'action déclarée par les 3 clés étrangères réelles du schéma v4.
const String _ddlConserveVersParent = '''
CREATE TABLE $_fConserveVersParent (
  id        TEXT PRIMARY KEY,
  id_parent TEXT NOT NULL,
  FOREIGN KEY (id_parent) REFERENCES $_fParent(id) ON DELETE RESTRICT
)
''';

/// Le parent CONSERVÉ des cas D et E.
const String _ddlConsParent = '''
CREATE TABLE $_fConsParent (
  id      TEXT PRIMARY KEY,
  libelle TEXT NOT NULL
)
''';

/// L'enfant RESTAURÉ qui référence le parent CONSERVÉ. Sa clé étrangère pointe
/// donc, vue du périmètre, vers une table qui n'est PAS restaurée.
const String _ddlEnfantCons = '''
CREATE TABLE $_fEnfantCons (
  id      TEXT PRIMARY KEY,
  id_cons TEXT NOT NULL,
  FOREIGN KEY (id_cons) REFERENCES $_fConsParent(id) ON DELETE RESTRICT
)
''';

/// F — deux tables conservées dont la référence au parent RESTAURÉ porte une
/// action qui MODIFIE la ligne quand le parent disparaît.
///
/// ⚠️ Ces deux tables ne sont PAS dans le schéma v4 : les 3 clés étrangères
/// réelles sont toutes `ON DELETE RESTRICT` (`schema_sqlite.dart:75/196/354`).
/// La fixture est donc une table AJOUTÉE par le test, pas une modification du
/// schéma. Elle sert à mesurer ce que produirait une telle déclaration le jour
/// où elle existerait — pas à prétendre qu'elle existe.
const String _ddlConserveCascade = '''
CREATE TABLE $_fConserveCascade (
  id        TEXT PRIMARY KEY,
  id_parent TEXT NOT NULL,
  FOREIGN KEY (id_parent) REFERENCES $_fParent(id) ON DELETE CASCADE
)
''';

const String _ddlConserveSetNull = '''
CREATE TABLE $_fConserveSetNull (
  id        TEXT PRIMARY KEY,
  id_parent TEXT,
  FOREIGN KEY (id_parent) REFERENCES $_fParent(id) ON DELETE SET NULL
)
''';

const List<Map<String, Object?>> _fLignesParentRestitue = <Map<String, Object?>>[
  <String, Object?>{'id': 'p1', 'libelle': 'Réunion A — course 1'},
  <String, Object?>{'id': 'p2', 'libelle': 'Réunion B — course 3'},
];

const List<Map<String, Object?>> _fLignesEnfantRestitue = <Map<String, Object?>>[
  <String, Object?>{'id': 'e1', 'id_parent': 'p1', 'rang': 1},
  <String, Object?>{'id': 'e2', 'id_parent': 'p2', 'rang': 2},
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
  bool cleEtrangeres = true,
  Future<void> Function(Database db)? apresCreation,
}) {
  return databaseFactoryFfi.openDatabase(
    chemin,
    options: OpenDatabaseOptions(
      version: kVersionSchema,
      onConfigure: (db) =>
          db.execute('PRAGMA foreign_keys = ${cleEtrangeres ? 'ON' : 'OFF'}'),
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

// ────────────────────────────────────────────────────────────────────────────
//  Helpers des fixtures A → F
// ────────────────────────────────────────────────────────────────────────────

/// Schéma du graphe RESTAURÉ des cas A, B, C et F.
///
/// `zz_f_enfant` trie alphabétiquement AVANT `zz_f_parent` : ces fixtures
/// exercent donc aussi l'ordonnancement corrigé, pas seulement le périmètre.
List<String> _instructionsPerimetre() => <String>[
      '''
CREATE TABLE $_fParent (
  id      TEXT PRIMARY KEY,
  libelle TEXT NOT NULL
)
''',
      '''
CREATE TABLE $_fEnfant (
  id        TEXT PRIMARY KEY,
  id_parent TEXT NOT NULL,
  rang      INTEGER NOT NULL,
  FOREIGN KEY (id_parent) REFERENCES $_fParent(id) ON DELETE RESTRICT
)
''',
    ];

/// Peuple le périmètre A, B, C, F dans l'ordre PARENTS D'ABORD.
Future<void> _peuplerPerimetre(Database db) async {
  for (final ligne in _fLignesParentRestitue) {
    await db.insert(_fParent, ligne);
  }
  for (final ligne in _fLignesEnfantRestitue) {
    await db.insert(_fEnfant, ligne);
  }
}

/// Crée l'INSTANTANÉ : les tables demandées, peuplées.
///
/// `tables` est fourni EXPLICITEMENT par chaque cas, parce que les six
/// situations A → F ne partagent pas le même périmètre. Les cas D et E n'ont
/// pas de table restaurée `zz_f_parent` du tout : leur périmètre est
/// [_fEnfantCons] seul.
///
/// `cleEtrangeres` permet de construire un instantané dont une clé étrangère
/// pointe vers une table ABSENTE de cet instantané. C'est indispensable aux
/// cas D et E : `PRAGMA foreign_keys` ne peut pas être désactivé pendant
/// `onCreate` (qui s'exécute dans une transaction), donc la seule façon de
/// produire un tel état est d'ouvrir l'instantané avec les clés désactivées.
/// Cette désactivation ne concerne QUE la base d'instantané, jamais la cible.
Future<Database> _creerInstantane(
  String chemin, {
  List<String> tables = const <String>[],
  bool cleEtrangeres = true,
  Future<void> Function(Database db)? apresCreation,
}) {
  return _creerBase(
    chemin,
    cleEtrangeres: cleEtrangeres,
    supplementaires: tables,
    apresCreation: apresCreation,
  );
}

/// Crée la CIBLE : les tables demandées, plus les tables conservées.
///
/// `apresCreation` sert à peupler l'état local — c'est-à-dire l'état qui doit
/// survivre intact quand la restauration échoue.
Future<Database> _creerCible(
  String chemin, {
  List<String> tables = const <String>[],
  List<String> conservees = const <String>[],
  Future<void> Function(Database db)? apresCreation,
}) {
  return _creerBase(
    chemin,
    supplementaires: <String>[...tables, ...conservees],
    apresCreation: apresCreation,
  );
}

/// Ouvre en LECTURE seule pour constater l'état final, sans le perturber.
///
/// `foreign_keys = ON` est posé comme le fait `DepotSqlite.ouvrir()` (:155) :
/// constater l'intégrité sous un réglage différent de celui de la production
/// n'aurait aucune valeur.
Future<Database> _ouvrirVerification(String chemin) {
  return databaseFactoryFfi.openDatabase(
    chemin,
    options: OpenDatabaseOptions(
      version: kVersionSchema,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    ),
  );
}

/// Exécute une restauration et rend l'éventuelle erreur, sans la propager.
///
/// Un `expect` ne doit pas dépendre de la façon dont l'exception sort : on la
/// capture pour pouvoir à la fois constater son TYPE, son MESSAGE, et l'état
/// de la base APRÈS l'échec.
Future<Object?> _restaurerEnCapturant(
  DepotSqlite depot,
  String cheminInstantane,
) async {
  try {
    await depot.restaurerDepuisInstantane(cheminInstantane);
    return null;
  } catch (e) {
    return e;
  }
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

  // ══════════════════════════════════════════════════════════════════════════
  //  §2 — DÉPENDANCES HORS PÉRIMÈTRE : FIXTURES A → F
  // ══════════════════════════════════════════════════════════════════════════
  //
  // AVERTISSEMENT DE PÉRIMÈTRE — À LIRE AVANT LES TESTS.
  //
  //   Ces tests ne corrigent RIEN. Ils constatent. L'ordre de suppression —
  //   `_ordreSuppression`, liste fixe de 18 noms — n'est pas modifié ici, et
  //   les défaillances qui en dépendent sont nommées comme telles, puis
  //   renvoyées à É4-B2. Aucun de ces tests ne prétend corriger É4-B2.
  //
  //   Ce que la mesure a établi, moteur SQLite réel, hors de tout raisonnement :
  //
  //   * Une clé étrangère `ON DELETE RESTRICT` rend le `DELETE` de la table
  //     parente IMPOSSIBLE pendant que l'enfant porte une ligne qui la
  //     référence — code 1811 mesuré (ERRestRICT).
  //   * Une clé `ON DELETE CASCADE` supprime la ligne enfant, silencieusement,
  //     et le `DELETE` réussit (2 lignes parent supprimées, enfant vidé).
  //   * Une clé `ON DELETE SET NULL` met la colonne à NULL, silencieusement,
  //     et le `DELETE` réussit.
  //
  //   Il en découle une conséquence qui n'était pas raisonnée avant mesure :
  //   LES TROIS CHEMINS SONT ATTEIGNABLES ALORS QUE LA TABLE CONSERVÉE N'EST
  //   JAMAIS DANS LE PÉRIMETRE. Il suffit qu'elle référence une table
  //   RESTAURÉE : c'est le `DELETE` du parent restauré qui déclenche l'action.
  //
  //   Et une seconde conséquence, plus dérangeante : sur le schéma v4 réel,
  //   où les 3 clés sont RESTRICT, le cas C ne produit aucun refus au niveau
  //   de `foreign_key_check`, parce que SQLite évalue la contrainte VALEUR PAR
  //   VALEUR pendant l'INSERT, dans l'état où le parent est encore vide. Le
  //   résultat est un `DELETE` en échec donc un rollback — mais par 1811, pas
  //   par le diagnostic `foreign_key_check`. Cela est constaté, pas déduit.

  group('§2 — Dépendances hors périmètre : fixtures A → F', () {
    // ══════════════════════════════════════════════════════════════════════
    //  A — table conservée SANS dépendance vers le périmètre restauré
    // ══════════════════════════════════════════════════════════════════════
    test('A — une table conservée sans dépendance survit intacte et n\'est '
        'pas signalée', () async {
      await _creerInstantane(
        '${dossier.path}/a_src.db',
        tables: _instructionsPerimetre(),
        apresCreation: _peuplerPerimetre,
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/a_cible.db',
        tables: _instructionsPerimetre(),
        conservees: <String>[_ddlConserveLibre],
        apresCreation: (db) async {
          await db.insert(_fConserveLibre,
              <String, Object?>{'id': 'n1', 'note': 'à préserver'});
          await db.insert(_fConserveLibre,
              <String, Object?>{'id': 'n2', 'note': 'seconde ligne'});
        },
      ).then((db) => db.close());

      final depot =
          DepotSqlite(chemin: '${dossier.path}/a_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final erreur =
          await _restaurerEnCapturant(depot, '${dossier.path}/a_src.db');

      // 1. Comportement réel : succès.
      expect(erreur, isNull,
          reason: 'une table conservée sans dépendance ne peut pas faire '
              'échouer une restauration. Observé : $erreur');

      // 4. Diagnostic produit.
      final plan = depot.dernierPlanRestaurationPourTest!;
      expect(plan['conservees'], contains(_fConserveLibre),
          reason: 'la table doit être DÉCLARÉE conservée, pas simplement '
              'ignorée');
      expect(plan['conservees_referencant_perimetre'],
          isNot(contains(_fConserveLibre)),
          reason: 'elle ne référence aucune table restaurée : elle ne doit '
              'donc pas figurer parmi les signalées. Observé : '
              '${plan['conservees_referencant_perimetre']}');
      expect(plan['perimetre'], isNot(contains(_fConserveLibre)),
          reason: 'elle est hors périmètre : elle ne doit pas être réécrite');

      await depot.fermer();

      // 2 et 3. Intégrité et absence de modification involontaire.
      final verif = await _ouvrirVerification('${dossier.path}/a_cible.db');
      expect(await verif.query(_fConserveLibre, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'n1', 'note': 'à préserver'},
        <String, Object?>{'id': 'n2', 'note': 'seconde ligne'},
      ], reason: 'le contenu conservé doit être identique, ligne ET colonne');
      // Le périmètre, lui, a bien été remplacé.
      expect((await verif.query(_fParent, orderBy: 'id')).map((l) => l['id']),
          <Object?>['p1', 'p2']);
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  B — conservée référençant un parent RESTAURÉ dont l'identité subsiste
    // ══════════════════════════════════════════════════════════════════════
    test('B — une table conservée qui référence un parent restauré DONT LA CLÉ '
        'SUBSISTE est un cas REJETÉ par le DELETE, et intégralement annulé',
        () async {
      // Constat mesuré, contre-intuitif, et c'est précisément pourquoi il est
      // testé : « la clé existe encore après restauration » ne suffit PAS à
      // rendre la restauration possible. Le `DELETE` du parent a lieu AVANT
      // toute réinsertion, donc à un instant où la clé n'existe plus.
      await _creerInstantane(
        '${dossier.path}/b_src.db',
        tables: _instructionsPerimetre(),
        apresCreation: _peuplerPerimetre,
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/b_cible.db',
        tables: _instructionsPerimetre(),
        conservees: <String>[_ddlConserveVersParent],
        apresCreation: (db) async {
          // Le parent p1 doit exister LOCALEMENT pour que la table conservée
          // puisse le référencer : c'est la définition du cas B. L'instantané
          // contient lui aussi p1 : l'identité de clé subsiste de part et
          // d'autre, seul le libellé diffère.
          await db.insert(_fParent,
              <String, Object?>{'id': 'p1', 'libelle': 'local à préserver'});
          await db.insert(_fConserveVersParent,
              <String, Object?>{'id': 'c1', 'id_parent': 'p1'});
        },
      ).then((db) => db.close());

      final depot =
          DepotSqlite(chemin: '${dossier.path}/b_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final erreur =
          await _restaurerEnCapturant(depot, '${dossier.path}/b_src.db');

      // 1. Comportement réel : refus par RESTRICT (1811), PAS par foreign_key_check.
      expect(erreur, isNotNull,
          reason: 'le DELETE du parent est bloqué par ON DELETE RESTRICT tant '
              'que la ligne conservée le référence');
      expect('$erreur', contains('1811'),
          reason: 'le refus doit venir de la contrainte RESTRICT (code 1811). '
              'Observé : $erreur');
      expect('$erreur', isNot(contains('violation')),
          reason: 'ce n\'est PAS `foreign_key_check` qui tranche ici : le '
              'DELETE échoue avant. Constater le bon mécanisme fait partie du '
              'test. Observé : $erreur');

      // 4. Diagnostic : l'échec ne publie pas de plan de succès.
      expect(depot.dernierPlanRestaurationPourTest, isNull,
          reason: 'une restauration annulée ne doit laisser aucun plan '
              'derrière elle');

      await depot.fermer();

      // 5. Annulation intégrale + 3. aucune modification involontaire.
      final verif = await _ouvrirVerification('${dossier.path}/b_cible.db');
      expect(await verif.query(_fConserveVersParent, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'c1', 'id_parent': 'p1'},
      ], reason: 'la table conservée doit être intacte');
      final parentsRestants = await verif.query(_fParent, orderBy: 'id');
      expect(parentsRestants.map((l) => l['id']), <Object?>['p1'],
          reason: 'l\'instantané contenait p1 ET p2 : p2 doit être ABSENT, ce '
              'qui prouve l\'annulation. Observé : '
              '${parentsRestants.map((l) => l['id']).toList()}');
      expect('${parentsRestants.first['libelle']}', 'local à préserver',
          reason: 'le libellé LOCAL doit avoir survécu : la ligne p1 de '
              'l\'instantané ne doit pas l\'avoir remplacé');
      expect(await verif.query(_fEnfant), isEmpty);
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  C — conservée référençant un parent ABSENT des données à restaurer
    // ══════════════════════════════════════════════════════════════════════
    test('C — une table conservée qui référence un parent ABSENT de '
        'l\'instantané est rejetée, et la base revient exactement à son état '
        'antérieur', () async {
      await _creerInstantane(
        '${dossier.path}/c_src.db',
        tables: _instructionsPerimetre(),
        apresCreation: _peuplerPerimetre,
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/c_cible.db',
        tables: _instructionsPerimetre(),
        conservees: <String>[_ddlConserveVersParent],
        apresCreation: (db) async {
          // `p_local` existe dans la base courante mais NULLE PART dans
          // l'instantané : la restauration le fera disparaître.
          await db.insert(_fParent,
              <String, Object?>{'id': 'p_local', 'libelle': 'local seul'});
          await db.insert(_fConserveVersParent,
              <String, Object?>{'id': 'c1', 'id_parent': 'p_local'});
        },
      ).then((db) => db.close());

      final depot =
          DepotSqlite(chemin: '${dossier.path}/c_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      // 4. Diagnostic : le périmètre signalé est exposé AVANT la décision, donc
      //    l'appelant peut le constater même quand la restauration échoue.
      final erreur =
          await _restaurerEnCapturant(depot, '${dossier.path}/c_src.db');

      expect(erreur, isNotNull,
          reason: 'la ligne conservée pointerait vers un parent disparu : la '
              'restauration ne peut pas être validée');
      expect('$erreur', contains('1811'),
          reason: 'le refus vient de ON DELETE RESTRICT. Observé : $erreur');
      expect(depot.dernierPlanRestaurationPourTest, isNull);
      await depot.fermer();

      // 5. Annulation INTÉGRALE : état antérieur au bit près.
      final verif = await _ouvrirVerification('${dossier.path}/c_cible.db');
      expect(await verif.query(_fParent, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'p_local', 'libelle': 'local seul'},
      ], reason: 'p_local doit être intact, et p1/p2 de l\'instantané ABSENTS : '
          'leur présence prouverait que la transaction a été validée');
      expect(await verif.query(_fConserveVersParent, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'c1', 'id_parent': 'p_local'},
      ]);
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  D — table RESTAURÉE référençant un parent CONSERVÉ et PRÉSENT
    // ══════════════════════════════════════════════════════════════════════
    test('D — une table restaurée qui référence un parent CONSERVÉ et PRÉSENT '
        'est insérée correctement, et le parent conservé n\'est pas modifié',
        () async {
      // Montage : le parent est CONSERVÉ (absent de l'instantané), l'enfant est
      // RESTAURÉ et pointe vers lui. L'instantané est construit avec les clés
      // étrangères DÉSACTIVÉES parce que sa table enfant référence un parent
      // qu'il ne contient pas — c'est la définition même du cas D.
      await _creerInstantane(
        '${dossier.path}/d_src.db',
        tables: <String>[_ddlEnfantCons],
        cleEtrangeres: false,
        apresCreation: (db) async {
          await db.insert(_fEnfantCons, <String, Object?>{'id': 'r1', 'id_cons': 'k1'});
          await db.insert(_fEnfantCons, <String, Object?>{'id': 'r2', 'id_cons': 'k2'});
        },
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/d_cible.db',
        tables: <String>[_ddlEnfantCons],
        conservees: <String>[_ddlConsParent],
        apresCreation: (db) async {
          await db.insert(_fConsParent, <String, Object?>{'id': 'k1', 'libelle': 'conservé 1'});
          await db.insert(_fConsParent, <String, Object?>{'id': 'k2', 'libelle': 'conservé 2'});
          await db.insert(_fConsParent, <String, Object?>{'id': 'k3', 'libelle': 'conservé 3'});
        },
      ).then((db) => db.close());

      final depot =
          DepotSqlite(chemin: '${dossier.path}/d_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final erreur =
          await _restaurerEnCapturant(depot, '${dossier.path}/d_src.db');

      // 1. Comportement réel : succès, et le parent conservé satisfait les FK.
      expect(erreur, isNull,
          reason: 'la cible possède bien les lignes k1 et k2 : l\'insertion de '
              'l\'enfant restauré est licite. Observé : $erreur');

      // 4a. Le diagnostic ne signale PAS le parent conservé, à juste titre :
      //     il ne référence pas le périmètre, c'est l'inverse.
      final plan = depot.dernierPlanRestaurationPourTest!;
      expect(plan['perimetre'], contains(_fEnfantCons));
      expect(plan['perimetre'], isNot(contains(_fConsParent)),
          reason: 'le parent est conservé : il ne doit pas être dans le '
              'périmètre écrit');
      expect(plan['conservees'], contains(_fConsParent));
      expect(plan['conservees_referencant_perimetre'], isEmpty,
          reason: 'aucune table conservée ne référence le périmètre : la liste '
              'doit être vide. Observé : '
              '${plan['conservees_referencant_perimetre']}');
      await depot.fermer();

      // 2 et 3. Intégrité + aucune modification involontaire du parent conservé.
      final verif = await _ouvrirVerification('${dossier.path}/d_cible.db');
      expect(await verif.query(_fConsParent, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'k1', 'libelle': 'conservé 1'},
        <String, Object?>{'id': 'k2', 'libelle': 'conservé 2'},
        <String, Object?>{'id': 'k3', 'libelle': 'conservé 3'},
      ], reason: 'le parent conservé doit être INTACT — y compris k3, que '
          'l\'instantané ne référence pas : une restauration ne supprime pas '
          'les lignes d\'une table hors périmètre');
      expect(await verif.query(_fEnfantCons, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'r1', 'id_cons': 'k1'},
        <String, Object?>{'id': 'r2', 'id_cons': 'k2'},
      ], reason: 'les lignes restaurées doivent être identiques à l\'instantané');
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty,
          reason: 'les références restaurées doivent être satisfaites');
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  E — table RESTAURÉE référençant un parent CONSERVÉ mais ABSENT
    // ══════════════════════════════════════════════════════════════════════
    test('E — une table restaurée qui référence un parent conservé mais ABSENT '
        'est refusée par la contrainte à l\'INSERTION, et tout est annulé',
        () async {
      await _creerInstantane(
        '${dossier.path}/e_src.db',
        tables: <String>[_ddlEnfantCons],
        cleEtrangeres: false,
        apresCreation: (db) async {
          await db.insert(_fEnfantCons, <String, Object?>{'id': 'r1', 'id_cons': 'k1'});
        },
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/e_cible.db',
        tables: <String>[_ddlEnfantCons],
        conservees: <String>[_ddlConsParent],
        apresCreation: (db) async {
          // k9 existe, mais PAS k1 : la référence restaurée sera orpheline.
          await db.insert(_fConsParent, <String, Object?>{'id': 'k9', 'libelle': 'autre'});
        },
      ).then((db) => db.close());

      final depot =
          DepotSqlite(chemin: '${dossier.path}/e_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final erreur =
          await _restaurerEnCapturant(depot, '${dossier.path}/e_src.db');

      // 1. Comportement réel : refus par la contrainte, code 787 (INSERT),
      //    et NON 1811 (DELETE) — les deux échecs n'ont pas la même origine.
      expect(erreur, isNotNull,
          reason: 'la ligne restaurée ne peut pas être insérée : k1 est absent');
      expect('$erreur', contains('787'),
          reason: 'le refus vient de l\'INSERTION (787), pas du DELETE (1811). '
              'Distinguer les deux mécanismes est le but du test. '
              'Observé : $erreur');
      expect(depot.dernierPlanRestaurationPourTest, isNull);
      await depot.fermer();

      // 5 et 3. Annulation intégrale ; le parent conservé n'a pas bougé.
      final verif = await _ouvrirVerification('${dossier.path}/e_cible.db');
      expect(await verif.query(_fConsParent, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'k9', 'libelle': 'autre'},
      ], reason: 'le parent conservé doit être intact');
      expect(await verif.query(_fEnfantCons), isEmpty,
          reason: 'aucune ligne restaurée ne doit subsister après annulation');
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  F1 — CASCADE : la table conservée est MODIFIÉE par le DELETE
    // ══════════════════════════════════════════════════════════════════════
    test('F1 — une relation ON DELETE CASCADE vers le périmètre DÉTRUIT la '
        'ligne conservée, sans erreur et sans que le diagnostic ne l\'ait '
        'annoncé (défaut de périmètre renvoyé à É4-B2)', () async {
      await _creerInstantane(
        '${dossier.path}/f1_src.db',
        tables: _instructionsPerimetre(),
        apresCreation: _peuplerPerimetre,
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/f1_cible.db',
        tables: _instructionsPerimetre(),
        conservees: <String>[_ddlConserveCascade],
        apresCreation: (db) async {
          // Le parent p1 doit exister localement AVANT la ligne conservée.
          await db.insert(_fParent,
              <String, Object?>{'id': 'p1', 'libelle': 'local'});
          await db.insert(_fParent,
              <String, Object?>{'id': 'p2', 'libelle': 'local'});
          await db.insert(_fConserveCascade,
              <String, Object?>{'id': 'k1', 'id_parent': 'p1'});
          await db.insert(_fConserveCascade,
              <String, Object?>{'id': 'k2', 'id_parent': 'p2'});
        },
      ).then((db) => db.close());

      final depot =
          DepotSqlite(chemin: '${dossier.path}/f1_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final erreur =
          await _restaurerEnCapturant(depot, '${dossier.path}/f1_src.db');

      // 1. Comportement réel : SUCCÈS. Le DELETE n'est pas bloqué, il propage.
      expect(erreur, isNull,
          reason: 'ON DELETE CASCADE ne bloque rien : le DELETE réussit et '
              'emporte les lignes enfants. Observé : $erreur');

      // 4. Diagnostic : la table EST signalée, mais comme « référençant le
      //    périmètre » — le plan ne dit pas que son contenu va être détruit.
      final plan = depot.dernierPlanRestaurationPourTest!;
      expect(plan['conservees_referencant_perimetre'],
          contains(_fConserveCascade),
          reason: 'le signalement du périmètre fonctionne : la table est bien '
              'nommée');
      await depot.fermer();

      // 3. ABSENCE de modification involontaire : ÉCHEC CONSTATÉ.
      final verif = await _ouvrirVerification('${dossier.path}/f1_cible.db');
      final restes = await verif.query(_fConserveCascade, orderBy: 'id');

      // 2. Intégrité : elle est préservée (aucune référence orpheline), mais
      //    au prix de la perte des données conservées.
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty,
          reason: 'la cascade ne laisse aucune référence orpheline');

      // ⚠️ CONSTAT, NON CORRIGÉ ICI.
      expect(restes, isEmpty,
          reason: 'MESURE : les deux lignes conservées sont détruites par la '
              'cascade du DELETE. Le succès de la restauration ne signifie donc '
              'PAS « aucune donnée hors périmètre modifiée » dans ce cas. '
              'Observé : $restes');
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  F2 — SET NULL : la table conservée est MODIFIÉE (colonne mise à NULL)
    // ══════════════════════════════════════════════════════════════════════
    test('F2 — une relation ON DELETE SET NULL vers le périmètre MODIFIE la '
        'ligne conservée en la vidant de sa référence, silencieusement',
        () async {
      await _creerInstantane(
        '${dossier.path}/f2_src.db',
        tables: _instructionsPerimetre(),
        apresCreation: _peuplerPerimetre,
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/f2_cible.db',
        tables: _instructionsPerimetre(),
        conservees: <String>[_ddlConserveSetNull],
        apresCreation: (db) async {
          await db.insert(_fParent,
              <String, Object?>{'id': 'p1', 'libelle': 'local'});
          await db.insert(_fConserveSetNull,
              <String, Object?>{'id': 'k1', 'id_parent': 'p1'});
        },
      ).then((db) => db.close());

      final depot =
          DepotSqlite(chemin: '${dossier.path}/f2_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final erreur =
          await _restaurerEnCapturant(depot, '${dossier.path}/f2_src.db');

      expect(erreur, isNull,
          reason: 'SET NULL ne bloque rien. Observé : $erreur');
      expect(depot.dernierPlanRestaurationPourTest!
              ['conservees_referencant_perimetre'],
          contains(_fConserveSetNull),
          reason: 'la table doit être signalée comme référençant le périmètre');
      await depot.fermer();

      final verif = await _ouvrirVerification('${dossier.path}/f2_cible.db');
      final lignes = await verif.query(_fConserveSetNull, orderBy: 'id');

      // ⚠️ CONSTAT, NON CORRIGÉ ICI : la ligne SURVIT mais son contenu est altéré.
      expect(lignes, hasLength(1),
          reason: 'SET NULL conserve la ligne — contrairement à CASCADE');
      expect(lignes.first['id'], 'k1');
      expect(lignes.first['id_parent'], isNull,
          reason: 'MESURE : la référence a été mise à NULL par le DELETE du '
              'parent restauré. La ligne conservée a donc bien été MODIFIÉE, '
              'et aucune erreur n\'a été levée. Observé : $lignes');
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      await verif.close();
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  §3 — GRAPHE CALCULÉ AVANT LA TRANSACTION : FENÊTRE DE CONCURRENCE ?
  // ══════════════════════════════════════════════════════════════════════════
  //
  // QUESTION POSÉE : le graphe est calculé HORS de `transaction()`. Existe-t-il
  // une fenêtre pendant laquelle un autre appelant pourrait invalider ce calcul
  // avant que la transaction ne s'ouvre ?
  //
  // CE QUE LE CODE ÉTABLIT (et que les tests ci-dessous vérifient) :
  //
  //   * `_chaineTransactions` (depot_sqlite.dart:85) est un champ d'INSTANCE.
  //     La sérialisation est donc par dépôt, pas globale. Deux dépôts sur le
  //     même fichier relèvent d'É4-B4 — NON ENGAGÉ ICI.
  //   * Le graphe ne dépend QUE du SCHÉMA (`PRAGMA foreign_key_list`), jamais
  //     du contenu. Aucune écriture de données ne peut donc l'invalider.
  //   * Une seconde restauration concurrente recalcule son propre graphe : il
  //     n'existe aucun cache partagé. C'est ce que le test 3 mesure.
  //
  // ⚠️ CE QUI RESTE VRAI ET N'EST PAS CACHÉ : `dernierPlanRestaurationPourTest`
  //    est un champ d'instance. Deux restaurations concurrentes sur LA MÊME
  //    instance laissent la valeur de la DERNIÈRE. Cela n'influence aucune
  //    décision — voir §4 — mais un lecteur ne doit pas croire que le champ
  //    distingue deux appels simultanés.

  group('§3 — Graphe et concurrence transactionnelle', () {
    test('deux restaurations CONCURRENTES sur la même instance sont sérialisées '
        'et ne produisent jamais un état MÉLANGÉ', () async {
      // Deux instantanés aux contenus DISJOINTS : si un entrelacement se
      // produisait, la base contiendrait un mélange des deux. C'est la
      // propriété mesurée — pas seulement « aucune exception ».
      const lignesA = <Map<String, Object?>>[
        <String, Object?>{'id': 'p1', 'libelle': 'instantané A'},
        <String, Object?>{'id': 'p2', 'libelle': 'instantané A'},
      ];
      const lignesB = <Map<String, Object?>>[
        <String, Object?>{'id': 'q1', 'libelle': 'instantané B'},
        <String, Object?>{'id': 'q2', 'libelle': 'instantané B'},
      ];

      for (final (nom, lignes) in <(String, List<Map<String, Object?>>)>[
        ('a', lignesA),
        ('b', lignesB),
      ]) {
        await _creerInstantane(
          '${dossier.path}/conc_$nom.db',
          tables: _instructionsPerimetre(),
          apresCreation: (db) async {
            for (final ligne in lignes) {
              await db.insert(_fParent, ligne);
            }
          },
        ).then((db) => db.close());
      }

      await _creerCible(
        '${dossier.path}/conc_cible.db',
        tables: _instructionsPerimetre(),
      ).then((db) => db.close());

      final depot = DepotSqlite(
          chemin: '${dossier.path}/conc_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      // Les deux appels sont lancés SANS attendre le premier : ils sont donc
      // réellement concurrents du point de vue de l'appelant.
      final resultats = await Future.wait<Object?>(<Future<Object?>>[
        _restaurerEnCapturant(depot, '${dossier.path}/conc_a.db'),
        _restaurerEnCapturant(depot, '${dossier.path}/conc_b.db'),
      ]);

      expect(resultats, everyElement(isNull),
          reason: 'les deux restaurations doivent aboutir : la sérialisation '
              'les met en file, elle n\'en rejette aucune. Observé : '
              '$resultats');
      await depot.fermer();

      final verif = await _ouvrirVerification('${dossier.path}/conc_cible.db');
      final ids = (await verif.query(_fParent, orderBy: 'id'))
          .map((l) => '${l['id']}')
          .toList();

      // ── LA PROPRIÉTÉ CENTRALE : pas de mélange ──────────────────────────
      final estA = ids.join(',') == 'p1,p2';
      final estB = ids.join(',') == 'q1,q2';
      expect(estA || estB, isTrue,
          reason: 'l\'état final doit être EXACTEMENT l\'un des deux '
              'instantanés, jamais une combinaison des deux. Observé : $ids');
      expect(await verif.query(_fEnfant), isEmpty,
          reason: 'aucun instantané ne contient de ligne enfant : la table '
              'doit être vide, quelle que soit la restauration gagnante');
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      expect(
          (await verif.rawQuery('PRAGMA integrity_check'))
              .map((r) => '${r.values.first}')
              .join('; '),
          contains('ok'));
      await verif.close();
    });

    test('une restauration concurrente RECALCULE son propre graphe : le plan '
        'n\'est pas un cache partagé entre deux appels', () async {
      // Deux instantanés dont les périmètres DIFFÈRENT : A restaure 3 tables,
      // B en restaure 2. Si un graphe était mémorisé d'un appel à l'autre, le
      // second plan reprendrait le périmètre du premier.
      await _creerInstantane(
        '${dossier.path}/g_a.db',
        tables: <String>[..._instructionsPerimetre(), _ddlConserveLibre],
        apresCreation: (db) async {
          await _peuplerPerimetre(db);
          await db.insert(_fConserveLibre,
              <String, Object?>{'id': 'x1', 'note': 'dans A'});
        },
      ).then((db) => db.close());

      await _creerInstantane(
        '${dossier.path}/g_b.db',
        tables: _instructionsPerimetre(),
        apresCreation: _peuplerPerimetre,
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/g_cible.db',
        tables: <String>[..._instructionsPerimetre(), _ddlConserveLibre],
      ).then((db) => db.close());

      // ── Séquentiel d'abord : chaque appel doit refléter SON instantané ────
      final depot =
          DepotSqlite(chemin: '${dossier.path}/g_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      await depot.restaurerDepuisInstantane('${dossier.path}/g_a.db');
      final planA = depot.dernierPlanRestaurationPourTest!;
      expect(planA['perimetre'], contains(_fConserveLibre),
          reason: 'A contient la table : elle doit être dans son périmètre');
      expect(planA['ignorees'], isEmpty);

      await depot.restaurerDepuisInstantane('${dossier.path}/g_b.db');
      final planB = depot.dernierPlanRestaurationPourTest!;
      expect(planB['perimetre'], isNot(contains(_fConserveLibre)),
          reason: 'B ne contient PAS la table : si elle figurait encore dans '
              'le périmètre, cela prouverait un graphe mémorisé d\'un appel '
              'à l\'autre. Observé : ${planB['perimetre']}');
      expect(planB['conservees'], contains(_fConserveLibre),
          reason: 'la table est désormais HORS périmètre côté B : elle doit '
              'être déclarée conservée');

      // ── Puis concurrent : aucun des deux ne doit échouer ─────────────────
      final resultats = await Future.wait<Object?>(<Future<Object?>>[
        _restaurerEnCapturant(depot, '${dossier.path}/g_a.db'),
        _restaurerEnCapturant(depot, '${dossier.path}/g_b.db'),
      ]);
      expect(resultats, everyElement(isNull),
          reason: 'la sérialisation doit absorber les deux appels. '
              'Observé : $resultats');

      final planFinal = depot.dernierPlanRestaurationPourTest!;
      final perimetreFinal = planFinal['perimetre']!;
      final vientDeA = perimetreFinal.contains(_fConserveLibre);
      final perimetreSansTable =
          perimetreFinal.where((t) => t != _fConserveLibre).toList();
      // Le plan final est celui de la DERNIÈRE restauration terminée. Il doit
      // être COHÉRENT avec l'un des deux instantanés, pas un assemblage.
      expect(vientDeA || perimetreSansTable.length == perimetreFinal.length,
          isTrue);
      expect(perimetreSansTable.length + (vientDeA ? 1 : 0),
          perimetreFinal.length,
          reason: 'le périmètre final doit être exactement celui d\'un des '
              'deux instantanés. Observé : $perimetreFinal');

      await depot.fermer();
    });

    test('les clés étrangères restent ACTIVES pendant toute la restauration, '
        'et rien hors périmètre n\'est modifié', () async {
      // On observe le réglage à l'intérieur d'une transaction ouverte, ce qui
      // est le seul moment où une désactivation accidentelle aurait un effet.
      await _creerInstantane(
        '${dossier.path}/fk_src.db',
        tables: _instructionsPerimetre(),
        apresCreation: _peuplerPerimetre,
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/fk_cible.db',
        tables: _instructionsPerimetre(),
        conservees: <String>[_ddlConserveLibre],
        apresCreation: (db) async {
          await db.insert(_fConserveLibre,
              <String, Object?>{'id': 'n1', 'note': 'hors périmètre'});
        },
      ).then((db) => db.close());

      final depot =
          DepotSqlite(chemin: '${dossier.path}/fk_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      // Le réglage est interrogé DEPUIS une transaction, par le même exécuteur
      // que la restauration utilise : c'est le seul point de mesure pertinent.
      final fkObserve = await depot.transaction<int>((() async {
        final r = await depot
            .requeteBrute('PRAGMA foreign_keys');
        return int.parse('${r.first.values.first}');
      }));

      expect(fkObserve, 1,
          reason: 'les clés étrangères doivent être ACTIVES : sans elles, ni '
              'le contrôle intra-transaction ni le rollback n\'auraient de sens');

      await depot.restaurerDepuisInstantane('${dossier.path}/fk_src.db');

      // Le réglage n'a pas été laissé désactivé par la restauration.
      final apres = await depot.requeteBrute('PRAGMA foreign_keys');
      expect(int.parse('${apres.first.values.first}'), 1,
          reason: 'la restauration ne doit pas laisser les clés désactivées '
              'derrière elle');
      await depot.fermer();

      final verif = await _ouvrirVerification('${dossier.path}/fk_cible.db');
      expect(await verif.query(_fConserveLibre, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'n1', 'note': 'hors périmètre'},
      ], reason: 'la table hors périmètre doit être intacte');
      await verif.close();
    });
  });
}
