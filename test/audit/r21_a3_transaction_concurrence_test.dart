// ════════════════════════════════════════════════════════════════════════════
// R21 §5 — FILE DE TESTS OBLIGATOIRES DES TRANSACTIONS SQLITE
//
// VRAI `DepotSqlite`, VRAI moteur SQLite (`sqflite_common_ffi`), VRAIES
// données relues sur le stockage. Aucun miroir, aucun double de la couche
// testée.
//
// ── LE DÉFAUT CORRIGÉ, ET SA VRAIE FORME ──────────────────────────────────
//
//   Version antérieure de `transaction()` :
//       if (_txn != null) return action();
//       return _base.transaction((txn) { _txn = txn; ... _txn = null; });
//
//   `_txn` est un CHAMP D'INSTANCE, partagé par tous les appelants. Il ne dit
//   rien sur l'appartenance de l'appelant courant. Deux situations très
//   différentes étaient donc traitées de la même façon :
//
//     (a) VÉRITABLE IMBRICATION — `transaction()` appelée DANS l'action d'une
//         transaction en cours. Rejoindre l'unité parente est CORRECT.
//         Ce comportement est PRÉSERVÉ.
//
//     (b) OPÉRATION INDÉPENDANTE — `transaction()` appelée DEPUIS L'EXTÉRIEUR
//         pendant qu'une autre est ouverte. Elle trouvait `_txn != null` par
//         simple coïncidence temporelle et se croyait imbriquée. Ses écritures
//         étaient fondues dans l'unité d'un AUTRE appelant, puis ANNULÉES par
//         le rollback de celui-ci. Elle avait pourtant annoncé un succès.
//         C'est le défaut mesuré par T2b/T3b ci-dessous.
//
//   IMPORTANT — une version antérieure de ce fichier qualifiait T3b
//   d'« opération indépendante » alors que la transaction B y était appelée
//   DEPUIS L'INTÉRIEUR de A : c'était donc une vraie imbrication, et
//   l'absorption y était correcte. Cette qualification était FAUSSE et est
//   corrigée ici : T3 vérifie désormais le cas (a) comme comportement à
//   PRÉSERVER, et T2b le cas (b) comme défaut à CORRIGER.
//
// ── TÉMOINS NÉGATIFS ──────────────────────────────────────────────────────
//   G0 vérifie que la sonde `estDansUneTransaction` distingue bien les deux
//   états. Sans lui, aucun test de concurrence ne prouverait quoi que ce soit.
//   La discriminance de chaque test de non-absorption a été prouvée en
//   réinjectant temporairement l'ancien `if (_txn != null) return action();`
//   (voir le message du commit) : T2b échoue alors avec `Expected: true,
//   Actual: <false>`.
//
// ── LIMITE HONNÊTE ────────────────────────────────────────────────────────
//   Le moteur est FFI, pas l'implémentation Java d'Android. Ces tests ne
//   prouvent rien du comportement Android : ils prouvent la logique du dépôt.
// ════════════════════════════════════════════════════════════════════════════
library;

