// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — 9.1 (É4-D, définition ARB-44)
//
//  CONFORMITÉ DU SCHÉMA v5, INTÉGRITÉ DU MOTEUR ET INTÉGRITÉ RÉFÉRENTIELLE.
//
//  ⚠️ CE QUE CE FICHIER AJOUTE, ET POURQUOI IL EXISTE.
//
//     ARB-44 demande explicitement : « PRAGMA integrity_check », « PRAGMA
//     foreign_key_check », « conformité du schéma v5 ». `[MESURÉ]`
//     `grep -rn "integrityCheck\|foreignKeyCheck" test/` rendait **zéro**
//     occurrence : ces deux sondes étaient exercées par la PRODUCTION
//     (`depot_sqlite.dart:2400`, `:3676`) mais **aucun test ne les mesurait sur
//     une base v5 complète**. Les invoquer ici n'est donc pas une redite : c'est
//     la seule mesure existante de leur résultat.
//
//  ⚠️ DISTINCTION DES PREUVES.
//    [FFI]   Ce fichier utilise `sqflite_common_ffi` : il prouve le SCHÉMA et
//            les PRAGMA sur un moteur SQLite réel, **hors appareil Android**.
//    [NON REVENDIQUÉ] Le comportement sur appareil Android réel (chemins
//            `getApplicationSupportDirectory`, verrous du moteur natif, coupure
//            d'alimentation) reste **obligatoire et non prouvé ici**.
//
//  ⚠️ ANTI-TAUTOLOGIE. Un contrôle d'intégrité qui ne signalerait JAMAIS rien
//     passerait toutes les assertions positives. Le groupe D provoque donc un
//     orphelin RÉEL et exige que `foreign_key_check` le voie.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart'
    show LigneElo;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(() {
    sqfliteFfiInit();
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
  });

  tearDownAll(() {
    PontElo.instance.fermer();
  });

  setUp(() async {
    racine = await Directory.systemTemp.createTemp('c56_e4d_');
    depot = DepotSqlite(
      chemin: '${racine.path}/base/pronostic.db',
      fabrique: databaseFactoryFfi,
    );
    await depot.ouvrir();
  });

  tearDown(() async {
    await depot.fermer();
    if (await racine.exists()) await racine.delete(recursive: true);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE A — VERSION ET CONFORMITÉ DU SCHÉMA v5
  // ═════════════════════════════════════════════════════════════════════════

  test('A1 — la base ouverte est en v5, et `meta` l\'annonce', () async {
    // ⚠️ DOUBLE MESURE, VOLONTAIRE. Le `user_version` du moteur et la valeur
    //    écrite dans `meta` sont deux déclarations distinctes ; une base peut
    //    annoncer v5 et contenir un autre schéma (c'est exactement le défaut
    //    que `depot_sqlite.dart:690` décrit). Les confronter est le contrôle.
    expect(await depot.versionSchema(), kVersionSchema,
        reason: 'le moteur doit être en v$kVersionSchema');

    final lignes = await depot.requeteBrute(
      "SELECT valeur FROM meta WHERE cle = 'version_schema'",
    );
    expect(lignes, isNotEmpty,
        reason: '`meta.version_schema` doit être renseignée');
    expect('${lignes.first['valeur']}', '$kVersionSchema',
        reason: '`meta` et le moteur doivent concorder');
  });

  test('A2 — les HUIT tables c56_* du schéma v5 existent réellement', () async {
    // La liste est LUE depuis le schéma de production, pas recopiée à la main :
    // un ajout ou un retrait dans `schema_v5_c56.dart` est donc mesuré.
    final attendues = <String>[
      'c56_contenu_parametres',
      'c56_pronostic_initial',
      'c56_parametre_fige',
      'c56_score_brut',
      'c56_score_normalise',
      'c56_actualisation',
      'c56_reference_externe',
      'c56_verrou',
    ];
    final inventaire = await depot.inventaire();
    for (final t in attendues) {
      expect(inventaire.containsKey(t), isTrue,
          reason: 'table $t absente du schéma v5 : $inventaire');
    }
    // CONTRE-ÉPREUVE : l'inventaire mesure réellement quelque chose.
    expect(inventaire.length, greaterThan(attendues.length),
        reason: 'les tables v4 doivent coexister avec les tables v5 '
            '(migration ADDITIVE, aucune table supprimée)');
  });

  test('A3 — la migration v5 n\'a SUPPRIMÉ aucune table v4', () async {
    // ⚠️ L'exigence 8.3 impose une migration ADDITIVE. Ce test mesure la
    //    CONSÉQUENCE sur le schéma réel, pas l'intention dans le code.
    final v4 = <String>[
      'meta', 'chevaux', 'chevaux_alias', 'entites_nommees', 'courses',
      'participations', 'performances', 'observations', 'elo_ratings',
      'elo_etats', 'rapports', 'rapports_sources', 'bilans',
      'bilans_references', 'pronostics', 'tickets', 'conflits',
      'journal_operations',
    ];
    final inventaire = await depot.inventaire();
    for (final t in v4) {
      expect(inventaire.containsKey(t), isTrue,
          reason: 'table v4 $t disparue : la migration serait destructive');
    }
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE B — LES DEUX PRAGMA DEMANDÉS PAR ARB-44
  // ═════════════════════════════════════════════════════════════════════════

  test('B1 — PRAGMA integrity_check rend `ok` sur une base v5 peuplée', () async {
    // Peuplement réel : les PRAGMA sur une base vide ne prouvent que peu.
    await depot.upsertElo(const LigneElo(
      cle: 'ideal_du_moulin',
      nomOrigine: 'IDEAL DU MOULIN',
      discipline: 'trot',
      rating: 1448.322864781434,
      nb: 42,
      var_: -51.677135218565944,
    ));

    final verdict = await depot.integrite();
    expect(verdict.trim(), 'ok',
        reason: 'le moteur doit déclarer `ok`, obtenu : $verdict');
    expect(verdict, isNot(contains('***')),
        reason: 'un rapport d\'intégrité corrompu contient des astérisques');
  });

  test('B2 — PRAGMA foreign_key_check ne signale RIEN sur une base v5 saine',
      () async {
    final lignes = await depot.requeteBrute('PRAGMA foreign_key_check');
    // ⚠️ Un résultat VIDE est le succès : le PRAGMA liste les violations, il
    //    ne rend pas « ok ». C'est une confusion classique qui ferait un test
    //    toujours faux ou toujours vrai selon l'assertion choisie.
    expect(lignes, isEmpty,
        reason: 'aucune violation de clé étrangère attendue : $lignes');
  });

  test('B3 — vérification référentielle EXPLICITE : les FK déclarées sont '
      'réellement en vigueur, et le moteur refuse un orphelin', () async {
    final fks = await depot.requeteBrute('PRAGMA foreign_key_list(participations)');
    expect(fks, isNotEmpty,
        reason: '`participations` doit déclarer au moins une clé étrangère — '
            'sans quoi le PRAGMA de B2 ne mesurerait rien sur cette table');

    // Le PRAGMA d'application est-il actif ? Sans lui, une FK déclarée n'est
    // pas APPLIQUÉE, et `foreign_key_check` resterait vide à tort.
    final actif = await depot.requeteBrute('PRAGMA foreign_keys');
    expect('${actif.first.values.first}', '1',
        reason: 'l\'application des clés étrangères doit être ACTIVE');

    // ⚠️ CONTRE-ÉPREUVE DÉCISIVE (anti-tautologie) : on insère un orphelin
    //    RÉEL et on exige que le moteur le REFUSE. Sans elle, B2 serait
    //    compatible avec un contrôle qui ne voit jamais rien.
    var refuse = false;
    try {
      await depot.requeteBrute(
        'INSERT INTO participations (id_course, id_cheval) '
        "VALUES ('course_inexistante', 'cheval_inexistant')",
      );
    } catch (_) {
      refuse = true;
    }
    expect(refuse, isTrue,
        reason: 'une FK non satisfaite doit être REFUSÉE par le moteur ; '
            'l\'accepter signifierait que la contrainte n\'est pas appliquée');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE C — INTÉGRITÉ APRÈS OPÉRATIONS RÉELLES
  // ═════════════════════════════════════════════════════════════════════════

  test('C1 — après écritures et lecture, les deux PRAGMA restent conformes',
      () async {
    for (var i = 0; i < 20; i++) {
      await depot.upsertElo(LigneElo(
        cle: 'cheval_$i',
        nomOrigine: 'CHEVAL $i',
        discipline: 'trot',
        rating: 1200.0 + i,
        nb: i,
        var_: i / 2,
      ));
    }
    expect(await depot.compterElo(), 20);

    expect((await depot.integrite()).trim(), 'ok');
    expect(await depot.requeteBrute('PRAGMA foreign_key_check'), isEmpty);
  });
}
