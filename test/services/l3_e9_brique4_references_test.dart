// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 4
//  LES QUATRE RÉFÉRENCES TEMPORELLES, AVEC RÈGLE TEMPORELLE STRICTE
// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI EST ÉPROUVÉ ICI
///  ──────────────────────
///    Q1   les quatre références sont rendues SÉPARÉMENT, chacune avec sa
///         disponibilité propre ;
///    Q2   ⛔ LE POINT CENTRAL : `pmuT0` n'est PAS servie par une acquisition
///         POSTÉRIEURE à T₀. Si la seule acquisition conservée date de T−3,
///         elle est refusée comme référence de T₀ — c'est exactement la
///         « fuite temporelle » que la consigne interdit ;
///    Q2bis une acquisition ANTÉRIEURE à T₀ EST valable pour `pmuT0` :
///         l'exigence porte sur `acquis_le <= instant_t0`, pas sur l'égalité ;
///    Q3   `pmuT10` n'est servie que si `disponible_avant_t10 = 1`. `0` et
///         `null` sont refusés — un tri-état n'est pas un booléen commode ;
///    Q4   une référence absente rend `null` et n'est JAMAIS remplacée par une
///         référence plus récente, ni reconstruite ;
///    Q5   le classement est lu au FORMAT RÉEL (`"3,7,1"`, séparé par
///         virgules), dans l'ordre publié, sans tri ni recalcul ;
///    Q6   `lireReferencePmu` refuse les deux références IA (erreur d'appel) ;
///    Q7   sans T₀ lisible, la contrainte temporelle est invérifiable et
///         RIEN n'est publié.
///
///  ⚠️ L'arbitrage `C = S` (λ = 0) reste DISTINCT de ces quatre références.
///     Aucun test ici ne le confond avec elles : `iaPmuT10` est lu par
///     `lireDernierEtatS`, pas par `lireReferencePmu`.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';

const String _cleIdentite = 'ci_aaaabbbbccccdddd';

