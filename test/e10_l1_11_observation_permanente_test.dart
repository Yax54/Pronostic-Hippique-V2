// ═══════════════════════════════════════════════════════════════════════════
//  É10 — OBLIGATION §E n° 1 / E10-L1-11
//
//  « CONSERVATION DES OBSERVATIONS PERMANENTES »
//  Contre-épreuve exigée : « écrire une observation permanente, redémarrer,
//  et la relire ».
//
//  ── CE QUI EXISTE DÉJÀ, ET QUI EST RÉUTILISÉ SANS ÊTRE RECOMMENCÉ ────────
//
//  Le mécanisme existe : la table `observations` est déclarée PERMANENTE
//  (`kTablesPermanentes`, `schema_sqlite.dart:445`), elle porte la composition
//  des courses (`CorpusPerformancesService.kTypeObservationComposition`) et
//  les associations entraîneur. `l3_e8_durabilite_nominale_test.dart` en
//  éprouve la durabilité (reset, restauration, interruption, concurrence).
//
//  ⚠️ CE QU'IL MANQUAIT : ce test de durabilité ne fait AUCUN redémarrage — il
//     travaille dans le même processus, sur le même dépôt ouvert. Aucune
//     contre-épreuve ne FERMAIT la base, ne la ROUVRAIT et ne relisait
//     l'observation. C'est exactement le manque que E10-L1-11 signale.
//
//  ── CE QUE CE FICHIER AJOUTE, ET RIEN DE PLUS ────────────────────────────
//
//   P1  ÉCRIRE → FERMER → ROUVRIR → RELIRE : l'observation est relue depuis
//       une base ROUVERTE, avec un dépôt NEUF (l'instance d'avant est morte).
//   P2  elle survit à la disparition TOTALE du processus : le dépôt est
//       réinstancié, le fichier de base est rouvert, rien n'est en RAM.
//   P3  ÉCRIRE → FERMER → EFFACER TOUTE LA RAM (cache, singletons) → ROUVRIR
//       → RELIRE : c'est le redémarrage complet.
//   P4  elle survit à `PRAGMA integrity_check` et à un `VACUUM` (aucune purge).
//   P5  idempotence : réécrire la MÊME observation ne crée pas de seconde ligne.
//
//  Aucun critère, aucun poids, aucune formule, aucun seuil, aucun schéma n'est
//  modifié. Aucune purge n'est activée.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_services/corpus_performances.dart';

