// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — É4-B3 — CONTRE-ÉPREUVES ISSUES DE L'AUDIT INDÉPENDANT
//
//  Ces tests sont écrits pour ÉCHOUER sur le code d'avant correction. Ils ne
//  vérifient pas « qu'une restauration réussit », mais que le MARQUEUR ELO
//  RESTITUÉ est celui de l'instantané — défaut principal signalé par l'audit :
//
//    « _politiqueElo() examine le marqueur de l'instantané, mais ne le
//      restitue pas dans la base locale. Il produit uniquement des
//      diagnostics. Il existe donc un risque concret d'associer les ratings
//      de l'instantané au marqueur ELO de l'ancien état local. »
//
//  RÈGLE D'ÉCRITURE : chaque test pose un marqueur LOCAL DIFFÉRENT de celui de
//  l'INSTANTANÉ. Un test où les deux coïncident réussirait même si rien n'est
//  restitué — c'est le défaut relevé sur les anciens tests E1 et E6.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_migration/bascule_elo.dart';

/// Crée une base v4 réelle, dans un dossier temporaire isolé.
Future<DepotSqlite> _base(Directory dossier, String nom) async {
  final depot = DepotSqlite(
    chemin: '${dossier.path}/$nom.db',
    fabrique: databaseFactoryFfi,
  );
  await depot.ouvrir();
  return depot;
}