/// Crée une base en mémoire portant les tables c56 strictement nécessaires,
/// avec des colonnes IDENTIQUES au schéma de production (relues dans
/// `schema_v6_c56.dart`), sans toucher au schéma lui-même.
Future<Database> _base() async {
  final Database db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 1,
      onCreate: (Database d, int v) async {
        await d.execute('''
          CREATE TABLE c56_pronostic_initial (
            id                    TEXT PRIMARY KEY,
            cle_course            TEXT NOT NULL,
            cle_identite          TEXT NOT NULL UNIQUE,
            empreinte             TEXT NOT NULL,
            instant_t0            TEXT NOT NULL,
            heure_depart          TEXT,
            discipline            TEXT NOT NULL,
            discipline_normalisee TEXT NOT NULL,
            nombre_partants       INTEGER NOT NULL,
            numeros_analyses      TEXT NOT NULL,
            arrivee_groupes       TEXT,
            arrivee_definitive    INTEGER,
            statut_course         TEXT,
            version_moteur        TEXT NOT NULL,
            version_schema        INTEGER NOT NULL,
            contenu               TEXT NOT NULL,
            version_contenu       INTEGER,
            cree_le               TEXT NOT NULL
          )
        ''');
        await d.execute('''
          CREATE TABLE c56_score_normalise (
            id                   TEXT PRIMARY KEY,
            id_pronostic_initial TEXT NOT NULL,
            numero               TEXT NOT NULL,
            score_normalise      REAL,
            rang_initial         INTEGER NOT NULL,
            cree_le              TEXT NOT NULL
          )
        ''');
        await d.execute('''
          CREATE TABLE c56_actualisation (
            id                      TEXT PRIMARY KEY,
            id_pronostic_initial    TEXT NOT NULL,
            instant_actualisation   TEXT NOT NULL,
            nombre_partants_actualise INTEGER,
            numeros_actualises      TEXT,
            champ_evolue            TEXT,
            contenu                 TEXT NOT NULL,
            version_contenu         INTEGER,
            cree_le                 TEXT NOT NULL
          )
        ''');
        // 12/12/2026 — ALIGNEMENT DE LA FIXTURE SUR LE SCHÉMA RÉEL (E10-05).
        // Depuis E10-05, `lireDernierEtatS` lit `c56_verrou.cible_t10` pour ne
        // retenir que l'état antérieur à T−10. En production, `c56_verrou`
        // est TOUJOURS créée avec `c56_actualisation` (schema_v5_c56.dart
        // l.201, schema_v6_c56.dart l.281) ; ce schéma écrit à la main ne la
        // contenait pas, d'où « no such table: c56_verrou ». Définition
        // recopiée de la production. AUCUNE assertion de ce fichier n'est
        // modifiée ; la table reste vide (aucun verrou posé), ce qui est le
        // cas que ces tests décrivaient déjà.
        await d.execute('''
          CREATE TABLE c56_verrou (
            id                   TEXT PRIMARY KEY,
            id_pronostic_initial TEXT NOT NULL,
            cible_t10            TEXT NOT NULL,
            instant_verrouillage TEXT NOT NULL,
            etat                 TEXT NOT NULL,
            cree_le              TEXT NOT NULL,
            UNIQUE (id_pronostic_initial)
          )
        ''');
        // 12/12/2026 — ALIGNEMENT SUR LE SCHÉMA RÉEL (NA-08). `lireDernierEtatS`
        // consulte désormais la trace des contrôles, conservée dans
        // `journal_operations` — table créée par TOUTE base de production
        // (schema_sqlite.dart l.431). Définition recopiée ; la table reste
        // vide (aucun contrôle tracé) : c'est le cas que ces tests décrivent.
        // AUCUNE assertion n'est modifiée.
        await d.execute('''
          CREATE TABLE journal_operations (
            id           TEXT PRIMARY KEY,
            operation    TEXT NOT NULL,
            etape        TEXT NOT NULL,
            statut       TEXT NOT NULL,
            detail       TEXT,
            horodatage   TEXT NOT NULL
          )
        ''');
        await d.execute('''
          CREATE TABLE c56_reference_externe (
            id                   TEXT PRIMARY KEY,
            id_pronostic_initial TEXT NOT NULL,
            auteur               TEXT NOT NULL,
            classement           TEXT NOT NULL,
            acquis_le            TEXT NOT NULL,
            heure_depart         TEXT,
            preuve_temporelle    TEXT NOT NULL,
            disponible_avant_t10 INTEGER,
            marge_minutes        INTEGER,
            libelle_source       TEXT NOT NULL,
            retenu               INTEGER NOT NULL,
            motif_ecart          TEXT,
            empreinte_origine    TEXT NOT NULL,
            cree_le              TEXT NOT NULL
          )
        ''');
      },
    ),
  );
  return db;
}

/// Enveloppe le dépôt SQLite de production autour de la base de test.
///
/// ⚠️ On utilise `DepotSqlite` de PRODUCTION, pas un faux : les requêtes
///    exécutées sont donc exactement celles du code livré.
class _DepotDeTest extends DepotSqlite {
  _DepotDeTest(Database db) : _db = db, super(chemin: inMemoryDatabasePath);

  final Database _db;

  @override
  Future<List<Map<String, Object?>>> requeteBruteParametree(
    String sql,
    List<Object?> parametres,
  ) async {
    return _db.rawQuery(sql, parametres);
  }
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Database db;
  late StatistiquesComparatives st;