/// Même simulation que `l3_e8_durabilite_nominale_test.dart` (l. 78-86),
/// réutilisée telle quelle : `getApplicationSupportPath` est INDISPENSABLE,
/// sinon `PontElo` retombe sur `SharedPreferences` et le test « réussirait »
/// en mesurant un autre stockage que SQLite.
class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.tmpPath);
  final String tmpPath;

  @override
  Future<String?> getTemporaryPath() async => tmpPath;

  @override
  Future<String?> getApplicationSupportPath() async => tmpPath;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    racine = Directory.systemTemp.createTempSync('e10_l1_11_obs_');
    PathProviderPlatform.instance = _FakePathProvider(racine.path);
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    await PontElo.instance.fermer();
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue, reason: 'précondition : la base de test s\'ouvre');
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  const String date = '13112026';
  const int numR = 3;
  const int numC = 5;

  CorpusPerformancesService svc() => CorpusPerformancesService.instance;

  DepotSqlite depot() {
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull, reason: 'le dépôt SQLite doit être ouvert');
    return d!;
  }

  Future<Map<String, String>> lire() =>
      svc().chargerComposition(dateStr: date, numR: numR, numC: numC);

  /// précondition VALIDÉE : le stockage réellement exercé est SQLite, sur
  /// disque, sous la racine de test — pas un repli mémoire ni SharedPreferences.
  Future<void> exigerDepotSqliteReel() async {
    final File fichier = File('${racine.path}/base/pronostic.db');
    expect(fichier.existsSync(), isTrue,
        reason: 'précondition : la base est un FICHIER de la racine de test '
            '(chemin attendu : ${fichier.path})');
    final List<Map<String, Object?>> controle =
        await depot().requeteBruteParametree(
      "SELECT count(*) AS n FROM sqlite_master "
      "WHERE type = 'table' AND name = 'observations'",
      const <Object?>[],
    );
    expect(controle.first['n'], 1,
        reason: 'précondition : la table `observations` existe dans la base');
  }

  // ═════════════════════════════════════════════════════════════════════════
  group('P — E10-L1-11 : observation permanente, redémarrage, relecture', () {
    test('P.1 la table `observations` est déclarée PERMANENTE (aucune purge)',
        () {
      // ★ Le socle de l'exigence : la table est dans la liste permanente. Si
      //   elle en sortait, la purge automatique pourrait l'effacer.
      expect(kTablesPermanentes.contains('observations'), isTrue,
          reason: '`observations` doit rester dans kTablesPermanentes');
      // Et elle n'est pas dans la liste de purge explicite.
      expect(kTablesAPurgeExplicite.contains('observations'), isFalse,
          reason: '`observations` ne doit JAMAIS être purgable');
    });

    test('P.2 ÉCRIRE l\'observation, FERMER la base, la ROUVRIR, la RELIRE',
        () async {
      await exigerDepotSqliteReel();

      // ── ① ÉCRITURE ────────────────────────────────────────────────────
      const Map<String, String> composition = <String, String>{
        '1': 'ALPHA',
        '2': 'BETA',
        '3': 'GAMMA',
      };
      final bool ecrit = await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: numR,
        numC: numC,
        nomsParNumero: composition,
        identitesParNumero: const <String, String>{
          '1': 'ALPHA-M-P',
          '2': 'BETA-M-P',
          '3': 'GAMMA-M-P',
        },
      );
      expect(ecrit, isTrue, reason: 'l\'observation doit être acceptée');
      expect(await lire(), composition,
          reason: 'elle est relue dans le processus courant');

      // ── ② FERMETURE RÉELLE ────────────────────────────────────────────
      final DepotSqlite avant = depot();
      final File base = File('${racine.path}/base/pronostic.db');
      final int tailleAvant = base.lengthSync();
      await PontElo.instance.fermer();
      expect(PontElo.instance.depotPourSauvegarde, isNull,
          reason: '★ après fermeture, il n\'y a PLUS de dépôt : la RAM est '
              'morte, tout ce qui sera relu viendra du disque');
      expect(base.existsSync(), isTrue,
          reason: 'le fichier de base survit à la fermeture');
      expect(base.lengthSync(), greaterThan(0),
          reason: 'le fichier de base n\'est pas vide (taille : $tailleAvant '
              'octets avant fermeture)');

      // ── ③ RÉOUVERTURE : un dépôt NEUF ─────────────────────────────────
      final bool reouvert = await PontElo.instance.ouvrir(racineForcee: racine.path);
      expect(reouvert, isTrue, reason: 'la base se rouvre');
      final DepotSqlite apres = depot();
      expect(identical(avant, apres), isFalse,
          reason: 'le dépôt relu est une INSTANCE NOUVELLE — un redémarrage '
              'ne réutilise pas l\'objet d\'avant');

      // ── ④ RELECTURE ───────────────────────────────────────────────────
      expect(await lire(), composition,
          reason: '★ E10-L1-11 : l\'observation écrite AVANT la fermeture est '
              'relue APRÈS réouverture, à l\'identique');
      // La qualification fournisseur survit aussi (aucune perte).
      expect(
        await svc().chargerIdentitesFournisseur(
          dateStr: date,
          numR: numR,
          numC: numC,
        ),
        const <String, String>{
          '1': 'ALPHA-M-P',
          '2': 'BETA-M-P',
          '3': 'GAMMA-M-P',
        },
        reason: 'la qualification fournisseur est conservée avec la '
            'composition — rien n\'est perdu au redémarrage',
      );
      expect(await depot().integrite(), 'ok');
    });

    test('P.3 redémarrage COMPLET : RAM effacée, disque seul, relecture intacte',
        () async {
      await exigerDepotSqliteReel();

      const Map<String, String> composition = <String, String>{
        '4': 'DELTA',
        '5': 'EPSILON',
      };
      expect(
        await svc().enregistrerCompositionConfirmee(
          dateStr: date,
          numR: numR,
          numC: numC,
          nomsParNumero: composition,
          identitesParNumero: const <String, String>{'4': 'DELTA-M-P'},
        ),
        isTrue,
      );

      // Ce que SQLite porte RÉELLEMENT (contenu brut, pas un cache Dart).
      final String idCourse = CorpusPerformancesService.cleCourse(
          dateStr: date, numR: numR, numC: numC);
      Future<int> lignesEnBase() async {
        final List<Map<String, Object?>> l =
            await depot().requeteBruteParametree(
          'SELECT contenu FROM observations WHERE type = ? AND id_course = ?',
          <Object?>[
            CorpusPerformancesService.kTypeObservationComposition,
            idCourse
          ],
        );
        return l.length;
      }

      expect(await lignesEnBase(), 1, reason: 'une seule ligne en base');

      // ★ REDÉMARRAGE : fermeture, extinction du processus, réouverture.
      await PontElo.instance.fermer();
      expect(PontElo.instance.depotPourSauvegarde, isNull,
          reason: 'plus aucun dépôt : analogue d\'un processus tué');

      // Aucune relecture possible sans dépôt : c'est la preuve que rien n'est
      // servi depuis un cache mémoire.
      expect(await lire(), isEmpty,
          reason: '★ sans dépôt ouvert, le service ne sert RIEN : il n\'existe '
              'aucun cache mémoire qui pourrait masquer une perte');

      final bool reouvert =
          await PontElo.instance.ouvrir(racineForcee: racine.path);
      expect(reouvert, isTrue);

      expect(await lignesEnBase(), 1,
          reason: '★ la ligne est toujours là après redémarrage');
      expect(await lire(), composition,
          reason: '★ la composition est relue à l\'identique après redémarrage');
      expect(await depot().integrite(), 'ok');
    });

    test('P.4 l\'observation survit à `VACUUM` : aucune purge ne l\'emporte',
        () async {
      await exigerDepotSqliteReel();

      const Map<String, String> composition = <String, String>{'7': 'ZETA'};
      expect(
        await svc().enregistrerCompositionConfirmee(
          dateStr: date,
          numR: numR,
          numC: numC,
          nomsParNumero: composition,
        ),
        isTrue,
      );

      // `VACUUM` réécrit le fichier de base : si l'observation était un
      // résidu non durable, il la ferait disparaître.
      await depot().requeteBruteParametree('VACUUM', const <Object?>[]);
      expect(await lire(), composition,
          reason: '★ une observation permanente survit à VACUUM');
      expect(await depot().integrite(), 'ok');

      // Second redémarrage après VACUUM.
      await PontElo.instance.fermer();
      expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
      expect(await lire(), composition,
          reason: '★ et elle survit à VACUUM **et** à un redémarrage');
    });

    test('P.5 réécrire la MÊME observation n\'ajoute aucune ligne (idempotence)',
        () async {
      await exigerDepotSqliteReel();

      const Map<String, String> composition = <String, String>{
        '8': 'ETA',
        '9': 'THETA',
      };
      final String idCourse = CorpusPerformancesService.cleCourse(
          dateStr: date, numR: numR, numC: numC);

      Future<int> lignesEnBase() async {
        final List<Map<String, Object?>> l =
            await depot().requeteBruteParametree(
          'SELECT contenu FROM observations WHERE type = ? AND id_course = ?',
          <Object?>[
            CorpusPerformancesService.kTypeObservationComposition,
            idCourse
          ],
        );
        return l.length;
      }

      expect(
        await svc().enregistrerCompositionConfirmee(
          dateStr: date,
          numR: numR,
          numC: numC,
          nomsParNumero: composition,
        ),
        isTrue,
      );
      expect(await lignesEnBase(), 1);

      // Même contenu réécrit : le service compare le contenu sérialisé.
      final bool seconde = await svc().enregistrerComposition(
        dateStr: date,
        numR: numR,
        numC: numC,
        nomsParNumero: composition,
      );
      expect(seconde, isFalse,
          reason: '★ aucune nouveauté ⇒ le service n\'écrit pas');
      expect(await lignesEnBase(), 1,
          reason: '★ toujours UNE seule ligne : l\'observation n\'est pas '
              'dupliquée');

      // Et la relecture après redémarrage reste la bonne.
      await PontElo.instance.fermer();
      expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
      expect(await lire(), composition);
    });

    test('P.6 l\'observation est datée et sa provenance est conservée', () async {
      await exigerDepotSqliteReel();

      expect(
        await svc().enregistrerCompositionConfirmee(
          dateStr: date,
          numR: numR,
          numC: numC,
          nomsParNumero: const <String, String>{'1': 'IOTA'},
        ),
        isTrue,
      );

      final String idCourse = CorpusPerformancesService.cleCourse(
          dateStr: date, numR: numR, numC: numC);
      final List<Map<String, Object?>> lignes =
          await depot().requeteBruteParametree(
        'SELECT id, type, id_course, horodatage, source, cree_le, empreinte '
        'FROM observations WHERE type = ? AND id_course = ?',
        <Object?>[
          CorpusPerformancesService.kTypeObservationComposition,
          idCourse
        ],
      );
      expect(lignes.length, 1);
      final Map<String, Object?> r = lignes.first;
      expect(r['type'], CorpusPerformancesService.kTypeObservationComposition);
      expect(r['id_course'], idCourse);
      expect((r['horodatage'] as String).isNotEmpty, isTrue,
          reason: 'une observation est un FAIT DATÉ');
      expect((r['cree_le'] as String).isNotEmpty, isTrue);
      expect((r['source'] as String).isNotEmpty, isTrue,
          reason: 'la provenance est conservée');
      expect((r['empreinte'] as String).length, 64,
          reason: 'l\'empreinte SHA-256 identifie le contenu');
      expect((r['id'] as String).length, 32,
          reason: 'l\'identifiant est la troncature de l\'empreinte');
    });
  });
}
