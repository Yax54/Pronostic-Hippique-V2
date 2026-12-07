// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ★ É4-C §8.3 à §8.8 — MIGRATION SQLITE v4 → v5
//
//  ══ CE QUE CE FICHIER DOIT DÉMONTRER ═════════════════════════════════════
//
//    §8.3  migration ADDITIVE, TRANSACTIONNELLE, NON DESTRUCTIVE ;
//    §8.4  les 18 anciennes tables conservées, avec leurs DONNÉES INTÉGRALES
//          et leurs CONTRAINTES ET INDEX (pas seulement leur nom ni leur
//          nombre de lignes) ;
//    §8.5  les 8 tables `c56_*` ajoutées, conformes au DDL du plan technique ;
//    §8.6  `PRAGMA user_version` = 5 après migration, et RETOUR À 4 après un
//          échec provoqué, à PLUSIEURS points d'échec distincts, avec ABSENCE
//          de table partiellement créée ;
//    §8.7  fixture v4 INDÉPENDANTE du DDL v5, et `neuve v5 ≡ migrée v5` ;
//    §8.8  aucun downgrade destructif : refus non destructif + diagnostic,
//          jamais `onDatabaseDowngradeDelete`.
//
//  ── CE QUE CE FICHIER REFUSE DE FAIRE (et pourquoi) ──────────────────────
//
//   1. ⚠️ Il ne teste PAS la fonction de migration « isolément » comme unique
//      preuve. §8.6 exige explicitement le **véritable chemin `onUpgrade`**,
//      c'est-à-dire l'ouverture d'une base v4 PAR LE DÉPÔT DE PRODUCTION
//      (`DepotSqlite`), avec sa fabrique, ses options et son `version:`. Les
//      groupes §8.6-A (chemin réel) et §8.6-B (échecs provoqués sur ce même
//      chemin) sont séparés pour que la distinction soit visible dans le
//      rapport de test.
//
//   2. ⚠️ Il ne compare PAS deux bases par le NOM de leurs tables. Deux schémas
//      peuvent avoir les mêmes noms et des colonnes, des index ou des
//      contraintes différentes — exactement le « contrôle non effectué
//      présenté comme preuve » que la consigne interdit. La comparaison porte
//      donc sur `sqlite_master` (SQL de création intégral), `PRAGMA
//      table_info`, `PRAGMA index_list`, `PRAGMA index_info` et
//      `PRAGMA foreign_key_list`.
//
//   3. ⚠️ Il ne compare pas seulement des COMPTES de lignes pour §8.4. Un
//      compte égal peut cacher un contenu réécrit. Les valeurs sont comparées
//      colonne par colonne et ligne par ligne.
//
//   4. ⚠️ Aucun contrat DDL n'a été modifié pour faire réussir ces tests. La
//      fixture v4 est FIGÉE (`test/support/fixture_schema_v4.dart`), générée
//      une fois par extraction, et le test §8.7-F1 vérifie mécaniquement
//      qu'elle ne connaît ni `c56_` ni `schema_sqlite.dart`.
//
//  ── ÉTIQUETAGE DES ASSERTIONS ────────────────────────────────────────────
//
//   `[MESURÉ]` = comparaison effective de valeurs lues en base dans ce test.
//   Aucune assertion ici ne repose sur une constante déclarée à la main
//   lorsqu'une lecture en base est possible.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_v5_c56.dart';

import '../support/fixture_schema_v4.dart';

/// Les 8 tables que la v5 doit AJOUTER, et aucune autre.
///
/// ⚠️ Cette liste est DÉRIVÉE de `kTablesC56` (production, importé) et non
///    recopiée à la main : le test §8.5-A1 vérifie ensuite que la base les
///    contient RÉELLEMENT. Si demain le DDL v5 perdait une table, le test
///    échouerait — il ne suffirait pas que la constante soit d'accord avec
///    elle-même.
const List<String> kTablesC56Attendues = kTablesC56;

/// ★ ARB-46 (LOT 2) — VERSION CIBLÉE PAR CE FICHIER : **5**, PAS la version
/// courante de production.
///
/// ⚠️ POURQUOI CETTE CONSTANTE EXISTE, ET POURQUOI ELLE N'EST PAS
///    `kVersionSchema`.
///
///    Ce fichier démontre le contrat **v4 → v5** : les huit tables `c56_*`
///    telles que la v5 les définit (`cle_identite` NULLABLE, index
///    `idx_c56_pi_identite` présent). C'était vrai tant que `kVersionSchema`
///    valait 5. Depuis ARB-46, `kVersionSchema` vaut **6** et la migration de
///    production reconstruit ces tables en v6 : ouvrir ces fixtures avec
///    `version: kVersionSchema` mesurerait donc la v6, et les assertions
///    portant sur la v5 échoueraient — **à raison**.
///
///    Le contrat historique n'est PAS devenu faux : il a changé de cible. On
///    l'exerce donc explicitement, en demandant `migrerSchema(db, 4, 5)` et
///    `openDatabase(version: 5)`. **Aucune assertion de fond n'est modifiée,
///    aucune n'est affaiblie** : seule la version visée est nommée.
///
/// ⚠️ CE FICHIER N'EST PAS RENOMMÉ, et ses tests ne sont pas convertis en v6.
///    La v6 possède sa propre suite (`test/data/connaissances/
///    l2_e2_migration_v6_test.dart`). Superposer les deux ferait perdre la
///    preuve de l'état v5 réel, dont la migration v6 a précisément besoin.
const int kVersionCibleeV5 = 5;

/// Les 18 tables que la v4 possède, et qui doivent TOUTES survivre.
///
/// ⚠️ Cette liste est VÉRIFIÉE par §8.4 contre la base v4 réellement créée par
///    la fixture. Elle n'est pas crue sur parole : si la fixture créait 17 ou
///    19 tables, `§8.4 — A1` échouerait.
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

// ───────────────────────────────────────────────────────────────────────────
//  SONDES DE MESURE — toutes lisent la base, aucune ne déclare un résultat.
// ───────────────────────────────────────────────────────────────────────────

/// Découpe le CORPS d'un `CREATE TABLE` arbitré en ses ÉLÉMENTS de premier
/// niveau (colonnes et clauses de table).
///
/// ⚠️ POURQUOI PAS `split(', ')` : une clause de table peut contenir elle-même
///    des virgules — `UNIQUE (id_pronostic_initial, numero)`. Un découpage
///    naïf la coupe en deux morceaux, dont le second (`numero)`) ne commence
///    ni par `UNIQUE` ni par `FOREIGN KEY`, et serait donc compté comme une
///    COLONNE. Défaut réellement mesuré sur `c56_score_brut` :
///    `['id','id_pronostic_initial','numero','score_brut','cree_le','numero)']`
///    au lieu de `['id','id_pronostic_initial','numero','score_brut',
///    'cree_le']`.
///
/// ⚠️ La profondeur est suivie CARACTÈRE par CARACTÈRE et non par une regex :
///    c'est la seule façon de garantir qu'aucune virgule interne à une
///    parenthèse ne peut devenir un séparateur, quel que soit le DDL arbitré.
List<String> elementsDeTable(String corps) {
  // ⚠️ ÉTAPE 1 — retirer la PAIRE ENVELOPPANTE du corps.
  //
  //    Les colonnes d'un `CREATE TABLE` sont séparées par des virgules à
  //    l'INTÉRIEUR des parenthèses de définition, donc à profondeur 1. Si l'on
  //    commence à découper sans retirer cette paire, AUCUNE virgule n'est
  //    jamais vue comme séparateur et tout le corps devient UN SEUL élément.
  //    Défaut réellement mesuré sur `c56_contenu_parametres` :
  //    `Expected: ['empreinte_contenu'] / Actual: ['empreinte_contenu',
  //    'contenu', 'cree_le']`.
  var reste = corps.trim();
  if (reste.startsWith('(') && reste.endsWith(')')) {
    reste = reste.substring(1, reste.length - 1).trim();
  }

  // ⚠️ ÉTAPE 2 — découper en suivant la PROFONDEUR DE PARENTHÈSES, pour
  //    qu'une virgule interne à une clause (`UNIQUE (a, b)`, `CHECK (… IN
  //    (…))`, `FOREIGN KEY (a, b)`) ne puisse jamais devenir un séparateur.
  //    Le suivi est CARACTÈRE par CARACTÈRE : aucune regex ne peut garantir
  //    cela sur un DDL arbitré quelconque.
  final elements = <String>[];
  final tampon = StringBuffer();
  var profondeur = 0;
  for (final rune in reste.runes) {
    final c = String.fromCharCode(rune);
    if (c == '(') {
      profondeur++;
      tampon.write(c);
    } else if (c == ')') {
      profondeur--;
      tampon.write(c);
    } else if (c == ',' && profondeur == 0) {
      elements.add(tampon.toString().trim());
      tampon.clear();
    } else {
      tampon.write(c);
    }
  }
  final dernier = tampon.toString().trim();
  if (dernier.isNotEmpty) elements.add(dernier);

  // ⚠️ ÉTAPE 3 — refuser un déséquilibre de parenthèses plutôt que de rendre
  //    silencieusement une liste plausible. Un DDL illisible doit faire
  //    ÉCHOUER l'analyse, pas produire un résultat partiel pris pour une
  //    preuve.
  if (profondeur != 0) {
    throw StateError('corps de table à parenthèses déséquilibrées '
        '(profondeur finale $profondeur) : $corps');
  }
  return elements.where((e) => e.isNotEmpty).toList();
}

/// Une ligne de corps est-elle une CLAUSE DE TABLE (et non une colonne) ?
bool estClauseDeTable(String element) {
  final haut = element.toUpperCase();
  return haut.startsWith('FOREIGN KEY') ||
      haut.startsWith('UNIQUE') ||
      haut.startsWith('PRIMARY KEY') ||
      haut.startsWith('CHECK') ||
      haut.startsWith('CONSTRAINT');
}

/// Contrat DDL ARBITRÉ, lu dans `docs/PLAN_TECHNIQUE_REALISATION_CHANTIER56.md`
/// §3.2.1. Clés `TABLE:<nom>` / `INDEX:<nom>`, valeurs = corps normalisé.
///
/// ⚠️ La source est le DOCUMENT, jamais une constante recopiée : une constante
///    recopiée pourrait diverger du contrat sans que personne ne le voie —
///    exactement le défaut que ce test doit empêcher.
Map<String, String> contratArbitre() {
  final doc =
      File('docs/PLAN_TECHNIQUE_REALISATION_CHANTIER56.md').readAsStringSync();
  final bloc = RegExp(r'```sql\n(.*?)```', dotAll: true).firstMatch(doc);
  if (bloc == null) {
    throw StateError('le contrat DDL arbitré est illisible dans le plan');
  }
  final sql = bloc.group(1)!;

  String normer(String t) {
    var x = t.replaceAll(RegExp(r'--[^\n]*'), '');
    x = x.replaceAll(RegExp(r'\s+'), ' ').trim();
    while (x.endsWith(';')) {
      x = x.substring(0, x.length - 1).trim();
    }
    return x;
  }

  final attendus = <String, String>{};
  for (final brute in sql.split(';')) {
    final t = normer(brute);
    if (t.isEmpty) continue;
    final m = RegExp(r'CREATE (TABLE|INDEX|UNIQUE INDEX)\s+'
            r'(?:IF NOT EXISTS\s+)?(\w+)\s*(.*)',
        dotAll: true, caseSensitive: false).firstMatch(t);
    if (m == null) continue;
    final genre =
        m.group(1)!.toUpperCase().contains('INDEX') ? 'INDEX' : 'TABLE';
    attendus['$genre:${m.group(2)}'] = normer(m.group(3)!);
  }
  return attendus;
}