  /// Pose un pronostic initial : `instantT0`, `heureDepart`, et 3 scores.
  Future<void> poserPronostic({
    required String instantT0,
    required String? heureDepart,
    List<String> numeros = const <String>['1', '2', '3'],
  }) async {
    await db.insert('c56_pronostic_initial', <String, Object?>{
      'id': 'pi_1',
      'cle_course': 'R1C1_01012026',
      'cle_identite': _cleIdentite,
      'empreinte': 'emp',
      'instant_t0': instantT0,
      'heure_depart': heureDepart,
      'discipline': 'Trot',
      'discipline_normalisee': 'trot',
      'nombre_partants': numeros.length,
      'numeros_analyses': numeros.join(','),
      'arrivee_groupes': null,
      'arrivee_definitive': null,
      'statut_course': null,
      'version_moteur': 'v',
      'version_schema': 6,
      'contenu': '{}',
      'version_contenu': 1,
      'cree_le': instantT0,
    });
    for (int i = 0; i < numeros.length; i++) {
      await db.insert('c56_score_normalise', <String, Object?>{
        'id': 'sn_$i',
        'id_pronostic_initial': 'pi_1',
        'numero': numeros[i],
        'score_normalise': 1.0 - i * 0.1,
        'rang_initial': i + 1,
        'cree_le': instantT0,
      });
    }
  }

  Future<void> poserReference({
    required String id,
    required String auteur,
    required String classement,
    required String acquisLe,
    int? disponibleAvantT10,
  }) async {
    await db.insert('c56_reference_externe', <String, Object?>{
      'id': id,
      'id_pronostic_initial': 'pi_1',
      'auteur': auteur,
      'classement': classement,
      'acquis_le': acquisLe,
      'heure_depart': '2026-01-01T14:00:00.000Z',
      'preuve_temporelle': 'acquisition_avant_t10',
      'disponible_avant_t10': disponibleAvantT10,
      'marge_minutes': 30,
      'libelle_source': 'PMU',
      'retenu': 1,
      'motif_ecart': null,
      'empreinte_origine': 'e_$id',
      'cree_le': acquisLe,
    });
  }

  setUp(() async {
    db = await _base();
    st = StatistiquesComparatives(depot: _DepotDeTest(db));
  });

  tearDown(() async {
    await db.close();
  });

  group('Q1 — quatre références séparées', () {
    test('Q1 chaque référence est rendue avec sa propre disponibilité',
        () async {
      await poserPronostic(
        instantT0: '2026-01-01T13:00:00.000Z',
        heureDepart: '2026-01-01T14:00:00.000Z',
      );
      //   Une référence à T₀ et une référence avant le verrou.
      await poserReference(
        id: 'r_t0',
        auteur: 'PMU',
        classement: '3,7,1',
        acquisLe: '2026-01-01T12:55:00.000Z',
        disponibleAvantT10: 1,
      );

      final Map<ReferenceTemporelle, EtatPronostic?> quatre =
          await st.lireQuatreReferences(_cleIdentite);

      expect(quatre.length, 4,
          reason: '★ les quatre références sont TOUJOURS présentes, '
              'y compris celles qui sont indisponibles');
      expect(
        quatre[ReferenceTemporelle.iaInitialeT0]?.classement
            .map((p) => p.numero)
            .toList(),
        <String>['1', '2', '3'],
      );
      expect(quatre[ReferenceTemporelle.iaInitialeT0]?.reference,
          ReferenceTemporelle.iaInitialeT0);
      //   Aucune actualisation posée ⇒ état S absent.
      expect(quatre[ReferenceTemporelle.iaPmuT10], isNull,
          reason: '★ pas d\'actualisation ⇒ PAS de référence IA+PMU, '
              'et aucune substitution');
      expect(quatre[ReferenceTemporelle.pmuT0], isNotNull);
      expect(quatre[ReferenceTemporelle.pmuT10], isNotNull);
    });
  });

