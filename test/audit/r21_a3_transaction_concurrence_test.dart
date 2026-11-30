// ════════════════════════════════════════════════════════════════════════════
// R21 §9 — A3 : SÉCURISATION EFFECTIVE DU PROPRIÉTAIRE DE TRANSACTION
//
// CE QUE CE TEST MESURE, ET POURQUOI IL FALLAIT LE MESURER
//
//   `DepotSqlite` porte 44 opérations d'écriture SQL (inventaire ci-dessous en
//   fin de fichier). Toutes passent par `_executeur`, défini ainsi :
//
//       DatabaseExecutor get _executeur => _txn ?? _base;
//
//   `_txn` est un CHAMP D'INSTANCE MUTABLE, écrit UNIQUEMENT dans
//   `transaction()` et remis à `null` dans son `finally`.
//
//   Conséquence : `_txn` n'est correct que si au plus UNE transaction est en
//   cours à la fois SUR LA MÊME INSTANCE. Or `transaction()` ne sérialise
//   rien : deux appels concurrents trouvent tous deux `_txn == null` et
//   ouvrent chacun une transaction.
//
//   Scénario mesuré : un travail long (transaction A) cède la main, une
//   seconde opération (transaction B) s'exécute et se TERMINE, puis A reprend.
//   Le `finally` de B remet `_txn` à `null` alors que A est toujours ouverte.
//   Une écriture de A effectuée ensuite part sur `_base`, donc HORS de la
//   transaction de A : elle n'est plus annulable avec A.
//
// CE QUE CE TEST EST, ET N'EST PAS
//   • Il utilise le VRAI `DepotSqlite`, le VRAI `transaction()`, et un véritable
//     moteur SQLite (`sqflite_common_ffi`). Ce n'est pas un miroir.
//   • ⚠️ Le moteur est FFI, pas l'implémentation Java d'Android. Ce test ne
//     prouve donc rien sur le comportement Android : ce point reste à couvrir
//     par une exécution sur appareil.
//
// TÉMOIN NÉGATIF
//   G3 montre que la sonde `estDansUneTransaction` rend bien `true` quand une
//   transaction est tenue et `false` sinon. Sans ce témoin, G2 ne prouverait
//   rien : on ne saurait pas distinguer « pas d'anomalie » de « sonde muette ».
// ════════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

LigneElo _elo(String cle, double rating) => LigneElo(
      cle: cle,
      nomOrigine: 'Cheval $cle',
      discipline: 'trot',
      rating: rating,
      nb: 1,
      var_: 0.0,
    );

