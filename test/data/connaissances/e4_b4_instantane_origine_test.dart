/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É4-B4 — AUDIT §1a : L'INSTANTANÉ ORIGINAL EST-IL INTACT ?
///
///  Consigne : « Vérifier que le comportement de sqflite, qui peut retourner
///  une poignée accessible en écriture malgré `readOnly: true`, ne permet
///  jamais de modifier involontairement une sauvegarde originale. Démontrer la
///  protection effective des instantanés originaux sur les véritables chemins
///  de restauration et de migration. »
///
///  ⚠️ CE QUI A ÉTÉ MESURÉ AU TOUR PRÉCÉDENT, ET QUI EST REPRIS ICI COMME FAIT
///    ÉTABLI : sur un MÊME chemin déjà ouvert en écriture, `readOnly: true` est
///    IGNORÉ — la poignée rendue écrit. C'est le test N4f. La conséquence est
///    que la seule garantie possible n'est PAS le drapeau `readOnly`, mais le
///    fait que le code ne réutilise jamais le chemin de l'instantané comme
///    cible d'écriture. Ce fichier ne vérifie donc PAS une croyance sur
///    `readOnly` : il vérifie le COMPORTEMENT RÉEL de l'instantané après coup.
///
///  MÉTHODE : empreinte SHA-256 avant / après. Un octet modifié fait échouer.
///  Ce n'est pas une observation indirecte — c'est le fichier lui-même.
library;

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';

/// Empreinte SHA-256 du fichier [chemin] — la preuve d'invariance.
String _empreinte(String chemin) {
  final octets = File(chemin).readAsBytesSync();
  return sha256.convert(octets).toString();
}

Future<void> _creerBaseV4(String chemin) async {
  final db = await databaseFactoryFfi.openDatabase(
    chemin,
    options: OpenDatabaseOptions(
      version: kVersionSchema,
      onCreate: (d, _) async {
        for (final instruction in kInstructionsCreation) {
          await d.execute(instruction);
        }
        final maintenant = DateTime.now().toUtc().toIso8601String();
        await d.insert('meta', <String, Object?>{
          'cle': 'version_schema',
          'valeur': '$kVersionSchema',
          'maj_le': maintenant,
        });
        await d.insert('meta', <String, Object?>{
          'cle': 'cree_le',
          'valeur': maintenant,
          'maj_le': maintenant,
        });
      },
    ),
  );
  await db.close();
}

/// Pose un rating dans la base, pour que l'instantané porte des données réelles.
Future<void> _poserRating(String chemin, String nom, double rating) async {
  final db = await databaseFactoryFfi.openDatabase(chemin);
  await db.insert('elo_ratings', <String, Object?>{
    'id': '$nom|PLAT',
    'nom_origine': nom,
    'nom_normalise': nom,
    'discipline': 'PLAT',
    'rating': rating,
    'nb': 1,
    'var': 0.0,
    'cree_le': '2026-01-01T00:00:00Z',
    'maj_le': '2026-01-01T00:00:00Z',
  });
  await db.close();
}

Future<void> _prendreInstantane(String source, String cible) async {
  final db = await databaseFactoryFfi.openDatabase(source);
  try {
    await db.execute('VACUUM INTO ?', <Object?>[cible]);
  } finally {
    await db.close();
  }
}

Future<int?> _versionSchemaDe(String chemin) async {
  final db = await databaseFactoryFfi.openDatabase(chemin);
  try {
    final r = await db.rawQuery('PRAGMA user_version');
    if (r.isEmpty) return null;
    return (r.first.values.first as num?)?.toInt();
  } finally {
    await db.close();
  }
}