  group('Q2 — la contrainte `acquis_le <= instant_t0`', () {
    test('Q2 une acquisition POSTÉRIEURE à T₀ ne sert PAS de référence T₀',
        () async {
      //   T₀ = 13:00. La SEULE acquisition conservée date de 12:57, soit
      //   ANTÉRIEURE. Prenons d'abord ce cas favorable, puis le défavorable.
      await poserPronostic(
        instantT0: '2026-01-01T13:00:00.000Z',
        heureDepart: '2026-01-01T14:00:00.000Z',
      );
      await poserReference(
        id: 'r_tard',
        auteur: 'PMU',
        classement: '5,6,7',
        acquisLe: '2026-01-01T13:05:00.000Z', // APRÈS T₀ (13:00)
        disponibleAvantT10: 1,
      );

      final EtatPronostic? t0 = await st.lireReferencePmu(
        cleIdentite: _cleIdentite,
        reference: ReferenceTemporelle.pmuT0,
      );

      expect(t0, isNull,
          reason: '★ acquise à 13:05, soit APRÈS T₀ (13:00) : cette donnée '
              "n'existait pas à T₀. Elle ne peut pas en être la référence, "
              'et elle ne doit pas être servie à sa place');
    });

    test('Q2bis une acquisition ANTÉRIEURE à T₀ EST valable pour pmuT0',
        () async {
      await poserPronostic(
        instantT0: '2026-01-01T13:00:00.000Z',
        heureDepart: '2026-01-01T14:00:00.000Z',
      );
      await poserReference(
        id: 'r_avant',
        auteur: 'PMU',
        classement: '3,7,1',
        acquisLe: '2026-01-01T12:40:00.000Z', // AVANT T₀
        disponibleAvantT10: 1,
      );

      final EtatPronostic? t0 = await st.lireReferencePmu(
        cleIdentite: _cleIdentite,
        reference: ReferenceTemporelle.pmuT0,
      );

      expect(t0, isNotNull,
          reason: '★ l\'exigence porte sur `acquis_le <= instant_t0` : '
              'une acquisition antérieure était disponible à T₀');
      expect(t0!.classement.map((p) => p.numero).toList(),
          <String>['3', '7', '1']);
    });

    test('Q2ter parmi plusieurs acquisitions, la PLUS RÉCENTE sous T₀ gagne',
        () async {
      await poserPronostic(
        instantT0: '2026-01-01T13:00:00.000Z',
        heureDepart: '2026-01-01T14:00:00.000Z',
      );
      await poserReference(
        id: 'r_vieille',
        auteur: 'PMU',
        classement: '9,9,9',
        acquisLe: '2026-01-01T11:00:00.000Z',
        disponibleAvantT10: 1,
      );
      await poserReference(
        id: 'r_recente',
        auteur: 'PMU',
        classement: '3,7,1',
        acquisLe: '2026-01-01T12:58:00.000Z',
        disponibleAvantT10: 1,
      );
      await poserReference(
        id: 'r_trop_tard',
        auteur: 'PMU',
        classement: '5,5,5',
        acquisLe: '2026-01-01T13:30:00.000Z', // après T₀, exclue
        disponibleAvantT10: 1,
      );

      final EtatPronostic? t0 = await st.lireReferencePmu(
        cleIdentite: _cleIdentite,
        reference: ReferenceTemporelle.pmuT0,
      );

      expect(t0!.classement.map((p) => p.numero).toList(),
          <String>['3', '7', '1'],
          reason: '★ la plus récente PARMI CELLES sous T₀, pas la plus '
              'récente toutes catégories confondues');
    });
  });

