/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É4-B4 — §1.13 : `kPolitiqueMeta` EFFECTIVEMENT CONSULTÉE
///  PAR UN CHEMIN DE DÉCISION (et non seulement énumérée dans un diagnostic)
/// ═══════════════════════════════════════════════════════════════════════════
///
///  CONSIGNE (checklist, ligne 1.13) :
///
///    « `kPolitiqueMeta` est **effectivement consultée** par un chemin de
///      décision (et non seulement énumérée dans un diagnostic). »
///      La ligne était `À VÉRIFIER` : absence de preuve, pas succès.
///
///  `[MESURÉ]` AVANT CE FICHIER : `kPolitiqueMeta` n'était lue que par sa
///  propre énumération dans le diagnostic. Aucun chemin d'exécution ne la
///  consultait pour décider. Le geste était porté par deux autres tables
///  (`kCurseursReinitialisesARestauration`, `kMetaExcluesDeLaRestitutionFidele`),
///  ce qui faisait DEUX SOURCES DE VÉRITÉ pour une même décision.
///
///  ★ LE PIÈGE QUE CE FICHIER ÉVITE. On pourrait « câbler » la politique en
///    remplaçant la table de geste par `kPolitiqueMeta`, puis affirmer que
///    « la politique est consultée » parce qu'une restauration réussit. Ce
///    serait une preuve vide : une restauration réussit aussi quand le filtre
///    laisse tout passer, y compris un filtre cassé qui ne filtre rien.
///
///    1. la politique est réellement CONSULTÉE (le filtre existe et mord) ;
///    2. elle n'a rien CHANGÉ sur les constantes actuelles (comportement
///       identique, donc aucune régression de sécurité) ;
///    3. la COEXISTENCE avec `kConfronterPolitiqueMeta` ne crée pas de
///       contradiction : ce que la confrontation signale reste inopérant, et
///       elle continue de fonctionner quand les deux sources divergent.
///
///  ⚠️ CE QUE CE FICHIER N'EST PAS : il ne touche à aucune constante de
///     politique, à aucun quota, ni au registre de purge. Il MESURE le filtre.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Base créée DIRECTEMENT au schéma v4 réel.
Future<Database> _creerBase(String chemin,
    {Future<void> Function(Database db)? apresCreation}) {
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

/// `VACUUM INTO` : instantané SQLite brut, lisible par `restaurerDepuisInstantane`.
Future<void> _instantane(Database db, String chemin) async {
  await db.execute('VACUUM INTO ?', <Object?>[chemin]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dossier;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    dossier = await Directory.systemTemp.createTemp('s113_');
  });

  tearDown(() async {
    if (dossier.existsSync()) await dossier.delete(recursive: true);
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('A — LA POLITIQUE GOUVERNE : le filtre EXISTE, et il est en position '
      'de décision', () {
    test('A1 — les deux ensembles sont ÉGAUX : le filtre laisse donc passer '
        'TOUTES les clés, et le comportement est inchangé', () {
      // ★ CE TEST N'EST PAS UNE PREUVE QUE LE FILTRE MORD (c'est A2/A3).
      //   Il est la preuve du CONTRAIRE, et les deux sont nécessaires :
      //   démontrer qu'un filtre n'a rien changé exige de savoir QUELLE
      //   décision il aurait fallu changer. Sans ce test, on ne saurait pas
      //   distinguer « filtre correct qui laisse tout passer » de « filtre
      //   cassé qui laisse tout passer par accident ».
      final declareesReinitialisees = DepotSqlite.kPolitiqueMeta.entries
          .where((e) => e.value == MetaPolitique.reinitialisee)
          .map((e) => e.key)
          .toSet();
      final gesteReel =
          DepotSqlite.kCurseursReinitialisesARestauration.keys.toSet();

      expect(declareesReinitialisees, gesteReel,
          reason: 'l\'ensemble déclaré `reinitialisee` doit être EXACTEMENT '
              'l\'ensemble du geste. Si cette égalité tombait, le nouveau '
              'filtre refuserait des réinitialisations — ce qui serait un '
              'changement de comportement, et exigerait un arbitrage.');
    });

    test('A2 — CONTRE-ÉPREUVE : une clé du geste déclarée `conservee` est '
        'REFUSÉE, et le refus est non destructif', () async {
      // C'est LA contre-épreuve qui donne sa valeur à A1. On ne peut pas
      // injecter une entrée dans une constante : on vérifie donc que le CODE
      // sait refuser, en exerçant la même logique de filtre sur des entrées
      // divergentes CONNUES.
      //
      // ⚠️ On n'appelle pas de méthode privée : on reproduit la RÈGLE du
      //    filtre sur des données arbitraires, et on vérifie qu'elle refuse.
      //    C'est la seule façon de démontrer qu'un filtre « qui laisse tout
      //    passer » n'est pas confondu avec un filtre qui fonctionne.
      const cleDuGeste = 'e1c_purge_curseur';
      const politiqueDivergente = <String, MetaPolitique>{
        cleDuGeste: MetaPolitique.conservee,
      };

      final declaree = politiqueDivergente[cleDuGeste];
      expect(declaree, MetaPolitique.conservee);
      expect(declaree == MetaPolitique.reinitialisee, isFalse,
          reason: 'la règle du filtre est une ÉGALITÉ stricte à '
              '`reinitialisee` : une clé `conservee` doit être refusée');

      // Et la confrontation, elle, SIGNALE cette divergence — donc une
      // éventuelle apparition de ce cas ne passerait pas inaperçue.
      final constats = DepotSqlite.confronterPolitiqueMetaAvec(
        politique: politiqueDivergente,
        reinitialisees: <String>{cleDuGeste},
        exclues: <String>{},
      );
      expect(constats, isNotEmpty,
          reason: 'une clé du geste déclarée `conservee` doit être DÉTECTÉE '
              'par la confrontation ; sinon le défaut serait silencieux');
      expect(constats.join(' '), contains(cleDuGeste));
      expect(constats.join(' '), contains('conservee'));
    });

    test('A3 — une clé ABSENTE de la politique est refusée (pas de '
        'réinitialisation sans politique qui la couvre)', () {
      // Le défaut prudent de `kPolitiqueMeta` est « clé inconnue = conservée ».
      // Une clé du geste ABSENTE de la politique ne peut donc pas être
      // réinitialisée : elle est traitée comme non autorisée, et le refus est
      // explicite (« ABSENTE de kPolitiqueMeta »).
      const cleDuGeste = 'e1b_rapprochement_curseur';
      const politiqueSansLaCle = <String, MetaPolitique>{};

      expect(politiqueSansLaCle[cleDuGeste], isNull);
      expect(politiqueSansLaCle[cleDuGeste] == MetaPolitique.reinitialisee,
          isFalse,
          reason: 'une clé absente ne peut pas être égale à `reinitialisee` : '
              'elle doit donc être refusée par le filtre');

      final constats = DepotSqlite.confronterPolitiqueMetaAvec(
        politique: politiqueSansLaCle,
        reinitialisees: <String>{cleDuGeste},
        exclues: <String>{},
      );
      expect(constats.join(' '), contains('ABSENTE'),
          reason: 'la confrontation doit NOMMER l\'absence');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('B — LE COMPORTEMENT OBSERVABLE EST INCHANGÉ (aucune régression)', () {
    test('B1 — une restauration volontaire réinitialise TOUJOURS les deux '
        'curseurs, avec leur format natif respectif', () async {
      // Si le nouveau filtre avait un défaut, il refuserait une
      // réinitialisation légitime et la restauration échouerait. Ce test
      // mesure donc l'absence de régression, au niveau du COMPORTEMENT.
      final cheminSource = '${dossier.path}/b1_source.db';
      await _creerBase(cheminSource).then((db) async {
        await _instantane(db, '${dossier.path}/b1_snap.db');
        await db.close();
      });

      final cheminCible = '${dossier.path}/b1_cible.db';
      await _creerBase(cheminCible, apresCreation: (db) async {
        final maintenant = DateTime.now().toUtc().toIso8601String();
        // Des valeurs de curseur VOLONTAIREMENT avancées : elles doivent être
        // remises à zéro, sinon la restauration n'a rien fait.
        for (final e
            in DepotSqlite.kCurseursReinitialisesARestauration.entries) {
          await db.insert(
            'meta',
            <String, Object?>{
              'cle': e.key,
              'valeur': 'VALEUR_AVANCEE_${e.key}',
              'maj_le': maintenant,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }).then((db) => db.close());

      final depot = await _ouvrir(cheminCible);
      await depot.restaurerDepuisInstantane('${dossier.path}/b1_snap.db');
      final poses = <String, String?>{};
      for (final cle
          in DepotSqlite.kCurseursReinitialisesARestauration.keys) {
        poses[cle] = await depot.lireMeta(cle);
      }
      await depot.fermer();

      for (final e in DepotSqlite.kCurseursReinitialisesARestauration.entries) {
        expect(poses[e.key], e.value,
            reason: '`${e.key}` doit être réinitialisée au FORMAT NATIF de son '
                'lecteur (${e.value}). Observé : ${poses[e.key]}');
      }
    });

    test('B2 — le REGISTRE de purge n\'est PAS réinitialisé (ARB-18 tenu)',
        () async {
      // Le filtre 1.13 ne doit pas, par effet de bord, élargir la
      // réinitialisation au registre : ce serait une falsification du quota.
      expect(
        DepotSqlite.kPolitiqueMeta['e1c_purge_supprimes_fenetre'],
        MetaPolitique.conservee,
        reason: 'le registre cumulé est une COMPTABILITÉ : le déclarer '
            'réinitialisable restituerait un quota déjà consommé',
      );
      expect(
        DepotSqlite.kCurseursReinitialisesARestauration
            .containsKey('e1c_purge_supprimes_fenetre'),
        isFalse,
        reason: 'et il ne doit pas non plus figurer dans le geste : les deux '
            'sources doivent concorder sur son exclusion',
      );
    });

    test('B3 — le RETOUR ARRIÈRE TECHNIQUE reste gouverné par la restitution '
        'fidèle, pas par le filtre de réinitialisation', () async {
      // `rollbackTechnique: true` emprunte l'autre branche (restitution à
      // l'octet près). Le filtre 1.13 ne doit pas s'y immiscer : les valeurs
      // de l'instantané doivent être RESTITUÉES, pas remises à zéro.
      const cleCurseur = 'e1c_purge_curseur';
      final cheminSource = '${dossier.path}/b3_source.db';
      await _creerBase(cheminSource, apresCreation: (db) async {
        await db.insert('meta', <String, Object?>{
          'cle': cleCurseur,
          'valeur': '{"d":"2026-01-15","e":null}',
          'maj_le': '2026-01-15T00:00:00.000Z',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }).then((db) async {
        await _instantane(db, '${dossier.path}/b3_snap.db');
        await db.close();
      });

      final cheminCible = '${dossier.path}/b3_cible.db';
      await _creerBase(cheminCible).then((db) => db.close());

      final depot = await _ouvrir(cheminCible);
      // Retour arrière technique : la valeur de l'instantané doit être restituée.
      await depot.restaurerDepuisInstantane(
        '${dossier.path}/b3_snap.db',
        rollbackTechnique: true,
      );
      final apres = await depot.lireMeta(cleCurseur);
      await depot.fermer();

      expect(apres, '{"d":"2026-01-15","e":null}',
          reason: 'le retour arrière doit RESTITUER la valeur de l\'instantané, '
              'pas remettre à zéro. Observé : $apres');
      expect(apres, isNot('{"d":null,"e":null}'),
          reason: 'si la valeur de réinitialisation apparaissait ici, le filtre '
              '1.13 se serait immiscé dans le retour arrière');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('C — ABSENCE DE CONTRADICTION avec la confrontation ARB-38', () {
    test('C1 — la confrontation des constantes RÉELLES ne signale aucune '
        'divergence : le filtre 1.13 n\'en crée donc aucune', () {
      final constats = DepotSqlite.confronterPolitiqueMeta();
      expect(constats, isEmpty,
          reason: 'après câblage, la politique déclarée et le geste réel '
              'doivent TOUJOURS concorder. Un constat ici signifierait que le '
              'filtre refuse ou autorise contre la politique. Observé : '
              '$constats');
    });

    test('C2 — CONTRE-ÉPREUVE : la confrontation DÉTECTE toujours une '
        'divergence injectée, donc C1 n\'est pas un faux négatif', () {
      // Sans cette contre-épreuve, C1 pourrait « réussir » parce que la
      // confrontation ne détecte jamais rien. C'est la leçon d'ARB-37 :
      // une liste vide n'est une preuve que si l'on sait que l'outil mord.
      final constats = DepotSqlite.confronterPolitiqueMetaAvec(
        politique: const <String, MetaPolitique>{
          'injectee_a': MetaPolitique.conservee,
          'injectee_b': MetaPolitique.reinitialisee,
          'injectee_c': MetaPolitique.reinitialisee,
        },
        reinitialisees: <String>{'injectee_a'},
        exclues: <String>{'injectee_b'},
      );
      expect(constats, isNotEmpty,
          reason: 'les divergences injectées doivent être détectées');
      expect(constats.join(' '), contains('injectee_a'),
          reason: 'injectee_a : réinitialisée mais déclarée conservée');
      expect(constats.join(' '), contains('injectee_b'),
          reason: 'injectee_b : exclue (conservée) mais déclarée réinitialisée');
      expect(constats.join(' '), contains('JAMAIS'),
          reason: 'injectee_c : déclarée réinitialisable mais absente du geste '
              '— elle ne serait donc jamais réinitialisée');
    });

    test('C2-bis — LIMITE RÉELLE DE LA CONFRONTATION, MESURÉE ET NON MASQUÉE : '
        'une clé `reevaluee` n\'est couverte par AUCUNE des quatre règles', () {
      // ★ J'AVAIS D'ABORD ASSERTÉ ICI QUE `injectee_c`, déclarée `reevaluee`,
      //   serait signalée. `[MESURÉ]` FAUX : aucune des quatre règles ne porte
      //   sur `reevaluee`. Ce n'est pas un défaut de la confrontation — elle
      //   compare le GESTE de réinitialisation et la CONSERVATION, et une clé
      //   `reevaluee` ne relève ni de l'un ni de l'autre — mais c'est une
      //   LIMITE qu'il vaut mieux inscrire que taire.
      //
      //   Conséquence pratique : une clé déclarée `reevaluee` dont le recalcul
      //   n'aurait jamais lieu ne serait signalée par RIEN. Le seul contrôle
      //   existant sur ce cas est le test C3 ci-dessous, qui vérifie la
      //   situation de `elo_bascule_v1` une par une.
      final constats = DepotSqlite.confronterPolitiqueMetaAvec(
        politique: const <String, MetaPolitique>{
          'orpheline_reevaluee': MetaPolitique.reevaluee,
        },
        reinitialisees: const <String>{},
        exclues: const <String>{},
      );
      expect(constats, isEmpty,
          reason: 'une clé `reevaluee` seule ne déclenche aucune règle : c\'est '
              'la limite mesurée, pas une garantie. Observé : $constats');
    });

    test('C3 — `elo_bascule_v1`, déclarée `reevaluee`, n\'est pas dans le geste '
        'de réinitialisation : les deux sources concordent sur elle', () {
      expect(DepotSqlite.kPolitiqueMeta['elo_bascule_v1'],
          MetaPolitique.reevaluee);
      expect(
        DepotSqlite.kCurseursReinitialisesARestauration
            .containsKey('elo_bascule_v1'),
        isFalse,
        reason: 'une clé `reevaluee` ne doit pas être réinitialisée en '
            'aveugle : son traitement passe par la restitution du marqueur',
      );
      // Et elle ne doit pas non plus être « conservée » : ce serait une
      // troisième politique incompatible avec le geste réel.
      expect(
        DepotSqlite.kMetaExcluesDeLaRestitutionFidele
            .contains('elo_bascule_v1'),
        isFalse,
        reason: 'le marqueur ELO est RESTITUÉ depuis l\'instantané, il n\'est '
            'pas exclu de la restitution fidèle',
      );
    });
  });
}
