/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É4-B4 — §6.5 : COMPATIBILITÉ STRUCTURELLE MESURÉE
///  (FK, UNIQUE, DEFAULT, TRIGGERS) SUR UNE BASE RÉELLEMENT MIGRÉE
/// ═══════════════════════════════════════════════════════════════════════════
///
///  CONSIGNE :
///
///    « Contrôles structurels FK, UNIQUE, DEFAULT, triggers avec compatibilité
///      DÉMONTRÉE. » — et la ligne 6.5 était `À VÉRIFIER` : absence de preuve,
///      pas succès.
///
///  CE QUI ÉTAIT DÉJÀ DÉMONTRÉ (§6.4) : la comparaison des COLONNES (nom, type
///  normalisé, NOT NULL, pk) entre l'instantané et le schéma local, avant tout
///  `DELETE`. C'est ce que fait `_structureIncompatible`.
///
///  CE QUE CE FICHIER MESURE, ET QUI N'ÉTAIT PAS COUVERT :
///
///    1. les QUATRE familles réellement présentes dans le schéma v4 — FK,
///       UNIQUE, DEFAULT, triggers — sont-elles CONSERVÉES après une
///       restauration ? (leur existence, pas leur intention) ;
///    2. une contrainte est-elle réellement EN VIGUEUR après restauration,
///       c'est-à-dire qu'une violation est REFUSÉE par le moteur ?
///
///  ★ LA DISTINCTION EST LE CŒUR DU FICHIER. « La contrainte figure encore
///    dans `sqlite_master` » et « la contrainte refuse encore une écriture
///    invalide » ne sont PAS la même affirmation. La première est une lecture
///    de catalogue ; la seconde est un comportement du moteur. Un test qui ne
///    vérifie que la première ne démontre pas la compatibilité.
///
///  ⚠️ CE QUE CE FICHIER N'EST PAS : il ne modifie aucune règle de
///     restauration. Il MESURE. Si une mesure révèle un défaut, le constat est
///     porté par le test lui-même (il échoue) et la correction vit dans
///     `depot_sqlite.dart`.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Base créée DIRECTEMENT au schéma v4 réel, plus les tables supplémentaires.
Future<Database> _creerBase(String chemin, {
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

Future<DepotSqlite> _ouvrir(String chemin) async {
  final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
  await depot.ouvrir();
  return depot;
}

/// Rend la liste publiée pour [cle], ou `null` si la clé est absente du
/// diagnostic.
///
/// ★ ARB-26. Un test doit pouvoir distinguer TROIS états : clé absente, liste
///   vide (mesure effectuée, rien trouvé), liste non vide. Sans cette
///   distinction, « rien trouvé » et « rien mesuré » sont indiscernables.
List<String>? _cle(DepotSqlite depot, String cle) =>
    depot.dernierDiagnosticIncoherencesPourTest?[cle];

/// Vrai si [lignes] affirme explicitement qu'AUCUNE mesure n'a eu lieu.
///
/// C'est le SEUL sens autorisé de « non mesuré » : un littéral unique. Une
/// liste vide ne doit JAMAIS être interprétée comme telle — ce serait la
/// seconde erreur symétrique d'ARB-26.
bool _estNonMesure(List<String>? lignes) =>
    lignes != null &&
    lignes.length == 1 &&
    lignes.single == DepotSqlite.kDiagnosticNonMesure;

/// Inventaire BRUT des quatre familles de contraintes d'une base.
///
/// Rend une carte `famille -> ensemble de descriptions normalisées`. Deux
/// appels sur la même base doivent rendre des ensembles IDENTIQUES : c'est la
/// seule forme qui permette de comparer avant/après sans interprétation.
Future<Map<String, Set<String>>> _inventaireContraintes(Database db) async {
  final fk = <String>{};
  final uniques = <String>{};
  final defaults = <String>{};
  final triggers = <String>{};

  final tables = <String>[
    for (final r in await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' "
      "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name",
    ))
      '${r['name']}',
  ];

  for (final t in tables) {
    // ── FK : lue par PRAGMA, une ligne par colonne, regroupée par `id` ──
    final fks = await db.rawQuery(
      "PRAGMA foreign_key_list('${t.replaceAll("'", "''")}')",
    );
    final parId = <int, List<Map<String, Object?>>>{};
    for (final f in fks) {
      parId.putIfAbsent((f['id'] as num).toInt(), () => <Map<String, Object?>>[]).add(f);
    }
    for (final e in parId.entries) {
      final lignes = e.value..sort((a, b) =>
          (a['seq'] as num).compareTo(b['seq'] as num));
      fk.add('$t.${lignes.map((l) => l['from']).join(',')}'
          '->${lignes.first['table']}.${lignes.map((l) => l['to']).join(',')}'
          '[${lignes.first['on_delete']}/${lignes.first['on_update']}]');
    }

    // ── UNIQUE : index d'origine `u` dans `index_list` ──
    final idx = await db.rawQuery(
      "PRAGMA index_list('${t.replaceAll("'", "''")}')",
    );
    for (final i in idx) {
      if ('${i['origin']}' != 'u') continue;
      final nom = '${i['name']}';
      final cols = await db.rawQuery(
        "PRAGMA index_info('${nom.replaceAll("'", "''")}')",
      );
      // `partial` compte : un UNIQUE partiel n'a pas la même portée.
      uniques.add('$t(${cols.map((c) => '${c['name']}').join(',')})'
          '[partiel=${i['partial']}]');
    }

    // ── DEFAULT : lue colonne par colonne, valeur BRUTE du catalogue ──
    final cols = await db.rawQuery(
      "PRAGMA table_info('${t.replaceAll("'", "''")}')",
    );
    for (final c in cols) {
      final d = c['dflt_value'];
      if (d == null) continue;
      defaults.add('$t.${c['name']}=$d');
    }
  }

  // ── TRIGGERS : catalogue, avec leur SQL réellement stocké ──
  for (final r in await db.rawQuery(
    "SELECT name, tbl_name, sql FROM sqlite_master "
    "WHERE type='trigger' ORDER BY name",
  )) {
    triggers.add('${r['name']}@${r['tbl_name']}');
  }

  return <String, Set<String>>{
    'fk': fk,
    'unique': uniques,
    'default': defaults,
    'triggers': triggers,
  };
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dossier;

  setUp(() async {
    dossier = await Directory.systemTemp.createTemp('c56_s65_');
  });

  tearDown(() async {
    if (await dossier.exists()) await dossier.delete(recursive: true);
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('A — INVENTAIRE RÉEL du schéma v4 (ce qui existe, mesuré)', () {
    test('A1 — le schéma v4 porte réellement des FK, des UNIQUE et des '
        'DEFAULT : les trois familles ne sont pas vides', () async {
      final chemin = '${dossier.path}/a1.db';
      await _creerBase(chemin).then((db) => db.close());
      final db = await databaseFactoryFfi.openDatabase(chemin);
      final inv = await _inventaireContraintes(db);

      // ★ Sans cette mesure, les tests suivants pourraient « réussir » en
      //   comparant deux ensembles VIDES : ils ne démontreraient rien.
      expect(inv['fk']!.isNotEmpty, isTrue,
          reason: 'le schéma v4 doit porter des clés étrangères réelles, '
              'sinon la comparaison avant/après porterait sur du vide');
      expect(inv['unique']!.isNotEmpty, isTrue,
          reason: 'le schéma v4 doit porter des contraintes UNIQUE réelles');
      expect(inv['default']!.isNotEmpty, isTrue,
          reason: 'le schéma v4 doit porter des valeurs DEFAULT réelles');

      // Les trois FK mesurées en É4-B1 sont bien là, et toutes RESTRICT.
      final fkTexte = inv['fk']!.join(' | ');
      expect(fkTexte, contains('participations'));
      expect(fkTexte, contains('RESTRICT'),
          reason: 'les 3 FK du schéma v4 sont RESTRICT (mesuré en É4-B1)');

      await db.close();
    });

    test('A2 — le nombre de TRIGGERS est établi, pas supposé', () async {
      final chemin = '${dossier.path}/a2.db';
      await _creerBase(chemin).then((db) => db.close());
      final db = await databaseFactoryFfi.openDatabase(chemin);
      final inv = await _inventaireContraintes(db);

      // ★ CE TEST EXISTE POUR NE PAS INVENTER DE CHIFFRE. Le schéma v4 peut
      //   n'avoir AUCUN trigger : c'est une information, pas un manque. Ce qui
      //   serait inacceptable est de l'affirmer sans le lire.
      final nombre = inv['triggers']!.length;
      // ignore: avoid_print
      print('[S65-A2] triggers réellement présents dans le schéma v4 : '
          '$nombre ${inv['triggers']}');
      // Aucune assertion de valeur : on n'invente pas un attendu. On publie.
      expect(nombre, greaterThanOrEqualTo(0));
      await db.close();
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('B — CONSERVATION des contraintes après restauration', () {
    test('B1 — une restauration réussie ne modifie AUCUNE des quatre familles',
        () async {
      final cheminSource = '${dossier.path}/b1_source.db';
      await _creerBase(cheminSource).then((db) => db.close());

      final cheminCible = '${dossier.path}/b1_cible.db';
      await _creerBase(cheminCible).then((db) => db.close());

      final avant = await () async {
        final db = await databaseFactoryFfi.openDatabase(cheminCible);
        final inv = await _inventaireContraintes(db);
        await db.close();
        return inv;
      }();

      final depot = await _ouvrir(cheminCible);
      await depot.restaurerDepuisInstantane(cheminSource);
      await depot.fermer();

      final apres = await () async {
        final db = await databaseFactoryFfi.openDatabase(cheminCible);
        final inv = await _inventaireContraintes(db);
        await db.close();
        return inv;
      }();

      // ★ COMPARAISON PAR IDENTITÉ ET PAR VALEUR, famille par famille — pas
      //   par cardinalité. Deux ensembles de même taille aux valeurs
      //   différentes doivent faire échouer ce test (leçon d'ARB-37).
      for (final famille in <String>['fk', 'unique', 'default', 'triggers']) {
        expect(apres[famille], avant[famille],
            reason: 'la famille « $famille » doit être IDENTIQUE après '
                'restauration. Avant: ${avant[famille]}. '
                'Après: ${apres[famille]}');
      }
    });

    test('B2 — la contrainte UNIQUE est réellement EN VIGUEUR après '
        'restauration : le moteur refuse un doublon', () async {
      final cheminSource = '${dossier.path}/b2_source.db';
      await _creerBase(cheminSource).then((db) => db.close());

      final cheminCible = '${dossier.path}/b2_cible.db';
      await _creerBase(cheminCible).then((db) => db.close());

      final depot = await _ouvrir(cheminCible);
      await depot.restaurerDepuisInstantane(cheminSource);
      await depot.fermer();

      // ★ CE QUI EST MESURÉ ICI, ET QUI N'EST PAS UNE LECTURE DE CATALOGUE :
      //   on tente réellement une écriture qui viole
      //   `UNIQUE(date_course, reunion, course)`. Si la contrainte n'était
      //   qu'une ligne dans `sqlite_master`, l'insertion passerait.
      final db = await databaseFactoryFfi.openDatabase(cheminCible);
      await db.insert('courses', <String, Object?>{
        'id': 'c1',
        'date_course': '2026-01-01',
        'reunion': 1,
        'course': 1,
        'source': 'TEST',
        'cree_le': '2026-01-01T00:00:00.000Z',
        'maj_le': '2026-01-01T00:00:00.000Z',
      });

      Object? erreur;
      try {
        await db.insert('courses', <String, Object?>{
          'id': 'c2', // identité TECHNIQUE différente…
          'date_course': '2026-01-01',
          'reunion': 1,
          'course': 1, // …mais MÊME identité naturelle
          'source': 'TEST',
          'cree_le': '2026-01-01T00:00:00.000Z',
          'maj_le': '2026-01-01T00:00:00.000Z',
        });
      } catch (e) {
        erreur = e;
      }

      expect(erreur, isNotNull,
          reason: 'la contrainte UNIQUE naturelle doit REFUSER le doublon '
              'après restauration. Son absence signifierait que la '
              'restauration a recréé les tables sans leurs contraintes');
      expect('$erreur'.toLowerCase(), contains('constraint'),
          reason: 'le refus doit venir du MOTEUR, pas d\'une validation '
              'applicative. Observé : $erreur');
      await db.close();
    });

    test('B3 — la clé étrangère est réellement EN VIGUEUR après '
        'restauration : le moteur refuse un orphelin', () async {
      final cheminSource = '${dossier.path}/b3_source.db';
      await _creerBase(cheminSource).then((db) => db.close());

      final cheminCible = '${dossier.path}/b3_cible.db';
      await _creerBase(cheminCible).then((db) => db.close());

      final depot = await _ouvrir(cheminCible);
      await depot.restaurerDepuisInstantane(cheminSource);
      await depot.fermer();

      final db = await databaseFactoryFfi.openDatabase(
        cheminCible,
        options: OpenDatabaseOptions(
          onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
        ),
      );

      // Une participation sans course : la FK `participations.id_course →
      // courses.id` doit refuser.
      Object? erreur;
      try {
        await db.insert('participations', <String, Object?>{
          'id': 'p1',
          'id_course': 'course_inexistante',
          'nom_cheval_brut': 'CHEVAL',
          'numero_programme': 1,
          'cree_le': '2026-01-01T00:00:00.000Z',
          'maj_le': '2026-01-01T00:00:00.000Z',
        });
      } catch (e) {
        erreur = e;
      }

      expect(erreur, isNotNull,
          reason: 'la FK doit REFUSER un orphelin après restauration');
      expect('$erreur'.toLowerCase(), contains('constraint'),
          reason: 'le refus doit venir du moteur. Observé : $erreur');
      await db.close();
    });

    test('B4 — la valeur DEFAULT est réellement APPLIQUÉE après restauration',
        () async {
      final cheminSource = '${dossier.path}/b4_source.db';
      await _creerBase(cheminSource).then((db) => db.close());

      final cheminCible = '${dossier.path}/b4_cible.db';
      await _creerBase(cheminCible).then((db) => db.close());

      final depot = await _ouvrir(cheminCible);
      await depot.restaurerDepuisInstantane(cheminSource);
      await depot.fermer();

      final db = await databaseFactoryFfi.openDatabase(cheminCible);

      // `courses.hippodrome` porte `NOT NULL DEFAULT ''` (schéma v4) et
      // `statut` porte `NOT NULL DEFAULT 'connue'`. On insère SANS ces
      // colonnes : la valeur écrite est donc celle du DEFAULT, pas la nôtre.
      await db.insert('courses', <String, Object?>{
        'id': 'c_def',
        'date_course': '2026-02-02',
        'reunion': 3,
        'course': 3,
        'source': 'TEST',
        'cree_le': '2026-02-02T00:00:00.000Z',
        'maj_le': '2026-02-02T00:00:00.000Z',
      });
      final ligne = (await db.query('courses',
              where: 'id = ?', whereArgs: <Object?>['c_def']))
          .single;

      // ★ MESURE DU COMPORTEMENT, PAS DU CATALOGUE : si le DEFAULT avait été
      //   perdu, la colonne serait NULL (ou l'insertion aurait échoué sur
      //   NOT NULL). Les deux valeurs ci-dessous viennent du DDL, elles ne
      //   sont pas déduites.
      expect(ligne['statut'], 'connue',
          reason: 'DEFAULT de statut appliqué après restauration');
      expect(ligne['hippodrome'], '',
          reason: 'DEFAULT de hippodrome appliqué après restauration');
      await db.close();
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('C — une INCOMPATIBILITÉ de contrainte n\'est jamais SILENCIEUSE', () {
    // ⚠️ PREMIÈRE TENTATIVE, MESURÉE ET ABANDONNÉE : j'avais voulu retirer la
    //    contrainte UNIQUE de `courses` dans l'instantané par
    //    `DROP INDEX idx_courses_identite_naturelle`. `[MESURÉ]` cela ne
    //    retire RIEN : `UNIQUE (date_course, reunion, course, hippodrome)` est
    //    une contrainte de TABLE, pas un index nommé. L'insertion des doublons
    //    de fixture échouait donc avec `UNIQUE constraint failed: … (code
    //    2067)` — l'échec venait de MA fixture, pas du code testé.
    //
    //    La fixture est donc construite sur une table DÉDIÉE, dont je contrôle
    //    entièrement le DDL des deux côtés. Les COLONNES sont identiques — donc
    //    `_structureIncompatible` (qui ne compare que les colonnes) ne voit
    //    aucun écart — mais seule la CIBLE porte la contrainte UNIQUE.
    const tableUniq = 'zz_s65_uniq';

    /// DDL de la table dédiée, avec ou sans la contrainte UNIQUE.
    String ddlUniq({required bool avecUnique}) => '''
CREATE TABLE $tableUniq (
  id    TEXT PRIMARY KEY,
  a     TEXT NOT NULL,
  b     TEXT NOT NULL${avecUnique ? ',\n  UNIQUE (a, b)' : ''}
)
''';

    test('C1 — instantané SANS la contrainte UNIQUE locale, contenant des '
        'doublons : la restauration est REFUSÉE et la base reste intacte',
        () async {
      // ── L'INSTANTANÉ : colonnes identiques, AUCUNE contrainte UNIQUE, et
      //    deux lignes de MÊME identité naturelle. C'est la forme d'une
      //    sauvegarde produite par un schéma antérieur, avant que la
      //    contrainte n'existe.
      final cheminSource = '${dossier.path}/c1_source.db';
      await _creerBase(cheminSource,
              supplementaires: <String>[ddlUniq(avecUnique: false)])
          .then((db) => db.close());
      final source = await databaseFactoryFfi.openDatabase(cheminSource);
      for (final id in <String>['dup1', 'dup2']) {
        await source.insert(tableUniq,
            <String, Object?>{'id': id, 'a': 'X', 'b': 'Y'});
      }
      final comptes = await source.rawQuery('SELECT COUNT(*) AS n FROM '
          '$tableUniq WHERE a = ? AND b = ?', <Object?>['X', 'Y']);
      expect(int.parse('${comptes.first['n']}'), 2,
          reason: 'la fixture doit réellement contenir les deux doublons, '
              'sinon le test ne mesure rien');
      await source.close();

      // ── LA CIBLE : colonnes IDENTIQUES, contrainte UNIQUE présente, plus un
      //    état local reconnaissable qui doit survivre à un éventuel refus.
      final cheminCible = '${dossier.path}/c1_cible.db';
      await _creerBase(cheminCible,
              supplementaires: <String>[ddlUniq(avecUnique: true)],
              apresCreation: (db) async {
            await db.insert(tableUniq,
                <String, Object?>{'id': 'locale_1', 'a': 'L', 'b': 'L'});
          }).then((db) => db.close());

      final depot = await _ouvrir(cheminCible);
      Object? erreur;
      try {
        await depot.restaurerDepuisInstantane(cheminSource);
      } catch (e) {
        erreur = e;
      }

      // ★ LE POINT DÉCISIF : l'incompatibilité de CONTRAINTE doit produire un
      //   refus, pas un écrasement silencieux d'une des deux lignes.
      //
      //   Elle est détectée non par un contrôle de catalogue (qui n'existe
      //   pas) mais par l'INSERTION RÉELLE avec `ConflictAlgorithm.fail` :
      //   le moteur applique la contrainte LOCALE, le doublon lève, la
      //   transaction est annulée. Le contrat est donc tenu — par le
      //   comportement, pas par une déclaration.
      expect(erreur, isNotNull,
          reason: 'un instantané dont les données violent une contrainte '
              'LOCALE doit être refusé, jamais absorbé par un `replace` '
              'silencieux qui détruirait une ligne');
      expect('$erreur'.toLowerCase(), contains('constraint'),
          reason: 'le refus doit venir de la contrainte du moteur. '
              'Observé : $erreur');

      await depot.fermer();

      // ★ LA BASE EST RÉELLEMENT INTACTE — pas seulement « pas d'exception ».
      final verif = await databaseFactoryFfi.openDatabase(cheminCible);
      final restantes = await verif.query(tableUniq, orderBy: 'id');
      expect(restantes.map((l) => l['id']).toList(), <Object?>['locale_1'],
          reason: 'la transaction doit être ANNULÉE : la ligne locale survit, '
              'et AUCUNE ligne de l\'instantané ne subsiste. Observé : '
              '${restantes.map((l) => l['id']).toList()}');
      expect(await verif.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      expect(
          (await verif.rawQuery('PRAGMA integrity_check'))
              .map((r) => '${r.values.first}')
              .join('; '),
          contains('ok'));
      await verif.close();
    });

    test('C2 — CONTRE-ÉPREUVE de C1 : les MÊMES données sans le doublon sont '
        'acceptées, donc le refus venait bien de la contrainte', () async {
      // Sans cette contre-épreuve, C1 pourrait « réussir » pour une raison
      // quelconque (version, structure, autre) et non à cause du doublon.
      final cheminSource = '${dossier.path}/c2_source.db';
      await _creerBase(cheminSource,
              supplementaires: <String>[ddlUniq(avecUnique: false)])
          .then((db) => db.close());
      final source = await databaseFactoryFfi.openDatabase(cheminSource);
      // UNE seule ligne : aucune violation possible de l'UNIQUE locale.
      await source.insert(tableUniq,
          <String, Object?>{'id': 'unique_1', 'a': 'X', 'b': 'Y'});
      await source.close();

      final cheminCible = '${dossier.path}/c2_cible.db';
      await _creerBase(cheminCible,
              supplementaires: <String>[ddlUniq(avecUnique: true)])
          .then((db) => db.close());

      final depot = await _ouvrir(cheminCible);
      await depot.restaurerDepuisInstantane(cheminSource);
      await depot.fermer();

      final verif = await databaseFactoryFfi.openDatabase(cheminCible);
      final lignes = await verif.query(tableUniq, orderBy: 'id');
      expect(lignes.map((l) => l['id']).toList(), <Object?>['unique_1'],
          reason: 'sans violation de contrainte, la restauration doit '
              'aboutir : le refus de C1 venait donc bien du doublon');
      await verif.close();
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('D — DIFFÉRENCE STRUCTURELLE source/destination : REFUS NON DESTRUCTIF',
      () {
    // ★ CE QUE CE GROUPE COMBLE, ET QUI N'ÉTAIT COUVERT PAR AUCUN TEST.
    //
    //   `[MESURÉ]` avant ce groupe : `_structureIncompatible` refuse une
    //   restauration dont l'instantané n'a pas les mêmes COLONNES que le
    //   schéma local. Aucun test n'exerçait ce refus — ni le cas « colonne
    //   manquante », ni le cas « colonne inconnue », ni le caractère NON
    //   DESTRUCTIF du refus.
    //
    //   ⚠️ POURQUOI LA PRÉSENCE ET LE FONCTIONNEMENT DES CONTRAINTES (groupes
    //      A à C) NE SUFFISENT PAS : constater qu'une contrainte existe et
    //      qu'elle refuse une écriture invalide ne dit RIEN de la comparaison
    //      entre la SOURCE et la DESTINATION. Ce sont deux propriétés
    //      indépendantes. Un code pourrait parfaitement conserver toutes ses
    //      contraintes et n'avoir aucune comparaison de structure — il
    //      écraserait alors la base avec des colonnes manquantes ou inconnues,
    //      en échouant APRÈS le vidage du périmètre.
    //
    //   Les tests ci-dessous exercent donc le refus lui-même, et mesurent
    //   l'état de la base APRÈS le refus, pas seulement l'exception.
    const tableStruct = 'zz_s65_struct';

    /// État local reconnaissable : il doit survivre intact à tout refus.
    Future<void> poserEtatLocal(Database db) async {
      await db.insert(tableStruct, <String, Object?>{
        'id': 'locale_1',
        'colonne_a': 'valeur locale A',
        'colonne_b': 'valeur locale B',
      });
    }

    test('D1 — instantané avec une COLONNE MANQUANTE : refus, base intacte, '
        'AUCUNE écriture, et diagnostic HONNÊTE (mesures faites, '
        'classification non atteinte)', () async {
      // L'instantané a la même table, mais SANS `colonne_b`. C'est la forme
      // d'une sauvegarde produite par un schéma antérieur.
      final cheminSource = '${dossier.path}/d1_source.db';
      await _creerBase(cheminSource, supplementaires: <String>[
        '''
CREATE TABLE $tableStruct (
  id        TEXT PRIMARY KEY,
  colonne_a TEXT
)
''',
      ]).then((db) => db.close());
      final source = await databaseFactoryFfi.openDatabase(cheminSource);
      await source.insert(tableStruct,
          <String, Object?>{'id': 'src_1', 'colonne_a': 'valeur source'});
      await source.close();

      // La cible porte les DEUX colonnes : c'est le schéma local.
      final cheminCible = '${dossier.path}/d1_cible.db';
      await _creerBase(cheminCible, supplementaires: <String>[
        '''
CREATE TABLE $tableStruct (
  id        TEXT PRIMARY KEY,
  colonne_a TEXT,
  colonne_b TEXT
)
''',
      ], apresCreation: poserEtatLocal).then((db) => db.close());

      final depot = await _ouvrir(cheminCible);
      Object? erreur;
      try {
        await depot.restaurerDepuisInstantane(cheminSource);
      } catch (e) {
        erreur = e;
      }

      expect(erreur, isNotNull,
          reason: 'une colonne MANQUANTE dans l\'instantané doit être refusée : '
              'elle prendrait sa valeur par défaut, ou ferait échouer un '
              'NOT NULL APRÈS le vidage du périmètre');
      expect('$erreur', contains('ABSENTE'),
          reason: 'le refus doit NOMMER l\'écart de structure. '
              'Observé : $erreur');
      expect('$erreur', contains('colonne_b'),
          reason: 'le refus doit nommer la COLONNE concernée, pas seulement '
              'compter les écarts. Observé : $erreur');
      expect('$erreur', contains('intacte'),
          reason: 'le refus doit affirmer le caractère non destructif, et ce '
              'n\'est vérifié qu\'en le mesurant plus bas');

      // ── ★ ARB-26 : CE QUE LE DIAGNOSTIC DOIT DIRE SUR CE CHEMIN ─────────
      //
      //   ⚠️ CORRECTION D'UNE ASSERTION FAUSSE, PAS D'UN DÉFAUT DU CODE.
      //
      //   J'avais d'abord écrit ici que le refus structurel précède « la
      //   première mesure », donc que `preexistante_locale` devait valoir
      //   [NON MESURÉ]. `[MESURÉ]` l'exécution a rendu `false` : ce refus
      //   (depot_sqlite.dart:3797) est prononcé APRÈS les deux mesures de clé
      //   étrangère de l'état d'entrée — instantané en 3561, local en 3576.
      //   L'ordre est donc : mesures FK (3561, 3576) → refus structurel (3797).
      //
      //   Le diagnostic correct n'est donc PAS « rien n'a été mesuré » — ce
      //   serait un second mensonge, symétrique de celui qu'ARB-26 corrige.
      //   Les deux mesures FK ont EU LIEU et n'ont rien trouvé : leurs listes
      //   sont VIDES-et-MESURÉES. En revanche les deux catégories de
      //   classification sont réellement non mesurées, puisque la
      //   classification (4281) n'est jamais atteinte.
      //
      //   C'est précisément ce que les drapeaux d'ARB-26 servent à distinguer :
      //     • drapeau FAUX + [NON MESURÉ] ⇔ aucun contrôle n'a eu lieu ;
      //     • drapeau VRAI + liste VIDE    ⇔ contrôle fait, zéro trouvé.
      for (final cleMesuree in <String>[
        'preexistante_locale',
        'preexistante_instantane',
      ]) {
        expect(_cle(depot, cleMesuree), isEmpty,
            reason: '$cleMesuree : la mesure a EU LIEU avant le refus '
                'structurel, et n\'a rien trouvé — elle doit donc être VIDE, '
                'pas [NON MESURÉ]. Observé : ${_cle(depot, cleMesuree)}');
        expect(_estNonMesure(_cle(depot, cleMesuree)), isFalse,
            reason: '$cleMesuree ne doit surtout pas être étiquetée '
                '« non mesuré » : ce serait affirmer qu\'aucun contrôle n\'a '
                'été exécuté alors qu\'il l\'a été');
      }

      // À l'inverse, les deux CATÉGORIES de classification n'ont pas pu être
      // renseignées : le refus tombe avant. Elles doivent dire NON MESURÉ, et
      // jamais être laissées vides (= « classification faite, rien trouvé »).
      for (final cleClassee in <String>[
        'preexistante_constatee',
        'introduite_par_operation',
      ]) {
        expect(_estNonMesure(_cle(depot, cleClassee)), isTrue,
            reason: '$cleClassee doit être explicitement NON MESURÉE : la '
                'classification n\'est jamais atteinte. Observé : '
                '${_cle(depot, cleClassee)}');
      }

      // Et le compte-rendu doit DÉCLARER cette asymétrie, pas la cacher : les
      // deux mesures faites, la classification non atteinte.
      final mesures = _cle(depot, 'mesures_effectuees')!.join(' ');
      expect(mesures, contains('locale_avant=0'),
          reason: 'les mesures effectuées doivent être déclarées. '
              'Observé : $mesures');
      expect(mesures, contains('instantane=0'),
          reason: 'idem pour l\'instantané. Observé : $mesures');
      expect(mesures, contains('classification=non atteinte'),
          reason: 'la classification n\'a pas eu lieu et doit le DIRE. '
              'Observé : $mesures');

      await depot.fermer();

      // ★ LE CARACTÈRE NON DESTRUCTIF EST MESURÉ, PAS DÉCLARÉ.
      final verif = await databaseFactoryFfi.openDatabase(cheminCible);
      final lignes = await verif.query(tableStruct, orderBy: 'id');
      expect(lignes, <Object?>[
        <String, Object?>{
          'id': 'locale_1',
          'colonne_a': 'valeur locale A',
          'colonne_b': 'valeur locale B',
        },
      ], reason: 'l\'état local doit être INTACT, et aucune ligne de '
          'l\'instantané ne doit subsister. Observé : $lignes');
      expect(
          (await verif.rawQuery('PRAGMA integrity_check'))
              .map((r) => '${r.values.first}')
              .join('; '),
          contains('ok'));
      await verif.close();
    });

    test('D2 — instantané avec une COLONNE INCONNUE : refus avant écriture, '
        'base intacte', () async {
      // L'inverse : l'instantané porte une colonne que le schéma local ignore.
      // L'insertion échouerait sur « no such column », APRÈS le vidage.
      final cheminSource = '${dossier.path}/d2_source.db';
      await _creerBase(cheminSource, supplementaires: <String>[
        '''
CREATE TABLE $tableStruct (
  id          TEXT PRIMARY KEY,
  colonne_a   TEXT,
  colonne_zzz TEXT
)
''',
      ]).then((db) => db.close());

      final cheminCible = '${dossier.path}/d2_cible.db';
      await _creerBase(cheminCible, supplementaires: <String>[
        '''
CREATE TABLE $tableStruct (
  id        TEXT PRIMARY KEY,
  colonne_a TEXT,
  colonne_b TEXT
)
''',
      ], apresCreation: poserEtatLocal).then((db) => db.close());

      final depot = await _ouvrir(cheminCible);
      Object? erreur;
      try {
        await depot.restaurerDepuisInstantane(cheminSource);
      } catch (e) {
        erreur = e;
      }

      expect(erreur, isNotNull);
      expect('$erreur', contains('INCONNUE'),
          reason: 'le refus doit distinguer « inconnue » de « absente ». '
              'Observé : $erreur');
      expect('$erreur', contains('colonne_zzz'));

      await depot.fermer();

      final verif = await databaseFactoryFfi.openDatabase(cheminCible);
      final lignes = await verif.query(tableStruct, orderBy: 'id');
      expect(lignes.map((l) => l['id']).toList(), <Object?>['locale_1'],
          reason: 'la ligne locale doit survivre intacte au refus');
      expect(lignes.single['colonne_b'], 'valeur locale B');
      await verif.close();
    });

    test('D3 — CONTRE-ÉPREUVE : une structure IDENTIQUE est acceptée, donc '
        'les refus de D1 et D2 venaient bien de l\'écart', () async {
      // Sans cette contre-épreuve, D1 et D2 pourraient « réussir » parce que
      // toute restauration visant cette table échouerait, quelle qu'en soit la
      // raison. C'est la leçon d'ARB-37 appliquée ici : identité ET valeur.
      final cheminSource = '${dossier.path}/d3_source.db';
      await _creerBase(cheminSource, supplementaires: <String>[
        '''
CREATE TABLE $tableStruct (
  id        TEXT PRIMARY KEY,
  colonne_a TEXT,
  colonne_b TEXT
)
''',
      ]).then((db) => db.close());
      final source = await databaseFactoryFfi.openDatabase(cheminSource);
      await source.insert(tableStruct, <String, Object?>{
        'id': 'src_1',
        'colonne_a': 'A source',
        'colonne_b': 'B source',
      });
      await source.close();

      final cheminCible = '${dossier.path}/d3_cible.db';
      await _creerBase(cheminCible, supplementaires: <String>[
        '''
CREATE TABLE $tableStruct (
  id        TEXT PRIMARY KEY,
  colonne_a TEXT,
  colonne_b TEXT
)
''',
      ], apresCreation: poserEtatLocal).then((db) => db.close());

      final depot = await _ouvrir(cheminCible);
      // Aucune exception attendue : la structure est identique.
      await depot.restaurerDepuisInstantane(cheminSource);
      await depot.fermer();

      final verif = await databaseFactoryFfi.openDatabase(cheminCible);
      final lignes = await verif.query(tableStruct, orderBy: 'id');
      expect(lignes, <Object?>[
        <String, Object?>{
          'id': 'src_1',
          'colonne_a': 'A source',
          'colonne_b': 'B source',
        },
      ], reason: 'la structure étant identique, la restauration doit aboutir '
          'et remplacer la ligne locale : les refus de D1 et D2 venaient donc '
          'bien de l\'écart de structure. Observé : $lignes');
      await verif.close();
    });
  });
}