  group('Q3 — pmuT10 exige `disponible_avant_t10 = 1`', () {
    test('Q3 une acquisition marquée indisponible avant T−10 est refusée',
        () async {
      await poserPronostic(
        instantT0: '2026-01-01T13:00:00.000Z',
        heureDepart: '2026-01-01T14:00:00.000Z',
      );
      await poserReference(
        id: 'r_indispo',
        auteur: 'PMU',
        classement: '3,7,1',
        acquisLe: '2026-01-01T13:55:00.000Z',
        disponibleAvantT10: 0, // explicitement NON disponible
      );

      final EtatPronostic? t10 = await st.lireReferencePmu(
        cleIdentite: _cleIdentite,
        reference: ReferenceTemporelle.pmuT10,
      );

      expect(t10, isNull,
          reason: '★ `0` n\'est pas `1` : la donnée est conservée, mais elle '
              'ne peut pas servir de référence au verrou');
    });

    test('Q3bis `null` (indéterminé) n\'est PAS traité comme disponible',
        () async {
      await poserPronostic(
        instantT0: '2026-01-01T13:00:00.000Z',
        heureDepart: '2026-01-01T14:00:00.000Z',
      );
      await poserReference(
        id: 'r_indet',
        auteur: 'PMU',
        classement: '3,7,1',
        acquisLe: '2026-01-01T12:00:00.000Z',
        disponibleAvantT10: null,
      );

      final EtatPronostic? t10 = await st.lireReferencePmu(
        cleIdentite: _cleIdentite,
        reference: ReferenceTemporelle.pmuT10,
      );

      expect(t10, isNull,
          reason: '★ « indéterminé » n\'est ni « disponible » ni '
              '« indisponible » : une absence d\'information ne se déguise '
              'pas en information favorable');
    });

    test('Q3ter une acquisition disponible avant T−10 est servie', () async {
      await poserPronostic(
        instantT0: '2026-01-01T13:00:00.000Z',
        heureDepart: '2026-01-01T14:00:00.000Z',
      );
      await poserReference(
        id: 'r_ok',
        auteur: 'PMU',
        classement: '3,7,1',
        acquisLe: '2026-01-01T13:45:00.000Z',
        disponibleAvantT10: 1,
      );

      final EtatPronostic? t10 = await st.lireReferencePmu(
        cleIdentite: _cleIdentite,
        reference: ReferenceTemporelle.pmuT10,
      );

      expect(t10, isNotNull);
      expect(t10!.reference, ReferenceTemporelle.pmuT10);
    });
  });

  group('Q4 — aucune substitution, aucune reconstruction', () {
    test('Q4 sans aucune acquisition, les deux références PMU sont nulles',
        () async {
      await poserPronostic(
        instantT0: '2026-01-01T13:00:00.000Z',
        heureDepart: '2026-01-01T14:00:00.000Z',
      );

      final Map<ReferenceTemporelle, EtatPronostic?> pmu =
          await st.lireReferencesPmu(_cleIdentite);

      expect(pmu[ReferenceTemporelle.pmuT0], isNull);
      expect(pmu[ReferenceTemporelle.pmuT10], isNull,
          reason: '★ aucune référence n\'est reconstruite à partir de l\'état '
              'IA : les deux références PMU désignent un classement publié '
              'par un tiers, pas le pronostic du moteur');
    });

    test('Q4bis une référence indisponible à T−10 n\'est pas remplacée par '
        'l\'état IA', () async {
      await poserPronostic(
        instantT0: '2026-01-01T13:00:00.000Z',
        heureDepart: '2026-01-01T14:00:00.000Z',
      );
      await poserReference(
        id: 'r_indispo',
        auteur: 'PMU',
        classement: '3,7,1',
        acquisLe: '2026-01-01T13:58:00.000Z',
        disponibleAvantT10: 0,
      );

      final Map<ReferenceTemporelle, EtatPronostic?> quatre =
          await st.lireQuatreReferences(_cleIdentite);

      expect(quatre[ReferenceTemporelle.iaInitialeT0], isNotNull,
          reason: '★ l\'état IA initial reste disponible');
      expect(quatre[ReferenceTemporelle.pmuT10], isNull,
          reason: '★ mais il ne prend PAS la place de la référence PMU : '
              'les deux références sont distinctes par nature');
    });
  });

