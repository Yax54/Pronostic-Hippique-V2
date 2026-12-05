/// Chantier 56 / É4-B4 — AUDIT §10 : PROPRIÉTÉ DES CONNEXIONS ET SÉRIALISATION.
///
/// ★ CE QUE CE FICHIER DÉMONTRE, ET SUR QUELLE MESURE
///
///   Audit §10, verbatim : « `_clePropriete()` renvoie le chemin inchangé
///   malgré son commentaire annonçant une normalisation ; `ouvrir()`/`fermer()`
///   ne sont pas protégés par un verrou commun ; `_chaineTransactions` reste un
///   champ d'instance. […] Test C5 utilise deux bases cibles DIFFÉRENTES, il ne
///   démontre donc pas la sérialisation sur la même cible. »
///
///   Les cas `N1`, `N2` et `N3` ci-dessous ÉCHOUENT sur le code d'avant
///   correction. Ils ne décrivent pas des inquiétudes théoriques : chacun
///   produit un état de propriété FAUX, vérifié par
///   `DepotSqlite.proprietairesPourTest`, qui est la mesure directe du
///   registre de propriété.
///
/// ★ LIMITE ASSUMÉE, ET DITE
///
///   Ce fichier démontre une sérialisation et une propriété INTRA-PROCESSUS.
///   Il n'affirme AUCUNE atomicité entre processus : celle-ci relève du verrou
///   de fichier de SQLite, pas de ce code. Aucun test ne prétend le contraire.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

Future<void> _prendreInstantane(String source, String cible) async {
  final db = await databaseFactoryFfi.openDatabase(source);
  try {
    await db.execute('VACUUM INTO ?', <Object?>[cible]);
  } finally {
    await db.close();
  }
}