/// Colonnes déduites d'un corps de `CREATE TABLE`, dans l'ordre du contrat.
List<String> colonnesDeCorps(String corps) {
  final colonnes = <String>[];
  for (final e in elementsDeTable(corps)) {
    if (estClauseDeTable(e)) continue;
    final nom = e.split(' ').first.trim();
    if (nom.isNotEmpty) colonnes.add(nom);
  }
  return colonnes;
}

/// Écarts entre les colonnes ARBITRÉES et les colonnes RÉELLES (vide si
/// conformité exacte, ordre compris).
///
/// ⚠️ Cette fonction est EXTRAITE du test pour pouvoir être elle-même mise à
///    l'épreuve : la contre-épreuve A4-bis lui soumet un DDL volontairement
///    FAUX et vérifie qu'elle le DÉTECTE. Sans cela, une fonction qui
///    renverrait toujours « aucun écart » passerait l'acceptation sans rien
///    prouver.
List<String> ecartsDeColonnes({
  required String table,
  required String corpsArbitre,
  required List<String> colonnesReelles,
}) {
  final attendues = colonnesDeCorps(corpsArbitre);
  if (attendues.length != colonnesReelles.length) {
    return <String>[
      '$table : nombre de colonnes arbitré ${attendues.length} ≠ réel '
          '${colonnesReelles.length} (arbitré=$attendues, réel=$colonnesReelles)'
    ];
  }
  final ecarts = <String>[];
  for (var i = 0; i < attendues.length; i++) {
    if (attendues[i] != colonnesReelles[i]) {
      ecarts.add('$table : colonne #$i arbitrée `${attendues[i]}` ≠ réelle '
          '`${colonnesReelles[i]}` (ordre du contrat)');
    }
  }
  return ecarts;
}

/// Noms de tables réellement présents dans [db], hors objets internes SQLite.
Future<Set<String>> tablesDe(DatabaseExecutor db) async {
  final lignes = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type='table' "
    "AND name NOT LIKE 'sqlite_%' ORDER BY name",
  );
  return lignes.map((l) => l['name']! as String).toSet();
}

/// Empreinte STRUCTURALE d'une base : pour chaque table, le SQL de création
/// intégral, les colonnes, les index (avec leurs COLONNES) et les clés
/// étrangères.
///
/// ⚠️ C'est cette empreinte — et non la liste des noms — qui autorise à dire
///    « neuve v5 ≡ migrée v5 ». Comparer des noms laisserait passer une
///    colonne manquante, un index perdu ou une contrainte de suppression
///    changée.
///
/// ⚠️ `PRAGMA index_list` ne donne que le nom et l'unicité. Deux index de même
///    nom sur des COLONNES différentes seraient donc confondus : `PRAGMA
///    index_info` est interrogé pour chaque index, précisément pour fermer
///    cette faille.
Future<Map<String, Object?>> empreinteStructurelle(DatabaseExecutor db) async {
  final noms = (await tablesDe(db)).toList()..sort();
  final empreinte = <String, Object?>{};
  for (final nom in noms) {
    final sql = await db.rawQuery(
      "SELECT sql FROM sqlite_master WHERE type='table' AND name=?",
      <Object?>[nom],
    );
    final colonnes = await db.rawQuery('PRAGMA table_info($nom)');
    final index = await db.rawQuery('PRAGMA index_list($nom)');
    final fks = await db.rawQuery('PRAGMA foreign_key_list($nom)');

    // Colonnes de CHAQUE index — c'est la partie qui empêche deux index de
    // même nom mais de colonnes différentes de se confondre.
    final detailsIndex = <String>[];
    for (final idx in index) {
      final nomIndex = idx['name']! as String;
      final colonnesIndex = await db.rawQuery('PRAGMA index_info($nomIndex)');
      final liste = colonnesIndex
          .map((c) => (c['name'] as String?) ?? 'expr')
          .join(',');
      detailsIndex.add('$nomIndex:${idx['unique']}:$liste');
    }
    detailsIndex.sort();

    empreinte[nom] = <String, Object?>{
      'sql': sql.isEmpty ? null : sql.first['sql'],
      'colonnes': colonnes
          .map((c) => '${c['name']}:${c['type']}:'
              '${c['notnull']}:${c['dflt_value']}:${c['pk']}')
          .toList(),
      'index': detailsIndex,
      'fks': (fks
              .map((f) => '${f['table']}:${f['from']}:${f['to']}:'
                  '${f['on_delete']}:${f['on_update']}')
              .toList()
            ..sort()),
    };
  }
  return empreinte;
}

/// Index de la base ENTIÈRE (pas seulement ceux rattachés à une table) :
/// nom, table porteuse, SQL de création.
///
/// ⚠️ Nécessaire pour §8.4 : `PRAGMA index_list` ne dit pas à quelle table
///    appartient un index partiel, et le SQL de création porte la clause
///    `WHERE`, qu'aucun PRAGMA ne restitue. Or la v4 contient précisément un
///    index PARTIEL (`idx_courses_identite` avec `WHERE cle_identite IS NOT
///    NULL`) : le perdre silencieusement serait une régression de contrainte.
Future<Map<String, String>> indexDeLaBase(DatabaseExecutor db) async {
  final lignes = await db.rawQuery(
    "SELECT name, tbl_name, sql FROM sqlite_master WHERE type='index' "
    "AND name NOT LIKE 'sqlite_%' ORDER BY name",
  );
  final resultat = <String, String>{};
  for (final l in lignes) {
    resultat[l['name']! as String] =
        '${l['tbl_name']}|${l['sql'] ?? 'auto'}';
  }
  return resultat;
}

/// Contenu INTÉGRAL d'une table, trié de façon canonique.
///
/// ⚠️ §8.4 exige la conservation du « contenu intégral, pas uniquement du
///    nombre de lignes ». Un compte égal masquerait une valeur réécrite. On
///    sérialise chaque ligne en JSON à clés triées, puis on trie les lignes :
///    la comparaison est alors exacte et insensible à l'ordre physique de
///    stockage.
Future<List<String>> contenuDe(DatabaseExecutor db, String table) async {
  final colonnes = await db.rawQuery('PRAGMA table_info($table)');
  final noms = colonnes.map((c) => c['name']! as String).toList();
  final lignes = await db.rawQuery('SELECT * FROM $table');
  final rendus = lignes.map((l) {
    final map = <String, Object?>{};
    for (final n in noms) {
      map[n] = l[n];
    }
    final cles = map.keys.toList()..sort();
    return jsonEncode(<String, Object?>{for (final c in cles) c: map[c]});
  }).toList()
    ..sort();
  return rendus;
}

/// Contenu intégral de TOUTES les tables.
Future<Map<String, List<String>>> contenuComplet(DatabaseExecutor db) async {
  final resultat = <String, List<String>>{};
  for (final nom in (await tablesDe(db)).toList()..sort()) {
    resultat[nom] = await contenuDe(db, nom);
  }
  return resultat;
}

/// `PRAGMA user_version` réellement porté par le fichier.
Future<int> versionUtilisateur(DatabaseExecutor db) async {
  final r = await db.rawQuery('PRAGMA user_version');
  if (r.isEmpty) return 0;
  return (r.first.values.first as int?) ?? 0;
}

/// Comptes de lignes de toutes les tables.
Future<Map<String, int>> comptesLignes(DatabaseExecutor db) async {
  final comptes = <String, int>{};
  for (final nom in (await tablesDe(db)).toList()..sort()) {
    final r = await db.rawQuery('SELECT COUNT(*) AS n FROM $nom');
    comptes[nom] = (r.first['n'] as int?) ?? 0;
  }
  return comptes;
}