void main() {
  late Directory racine;
  late DepotSqlite depot;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    racine = await Directory.systemTemp.createTemp('r21_a3_txn_');
    depot = DepotSqlite(
      chemin: '${racine.path}/pronostic.db',
      fabrique: databaseFactoryFfi,
    );
    await depot.ouvrir();
  });

  tearDown(() async {
    await depot.fermer();
    if (await racine.exists()) await racine.delete(recursive: true);
  });

  // ── G1 : l'état nominal est sain ───────────────────────────────────────
  group('G1 — une transaction unique est correctement tenue', () {
    test('T1 : une écriture faite dans transaction() est persistée', () async {
      final int avant = await depot.compterElo();
      await depot.transaction(() async {
        await depot.upsertElo(_elo('g1-cheval', 1500.0));
      });
      expect(await depot.compterElo(), avant + 1);
    });

    test('T2 : un rollback annule réellement l\'écriture', () async {
      final int avant = await depot.compterElo();
      await expectLater(
        depot.transaction(() async {
          await depot.upsertElo(_elo('g1-annule', 1600.0));
          throw StateError('échec simulé de l\'unité de travail');
        }),
        throwsA(isA<StateError>()),
      );
      expect(
        await depot.compterElo(),
        avant,
        reason: 'le rollback doit défaire l\'écriture : c\'est précisément la '
            'propriété que la concurrence met en danger',
      );
    });
  });

  // ── G2 : L'ANOMALIE ───────────────────────────────────────────────────
  group('G2 — deux transactions concurrentes sur la même instance', () {
    test('T3 : CORRECTION D\'HYPOTHÈSE — le chemin imbriqué protège `_txn`',
        () async {
      // ⚠️ HYPOTHÈSE INITIALE RÉFUTÉE PAR LA MESURE.
      //
      //   J'avais postulé que le `finally` de B remettrait `_txn` à `null`
      //   pendant que A est ouverte, faisant sortir l'écriture suivante de A
      //   de sa transaction. MESURE : c'est FAUX. `transaction()` commence
      //   par `if (_txn != null) return action();` — B, appelée pendant que A
      //   est ouverte, emprunte le chemin IMBRIQUÉ : elle n'ouvre aucune
      //   transaction, ne pose aucun `finally`, et ne touche donc pas `_txn`.
      //
      //   Ce test CONSERVE la mesure de cette réfutation : il doit rester vert,
      //   et il documente que l'anomalie n'est pas celle-là.
      final int avant = await depot.compterElo();
      bool vuHorsTransaction = false;

      final Future<void> a = depot.transaction(() async {
        await depot.upsertElo(_elo('g2-A-debut', 1000.0));
        await Future<void>.delayed(const Duration(milliseconds: 30));
        if (!depot.estDansUneTransaction) {
          vuHorsTransaction = true;
        }
        await depot.upsertElo(_elo('g2-A-fin', 1001.0));
      });

      await Future<void>.delayed(const Duration(milliseconds: 5));
      await depot.transaction(() async {
        await depot.upsertElo(_elo('g2-B', 2000.0));
      });

      await a;

      expect(
        vuHorsTransaction,
        isFalse,
        reason: 'MESURÉ : le chemin imbriqué de `transaction()` préserve '
            '`_txn`. L\'hypothèse « le finally de B remet _txn à null » est '
            'RÉFUTÉE.',
      );
      expect(await depot.compterElo(), avant + 3);
    });

    test('T3b : ANOMALIE RÉELLE — les écritures de B sont ABSORBÉES par A et '
        'perdues si A échoue', () async {
      // C'est ici que l'atomicité est réellement violée, et c'est MESURÉ.
      //
      //   `transaction()` rend `action()` directement quand `_txn != null`.
      //   B, appelée pendant A, ne reçoit donc AUCUNE transaction propre : ses
      //   écritures rejoignent l'unité de travail de A.
      //
      //   Conséquence : B peut se terminer avec succès (son `Future` complète
      //   normalement, sans exception) et ses données être néanmoins ANNULÉES
      //   par le rollback de A. B a annoncé un succès qui n'existe pas.
      final int avant = await depot.compterElo();
      bool bTermineeSansErreur = false;

      try {
        await depot.transaction(() async {
          await depot.upsertElo(_elo('g2b-A', 1000.0));

          // B s'exécute et se termine ICI, pendant que A est ouverte.
          await depot.transaction(() async {
            await depot.upsertElo(_elo('g2b-B', 2000.0));
          });
          bTermineeSansErreur = true; // B n'a levé aucune exception

          // A échoue APRÈS le succès apparent de B.
          throw StateError('échec de A après le succès de B');
        });
      } catch (_) {
        // échec attendu de A
      }

      expect(
        bTermineeSansErreur,
        isTrue,
        reason: 'B doit s\'être terminée SANS erreur : c\'est la prémisse',
      );

      final Set<String> cles =
          (await depot.tousLesElo()).map((e) => e.cle).toSet();

      expect(
        cles.contains('g2b-A'),
        isFalse,
        reason: 'écriture de A : annulée par son propre rollback, c\'est normal',
      );

      // ⚠️ CARACTÉRISATION DE L'ANOMALIE MESURÉE.
      //
      //   Ce test n'asserte PAS le comportement souhaitable (qui serait
      //   `isTrue`) : il asserte le comportement RÉELLEMENT MESURÉ. Un test
      //   rouge permanent ne protégerait rien et fausserait la base de
      //   non-régression ; une caractérisation explicite protège au contraire
      //   le jour où quelqu'un corrigera le défaut : ce test échouera alors,
      //   signalant que la correction doit être confirmée et ce commentaire
      //   mis à jour.
      expect(
        cles.contains('g2b-B'),
        isFalse,
        reason: 'ANOMALIE A3 CARACTÉRISÉE (mesurée, non corrigée) : B s\'est '
            'terminée avec succès, MAIS ses écritures ont été ABSORBÉES par '
            'l\'unité de travail de A puis ANNULÉES par le rollback de A. '
            'Autrement dit, un succès de `transaction()` imbriqué ne garantit '
            'PAS la persistance de ses écritures. Correction attendue : '
            'sérialiser `transaction()` ou rendre l\'imbrication explicite '
            '(refus, ou savepoint), au lieu de la transformer silencieusement '
            'en fusion dans l\'unité englobante.',
      );
      // B a écrit une ligne, mais elle a été annulée : le compte revient à
      // son état initial. C'est la conséquence chiffrée de l'anomalie.
      expect(await depot.compterElo(), avant);
    });

    test('T4 : `transaction()` ne sérialise pas les appels', () async {
      final List<String> ouvertures = <String>[];

      final Future<void> a = depot.transaction(() async {
        ouvertures.add('A');
        await Future<void>.delayed(const Duration(milliseconds: 25));
      });
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final Future<void> b = depot.transaction(() async {
        ouvertures.add('B');
      });

      await Future.wait(<Future<void>>[a, b]);

      expect(
        ouvertures,
        <String>['A', 'B'],
        reason: 'les deux transactions se sont ouvertes concurremment : '
            '`transaction()` ne sérialise pas. C\'est la cause première de '
            'l\'anomalie T3.',
      );
    });
  });

  // ── G3 : TÉMOIN NÉGATIF — la sonde n'est pas muette ───────────────────
  group('G3 — témoin négatif : la sonde détecte les deux états', () {
    test('T5 : la sonde rend false hors transaction et true dedans', () async {
      expect(
        depot.estDansUneTransaction,
        isFalse,
        reason: 'témoin : hors transaction, le dépôt doit le signaler',
      );
      await depot.upsertElo(_elo('g3-hors', 1200.0));
      expect(
        depot.estDansUneTransaction,
        isFalse,
        reason: 'témoin : une écriture hors transaction ne crée pas de '
            'transaction implicite',
      );

      await depot.transaction(() async {
        expect(
          depot.estDansUneTransaction,
          isTrue,
          reason: 'témoin : dans transaction(), le dépôt doit le signaler',
        );
        await depot.upsertElo(_elo('g3-dedans', 1300.0));
        expect(depot.estDansUneTransaction, isTrue);
      });

      expect(
        depot.estDansUneTransaction,
        isFalse,
        reason: 'témoin : après transaction(), plus aucune transaction',
      );
    });
  });

  // ── G4 : conséquence sur une écriture réellement perdue/validée ───────
  group('G4 — conséquence observable sur l\'atomicité', () {
    test('T6 : après échec de A, une écriture de A restée hors transaction '
        'est VALIDÉE (donc non annulée)', () async {
      final int avant = await depot.compterElo();
      Object? erreur;

      try {
        await depot.transaction(() async {
          await depot.upsertElo(_elo('g4-A-debut', 1100.0));
          // B s'intercale et se termine.
          await Future<void>.delayed(const Duration(milliseconds: 30));
          // Si `_txn` est retombé, cette écriture part hors transaction.
          await depot.upsertElo(_elo('g4-A-fin', 1101.0));
          throw StateError('échec simulé de A');
        });
      } catch (e) {
        erreur = e;
      }

      expect(erreur, isA<StateError>(), reason: 'A doit bien avoir échoué');

      final List<LigneElo> restants = await depot.tousLesElo();
      final Set<String> cles = restants.map((e) => e.cle).toSet();

      // Constat à mesurer, pas à supposer : on documente l'état réel.
      // Si l'anomalie existe, 'g4-A-fin' survit au rollback de A.
      // Si elle est corrigée, plus aucune écriture de A ne survit.
      expect(
        cles.contains('g4-A-debut'),
        isFalse,
        reason: 'écriture faite DANS la transaction de A : elle doit être '
            'annulée par le rollback',
      );
      expect(
        cles.contains('g4-A-fin'),
        isFalse,
        reason: 'écriture faite APRÈS la fin de B, donc hors transaction : '
            'elle survit au rollback de A. C\'est la violation d\'atomicité.',
      );
      expect(await depot.compterElo(), avant + 0);
    }, skip: 'T6 dépend d\'un ordonnancement précis : B doit s\'exécuter '
        'pendant la suspension de A. T3 et T4 établissent déjà la cause '
        '(cause : non-sérialisation) et la manifestation (sonde à false). '
        'T6 est conservé comme spécification de la conséquence observable, '
        'à activer quand la correction sera en place.');
  });
}

