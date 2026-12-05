// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — É4-B3 — ARB-27 : RESTAURATION VOLONTAIRE ≠ RETOUR ARRIÈRE
//
//  Contre-épreuves issues de l'audit indépendant (§4) :
//
//    « Les deux chemins appellent restaurerDepuisInstantane() sans distinction.
//      Le paramètre rollbackTechnique ajouté dans depot_sqlite.dart n'est pas
//      utilisé par les appelants de production et ne modifie pas réellement la
//      politique ELO. Raccorder explicitement les véritables chemins. »
//
//    « Ne pas réinitialiser automatiquement les curseurs du rollback comme
//      s'il s'agissait d'une restauration volontaire. »
//
//  Ces tests portent donc sur la POLITIQUE OBSERVABLE, pas sur un commentaire.
// ═══════════════════════════════════════════════════════════════════════════


import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';

Future<DepotSqlite> _base(Directory dossier, String nom) async {
  final depot = DepotSqlite(
    chemin: '${dossier.path}/$nom.db',
    fabrique: databaseFactoryFfi,
  );
  await depot.ouvrir();
  return depot;
}

Future<String> _instantane(
    DepotSqlite depot, Directory dossier, String nom) async {
  final chemin = '${dossier.path}/$nom.db';
  final f = File(chemin);
  if (await f.exists()) await f.delete();
  await depot.executerSqlBrut("VACUUM INTO '${chemin.replaceAll("'", "''")}'");
  return chemin;
}

Future<void> _poserMeta(DepotSqlite d, String cle, String valeur) async {
  await d.executerSqlBrut(
    'INSERT OR REPLACE INTO meta (cle, valeur, maj_le) VALUES '
    "('$cle', '${valeur.replaceAll("'", "''")}', '2026-01-01T00:00:00.000Z')",
  );
}

Future<String?> _lireMeta(DepotSqlite d, String cle) async {
  final r = await d.requeteBrute(
    "SELECT valeur FROM meta WHERE cle = '$cle' LIMIT 1",
  );
  return r.isEmpty ? null : '${r.first['valeur']}';
}