/// Insère un cheval minimal — table du PÉRIMÈTRE restauré, donc observable
/// fiable d'une restauration, contrairement à `meta` qui en est exclue.
Future<void> _insererCheval(DepotSqlite depot, String id, String nom) async {
  final m = DateTime.now().toUtc().toIso8601String();
  await depot.executerSqlBrut(
    "INSERT INTO chevaux (id, nom_normalise, nom_affichage, niveau_identite, "
    "cree_le, maj_le) VALUES ('$id', '$nom', '$nom', 'atteste', '$m', '$m')",
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory dossier;

  setUp(() {
    dossier = Directory.systemTemp.createTempSync('e4b4_conc_');
  });

  tearDown(() {
    if (dossier.existsSync()) dossier.deleteSync(recursive: true);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  N1 — DEUX CHEMINS QUI DÉSIGNENT LE MÊME FICHIER
  //  Audit §10 : « `_clePropriete()` renvoie le chemin inchangé malgré son
  //  commentaire annonçant une normalisation. »
  // ══════════════════════════════════════════════════════════════════════

  group('N1 — normalisation de la clé de propriété', () {
    test(
        'N1a — deux écritures du MÊME chemin comptent UN seul détenteur, et '
        'fermer l\'un ne casse pas l\'autre', () async {
      final reel = '${dossier.path}/n1a.db';
      await _creerBaseV4(reel);

      // Le MÊME fichier, désigné de deux façons différentes.
      final variante = '${dossier.path}/./n1a.db';

      final a = DepotSqlite(chemin: reel, fabrique: databaseFactoryFfi);
      final b = DepotSqlite(chemin: variante, fabrique: databaseFactoryFfi);
      await a.ouvrir();
      await b.ouvrir();

      // ★ LE CŒUR DU DÉFAUT : sans normalisation, deux clés distinctes sont
      //   créées pour un seul fichier, donc deux « propriétaires ».
      expect(DepotSqlite.proprietairesPourTest(reel), 2,
          reason: 'un seul fichier ouvert deux fois = deux détenteurs RÉELS ; '
              'c\'est le décompte qui doit être unifié, pas la connexion');

      await a.ecrireMeta('temoin', 'vivant');

      // ★ Fermer l'un ne doit PAS fermer la connexion partagée.
      await a.fermer();

      // Avant correction : `database_closed`, car `a` était cru dernier
      // détenteur de SA clé alors que `b` se sert de la même connexion.
      await b.ecrireMeta('temoin2', 'vivant2');
      final lu = await b.requeteBrute('SELECT cle FROM meta ORDER BY cle');
      final cles = lu.map((e) => '${e['cle']}').toList();
      await b.fermer();

      expect(cles, contains('temoin'),
          reason: 'la connexion devait rester ouverte pour b');
      expect(cles, contains('temoin2'));
    });

    test(
        'N1b — après fermeture du dernier détenteur, le registre revient à '
        'zéro quel que soit le chemin utilisé', () async {
      final reel = '${dossier.path}/n1b.db';
      await _creerBaseV4(reel);
      final variante = '${dossier.path}/sub/../n1b.db';

      final a = DepotSqlite(chemin: reel, fabrique: databaseFactoryFfi);
      await a.ouvrir();
      await a.fermer();
      expect(DepotSqlite.proprietairesPourTest(reel), 0);
      // La même mesure, exprimée par l'autre écriture du chemin.
      expect(DepotSqlite.proprietairesPourTest(variante), 0,
          reason: 'deux écritures du même chemin doivent interroger la MÊME '
              'entrée du registre');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  N2 — OUVERTURE CONCURRENTE / OUVERTURE PENDANT FERMETURE
  //  Audit §10 : « `ouvrir()`/`fermer()` ne sont pas protégés par un verrou
  //  commun. »
  // ══════════════════════════════════════════════════════════════════════

  group('N2 — ouvrir/fermer sérialisés', () {
    test(
        'N2a — deux `ouvrir()` SIMULTANÉS sur la MÊME instance : UN seul '
        'détenteur, pas deux', () async {
      final chemin = '${dossier.path}/n2a.db';
      await _creerBaseV4(chemin);

      final a = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);

      // Les deux appels partent avant que le premier n'ait fini : c'est le
      // cas que le commentaire de `_clePropriete` prétend couvrir.
      await Future.wait(<Future<void>>[a.ouvrir(), a.ouvrir()]);

      // ★ AVANT CORRECTION : 2. Le garde `if (_db != null) return;` est
      //   évalué avant l'attente, donc les deux appels le franchissent et
      //   incrémentent chacun le registre.
      expect(DepotSqlite.proprietairesPourTest(chemin), 1,
          reason: 'une seule instance ouverte = un seul détenteur ; un '
              'décompte de 2 empêcherait la fermeture réelle et fuirait la '
              'connexion');

      await a.fermer();
      expect(DepotSqlite.proprietairesPourTest(chemin), 0,
          reason: 'la connexion doit être réellement fermée au dernier '
              'détenteur — sinon elle fuit');
    });

    test(
        'N2b — `ouvrir()` pendant `fermer()` : aucun état incohérent, la base '
        'reste utilisable', () async {
      final chemin = '${dossier.path}/n2b.db';
      await _creerBaseV4(chemin);

      final a = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await a.ouvrir();
      await a.ecrireMeta('k', 'v1');

      // Ouverture lancée SANS attendre la fermeture.
      final fermeture = a.fermer();
      final ouverture = a.ouvrir();
      await Future.wait(<Future<void>>[fermeture, ouverture]);

      // Quel que soit l'ordre réel, l'instance doit finir dans un état
      // utilisable et le registre doit rester cohérent (0 ou 1, jamais 2).
      expect(DepotSqlite.proprietairesPourTest(chemin), lessThanOrEqualTo(1),
          reason: 'un décompte de 2 pour une seule instance est faux par '
              'construction');

      await a.ecrireMeta('k2', 'v2');
      expect(await a.lireMeta('k2'), 'v2');
      await a.fermer();
      expect(DepotSqlite.proprietairesPourTest(chemin), 0);
    });

    test('N2c — une fermeture répétée ne fait pas passer le registre sous zéro',
        () async {
      final chemin = '${dossier.path}/n2c.db';
      await _creerBaseV4(chemin);

      final a = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await a.ouvrir();
      await a.fermer();
      await a.fermer();
      await a.fermer();

      expect(DepotSqlite.proprietairesPourTest(chemin), 0);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  N3 — DEUX OPÉRATIONS SUR LA MÊME BASE CIBLE
  //  Audit §10 : « le test C5 utilise deux bases cibles DIFFÉRENTES, il ne
  //  démontre donc pas la sérialisation sur la même cible. »
  // ══════════════════════════════════════════════════════════════════════

  group('N3 — sérialisation sur la MÊME base cible', () {
    test(
        'N3a — deux restaurations SIMULTANÉES sur la MÊME base aboutissent '
        'toutes deux, et l\'état final est celui d\'un instantané ENTIER',
        () async {
      // ★ AUDIT §10 (N3a) — L'OBSERVABLE D'ORIGINE ÉTAIT INVALIDE, ET VOICI
      //   POURQUOI, MESURÉ.
      //
      //   La version précédente de ce test lisait `meta['origine']` et
      //   attendait `A` ou `B`. Elle rendait `'courant'` — et l'échec
      //   n'était PAS un défaut de concurrence : `meta` est explicitement
      //   EXCLUE du périmètre de remplacement (É4-B3, `aRemplir =
      //   tablesInstantane.intersection(tablesCourantes).where((t) => t !=
      //   tableMeta)`). Une restauration VOLONTAIRE ne restaure donc jamais
      //   `meta`. L'assertion mesurait une garantie qui n'existe pas.
      //
      //   La mesure de la CAUSE RÉELLE d'un éventuel mélange doit donc porter
      //   sur une TABLE MÉTIER réellement remplacée. `chevaux` est dans le
      //   périmètre, et les deux instantanés ci-dessous portent des
      //   identifiants DISJOINTS : tout entrelacement produirait un ensemble
      //   qui n'est ni {A1,A2} ni {B1}.
      //
      //   ★ DEUX INSTANCES DE DÉPÔT, PAS UNE. La sérialisation par cible est
      //     indexée par le CHEMIN de la cible (`_serialiseParCible`), pas par
      //     l'instance : c'est précisément ce qui la rend valable ici, là où
      //     `_chaineTransactions` — champ d'INSTANCE — ne garantissait rien
      //     entre deux dépôts.
      final chemin = '${dossier.path}/n3a.db';
      final snapA = '${dossier.path}/n3a_a.snap';
      final snapB = '${dossier.path}/n3a_b.snap';

      await _creerBaseV4(chemin);

      // Instantané A : chevaux A1 et A2.
      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await _insererCheval(pre, 'A1', 'alpha');
      await _insererCheval(pre, 'A2', 'alpha-deux');
      await pre.fermer();
      await _prendreInstantane(chemin, snapA);

      // Instantané B : un seul cheval B1, disjoint de A1 et A2.
      final pre2 = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre2.ouvrir();
      await pre2.executerSqlBrut('DELETE FROM chevaux');
      await _insererCheval(pre2, 'B1', 'beta');
      await pre2.fermer();
      await _prendreInstantane(chemin, snapB);

      // État courant : encore autre chose, pour qu'aucun des deux
      // instantanés ne puisse être confondu avec l'état de départ.
      final d1 = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      final d2 = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await d1.ouvrir();
      await d2.ouvrir();
      await d1.executerSqlBrut('DELETE FROM chevaux');
      await _insererCheval(d1, 'C1', 'courant');

      // ★ La cible est IDENTIQUE, les instances sont DISTINCTES : c'est
      //   exactement le cas que C5 ne couvrait pas.
      final resultats = await Future.wait<Object?>(<Future<Object?>>[
        d1
            .restaurerDepuisInstantane(snapA)
            .then<Object?>((_) => 'OK', onError: (Object e) => 'ERREUR: $e'),
        d2
            .restaurerDepuisInstantane(snapB)
            .then<Object?>((_) => 'OK', onError: (Object e) => 'ERREUR: $e'),
      ]);

      final ids = (await d1.requeteBrute('SELECT id FROM chevaux ORDER BY id'))
          .map((r) => '${r['id']}')
          .toList();

      await d1.fermer();
      await d2.fermer();

      // Aucune des deux n'est présentée comme une réussite sans effet réel :
      // chaque issue est soit un succès, soit une erreur NOMMÉE — jamais un
      // succès silencieux sur un état inchangé.
      expect(resultats, everyElement('OK'),
          reason: 'les deux restaurations sont sérialisées, donc toutes deux '
              'aboutissent ; une issue autre qu\'OK serait une erreur nommée');

      // ★ LA PROPRIÉTÉ DÉCISIVE : l'état final est un instantané ENTIER.
      //   {A1,A2} = A a gagné ; {B1} = B a gagné. Tout autre ensemble est un
      //   MÉLANGE, et c'est cela qu'il faut exclure — pas la valeur d'une
      //   clé de protocole.
      expect(
        ids,
        anyOf(equals(<String>['A1', 'A2']), equals(<String>['B1'])),
        reason: 'l\'état final doit être EXACTEMENT l\'un des deux '
            'instantanés ; {A1,A2,B1}, {C1} ou un ensemble partiel '
            'trahiraient un entrelacement. Obtenu : $ids',
      );
    });

    test(
        'N3b — deux LECTURES SIMULTANÉES du MÊME instantané sont '
        'indépendantes : la fermeture de l\'une ne casse pas l\'autre',
        () async {
      // ★ AUDIT §10 (N3b) — CE QUE LA MESURE A ÉTABLI AVANT LA CORRECTION.
      //
      //   `[MESURÉ]` deux `openDatabase` simultanés sur le même fichier
      //   rendent la MÊME poignée (`identical == true`), et `close()` de
      //   l'une casse l'autre (`DatabaseException(error database_closed)`).
      //   Le `finally { source.close(); }` de la restauration fermait donc la
      //   connexion sous les pieds de la seconde, à `:3675`.
      //
      //   `[MESURÉ]` (sonde de réouverture) : après `close()`, une nouvelle
      //   `openDatabase` rend une poignée NEUVE et utilisable — la
      //   réouverture ne répare donc pas l'appelant déjà cassé.
      //
      //   La correction est un partage COMPTÉ (`_ouvrirInstantanePartage` /
      //   `_fermerInstantanePartage`) : la connexion n'est fermée qu'au
      //   dernier partant. Ce test mesure les deux faces de cette correction :
      //   aucune exception, et le registre de partage revient à zéro.
      final chemin = '${dossier.path}/n3b.db';
      final snap = '${dossier.path}/n3b.snap';
      await _creerBaseV4(chemin);
      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await _insererCheval(pre, 'L1', 'lecture');
      await pre.fermer();
      await _prendreInstantane(chemin, snap);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      final resultats = await Future.wait<Object?>(<Future<Object?>>[
        depot
            .restaurerDepuisInstantane(snap)
            .then<Object?>((_) => 'OK', onError: (Object e) => 'ERREUR: $e'),
        depot
            .restaurerDepuisInstantane(snap)
            .then<Object?>((_) => 'OK', onError: (Object e) => 'ERREUR: $e'),
      ]);

      // ★ AUCUNE exception : c'est la régression précise que N3b mesurait.
      expect(resultats, everyElement('OK'),
          reason: 'deux lectures du même instantané ne doivent pas se fermer '
              'mutuellement ; obtenu : $resultats');

      final ids =
          (await depot.requeteBrute('SELECT id FROM chevaux ORDER BY id'))
              .map((r) => '${r['id']}')
              .toList();
      expect(ids, <String>['L1']);

      // ★ Le registre de partage est revenu à zéro : aucune fuite de
      //   connexion, et aucune entrée fantôme laissée derrière.
      expect(DepotSqlite.partsInstantanePourTest(snap), 0,
          reason: 'les deux parts doivent être rendues ; un reste > 0 '
              'signifierait une connexion fuitée');

      // ★ Le registre de PROPRIÉTÉ du dépôt reste, lui, à zéro : une
      //   connexion d'instantané n'est pas une propriété du dépôt (contrat C4).
      expect(DepotSqlite.proprietairesPourTest(snap), 0,
          reason: 'les connexions de lecture sur un instantané ne sont pas des '
              'propriétés du dépôt');
      await depot.fermer();
    });

    test(
        'N3c — capture ET restauration concurrentes : la capture produit un '
        'conteneur lisible, la restauration aboutit', () async {
      final chemin = '${dossier.path}/n3c.db';
      final snap = '${dossier.path}/n3c.snap';
      await _creerBaseV4(chemin);
      final pre = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await pre.ouvrir();
      await pre.ecrireMeta('etat', 'initial');
      await pre.fermer();
      await _prendreInstantane(chemin, snap);

      final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      // Une capture (VACUUM INTO) pendant qu'une restauration écrit : les deux
      // passent par le MÊME exécuteur sérialisé.
      final capture = depot.instantaneVers('${dossier.path}/n3c_capture.db');
      final restauration = depot.restaurerDepuisInstantane(snap);
      final resultats = await Future.wait(<Future<Object?>>[
        capture,
        restauration,
      ]);

      final captureOk = resultats.first is Map;
      expect(captureOk, isTrue,
          reason: 'la capture doit produire un inventaire, pas échouer');

      // La capture est un fichier SQLite réellement ouvrable.
      final db = await databaseFactoryFfi.openDatabase(
        '${dossier.path}/n3c_capture.db',
        options: OpenDatabaseOptions(readOnly: true),
      );
      final integrite = await db.rawQuery('PRAGMA integrity_check');
      await db.close();
      expect('${integrite.first.values.first}'.toLowerCase(), contains('ok'));

      await depot.fermer();
    });

    test(
        'N3d — la sérialisation est PAR CIBLE : deux opérations sur la même '
        'cible ne se chevauchent JAMAIS, deux cibles distinctes SI', () async {
      // ★ AUDIT §10 (N3a) — POURQUOI CE TEST EXISTE, ET CE QU'IL A FALLU
      //   RECONNAÎTRE.
      //
      //   N3a observe l'EFFET (absence de mélange). Contre-épreuve exécutée :
      //   en neutralisant `_serialiseParCible` en simple passe-plat, N3a RESTE
      //   VERTE — parce que le `transaction()` interne de sqflite sérialise
      //   déjà deux écritures sur la même poignée. L'effet observé n'est donc
      //   pas imputable à ce code, et un test qui s'en contenterait laisserait
      //   croire à une garantie qui viendrait d'un paquet tiers.
      //
      //   Ce test mesure le MÉCANISME : les actions s'exécutent-elles
      //   réellement l'une après l'autre sur la même cible, et réellement en
      //   parallèle sur des cibles distinctes ? Deux assertions, donc, et la
      //   seconde est ce qui interdit une sérialisation GLOBALE déguisée.
      final cibleA = '${dossier.path}/n3d_a.db';
      final cibleB = '${dossier.path}/n3d_b.db';

      final journal = <String>[];
      final simultaneMax = <String, int>{};
      var enCours = 0;
      var enCoursMax = 0;

      Future<void> travail(String cible, String nom) async {
        journal.add('debut:$nom');
        enCours++;
        if (enCours > enCoursMax) enCoursMax = enCours;
        simultaneMax[cible] = (simultaneMax[cible] ?? 0) + 1;
        // Une attente réelle : sans sérialisation, les deux actions se
        // chevauchent forcément.
        await Future<void>.delayed(const Duration(milliseconds: 120));
        journal.add('fin:$nom');
        enCours--;
      }

      // MÊME cible, deux écritures différentes du chemin (donc deux clés
      // BRUTES différentes, une seule clé NORMALISÉE) : c'est la
      // normalisation qui est ici mise à l'épreuve.
      await Future.wait(<Future<void>>[
        DepotSqlite.serialiserPourTest(cibleA, () => travail(cibleA, 'a1')),
        DepotSqlite.serialiserPourTest(
            '${dossier.path}/./n3d_a.db', () => travail(cibleA, 'a2')),
      ]);

      // ★ PREUVE 1 : sur la MÊME cible, aucun chevauchement. L'ordre
      //   début/fin est strictement emboîté.
      expect(journal, <String>['debut:a1', 'fin:a1', 'debut:a2', 'fin:a2'],
          reason: 'deux opérations sur la même cible doivent être '
              'SÉRIALISÉES ; un ordre entrelacé (debut:a1, debut:a2, …) '
              'prouverait l\'absence de sérialisation. Obtenu : $journal');

      // ★ PREUVE 2 : la sérialisation est bien PAR CIBLE, pas globale. Deux
      //   cibles distinctes DOIVENT se chevaucher : une sérialisation globale
      //   passerait aussi la preuve 1, donc ne pas mesurer ceci laisserait
      //   une correction excessive indiscernable d'une correction juste.
      journal.clear();
      enCours = 0;
      enCoursMax = 0;
      await Future.wait(<Future<void>>[
        DepotSqlite.serialiserPourTest(cibleA, () => travail(cibleA, 'a3')),
        DepotSqlite.serialiserPourTest(cibleB, () => travail(cibleB, 'b3')),
      ]);

      expect(enCoursMax, 2,
          reason: 'deux cibles DIFFÉRENTES doivent pouvoir progresser en '
              'parallèle ; un maximum de 1 signifierait une sérialisation '
              'globale, donc un blocage inutile de tout le dépôt');

      // Et les deux sont bien allées au bout, sans se bloquer mutuellement.
      expect(journal.toSet(),
          <String>{'debut:a3', 'fin:a3', 'debut:b3', 'fin:b3'});
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  N4 — LE REGISTRE DE PARTAGE DES INSTANTANÉS A SON PROPRE VERROU
  // ══════════════════════════════════════════════════════════════════════════
  //
  //  Ce groupe répond à une objection PRÉCISE, et elle était fondée :
  //  `_serialiseParCible` est indexé par la base CIBLE. Deux restaurations
  //  visant deux bases DIFFÉRENTES depuis le MÊME instantané franchissent
  //  donc DEUX verrous distincts et se retrouvent simultanément dans le
  //  registre de partage.
  //
  //  `[MESURÉ]` avant correction, 8 ouvertures lancées sans attendre entre
  //  elles : le registre comptait 1 part pour 8 appelants, et la première
  //  fermeture fermait réellement la poignée. Après correction : 8 parts.
  //
  //  HONNÊTETÉ SUR LA DISCRIMINATION : seul N4b échoue quand
  //  `_sousVerrouInstantane` est neutralisé. N4a, N4c et N4d passent dans les
  //  deux états — ils documentent le comportement attendu, ils ne prouvent
  //  pas la correction. C'est N4b, et lui seul, qui constitue la
  //  contre-épreuve.
  group('N4 — registre de partage des instantanés : verrou par instantané', () {
    test(
        'N4a — deux CIBLES DIFFÉRENTES, un MÊME instantané : les deux parts '
        'sont comptées, aucune fermeture prématurée', () async {
      final cible1 = '${dossier.path}/n4a_1.db';
      final cible2 = '${dossier.path}/n4a_2.db';
      final snap = '${dossier.path}/n4a.snap';
      await _creerBaseV4(cible1);
      await _creerBaseV4(cible2);
      await _prendreInstantane(cible1, snap);

      // ★ Les deux verrous de CIBLE sont DIFFÉRENTS : c'est tout l'enjeu.
      final d1 = DepotSqlite(chemin: cible1, fabrique: databaseFactoryFfi);
      final d2 = DepotSqlite(chemin: cible2, fabrique: databaseFactoryFfi);
      await d1.ouvrir();
      await d2.ouvrir();

      final resultats = await Future.wait<Object?>(<Future<Object?>>[
        d1
            .restaurerDepuisInstantane(snap)
            .then<Object?>((_) => 'OK', onError: (Object e) => 'ERREUR: $e'),
        d2
            .restaurerDepuisInstantane(snap)
            .then<Object?>((_) => 'OK', onError: (Object e) => 'ERREUR: $e'),
      ]);

      expect(resultats, everyElement('OK'),
          reason: 'les deux restaurations portent sur des cibles distinctes et '
              'doivent aboutir ; obtenu : $resultats');
      expect(DepotSqlite.partsInstantanePourTest(snap), 0,
          reason: 'les deux parts doivent être rendues — un reste > 0 '
              'signifierait une fuite de connexion');

      await d1.fermer();
      await d2.fermer();
    });

    test(
        'N4b — HUIT ouvertures SIMULTANÉES du même instantané : huit parts '
        'comptées, UNE seule instance, et retour à zéro', () async {
      final base = '${dossier.path}/n4b.db';
      final snap = '${dossier.path}/n4b.snap';
      await _creerBaseV4(base);
      await _prendreInstantane(base, snap);

      // Lancées SANS attendre : toutes lisent le registre avant que la
      // première n'ait fini d'ouvrir. C'est la fenêtre mesurée.
      final handles = await Future.wait<Database>(<Future<Database>>[
        for (var i = 0; i < 8; i++) DepotSqlite.ouvrirInstantanePourTest(snap),
      ]);

      expect(DepotSqlite.partsInstantanePourTest(snap), 8,
          reason: 'sans verrou par instantané, le registre n\'en comptait '
              'QU\'UN : sept parts perdues, donc sept appelants qui se '
              'croient détenteurs d\'une poignée déjà refermée');
      expect(
        handles.map((h) => identityHashCode(h)).toSet().length,
        1,
        reason: 'sqflite déduplique : une seule poignée réelle pour le même '
            'fichier — c\'est précisément pourquoi le comptage doit être '
            'exact, une fermeture les affecte tous',
      );

      for (var i = 0; i < 8; i++) {
        await DepotSqlite.fermerInstantanePourTest(snap);
      }
      expect(DepotSqlite.partsInstantanePourTest(snap), 0,
          reason: 'les huit parts rendues ferment réellement la connexion');

      // ★ La poignée est bien refermée : toute lecture échoue désormais.
      await expectLater(
        () => handles.first.rawQuery('PRAGMA user_version'),
        throwsA(anything),
        reason: 'au dernier partant, la connexion est réellement fermée',
      );
    });

    test(
        'N4c — ouverture et fermeture SIMULTANÉES du même instantané : le '
        'registre ne descend jamais sous zéro et reste cohérent', () async {
      final base = '${dossier.path}/n4c.db';
      final snap = '${dossier.path}/n4c.snap';
      await _creerBaseV4(base);
      await _prendreInstantane(base, snap);

      // Deux parts établies…
      await DepotSqlite.ouvrirInstantanePourTest(snap);
      await DepotSqlite.ouvrirInstantanePourTest(snap);
      expect(DepotSqlite.partsInstantanePourTest(snap), 2);

      // …puis une fermeture ET deux ouvertures entrelacées, sans attente.
      await Future.wait<Object?>(<Future<Object?>>[
        DepotSqlite.fermerInstantanePourTest(snap),
        DepotSqlite.ouvrirInstantanePourTest(snap),
        DepotSqlite.ouvrirInstantanePourTest(snap),
      ]);

      // Quel que soit l'ordre réel, le registre doit être EXACTEMENT le
      // résultat d'un décompte correct : 2 - 1 + 2 = 3.
      expect(DepotSqlite.partsInstantanePourTest(snap), 3,
          reason: 'l\'ordre des opérations peut varier, jamais le SOLDE : '
              '2 parts, une rendue, deux prises = 3');

      for (var i = 0; i < 3; i++) {
        await DepotSqlite.fermerInstantanePourTest(snap);
      }
      expect(DepotSqlite.partsInstantanePourTest(snap), 0);

      // Une fermeture de trop ne doit pas faire passer sous zéro.
      await DepotSqlite.fermerInstantanePourTest(snap);
      expect(DepotSqlite.partsInstantanePourTest(snap), 0);
    });

    test(
        'N4d — une connexion d\'instantané en LECTURE SEULE ne peut pas '
        'écrire, et ne partage pas la poignée de la base locale', () async {
      final base = '${dossier.path}/n4d.db';
      final snap = '${dossier.path}/n4d.snap';
      await _creerBaseV4(base);
      await _prendreInstantane(base, snap);

      final depot = DepotSqlite(chemin: base, fabrique: databaseFactoryFfi);
      await depot.ouvrir();

      final lecture = await DepotSqlite.ouvrirInstantanePourTest(snap);

      // ★ ISOLATION : l'instantané et la base locale sont deux FICHIERS, donc
      //   deux poignées réellement distinctes.
      expect(identical(lecture, depot.poigneePourTest), isFalse,
          reason: 'l\'instantané ne doit JAMAIS partager la poignée de la '
              'base locale — sinon le `readOnly` serait ignoré, ce qui a été '
              'mesuré sur un même chemin');

      // ★ LECTURE SEULE EFFECTIVE : l'écriture est refusée par SQLite.
      //   ⚠️ LIMITE MESURÉE ET DITE : `readOnly` est IGNORÉ quand le chemin
      //   est DÉJÀ ouvert en écriture (sonde). L'isolation ne vient donc pas
      //   du drapeau, mais du fait que ce sont deux fichiers distincts.
      await expectLater(
        () => lecture.insert('meta', <String, Object?>{
          'cle': 'intrusion',
          'valeur': 'x',
          'maj_le': DateTime.now().toUtc().toIso8601String(),
        }),
        throwsA(anything),
        reason: 'une connexion de lecture sur un instantané ne doit pas écrire',
      );

      await DepotSqlite.fermerInstantanePourTest(snap);
      await depot.fermer();
    });

    test(
        'N4e — deux RESTAURATIONS CONCURRENTES, deux CIBLES DIFFÉRENTES, un '
        'MÊME instantané : le registre atteint RÉELLEMENT deux parts '
        'simultanées', () async {
      // ★ C'EST LE SCÉNARIO EXACT SOULEVÉ, ET IL FALLAIT LE MESURER PLUTÔT QUE
      //   LE SUPPOSER.
      //
      //   N4a prouve que les deux restaurations ABOUTISSENT, mais il passait
      //   AUSSI avec `_sousVerrouInstantane` neutralisé. Il ne démontrait donc
      //   pas que le chevauchement a lieu — une restauration peut très bien
      //   ouvrir, lire et fermer son instantané avant que l'autre ne commence.
      //
      //   `[MESURÉ]` avec la correction : pic de parts = 2. Le chevauchement
      //   est RÉEL, et c'est bien parce que `_serialiseParCible` est indexé par
      //   la CIBLE (deux cibles ⇒ deux verrous distincts) que rien en amont ne
      //   l'empêche. Ce test rend le scénario impossible à nier.
      final cible1 = '${dossier.path}/n4e_1.db';
      final cible2 = '${dossier.path}/n4e_2.db';
      final snap = '${dossier.path}/n4e.snap';
      await _creerBaseV4(cible1);
      await _creerBaseV4(cible2);
      await _prendreInstantane(cible1, snap);

      final d1 = DepotSqlite(chemin: cible1, fabrique: databaseFactoryFfi);
      final d2 = DepotSqlite(chemin: cible2, fabrique: databaseFactoryFfi);
      await d1.ouvrir();
      await d2.ouvrir();

      var pic = 0;
      var termine = false;
      var tours = 0;
      Future<void> echantillonner() async {
        // ⚠️ Borné : si le pic n'est jamais atteint, on ne doit pas boucler
        //    sans fin et faire expirer le test — l'échec doit être un ÉCHEC de
        //    mesure, pas un gel du harnais.
        while (!termine && tours < 2000000) {
          tours++;
          final parts = DepotSqlite.partsInstantanePourTest(snap);
          if (parts > pic) pic = parts;
          await Future<void>.delayed(Duration.zero);
        }
      }

      final sonde = echantillonner();
      final resultats = await Future.wait<Object?>(<Future<Object?>>[
        d1
            .restaurerDepuisInstantane(snap)
            .then<Object?>((_) => 'OK', onError: (Object e) => 'ERREUR: $e'),
        d2
            .restaurerDepuisInstantane(snap)
            .then<Object?>((_) => 'OK', onError: (Object e) => 'ERREUR: $e'),
      ]);
      termine = true;
      await sonde;

      expect(resultats, everyElement('OK'));
      expect(pic, greaterThanOrEqualTo(2),
          reason: 'deux restaurations concurrentes sur deux cibles distinctes '
              'doivent se retrouver SIMULTANÉMENT dans le registre de partage '
              '— c\'est précisément ce que le verrou par cible ne couvre pas ; '
              'pic observé : $pic');
      expect(DepotSqlite.partsInstantanePourTest(snap), 0,
          reason: 'après coup, aucune part ne doit rester');

      await d1.fermer();
      await d2.fermer();
    });

    test(
        'N4f — isolation RÉELLE limitée à des fichiers distincts : `readOnly` '
        'est ignoré sur un même chemin déjà ouvert en écriture', () async {
      // ★ CE TEST FIXE LA LIMITE AU LIEU DE LA CACHER.
      //
      //   `[MESURÉ]` : quand le MÊME chemin est déjà ouvert en écriture,
      //   `openDatabase(..., readOnly: true)` rend la poignée EXISTANTE et le
      //   drapeau est sans effet — une écriture passe. C'est exactement
      //   pourquoi la conception ne réutilise JAMAIS le chemin de la base
      //   locale comme instantané partagé, et pourquoi la restauration
      //   travaille sur une copie.
      final base = '${dossier.path}/n4f.db';
      await _creerBaseV4(base);

      final ecriture =
          await databaseFactoryFfi.openDatabase(base);
      final soitDisantLecture = await databaseFactoryFfi.openDatabase(
        base,
        options: OpenDatabaseOptions(readOnly: true),
      );

      expect(identical(ecriture, soitDisantLecture), isTrue,
          reason: 'sqflite déduplique par chemin : le drapeau ne crée pas une '
              'seconde connexion');

      await soitDisantLecture.insert('meta', <String, Object?>{
        'cle': 'intrusion',
        'valeur': 'acceptee',
        'maj_le': DateTime.now().toUtc().toIso8601String(),
      });

      final lu = await ecriture.query('meta',
          where: 'cle = ?', whereArgs: <Object?>['intrusion']);
      expect(lu, hasLength(1),
          reason: 'l\'écriture est passée par la connexion dite « en lecture '
              'seule » : le drapeau est IGNORÉ, la limite est donc réelle et '
              'elle est inscrite ici');

      await soitDisantLecture.close();
    });
  });
}
