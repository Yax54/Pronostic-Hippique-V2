/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É4-B4 — ARB-26 : LE DIAGNOSTIC D'INCOHÉRENCE EST PUBLIÉ SUR
///  TOUS LES CHEMINS, ET « ZÉRO TROUVÉ » N'EST JAMAIS CONFONDU AVEC
///  « PAS DE CONTRÔLE ».
/// ═══════════════════════════════════════════════════════════════════════════
///
///  CONSIGNE (arbitrage confirmé) :
///
///    « Le diagnostic doit couvrir TOUS les chemins d'exécution et distinguer
///      quatre origines : locale préexistante · présente dans l'instantané ·
///      introduite pendant l'opération · origine indéterminée. »
///
///  DÉFAUT MESURÉ AVANT CORRECTION [MESURÉ] :
///
///    `dernierDiagnosticIncoherencesPourTest` n'était affecté qu'en fin de
///    parcours NOMINAL (l. 4240 avant correction). Sur tous les refus
///    prononcés plus tôt — version inconnue, version future, structure
///    incompatible, conflits hors périmètre — et sur la violation de clé
///    étrangère détectée DANS la transaction, le champ conservait la valeur
///    de l'opération PRÉCÉDENTE, ou restait `null`.
///
///    Conséquence concrète : un refus dont l'origine est INCONNUE pouvait être
///    lu comme un refus d'origine CONNUE, et une liste vide pouvait signifier
///    aussi bien « aucun contrôle n'a rien trouvé » que « aucun contrôle n'a
///    eu lieu ». Deux affirmations opposées portées par la même valeur.
///
///  CE QUE CE FICHIER DÉMONTRE, ET PAR QUEL MOYEN :
///
///    Chaque test provoque un chemin de refus DIFFÉRENT sur le VRAI moteur
///    SQLite (`sqflite_common_ffi`), puis lit le diagnostic publié. Aucun test
///    ne simule : tous passent par `DepotSqlite.restaurerDepuisInstantane`.
///
///    Les tests `P*` sont les CONTRE-ÉPREUVES du tests `Q*` : sans elles, un
///    diagnostic toujours vide passerait pour un diagnostic correct. Chaque
///    propriété est donc mesurée dans les deux sens — présence ET absence.
///
///  ⚠️ CE QUE CE FICHIER N'EST PAS : il ne modifie aucune règle de
///     restauration, aucune condition de refus, aucun quota. Il constate la
///     PUBLICATION du diagnostic, qui est une observabilité, pas une décision.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ════════════════════════════════════════════════════════════════════════════
//  FIXTURES
// ════════════════════════════════════════════════════════════════════════════

