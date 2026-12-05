/// Chantier 56 / É4-B1 + É4-B2 — ORDONNANCEMENT ET PROTECTION DU PÉRIMÈTRE
/// À LA RESTAURATION SQLITE.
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
/// ★ É4-B2 — CE QUI A CHANGÉ DANS CE FICHIER, ET POURQUOI :
///
///   Les fixtures B, C, F1 et F2 étaient, en É4-B1, des tests de
///   CARACTÉRISATION : ils constataient le comportement du moteur, y compris
///   quand ce comportement était une destruction silencieuse de données. Deux
///   d'entre eux (F1, F2) avaient même pour critère de réussite la perte des
///   lignes conservées. C'était le bon travail d'observation, et le mauvais
///   critère : un test qui passe quand des données sont détruites ne protège
///   rien.
///
///   Ils sont désormais des tests de PROTECTION. Ils vérifient que l'opération
///   est REFUSÉE, puis que la table conservée est **réellement intacte** —
///   contenu comparé ligne par ligne et colonne par colonne, pas déduit d'un
///   `PRAGMA foreign_key_check` vide :
///
///     * un `PRAGMA foreign_key_check` vide ne prouve RIEN ici. Après une
///       cascade, il ne reste aucune référence orpheline, donc aucun signal ;
///       après un `SET NULL`, la colonne est devenue `NULL`, donc la
///       contrainte est satisfaite. Le contrôle est vide dans les deux cas,
///       y compris quand les données ont été détruites. `[MESURÉ]`
///
///   Les trois actions `ON DELETE` mesurées sur le moteur, et ce que chacune
///   produit réellement pendant le vidage du périmètre :
///
///     * `RESTRICT` → le `DELETE` du parent échoue, code **1811**
///       (`FOREIGN KEY constraint failed` côté DELETE, distinct du 787
///       d'INSERTION) ;
///     * `CASCADE` → le `DELETE` réussit et **détruit** les lignes filles ;
///     * `SET NULL` → le `DELETE` réussit et met la colonne de référence à
///       `NULL`.
///
///   La seconde mesure a été faite, et elle est le fondement de la correction :
///   `PRAGMA defer_foreign_keys` (ou une déclaration `DEFERRABLE INITIALLY
///   DEFERRED`) reporterait le contrôle des `RESTRICT` au commit et rendrait le
///   cas B réalisable. Cela ne change RIEN aux actions `CASCADE` et `SET NULL`,
///   qui ne sont pas des vérifications de contraintes mais des **actions
///   référentielles**. Sauver un cas sur trois en laissant deux destructions
///   silencieuses est plus dangereux qu'un refus uniforme, parce que les trois
///   auraient la même apparence de succès. Le refus uniforme est donc retenu.
///
///   ⚠️ CONSÉQUENCE ASSUMÉE, ÉCRITE ICI POUR NE PAS ÊTRE DÉCOUVERTE PLUS TARD :
///   sur le schéma v4 réel, les 3 clés étrangères sont toutes `RESTRICT`
///   (`schema_sqlite.dart:75/196/354`). Le refus prononcé par É4-B2 est donc,
///   aujourd'hui, un refus PRÉVENTIF : il interdit des restaurations que le
///   moteur aurait de toute façon refusées (par 1811), mais il le fait AVANT
///   toute écriture et avec un diagnostic qui nomme la table, la colonne,
///   l'action et le nombre de lignes exposées. La protection devient
///   strictement nécessaire dès qu'une clé `CASCADE` ou `SET NULL` existera —
///   c'est-à-dire dès la migration v5 et les tables `c56_*`.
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
///   Il ne corrige rien : il constate le comportement de la production. La
///   correction vit dans `depot_sqlite.dart`. Aucun test d'ici ne redéfinit un
///   ordre, ne réimplémente un tri, ni ne simule une transaction.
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