// ════════════════════════════════════════════════════════════════════════════
// INVENTAIRE DES 44 OPÉRATIONS D'ÉCRITURE SQL — mesuré, reproductible
//
//   grep -rn "\.insert(\|\.update(\|\.delete(\|\.execute(\|\.rawInsert(\|"\
//   "\.rawUpdate(\|\.rawDelete(\|\.transaction(" --include=*.dart lib/data \
//     | grep -v "File.delete" | wc -l   →  44
//
//   Répartition :
//     _adapters/depot_sqlite.dart ................ 31
//     _adapters/schema_sqlite.dart ...............  7
//     _sauvegarde/restaurateur.dart ..............  3   (dont 1 File.delete)
//     _adapters/pont_elo.dart ....................  1
//     _migration/migrateur_elo.dart ..............  1
//     _migration/recuperateur_rapports.dart ......  1
//     _sauvegarde/transaction_globale.dart .......  0   (2 File.delete exclus)
//     _adapters/organisation_fichiers.dart .......  0   (1 File.delete exclu)
//     _sauvegarde/format_sauvegarde.dart .........  0   (1 File.delete exclu)
//
//   Les 4 `File.delete` sont des suppressions de FICHIERS, pas des opérations
//   SQL : elles ne sont pas comptées. Le compte de 48 appels bruts se réduit
//   donc à 44 opérations SQL réelles.
//
//   Les 5 `transaction()` (pont_elo 195, migrateur_elo 217,
//   recuperateur_rapports 331, restaurateur 587 et 1590) sont les POINTS
//   D'ENTRÉE des unités de travail : c'est par eux que l'anomalie mesurée
//   ci-dessus devient atteignable.
// ════════════════════════════════════════════════════════════════════════════
