// ═══════════════════════════════════════════════════════════════════════════
//  LOT 2 / É2 — L2-2.13 (T8 TRANSACTION) : ÉCHEC APRÈS TOUTES LES ÉCRITURES
//
//  ── CE QUI MANQUAIT, ET POURQUOI C'EST DIFFÉRENT DE T2 ───────────────────
//
//  T2 (`l2_e2_persistance_t0_test.dart`) provoque une collision de clé
//  primaire sur le PREMIER score brut : l'échec survient après trois
//  écritures (contenu_parametres, pronostic_initial, parametre_fige). Il
//  démontre que le rollback remonte jusqu'au DÉBUT de l'unité de travail.
//
//  Il ne démontre PAS le point d'échec le PLUS TARDIF : celui qui survient
//  alors que les CINQ tables sont écrites, toutes les lignes de scores
//  présentes, et où il ne reste qu'à valider. C'est ce cas que la checklist
//  §10.3 signalait comme non exercé. Il l'est ici.
//
//  ── COMMENT ON PROVOQUE UN ÉCHEC À CE POINT PRÉCIS ───────────────────────
//
//  On ne peut pas « échouer après » depuis le test : le service ne rend pas
//  la main entre la dernière écriture et le `return`. On utilise donc un
//  DÉCLENCHEUR SQLITE, posé sur la base de test seulement, qui se manifeste
//  au moment le plus tardif possible :
//
//    Variante A — `AFTER INSERT ON c56_score_normalise` qui SUPPRIME une
//      ligne de `c56_score_brut`. Aucune erreur SQLite n'est levée par le
//      déclencheur : c'est le CONTRÔLE DES COMPTES du code de production
//      (étape 5 de `PersistanceT0.capturer`) qui détecte l'écart et lève.
//      Le point d'échec est donc littéralement APRÈS toutes les écritures,
//      et c'est la vérification de production qui le produit — pas une
//      erreur de syntaxe SQL tombée par hasard.
//
//    Variante B — `AFTER INSERT ON c56_score_normalise` qui lève
//      `RAISE(ABORT, ...)`. L'échec est au plus tard que SQLite permette,
//      sur la toute dernière écriture de la séquence.
//
//  ⚠️ Ces déclencheurs sont posés et retirés DANS le test. Ils ne sont PAS
//     ajoutés au schéma de production : le DDL v6 n'est pas modifié (É4 n'est
//     pas rouverte, ARB-22 est respecté).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show ScoresCriteres;
import 'package:pronostic_hippique/services/instantane_t0.dart';
import 'package:pronostic_hippique/services/persistance_t0.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Instantané T₀ cohérent (empreinte calculée). Repris du harnais de T1–T11,
/// avec des valeurs NON RONDES pour qu'une recopie décalée soit visible.
InstantaneT0 construire({
  String id = 'pi_t13',
  String cleIdentite = 'ci_aaaa1111bbbb2222',
  double decalage = 0,
  int nombrePartants = 3,
}) {
  final numeros = List<String>.generate(nombrePartants, (i) => '${i + 1}');
  final instant = DateTime.utc(2026, 3, 17, 9, 41, 7, 123);

  final parametres = ParametresFigesT0(
    poidsEffectifs: <String, double>{'c1': 0.0623, 'c2': 0.0789, 'c3': 0.1104},
    poidsComplets: <String, dynamic>{'c1': 0.0623, 'c2': 0.0789, 'c3': 0.1104},
    calibration: 1.3741,
    minS: 11.111111 + decalage,
    maxS: 98.7654321 + decalage,
    rangeS: 87.6543210,
    ratioNorme: 0.4000000,
    normalisationEffectuee: 1,
    motifSortie: null,
  );

  final bruts = <ScoreBrutT0>[
    for (var i = 0; i < nombrePartants; i++)
      ScoreBrutT0(
        numero: numeros[i],
        scoreBrut: i == 0 ? 12.3456789012 + decalage : 40.0 + i * 7.31 + decalage,
        criteres: ScoresCriteres(
          forme: 10.5 + i * 3.25,
          gains: 22.75 + i * 1.5,
          record: 33.125 + i * 0.5,
          cote: 44.0625 + i,
          constance: 55.375 + i * 2.0,
          victoires: 66.875 + i * 0.25,
          discipline: 77.5 + i * 1.75,
        ),
      ),
  ];

  final normalises = <ScoreNormaliseT0>[
    for (var i = 0; i < nombrePartants; i++)
      ScoreNormaliseT0(
        numero: numeros[i],
        scoreNormalise: 100.0 - i * 13.7,
        rangInitial: i + 1,
      ),
  ];

  final provisoire = InstantaneT0(
    id: id,
    cleCourse: 'co_aaaa1111bbbb2222',
    cleIdentite: cleIdentite,
    empreinte: '',
    instantT0: instant,
    heureDepart: DateTime.utc(2026, 3, 17, 14, 45),
    discipline: 'Trot Attelé',
    disciplineNormalisee: 'trot_attele',
    champ: ChampT0(
      numerosAnalyses: numeros,
      nombrePartants: nombrePartants,
      numerosNonPartants: const <String>[],
    ),
    arriveeGroupes: null,
    arriveeDefinitive: null,
    statutCourse: 'programmee',
    versionMoteur: 'ia-pronostic-v9.93',
    versionSchema: 6,
    parametres: parametres,
    bruts: bruts,
    normalises: normalises,
  );

  return InstantaneT0(
    id: id,
    cleCourse: provisoire.cleCourse,
    cleIdentite: cleIdentite,
    empreinte: provisoire.calculerEmpreinte(),
    instantT0: instant,
    heureDepart: provisoire.heureDepart,
    discipline: provisoire.discipline,
    disciplineNormalisee: provisoire.disciplineNormalisee,
    champ: provisoire.champ,
    arriveeGroupes: null,
    arriveeDefinitive: null,
    statutCourse: provisoire.statutCourse,
    versionMoteur: provisoire.versionMoteur,
    versionSchema: provisoire.versionSchema,
    parametres: parametres,
    bruts: bruts,
    normalises: normalises,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late String chemin;
  late DepotSqlite depot;
  late PersistanceT0 persistance;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    racine = Directory.systemTemp.createTempSync('l2_t13_');
    chemin = '${racine.path}/pronostic.db';
    depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
    await depot.ouvrir();
    persistance = PersistanceT0(depot);
  });

  tearDown(() async {
    await depot.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  Future<int> compter(String table) async {
    final l = await depot.requeteBrute('SELECT COUNT(*) AS n FROM $table');
    return (l.first['n'] as int?) ?? 0;
  }

  /// Photographie EXACTE de l'état des cinq tables concernées.
  Future<Map<String, int>> photographie() async => <String, int>{
        'c56_contenu_parametres': await compter('c56_contenu_parametres'),
        'c56_pronostic_initial': await compter('c56_pronostic_initial'),
        'c56_parametre_fige': await compter('c56_parametre_fige'),
        'c56_score_brut': await compter('c56_score_brut'),
        'c56_score_normalise': await compter('c56_score_normalise'),
      };

  group('L2-2.13 — T8 échec APRÈS toutes les écritures, avant validation', () {
    test('L2-2.13.a — VARIANTE A : le contrôle des comptes du code de '
        'production détecte un écart survenu APRÈS les écritures, et annule '
        'TOUT', () async {
      // ── Témoin : un instantané RÉEL, écrit avant, qui doit survivre ────
      final temoin = construire(id: 'pi_temoin', cleIdentite: 'ci_temoin');
      final rTemoin = await persistance.capturer(temoin);
      expect(rTemoin.statut, StatutCaptureT0.insere);

      final avant = await photographie();
      expect(avant['c56_pronostic_initial'], 1);
      expect(avant['c56_score_brut'], 3);
      expect(avant['c56_score_normalise'], 3);

      // ── Le déclencheur : il s'exécute APRÈS l'insertion du dernier score
      //    normalisé, c'est-à-dire après TOUTES les écritures de la capture.
      //    Il ne lève pas : il SUPPRIME une ligne de `c56_score_brut`. Aucune
      //    erreur SQLite n'est donc produite par le déclencheur lui-même.
      await depot.executerSqlBrut(
        'CREATE TRIGGER pi_t13a AFTER INSERT ON c56_score_normalise '
        'BEGIN '
        '  DELETE FROM c56_score_brut '
        "  WHERE id_pronostic_initial = NEW.id_pronostic_initial "
        "    AND numero = '1'; "
        'END',
      );

      // ── La capture qui doit échouer ────────────────────────────────────
      final victime = construire(id: 'pi_victime', cleIdentite: 'ci_victime');
      Object? leve;
      leve = null;
      try {
        await persistance.capturer(victime);
      } catch (e) {
        leve = e;
      }

      // ① L'échec a bien eu lieu.
      expect(leve, isNotNull,
          reason: '★ la capture doit ÉCHOUER : le contrôle des comptes de '
              'l\'étape 5 doit détecter l\'écart');

      // ② ★ ET C'EST BIEN LE CONTRÔLE DE PRODUCTION QUI L'A PRODUIT.
      //    Le message est celui de `PersistanceT0.capturer`, pas celui de
      //    SQLite. C'est ce qui distingue ce test de T2 : ici, aucune
      //    contrainte SQL n'a été violée, c'est la vérification applicative
      //    qui a refusé d'annoncer une capture incomplète.
      expect(leve.toString(), contains('écriture INCOMPLÈTE'),
          reason: '★ mesuré : $leve');
      expect(leve.toString(), contains('c56_score_brut'),
          reason: '★ le diagnostic doit NOMMER la table en défaut');

      // ③ ★ AUCUNE PERSISTANCE PARTIELLE : l'état est EXACTEMENT celui
      //    d'avant la capture, table par table.
      final apres = await photographie();
      expect(apres, equals(avant),
          reason: '★ les cinq tables doivent être dans l\'état EXACT '
              'd\'avant : aucune ligne de la capture victime ne doit '
              'survivre. Mesuré avant=$avant, après=$apres');

      // ④ ★ CONSERVATION DES DONNÉES ANTÉRIEURES : le témoin est intact,
      //    et son contenu est relisible bit pour bit.
      final relu = await persistance.relire(temoin.cleIdentite);
      expect(relu, isNotNull, reason: '★ le témoin doit survivre au rollback');
      expect(relu!.empreinte, equals(temoin.empreinte));
      expect(relu.bruts.first.scoreBrut, equals(12.3456789012));
      expect(relu.normalises.length, equals(3));

      // ⑤ L'annulation n'a rien cassé.
      final integrite = await depot.requeteBrute('PRAGMA integrity_check');
      expect(integrite.first.values.first, 'ok');
      final fk = await depot.requeteBrute('PRAGMA foreign_key_check');
      expect(fk, isEmpty, reason: '★ aucune référence orpheline après rollback');

      // ⑥ Le déclencheur est retiré : il ne doit pas rester dans la base.
      await depot.executerSqlBrut('DROP TRIGGER pi_t13a');
    });

    test('L2-2.13.b — VARIANTE B : l\'échec au point le plus tardif que '
        'SQLite permette, sur la dernière écriture', () async {
      final temoin = construire(id: 'pi_temoin', cleIdentite: 'ci_temoin');
      await persistance.capturer(temoin);
      final avant = await photographie();

      // Déclencheur qui REFUSE, sur la dernière table écrite. C'est le point
      // le plus tardif accessible : tout le reste est déjà dans l'unité de
      // travail, il ne reste plus rien à écrire après.
      await depot.executerSqlBrut(
        'CREATE TRIGGER pi_t13b AFTER INSERT ON c56_score_normalise '
        'BEGIN '
        "  SELECT RAISE(ABORT, 'REFUS_VOLONTAIRE_APRES_ECRITURES'); "
        'END',
      );

      final victime = construire(id: 'pi_victime', cleIdentite: 'ci_victime');
      late Object? leve;
      leve = null;
      try {
        await persistance.capturer(victime);
      } catch (e) {
        leve = e;
      }

      expect(leve, isNotNull, reason: '★ la capture doit échouer');
      // Le message contient le marqueur : c'est bien NOTRE déclencheur, pas
      // une contrainte quelconque tombée par hasard.
      expect(leve.toString(), contains('REFUS_VOLONTAIRE_APRES_ECRITURES'),
          reason: '★ mesuré : $leve');

      // ★ Aucune ligne de la victime ne survit, et le témoin est intact.
      expect(await photographie(), equals(avant));
      expect((await persistance.relire(temoin.cleIdentite)), isNotNull);
      expect(await depot.requeteBrute('PRAGMA foreign_key_check'), isEmpty);

      await depot.executerSqlBrut('DROP TRIGGER pi_t13b');
    });

    test('L2-2.13.c — CONTRE-ÉPREUVE : sans déclencheur, la MÊME capture '
        'réussit et écrit les cinq tables', () async {
      // Sans cette contre-épreuve, on pourrait croire que la capture échoue
      // pour une raison tenant à la victime elle-même. Elle réussit.
      final v = construire(id: 'pi_victime', cleIdentite: 'ci_victime');
      final r = await persistance.capturer(v);
      expect(r.statut, StatutCaptureT0.insere, reason: '★ $r');
      expect(r.aEcrit, isTrue);
      expect(await compter('c56_pronostic_initial'), 1);
      expect(await compter('c56_score_brut'), 3);
      expect(await compter('c56_score_normalise'), 3);
      expect(await compter('c56_parametre_fige'), 1);
    });

    test('L2-2.13.d — après un échec tardif, une capture ULTÉRIEURE de la '
        'même identité n\'est PAS empêchée par un résidu', () async {
      // ⚠️ Ce cas vérifie qu'un rollback ne laisse pas de « verrou fantôme ».
      //    Un résidu (index partiel, ligne fantôme, verrou non libéré)
      //    rendrait l'identité définitivement inutilisable — ce serait un
      //    défaut grave, et invisible si l'on ne mesurait que l'absence de
      //    lignes.
      await depot.executerSqlBrut(
        'CREATE TRIGGER pi_t13d AFTER INSERT ON c56_score_normalise '
        'BEGIN '
        "  SELECT RAISE(ABORT, 'ECHEC_TARDIF'); "
        'END',
      );

      final v = construire(id: 'pi_victime', cleIdentite: 'ci_victime');
      late Object? leve;
      leve = null;
      try {
        await persistance.capturer(v);
      } catch (e) {
        leve = e;
      }
      expect(leve, isNotNull);

      // On retire le déclencheur : l'identité doit redevenir LIBRE.
      await depot.executerSqlBrut('DROP TRIGGER pi_t13d');

      final r = await persistance.capturer(
          construire(id: 'pi_victime', cleIdentite: 'ci_victime'));
      expect(r.statut, StatutCaptureT0.insere,
          reason: '★ l\'identité doit être libre après le rollback : aucun '
              'verrou fantôme ne doit subsister. Mesuré : $r');
      expect(await compter('c56_pronostic_initial'), 1);
    });

    test('L2-2.13.e — un échec tardif ne modifie AUCUNE donnée HISTORIQUE '
        'préexistante, y compris hors des tables c56', () async {
      // Les tables historiques du LOT 1 doivent être strictement insensibles
      // à une capture T₀, réussie ou non. On le mesure sur les tables qui
      // existent réellement après ouverture.
      final tables = await depot.requeteBruteParametree(
        "SELECT name FROM sqlite_master WHERE type='table' "
        "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'c56_%' "
        'ORDER BY name',
        const <Object?>[],
      );
      final noms = tables.map((r) => r['name'] as String).toList();
      expect(noms, isNotEmpty,
          reason: '★ le schéma doit comporter des tables non-c56 à mesurer');

      final avant = <String, int>{};
      for (final t in noms) {
        avant[t] = await compter(t);
      }

      await depot.executerSqlBrut(
        'CREATE TRIGGER pi_t13e AFTER INSERT ON c56_score_normalise '
        'BEGIN '
        "  SELECT RAISE(ABORT, 'ECHEC_TARDIF'); "
        'END',
      );
      late Object? leve;
      leve = null;
      try {
        await persistance.capturer(
            construire(id: 'pi_victime', cleIdentite: 'ci_victime'));
      } catch (e) {
        leve = e;
      }
      expect(leve, isNotNull);

      for (final t in noms) {
        expect(await compter(t), equals(avant[t]),
            reason: '★ la table historique « $t » a changé '
                '(${avant[t]} → ${await compter(t)}) : une capture T₀, même '
                'échouée, ne doit toucher aucune donnée historique');
      }

      await depot.executerSqlBrut('DROP TRIGGER pi_t13e');
    });
  });
}