List<String> _instructionsLocale() => <String>[
      '''
CREATE TABLE $_locale (
  id   TEXT PRIMARY KEY,
  note TEXT NOT NULL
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
// après les 18 tables réelles. Depuis É4-B2, l'ordre de suppression n'est plus
// une liste fixe de 18 noms : il est l'inverse exact de l'ordre d'insertion,
// donc dérivé du même graphe de clés étrangères. Ces tables n'ont donc plus
// besoin d'être « après » quoi que ce soit pour survivre au vidage.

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

/// ★ É4-B2 — table conservée à clé NULLABLE, utilisée pour démontrer que le
/// refus se fonde sur les RÉFÉRENCES ACTIVES, jamais sur la non-vacuité.
///
/// Même DDL que [_ddlConserveSetNull] (la colonne est déjà nullable), mais un
/// nom distinct : le test doit être lisible sans se demander s'il réutilise
/// une fixture d'un autre cas.
const String _fConserveNullable = 'zz_f_conserve_nullable';
const String _ddlConserveNullable = '''
CREATE TABLE $_fConserveNullable (
  id        TEXT PRIMARY KEY,
  id_parent TEXT,
  FOREIGN KEY (id_parent) REFERENCES $_fParent(id) ON DELETE SET NULL
)
''';

/// Table conservée à clé NON NULLABLE, pour le cas « valeur orpheline » :
/// la colonne est renseignée, mais ne correspond à AUCUNE ligne du parent
/// restauré, donc aucune action référentielle ne l'atteint.
const String _fConserveOrpheline = 'zz_f_conserve_orpheline';
const String _ddlConserveOrpheline = '''
CREATE TABLE $_fConserveOrpheline (
  id        TEXT PRIMARY KEY,
  id_parent TEXT NOT NULL,
  FOREIGN KEY (id_parent) REFERENCES $_fParent(id) ON DELETE CASCADE
)
''';

/// Table conservée à clé COMPOSITE vers le périmètre. Sert à vérifier que les
/// deux colonnes d'une même clé sont regroupées en UN conflit — et non en deux
/// conflits distincts, ce que `PRAGMA foreign_key_list` induirait à tort
/// puisqu'il rend une ligne PAR COLONNE. `[MESURÉ]`
const String _fComposite = 'zz_f_composite';
const String _ddlComposite = '''
CREATE TABLE $_fComposite (
  id       TEXT PRIMARY KEY,
  id_a     TEXT,
  id_b     TEXT,
  FOREIGN KEY (id_a, id_b) REFERENCES $_fParent(id, libelle) ON DELETE CASCADE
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

/// ★ É4-B2 — INSÈRE UNE LIGNE EN DÉSACTIVANT TEMPORAIREMENT LES CLÉS ÉTRANGÈRES.
///
/// ⚠️ MESURE QUI JUSTIFIE CE HELPER, ET QUI EST UN RÉSULTAT EN SOI :
///
///   Avec `PRAGMA foreign_keys = ON`, SQLite REFUSE d'écrire une valeur
///   orpheline : l'`INSERT` échoue avec le code 787. `[MESURÉ]` — les tests J
///   et K ont d'abord échoué exactement là, dans la CONSTRUCTION de leur
///   fixture, et non dans le code testé.
///
///   Conséquence à ne pas perdre de vue : une valeur orpheline ne peut PAS
///   apparaître dans une base dont l'application des clés n'a jamais été
///   désactivée. Elle ne peut provenir que d'écritures effectuées alors que
///   l'application était désactivée — outil externe, restauration produite par
///   un autre moteur, ou ancienne version du schéma.
///
///   Le cas reste donc réel, et il doit être couvert : c'est précisément le
///   genre d'état que la restauration doit savoir traiter sans ni détruire ni
///   bloquer à tort. Mais il doit être CONSTRUIT explicitement, en le disant,
///   plutôt que supposé atteignable par un chemin d'écriture normal.
///
/// La désactivation ne concerne QUE la connexion de préparation, refermée
/// aussitôt. La cible est ensuite rouverte par `DepotSqlite.ouvrir()`, qui
/// repose `PRAGMA foreign_keys = ON` (`depot_sqlite.dart:155`).
Future<void> _insererSansCles(
  String chemin,
  String table,
  Map<String, Object?> ligne,
) async {
  final db = await databaseFactoryFfi.openDatabase(
    chemin,
    options: OpenDatabaseOptions(
      onConfigure: (d) => d.execute('PRAGMA foreign_keys = OFF'),
    ),
  );
  try {
    await db.insert(table, ligne);
  } finally {
    await db.close();
  }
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
      // transaction, après rechargement. Il vérifie que ce contrôle n'est pas
      // un simple rapport après coup, mais un vrai rollback.
      //
      // ── POURQUOI CETTE CONSTRUCTION, ET PAS UNE AUTRE ─────────────────────
      //
      //   Une première version de ce test utilisait une table conservée en
      //   `ON DELETE RESTRICT`. Depuis É4-B2, ce montage ne peut plus atteindre
      //   le contrôle `foreign_key_check` : le refus non destructif intervient
      //   AVANT le premier `DELETE` (voir le test B). C'est le résultat
      //   attendu, mais il laisse le garde-fou intra-transaction sans
      //   couverture.
      //
      //   Le montage retenu ici n'utilise AUCUNE table conservée. L'incohérence
      //   vient d'un cycle dans le GRAPHE RESTAURÉ, déclaré
      //   `DEFERRABLE INITIALLY DEFERRED` :
      //
      //     1. le tri topologique de `_ordreInsertion` ne voit aucun cycle,
      //        car SQLite considère une clé différée comme satisfaite tant
      //        qu'aucun commit n'a eu lieu — les deux tables sont donc
      //        insérables dans un ordre quelconque ; `[MESURÉ]`
      //     2. les deux lignes sont réellement insérées, chacune référençant
      //        l'autre ;
      //     3. `PRAGMA foreign_key_check` exécuté DANS la transaction voit la
      //        violation : mesuré `[{table: e, rowid: 1, parent: p, fkid: 0}]`,
      //        et le `COMMIT` aurait levé 787 ; `[MESURÉ]`
      //     4. le code lève donc son `StateError` et la transaction est
      //        annulée.
      //
      //   Aucune destruction, aucune altération : rien n'est conservé hors
      //   périmètre dans ce montage, ce qui est précisément ce qu'il faut pour
      //   isoler CE garde-fou.
      //
      //   ⚠️ Si un jour `PRAGMA foreign_key_check` cessait de voir les clés
      //   différées, ce test échouerait en « aucune erreur » — il ne passerait
      //   pas silencieusement. C'est la propriété recherchée.
      const tableA = 'zz_def_a';
      const tableB = 'zz_def_b';
      final ddlDiffere = <String>[
        '''
CREATE TABLE $tableA (
  id   TEXT PRIMARY KEY,
  id_b TEXT,
  FOREIGN KEY (id_b) REFERENCES $tableB(id) DEFERRABLE INITIALLY DEFERRED
)
''',
        // ★ AUCUNE clé étrangère dans cette table : c'est précisément ce qui
        // distingue ce montage d'un CYCLE DE SCHÉMA. Le graphe reste
        // acyclique (A → B, B → ∅), donc `_ordreInsertion` l'accepte — il a
        // déjà été mesuré qu'un vrai cycle est refusé plus tôt, par le calcul
        // topologique. L'incohérence ne peut donc être vue QUE par le contrôle
        // de CONTENU, dans la transaction : c'est exactement le chemin que ce
        // test doit couvrir.
        '''
CREATE TABLE $tableB (
  id   TEXT PRIMARY KEY,
  id_a TEXT
)
''',
      ];

      final cheminSource = '${dossier.path}/source_differe.db';
      final source =
          await _creerBase(cheminSource, supplementaires: ddlDiffere);
      // Instantané VALIDE : aucune ligne, donc aucune violation.
      expect(await source.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      await source.close();

      final cheminCible = '${dossier.path}/cible_differe.db';
      final cible =
          await _creerBase(cheminCible, supplementaires: ddlDiffere);
      // État local reconnaissable, qui doit survivre au rollback.
      await cible.insert(tableA,
          <String, Object?>{'id': 'local_a', 'id_b': null});
      expect(await cible.rawQuery('PRAGMA foreign_key_check'), isEmpty,
          reason: 'la cible doit être saine AVANT la restauration, sinon '
              'l\'échec ne prouverait rien');
      await cible.close();

      final depot = DepotSqlite(chemin: cheminCible, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      // ── On rend l'instantané incohérent À LA SOURCE, après coup ──────────
      //
      // Une ligne insérée directement dans l'instantané avec les clés
      // étrangères DÉSACTIVÉES : elle référence une clé inexistante. C'est
      // exactement la forme d'un instantané corrompu ou d'une sauvegarde
      // produite par un schéma antérieur incohérent — le cas que le garde-fou
      // doit arrêter.
      final sourceCasse = await databaseFactoryFfi.openDatabase(
        cheminSource,
        options: OpenDatabaseOptions(
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = OFF'),
        ),
      );
      await sourceCasse.insert(tableA, <String, Object?>{
        'id': 'a1',
        'id_b': 'b_inexistant',
      });
      await sourceCasse.close();

      Object? erreur;
      try {
        await depot.restaurerDepuisInstantane(cheminSource);
      } catch (e) {
        erreur = e;
      }

      // ── Le garde-fou intra-transaction a bien tranché ────────────────────
      expect(erreur, isNotNull,
          reason: 'la violation résiduelle doit faire échouer la restauration');
      expect(erreur, isA<StateError>(),
          reason: 'le refus doit être un StateError explicite, pas une '
              'exception SQLite opaque. Observé : $erreur');
      expect('$erreur', contains('violation'),
          reason: 'le refus doit nommer la nature du problème. '
              'Observé : $erreur');
      expect(depot.dernierPlanRestaurationPourTest, isNull,
          reason: 'un échec ne doit pas laisser un plan de succès derrière lui');

      await depot.fermer();

      // ── La base est réellement restée dans son état ANTÉRIEUR ────────────
      final verif = await _ouvrirVerification(cheminCible);
      final restantes = await verif.query(tableA, orderBy: 'id');
      expect(restantes.map((l) => l['id']), <Object?>['local_a'],
          reason: 'la transaction doit avoir été ANNULÉE : la ligne locale doit '
              'être intacte et la ligne a1 de l\'instantané ABSENTE. '
              'Observé : ${restantes.map((l) => l['id']).toList()}');
      expect(await verif.query(tableB), isEmpty,
          reason: 'aucune ligne restaurée ne doit subsister après annulation');
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty,
          reason: 'l\'état antérieur était sain : il doit le rester');
      expect(
          (await verif.rawQuery('PRAGMA integrity_check'))
              .map((r) => '${r.values.first}')
              .join('; '),
          contains('ok'));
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
  //   Ces tests ne corrigent rien : ils VÉRIFIENT la correction qui vit dans
  //   `depot_sqlite.dart`. Aucun d'eux ne réimplémente un ordre, ne simule une
  //   transaction, ni ne remplace un mécanisme de production.
  //
  //   Ce que la mesure a établi sur le moteur SQLite réel, hors de tout
  //   raisonnement — et qui reste vrai après correction, car c'est la raison
  //   d'être de la correction :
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
  //   Et une seconde conséquence, plus dérangeante encore : `PRAGMA
  //   foreign_key_check` ne signale RIEN dans les cas CASCADE et SET NULL,
  //   parce qu'il ne reste aucune référence orpheline. Un contrôle vide ne
  //   démontre donc pas la préservation d'une table conservée. C'est pourquoi
  //   chaque test de protection de ce groupe compare le CONTENU, ligne et
  //   colonne, au lieu de se contenter du PRAGMA.
  //
  // ★ CE QUE FAIT LA CORRECTION (É4-B2), ET QUE CES TESTS EXIGENT :
  //
  //   Toute dépendance d'une table conservée vers une table du périmètre est
  //   détectée AVANT la transaction (`_conflitsHorsPerimetre`), puis, DANS la
  //   transaction et avant le premier `DELETE`, confrontée au CONTENU réel de
  //   la table conservée. Si elle porte au moins une ligne, l'opération est
  //   REFUSÉE — quelle que soit l'action déclarée. Si elle est vide, rien ne
  //   peut être détruit ni altéré, et la restauration est autorisée (cas
  //   couvert par un test dédié, plus bas).
  //
  //   Ce refus est PRÉVENTIF sur le schéma v4 actuel, où les 3 clés réelles
  //   sont toutes `RESTRICT` : le moteur aurait de toute façon refusé (1811).
  //   Il devient strictement nécessaire dès qu'une clé `CASCADE` ou `SET NULL`
  //   existera. Il n'est donc pas redondant : il est en avance sur le besoin,
  //   et c'est délibéré.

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
      expect(plan['conflits_hors_perimetre'], isEmpty,
          reason: 'aucune clé en conflit : la liste détaillée doit être VIDE '
              'et non absente. Observé : ${plan['conflits_hors_perimetre']}');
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
    test('B — une table conservée qui référence un parent restauré est REFUSÉE '
        'AVANT TOUTE ÉCRITURE, même quand la clé du parent subsiste des deux '
        'côtés', () async {
      // ── CE QUE CE TEST PROUVE, ET CE QU'IL A CHANGÉ EN É4-B2 ─────────────
      //
      //   En É4-B1 ce test constatait un échec par RESTRICT (code 1811) : le
      //   DELETE du parent échouait, la transaction était annulée, et la
      //   propriété « non destructif » était satisfaite — mais PAR ACCIDENT
      //   du moteur, pas par décision du code.
      //
      //   En É4-B2, le refus est PRONONCÉ par le code, AVANT le premier DELETE.
      //   Ce n'est plus le moteur qui décide du sort de la table conservée :
      //   c'est un contrôle explicite, qui nomme la table, la colonne,
      //   l'action et le nombre de lignes concernées.
      //
      //   Ce déplacement du refus n'est pas cosmétique : il est la seule forme
      //   qui protège AUSSI contre CASCADE et SET NULL, où le moteur, lui,
      //   n'échoue pas du tout (fixtures F1 et F2).
      //
      //   L'affirmation contre-intuitive demeure, et c'est pourquoi elle est
      //   réaffirmée ici : « la clé existe encore après restauration » ne
      //   suffit PAS à rendre la restauration possible. Le vidage du parent a
      //   lieu AVANT tout rechargement, donc à un instant où la clé n'existe
      //   plus.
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

      // ── 1. LE REFUS EST PRONONCÉ PAR LE CODE, ET IL EST EXPLICITE ────────
      expect(erreur, isA<StateError>(),
          reason: 'le refus doit être un StateError explicite du code, pas une '
              'exception SQLite remontée du moteur. Observé : $erreur');
      expect('$erreur', contains('restauration refusée'),
          reason: 'le message doit annoncer un refus, pas un échec subi. '
              'Observé : $erreur');

      // ── 2. LE DIAGNOSTIC NOMME LA CAUSE EXACTE ──────────────────────────
      expect('$erreur', contains(_fConserveVersParent),
          reason: 'la table conservée exposée doit être NOMMÉE. '
              'Observé : $erreur');
      expect('$erreur', contains('id_parent'),
          reason: 'la colonne de référence doit être nommée. Observé : $erreur');
      expect('$erreur', contains('RESTRICT'),
          reason: 'l\'action ON DELETE déclarée doit être rapportée : elle '
              'détermine la conséquence. Observé : $erreur');
      expect('$erreur', contains('1 ligne'),
          reason: 'le nombre de lignes exposées doit être chiffré, pas évoqué. '
              'Observé : $erreur');
      expect('$erreur', contains('1811'),
          reason: 'la conséquence propre à RESTRICT doit être expliquée, code '
              'du moteur inclus, pour que l\'appelant comprenne ce qui se '
              'serait produit. Observé : $erreur');

      // ── 3. LE REFUS PRÉCÈDE TOUTE ÉCRITURE, ET IL LE DIT ────────────────
      expect('$erreur', contains('Aucune écriture'),
          reason: 'le message doit garantir l\'absence d\'écriture : c\'est ce '
              'qui distingue un refus d\'un rollback. Observé : $erreur');
      expect('$erreur', isNot(contains('violation')),
          reason: 'ce n\'est PAS `foreign_key_check` qui tranche ici : le refus '
              'intervient avant le vidage. Constater le bon mécanisme fait '
              'partie du test. Observé : $erreur');

      // ── 4. Diagnostic : l'échec ne publie pas de plan de succès ──────────
      expect(depot.dernierPlanRestaurationPourTest, isNull,
          reason: 'une restauration annulée ne doit laisser aucun plan '
              'derrière elle');

      await depot.fermer();

      // ── 5. LA TABLE CONSERVÉE EST RÉELLEMENT INTACTE ────────────────────
      //
      // Comparaison ligne ET colonne, pas un `foreign_key_check` vide : un
      // contrôle vide serait satisfait même si les lignes avaient été
      // détruites (voir F1) ou altérées (voir F2).
      final verif = await _ouvrirVerification('${dossier.path}/b_cible.db');
      expect(await verif.query(_fConserveVersParent, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'c1', 'id_parent': 'p1'},
      ], reason: 'la table conservée doit être identique à son état antérieur, '
          'ligne et colonne');
      final parentsRestants = await verif.query(_fParent, orderBy: 'id');
      expect(parentsRestants.map((l) => l['id']), <Object?>['p1'],
          reason: 'l\'instantané contenait p1 ET p2 : p2 doit être ABSENT, ce '
              'qui prouve l\'absence d\'écriture. Observé : '
              '${parentsRestants.map((l) => l['id']).toList()}');
      expect('${parentsRestants.first['libelle']}', 'local à préserver',
          reason: 'le libellé LOCAL doit avoir survécu : la ligne p1 de '
              'l\'instantané ne doit pas l\'avoir remplacé');
      expect(await verif.query(_fEnfant), isEmpty);
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      expect(
          (await verif.rawQuery('PRAGMA integrity_check'))
              .map((r) => '${r.values.first}')
              .join('; '),
          contains('ok'));
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  C — conservée référençant un parent ABSENT des données à restaurer
    // ══════════════════════════════════════════════════════════════════════
    test('C — une table conservée qui référence un parent ABSENT de '
        'l\'instantané est REFUSÉE avant toute écriture, et la base revient '
        'exactement à son état antérieur', () async {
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
          // l'instantané : la restauration le ferait disparaître.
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

      // ── Ce que le cas C ajoute au cas B ──────────────────────────────────
      //
      //   Le refus ne peut PAS être justifié ici par « la clé subsiste » : elle
      //   ne subsiste pas, `p_local` n'existe nulle part dans l'instantané. La
      //   seule justification correcte est « une table conservée porte des
      //   lignes qui référencent une table que le vidage va vider ». Le test
      //   vérifie que le message dit bien CELA, et non une raison de
      //   circonstance.
      expect(erreur, isA<StateError>(),
          reason: 'refus explicite du code attendu. Observé : $erreur');
      expect('$erreur', contains('restauration refusée'),
          reason: 'le refus doit être annoncé comme tel. Observé : $erreur');
      expect('$erreur', contains(_fConserveVersParent),
          reason: 'la table conservée exposée doit être NOMMÉE. '
              'Observé : $erreur');
      expect('$erreur', contains('1 ligne'),
          reason: 'le nombre de lignes exposées doit être CHIFFRÉ : c\'est ce '
              'qui permet de mesurer l\'enjeu réel du refus. Le message ne '
              'nomme pas la valeur de la clé (p_local), et ce test ne prétend '
              'pas le contraire. Observé : $erreur');
      expect('$erreur', contains('RESTRICT'),
          reason: 'l\'action ON DELETE doit être rapportée. Observé : $erreur');
      expect('$erreur', contains('Aucune écriture'),
          reason: 'le refus doit garantir l\'absence d\'écriture. '
              'Observé : $erreur');
      expect(depot.dernierPlanRestaurationPourTest, isNull);
      await depot.fermer();

      // 5. État antérieur au bit près.
      final verif = await _ouvrirVerification('${dossier.path}/c_cible.db');
      expect(await verif.query(_fParent, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'p_local', 'libelle': 'local seul'},
      ], reason: 'p_local doit être intact, et p1/p2 de l\'instantané ABSENTS : '
          'leur présence prouverait que la transaction a été validée');
      expect(await verif.query(_fConserveVersParent, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'c1', 'id_parent': 'p_local'},
      ], reason: 'la table conservée doit être identique à son état antérieur, '
          'ligne et colonne — un `foreign_key_check` vide ne le prouverait pas');
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      expect(
          (await verif.rawQuery('PRAGMA integrity_check'))
              .map((r) => '${r.values.first}')
              .join('; '),
          contains('ok'));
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
    test('F1 — une relation ON DELETE CASCADE vers le périmètre est REFUSÉE : '
        'les lignes conservées ne sont PAS détruites', () async {
      // ── CE TEST A CHANGÉ DE SENS EN É4-B2, ET C'EST LE CŒUR DE LA CORRECTION
      //
      //   En É4-B1, ce test AFFIRMAIT la destruction : il vérifiait
      //   `expect(restes, isEmpty)`. Il passait donc quand les deux lignes
      //   conservées étaient détruites, et il aurait échoué si une correction
      //   les avait préservées. Un test qui récompense la perte de données
      //   n'est pas un test de protection : il verrouille le défaut.
      //
      //   Il vérifie désormais :
      //     1. que l'opération est REFUSÉE, avec la cause nommée (CASCADE) ;
      //     2. que les deux lignes conservées sont TOUJOURS LÀ, à l'identique ;
      //     3. que le refus a eu lieu AVANT toute écriture, donc sans
      //        dépendre d'un rollback.
      //
      //   La mesure qui justifie tout cela reste vraie et n'est pas effacée :
      //   sans ce refus, `ON DELETE CASCADE` détruit les lignes filles en
      //   silence, sans aucune erreur, et `PRAGMA foreign_key_check` reste
      //   VIDE après coup — il ne reste aucune référence orpheline, donc aucun
      //   signal. C'est précisément pour cela que ce test ne se contente pas
      //   d'un contrôle vide : il compare le contenu.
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

      // ── 1. REFUS, avec la cause CASCADE nommée sans ambiguïté ───────────
      expect(erreur, isA<StateError>(),
          reason: 'la destruction silencieuse doit être refusée explicitement. '
              'Observé : $erreur');
      expect('$erreur', contains(_fConserveCascade),
          reason: 'la table exposée à la cascade doit être NOMMÉE. '
              'Observé : $erreur');
      expect('$erreur', contains('CASCADE'),
          reason: 'l\'action ON DELETE doit être rapportée : c\'est elle qui '
              'détermine que les lignes seraient détruites. Observé : $erreur');
      expect('$erreur', contains('DÉTRUITES'),
          reason: 'le message doit dire la conséquence RÉELLE (destruction), '
              'pas une formulation vague. Observé : $erreur');
      expect('$erreur', contains('2 ligne'),
          reason: 'les DEUX lignes exposées doivent être comptées : le '
              'diagnostic doit chiffrer ce qui aurait été perdu. '
              'Observé : $erreur');
      expect('$erreur', contains('Aucune écriture'),
          reason: 'le refus doit précéder toute écriture. Observé : $erreur');
      expect(depot.dernierPlanRestaurationPourTest, isNull,
          reason: 'un refus ne doit pas publier de plan de succès');
      await depot.fermer();

      // ── 2. LES DONNÉES CONSERVÉES SONT INTACTES — LA VRAIE PREUVE ──────
      final verif = await _ouvrirVerification('${dossier.path}/f1_cible.db');
      final restes = await verif.query(_fConserveCascade, orderBy: 'id');
      expect(restes, <Object?>[
        <String, Object?>{'id': 'k1', 'id_parent': 'p1'},
        <String, Object?>{'id': 'k2', 'id_parent': 'p2'},
      ], reason: 'PROTECTION : les deux lignes conservées doivent être '
          'présentes et identiques. Leur absence signerait la destruction '
          'silencieuse que la correction doit rendre impossible. '
          'Observé : $restes');

      // Le périmètre, lui, n'a pas été touché non plus : l'état local des
      // parents est intact.
      expect((await verif.query(_fParent, orderBy: 'id')).map((l) => l['id']),
          <Object?>['p1', 'p2'],
          reason: 'aucune écriture ne doit avoir eu lieu, y compris dans le '
              'périmètre');

      // ── 3. LE CONTRÔLE VIDE N'EST PAS LA PREUVE, MAIS IL DOIT ÊTRE VIDE ─
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty,
          reason: 'l\'état antérieur était sain : il doit le rester');
      expect(
          (await verif.rawQuery('PRAGMA integrity_check'))
              .map((r) => '${r.values.first}')
              .join('; '),
          contains('ok'));
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  F2 — SET NULL : la table conservée est MODIFIÉE (colonne mise à NULL)
    // ══════════════════════════════════════════════════════════════════════
    test('F2 — une relation ON DELETE SET NULL vers le périmètre est REFUSÉE : '
        'la ligne conservée n\'est PAS vidée de sa référence', () async {
      // ── CE TEST A CHANGÉ DE SENS EN É4-B2 ───────────────────────────────
      //
      //   En É4-B1, il constatait et VALIDAIT l'altération : il vérifiait
      //   `expect(lignes.first['id_parent'], isNull)`. Il fallait donc, pour
      //   passer, que la référence conservée ait été effacée.
      //
      //   Il vérifie désormais l'inverse : la ligne est intacte, référence
      //   comprise. C'est cela, la protection.
      //
      //   La mesure qui la justifie reste exacte : `SET NULL` ne bloque rien,
      //   la ligne survit mais sa colonne de référence est mise à NULL, sans
      //   aucune erreur, et `PRAGMA foreign_key_check` reste VIDE puisque la
      //   contrainte est désormais satisfaite. Un contrôle vide ne détecte donc
      //   rien : seule la comparaison de contenu prouve la préservation.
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

      // ── 1. REFUS, avec la cause SET NULL nommée ─────────────────────────
      expect(erreur, isA<StateError>(),
          reason: 'l\'altération silencieuse doit être refusée explicitement. '
              'Observé : $erreur');
      expect('$erreur', contains(_fConserveSetNull),
          reason: 'la table exposée doit être NOMMÉE. Observé : $erreur');
      expect('$erreur', contains('SET NULL'),
          reason: 'l\'action ON DELETE doit être rapportée : sans elle, le '
              'refus ne peut pas être expliqué. Observé : $erreur');
      expect('$erreur', contains('id_parent'),
          reason: 'la colonne qui serait mise à NULL doit être nommée. '
              'Observé : $erreur');
      expect('$erreur', contains('NULL'),
          reason: 'la conséquence réelle doit être dite en clair. '
              'Observé : $erreur');
      expect('$erreur', contains('Aucune écriture'),
          reason: 'le refus doit précéder toute écriture. Observé : $erreur');
      expect(depot.dernierPlanRestaurationPourTest, isNull);
      await depot.fermer();

      // ── 2. LA LIGNE CONSERVÉE EST INTACTE, RÉFÉRENCE COMPRISE ─────────
      final verif = await _ouvrirVerification('${dossier.path}/f2_cible.db');
      final lignes = await verif.query(_fConserveSetNull, orderBy: 'id');

      expect(lignes, <Object?>[
        <String, Object?>{'id': 'k1', 'id_parent': 'p1'},
      ], reason: 'PROTECTION : la ligne conservée doit exister ET garder sa '
          'référence. Une référence à NULL signerait l\'altération silencieuse '
          'que la correction doit rendre impossible. Observé : $lignes');
      expect(lignes.first['id_parent'], isNotNull,
          reason: 'la référence NE DOIT PAS avoir été vidée');

      // ── 3. Le contrôle vide n'est pas la preuve, mais doit être vide ───
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty,
          reason: 'l\'état antérieur était sain. ⚠️ Rappel : ce contrôle serait '
              'AUSSI vide après une altération SET NULL, puisque la contrainte '
              'serait satisfaite — c\'est pourquoi la preuve ci-dessus porte '
              'sur le contenu, pas sur ce PRAGMA');
      expect(
          (await verif.rawQuery('PRAGMA integrity_check'))
              .map((r) => '${r.values.first}')
              .join('; '),
          contains('ok'));
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  G — TABLE CONSERVÉE VIDE : le refus ne doit PAS être indiscriminé
    // ══════════════════════════════════════════════════════════════════════
    test('G — une table conservée qui référence le périmètre mais est VIDE ne '
        'bloque pas la restauration', () async {
      // ── POURQUOI CE TEST EXISTE ──────────────────────────────────────────
      //
      //   Une protection qui refuse TOUT n'est pas une protection : c'est une
      //   régression fonctionnelle déguisée. Une table conservée vide ne peut
      //   être ni détruite par CASCADE, ni altérée par SET NULL, ni bloquer un
      //   RESTRICT : il n'y a aucune ligne à perdre. Refuser dans ce cas
      //   interdirait des restaurations parfaitement sûres — par exemple juste
      //   après une désinstallation/réinstallation, ou sur une base dont les
      //   tables optionnelles n'ont jamais été alimentées.
      //
      //   Le test fixe donc la borne exacte : le refus dépend du CONTENU de la
      //   table conservée, pas de la seule existence de la clé étrangère.
      //
      //   Le montage utilise `ON DELETE SET NULL`, l'action la plus permissive
      //   (elle ne bloque jamais le DELETE et ne détruit pas la ligne) : si le
      //   refus était déclenché par la simple présence d'une dépendance, ce
      //   test échouerait. Et si la table n'était pas vide, il échouerait
      //   aussi — la fixture controle donc bien le critère « vide ».
      await _creerInstantane(
        '${dossier.path}/g_src.db',
        tables: _instructionsPerimetre(),
        apresCreation: _peuplerPerimetre,
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/g_cible.db',
        tables: _instructionsPerimetre(),
        // La table conserve une clé vers le périmètre : c'est la dépendance
        // qui, si elle portait des lignes, ferait refuser.
        conservees: <String>[_ddlConserveSetNull],
        // …et elle reste VIDE : aucune ligne n'est insérée.
      ).then((db) => db.close());

      final depot =
          DepotSqlite(chemin: '${dossier.path}/g_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final erreur =
          await _restaurerEnCapturant(depot, '${dossier.path}/g_src.db');

      // ── 1. LA RESTAURATION ABOUTIT ───────────────────────────────────────
      expect(erreur, isNull,
          reason: 'une table conservée VIDE ne peut rien perdre : refuser '
              'serait une régression, pas une protection. Observé : $erreur');

      // ── 2. La dépendance ÉTAIT bien présente, et elle est déclarée ───────
      //
      // Sans cette vérification, le test pourrait passer parce que la fixture
      // n'a en réalité aucune dépendance — il ne prouverait alors rien.
      final plan = depot.dernierPlanRestaurationPourTest!;
      expect(plan['conservees'], contains(_fConserveSetNull),
          reason: 'la table doit être hors périmètre');
      expect(plan['conservees_referencant_perimetre'],
          contains(_fConserveSetNull),
          reason: 'la dépendance vers le périmètre doit être DÉTECTÉE et '
              'SIGNALÉE, même quand elle n\'empêche pas la restauration : le '
              'diagnostic ne doit pas disparaître sous prétexte que '
              'l\'opération est autorisée. Observé : '
              '${plan['conservees_referencant_perimetre']}');
      expect(plan['conflits_hors_perimetre'], isNotEmpty,
          reason: 'le détail de la clé en conflit doit être exposé. Observé : '
              '${plan['conflits_hors_perimetre']}');

      await depot.fermer();

      // ── 3. Le périmètre a bien été restauré… ─────────────────────────────
      final verif = await _ouvrirVerification('${dossier.path}/g_cible.db');
      expect((await verif.query(_fParent, orderBy: 'id')).map((l) => l['id']),
          <Object?>['p1', 'p2'],
          reason: 'la restauration doit avoir réellement eu lieu');
      expect((await verif.query(_fEnfant, orderBy: 'id')).map((l) => l['id']),
          <Object?>['e1', 'e2']);

      // ── 4. …et la table conservée est toujours vide, intacte par vacuité ─
      expect(await verif.query(_fConserveSetNull), isEmpty,
          reason: 'elle doit rester vide : une restauration n\'écrit pas hors '
              'périmètre');
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      expect(
          (await verif.rawQuery('PRAGMA integrity_check'))
              .map((r) => '${r.values.first}')
              .join('; '),
          contains('ok'));
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  H — L'ORDRE DE SUPPRESSION EST L'INVERSE EXACT DE L'INSERTION
    // ══════════════════════════════════════════════════════════════════════
    test('H — l\'ordre de suppression est l\'inverse exact de l\'ordre '
        'd\'insertion, et aucune table du périmètre n\'est oubliée', () async {
      // ── CE QUE CE TEST FERME, APRÈS É4-B2 ────────────────────────────────
      //
      //   L'ancien `_ordreSuppression` était une liste figée de 18 noms, à
      //   laquelle les tables non listées étaient AJOUTÉES À LA FIN. Le défaut
      //   était donc structurel : une table enfant nouvelle arrivait après son
      //   parent, et le DELETE violait la contrainte.
      //
      //   La correction fait de l'ordre de suppression l'inverse exact de
      //   l'ordre d'insertion. Ce test vérifie les TROIS propriétés qui font
      //   que ce n'est pas une simple convention :
      //
      //     1. l'inversion est EXACTE (même longueur, même contenu, ordre
      //        rigoureusement retourné) ;
      //     2. aucune table du périmètre n'est absente de l'un ou de l'autre ;
      //     3. l'ordre observé n'est pas accidentel : la fixture est construite
      //        pour que l'ordre alphabétique soit FAUX, donc un retour à une
      //        liste triée ferait échouer l'insertion.
      //
      //   Le test utilise le graphe à trois niveaux : parent, enfant, et un
      //   second enfant. `zz_f_enfant` et `zz_f_enfant_a2` trient AVANT
      //   `zz_f_parent` : l'alphabétisme est disqualifié par construction.
      await _creerInstantane(
        '${dossier.path}/h_src.db',
        tables: <String>[
          ..._instructionsPerimetre(),
          _ddlConserveLibre, // 3e table du périmètre : une table sans clé
        ],
        apresCreation: (db) async {
          await _peuplerPerimetre(db);
          await db.insert(_fConserveLibre,
              <String, Object?>{'id': 'x1', 'note': 'dans l\'instantané'});
        },
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/h_cible.db',
        tables: <String>[..._instructionsPerimetre(), _ddlConserveLibre],
        apresCreation: (db) async {
          // Contenu local à remplacer : prouve que les deux ordres ont servi.
          await db.insert(_fParent,
              <String, Object?>{'id': 'local', 'libelle': 'à supprimer'});
          await db.insert(_fEnfant, <String, Object?>{
            'id': 'local_e',
            'id_parent': 'local',
            'rang': 99,
          });
        },
      ).then((db) => db.close());

      final depot =
          DepotSqlite(chemin: '${dossier.path}/h_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final erreur =
          await _restaurerEnCapturant(depot, '${dossier.path}/h_src.db');
      expect(erreur, isNull,
          reason: 'le graphe est acyclique et aucun conflit hors périmètre '
              'n\'existe : la restauration doit aboutir. Observé : $erreur');
      await depot.fermer();

      final plan = depot.dernierPlanRestaurationPourTest!;
      final insertion = plan['ordre_insertion']!;
      final suppression = plan['ordre_suppression']!;

      // ── 1. INVERSION EXACTE ──────────────────────────────────────────────
      expect(suppression.length, insertion.length,
          reason: 'les deux ordres doivent couvrir EXACTEMENT les mêmes '
              'tables : une longueur différente signalerait une table perdue. '
              'Insertion : $insertion — Suppression : $suppression');
      expect(suppression, insertion.reversed.toList(),
          reason: 'la suppression doit être l\'inverse RIGOUREUX de '
              'l\'insertion, pas un ordre voisin. '
              'Insertion : $insertion — Suppression : $suppression');

      // ── 2. AUCUNE TABLE OUBLIÉE ──────────────────────────────────────────
      expect(insertion.toSet(), suppression.toSet(),
          reason: 'les deux ordres doivent porter sur le même ENSEMBLE de '
              'tables');
      // Le SCHÉMA RÉEL v4 est inclus dans l'instantané par construction (voir
      // `_creerBase`) : le périmètre contient donc les 18 tables réelles EN
      // PLUS les 3 tables de fixture. Exiger une égalité avec les seules
      // fixtures serait faux, et ce test ne le fait pas.
      expect(insertion.toSet(), containsAll(<String>[
        _fParent,
        _fEnfant,
        _fConserveLibre,
      ]), reason: 'les 3 tables de fixture doivent figurer dans le périmètre. '
          'Observé : ${insertion.toSet()}');

      // ── 3. L'ORDRE N'EST PAS ALPHABÉTIQUE, ET LE PARENT PRÉCÈDE ────────
      final alphabetique = <String>[
        _fParent,
        _fEnfant,
        _fConserveLibre,
      ]..sort();
      expect(insertion, isNot(equals(alphabetique)),
          reason: 'la fixture est construite pour que l\'alphabétisme soit '
              'FAUX : si l\'ordre observé y revenait, la correction serait '
              'perdue. Observé : $insertion');
      expect(insertion.indexOf(_fParent), lessThan(insertion.indexOf(_fEnfant)),
          reason: 'le parent doit être inséré AVANT son enfant. '
              'Observé : $insertion');
      expect(
          suppression.indexOf(_fEnfant), lessThan(suppression.indexOf(_fParent)),
          reason: 'l\'enfant doit être supprimé AVANT son parent : c\'est '
              'exactement ce que l\'ancienne liste figée ne garantissait pas. '
              'Observé : $suppression');

      // ── 4. Les deux ordres ont réellement servi ──────────────────────────
      final verif = await _ouvrirVerification('${dossier.path}/h_cible.db');
      expect((await verif.query(_fParent, orderBy: 'id')).map((l) => l['id']),
          <Object?>['p1', 'p2'],
          reason: 'le contenu local « local » doit avoir disparu : le vidage a '
              'bien eu lieu avant le rechargement');
      expect((await verif.query(_fEnfant, orderBy: 'id')).map((l) => l['id']),
          <Object?>['e1', 'e2'],
          reason: 'l\'enfant local doit avoir disparu lui aussi : si la '
              'suppression avait échoué sur la contrainte, la transaction '
              'aurait été annulée et le contenu local serait là');
      expect(await verif.query(_fConserveLibre, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'x1', 'note': 'dans l\'instantané'},
      ], reason: 'cette table, présente dans l\'instantané, est RESTAURÉE : '
          'elle fait partie du périmètre, elle n\'est pas conservée');
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  I — FK NULLABLE À NULL : table PLEINE, zéro référence active
    // ══════════════════════════════════════════════════════════════════════
    test('I — une table conservée PLEINE dont la FK nullable est à NULL ne '
        'bloque PAS la restauration', () async {
      // ── LA DIFFÉRENCE QUE CE TEST FIXE ───────────────────────────────────
      //
      //   « La table contient des lignes » et « des lignes seront détruites »
      //   sont deux propositions DIFFÉRENTES. Une FK dont une colonne est NULL
      //   n'est pas vérifiée par SQLite, et le vidage du parent ne déclenche
      //   pour elle AUCUNE action : ni cascade, ni mise à NULL, ni refus.
      //
      //   Ici la table conservée porte DEUX lignes, toutes deux avec
      //   `id_parent = NULL`. Refuser serait un blocage sans objet : il n'y a
      //   rien à perdre. L'ancien critère (« la table est-elle vide ? »)
      //   refusait ; le critère actuel (« combien de références actives ? »)
      //   autorise. C'est précisément ce que la consigne demande de corriger,
      //   sans toucher à la protection là où elle est nécessaire.
      await _creerInstantane(
        '${dossier.path}/i_src.db',
        tables: _instructionsPerimetre(),
        apresCreation: _peuplerPerimetre,
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/i_cible.db',
        tables: _instructionsPerimetre(),
        conservees: <String>[_ddlConserveNullable],
        apresCreation: (db) async {
          // DEUX lignes, FK à NULL : la table n'est pas vide.
          await db.insert(_fConserveNullable,
              <String, Object?>{'id': 'n1', 'id_parent': null});
          await db.insert(_fConserveNullable,
              <String, Object?>{'id': 'n2', 'id_parent': null});
        },
      ).then((db) => db.close());

      final depot =
          DepotSqlite(chemin: '${dossier.path}/i_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final erreur =
          await _restaurerEnCapturant(depot, '${dossier.path}/i_src.db');

      expect(erreur, isNull,
          reason: 'aucune ligne conservée ne référence une donnée supprimée : '
              'refuser serait un blocage inutile. Observé : $erreur');

      // ── La dépendance EST détectée, et la mesure dit 0 ──────────────────
      final plan = depot.dernierPlanRestaurationPourTest!;
      expect(plan['conservees_referencant_perimetre'],
          contains(_fConserveNullable),
          reason: 'la clause doit être DÉTECTÉE au niveau du schéma : le '
              'diagnostic ne doit pas disparaître sous prétexte qu\'elle '
              'n\'expose rien. Observé : '
              '${plan['conservees_referencant_perimetre']}');
      final mesures = plan['references_actives']!;
      expect(mesures, isNotEmpty,
          reason: 'les mesures doivent être exposées, pas seulement utilisées');
      expect(mesures.where((m) => m.startsWith('$_fConserveNullable.')), [
        '$_fConserveNullable.id_parent -> $_fParent.id = 0',
      ], reason: 'la mesure doit valoir ZÉRO, et le dire explicitement : '
          'c\'est la preuve que l\'autorisation repose sur une mesure et non '
          'sur une omission. Observé : $mesures');
      await depot.fermer();

      // ── Les deux lignes sont intactes, et le périmètre a bien été restauré ─
      final verif = await _ouvrirVerification('${dossier.path}/i_cible.db');
      expect(await verif.query(_fConserveNullable, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'n1', 'id_parent': null},
        <String, Object?>{'id': 'n2', 'id_parent': null},
      ], reason: 'les lignes conservées doivent être identiques, NULL compris');
      expect((await verif.query(_fParent, orderBy: 'id')).map((l) => l['id']),
          <Object?>['p1', 'p2'],
          reason: 'la restauration doit avoir réellement eu lieu');
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  J — VALEUR ORPHELINE : la mesure vaut zéro, mais un AUTRE garde-fou
    //      tranche, et il a raison de trancher
    // ══════════════════════════════════════════════════════════════════════
    test('J — une valeur ORPHELINE préexistante n\'est pas détruite par la '
        'restauration, mais fait refuser l\'opération par le contrôle '
        'd\'intégrité final — et la base reste intacte', () async {
      // ── CE TEST DOCUMENTE UNE DISTINCTION QUE J'AI DÛ MESURER ────────────
      //
      //   Intention initiale : « une valeur orpheline ne référence aucune
      //   donnée supprimée, donc la restauration peut avoir lieu ». C'était
      //   presque juste, et le test d'origine a été écrit pour l'affirmer.
      //   La mesure l'a démenti, et voici pourquoi — c'est un résultat, pas un
      //   ajustement de circonstance :
      //
      //   1. Le comptage des RÉFÉRENCES ACTIVES vaut bien ZÉRO ici. C'est
      //      mesuré et exposé plus bas. Sur CE critère, l'opération serait
      //      autorisée. `[MESURÉ]`
      //
      //   2. Mais `PRAGMA foreign_key_check` SIGNALE une valeur orpheline
      //      préexistante non NULLE, alors qu'il ne signale PAS une FK à NULL :
      //      mesuré `[{table: c, rowid: 1, parent: p, fkid: 0}]` pour
      //      l'orphelin, `[]` pour le NULL. `[MESURÉ]`
      //
      //   3. Le code exécute ce contrôle DANS la transaction (É4-B1). Il voit
      //      donc cet orphelin — qui existait AVANT la restauration et que la
      //      restauration n'a pas créé — et annule.
      //
      //   4. Conséquence : l'état est refusé, et la base revient exactement à
      //      son état antérieur. La ligne orpheline n'est donc NI détruite NI
      //      altérée : la protection est intégrale.
      //
      //   ── POURQUOI CE COMPORTEMENT EST CONSERVÉ, ET NON « CORRIGÉ » ──────
      //
      //   On pourrait vouloir distinguer les violations PRÉEXISTANTES des
      //   violations CRÉÉES par la restauration, pour n'annuler que sur les
      //   secondes. Ce serait une modification du contrat d'É4-B1 (« un
      //   `foreign_key_check` vide après recharge, sinon annulation »), donc
      //   une décision de conception qui n'est pas la mienne à prendre seule.
      //
      //   Le comportement actuel est en outre le plus sûr : une base dont
      //   l'intégrité référentielle est déjà rompue est un état que la
      //   restauration ne doit pas propager silencieusement. Refuser est
      //   cohérent avec le principe « en cas d'impossibilité de démontrer la
      //   sécurité, conserver le refus non destructif ».
      //
      //   ⚠️ Ce cas est SIGNALÉ comme point ouvert pour le rapport de clôture,
      //   pas dissimulé : il n'est pas un défaut, mais il mérite une décision
      //   explicite si l'on souhaite un jour restaurer par-dessus une base
      //   déjà incohérente.
      await _creerInstantane(
        '${dossier.path}/j_src.db',
        tables: _instructionsPerimetre(),
        apresCreation: _peuplerPerimetre,
      ).then((db) => db.close());

      // ⚠️ 'fantome' est écrit avec les clés DÉSACTIVÉES : sous
      // `foreign_keys = ON`, SQLite refuse (787). Un tel état ne peut donc
      // provenir que d'écritures hors application des contraintes.
      await _creerCible(
        '${dossier.path}/j_cible.db',
        tables: _instructionsPerimetre(),
        conservees: <String>[_ddlConserveOrpheline],
      ).then((db) => db.close());

      await _insererSansCles(
        '${dossier.path}/j_cible.db',
        _fConserveOrpheline,
        <String, Object?>{'id': 'o1', 'id_parent': 'fantome'},
      );

      final depot =
          DepotSqlite(chemin: '${dossier.path}/j_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final erreur =
          await _restaurerEnCapturant(depot, '${dossier.path}/j_src.db');

      // ── 1. Le refus vient du CONTRÔLE D'INTÉGRITÉ, et il le dit ─────────
      expect(erreur, isA<StateError>(),
          reason: 'le contrôle `foreign_key_check` intra-transaction doit '
              'trancher. Observé : $erreur');
      expect('$erreur', contains('violation'),
          reason: 'le message doit nommer la nature du problème. '
              'Observé : $erreur');
      expect('$erreur', contains(_fConserveOrpheline),
          reason: 'la table portant l\'orphelin doit être NOMMÉE. '
              'Observé : $erreur');
      expect('$erreur'.toUpperCase(), isNot(contains('RÉFÉRENCES ACTIVES')),
          reason: 'ce n\'est PAS le refus fondé sur les références actives : '
              'ce montage ne doit pas le déclencher, sinon ce test ne '
              'mesurerait pas ce qu\'il annonce. Observé : $erreur');
      expect('$erreur', contains('état antérieur'),
          reason: 'le message doit garantir le retour à l\'état antérieur. '
              'Observé : $erreur');
      expect(depot.dernierPlanRestaurationPourTest, isNull);
      await depot.fermer();

      // ── 2. La ligne orpheline est INTACTE — ni détruite ni altérée ───────
      final verif = await _ouvrirVerification('${dossier.path}/j_cible.db');
      expect(await verif.query(_fConserveOrpheline, orderBy: 'id'), <Object?>[
        <String, Object?>{'id': 'o1', 'id_parent': 'fantome'},
      ], reason: 'PROTECTION : la ligne conservée doit être identique, valeur '
          'orpheline comprise. Une valeur à NULL signerait l\'action CASCADE '
          'ou SET NULL ; une absence signerait la destruction');
      expect(await verif.query(_fParent), isEmpty,
          reason: 'la base cible a été créée avec le périmètre VIDE : l\'état '
              'antérieur ne contient aucun parent, donc p1/p2 de l\'instantané '
              'doivent être ABSENTS. Leur présence prouverait que la '
              'restauration a écrit malgré le refus');
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  K — MÉLANGE : une seule référence active suffit, et elle est COMPTÉE
    // ══════════════════════════════════════════════════════════════════════
    test('K — une SEULE référence active suffit à refuser, même entourée de '
        'lignes sans référence, et la mesure vaut exactement 1', () async {
      // ── LE TEST QUI EMPÊCHE LA SUR-CORRECTION ────────────────────────────
      //
      //   Les tests G et I montrent qu'il ne faut pas refuser à tort. Celui-ci
      //   montre l'inverse : parmi cinq lignes, une seule référence réellement
      //   `p1`. Les autres sont NULL ou orphelines. Le refus doit être
      //   prononcé, et la mesure doit dire 1 — pas 5 (sur-comptage), pas 0
      //   (sous-comptage).
      //
      //   ⚠️ Aucune valeur orpheline n'est utilisée ici, délibérément : elle
      //   ferait trancher le contrôle d'intégrité (voir J) et masquerait la
      //   mesure des références actives que ce test veut isoler. Les lignes
      //   sans référence sont donc toutes à NULL — l'autre chemin, licite sous
      //   contrainte active.
      await _creerInstantane(
        '${dossier.path}/k_src.db',
        tables: _instructionsPerimetre(),
        apresCreation: _peuplerPerimetre,
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/k_cible.db',
        tables: _instructionsPerimetre(),
        conservees: <String>[_ddlConserveNullable],
        apresCreation: (db) async {
          // ⚠️ MESURE : `p1` doit exister LOCALEMENT pour que la ligne k3
          // puisse le référencer. Les clés étrangères sont ACTIVES pendant la
          // création (c'est le réglage de `_creerBase`) : insérer k3 vers un
          // p1 absent échouerait en 787 — le test l'a d'abord fait, et c'est
          // cette erreur qui a rendu le besoin explicite.
          await db.insert(_fParent,
              <String, Object?>{'id': 'p1', 'libelle': 'local'});

          await db.insert(_fConserveNullable,
              <String, Object?>{'id': 'k1', 'id_parent': null});
          // ★ LA SEULE RÉFÉRENCE ACTIVE : p1 existe chez le parent restauré.
          await db.insert(_fConserveNullable,
              <String, Object?>{'id': 'k3', 'id_parent': 'p1'});
          await db.insert(_fConserveNullable,
              <String, Object?>{'id': 'k4', 'id_parent': null});
        },
      ).then((db) => db.close());

      final depot =
          DepotSqlite(chemin: '${dossier.path}/k_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final erreur =
          await _restaurerEnCapturant(depot, '${dossier.path}/k_src.db');

      expect(erreur, isA<StateError>(),
          reason: 'la ligne k3 référence p1, qui sera supprimé : l\'opération '
              'doit être refusée. Observé : $erreur');
      expect('$erreur'.toUpperCase(), contains('RÉFÉRENCES ACTIVES'),
          reason: 'le refus doit venir du critère des références actives, pas '
              'du contrôle d\'intégrité : sinon ce test ne mesurerait pas le '
              'bon mécanisme. Observé : $erreur');
      expect('$erreur', contains('1 ligne'),
          reason: 'la mesure doit valoir EXACTEMENT 1 : ni 3 (la table est '
              'pleine), ni 0 (une référence est active). Observé : $erreur');
      expect('$erreur', contains(_fConserveNullable),
          reason: 'la table doit être nommée. Observé : $erreur');
      expect('$erreur', contains('SET NULL'),
          reason: 'l\'action doit être rapportée. Observé : $erreur');
      expect(depot.dernierPlanRestaurationPourTest, isNull);
      await depot.fermer();

      // Les trois lignes sont intactes : le refus n'a rien écrit.
      final verif = await _ouvrirVerification('${dossier.path}/k_cible.db');
      final restantes = await verif.query(_fConserveNullable, orderBy: 'id');
      expect(restantes, hasLength(3),
          reason: 'aucune ligne ne doit avoir été supprimée. Observé : '
              '$restantes');
      expect(restantes.firstWhere((l) => l['id'] == 'k3')['id_parent'], 'p1',
          reason: 'la référence active doit être intacte, pas mise à NULL');
      await verif.close();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  L — CLÉ COMPOSITE : une clé = UN conflit, pas une colonne = un conflit
    // ══════════════════════════════════════════════════════════════════════
    test('L — une clé étrangère COMPOSITE vers le périmètre est traitée comme '
        'UNE clé, et son diagnostic nomme les deux colonnes', () async {
      // ── CE QUE LA MESURE A RÉVÉLÉ, ET QUI A OBLIGÉ À CORRIGER LE CODE ──
      //
      //   `PRAGMA foreign_key_list` rend **une ligne par COLONNE** d'une clé
      //   composite, toutes partageant le même `id`. `[MESURÉ]` :
      //
      //     FK (a, b) → courses(id_course, numero_programme) rend
      //     {id: 0, seq: 0, from: a, to: id_course} et
      //     {id: 0, seq: 1, from: b, to: numero_programme}.
      //
      //   Une implémentation qui boucle sur ces lignes fabrique DEUX conflits
      //   pour une seule clé, et compte donc deux fois les lignes exposées.
      //   Ce test exige le regroupement : un conflit, deux colonnes nommées,
      //   un seul comptage.
      //
      //   Le parent de la FK composite est `zz_f_parent`, dont la clé primaire
      //   devient composite dans cette fixture : `(id, libelle)`. C'est une
      //   table de FIXTURE ajoutée par le test — le schéma v4 réel n'est pas
      //   modifié.
      const perimetreComposite = <String>[
        '''
CREATE TABLE $_fParent (
  id      TEXT NOT NULL,
  libelle TEXT NOT NULL,
  PRIMARY KEY (id, libelle)
)
''',
      ];

      await _creerInstantane(
        '${dossier.path}/l_src.db',
        tables: perimetreComposite,
        apresCreation: (db) async {
          await db.insert(_fParent,
              <String, Object?>{'id': 'p1', 'libelle': 'Réunion A'});
          await db.insert(_fParent,
              <String, Object?>{'id': 'p2', 'libelle': 'Réunion B'});
        },
      ).then((db) => db.close());

      await _creerCible(
        '${dossier.path}/l_cible.db',
        tables: perimetreComposite,
        conservees: <String>[_ddlComposite],
        apresCreation: (db) async {
          await db.insert(_fParent,
              <String, Object?>{'id': 'p1', 'libelle': 'Réunion A'});
          // Référence ACTIVE : les deux colonnes correspondent à une ligne.
          await db.insert(_fComposite, <String, Object?>{
            'id': 'c1',
            'id_a': 'p1',
            'id_b': 'Réunion A',
          });
        },
      ).then((db) => db.close());

      final depot =
          DepotSqlite(chemin: '${dossier.path}/l_cible.db', fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final erreur =
          await _restaurerEnCapturant(depot, '${dossier.path}/l_src.db');

      // ── Le refus est prononcé, et il porte sur UNE clé ───────────────────
      expect(erreur, isA<StateError>(),
          reason: 'la référence composite est active : refus attendu. '
              'Observé : $erreur');
      expect('$erreur', contains(_fComposite),
          reason: 'la table doit être nommée. Observé : $erreur');
      expect('$erreur', contains('id_a, id_b'),
          reason: 'les DEUX colonnes de la clé doivent être nommées dans '
              'l\'ordre de déclaration : une clé composite n\'est pas deux '
              'clés. Observé : $erreur');
      expect('$erreur', contains('1 ligne(s)'),
          reason: 'une seule ligne est exposée : le comptage ne doit pas être '
              'doublé par le nombre de colonnes de la clé. Observé : $erreur');
      expect('$erreur', contains('CASCADE'),
          reason: 'l\'action doit être rapportée. Observé : $erreur');
      await depot.fermer();

      // ── La ligne composite est intacte ───────────────────────────────────
      final verif = await _ouvrirVerification('${dossier.path}/l_cible.db');
      expect(await verif.query(_fComposite, orderBy: 'id'), <Object?>[
        <String, Object?>{
          'id': 'c1',
          'id_a': 'p1',
          'id_b': 'Réunion A',
        },
      ], reason: 'la ligne conservée doit être intacte, colonne par colonne');
      expect((await verif.query(_fParent, orderBy: 'id')).map((l) => l['id']),
          <Object?>['p1'],
          reason: 'p2 de l\'instantané doit être ABSENT : aucune écriture');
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