  group('Q5 — le format réel du classement', () {
    test('Q5 le classement séparé par virgules est lu dans l\'ordre publié',
        () async {
      await poserPronostic(
        instantT0: '2026-01-01T13:00:00.000Z',
        heureDepart: '2026-01-01T14:00:00.000Z',
      );
      await poserReference(
        id: 'r_ordre',
        auteur: 'PMU',
        classement: '11,4,2,9',
        acquisLe: '2026-01-01T12:50:00.000Z',
        disponibleAvantT10: 1,
      );

      final EtatPronostic? t0 = await st.lireReferencePmu(
        cleIdentite: _cleIdentite,
        reference: ReferenceTemporelle.pmuT0,
      );

      expect(t0!.classement.map((p) => p.numero).toList(),
          <String>['11', '4', '2', '9'],
          reason: '★ l\'ordre de la chaîne est l\'ordre du classement : '
              'aucun tri, aucun recalcul de rang');
    });

    test('Q5bis un classement illisible est traité comme vide, pas inventé',
        () async {
      await poserPronostic(
        instantT0: '2026-01-01T13:00:00.000Z',
        heureDepart: '2026-01-01T14:00:00.000Z',
      );
      await poserReference(
        id: 'r_vide',
        auteur: 'PMU',
        classement: ',,,',
        acquisLe: '2026-01-01T12:50:00.000Z',
        disponibleAvantT10: 1,
      );

      final EtatPronostic? t0 = await st.lireReferencePmu(
        cleIdentite: _cleIdentite,
        reference: ReferenceTemporelle.pmuT0,
      );

      expect(t0, isNull,
          reason: '★ un classement sans aucun numéro exploitable rend la '
              'référence INDISPONIBLE : aucun partant n\'est fabriqué');
    });
  });

  group('Q6 — erreur d\'appel', () {
    test('Q6 lireReferencePmu refuse les deux références IA', () async {
      expect(
        () => st.lireReferencePmu(
          cleIdentite: _cleIdentite,
          reference: ReferenceTemporelle.iaInitialeT0,
        ),
        throwsArgumentError,
        reason: '★ iaInitialeT0 a sa propre lecture ; la faire passer par ici '
            'mélangerait deux natures d\'état',
      );
      expect(
        () => st.lireReferencePmu(
          cleIdentite: _cleIdentite,
          reference: ReferenceTemporelle.iaPmuT10,
        ),
        throwsArgumentError,
      );
    });
  });

  group('Q7 — sans T₀, rien n\'est publié', () {
    test('Q7 un instant T₀ illisible rend la référence indisponible',
        () async {
      await poserPronostic(
        instantT0: 'pas-une-date',
        heureDepart: '2026-01-01T14:00:00.000Z',
      );
      await poserReference(
        id: 'r_ok',
        auteur: 'PMU',
        classement: '3,7,1',
        acquisLe: '2026-01-01T12:50:00.000Z',
        disponibleAvantT10: 1,
      );

      final EtatPronostic? t0 = await st.lireReferencePmu(
        cleIdentite: _cleIdentite,
        reference: ReferenceTemporelle.pmuT0,
      );

      expect(t0, isNull,
          reason: '★ sans T₀ lisible, la contrainte `acquis_le <= T₀` est '
              'invérifiable. L\'invérifiable ne passe pas pour vérifié');
    });
  });

  //   Garde : le fichier ne doit introduire aucune écriture.
  group('Q8 — lecture seule', () {
    test('Q8 le service n\'écrit rien dans la base', () async {
      final List<Map<String, Object?>> avant =
          await db.rawQuery('SELECT COUNT(*) AS n FROM c56_reference_externe');
      expect(avant.first['n'], 0);
      await poserPronostic(
        instantT0: '2026-01-01T13:00:00.000Z',
        heureDepart: '2026-01-01T14:00:00.000Z',
      );
      await st.lireQuatreReferences(_cleIdentite);
      final List<Map<String, Object?>> apres =
          await db.rawQuery('SELECT COUNT(*) AS n FROM c56_reference_externe');
      expect(apres.first['n'], 0,
          reason: '★ aucune écriture : la brique 4 lit, elle ne persiste pas');

      //   Vérification complémentaire : le fichier source ne contient aucune
      //   instruction d'écriture SQL.
      final String src =
          File('lib/services/statistiques_comparatives.dart').readAsStringSync();
      for (final String interdit in <String>[
        'INSERT INTO',
        'UPDATE ',
        'DELETE FROM',
        'DROP TABLE',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: '★ le service ne doit contenir aucun « $interdit »');
      }
    });
  });
}