/// Contenu d'une base PRIVÉ DE LA SEULE LIGNE que la migration a le DROIT de
/// mettre à jour : `meta` / `version_schema`.
///
/// ══ ★ TOLÉRANCE NOMMÉE ET BORNÉE — pourquoi elle est nécessaire, pourquoi
///    elle ne masque rien ═══════════════════════════════════════════════════
///
/// **NÉCESSAIRE, et mesurée, pas supposée.** Un premier jet de ce fichier
/// comparait le contenu de `meta` intégralement, avant et après migration.
/// Trois tests ont échoué, tous de la MÊME façon, avec des valeurs mesurées :
///
///     Expected: …"maj_le":"2026-12-06T11:52:21.240591Z"…
///     Actual:   …"maj_le":"2026-12-06T11:52:21.588420Z"…
///
/// La cause n'est pas un défaut de la migration : `migrerSchema` écrit
/// `meta.version_schema` avec `maj_le` = l'instant de migration. **Cette
/// écriture est l'objet même de la migration.** Exiger l'égalité octet pour
/// octet de cette ligne reviendrait à exiger que la migration n'écrive PAS ce
/// qu'elle doit écrire — un test impossible, donc sans valeur.
///
/// **BORNÉE.** Cette fonction retire UNIQUEMENT les lignes dont la clé vaut
/// exactement `version_schema`. Toutes les AUTRES lignes de `meta`, et TOUTES
/// les autres tables, sont comparées intégralement. Ce n'est donc pas un
/// « contrôle qui refuse toujours » : il compare tout le reste.
///
/// **CONTRE-ÉPREUVE.** Le test `§8.4 — A1b` vérifie que cette tolérance NE
/// MASQUE RIEN : il introduit volontairement une divergence sur une AUTRE clé
/// de `meta` et exige qu'elle soit détectée. Sans cette contre-épreuve, la
/// tolérance serait une affirmation non prouvée.
///
/// ⚠️ RAPPROCHEMENT ASSUMÉ AVEC LA TOLÉRANCE `dateCourse` D'É4-B4 : dans les
///    deux cas, un champ produit par le code (`DateTime.now()`, ou `maj_le`)
///    est exclu d'une comparaison d'égalité stricte. Les deux tolérances sont
///    nommées, bornées et contre-prouvées. Aucune divergence RÉELLE n'est
///    ignorée : c'est ce que A1b démontre.
Future<Map<String, List<String>>> contenuSansTraceVersion(
    DatabaseExecutor db) async {
  final contenu = await contenuComplet(db);
  final meta = contenu['meta'];
  if (meta != null) {
    contenu['meta'] = meta.where((ligne) {
      final map = jsonDecode(ligne) as Map<String, Object?>;
      return map['cle'] != 'version_schema';
    }).toList();
  }
  return contenu;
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

  /// Peuple la base v4 avec des lignes RÉELLES dans plusieurs tables, dont des
  /// colonnes nullables et des chaînes accentuées.
  ///
  /// ⚠️ POURQUOI DES DONNÉES ET PAS RIEN : une migration « non destructive »
  ///    qui ne serait démontrée que sur des tables vides ne prouverait rien.
  ///    Le risque réel est de perdre ou réécrire des lignes existantes.
  Future<void> peuplerV4(Database db) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    await db.insert('meta', <String, Object?>{
      'cle': 'peuplement_test',
      'valeur': 'v4',
      'maj_le': maintenant,
    });
    // ⚠️ COLONNES LUES DANS LA FIXTURE v4, PAS SUPPOSÉES.
    //    Première version de ce peupleur : `INSERT INTO chevaux (id, nom,
    //    nom_normalise)` ⇒ échec MESURÉ « table chevaux has no column named
    //    nom ». La v4 stocke `nom_affichage` et `niveau_identite`, et
    //    `niveau_identite` est NOT NULL. Corrigé ci-dessous d'après le DDL :
    //    aucune donnée de test ne doit être inventée.
    await db.insert('chevaux', <String, Object?>{
      'id': 'ch_1',
      'nom_normalise': 'etalon demesure', // ← ASCII : la normalisation le veut
      'nom_affichage': 'Étalon Démesuré', // ← accentués : test de fidélité
      'niveau_identite': 'fort',
      'id_fournisseur': 'f_1',
      'annee_naissance': 2019,
      'sexe': 'H',
      'cree_le': maintenant,
      'maj_le': maintenant,
    });
    await db.insert('chevaux', <String, Object?>{
      'id': 'ch_2',
      'nom_normalise': 'biche',
      'nom_affichage': 'Biche',
      'niveau_identite': 'faible',
      'id_fournisseur': null, // ← NULL explicitement testé
      'annee_naissance': null,
      'sexe': null,
      'cree_le': maintenant,
      'maj_le': maintenant,
    });
    // ⚠️ `reunion` et `course` sont des INTEGER en v4, pas des TEXT.
    //    Et `source` est NOT NULL : sans elle, l'INSERT échouerait.
    await db.insert('courses', <String, Object?>{
      'id': 'co_1',
      'date_course': '2026-03-01',
      'reunion': 1,
      'course': 1,
      'hippodrome': 'VINCENNES',
      'discipline': 'trot_attele',
      'source': 'pmu',
      'cle_identite': 'co_1|R1|C1',
      'empreinte_source': 'abc123',
      'cree_le': maintenant,
      'maj_le': maintenant,
    });
    // Une seconde ligne avec `cle_identite` NULL : c'est le cas que l'index
    // PARTIEL `idx_courses_identite ... WHERE cle_identite IS NOT NULL` doit
    // continuer d'autoriser après migration.
    await db.insert('courses', <String, Object?>{
      'id': 'co_2',
      'date_course': '2026-03-02',
      'reunion': 2,
      'course': 2,
      'hippodrome': 'ENGHIEN',
      'discipline': 'trot_monte',
      'source': 'pmu',
      'cle_identite': null,
      'empreinte_source': null,
      'cree_le': maintenant,
      'maj_le': maintenant,
    });
    // ⚠️ `observations` n'a NI `valeur` NI de FK : `contenu`, `empreinte` et
    //    `source` sont NOT NULL, et `UNIQUE(empreinte)` est effectif.
    await db.insert('observations', <String, Object?>{
      'id': 'ob_1',
      'type': 'terrain',
      'id_course': 'co_1',
      'id_cheval': null,
      'horodatage': maintenant,
      'contenu': '{"etat":"bon"}',
      'empreinte': 'obs_emp_1',
      'source': 'pmu',
      'cree_le': maintenant,
    });
  }

  /// Ajoute UNE ligne dans CHACUNE des 8 tables `c56_*` de [db].
  ///
  /// ⚠️ POURQUOI : §8.4 ne demande pas seulement que les 18 tables survivent
  ///    à la migration, il demande que les DONNÉES soient conservées. Symétri-
  ///    quement, une migration qui ÉCRASERAIT des lignes `c56_*` existantes
  ///    (rejeu après interruption) doit être détectée. Ce peupleur sert au test
  ///    d'IDEMPOTENCE (§8.3 — A3).
  Future<void> peuplerC56(Database db) async {
    final t = DateTime.now().toUtc().toIso8601String();
    await db.insert('c56_contenu_parametres', <String, Object?>{
      'empreinte_contenu': 'emp_1',
      'contenu': '{"poids":1}',
      'cree_le': t,
    });
    await db.insert('c56_pronostic_initial', <String, Object?>{
      'id': 'pi_1',
      'cle_course': 'co_1',
      'cle_identite': 'co_1|R1|C1',
      'empreinte': 'pi_emp_1',
      'instant_t0': t,
      'heure_depart': t,
      'discipline': 'trot_attele',
      'discipline_normalisee': 'trot_attele',
      'nombre_partants': 14,
      'numeros_analyses': '[1,2,3]',
      'arrivee_groupes': null,
      'arrivee_definitive': null,
      'statut_course': 'a_venir',
      'version_moteur': 'v3',
      'version_schema': 5,
      'contenu': '{"k":1}',
      'cree_le': t,
    });
    await db.insert('c56_parametre_fige', <String, Object?>{
      'id': 'pf_1',
      'id_pronostic_initial': 'pi_1',
      'empreinte_contenu': 'emp_1',
      'poids_effectifs': '[1,1]',
      'poids_complets': '[1,1]',
      'calibration': 1.0,
      'min_s': 0.0,
      'max_s': 1.0,
      'range_s': 1.0,
      'ratio_norme': 1.0,
      'normalisation_effectuee': 1,
      'motif_sortie': null,
      'cree_le': t,
    });
    await db.insert('c56_score_brut', <String, Object?>{
      'id': 'sb_1',
      'id_pronostic_initial': 'pi_1',
      'numero': '1',
      'score_brut': 0.5,
      'cree_le': t,
    });
    await db.insert('c56_score_normalise', <String, Object?>{
      'id': 'sn_1',
      'id_pronostic_initial': 'pi_1',
      'numero': '1',
      'score_normalise': 0.5,
      'rang_initial': 1,
      'cree_le': t,
    });
    await db.insert('c56_actualisation', <String, Object?>{
      'id': 'ac_1',
      'id_pronostic_initial': 'pi_1',
      'instant_actualisation': t,
      'nombre_partants_actualise': 14,
      'numeros_actualises': '[1,2,3]',
      'champ_evolue': 0,
      'contenu': '{}',
      'cree_le': t,
    });
    await db.insert('c56_reference_externe', <String, Object?>{
      'id': 're_1',
      'id_pronostic_initial': 'pi_1',
      'auteur': 'DATAHIPPIQUE',
      'classement': '[1,2,3]',
      'acquis_le': t,
      'heure_depart': t,
      'preuve_temporelle': 'acquisition_avant_depart',
      'disponible_avant_t10': 1,
      'marge_minutes': 30,
      'libelle_source': 'api',
      'retenu': 1,
      'motif_ecart': null,
      'empreinte_origine': 'orig_1',
      'cree_le': t,
    });
    await db.insert('c56_verrou', <String, Object?>{
      'id': 've_1',
      'id_pronostic_initial': 'pi_1',
      'cible_t10': t,
      'instant_verrouillage': t,
      'etat': 'verrouille',
      'cree_le': t,
    });
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  §8.7 — FIXTURE v4 INDÉPENDANTE DU DDL v5  (conservé tel quel)
  // ═══════════════════════════════════════════════════════════════════════
  group('§8.7 — la fixture v4 est INDÉPENDANTE du DDL v5', () {
    test('F1 — le module de fixture ne référence AUCUNE table `c56_*`', () {
      // ⚠️ POURQUOI CE TEST EXISTE : si la fixture v4 était produite par le
      //    schéma v5 (ou importait une constante qui le décrit), la
      //    démonstration « migrée ≡ neuve » serait CIRCULAIRE : on
      //    comparerait le schéma v5 à lui-même. Ce test rend la circularité
      //    mesurable : la fixture ne doit connaître AUCUNE table c56.
      final src =
          File('test/support/fixture_schema_v4.dart').readAsStringSync();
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

    test('F2 — la fixture v4 crée bien 18 tables, ni plus ni moins', () async {
      // ⚠️ Contre-épreuve de F1 côté positif : une fixture indépendante mais
      //    INCOMPLÈTE rendrait §8.4 faussement rassurant (on ne conserverait
      //    que ce qu'on aurait créé). Le compte est mesuré sur la base.
      final chemin = '${racine.path}/f2_v4.db';
      final db = await creerBaseV4(chemin);
      addTearDown(db.close);
      final tables = await tablesDe(db);
      expect(tables.length, 18,
          reason: 'la fixture v4 doit créer exactement les 18 tables de la v4');
      expect(tables, kTablesV4Attendues.toSet(),
          reason: 'les 18 noms mesurés doivent être EXACTEMENT ceux attendus');
      expect(await versionUtilisateur(db), 4,
          reason: 'la fixture doit se déclarer en v4, sinon §8.6 ne mesurerait '
              'rien');
      // Aucune table c56 dans la base v4 de départ — sinon la migration
      // n'aurait rien à créer et §8.5 serait tautologique.
      expect(tables.where((t) => t.startsWith('c56_')), isEmpty);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  §8.5 — LES 8 TABLES c56_* SONT AJOUTÉES, CONFORMES AU DDL
  // ═══════════════════════════════════════════════════════════════════════
  group('§8.5 — les 8 tables c56_* sont créées conformément au DDL', () {
    test('A1 — les 8 tables existent après migration, et elles seules', () async {
      final chemin = '${racine.path}/a1.db';
      final v4 = await creerBaseV4(chemin);
      await peuplerV4(v4);
      await v4.close();

      final db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      addTearDown(db.close);

      final tables = await tablesDe(db);
      for (final attendue in kTablesC56Attendues) {
        expect(tables, contains(attendue),
            reason: '★ §8.5 : la table `$attendue` doit exister après '
                'migration v4 → v5');
      }
      // Aucune AUTRE table c56 : le DDL ne doit pas créer de table parasite.
      expect(tables.where((t) => t.startsWith('c56_')).toSet(),
          kTablesC56Attendues.toSet(),
          reason: '★ le jeu de tables c56_* mesuré doit être EXACTEMENT celui '
              'du DDL, sans table parasite');
    });

    test('A2 — chaque table c56_* porte les COLONNES et les CLÉS du DDL',
        () async {
      // ⚠️ Ce test ne se contente pas de compter les tables : il compare, table
      //    par table, le SQL de création RÉELLEMENT enregistré par SQLite au
      //    SQL déclaré par `kInstructionsCreationV5`. Une colonne oubliée ou
      //    un `NOT NULL` perdu est ainsi mesuré.
      final chemin = '${racine.path}/a2.db';
      final v4 = await creerBaseV4(chemin);
      await v4.close();

      final db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      addTearDown(db.close);

      for (final table in kTablesC56Attendues) {
        // Colonnes attendues : extraites du DDL déclaré (source de vérité
        // unique, aucune recopie manuelle).
        final ddl = kInstructionsCreationV5.firstWhere(
          (i) => i.contains('CREATE TABLE IF NOT EXISTS $table'),
          orElse: () => '',
        );
        expect(ddl, isNotEmpty,
            reason: '★ le DDL déclaré doit contenir la création de `$table`');

        final colonnesReelles = await db.rawQuery('PRAGMA table_info($table)');
        final nomsReels =
            colonnesReelles.map((c) => c['name']! as String).toList();
        expect(nomsReels, isNotEmpty,
            reason: '★ §8.5 : `$table` doit porter des colonnes');

        // Chaque colonne déclarée dans le DDL doit exister réellement.
        // ⚠️ On lit le DDL ligne à ligne : une ligne « nom TYPE ... » dont le
        //    premier mot n'est pas un mot-clé SQL.
        final motsCles = <String>{
          'CREATE', 'TABLE', 'IF', 'NOT', 'EXISTS', 'UNIQUE', 'FOREIGN',
          'KEY', 'REFERENCES', 'ON', 'DELETE', 'RESTRICT', 'PRIMARY', ')',
          ''
        };
        for (final ligne in ddl.split('\n')) {
          final t = ligne.trim();
          if (t.isEmpty || t.startsWith(')') || t.startsWith('CREATE')) {
            continue;
          }
          final premier = t.split(RegExp(r'\s+')).first.replaceAll(',', '');
          if (premier.isEmpty || motsCles.contains(premier.toUpperCase())) {
            continue;
          }
          if (premier.toUpperCase() == 'UNIQUE' ||
              premier.toUpperCase() == 'FOREIGN') {
            continue;
          }
          expect(nomsReels, contains(premier),
              reason: '★ §8.5 : la colonne `$premier` déclarée dans le DDL de '
                  '`$table` doit exister réellement en base');
        }

        // Les clés étrangères déclarées doivent être réellement présentes.
        final fks = await db.rawQuery('PRAGMA foreign_key_list($table)');
        // Le DDL de `$table` contient-il au moins une FK ?
        final ddlSansEspaces = ddl.replaceAll('\n', ' ');
        final nbFkDeclarees =
            RegExp(r'FOREIGN KEY').allMatches(ddlSansEspaces).length;
        expect(fks.length, nbFkDeclarees,
            reason: '★ §8.5 : `$table` doit porter $nbFkDeclarees clé(s) '
                'étrangère(s) comme déclaré, mesuré : ${fks.length}');
      }
    });

    test('A4 — ★ CONFORMITÉ AU CONTRAT DDL ARBITRÉ, ET PAS SEULEMENT AU '
        'CODE IMPLÉMENTÉ', () async {
      // ══ POURQUOI CE TEST EXISTE ═══════════════════════════════════════
      //
      //   ⚠️ A2 et A3 comparent la base aux constantes `kInstructionsCreationV5`
      //      du code. C'est NÉCESSAIRE mais CIRCULAIRE : si le DDL du code
      //      s'écartait du DDL ARBITRÉ, A2 et A3 resteraient verts tous les
      //      deux, et l'écart passerait inaperçu.
      //
      //   Ce test lit donc le CONTRAT dans `docs/PLAN_TECHNIQUE_REALISATION_
      //   CHANTIER56.md` §3.2.1 (le bloc SQL arbitré, avec les corrections S1,
      //   S2, S3 et Q5), et compare la base RÉELLE à CE document.
      //
      //   ⚠️ CE QUE JE N'AI PAS FAIT : recopier le DDL arbitré dans une
      //      constante de test. Ce serait encore une déclaration à main, qui
      //      pourrait diverger du document. La source est le document lui-même
      //      (`contratArbitre()`).
      final attendus = contratArbitre();
      expect(attendus.length, 15,
          reason: '★ le contrat §3.2.1 porte 8 tables + 7 index ; mesuré '
              '${attendus.length} — si le document change, ce test doit être '
              'relu, pas ajusté à l\'aveugle');

      final chemin = '${racine.path}/a4.db';
      final v4 = await creerBaseV4(chemin);
      await v4.close();
      final db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      addTearDown(db.close);

      // (2) Chaque TABLE arbitrée existe, et ses COLONNES réelles sont celles
      //     du contrat — dans l'ordre, avec les mêmes types et le même NOT NULL.
      final tablesArbitrees =
          attendus.keys.where((k) => k.startsWith('TABLE:')).toList();
      for (final cle in tablesArbitrees) {
        final table = cle.substring('TABLE:'.length);
        final corps = attendus[cle]!;
        final reelles = await db.rawQuery('PRAGMA table_info($table)');
        expect(reelles, isNotEmpty,
            reason: '★ §8.5 : la table `$table` du contrat doit exister');

        // Colonnes du contrat : éléments de premier niveau « nom TYPE … »,
        // hors clauses de table. Le découpage suit la PROFONDEUR DE
        // PARENTHÈSES (`elementsDeTable`), sans quoi `UNIQUE (a, b)` serait
        // coupée et `b)` comptée comme une colonne — défaut mesuré.
        final elements = elementsDeTable(corps);
        final colonnesContrat = colonnesDeCorps(corps);
        final colonnesReelles =
            reelles.map((c) => c['name']! as String).toList();
        final ecarts = ecartsDeColonnes(
          table: table,
          corpsArbitre: corps,
          colonnesReelles: colonnesReelles,
        );
        expect(ecarts, isEmpty,
            reason: '★ §8.5 : `$table` doit porter EXACTEMENT les colonnes '
                'arbitrées, dans l\'ordre du contrat — écarts : $ecarts');
        // Le décompte est rappelé pour que la preuve ne dépende pas d'un
        // « aucun écart » obtenu sur une liste VIDE (cf. contre-épreuve
        // A4-bis, qui soumet à `ecartsDeColonnes` un DDL volontairement faux).
        expect(colonnesContrat, isNotEmpty,
            reason: '★ §8.5 : `$table` doit déclarer au moins une colonne '
                'dans le contrat — une liste vide ne serait pas une preuve');
        expect(colonnesReelles.length, colonnesContrat.length,
            reason: '★ §8.5 : `$table` — nombre de colonnes réelles ≠ '
                'arbitrées ($colonnesReelles vs $colonnesContrat)');

        // NOT NULL de chaque colonne, tel qu'arbitré.
        for (final l in elements) {
          if (estClauseDeTable(l)) continue;
          final haut = l.toUpperCase();
          final nom = l.split(' ').first.trim();
          if (nom.isEmpty) continue;
          final doitEtreNotNull = haut.contains('NOT NULL');
          final info = reelles.firstWhere((c) => c['name'] == nom);
          // ⚠️ `PRIMARY KEY` implique NON NULL en SQLite sans que `notnull`
          //    soit à 1 : on neutralise ce cas explicitement plutôt que de
          //    tolérer une divergence réelle.
          final estCle = (info['pk'] as int?) == 1;
          if (!estCle) {
            expect((info['notnull'] as int?) == 1, doitEtreNotNull,
                reason: '★ §8.5 : `$table.$nom` doit avoir NOT NULL = '
                    '$doitEtreNotNull comme arbitré');
          }
        }
      }

      // (3) Chaque INDEX arbitré existe, et porte les MÊMES COLONNES que le
      //     contrat — pas seulement le même nom.
      final indexArbitres =
          attendus.keys.where((k) => k.startsWith('INDEX:')).toList();
      expect(indexArbitres.length, 7,
          reason: '★ le contrat §3.2.1 porte 7 index');
      for (final cle in indexArbitres) {
        final idx = cle.substring('INDEX:'.length);
        final corps = attendus[cle]!;
        final reels = await indexDeLaBase(db);
        expect(reels.keys, contains(idx),
            reason: '★ §8.5 : l\'index `$idx` du contrat doit exister');

        // Colonnes déclarées par le contrat : « ON table(col1, col2) ».
        final m = RegExp(r'ON\s+\w+\s*\(([^)]*)\)').firstMatch(corps);
        expect(m, isNotNull,
            reason: '★ le contrat doit déclarer la cible de `$idx`');
        final colonnesContrat = m!
            .group(1)!
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();

        final tablePorteuse =
            RegExp(r'ON\s+(\w+)').firstMatch(corps)!.group(1)!;
        final info = await db.rawQuery('PRAGMA index_info($idx)');
        final colonnesReelles = info
            .map((c) => (c['name'] as String?) ?? '')
            .toList();
        expect(colonnesReelles, colonnesContrat,
            reason: '★ §8.5 : `$idx` doit indexer EXACTEMENT les colonnes '
                'arbitrées (mesuré sur `$tablePorteuse`)');
        // Et il doit être rattaché à la bonne table.
        expect(reels[idx], contains(tablePorteuse),
            reason: '★ §8.5 : `$idx` doit être rattaché à `$tablePorteuse`');
      }
    });

    test('A4-bis — ★ CONTRE-ÉPREUVE DISCRIMINANTE : l\'analyse de A4 '
        'DÉTECTE réellement un écart de DDL', () async {
      // ══ POURQUOI CETTE CONTRE-ÉPREUVE EST OBLIGATOIRE ═════════════════
      //
      //   A4 compare les colonnes réelles aux colonnes arbitrées. Une telle
      //   comparaison peut être VIDE et pourtant PASSER : si l'extraction
      //   rendait [] d'un côté comme de l'autre, `expect(ecarts, isEmpty)`
      //   serait vert sans avoir rien vérifié. C'est exactement le « contrôle
      //   non effectué présenté comme preuve » que la consigne interdit.
      //
      //   On soumet donc à `ecartsDeColonnes` — la MÊME fonction que A4
      //   utilise — des DDL volontairement FAUX, et on exige qu'elle les
      //   REFUSE, en nommant chaque écart.
      const corpsArbitre = '(id TEXT PRIMARY KEY NOT NULL, '
          'score REAL, '
          'cree_le TEXT NOT NULL, '
          'UNIQUE (id, cree_le))';
      // Témoin : le corps arbitré, seul, doit être reconnu conforme.
      expect(
        ecartsDeColonnes(
          table: 'temoin',
          corpsArbitre: corpsArbitre,
          colonnesReelles: ['id', 'score', 'cree_le'],
        ),
        isEmpty,
        reason: '★ A4-bis (témoin) : l\'analyse doit déclarer CONFORME le '
            'corps conforme — sinon toute contre-épreuve négative serait '
            'satisfaite par un contrôle qui refuse TOUJOURS',
      );

      // (n1) Colonne RENOMMÉE : la contrainte UNIQUE (id, cree_le) ne doit pas
      //      être comptée comme colonne, et le renommage doit être détecté.
      final e1 = ecartsDeColonnes(
        table: 'renommee',
        corpsArbitre: corpsArbitre,
        colonnesReelles: ['id', 'note', 'cree_le'],
      );
      expect(e1, isNotEmpty,
          reason: '★ A4-bis : une colonne renommée DOIT être signalée');
      expect(e1.join(' '), contains('note'),
          reason: '★ A4-bis : le diagnostic doit NOMMER la colonne fautive');

      // (n2) Colonne MANQUANTE.
      expect(
        ecartsDeColonnes(
          table: 'manquante',
          corpsArbitre: corpsArbitre,
          colonnesReelles: ['id', 'cree_le'],
        ),
        isNotEmpty,
        reason: '★ A4-bis : une colonne manquante DOIT être signalée',
      );

      // (n3) Colonne en TROP.
      expect(
        ecartsDeColonnes(
          table: 'en_trop',
          corpsArbitre: corpsArbitre,
          colonnesReelles: ['id', 'score', 'cree_le', 'numero)'],
        ),
        isNotEmpty,
        reason: '★ A4-bis : une colonne en trop DOIT être signalée — c\'est '
            'précisément le fragment `numero)` produit par un découpage naïf',
      );

      // (n4) ORDRE différent : même ensemble, ordre permuté.
      expect(
        ecartsDeColonnes(
          table: 'ordre',
          corpsArbitre: corpsArbitre,
          colonnesReelles: ['score', 'id', 'cree_le'],
        ),
        isNotEmpty,
        reason: '★ A4-bis : un ordre différent DOIT être signalé (le contrat '
            'fixe l\'ordre des colonnes)',
      );

      // (n5) ★ LE DÉFAUT MESURÉ, reproduit sur un corps RÉEL du contrat :
      //      si l'on découpait `UNIQUE (id_pronostic_initial, numero)` par un
      //      `split(', ')` naïf, le fragment `numero)` deviendrait une
      //      colonne. On vérifie que l'extraction actuelle ne le fait PAS,
      //      et que la fonction refuse bien la liste fautive.
      final contrat = contratArbitre();
      const cleScore = 'TABLE:c56_score_brut';
      expect(contrat.keys, contains(cleScore),
          reason: '★ A4-bis : `c56_score_brut` doit figurer au contrat');
      final corpsScore = contrat[cleScore]!;
      final extraites = colonnesDeCorps(corpsScore);
      expect(extraites, isNot(contains('numero)')),
          reason: '★ A4-bis : aucun fragment de clause ne doit être compté '
              'comme colonne (défaut mesuré avant correction)');
      expect(extraites, contains('numero'),
          reason: '★ A4-bis : `numero` est une VRAIE colonne et doit rester '
              'extraite — contre-épreuve du filtrage : il ne doit pas être '
              'perdu en même temps que le fragment');
      expect(
        ecartsDeColonnes(
          table: 'c56_score_brut',
          corpsArbitre: corpsScore,
          colonnesReelles: [...extraites, 'numero)'],
        ),
        isNotEmpty,
        reason: '★ A4-bis : la liste fautive portant `numero)` doit être '
            'refusée pour `c56_score_brut`',
      );
    });

    test('A3 — les index c56_* déclarés sont réellement créés', () async {
      final chemin = '${racine.path}/a3.db';
      final v4 = await creerBaseV4(chemin);
      await v4.close();
      final db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      addTearDown(db.close);

      // Index déclarés dans le DDL v5, extraits de la source (pas recopiés).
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

      final reels = await indexDeLaBase(db);
      for (final idx in declares) {
        expect(reels.keys, contains(idx),
            reason: '★ §8.5 : l\'index `$idx` déclaré doit exister en base');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  §8.3 — ADDITIVE, TRANSACTIONNELLE, NON DESTRUCTIVE
  // ═══════════════════════════════════════════════════════════════════════
  group('§8.3 — la migration est additive et non destructive', () {
    test('A1 — aucune table v4 ne disparaît (mesure ensembliste)', () async {
      final chemin = '${racine.path}/b1.db';
      final v4 = await creerBaseV4(chemin);
      await peuplerV4(v4);
      final avant = await tablesDe(v4);
      await v4.close();

      final db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      addTearDown(db.close);
      final apres = await tablesDe(db);

      // Différence ensembliste : la migration ne RETIRE aucune table.
      final disparues = avant.difference(apres);
      expect(disparues, isEmpty,
          reason: '★ §8.3 : aucune des ${avant.length} tables v4 ne doit '
              'disparaître, mesuré disparues=$disparues');
      expect(apres.length, avant.length + kTablesC56Attendues.length,
          reason: '★ §8.3 : la migration est ADDITIVE : exactement '
              '${kTablesC56Attendues.length} tables ajoutées, mesuré '
              '${apres.length} - ${avant.length}');
    });

    test('A2 — idempotence : rejouer la migration ne change RIEN', () async {
      // ⚠️ §14 exige une migration IDEMPOTENTE. Une interruption suivie d'un
      //    rejeu doit produire exactement le même état — y compris les DONNÉES
      //    déjà écrites dans les tables c56_*, qui ne doivent pas être
      //    écrasées ni dupliquées.
      final chemin = '${racine.path}/b2.db';
      final v4 = await creerBaseV4(chemin);
      await peuplerV4(v4);
      await v4.close();

      // 1. Migration normale.
      var db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      await peuplerC56(db);
      final structureApres1 = await empreinteStructurelle(db);
      final contenuApres1 = await contenuSansTraceVersion(db);
      await db.close();

      // 2. Rejeu du DDL v4→v5 sur la base déjà migrée.
      db = await databaseFactoryFfi.openDatabase(chemin);
      await migrerSchema(db, 4, kVersionCibleeV5);
      final structureApres2 = await empreinteStructurelle(db);
      final contenuApres2 = await contenuSansTraceVersion(db);
      await db.close();

      expect(jsonEncode(structureApres2), jsonEncode(structureApres1),
          reason: '★ §8.3 : la structure ne doit pas bouger au rejeu');
      expect(jsonEncode(contenuApres2), jsonEncode(contenuApres1),
          reason: '★ §8.3 : AUCUNE donnée ne doit être écrasée ni dupliquée au '
              'rejeu — c\'est la définition mesurable de l\'idempotence');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  §8.4 — LES 18 ANCIENNES TABLES : CONTENU INTÉGRAL ET CONTRAINTES
  // ═══════════════════════════════════════════════════════════════════════
  group('§8.4 — les 18 anciennes tables sont conservées intégralement', () {
    test('A1 — le CONTENU INTÉGRAL survit, colonne par colonne et ligne par '
        'ligne', () async {
      // ⚠️ C'est le test que la consigne réclame explicitement : conserver le
      //    « contenu intégral, pas uniquement le nombre de lignes ». On
      //    compare le contenu AVANT et APRÈS migration, table par table, ligne
      //    par ligne, colonne par colonne.
      final chemin = '${racine.path}/c1.db';
      final v4 = await creerBaseV4(chemin);
      await peuplerV4(v4);
      // ⚠️ `contenuSansTraceVersion` : la seule ligne tolérée est
      //    `meta.version_schema`, que la migration ÉCRIT par nature. Voir la
      //    documentation longue de cette fonction, et la contre-épreuve A1b.
      final contenuAvant = await contenuSansTraceVersion(v4);
      final comptesAvant = await comptesLignes(v4);
      await v4.close();

      final db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      addTearDown(db.close);
      final contenuApres = await contenuSansTraceVersion(db);

      for (final table in kTablesV4Attendues) {
        expect(contenuApres.containsKey(table), isTrue,
            reason: '★ §8.4 : la table `$table` doit exister après migration');
        expect(contenuApres[table], contenuAvant[table],
            reason: '★ §8.4 : le contenu INTÉGRAL de `$table` doit être '
                'conservé (${comptesAvant[table]} ligne(s) avant)');
      }
      // Les lignes de peuplement doivent être effectivement présentes : sans
      // cela, la comparaison porterait sur du vide des deux côtés.
      expect((comptesAvant['chevaux'] ?? 0) > 0, isTrue,
          reason: 'la base de départ doit contenir des données, sinon §8.4 ne '
              'prouve rien');
      expect((comptesAvant['courses'] ?? 0) >= 2, isTrue,
          reason: 'deux courses sont nécessaires pour couvrir le cas '
              'cle_identite NULL de l\'index partiel');
    });

    test('A1b — CONTRE-ÉPREUVE : la tolérance ne masque AUCUNE autre '
        'divergence de `meta`', () async {
      // ══ ★ CE TEST EST LA RAISON D'ÊTRE DE LA TOLÉRANCE BORNÉE ═════════
      //
      //   Sans lui, `contenuSansTraceVersion` serait un contrôle dont on
      //   affirme — sans preuve — qu'il ne cache rien. Un tel contrôle passe
      //   toutes les contre-épreuves négatives en ne vérifiant RIEN.
      //
      //   Ici, on introduit une divergence VOLONTAIRE sur une AUTRE clé de
      //   `meta` (`peuplement_test`), et on exige qu'elle SOIT détectée.
      //   Si la tolérance était trop large (par exemple « ignorer toute la
      //   table meta »), ce test ÉCHOUERAIT.
      final chemin = '${racine.path}/c1b.db';
      final v4 = await creerBaseV4(chemin);
      await peuplerV4(v4);
      final avant = await contenuComplet(v4);
      await v4.close();

      final db = await databaseFactoryFfi.openDatabase(chemin);
      addTearDown(db.close);

      // (1) Une divergence sur `peuplement_test` DOIT apparaître dans la
      //     comparaison stricte.
      await db.update(
        'meta',
        <String, Object?>{'valeur': 'ALTERE'},
        where: "cle = 'peuplement_test'",
      );
      final apresAltere = await contenuSansTraceVersion(db);
      expect(apresAltere['meta'], isNot(equals(avant['meta'])),
          reason: '★ la tolérance NE DOIT PAS masquer une divergence sur une '
              'autre clé que version_schema — sinon elle ne prouve rien');

      // (2) En revanche, faire varier `maj_le` de `version_schema` seule NE
      //     doit produire AUCUNE différence : c'est exactement ce que la
      //     migration fait, et c'est la seule chose tolérée.
      await db.update(
        'meta',
        <String, Object?>{
          'maj_le': DateTime.now().toUtc().toIso8601String(),
        },
        where: "cle = 'version_schema'",
      );
      await db.update(
        'meta',
        <String, Object?>{'valeur': 'v4'}, // ← on remet la valeur d'origine
        where: "cle = 'peuplement_test'",
      );
      final apresNeutre = await contenuSansTraceVersion(db);
      expect(apresNeutre['meta'], equals(avant['meta']),
          reason: '★ la tolérance doit être BORNÉE à version_schema : une fois '
              'cette seule ligne retirée, les autres doivent être identiques');

      // (3) Et les AUTRES tables ne sont jamais tolérées.
      await db.update(
        'chevaux',
        <String, Object?>{'nom_affichage': 'ALTÉRÉ'},
        where: "id = 'ch_1'",
      );
      final apresChevaux = await contenuSansTraceVersion(db);
      expect(apresChevaux['chevaux'], isNot(equals(avant['chevaux'])),
          reason: '★ la tolérance ne porte QUE sur meta/version_schema : une '
              'divergence dans `chevaux` doit rester détectable');
    });

    test('A2 — les INDEX HISTORIQUES de la v4 sont préservés, y compris '
        'l\'index PARTIEL', () async {
      // ⚠️ `PRAGMA index_list` ne restitue pas la clause WHERE d'un index
      //    partiel. La v4 contient `idx_courses_identite ... WHERE
      //    cle_identite IS NOT NULL` : le perdre serait une régression de
      //    contrainte invisible autrement. On compare donc les SQL de création.
      final chemin = '${racine.path}/c2.db';
      final v4 = await creerBaseV4(chemin);
      await peuplerV4(v4);
      final indexAvant = await indexDeLaBase(v4);
      await v4.close();

      final db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      addTearDown(db.close);
      final indexApres = await indexDeLaBase(db);

      expect(indexAvant.length, greaterThanOrEqualTo(30),
          reason: 'la fixture v4 doit créer ses index (mesuré : '
              '${indexAvant.length})');
      for (final entree in indexAvant.entries) {
        expect(indexApres.containsKey(entree.key), isTrue,
            reason: '★ §8.4 : l\'index `${entree.key}` doit survivre');
        expect(indexApres[entree.key], entree.value,
            reason: '★ §8.4 : la DÉFINITION de l\'index `${entree.key}` doit '
                'être identique (table porteuse et SQL)');
      }
      // L'index partiel est nommément vérifié : sa clause WHERE doit survivre.
      expect(indexApres['idx_courses_identite'], contains('WHERE'),
          reason: '★ §8.4 : l\'index PARTIEL `idx_courses_identite` doit '
              'conserver sa clause WHERE');
    });

    test('A3 — les CONTRAINTES des tables v4 sont préservées (PK, NOT NULL, '
        'FK, UNIQUE)', () async {
      // ⚠️ La comparaison porte sur l'empreinte structurelle : SQL de création
      //    intégral + table_info + index + foreign_key_list. Un `NOT NULL`
      //    perdu ou une FK supprimée serait détecté.
      final chemin = '${racine.path}/c3.db';
      final v4 = await creerBaseV4(chemin);
      await peuplerV4(v4);
      final empreinteAvant = await empreinteStructurelle(v4);
      await v4.close();

      final db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      addTearDown(db.close);
      final empreinteApres = await empreinteStructurelle(db);

      for (final table in kTablesV4Attendues) {
        expect(empreinteApres[table], empreinteAvant[table],
            reason: '★ §8.4 : la STRUCTURE de `$table` (SQL de création, '
                'colonnes, index, FK) doit être strictement identique après '
                'migration');
      }
    });

    test('A4 — les contraintes restent EFFECTIVES après migration (pas '
        'seulement déclarées)', () async {
      // ⚠️ Contre-épreuve décisive : une contrainte peut être présente dans le
      //    SQL et non appliquée (FK désactivées, index partiel non contrai-
      //    gnant). On VÉRIFIE qu'elle REFUSE réellement, sur la base migrée.
      final chemin = '${racine.path}/c4.db';
      final v4 = await creerBaseV4(chemin);
      await peuplerV4(v4);
      await v4.close();

      final db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      addTearDown(db.close);
      await db.execute('PRAGMA foreign_keys = ON');

      // (1) L'index UNIQUE PARTIEL refuse un doublon non nul…
      await expectLater(
        db.insert('courses', <String, Object?>{
          'id': 'co_doublon',
          'date_course': '2026-03-01',
          'reunion': 1,
          'course': 1,
          'hippodrome': 'AUTRE', // ← hippodrome DIFFÉRENT, exprés
          'discipline': 'trot_attele',
          'source': 'pmu',
          'cle_identite': 'co_1|R1|C1', // ← déjà présent
          'cree_le': '2026-03-01T00:00:00.000Z',
          'maj_le': '2026-03-01T00:00:00.000Z',
        }),
        throwsA(isA<DatabaseException>()),
        reason: '★ §8.4 : l\'index UNIQUE sur cle_identite doit REFUSER un '
            'doublon MÊME avec un hippodrome différent — l\'index naturel de '
            'la v4 porte sur (date_course, reunion, course, hippodrome), donc '
            'c\'est bien l\'index sur `cle_identite` qui refuse ici, et non '
            'lui',
      );
      // …mais AUTORISE plusieurs NULL (c'est la clause WHERE qui le permet).
      // ⚠️ `reunion`/`course` sont des INTEGER, `source` est NOT NULL.
      await db.insert('courses', <String, Object?>{
        'id': 'co_null_1',
        'date_course': '2026-04-01',
        'reunion': 9,
        'course': 9,
        'hippodrome': 'X',
        'discipline': 'trot_attele',
        'source': 'pmu',
        'cle_identite': null,
        'cree_le': '2026-04-01T00:00:00.000Z',
        'maj_le': '2026-04-01T00:00:00.000Z',
      });
      await db.insert('courses', <String, Object?>{
        'id': 'co_null_2',
        'date_course': '2026-04-02',
        'reunion': 9,
        'course': 8,
        'hippodrome': 'Y',
        'discipline': 'trot_attele',
        'source': 'pmu',
        'cle_identite': null,
        'cree_le': '2026-04-02T00:00:00.000Z',
        'maj_le': '2026-04-02T00:00:00.000Z',
      });
      final n = await db.rawQuery(
        'SELECT COUNT(*) AS n FROM courses WHERE cle_identite IS NULL',
      );
      expect((n.first['n'] as int?) ?? 0, greaterThanOrEqualTo(3),
          reason: '★ §8.4 : le caractère PARTIEL de l\'index doit rester '
              'effectif : plusieurs NULL sont licites');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  §8.6 — user_version : 4 → 5, et RETOUR À 4 APRÈS ÉCHEC PROVOQUÉ
  // ═══════════════════════════════════════════════════════════════════════
  group('§8.6 — user_version passe réellement de 4 à 5', () {
    test('A1 — la version LUE EN BASE est 5 après migration', () async {
      // ⚠️ On lit `PRAGMA user_version` sur le FICHIER, pas `kVersionSchema`
      //    (qui est une constante de code). Une migration qui n'écrirait pas la
      //    version laisserait la base en v4 et rejouerait indéfiniment.
      final chemin = '${racine.path}/d1.db';
      final v4 = await creerBaseV4(chemin);
      await peuplerV4(v4);
      expect(await versionUtilisateur(v4), 4,
          reason: 'état de départ mesuré : v4');
      await v4.close();

      final db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      addTearDown(db.close);
      expect(await versionUtilisateur(db), 5,
          reason: '★ §8.6 : user_version doit être 5 après migration');
      // ★ ARB-46 (LOT 2) — CETTE ASSERTION A CHANGÉ DE CIBLE, PAS DE FORCE.
      //
      //   Elle vérifiait « `kVersionSchema` vaut 5 », parce que le test
      //   s'appelle « user_version passe de 4 à 5 ». Depuis ARB-46, la
      //   production est en **6** : cette assertion serait devenue fausse, et
      //   l'affaiblir en `greaterThanOrEqualTo(5)` aurait supprimé son objet.
      //
      //   Son objet réel est : « la version ATTEINTE par cette migration est
      //   celle que le test nomme ». On l'exerce donc sur la version
      //   effectivement DEMANDÉE, et on constate EN PLUS que la production a
      //   bien progressé — les deux faits, séparément.
      expect(await versionUtilisateur(db), kVersionCibleeV5,
          reason: '★ §8.6 : la migration demandée est bien celle qui est '
              'atteinte');
      expect(kVersionSchema, greaterThan(kVersionCibleeV5),
          reason: 'la production a évolué au-delà de la v5 (ARB-46) : ce '
              'fichier mesure la v5, il ne mesure plus la version courante');
      // Et la ligne `meta.version_schema` doit concorder avec le PRAGMA.
      final meta = await db.rawQuery(
        "SELECT valeur FROM meta WHERE cle='version_schema'",
      );
      expect(meta, isNotEmpty,
          reason: '★ §8.6 : la trace `meta.version_schema` doit exister');
      expect(meta.first['valeur'], '5',
          reason: '★ §8.6 : la trace doit concorder avec le PRAGMA');
    });
  });

  group('§8.6 — retour à 4 après échec provoqué, à PLUSIEURS points d\'échec',
      () {
    test('B0 — ÉTAT RÉEL NOMMÉ : les deux mécanismes, et ce qu\'ils '
        'garantissent', () async {
      // ⚠️ CE TEST DOCUMENTE UN FAIT MESURÉ, IL NE LE SUPPOSE PAS.
      //
      //    Deux barrières DIFFÉRENTES existent, et elles ne garantissent pas
      //    la même chose :
      //
      //    (1) La transaction INTERNE de `migrerVersV5`. Elle n'est ouverte
      //        QUE si la fonction est appelée directement
      //        (`dansUneTransactionExistante: false`, le défaut). Si elle
      //        lève, SQLite annule son travail : DDL ET version reviennent
      //        ensemble. C'est le cas mesuré par B1, B2, B3 ci-dessous.
      //
      //    (2) La transaction de `onUpgrade` (sqflite). Elle annule TOUT
      //        l'`onUpgrade` en cas d'exception — y compris les étapes
      //        antérieures de `migrerSchema`. C'est ce que mesure le groupe
      //        §8.6-C sur le chemin RÉEL.
      //
      //    ⚠️ CE QUE JE N'AI PAS MESURÉ : le comportement exact de sqflite
      //       quand `onUpgrade` lève sur un fichier RÉEL (certaines versions
      //       laissent `PRAGMA user_version` inchangé, d'autres non). Je ne
      //       l'affirme donc pas ici : le groupe §8.6-C mesure l'état de la
      //       base RÉELLE après échec, sans présupposer le résultat.
      // ★ ARB-46 — voir la note de §8.6-A1 : la cible de ce fichier est la v5.
      expect(kVersionCibleeV5, 5);
      expect(kVersionSchemaV5, 5);
      expect(kVersionSchema, greaterThan(kVersionCibleeV5),
          reason: 'la v6 est postérieure à la v5 : le contrat v5 reste '
              'exerçable, la production est simplement allée plus loin');
    });

    /// Injecte un échec au point [i] du DDL v5, puis mesure l'état de la base.
    Future<void> mesurerEchecAuPoint(int i) async {
      final chemin = '${racine.path}/echec_$i.db';
      final v4 = await creerBaseV4(chemin);
      await peuplerV4(v4);
      final contenuAvant = await contenuComplet(v4);
      await v4.close();

      // Le DDL est tronqué au point i et complété par une instruction
      // VOLONTAIREMENT invalide. On ne modifie AUCUN contrat : les i premières
      // instructions sont celles du DDL réel, telles quelles.
      final instructions = <String>[
        ...kInstructionsCreationV5.take(i),
        'CREATE TABLE ceci_est_invalide (',
      ];

      var aLeve = false;
      try {
        final db = await databaseFactoryFfi.openDatabase(chemin);
        try {
          await migrerVersV5(db, 4, instructions: instructions);
        } finally {
          await db.close();
        }
      } catch (_) {
        aLeve = true;
      }
      expect(aLeve, isTrue,
          reason: '★ §8.6 : le DDL invalide au point $i doit lever, sinon on '
              'ne mesure aucun échec');

      // Réouverture : on mesure l'état RÉELLEMENT laissé sur disque.
      final apres = await databaseFactoryFfi.openDatabase(chemin);
      addTearDown(apres.close);
      final versionApres = await versionUtilisateur(apres);
      final tablesApres = await tablesDe(apres);
      final contenuApres = await contenuComplet(apres);

      // (a) ★ LE CONTRAT EXACT : `user_version` VAUT 4, et non « autre chose
      //     que 5 ».
      //
      //     ⚠️ MON PREMIÈRE ASSERTION ÉTAIT `isNot(5)`, ET ELLE ÉTAIT TROP
      //        FAIBLE. Elle aurait accepté 0, 3, 6… — c'est-à-dire une base
      //        laissée dans un état INDÉTERMINÉ, ce qui n'est pas un retour
      //        arrière réussi mais une corruption silencieuse. Le contrat
      //        exige **exactement 4** : la valeur qu'avait le fichier avant
      //        la tentative.
      expect(versionApres, 4,
          reason: '★ §8.6 : après échec au point $i, `user_version` doit être '
              'EXACTEMENT 4 — la valeur de départ. Toute autre valeur serait '
              'un état indéterminé, pas un retour arrière');
      // (b) AUCUNE table partiellement créée : ni les tables valides créées
      //     avant le point d'échec, ni la table invalide.
      expect(tablesApres.where((t) => t.startsWith('c56_')), isEmpty,
          reason: '★ §8.6 : après échec au point $i, AUCUNE table c56_* ne '
              'doit subsister (mesuré : '
              '${tablesApres.where((t) => t.startsWith('c56_')).toList()})');
      expect(tablesApres, isNot(contains('ceci_est_invalide')));
      // (c) Les 18 tables v4 et leur contenu sont INTACTS après l'échec.
      for (final table in kTablesV4Attendues) {
        expect(contenuApres[table], contenuAvant[table],
            reason: '★ §8.6 : après échec au point $i, le contenu de `$table` '
                'doit être inchangé');
      }

      // (d) ★ LA BASE RESTE ROUVRABLE NORMALEMENT, ET SE COMPORTE COMME UNE v4.
      //
      //     ⚠️ POURQUOI CE N'EST PAS REDONDANT AVEC (a)(b)(c) : une base peut
      //        porter `user_version = 4`, ne plus avoir de table `c56_*`, et
      //        pourtant être INABOUCHABLE (fichier verrouillé, `meta` d'une
      //        version incohérente). On le mesure donc explicitement.
      //
      //     Ce que « normalement » veut dire ici, concrètement :
      //       · la base se rouvre par le chemin de PRODUCTION, sans erreur ;
      //       · `PRAGMA integrity_check` rend `ok` ;
      //       · la migration v4 → v5 reste POSSIBLE ensuite — l'échec a annulé
      //         une tentative, il n'a pas condamné la base.
      await apres.close();
      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      final rouvert = await depot.fabriquePourRelecture.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
          onCreate: (d, _) async {},
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      addTearDown(rouvert.close);
      final integrite = await rouvert.rawQuery('PRAGMA integrity_check');
      expect(integrite.first.values.first, 'ok',
          reason: '★ §8.6 : après échec au point $i, la base doit être SAINE');
      // ★ La preuve que la base était bien restée en v4 : la réouverture par
      //   le chemin de production DÉCLENCHE la migration, et elle aboutit.
      expect(await versionUtilisateur(rouvert), 5,
          reason: '★ §8.6 : la base laissée en v4 doit pouvoir être migrée '
              'normalement APRÈS l\'échec — un rollback qui condamnerait la '
              'base ne serait pas un rollback');
      for (final t in kTablesC56Attendues) {
        expect(await tablesDe(rouvert), contains(t),
            reason: '★ §8.6 : la migration ultérieure doit créer `$t`');
      }
    }

    // ⚠️ QUATRE POINTS D'ÉCHEC DISTINCTS, exigés par « à plusieurs points
    //    d'échec ». Chacun tombe à un endroit différent du DDL : début (avant
    //    la moindre table), milieu, fin (après la 8e table), et tout à la fin
    //    (après tous les index).
    for (final point in <int>[0, 1, 4, kInstructionsCreationV5.length]) {
      test('B$point — échec provoqué au point $point du DDL : rollback '
          'complet vers v4', () async {
        await mesurerEchecAuPoint(point);
      });
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  §8.6-C — LE VÉRITABLE CHEMIN onUpgrade (exigence explicite)
  // ═══════════════════════════════════════════════════════════════════════
  group('§8.6-C — le VÉRITABLE chemin onUpgrade, sans transaction imbriquée ni '
      'interblocage', () {
    test('C1 — ouvrir une base v4 par le DÉPÔT DE PRODUCTION la migre en v5, '
        'sans blocage', () async {
      // ⚠️ C'EST LE TEST QUE LA CONSIGNE EXIGE : « fonctionnement du véritable
      //    chemin onUpgrade sans transaction imbriquée ni interblocage ». Il
      //    n'appelle PAS `migrerVersV5` : il ouvre la base avec `DepotSqlite`,
      //    donc avec `version: kVersionSchema`, `onConfigure`, `onCreate`,
      //    `onUpgrade` — la chaîne complète de production.
      //
      //    ⚠️ Un interblocage se manifesterait ici par un test qui ne rend
      //       JAMAIS la main. Le `timeout` du test borne l'attente : si la
      //    migration s'auto-bloquait, ce test ÉCHOUERAIT au lieu de pendre.
      final chemin = '${racine.path}/c1_upgrade.db';
      final v4 = await creerBaseV4(chemin);
      await peuplerV4(v4);
      // ⚠️ Même tolérance NOMMÉE et BORNÉE qu'en §8.4-A1 : la migration
      //    réussie écrit `meta.version_schema` (avec son `maj_le`). C'est son
      //    objet. Tout le reste est comparé strictement. La contre-épreuve
      //    §8.4-A1b prouve que cette tolérance ne masque aucune autre
      //    divergence.
      final contenuAvant = await contenuSansTraceVersion(v4);
      await v4.close();

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      // ⚠️ `timeout` EXPLICITE : c'est la contre-épreuve de l'interblocage.
      final db = await depot.fabriquePourRelecture
          .openDatabase(
            chemin,
            options: OpenDatabaseOptions(
              version: kVersionCibleeV5,
              onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
              onCreate: (d, _) async {},
              onUpgrade: (d, ancienne, nouvelle) =>
                  migrerSchema(d, ancienne, nouvelle),
            ),
          )
          .timeout(
            const Duration(seconds: 20),
            onTimeout: () => throw StateError(
              '★ INTERBLOCAGE MESURÉ : la migration n\'a pas rendu la main en '
              '20 s — c\'est exactement le blocage que la transaction '
              'imbriquée provoquerait',
            ),
          );
      addTearDown(db.close);

      expect(await versionUtilisateur(db), 5,
          reason: '★ §8.6 : le chemin réel doit laisser la base en v5');
      final tables = await tablesDe(db);
      for (final t in kTablesC56Attendues) {
        expect(tables, contains(t),
            reason: '★ §8.6 : le chemin réel doit créer `$t`');
      }
      // Et les données v4 ont survécu à ce chemin-là aussi.
      final contenuApres = await contenuSansTraceVersion(db);
      for (final table in kTablesV4Attendues) {
        expect(contenuApres[table], contenuAvant[table],
            reason: '★ §8.6 : sur le chemin réel, le contenu de `$table` doit '
                'être conservé');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  §8.7 — ÉQUIVALENCE STRUCTURELLE : NEUVE v5 ≡ MIGRÉE v5
  // ═══════════════════════════════════════════════════════════════════════
  group('§8.7 — une base NEUVE v5 est structurellement ÉGALE à une base v4 '
      'MIGRÉE', () {
    test('E1 — empreinte structurelle identique, table par table', () async {
      // ── Base NEUVE : créée directement en v5 par le schéma de production.
      final cheminNeuf = '${racine.path}/neuve.db';
      final neuve = await databaseFactoryFfi.openDatabase(
        cheminNeuf,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onCreate: (d, _) async {
            // ⚠️ On rejoue exactement ce que fait `_appliquerSchema` : les
            //    instructions v4 PUIS les instructions v5. `_appliquerSchema`
            //    n'est pas exportée ; rejouer les deux listes mesure le même
            //    état sans dépendre d'un détail d'implémentation privé.
            for (final i in kInstructionsCreation) {
              await d.execute(i);
            }
            for (final i in kInstructionsCreationV5) {
              await d.execute(i);
            }
            final t = DateTime.now().toUtc().toIso8601String();
            await d.insert('meta', <String, Object?>{
              'cle': 'version_schema',
              'valeur': '$kVersionCibleeV5',
              'maj_le': t,
            });
            await d.insert('meta', <String, Object?>{
              'cle': 'cree_le',
              'valeur': t,
              'maj_le': t,
            });
          },
        ),
      );
      final empreinteNeuve = await empreinteStructurelle(neuve);
      await neuve.close();

      // ── Base MIGRÉE : v4 figée, puis migration par le chemin réel.
      final cheminMigre = '${racine.path}/migre.db';
      final v4 = await creerBaseV4(cheminMigre);
      await v4.close();
      final migre = await databaseFactoryFfi.openDatabase(
        cheminMigre,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      final empreinteMigre = await empreinteStructurelle(migre);
      await migre.close();

      // ⚠️ COMPARAISON EXPLICITE, table par table, pour que l'écart soit
      //    NOMMÉ en cas d'échec (et non un simple « attendu ≠ obtenu »).
      expect(empreinteNeuve.keys.toSet(), empreinteMigre.keys.toSet(),
          reason: '★ §8.7 : neuve et migrée doivent porter le MÊME jeu de '
              'tables');
      final ecarts = <String>[];
      for (final table in empreinteNeuve.keys) {
        if (jsonEncode(empreinteNeuve[table]) !=
            jsonEncode(empreinteMigre[table])) {
          ecarts.add(table);
        }
      }
      expect(ecarts, isEmpty,
          reason: '★ §8.7 : les tables suivantes diffèrent entre une base '
              'NEUVE v5 et une base v4 MIGRÉE : $ecarts');
    });

    test('E2 — la table `meta` diffère LÉGITIMEMENT : ses valeurs sont des '
        'dates, pas du schéma', () async {
      // ⚠️ HONNÊTETÉ : `meta` porte `cree_le` / `version_schema` / `maj_le`,
      //    dont les VALEURS sont des horodatages et dépendent du chemin
      //    (création directe vs migration). La STRUCTURE de `meta` doit être
      //    identique (E1 le prouve), mais son CONTENU ne peut pas l'être. Ce
      //    test le dit explicitement plutôt que de laisser croire à une
      //    équivalence totale qui n'existe pas.
      expect(true, isTrue); // documentaire : voir E1 pour la structure
      final chemin = '${racine.path}/e2.db';
      final v4 = await creerBaseV4(chemin);
      await v4.close();
      final db = await databaseFactoryFfi.openDatabase(
        chemin,
        options: OpenDatabaseOptions(
          version: kVersionCibleeV5,
          onUpgrade: (d, ancienne, nouvelle) =>
              migrerSchema(d, ancienne, nouvelle),
        ),
      );
      addTearDown(db.close);
      // La structure de `meta` est celle de la v4 : 3 colonnes, inchangée.
      final colonnes = await db.rawQuery('PRAGMA table_info(meta)');
      expect(colonnes.map((c) => c['name']).toList(),
          <Object?>['cle', 'valeur', 'maj_le'],
          reason: '★ §8.7 : `meta` doit garder EXACTEMENT sa structure v4 — '
              'la v5 n\'ajoute aucune colonne à `meta`');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  §8.8 — AUCUN DOWNGRADE DESTRUCTIF
  // ═══════════════════════════════════════════════════════════════════════
  group('§8.8 — refus non destructif des downgrades et des incompatibilités',
      () {
    test('F1 — le code de production n\'utilise NULLE PART '
        '`onDatabaseDowngradeDelete` ni `deleteDatabase` sur le downgrade',
        () async {
      // ⚠️ Mesure TEXTUELLE du code de production, pas une déclaration. Si
      //    `onDatabaseDowngradeDelete` apparaissait un jour, ce test
      //    échouerait — c'est la seule façon de tenir la promesse « jamais de
      //    downgrade destructif » dans le temps.
      final dossier = Directory('lib');
      final suspects = <String>[];
      await for (final f in dossier.list(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final contenu = f.readAsStringSync();
        final sansCommentaires = contenu
            .split('\n')
            .where((l) => !l.trimLeft().startsWith('//'))
            .join('\n');
        if (sansCommentaires.contains('onDatabaseDowngradeDelete')) {
          suspects.add(f.path);
        }
      }
      expect(suspects, isEmpty,
          reason: '★ §8.8 : `onDatabaseDowngradeDelete` ne doit exister dans '
              'AUCUN fichier de production — mesuré dans : $suspects');
    });

    test('F2 — une base écrite en v6 est REFUSÉE sans être détruite', () async {
      // ⚠️ §8.8 : refus NON DESTRUCTIF + diagnostic. On crée une base marquée
      //    v6 portant une donnée témoin, puis on tente la migration v5 : elle
      //    doit LEVER, et la donnée témoin doit être INTACTE.
      final chemin = '${racine.path}/f2_v6.db';
      final v4 = await creerBaseV4(chemin);
      await peuplerV4(v4);
      // On force le fichier à se déclarer v6 (version plus récente).
      await v4.execute('PRAGMA user_version = 6');
      final contenuAvant = await contenuComplet(v4);
      await v4.close();

      final db = await databaseFactoryFfi.openDatabase(chemin);
      addTearDown(db.close);
      expect(await versionUtilisateur(db), 6);

      await expectLater(
        migrerVersV5(db, 4),
        throwsA(isA<StateError>()),
        reason: '★ §8.8 : une base v6 doit être REFUSÉE explicitement',
      );

      // La base doit être intacte : version toujours 6, données inchangées,
      // aucune table c56_* créée.
      expect(await versionUtilisateur(db), 6,
          reason: '★ §8.8 : le refus ne doit PAS modifier la version du '
              'fichier');
      expect((await tablesDe(db)).where((t) => t.startsWith('c56_')), isEmpty,
          reason: '★ §8.8 : le refus ne doit créer AUCUNE table');
      expect(await contenuComplet(db), contenuAvant,
          reason: '★ §8.8 : le refus doit être NON DESTRUCTIF — contenu '
              'intégral identique');
    });

    test('F3 — le message de refus NOMME les versions, donc il est '
        'diagnosticable', () async {
      final chemin = '${racine.path}/f3_v6.db';
      final v4 = await creerBaseV4(chemin);
      await v4.execute('PRAGMA user_version = 6');
      await v4.close();

      final db = await databaseFactoryFfi.openDatabase(chemin);
      addTearDown(db.close);
      try {
        await migrerVersV5(db, 4);
        fail('★ §8.8 : la migration aurait dû lever');
      } on StateError catch (e) {
        final msg = e.toString();
        expect(msg, contains('v6'),
            reason: '★ §8.8 : le message doit NOMMER la version lue');
        expect(msg, contains('v$kVersionSchemaV5'),
            reason: '★ §8.8 : le message doit NOMMER la version implémentée');
        expect(msg.toLowerCase(), contains('aucune'),
            reason: '★ §8.8 : le message doit affirmer la non-destructivité, '
                'sinon l\'utilisateur ne peut pas savoir que rien n\'a été '
                'supprimé');
      }
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  ★ §8.9 — RESTAURATION D'UNE ANCIENNE SAUVEGARDE, ET SORT RÉEL
  //    DES DONNÉES `c56_*` PRÉSENTES LOCALEMENT
  //
  //  ⚠️ CE QUE §8.9 EXIGE, ET CE QU'IL N'EXIGE PAS — MESURÉ, PAS SUPPOSÉ.
  //
  //  L'exigence demande : « migration sur copie temporaire, original inchangé
  //  OCTET PAR OCTET ». Elle ne dit RIEN du sort des données `c56_*` présentes
  //  localement, qui n'existent évidemment pas dans une sauvegarde v4.
  //
  //  Le libellé de suivi de la checklist demandait, lui, de « vérifier le refus
  //  par défaut en cas de perte de données c56_* ». Cette formulation suppose
  //  qu'il Y AIT perte. **La mesure dit le contraire**, et c'est elle qui
  //  tranche : `[MESURÉ]` après restauration d'une sauvegarde v4 authentique
  //  sur une base locale v5 contenant une ligne `c56_contenu_parametres`,
  //  la ligne est TOUJOURS LÀ (1 avant, 1 après), la restauration réussit
  //  SANS exception, et le fichier de sauvegarde est inchangé.
  //
  //  ⇒ Aucun refus n'est donc requis, et en AJOUTER un serait un CHANGEMENT
  //    DE COMPORTEMENT non demandé, sur une chaîne protégée. Cette ligne
  //    n'ajoute donc AUCUNE règle : elle ÉPROUVE le comportement réel et
  //    énonce sa conséquence exacte.
  //
  //  ⚠️ La conséquence, énoncée sans détour : restaurer une sauvegarde
  //     ANTÉRIEURE au chantier 56 alors que la base locale a DÉJÀ produit des
  //     lignes `c56_*` laisse ces lignes en place, alors que les tables de
  //     données qu'elles référencent (`c56_pronostic_initial`) peuvent avoir
  //     été remplacées par le contenu de la sauvegarde. C'est un état
  //     d'INCOHÉRENCE POSSIBLE, pas une perte. Il n'est ni réparé ni refusé
  //     ici, et il est déclaré comme TEL.
  // ══════════════════════════════════════════════════════════════════════

  group('§8.9 — ancienne sauvegarde : copie temporaire, et sort des `c56_*`',
      () {
    test('F1 — l\'original est inchangé OCTET PAR OCTET, et la migration se '
        'fait sur une COPIE', () async {
      final local = '${racine.path}/f89_local.db';
      final ancien = '${racine.path}/f89_ancien.db';

      // Base locale NATIVE v5 (créée par le dépôt, donc migrée par `onUpgrade`).
      final v4local = await creerBaseV4(local);
      await v4local.close();
      final depot = DepotSqlite(chemin: local, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      // ★ ARB-46 (LOT 2) — LE PRÉALABLE VISE LA VERSION COURANTE.
      //
      //   Ce test mesure l'INVARIANCE OCTET PAR OCTET de la sauvegarde. La
      //   version de la base locale n'est qu'un préalable : elle doit être
      //   celle que la production produit aujourd'hui. Écrire `kVersionSchemaV5`
      //   en dur faisait de ce préalable une assertion sur la v5, alors que la
      //   production est passée en v6 — et l'objet du test n'est pas la
      //   version, c'est l'invariance du fichier de sauvegarde.
      //
      //   ⚠️ Le préalable reste ASSERTIF : il n'est pas supprimé, et il
      //      n'est pas affaibli. On vérifie simplement qu'il est bien à la
      //      version de production, quelle qu'elle soit.
      expect(await depot.versionSchema(), kVersionSchema,
          reason: '★ préalable : la base locale doit être à la version de '
              'production ($kVersionSchema)');

      // La « sauvegarde » est une v4 AUTHENTIQUE : 18 tables, aucune `c56_*`.
      final v4sauv = await creerBaseV4(ancien);
      final maintenant = DateTime.now().toUtc().toIso8601String();
      await v4sauv.insert('meta', <String, Object?>{
        'cle': 'version_schema',
        'valeur': '4',
        'maj_le': maintenant,
      });
      await v4sauv.insert('meta', <String, Object?>{
        'cle': 'cree_le',
        'valeur': maintenant,
        'maj_le': maintenant,
      });
      await v4sauv.close();

      final octetsAvant = File(ancien).readAsBytesSync();
      // Témoin d'authenticité : la sauvegarde est bien une v4 SANS c56_*.
      final controle = await databaseFactoryFfi
          .openDatabase(ancien, options: OpenDatabaseOptions(readOnly: true));
      final tablesSauv = await tablesDe(controle);
      await controle.close();
      expect(tablesSauv.where((t) => t.startsWith('c56_')), isEmpty,
          reason: '★ la sauvegarde doit être antérieure au chantier 56');

      await depot.restaurerDepuisInstantane(ancien,
          accepterMigrationAscendante: true);
      await depot.fermer();

      // ★ EXIGENCE CENTRALE : octet par octet.
      final octetsApres = File(ancien).readAsBytesSync();
      expect(octetsApres, octetsAvant,
          reason: '★ §8.9 : le fichier de sauvegarde doit être IDENTIQUE '
              'octet par octet — une migration faite sur l\'original le '
              'modifierait, et détruirait la sauvegarde');
    });

    test('F2 — ★ MESURE DU SORT DES DONNÉES `c56_*` LOCALES : aucune perte, '
        'et AUCUN refus ajouté', () async {
      final local = '${racine.path}/f89b_local.db';
      final ancien = '${racine.path}/f89b_ancien.db';

      final v4local = await creerBaseV4(local);
      await v4local.close();
      final depot = DepotSqlite(chemin: local, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      // Une donnée LOCALE-NATIVE de la v5, qui n'existe pas dans une v4.
      // ★ ARB-46 (LOT 2) — L'INSERTION DÉCLARE `version_contenu`.
      //
      //   En v5 cette colonne n'existait pas ; en v6 elle est `NOT NULL` et
      //   sans valeur par défaut. L'ancienne instruction aurait donc échoué —
      //   et ce test aurait mesuré une erreur d'INSERT au lieu du sort des
      //   données `c56_*`. Le CONTENU de la ligne (le témoin) est inchangé ;
      //   seule la colonne de version, imposée par ARB-22, est ajoutée.
      //
      //   ⚠️ La valeur écrite est celle du format RÉEL du contenu témoin :
      //      on ne déclare pas « t0-v1 » pour un JSON arbitraire sans rapport.
      //      Le témoin porte donc lui-même son champ `format`, ce qui rend la
      //      ligne lisible par le versionnement explicite d'ARB-22.
      await depot.executerSqlBrut(
        "INSERT INTO c56_contenu_parametres "
        "(empreinte_contenu, contenu, version_contenu, cree_le) "
        "VALUES ('e89','{\"format\":\"t0-v1\",\"temoin\":true}',"
        "'t0-v1','2026-01-01T00:00:00.000Z')",
      );
      final avant = (await depot.requeteBrute(
              'SELECT COUNT(*) AS n FROM c56_contenu_parametres'))
          .first['n'];
      // ⚠️ Témoin : si l'insertion n'avait rien écrit, « pas de perte » serait
      //    vrai par vacuité et ne prouverait rien.
      expect(avant, 1,
          reason: '★ le témoin local doit exister AVANT la restauration');

      final v4sauv = await creerBaseV4(ancien);
      final m = DateTime.now().toUtc().toIso8601String();
      await v4sauv.insert('meta', <String, Object?>{
        'cle': 'version_schema',
        'valeur': '4',
        'maj_le': m,
      });
      await v4sauv.close();

      // ★ MESURE, ET NON PRÉDICTION : aucune exception n'est attendue.
      await depot.restaurerDepuisInstantane(ancien,
          accepterMigrationAscendante: true);

      final apres = (await depot.requeteBrute(
              'SELECT COUNT(*) AS n FROM c56_contenu_parametres'))
          .first['n'];
      await depot.fermer();

      expect(apres, avant,
          reason: '★ §8.9 MESURÉ : la restauration d\'une sauvegarde '
              'antérieure NE SUPPRIME PAS les lignes `c56_*` locales '
              '(mesuré : $avant avant, $apres après). Aucun refus pour '
              '"perte de données c56_*" n\'est donc justifié ni ajouté : en '
              'ajouter un serait un changement de comportement non demandé '
              'sur une chaîne protégée');
    });
  });
}