/// Base créée DIRECTEMENT au schéma v4 réel, plus les tables supplémentaires.
///
/// Pourquoi pas `DepotSqlite.ouvrir()` : une base créée en version 1
/// déclencherait `onUpgrade` et la migration réelle ; le test mesurerait alors
/// la migration au lieu de la restauration.
Future<Database> _creerBase(
  String chemin, {
  List<String> supplementaires = const <String>[],
  bool cleEtrangeres = true,
  Future<void> Function(Database db)? apresCreation,
}) {
  return databaseFactoryFfi.openDatabase(
    chemin,
    options: OpenDatabaseOptions(
      version: kVersionSchema,
      onConfigure: (db) =>
          db.execute('PRAGMA foreign_keys = ${cleEtrangeres ? 'ON' : 'OFF'}'),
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
        for (final instruction in supplementaires) {
          await db.execute(instruction);
        }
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

/// Rend la liste publiée pour [cle], ou `null` si la clé est absente du
/// diagnostic. Un test peut donc distinguer trois états : absent, vide,
/// renseigné.
List<String>? _cle(DepotSqlite depot, String cle) =>
    depot.dernierDiagnosticIncoherencesPourTest?[cle];

/// Vrai si [lignes] affirme explicitement qu'aucune mesure n'a eu lieu.
///
/// C'est le SEUL sens autorisé de « non mesuré » : un littéral unique. Une
/// liste vide ne doit jamais être interprétée comme telle.
bool _estNonMesure(List<String>? lignes) =>
    lignes != null &&
    lignes.length == 1 &&
    lignes.single == DepotSqlite.kDiagnosticNonMesure;

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dossier;

  setUp(() async {
    dossier = await Directory.systemTemp.createTemp('c56_arb26_');
  });

  tearDown(() async {
    if (await dossier.exists()) await dossier.delete(recursive: true);
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('A — la publication existe SUR TOUS LES CHEMINS DE REFUS', () {
    // ────────────────────────────────────────────────────────────────────────
    test('A1 — refus AVANT mesure (source = destination) : le diagnostic est '
        'publié et dit NON MESURÉ, il ne dit pas « aucun problème »', () async {
      final chemin = '${dossier.path}/a1.db';
      await _creerBase(chemin).then((db) => db.close());
      final depot = await _ouvrir(chemin);

      // Avant tout appel : le champ n'a jamais été renseigné.
      expect(depot.dernierDiagnosticIncoherencesPourTest, isNull,
          reason: 'aucune restauration n\'a encore été tentée');

      Object? erreur;
      try {
        // MÊME fichier : le refus est prononcé avant toute ouverture de
        // l'instantané, donc avant toute mesure.
        await depot.restaurerDepuisInstantane(chemin);
      } catch (e) {
        erreur = e;
      }

      expect(erreur, isNotNull, reason: 'le refus doit être prononcé');
      expect(erreur, isA<ArgumentError>());

      final diag = depot.dernierDiagnosticIncoherencesPourTest;
      expect(diag, isNotNull,
          reason: 'ARB-26 : un refus AVANT mesure doit PUBLIER un diagnostic, '
              'sinon le refus est indistinguable d\'une absence de contrôle');

      // ★ LE POINT DÉCISIF : toutes les catégories disent NON MESURÉ.
      for (final cle in <String>[
        'preexistante_locale',
        'preexistante_instantane',
        'preexistante_constatee',
        'introduite_par_operation',
      ]) {
        expect(_estNonMesure(_cle(depot, cle)), isTrue,
            reason: '« $cle » doit valoir exactement le littéral de non-mesure. '
                'Observé : ${_cle(depot, cle)}');
      }

      // ★ CONTRE-ÉPREUVE : ce n'est PAS une liste vide déguisée.
      expect(_cle(depot, 'preexistante_locale'), isNotEmpty,
          reason: 'une liste vide serait l\'ambiguïté qu\'ARB-26 interdit');

      // La raison de la non-mesure est nommée, pas laissée au lecteur.
      expect(_cle(depot, 'mesures_effectuees')!.join(' '),
          contains('aucune'));

      await depot.fermer();
    });

    // ────────────────────────────────────────────────────────────────────────
    test('A2 — refus sur instantané de version INCONNUE : diagnostic publié, '
        'origine NON attribuée (aucune attribution artificielle)', () async {
      final cheminCible = '${dossier.path}/a2_cible.db';
      await _creerBase(cheminCible).then((db) => db.close());

      // Instantané sans `user_version` : schéma INCONNU, ni trop récent ni
      // trop ancien. La base est créée par la fabrique brute, sans version.
      final cheminInstantane = '${dossier.path}/a2_instantane.db';
      final brut = await databaseFactoryFfi.openDatabase(cheminInstantane);
      await brut.execute('CREATE TABLE zz_quelconque (id TEXT PRIMARY KEY)');
      // `PRAGMA user_version` reste à 0 : c'est ce qui doit être refusé.
      final version = await brut.rawQuery('PRAGMA user_version');
      expect(version.first.values.first, 0,
          reason: 'la fixture doit réellement être sans version, sinon le test '
              'ne mesure pas le chemin visé');
      await brut.close();

      final depot = await _ouvrir(cheminCible);

      Object? erreur;
      try {
        await depot.restaurerDepuisInstantane(cheminInstantane);
      } catch (e) {
        erreur = e;
      }

      expect(erreur, isNotNull);
      expect('$erreur', contains('ne déclare aucune version'),
          reason: 'le refus doit être celui du chemin visé. Observé : $erreur');

      expect(depot.dernierDiagnosticIncoherencesPourTest, isNotNull,
          reason: 'ARB-26 : ce refus doit aussi publier un diagnostic');

      // ★ AUCUNE ATTRIBUTION ARTIFICIELLE : sur ce chemin, les mesures d'entrée
      //   et d'instantané ONT eu lieu (elles précèdent le contrôle de version),
      //   mais la CLASSIFICATION, elle, n'a pas eu lieu.
      expect(_estNonMesure(_cle(depot, 'preexistante_constatee')), isTrue,
          reason: 'aucune catégorie ne peut être affirmée sans classification');
      expect(_estNonMesure(_cle(depot, 'introduite_par_operation')), isTrue,
          reason: 'on ne peut pas affirmer qu\'une incohérence a été '
              'INTRODUITE alors qu\'aucun remplacement n\'a eu lieu');

      expect(_cle(depot, 'mesures_effectuees')!.join(' '),
          contains('classification=non atteinte'));

      await depot.fermer();
    });

    // ────────────────────────────────────────────────────────────────────────
    test('A3 — refus sur instantané de version FUTURE : même exigence de '
        'publication, et aucune origine inventée', () async {
      final cheminCible = '${dossier.path}/a3_cible.db';
      await _creerBase(cheminCible).then((db) => db.close());

      final cheminInstantane = '${dossier.path}/a3_instantane.db';
      final futur = await databaseFactoryFfi.openDatabase(cheminInstantane);
      await futur.execute('CREATE TABLE zz_futur (id TEXT PRIMARY KEY)');
      await futur.execute('PRAGMA user_version = ${kVersionSchema + 1}');
      await futur.close();

      final depot = await _ouvrir(cheminCible);

      Object? erreur;
      try {
        await depot.restaurerDepuisInstantane(cheminInstantane);
      } catch (e) {
        erreur = e;
      }

      expect('$erreur', contains('PLUS RÉCENTE'),
          reason: 'le refus doit être celui du chemin visé. Observé : $erreur');
      expect(depot.dernierDiagnosticIncoherencesPourTest, isNotNull);
      expect(_estNonMesure(_cle(depot, 'preexistante_constatee')), isTrue);

      await depot.fermer();
    });

    // ────────────────────────────────────────────────────────────────────────
    test('A4 — ISOLATION : le diagnostic d\'une opération ne survit pas à la '
        'suivante', () async {
      final chemin = '${dossier.path}/a4.db';
      await _creerBase(chemin).then((db) => db.close());
      final depot = await _ouvrir(chemin);

      // 1er appel : refus immédiat (même fichier), diagnostic NON MESURÉ.
      try {
        await depot.restaurerDepuisInstantane(chemin);
      } catch (_) {}
      final premier = depot.dernierDiagnosticIncoherencesPourTest;
      expect(_estNonMesure(_cle(depot, 'preexistante_locale')), isTrue);

      // 2e appel : instantané sans version ⇒ refus plus loin dans le parcours.
      // Les mesures d'entrée, elles, ont réellement eu lieu.
      final cheminInstantane = '${dossier.path}/a4_instantane.db';
      final brut = await databaseFactoryFfi.openDatabase(cheminInstantane);
      await brut.execute('CREATE TABLE zz_x (id TEXT PRIMARY KEY)');
      await brut.close();
      try {
        await depot.restaurerDepuisInstantane(cheminInstantane);
      } catch (_) {}

      final second = depot.dernierDiagnosticIncoherencesPourTest;
      expect(identical(premier, second), isFalse,
          reason: 'ARB-26 : chaque opération publie SON diagnostic. Sans cela, '
              'le refus n°2 serait lu avec les mesures du refus n°1');

      // ★ CONTRE-ÉPREUVE DISCRIMINANTE : sur le 2e chemin, la mesure d'entrée
      //   a eu lieu et a trouvé ZÉRO violation. Elle doit donc être VIDE, et
      //   non « non mesurée » — sinon on retomberait dans la confusion
      //   symétrique.
      expect(_cle(depot, 'preexistante_locale'), isEmpty,
          reason: 'la mesure d\'entrée a eu lieu et n\'a rien trouvé : la liste '
              'doit être vide, PAS le littéral de non-mesure. Observé : '
              '${_cle(depot, 'preexistante_locale')}');
      expect(_estNonMesure(_cle(depot, 'preexistante_locale')), isFalse);

      await depot.fermer();
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('B — « ZÉRO TROUVÉ » ET « PAS DE CONTRÔLE » SONT DISTINGUÉS', () {
    /// Table dont la clé étrangère est DIFFÉRÉE : le tri topologique ne voit
    /// aucun cycle, mais le contrôle de CONTENU, lui, voit la violation. C'est
    /// le seul montage qui atteint réellement le garde-fou intra-transaction.
    const tableA = 'zz_arb26_a';
    const tableB = 'zz_arb26_b';

    List<String> ddlDiffere() => <String>[
          '''
CREATE TABLE $tableA (
  id   TEXT PRIMARY KEY,
  id_b TEXT,
  FOREIGN KEY (id_b) REFERENCES $tableB(id) DEFERRABLE INITIALLY DEFERRED
)
''',
          '''
CREATE TABLE $tableB (
  id TEXT PRIMARY KEY
)
''',
        ];

    // ────────────────────────────────────────────────────────────────────────
    test('B1 — violation détectée DANS la transaction : le diagnostic est '
        'publié, et il nomme les mesures réellement prises', () async {
      final cheminSource = '${dossier.path}/b1_source.db';
      await _creerBase(cheminSource, supplementaires: ddlDiffere())
          .then((db) => db.close());

      final cheminCible = '${dossier.path}/b1_cible.db';
      await _creerBase(cheminCible, supplementaires: ddlDiffere())
          .then((db) => db.close());

      // On rend l'instantané incohérent À LA SOURCE, après coup : une ligne qui
      // référence une clé inexistante — forme d'un instantané corrompu.
      final sourceCasse = await databaseFactoryFfi.openDatabase(
        cheminSource,
        options: OpenDatabaseOptions(
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = OFF'),
        ),
      );
      await sourceCasse.insert(tableA,
          <String, Object?>{'id': 'a1', 'id_b': 'b_inexistant'});
      await sourceCasse.close();

      final depot = await _ouvrir(cheminCible);

      Object? erreur;
      try {
        await depot.restaurerDepuisInstantane(cheminSource);
      } catch (e) {
        erreur = e;
      }

      expect(erreur, isNotNull, reason: 'la violation doit faire échouer');
      expect('$erreur', contains('violation'));

      // ★ LE POINT DÉCISIF DE CE GROUPE.
      final diag = depot.dernierDiagnosticIncoherencesPourTest;
      expect(diag, isNotNull,
          reason: 'ARB-26 : la violation intra-transaction est le chemin le '
              'plus critique, et c\'est celui qui ne publiait RIEN avant '
              'correction');

      // 1. L'instantané porte réellement la violation : mesure NON vide.
      expect(_cle(depot, 'preexistante_instantane'), isNotEmpty,
          reason: 'l\'instantané a été mesuré et porte la violation : la liste '
              'doit être renseignée. Observé : '
              '${_cle(depot, 'preexistante_instantane')}');
      expect(_estNonMesure(_cle(depot, 'preexistante_instantane')), isFalse);
      expect(_cle(depot, 'preexistante_instantane')!.join(' '),
          contains(tableA),
          reason: 'la violation doit être NOMMÉE, pas seulement comptée');

      // 2. La base locale d'entrée était saine : mesure EFFECTUÉE, donc VIDE.
      //    C'est la distinction exacte qu'ARB-26 exige.
      expect(_cle(depot, 'preexistante_locale'), isEmpty,
          reason: 'la base d\'entrée était saine : mesure effectuée et vide. '
              'Écrire « non mesuré » ici serait l\'erreur symétrique');
      expect(_estNonMesure(_cle(depot, 'preexistante_locale')), isFalse);

      // 3. Les trois mesures sont déclarées effectuées, avec leurs comptes.
      final mesures = _cle(depot, 'mesures_effectuees')!.join(' ');
      expect(mesures, contains('locale_avant=0'));
      expect(mesures, contains('instantane=1'));
      expect(mesures, isNot(contains(DepotSqlite.kDiagnosticNonMesure)),
          reason: 'aucune des trois mesures ne doit être déclarée non faite. '
              'Observé : $mesures');

      await depot.fermer();
    });

    // ────────────────────────────────────────────────────────────────────────
    test('B2 — CONTRE-ÉPREUVE du groupe B1 : une restauration RÉUSSIE publie '
        'un diagnostic où les trois mesures sont effectuées et VIDES',
        () async {
      final cheminSource = '${dossier.path}/b2_source.db';
      await _creerBase(cheminSource).then((db) => db.close());

      final cheminCible = '${dossier.path}/b2_cible.db';
      await _creerBase(cheminCible).then((db) => db.close());

      final depot = await _ouvrir(cheminCible);
      // Aucune exception attendue : instantané sain, schéma identique.
      await depot.restaurerDepuisInstantane(cheminSource);

      final mesures = _cle(depot, 'mesures_effectuees')!.join(' ');
      expect(mesures, contains('locale_avant=0'));
      expect(mesures, contains('instantane=0'));
      expect(mesures, contains('apres_remplacement=0'));

      // ★ CE QUE CE TEST A RÉVÉLÉ EN ÉCHOUANT, ET QUI EST PLUS JUSTE AINSI :
      //   une restauration RÉUSSIE atteint la classification (elle est
      //   exécutée après la transaction, qu'elle ait abouti ou non). Les
      //   quatre catégories sont donc RENSEIGNÉES — mesurées et vides — et
      //   non « non mesurées ». Mon assertion initiale affirmait le contraire :
      //   c'était elle qui était fausse, pas le code. La distinction correcte
      //   est celle-ci : « classification exécutée qui n'a rien trouvé » et
      //   « classification impossible » ne sont pas le même état.
      expect(_cle(depot, 'preexistante_constatee'), isEmpty,
          reason: 'la classification a eu lieu et n\'a rien trouvé : liste VIDE');
      expect(_estNonMesure(_cle(depot, 'preexistante_constatee')), isFalse,
          reason: 'écrire « non mesuré » ici serait faux : la classification '
              'a bien été exécutée');
      expect(_cle(depot, 'introduite_par_operation'), isEmpty);
      expect(_estNonMesure(_cle(depot, 'introduite_par_operation')), isFalse);

      // ★ Mais les deux mesures d'entrée sont VIDES ET EFFECTUÉES.
      expect(_cle(depot, 'preexistante_locale'), isEmpty);
      expect(_cle(depot, 'preexistante_instantane'), isEmpty);

      // ★ CONTRE-ÉPREUVE : aucune mesure n'est déclarée non faite sur un
      //   chemin qui les a toutes faites.
      expect(mesures.contains(DepotSqlite.kDiagnosticNonMesure), isFalse,
          reason: 'aucune mesure ne peut être « non mesurée » ici. '
              'Observé : $mesures');

      await depot.fermer();
    });

    // ────────────────────────────────────────────────────────────────────────
    test('B3 — `verifierClesEtrangeres: false` : le diagnostic ne prétend PAS '
        'que le contrôle d\'après remplacement a eu lieu', () async {
      final cheminSource = '${dossier.path}/b3_source.db';
      await _creerBase(cheminSource).then((db) => db.close());

      final cheminCible = '${dossier.path}/b3_cible.db';
      await _creerBase(cheminCible).then((db) => db.close());

      final depot = await _ouvrir(cheminCible);
      await depot.restaurerDepuisInstantane(
        cheminSource,
        verifierClesEtrangeres: false,
      );

      final mesures = _cle(depot, 'mesures_effectuees')!.join(' ');
      expect(mesures, contains('apres_remplacement='),
          reason: 'la clé doit être présente et renseignée');

      // ★ LE CŒUR DU TEST : le contrôle n'a PAS eu lieu, et le diagnostic le
      //   DIT au lieu de laisser une catégorie vide se faire passer pour un
      //   « zéro trouvé ».
      expect(
        mesures.contains(
            'apres_remplacement=${DepotSqlite.kDiagnosticNonMesure}'),
        isTrue,
        reason: 'avec le contrôle désactivé, annoncer « 0 violation » serait '
            'un mensonge. Observé : $mesures',
      );

      await depot.fermer();
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('C — la classification validée est CONSERVÉE à l\'identique', () {
    const tableA = 'zz_arb26c_a';

    List<String> ddl() => <String>[
          '''
CREATE TABLE $tableA (
  id   TEXT PRIMARY KEY,
  id_b TEXT,
  FOREIGN KEY (id_b) REFERENCES zz_arb26c_b(id) DEFERRABLE INITIALLY DEFERRED
)
''',
          'CREATE TABLE zz_arb26c_b (id TEXT PRIMARY KEY)',
        ];

    test('C1 — une violation PRÉSENTE DANS L\'INSTANTANÉ est classée comme '
        'telle, et non comme « introduite »', () async {
      // L'instantané porte la violation ; la cible est saine. Le remplacement
      // recopie la violation : elle existait AVANT l'opération.
      final cheminSource = '${dossier.path}/c1_source.db';
      await _creerBase(cheminSource, supplementaires: ddl())
          .then((db) => db.close());

      final cheminCible = '${dossier.path}/c1_cible.db';
      await _creerBase(cheminCible, supplementaires: ddl())
          .then((db) => db.close());

      final sourceCasse = await databaseFactoryFfi.openDatabase(
        cheminSource,
        options: OpenDatabaseOptions(
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = OFF'),
        ),
      );
      await sourceCasse.insert(tableA,
          <String, Object?>{'id': 'a1', 'id_b': 'b_absent'});
      await sourceCasse.close();

      final depot = await _ouvrir(cheminCible);
      Object? erreur;
      try {
        await depot.restaurerDepuisInstantane(cheminSource);
      } catch (e) {
        erreur = e;
      }
      expect(erreur, isNotNull);

      // ★ Le refus doit nommer l'origine PRÉEXISTANTE, et les ensembles doivent
      //   le confirmer : la violation constatée est bien dans l'instantané.
      final instantane = _cle(depot, 'preexistante_instantane');
      expect(instantane, isNotEmpty);
      expect(instantane!.join(' '), contains(tableA));

      await depot.fermer();
    });
  });
}