/// VACUUM INTO : instantané cohérent, produit par le moteur, pas à la main.
Future<String> _instantane(DepotSqlite depot, Directory dossier, String nom) async {
  final chemin = '${dossier.path}/$nom.db';
  final f = File(chemin);
  if (await f.exists()) await f.delete();
  await depot.executerSqlBrut("VACUUM INTO '${chemin.replaceAll("'", "''")}'");
  return chemin;
}

/// Écrit directement une ligne `elo_bascule_v1` — l'ÉCRIVAIN RÉEL est
/// `BasculeElo._poserMarqueur` ; on reproduit son format exact pour ne pas
/// dépendre d'un état interne.
Future<void> _poserMarqueur(
  DepotSqlite depot, {
  required String etat,
  required int nbLignes,
  required String source,
}) async {
  final valeur = jsonEncode(<String, Object?>{
    'etat': etat,
    'date': '2026-01-01T00:00:00.000Z',
    'nb_lignes': nbLignes,
    'source': source,
    'schema': 4,
  }).replaceAll("'", "''");
  await depot.executerSqlBrut(
    "INSERT OR REPLACE INTO meta (cle, valeur, maj_le) VALUES "
    "('elo_bascule_v1', '$valeur', '2026-01-01T00:00:00.000Z')",
  );
}

/// Supprime le marqueur : état NATIF « la bascule n'a jamais eu lieu ici ».
Future<void> _supprimerMarqueur(DepotSqlite depot) async {
  await depot.executerSqlBrut(
    "DELETE FROM meta WHERE cle = 'elo_bascule_v1'",
  );
}

/// Écrit [nombre] ratings réels, avec des identifiants stables.
Future<void> _poserRatings(DepotSqlite depot, int nombre) async {
  for (var i = 1; i <= nombre; i++) {
    await depot.executerSqlBrut(
      'INSERT OR REPLACE INTO elo_ratings '
      '(id, nom_origine, nom_normalise, discipline, rating, nb, var, '
      'cree_le, maj_le) VALUES '
      "('cheval_$i', 'Cheval $i', 'cheval $i', 'trot', ${1500.0 + i}, $i, 0.0, "
      "'2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z')",
    );
  }
}

/// Lit le marqueur ELO d'une base, décodé. `null` s'il est absent.
Future<Map<String, Object?>?> _marqueur(DepotSqlite depot) async {
  final r = await depot.requeteBrute(
    "SELECT valeur FROM meta WHERE cle = 'elo_bascule_v1' LIMIT 1",
  );
  if (r.isEmpty) return null;
  final brut = '${r.first['valeur']}';
  if (brut.trim().isEmpty) return null;
  final d = jsonDecode(brut);
  return d is Map ? <String, Object?>{for (final e in d.entries) '${e.key}': e.value} : null;
}

/// Lit le marqueur d'un FICHIER d'instantané, sans passer par `DepotSqlite`.
Future<Map<String, Object?>?> _marqueurFichier(String chemin) async {
  final d = await databaseFactoryFfi.openDatabase(
    chemin,
    options: OpenDatabaseOptions(readOnly: true),
  );
  try {
    final r = await d.query(
      'meta',
      columns: <String>['valeur'],
      where: 'cle = ?',
      whereArgs: <Object?>['elo_bascule_v1'],
      limit: 1,
    );
    if (r.isEmpty) return null;
    final brut = '${r.first['valeur']}';
    if (brut.trim().isEmpty) return null;
    final j = jsonDecode(brut);
    return j is Map ? <String, Object?>{for (final e in j.entries) '${e.key}': e.value} : null;
  } finally {
    await d.close();
  }
}

Future<int> _nbRatings(DepotSqlite depot) async {
  final r = await depot.requeteBrute('SELECT COUNT(*) AS n FROM elo_ratings');
  return int.tryParse('${r.first['n']}') ?? 0;
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dossier;

  setUp(() async {
    dossier = await Directory.systemTemp.createTemp('c56_audit_elo_');
  });

  tearDown(() async {
    if (await dossier.exists()) {
      await dossier.delete(recursive: true);
    }
  });

  // ───────────────────────────────────────────────────────────────────────
  //  A1 — DÉFAUT PRINCIPAL : LE MARQUEUR LOCAL EST DIFFÉRENT DE CELUI DE
  //       L'INSTANTANÉ. Avant correction, le marqueur local survivait et le
  //       test échouait. Après, il est restitué.
  // ───────────────────────────────────────────────────────────────────────
  group('A — restitution du marqueur ELO (défaut principal de l\'audit)', () {
    test('A1 marqueurs DIFFÉRENTS : la restauration restitue celui de '
        'l\'instantané, pas celui de l\'état local', () async {
      final local = await _base(dossier, 'locale');

      // ── 1. L'INSTANTANÉ est pris alors que le marqueur dit « bascule faite,
      //       3 lignes ». C'est l'état AUTHENTIQUE à restaurer.
      await _poserRatings(local, 3);
      await _poserMarqueur(local,
          etat: 'migration_faite', nbLignes: 3, source: 'prefs');
      final cheminSnap = await _instantane(local, dossier, 'snap_a1');
      final marqueurSnap = await _marqueurFichier(cheminSnap);
      expect(marqueurSnap, isNotNull, reason: 'l\'instantané doit porter la trace');

      // ── 2. DEPUIS, l'état local ÉVOLUE : 7 ratings et un marqueur
      //       « replique_en_retard » à 7 lignes. C'est un état DIFFÉRENT.
      await _poserRatings(local, 7);
      await _poserMarqueur(local,
          etat: 'replique_en_retard', nbLignes: 7, source: 'prefs');
      final avant = await _marqueur(local);
      expect(avant!['etat'], 'replique_en_retard');
      expect(await _nbRatings(local), 7);

      // ── 3. Restauration de l'instantané.
      await local.restaurerDepuisInstantane(cheminSnap);

      // ── 4. L'ÉTAT RESTAURÉ DOIT ÊTRE CELUI DE L'INSTANTANÉ, ENTIÈREMENT :
      //       mêmes ratings ET même marqueur. Un marqueur local survivant
      //       décrirait des ratings qui ne sont plus là.
      final apres = await _marqueur(local);
      expect(apres, isNotNull,
          reason: 'le marqueur de l\'instantané doit être restitué');
      expect(apres!['etat'], 'migration_faite',
          reason: 'AVANT CORRECTION : le marqueur local « replique_en_retard » '
              'survivait, et décrivait 7 ratings alors que la base en contient 3');
      expect(apres['nb_lignes'], 3);
      expect(await _nbRatings(local), 3);
    });

    test('A2 marqueur LOCAL ABSENT, marqueur DANS L\'INSTANTANÉ : il doit '
        'être restitué (l\'absence locale ne doit pas gagner)', () async {
      final local = await _base(dossier, 'locale_a2');

      await _poserRatings(local, 4);
      await _poserMarqueur(local,
          etat: 'migration_faite', nbLignes: 4, source: 'prefs');
      final cheminSnap = await _instantane(local, dossier, 'snap_a2');

      // État local : marqueur SUPPRIMÉ, ratings toujours là.
      await _supprimerMarqueur(local);
      expect(await _marqueur(local), isNull);

      await local.restaurerDepuisInstantane(cheminSnap);

      final apres = await _marqueur(local);
      expect(apres, isNotNull,
          reason: 'AVANT CORRECTION : la trace de l\'instantané était perdue');
      expect(apres!['etat'], 'migration_faite');
      expect(await _nbRatings(local), 4);
    });

    test('A3 marqueur LOCAL PRÉSENT, ABSENT de l\'instantané : l\'absence doit '
        'être restituée, PAS le marqueur local', () async {
      final local = await _base(dossier, 'locale_a3');

      // Instantané d'un état SANS bascule : des ratings écrits directement
      // (cas natif de `upsertElo`, qui ne passe jamais par `BasculeElo`),
      // aucun marqueur.
      await _poserRatings(local, 2);
      await _supprimerMarqueur(local);
      final cheminSnap = await _instantane(local, dossier, 'snap_a3');

      // Depuis, une bascule a eu lieu LOCALEMENT.
      await _poserRatings(local, 9);
      await _poserMarqueur(local,
          etat: 'migration_faite', nbLignes: 9, source: 'prefs');
      expect(await _marqueur(local), isNotNull);

      await local.restaurerDepuisInstantane(cheminSnap);

      // L'état restauré est celui de l'instantané : 2 ratings, AUCUNE trace.
      // Laisser le marqueur local décrire 9 ratings serait un mensonge.
      expect(await _nbRatings(local), 2);
      expect(await _marqueur(local), isNull,
          reason: 'AVANT CORRECTION : le marqueur local « migration_faite / 9 » '
              'survivait et décrivait 9 ratings dans une base qui en contient 2');
    });

    test('A4 base LÉGITIMEMENT VIDE de l\'instantané + marqueur présent : '
        'état prévu par le moteur, restitué tel quel', () async {
      final local = await _base(dossier, 'locale_a4');

      // Aucun rating, mais un marqueur : c'est `baseLegitimementVide` du
      // contrat `BasculeElo` — un état prévu, pas une incohérence.
      await _supprimerMarqueur(local);
      await _poserMarqueur(local,
          etat: 'migration_faite', nbLignes: 0, source: 'prefs');
      final cheminSnap = await _instantane(local, dossier, 'snap_a4');

      await _poserRatings(local, 5);
      await local.restaurerDepuisInstantane(cheminSnap);

      expect(await _nbRatings(local), 0);
      final apres = await _marqueur(local);
      expect(apres, isNotNull);
      expect(apres!['nb_lignes'], 0);
    });

    test('A5 restauration RÉPÉTÉE : le marqueur reste celui de l\'instantané, '
        'il ne dérive pas d\'une fois sur l\'autre', () async {
      final local = await _base(dossier, 'locale_a5');
      await _poserRatings(local, 6);
      await _poserMarqueur(local,
          etat: 'migration_faite', nbLignes: 6, source: 'prefs');
      final cheminSnap = await _instantane(local, dossier, 'snap_a5');

      await _poserRatings(local, 11);
      await _poserMarqueur(local,
          etat: 'replique_en_retard', nbLignes: 11, source: 'prefs');

      await local.restaurerDepuisInstantane(cheminSnap);
      final un = await _marqueur(local);
      await local.restaurerDepuisInstantane(cheminSnap);
      final deux = await _marqueur(local);
      await local.restaurerDepuisInstantane(cheminSnap);
      final trois = await _marqueur(local);

      for (final m in <Map<String, Object?>?>[un, deux, trois]) {
        expect(m, isNotNull);
        expect(m!['etat'], 'migration_faite');
        expect(m['nb_lignes'], 6);
      }
      expect(await _nbRatings(local), 6,
          reason: 'aucune dérive du nombre de ratings sur trois passages');
    });
  });

  // ───────────────────────────────────────────────────────────────────────
  //  B — DÉCISIONS RÉELLES DE `BasculeElo` APRÈS REDÉMARRAGE.
  //      L'audit exige de vérifier « les décisions réellement prises par
  //      BasculeElo », pas seulement la conservation d'une chaîne JSON.
  // ───────────────────────────────────────────────────────────────────────
  group('B — décisions de BasculeElo sur l\'état RÉELLEMENT restauré', () {
    test('B1 après restauration, determinerEtat() lit le marqueur RESTAURÉ et '
        'conclut « migration déjà faite » — il ne rejoue AUCUNE migration',
        () async {
      // Des ratings subsistent dans prefs : c'est l'état ancien (jamais purgé),
      // et c'est la condition sans laquelle le test ne serait pas discriminant
      // — sans données prefs, `premiereInstallation` est retourné quel que soit
      // le marqueur (contrat réel, mesuré l.253-255).
      SharedPreferences.setMockInitialValues(<String, Object>{
        BasculeElo.clePrefsElo: jsonEncode(<String, Object?>{
          'cheval_1': <String, Object?>{'rating': 1600.0},
        }),
      });
      final prefs = await SharedPreferences.getInstance();

      final local = await _base(dossier, 'locale_b1');
      await _poserRatings(local, 8);
      await _poserMarqueur(local,
          etat: 'migration_faite', nbLignes: 8, source: 'prefs');
      final cheminSnap = await _instantane(local, dossier, 'snap_b1');

      // L'état local perd la trace, puis on restaure.
      await _supprimerMarqueur(local);
      await _poserRatings(local, 2);
      expect(
        (await BasculeElo().determinerEtat(depot: local, prefs: prefs)),
        EtatBasculeElo.migrationNecessaire,
        reason: 'sans marqueur, des prefs non vides et des ratings, le moteur '
            'doit vouloir migrer : contrat historique, non modifié',
      );

      await local.restaurerDepuisInstantane(cheminSnap);

      // Après restauration, le marqueur est CELUI DE L'INSTANTANÉ.
      final etat = await BasculeElo().determinerEtat(depot: local, prefs: prefs);
      expect(etat, EtatBasculeElo.migrationDejaFaite,
          reason: 'AVANT CORRECTION : le marqueur restauré manquait, le moteur '
              'concluait migrationNecessaire et aurait REJOUÉ une migration '
              'déjà faite — ou, alternative tout aussi fausse, repliqueEnRetard');
      expect(await _nbRatings(local), 8,
          reason: 'les ratings restaurés ne doivent pas être écrasés par prefs');
    });

    test("B3 réplication en retard : l'état est restitué tel quel et le "
        'moteur le RECONNAÎT, il ne le redécouvre pas', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        BasculeElo.clePrefsElo: jsonEncode(<String, Object?>{
          'cheval_x': <String, Object?>{'rating': 1700.0},
        }),
      });
      final prefs = await SharedPreferences.getInstance();

      final local = await _base(dossier, 'locale_b3');
      await _poserRatings(local, 3);
      await _poserMarqueur(local,
          etat: 'migration_necessaire', nbLignes: 0, source: 'prefs');
      final cheminSnap = await _instantane(local, dossier, 'snap_b3');

      // L'état local devient « bascule faite ».
      await _poserMarqueur(local,
          etat: 'migration_faite', nbLignes: 3, source: 'prefs');

      await local.restaurerDepuisInstantane(cheminSnap);

      // Marqueur « migration_necessaire » + prefs non vides
      // → `repliqueEnRetard` (bascule_elo.dart l.238-243).
      expect(await BasculeElo().determinerEtat(depot: local, prefs: prefs),
          EtatBasculeElo.repliqueEnRetard,
          reason: 'AVANT CORRECTION : le marqueur local « migration_faite » '
              'survivait, et le moteur concluait migrationDejaFaite : la '
              'réplication en retard de l\'instantané était PERDUE');
    });

    test('B2 base légitimement vide restaurée : le moteur conclut '
        '« baseLegitimementVide », il ne réimporte PAS les ratings de prefs',
        () async {
      // Des données ELO subsistent dans prefs (état ancien, jamais purgé).
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      final local = await _base(dossier, 'locale_b2');
      await _supprimerMarqueur(local);
      await _poserMarqueur(local,
          etat: 'migration_faite', nbLignes: 0, source: 'prefs');
      final cheminSnap = await _instantane(local, dossier, 'snap_b2');

      await _poserRatings(local, 4);
      await local.restaurerDepuisInstantane(cheminSnap);

      expect(await _nbRatings(local), 0);
      final etat = await BasculeElo().determinerEtat(depot: local, prefs: prefs);
      expect(etat, EtatBasculeElo.baseLegitimementVide,
          reason: 'marqueur présent + base vide est un état LÉGITIME prévu par '
              'le contrat : aucune migration ne doit être déclenchée');
    });
  });
}