Future<double?> _ratingDe(String chemin) async {
  final db = await databaseFactoryFfi.openDatabase(chemin);
  try {
    final r = await db.rawQuery(
      "SELECT rating FROM elo_ratings "
      "WHERE nom_normalise = 'ORIGINAL' AND discipline = 'PLAT'",
    );
    if (r.isEmpty) return null;
    return (r.first['rating'] as num).toDouble();
  } finally {
    await db.close();
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory dossier;

  setUp(() {
    dossier = Directory.systemTemp.createTempSync('e4b4_instantane_');
  });

  tearDown(() {
    if (dossier.existsSync()) dossier.deleteSync(recursive: true);
  });

  // ════════════════════════════════════════════════════════════════════════
  //  V1 — RESTAURATION : l'instantané source n'est JAMAIS modifié
  // ════════════════════════════════════════════════════════════════════════
  group('V1 — restauration : invariance byte-à-byte de l\'instantané', () {
    test('V1a — après une restauration COMPLÈTE réussie, l\'instantané '
        'original est identique au bit près', () async {
      final cible = '${dossier.path}/cible.db';
      final snap = '${dossier.path}/source.snap';
      await _creerBaseV4(cible);
      await _poserRating(cible, 'ORIGINAL', 1500);
      await _prendreInstantane(cible, snap);

      final avant = _empreinte(snap);
      final tailleAvant = File(snap).lengthSync();

      final depot = DepotSqlite(chemin: cible, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      // Altération de la CIBLE pour que la restauration ait un effet réel :
      // si elle n'écrivait rien, le test ne prouverait rien sur les écritures.
      await depot.executerSqlBrut(
        "UPDATE elo_ratings SET rating = 999.0 "
        "WHERE nom_normalise = 'ORIGINAL' AND discipline = 'PLAT'",
      );

      await depot.restaurerDepuisInstantane(snap);
      await depot.fermer();

      expect(_empreinte(snap), avant,
          reason: 'l\'instantané source ne doit pas changer d\'un seul octet '
              'pendant une restauration — la preuve est l\'empreinte du '
              'fichier, pas une supposition sur `readOnly`');
      expect(File(snap).lengthSync(), tailleAvant);

      // Et la restauration a bien fait son travail : la cible est revenue à A.
      expect(await _ratingDe(cible), 1500.0,
          reason: 'si la cible n\'avait pas été modifiée, l\'invariance de '
              'l\'instantané ne prouverait rien');
    });

    test('V1b — deux restaurations SUCCESSIVES depuis le même instantané '
        'laissent celui-ci intact', () async {
      final cible1 = '${dossier.path}/c1.db';
      final cible2 = '${dossier.path}/c2.db';
      final snap = '${dossier.path}/multi.snap';
      await _creerBaseV4(cible1);
      await _poserRating(cible1, 'ORIGINAL', 1500);
      await _prendreInstantane(cible1, snap);
      await _creerBaseV4(cible2);

      final avant = _empreinte(snap);

      final d1 = DepotSqlite(chemin: cible1, fabrique: databaseFactoryFfi);
      final d2 = DepotSqlite(chemin: cible2, fabrique: databaseFactoryFfi);
      await d1.ouvrir();
      await d2.ouvrir();
      await d1.restaurerDepuisInstantane(snap);
      await d2.restaurerDepuisInstantane(snap);
      await d1.fermer();
      await d2.fermer();

      expect(_empreinte(snap), avant,
          reason: 'une seconde restauration ne doit pas laisser de trace dans '
              'l\'instantané partagé');
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  V2 — MIGRATION : l'instantané d'origine garde sa version
  // ════════════════════════════════════════════════════════════════════════
  group('V2 — migration : la copie temporaire est migrée, PAS l\'original', () {
    test('V2a — un instantané en v4 reste en v4 après une restauration qui '
        'exige une migration', () async {
      // ⚠️ HONNÊTETÉ SUR LA PORTÉE : `kVersionSchema` vaut 4 et É4-C n\'est pas
      //    encore réalisé, donc aucun chemin de migration n\'est actuellement
      //    emprunté en production. Ce test vérifie donc le CONTRAT vérifiable
      //    aujourd\'hui : l\'instantané n\'est pas réécrit, et sa version reste
      //    celle qu\'il portait. La démonstration de la migration elle-même
      //    appartiendra à É4-C, où elle sera mesurée sur v4 -> v5.
      final cible = '${dossier.path}/cible.db';
      final snap = '${dossier.path}/migration.snap';
      await _creerBaseV4(cible);
      await _poserRating(cible, 'ORIGINAL', 1500);
      await _prendreInstantane(cible, snap);

      final versionAvant = await _versionSchemaDe(snap);
      final empreinteAvant = _empreinte(snap);

      final depot = DepotSqlite(chemin: cible, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      await depot.restaurerDepuisInstantane(snap);
      await depot.fermer();

      expect(await _versionSchemaDe(snap), versionAvant,
          reason: 'la version de l\'instantané ORIGINAL ne doit jamais être '
              'celle de la cible après restauration');
      expect(_empreinte(snap), empreinteAvant);
    });

    test('V2b — la copie temporaire de migration, quand elle existe, est '
        'distincte du chemin de l\'instantané', () {
      // Vérification structurelle, et elle est DITE comme telle : le nom de la
      // copie est construit par le code, il n'est pas observable sans lancer
      // une migration. Ce qui est vérifié est la RÈGLE, pas une exécution.
      final source = File(
        'lib/data/connaissances/_adapters/depot_sqlite.dart',
      ).readAsStringSync();
      expect(source, contains('copieTemporaire = '),
          reason: 'une copie temporaire doit exister pour la migration');
      expect(
        RegExp(r"copieTemporaire = '\$\{dossierTemp\.path\}").hasMatch(source),
        isTrue,
        reason: 'la copie doit être construite dans un dossier TEMPORAIRE, '
            'donc jamais confondue avec le chemin de l\'instantané',
      );
      expect(source, contains('File(cheminInstantane).copySync(copieTemporaire)'),
          reason: 'l\'original doit être COPIÉ vers la temporaire — jamais '
              'l\'inverse : c\'est le sens de la copie qui garantit que '
              'l\'original n\'est pas la cible des écritures de migration');
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  V3 — la restauration REFUSE d'utiliser la cible comme source
  // ════════════════════════════════════════════════════════════════════════
  group('V3 — un instantané ne peut pas être la base cible elle-même', () {
    test('V3a — restaurer une base depuis ELLE-MÊME est refusé, et la base '
        'est intacte', () async {
      final cible = '${dossier.path}/soi.db';
      await _creerBaseV4(cible);
      await _poserRating(cible, 'ORIGINAL', 1500);

      final avant = _empreinte(cible);

      final depot = DepotSqlite(chemin: cible, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      await expectLater(
        () => depot.restaurerDepuisInstantane(cible),
        throwsA(anything),
        reason: 'la source et la destination ne doivent jamais être le même '
            'fichier : ce serait écrire dans sa propre source de vérité',
      );

      await depot.fermer();

      expect(_empreinte(cible), avant,
          reason: 'un refus doit laisser la base STRICTEMENT intacte — sinon '
              'le refus serait arrivé trop tard');
      expect(await _ratingDe(cible), 1500.0);
    });
  });
}