import 'dart:async';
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

  /// Relit les clés RÉELLEMENT présentes sur le stockage.
  Future<Set<String>> clesPersistees() async =>
      (await depot.tousLesElo()).map((e) => e.cle).toSet();

  // ══════════════════════════════════════════════════════════════════════
  //  G0 — TÉMOIN NÉGATIF : la sonde distingue bien les deux états
  // ══════════════════════════════════════════════════════════════════════
  group('G0 — témoin : la sonde n\'est pas muette', () {
    test('T0a : false hors transaction, true dedans, false après', () async {
      expect(depot.estDansUneTransaction, isFalse, reason: 'hors transaction');
      await depot.upsertElo(_elo('t0-hors', 1200.0));
      expect(depot.estDansUneTransaction, isFalse,
          reason: 'une écriture hors transaction n\'en crée pas');

      await depot.transaction(() async {
        expect(depot.estDansUneTransaction, isTrue, reason: 'dedans');
        expect(depot.profondeurTransactionPourTest, 1);
        await depot.upsertElo(_elo('t0-dedans', 1300.0));
        expect(depot.estDansUneTransaction, isTrue);
      });

      expect(depot.estDansUneTransaction, isFalse, reason: 'après');
      expect(depot.profondeurTransactionPourTest, 0);
    });

    test('T0b : le rollback SQLite fonctionne réellement sous FFI', () async {
      final int avant = await depot.compterElo();
      await expectLater(
        depot.transaction(() async {
          await depot.upsertElo(_elo('t0-annule', 1400.0));
          throw StateError('échec');
        }),
        throwsA(isA<StateError>()),
      );
      expect(
        await depot.compterElo(),
        avant,
        reason: 'SANS ce témoin, les tests de non-absorption ne prouveraient '
            'rien : on ne saurait pas distinguer « écriture préservée » de '
            '« rollback inopérant sous FFI ».',
      );
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  G1 — LE DÉFAUT CORRIGÉ : opérations INDÉPENDANTES
  // ══════════════════════════════════════════════════════════════════════
  group('G1 — opérations indépendantes (lancées depuis l\'extérieur)', () {
    test('T1 : deux transactions indépendantes réussies persistent toutes deux',
        () async {
      await Future.wait(<Future<void>>[
        depot.transaction(() async {
          await depot.upsertElo(_elo('ind-A', 1000.0));
        }),
        depot.transaction(() async {
          await depot.upsertElo(_elo('ind-B', 2000.0));
        }),
      ]);
      final Set<String> cles = await clesPersistees();
      expect(cles, containsAll(<String>['ind-A', 'ind-B']));
    });

    test('T2b : DÉFAUT — la première échoue, la SECONDE doit survivre',
        () async {
      // B est lancée depuis l'EXTÉRIEUR : c'est une opération INDÉPENDANTE.
      // Elle ne doit donc PAS être absorbée par A.
      // A échoue volontairement : on absorbe pour ne pas faire échouer le test.
      final Future<void> a = () async {
        try {
          await depot.transaction(() async {
            await depot.upsertElo(_elo('ind2-A', 1000.0));
            await Future<void>.delayed(const Duration(milliseconds: 30));
            throw StateError('échec de A');
          });
        } catch (_) {
          // échec attendu
        }
      }();

      await Future<void>.delayed(const Duration(milliseconds: 5));
      final Future<void> b = depot.transaction(() async {
        await depot.upsertElo(_elo('ind2-B', 2000.0));
      });

      await Future.wait(<Future<void>>[a, b]);

      final Set<String> cles = await clesPersistees();
      expect(
        cles.contains('ind2-A'),
        isFalse,
        reason: 'A a échoué : ses écritures doivent être annulées',
      );
      expect(
        cles.contains('ind2-B'),
        isTrue,
        reason: 'DÉFAUT CORRIGÉ : B est une opération INDÉPENDANTE. Elle a '
            'annoncé un succès ; ses écritures doivent donc être persistées, '
            'et non annulées par le rollback de A. Avec l\'ancien mécanisme '
            '(`if (_txn != null) return action();`), B était fondue dans '
            'l\'unité de A et PERDUE.',
      );
    });

    test('T3b : la seconde échoue, la PREMIÈRE doit survivre', () async {
      final Future<void> a = depot.transaction(() async {
        await depot.upsertElo(_elo('ind3-A', 1000.0));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });

      await Future<void>.delayed(const Duration(milliseconds: 5));
      final Future<void> b = () async {
        try {
          await depot.transaction(() async {
            await depot.upsertElo(_elo('ind3-B', 2000.0));
            throw StateError('échec de B');
          });
        } catch (_) {
          // échec attendu
        }
      }();

      await Future.wait(<Future<void>>[a, b]);

      final Set<String> cles = await clesPersistees();
      expect(cles.contains('ind3-A'), isTrue,
          reason: 'A a réussi : ses écritures persistent');
      expect(cles.contains('ind3-B'), isFalse,
          reason: 'B a échoué : ses écritures sont annulées');
    });

    test('T4 : les opérations indépendantes sont SÉRIALISÉES', () async {
      final List<String> evenements = <String>[];

      final Future<void> a = depot.transaction(() async {
        evenements.add('A-debut');
        await Future<void>.delayed(const Duration(milliseconds: 25));
        evenements.add('A-fin');
      });
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final Future<void> b = depot.transaction(() async {
        evenements.add('B-debut');
        evenements.add('B-fin');
      });

      await Future.wait(<Future<void>>[a, b]);

      expect(
        evenements,
        <String>['A-debut', 'A-fin', 'B-debut', 'B-fin'],
        reason: 'CORRECTION : B ne peut plus s\'intercaler DANS A. Sans '
            'sérialisation, l\'ordre était [A-debut, B-debut, B-fin, A-fin] — '
            'c\'est précisément l\'entrelacement qui permettait l\'absorption.',
      );
    });

    test('T5 : dix transactions concurrentes persistent les dix écritures',
        () async {
      await Future.wait(<Future<void>>[
        for (int i = 0; i < 10; i++)
          depot.transaction(() async {
            await depot.upsertElo(_elo('conc-$i', 1000.0 + i));
          }),
      ]);
      final Set<String> cles = await clesPersistees();
      expect(cles.length, 10, reason: 'aucune écriture perdue');
      for (int i = 0; i < 10; i++) {
        expect(cles, contains('conc-$i'));
      }
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  G2 — VÉRITABLE IMBRICATION : comportement PRÉSERVÉ
  // ══════════════════════════════════════════════════════════════════════
  group('G2 — véritable imbrication (appelée depuis l\'intérieur)', () {
    test('T6 : une imbrication rejoint l\'unité parente (comportement voulu)',
        () async {
      final int avant = await depot.compterElo();
      await depot.transaction(() async {
        await depot.upsertElo(_elo('imb-A', 1000.0));
        expect(depot.profondeurTransactionPourTest, 1);

        await depot.transaction(() async {
          expect(depot.profondeurTransactionPourTest, 2,
              reason: 'vraie imbrication : la profondeur augmente');
          await depot.upsertElo(_elo('imb-B', 2000.0));
        });

        expect(depot.profondeurTransactionPourTest, 1,
            reason: 'retour à la profondeur parente');
      });
      expect(await depot.compterElo(), avant + 2,
          reason: 'les deux écritures appartiennent à l\'unité parente');
    });

    test('T7 : une exception dans l\'imbriquée annule TOUT (atomicité voulue)',
        () async {
      final int avant = await depot.compterElo();
      await expectLater(
        depot.transaction(() async {
          await depot.upsertElo(_elo('imb2-A', 1000.0));
          await depot.transaction(() async {
            await depot.upsertElo(_elo('imb2-B', 2000.0));
            throw StateError('échec imbriqué');
          });
        }),
        throwsA(isA<StateError>()),
      );
      expect(
        await depot.compterElo(),
        avant,
        reason: 'une imbrication fait partie de l\'unité parente : son échec '
            'annule l\'ensemble. C\'est le comportement CORRECT et il est '
            'PRÉSERVÉ — il ne doit pas être confondu avec le défaut corrigé, '
            'qui concernait des opérations INDÉPENDANTES.',
      );
    });

    test('T8 : une imbrication exception est PROPAGÉE à l\'appelant', () async {
      Object? capture;
      try {
        await depot.transaction(() async {
          await depot.transaction(() async {
            throw StateError('erreur profonde');
          });
        });
      } catch (e) {
        capture = e;
      }
      expect(capture, isA<StateError>());
      expect('$capture', contains('erreur profonde'),
          reason: 'l\'erreur ne doit pas être avalée par le mécanisme');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  G3 — ROLLBACK, ÉCRITURES APRÈS, LECTURES PENDANT
  // ══════════════════════════════════════════════════════════════════════
  group('G3 — rollback, écriture après rollback, lectures', () {
    test('T9 : après un rollback, une écriture indépendante persiste',
        () async {
      await expectLater(
        depot.transaction(() async {
          await depot.upsertElo(_elo('rb-annule', 1000.0));
          throw StateError('échec');
        }),
        throwsA(isA<StateError>()),
      );
      expect((await clesPersistees()).contains('rb-annule'), isFalse);

      // Écriture APRÈS le rollback, hors transaction.
      await depot.upsertElo(_elo('rb-apres', 2000.0));
      expect((await clesPersistees()).contains('rb-apres'), isTrue,
          reason: 'le dépôt doit rester utilisable après un rollback');
    });

    test('T10 : une lecture pendant une transaction voit ses écritures',
        () async {
      await depot.transaction(() async {
        await depot.upsertElo(_elo('lect-dedans', 1000.0));
        expect(
          await depot.compterElo(),
          greaterThan(0),
          reason: 'la lecture emprunte `_executeur`, donc voit la transaction',
        );
      });
    });

    test(
        'T11 : le contexte transactionnel NE FUIT PAS vers une opération '
        'indépendante', () async {
      // ⚠️ PREMIÈRE VERSION DE CE TEST : elle provoquait un INTERBLOCAGE, et
      //    c'était une mesure utile. Une lecture indépendante partie sur
      //    `_base` pendant qu'une transaction est ouverte ATTEND la fin de
      //    cette transaction (verrou SQLite). Si l'action de la transaction
      //    attend elle-même cette lecture, le cycle est fermé : blocage.
      //    C'est pourquoi ce test ne construit PAS ce cycle : il mesure
      //    directement la propriété visée (la non-fuite du contexte), sans
      //    toucher au verrou SQLite.
      final Completer<void> ecrit = Completer<void>();
      final Completer<void> fini = Completer<void>();
      int profondeurVue = -1;
      bool sondeVue = true;

      final Future<void> a = depot.transaction(() async {
        await depot.upsertElo(_elo('iso-A', 1000.0));
        profondeurVue = depot.profondeurTransactionPourTest;
        sondeVue = depot.estDansUneTransaction;
        ecrit.complete();
        await fini.future;
      });

      await ecrit.future;

      // Opération INDÉPENDANTE, lancée depuis l'extérieur : son contexte doit
      // être vierge. On lit la sonde, pas la base (voir la note ci-dessus).
      expect(
        depot.estDansUneTransaction,
        isFalse,
        reason: 'le contexte de la transaction en cours ne doit PAS être '
            'visible depuis une opération indépendante. C\'est la propriété '
            'exacte que l\'ancien mécanisme violait : `_txn != null` était un '
            'état global, donc visible de partout.',
      );
      expect(depot.profondeurTransactionPourTest, 0);

      fini.complete();
      await a;

      expect(profondeurVue, 1,
          reason: 'dans l\'action de la transaction, la sonde doit être vraie');
      expect(sondeVue, isTrue);
      expect((await clesPersistees()).contains('iso-A'), isTrue,
          reason: 'après validation, l\'écriture est bien persistée');
    });

    test(
        'T11b : une opération indépendante attend la fin de la transaction '
        'ouverte, sans interbloquer', () async {
      // Conséquence mesurée et ACCEPTÉE de la correction : une opération
      // indépendante qui touche la base pendant qu'une transaction est
      // ouverte ATTEND (verrou SQLite). Elle ne s'y mêle plus, et elle ne
      // bloque pas indéfiniment : elle reprend dès la validation.
      final Completer<void> ecrit = Completer<void>();
      final Future<void> a = depot.transaction(() async {
        await depot.upsertElo(_elo('att-A', 1000.0));
        ecrit.complete();
        await Future<void>.delayed(const Duration(milliseconds: 40));
      });

      await ecrit.future;

      final Future<Set<String>> lecture = clesPersistees();
      // La transaction se termine : la lecture doit alors reprendre.
      await a;

      final Set<String> vues = await lecture.timeout(
        const Duration(seconds: 10),
        onTimeout: () => fail(
          'INTERBLOCAGE : la lecture indépendante n\'a pas repris après la '
          'validation de la transaction.',
        ),
      );
      expect(
        vues.contains('att-A'),
        isTrue,
        reason: 'la lecture reprend APRÈS la validation : elle voit '
            'l\'écriture. C\'est le comportement attendu d\'une isolation '
            'correcte, et cela signifie qu\'une opération indépendante ne '
            'lit jamais un état non validé.',
      );
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  G4 — INTERRUPTIONS ET ABSENCE D'INTERBLOCAGE
  // ══════════════════════════════════════════════════════════════════════
  group('G4 — interruption et absence d\'interblocage', () {
    test('T12 : une interruption au milieu d\'une transaction annule tout',
        () async {
      final int avant = await depot.compterElo();
      await expectLater(
        depot.transaction(() async {
          await depot.upsertElo(_elo('int-A', 1000.0));
          // « interruption » : on lève au milieu de l'unité de travail.
          throw const SocketException('interruption simulée');
        }),
        throwsA(isA<SocketException>()),
      );
      expect(await depot.compterElo(), avant,
          reason: 'rien de partiel ne doit subsister');
    });

    test('T13 : aucun interblocage — 10 paires concurrentes terminent',
        () async {
      // Sans sérialisation correcte, un entrelacement provoquerait une
      // attente mutuelle. On borne l'attente : un interblocage doit se voir.
      final Future<void> travail = Future.wait(<Future<void>>[
        for (int i = 0; i < 10; i++) ...<Future<void>>[
          depot.transaction(() async {
            await depot.upsertElo(_elo('dl-a$i', 1000.0));
          }),
          depot.transaction(() async {
            await depot.upsertElo(_elo('dl-b$i', 2000.0));
          }),
        ],
      ]);

      await travail.timeout(
        const Duration(seconds: 20),
        onTimeout: () => fail(
          'INTERBLOCAGE : les transactions concurrentes ne se terminent pas. '
          'La sérialisation doit être une chaîne de `Future`s, sans verrou '
          'récursif.',
        ),
      );

      expect((await clesPersistees()).length, 20,
          reason: 'les 20 écritures sont présentes');
    }, timeout: const Timeout(Duration(seconds: 30)));
  });

  // ══════════════════════════════════════════════════════════════════════
  //  G5 — SAUVEGARDE, RESTAURATION, RÉINITIALISATION
  // ══════════════════════════════════════════════════════════════════════
  group('G5 — interactions avec sauvegarde, restauration, reset', () {
    test('T14 : un instantané concurrent d\'une transaction est cohérent',
        () async {
      // Une écriture est en cours pendant que l'instantané est pris.
      final Future<void> a = depot.transaction(() async {
        await depot.upsertElo(_elo('snap-A', 1000.0));
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
      await Future<void>.delayed(const Duration(milliseconds: 5));

      final String cible = '${racine.path}/instantane.db';
      // L'instantané doit se sérialiser avec la transaction, pas s'y mêler.
      await depot.instantaneVers(cible).timeout(
            const Duration(seconds: 20),
            onTimeout: () => fail('INTERBLOCAGE pendant l\'instantané'),
          );
      await a;

      expect(File(cible).existsSync(), isTrue,
          reason: 'l\'instantané doit avoir été produit');
      // La base est restée intacte et cohérente.
      expect((await clesPersistees()).contains('snap-A'), isTrue);
    });

    test('T15 : restaurer un instantané ne laisse pas la base inutilisable',
        () async {
      await depot.upsertElo(_elo('rest-A', 1000.0));
      final String cible = '${racine.path}/instantane2.db';
      await depot.instantaneVers(cible);

      await depot.upsertElo(_elo('rest-B', 2000.0));

      await depot.restaurerDepuisInstantane(cible);

      final Set<String> cles = await clesPersistees();
      expect(cles.contains('rest-A'), isTrue,
          reason: 'l\'instantané contenait rest-A');
      expect(cles.contains('rest-B'), isFalse,
          reason: 'l\'instantané ne contenait pas rest-B : la restauration a '
              'bien remplacé le contenu');
    });

    test('T16 : après restauration, une transaction indépendante fonctionne',
        () async {
      final String cible = '${racine.path}/instantane3.db';
      await depot.upsertElo(_elo('post-A', 1000.0));
      await depot.instantaneVers(cible);
      await depot.restaurerDepuisInstantane(cible);

      // Le contexte transactionnel doit être propre après restauration.
      expect(depot.estDansUneTransaction, isFalse,
          reason: 'aucun contexte résiduel ne doit subsister');

      await depot.transaction(() async {
        await depot.upsertElo(_elo('post-B', 2000.0));
      });
      expect((await clesPersistees()).contains('post-B'), isTrue,
          reason: 'si la restauration avait laissé un contexte orphelin, '
              'cette écriture serait restée hors transaction ou aurait '
              'interbloqué');
    });
  });
}