Future<void> _poserPronostics(DepotSqlite d, int n) async {
  for (var i = 1; i <= n; i++) {
    // DDL réel (schema_sqlite.dart:363-373) : `contenu` et `empreinte` sont
    // NOT NULL, et `empreinte` est UNIQUE — d'où une empreinte par ligne.
    await d.executerSqlBrut(
      'INSERT OR REPLACE INTO pronostics '
      '(id, contenu, empreinte, cree_le, maj_le) VALUES '
      "('p$i', '{}', 'emp$i', '2026-01-01T00:00:00.000Z', "
      "'2026-01-01T00:00:00.000Z')",
    );
  }
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dossier;

  setUp(() async {
    dossier = await Directory.systemTemp.createTemp('c56_arb27_');
  });

  tearDown(() async {
    if (await dossier.exists()) await dossier.delete(recursive: true);
  });

  group('R — ARB-27 : politique des curseurs selon la nature de l\'opération',
      () {
    // Le curseur de balayage É1-C, dans son format NATIF (JSON).
    const curseurNative = '{"d":null,"e":null}';
    const curseurEnCours = '{"d":"2026-01-15","e":"2026-01-20"}';

    test('R1 RESTAURATION VOLONTAIRE : les curseurs SONT réinitialisés '
        '(ARB-18), car les données viennent d\'ailleurs', () async {
      final local = await _base(dossier, 'r1');

      await _poserPronostics(local, 3);
      await _poserMeta(local, 'e1c_purge_curseur', curseurEnCours);
      await _poserMeta(local, 'e1b_rapprochement_curseur', '12');
      final snap = await _instantane(local, dossier, 'snap_r1');

      // L'état local avance : le curseur désigne une autre position.
      await _poserPronostics(local, 9);
      await _poserMeta(local, 'e1c_purge_curseur', '{"d":"2026-03-01","e":"2026-03-09"}');

      await local.restaurerDepuisInstantane(snap); // voluntary = false

      expect(await _lireMeta(local, 'e1c_purge_curseur'), curseurNative,
          reason: 'les données de l\'instantané viennent d\'AILLEURS : le '
              'curseur local survivrait à ce qu\'il décrivait (ARB-18)');
      expect(await _lireMeta(local, 'e1b_rapprochement_curseur'), '0');
    });

    test('R2 RETOUR ARRIÈRE TECHNIQUE : les curseurs SONT CONSERVÉS tels que '
        'l\'instantané les portait — restitution fidèle', () async {
      final local = await _base(dossier, 'r2');

      // L'instantané porte un curseur PRÉCIS : c'est l'état authentique
      // auquel le retour arrière doit revenir.
      await _poserPronostics(local, 3);
      await _poserMeta(local, 'e1c_purge_curseur', curseurEnCours);
      await _poserMeta(local, 'e1b_rapprochement_curseur', '12');
      final snap = await _instantane(local, dossier, 'snap_r2');

      // Une opération avance, puis échoue : on doit revenir en arrière.
      await _poserPronostics(local, 9);
      await _poserMeta(local, 'e1c_purge_curseur', '{"d":"2026-06-01","e":"2026-06-30"}');
      await _poserMeta(local, 'e1b_rapprochement_curseur', '30');

      await local.restaurerDepuisInstantane(snap, rollbackTechnique: true);

      // ★ LE POINT DÉCISIF : la valeur AUTHENTIQUE de l'état antérieur est
      //   revenue. La réinitialiser créerait un état qui n'a jamais existé.
      expect(await _lireMeta(local, 'e1c_purge_curseur'), curseurEnCours,
          reason: 'AVANT CORRECTION : `rollbackTechnique` n\'était jamais '
              'renseigné et le curseur était remis à zéro, fabriquant un état '
              'que l\'antérieur ne contenait pas');
      expect(await _lireMeta(local, 'e1b_rapprochement_curseur'), '12');
    });

    test('R3 les DEUX opérations produisent des résultats DIFFÉRENTS sur le '
        'même instantané — preuve que la distinction est réelle', () async {
      // Sans cette comparaison, un test unique pourrait passer alors que le
      // drapeau ne change rien. Ici on exige un écart.
      final local = await _base(dossier, 'r3');
      await _poserPronostics(local, 2);
      await _poserMeta(local, 'e1c_purge_curseur', curseurEnCours);
      final snap = await _instantane(local, dossier, 'snap_r3');

      await local.restaurerDepuisInstantane(snap);
      final apresVolontaire = await _lireMeta(local, 'e1c_purge_curseur');

      await local.restaurerDepuisInstantane(snap, rollbackTechnique: true);
      final apresRollback = await _lireMeta(local, 'e1c_purge_curseur');

      expect(apresVolontaire, curseurNative);
      expect(apresRollback, curseurEnCours);
      expect(apresVolontaire, isNot(apresRollback),
          reason: 'si les deux chemins donnaient le même résultat, le drapeau '
              'serait décoratif et ARB-27 non appliqué');
    });

    test('R4 le REGISTRE de purge n\'est JAMAIS réinitialisé, ni en volontaire '
        'ni en rollback (c\'est une comptabilité, pas une position)', () async {
      final local = await _base(dossier, 'r4');
      await _poserPronostics(local, 2);
      const registre = '{"v":1,"h":["2026-01-10T00:00:00Z","2026-01-11T00:00:00Z"]}';
      await _poserMeta(local, 'e1c_purge_supprimes_fenetre', registre);
      await _poserMeta(local, 'e1c_purge_derniere_suppression', '2026-01-11T00:00:00Z');
      final snap = await _instantane(local, dossier, 'snap_r4');

      await _poserPronostics(local, 20);

      await local.restaurerDepuisInstantane(snap);
      expect(await _lireMeta(local, 'e1c_purge_supprimes_fenetre'), registre,
          reason: 'restituer un quota de suppressions est interdit (ARB-18)');

      await local.restaurerDepuisInstantane(snap, rollbackTechnique: true);
      expect(await _lireMeta(local, 'e1c_purge_supprimes_fenetre'), registre);
    });

    test('R5 le diagnostic PUBLIE la politique réellement appliquée et la '
        'nature de l\'opération', () async {
      final local = await _base(dossier, 'r5');
      await _poserPronostics(local, 2);
      await _poserMeta(local, 'e1c_purge_curseur', curseurEnCours);
      final snap = await _instantane(local, dossier, 'snap_r5');

      await local.restaurerDepuisInstantane(snap, rollbackTechnique: true);
      final plan = local.dernierPlanRestaurationPourTest!;
      expect(plan['nature_operation']!.first, 'rollback technique');
      expect(plan['curseurs_politique']!.first, contains('CONSERVÉS'));

      await local.restaurerDepuisInstantane(snap);
      final plan2 = local.dernierPlanRestaurationPourTest!;
      expect(plan2['nature_operation']!.first, 'restauration volontaire');
      expect(plan2['curseurs_politique']!.first, contains('RÉINITIALISÉS'));
    });
  });

  group('S — AUDIT §7 : aucune perte silencieuse à l\'insertion', () {
    test('S1 les comptes restitués sont PUBLIÉS et égaux à la source, table '
        'par table', () async {
      final local = await _base(dossier, 's1');
      await _poserPronostics(local, 4);
      final snap = await _instantane(local, dossier, 'snap_s1');

      await _poserPronostics(local, 30);
      await local.restaurerDepuisInstantane(snap);

      final plan = local.dernierPlanRestaurationPourTest!;
      final comptes = plan['comptes_restitues'];
      expect(comptes, isNotNull, reason: 'le diagnostic doit publier les comptes');
      // Chaque entrée est au format « ecrites/attendues » et doit être égale.
      for (final ligne in comptes!) {
        final valeur = ligne.split('=').last.trim();
        final parts = valeur.split('/');
        expect(parts.length, 2);
        expect(parts[0], parts[1],
            reason: 'la table « $ligne » n\'a pas reçu toutes ses lignes');
      }
      final n = await local.requeteBrute(
          "SELECT COUNT(*) AS n FROM pronostics");
      expect(int.tryParse('${n.first['n']}'), 4,
          reason: 'les 30 lignes locales doivent avoir été remplacées par 4');
    });

    test('S2 un instantané contenant un DOUBLON d\'unicité ne peut pas être '
        'restauré silencieusement : la transaction est annulée', () async {
      // On construit un instantané qui viole UNIQUE(nom_normalise, discipline)
      // sur elo_ratings — ce que `ConflictAlgorithm.replace` aurait absorbé
      // en ne gardant qu'une ligne, sans la moindre erreur.
      final source = await _base(dossier, 's2_src');
      await source.executerSqlBrut(
        'INSERT INTO elo_ratings (id, nom_origine, nom_normalise, discipline, '
        'rating, nb, var, cree_le, maj_le) VALUES '
        "('a', 'Nom', 'meme nom', 'trot', 1500.0, 1, 0.0, "
        "'2026-01-01T00:00:00Z', '2026-01-01T00:00:00Z')",
      );
      final snap = await _instantane(source, dossier, 'snap_s2');
      await source.fermer();

      // On injecte la seconde ligne en contournant la contrainte dans le
      // FICHIER d'instantané (l'instantané peut être un artefact altéré).
      final db = await databaseFactoryFfi.openDatabase(snap);
      await db.execute('PRAGMA foreign_keys = OFF');
      await db.execute('DROP INDEX IF EXISTS idx_elo_nom_discipline');
      // On retire la contrainte d'unicité en recréant la table sans elle.
      await db.execute('''CREATE TABLE elo_ratings_bis (
        id TEXT PRIMARY KEY, nom_origine TEXT NOT NULL,
        nom_normalise TEXT NOT NULL, discipline TEXT NOT NULL,
        rating REAL NOT NULL, nb INTEGER NOT NULL, var REAL NOT NULL,
        id_cheval TEXT, cree_le TEXT NOT NULL, maj_le TEXT NOT NULL)''');
      await db.execute(
          'INSERT INTO elo_ratings_bis SELECT * FROM elo_ratings');
      await db.execute('''INSERT INTO elo_ratings_bis (id, nom_origine,
        nom_normalise, discipline, rating, nb, var, cree_le, maj_le) VALUES
        ('b', 'Nom', 'meme nom', 'trot', 1600.0, 1, 0.0,
         '2026-01-01T00:00:00Z', '2026-01-01T00:00:00Z')''');
      await db.execute('DROP TABLE elo_ratings');
      await db.execute('ALTER TABLE elo_ratings_bis RENAME TO elo_ratings');
      await db.close();

      final local = await _base(dossier, 's2_cible');
      await _poserPronostics(local, 1);

      // La restauration doit REFUSER plutôt que de réduire 2 lignes à 1.
      await expectLater(
        () => local.restaurerDepuisInstantane(snap),
        throwsA(anything),
        reason: 'AVANT CORRECTION : ConflictAlgorithm.replace absorbait le '
            'conflit en supprimant une ligne, et la restauration était '
            'déclarée réussie. Une perte silencieuse est inacceptable.',
      );

      // La base locale doit être INTACTE : le contrat tout-ou-rien tient.
      final n = await local.requeteBrute(
          "SELECT COUNT(*) AS n FROM pronostics");
      expect(int.tryParse('${n.first['n']}'), 1,
          reason: 'la base doit rester exactement dans son état antérieur');
      final r = await local.requeteBrute(
          "SELECT COUNT(*) AS n FROM elo_ratings");
      expect(int.tryParse('${r.first['n']}'), 0,
          reason: 'aucune ligne ELO ne doit avoir été écrite');
    });
  });
}
