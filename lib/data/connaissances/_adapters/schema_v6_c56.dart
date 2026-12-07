// ═══════════════════════════════════════════════════════════════════════════
//  ★ CHANTIER 56 / LOT 2 — ARB-46 §3 : DDL v6 DES HUIT TABLES `c56_*`
//
//  ⚠️ CE FICHIER N'EST PAS UNE RÉÉCRITURE DE `schema_v5_c56.dart`.
//     `schema_v5_c56.dart` reste INTACT et devient la RÉFÉRENCE DE MIGRATION :
//     c'est lui qui décrit l'état de départ réel, celui dont on migre. Le
//     transformer en DDL v6 rendrait la migration v5 → v6 indémontrable (on ne
//     pourrait plus construire une base v5 véritable).
//
//  ⚠️ CE QUI CHANGE, ET RIEN DE PLUS (contrats §4 du registre + ARB-22) :
//
//     1. `c56_pronostic_initial.cle_identite` : `TEXT` → `TEXT NOT NULL UNIQUE`.
//     2. Suppression de l'index `idx_c56_pi_identite`, devenu REDONDANT : une
//        colonne `UNIQUE` est indexée par SQLite lui-même (autoindex). Le
//        garder doublerait l'écriture d'index sans rien apporter.
//     3. Conservation stricte de `UNIQUE (empreinte)`.
//     4. Versionnement explicite des contenus sérialisés (ARB-22) : colonne
//        `version_contenu TEXT NOT NULL` sur les TROIS tables dont le contenu
//        porte réellement une version de format (voir l'inventaire ci-dessous).
//     5. ARB-17 : `c56_reference_externe` conserve
//        `UNIQUE (id_pronostic_initial, auteur, classement)` — SANS `acquis_le`.
//        Cette contrainte n'est ni modifiée ni complétée ici.
//
//  ── INVENTAIRE ARB-22 DES CONTENUS SÉRIALISÉS (mesuré, pas supposé) ──────
//
//     `[MESURÉ]` colonnes de type TEXT portant un contenu sérialisé, relevées
//     dans `schema_v5_c56.dart` :
//
//       · c56_contenu_parametres.contenu          → JSON d'objets paramètres
//       · c56_pronostic_initial.contenu           → JSON `InstantaneT0`
//       · c56_pronostic_initial.numeros_analyses  → liste JSON de numéros
//       · c56_parametre_fige.poids_effectifs      → map JSON de coefficients
//       · c56_parametre_fige.poids_complets       → map JSON de coefficients
//       · c56_actualisation.contenu               → JSON d'actualisation
//       · c56_actualisation.numeros_actualises    → liste JSON de numéros
//       · c56_reference_externe.classement        → liste JSON de numéros
//
//     Le versionnement est porté par UNE colonne par ligne, et non par colonne
//     de contenu : une ligne est produite par un seul producteur, à un seul
//     format. Ajouter une version par colonne multiplierait des valeurs
//     identiques et rendrait leur cohérence invérifiable.
//
//     ⚠️ TROIS TABLES REÇOIVENT `version_contenu` : `c56_contenu_parametres`,
//        `c56_pronostic_initial`, `c56_actualisation` — celles dont le contenu
//        est une ENVELOPPE autonome produite par un producteur unique.
//
//     ⚠️ DEUX TABLES N'EN REÇOIVENT PAS, ET C'EST DÉLIBÉRÉ :
//        · `c56_parametre_fige` : ses deux maps de coefficients appartiennent à
//          l'instantané de la ligne parente ; leur format est donc déjà
//          versionné par `c56_pronostic_initial.version_contenu` ET par
//          `version_moteur`. Y ajouter une seconde version créerait deux
//          déclarations pouvant diverger.
//        · `c56_reference_externe` : son contenu relève d'É3, qui n'est PAS
//          engagée. Figer aujourd'hui un numéro de format pour un contenu dont
//          le producteur n'existe pas reviendrait à déclarer connue une
//          structure qui n'a pas été écrite. Même raison que celle qui interdit
//          d'ajouter `acquis_le` à sa contrainte avant l'étude d'É3.
//
//  ── CE QUE CE FICHIER N'ACCORDE PAS ──────────────────────────────────────
//
//     Aucun `INSERT OR REPLACE`, aucun `INSERT OR IGNORE`, aucun `DROP` en
//     cascade implicite, aucune donnée effacée. La migration vit dans
//     `migrerVersV6`, plus bas, et REFUSE plutôt que d'inventer une valeur.
//
//  Source : `docs/REGISTRE_ARBITRAGES_CHANTIER56.md` §4, ARB-22, ARB-46.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:sqflite/sqflite.dart'
    show ConflictAlgorithm, Database, DatabaseExecutor;

import 'schema_v5_c56.dart' show kTablesC56;

/// Version du schéma que ce fichier réalise.
const int kVersionSchemaV6 = 6;

/// Les huit tables, dans le MÊME ordre que la v5.
///
/// ⚠️ L'ORDRE EST UN ORDRE DE DÉPENDANCE, pas un ordre de confort : il est
///    repris tel quel pour que la création directe et la migration produisent
///    la même séquence. Alias explicite de `kTablesC56` : si la liste v5
///    changeait, la v6 ne suivrait pas silencieusement.
const List<String> kTablesC56V6 = kTablesC56;

/// Tables recevant `version_contenu` (inventaire ARB-22, voir l'en-tête).
const List<String> kTablesAvecVersionContenu = <String>[
  'c56_contenu_parametres',
  'c56_pronostic_initial',
  'c56_actualisation',
];

/// Version de format des contenus produits par le présent lot.
///
/// ⚠️ La valeur est IDENTIQUE à `kVersionFormatInstantaneT0`
///    (`lib/services/instantane_t0.dart`), et cette égalité est MESURÉE par
///    test. Elle est redéclarée ici, et non importée, parce que la couche
///    `data/` ne doit pas dépendre de `services/` : la dépendance inverse
///    ferait entrer le moteur dans la couche de stockage.
const String kVersionContenuV1 = 't0-v1';

/// Nom du champ racine qui porte la version de format dans un contenu JSON.
const String kCleVersionDansContenu = 'format';

/// Index de la v5 supprimés par la v6, avec leur motif.
///
/// ⚠️ `idx_c56_pi_identite` indexait `cle_identite` en NON UNIQUE. La v6 rend
///    la colonne `UNIQUE`, ce qui crée un autoindex de SQLite sur la même
///    colonne. Conserver les deux ferait payer deux écritures d'index pour un
///    seul service rendu — c'est exactement le « index redondant » que §4
///    ordonne de supprimer.
const Map<String, String> kIndexSupprimesV6 = <String, String>{
  'idx_c56_pi_identite':
      'redondant : `cle_identite` est désormais UNIQUE, donc déjà indexée',
};

/// Motifs de refus de la migration v6. Constantes, jamais des littéraux
/// dispersés : un diagnostic doit être comparable par un test.
const String kMotifRefusV6IdentiteNulle = 'cle_identite NULL';
const String kMotifRefusV6IdentiteDupliquee = 'cle_identite dupliquee';
const String kMotifRefusV6VersionAbsente = 'version_contenu absente';
const String kMotifRefusV6VersionInconnue = 'version_contenu inconnue';
const String kMotifRefusV6TableV5Absente = 'table v5 absente';

/// DDL v6, idempotent par construction (`IF NOT EXISTS`).
///
/// ⚠️ Ce DDL est AUTONOME : il décrit l'état FINAL des huit tables. C'est lui
///    qui est appliqué sur une base NEUVE (`onCreate`). Il n'est PAS appliqué
///    par-dessus une base v5 : les `IF NOT EXISTS` laisseraient les tables v5
///    en place, avec leur `cle_identite` nullable — exactement le défaut que
///    la v6 corrige. Une base v5 passe donc par `migrerVersV6`, jamais par ce
///    DDL seul.
const List<String> kInstructionsCreationV6 = <String>[
  // ─── 1. Contenu des paramètres ───────────────────────────────────────────
  '''
CREATE TABLE IF NOT EXISTS c56_contenu_parametres (
  empreinte_contenu  TEXT PRIMARY KEY,
  contenu            TEXT NOT NULL,
  version_contenu    TEXT NOT NULL,
  cree_le            TEXT NOT NULL
)
''',

  // ─── 2. Pronostic initial — le porteur de l'identité de course ───────────
  '''
CREATE TABLE IF NOT EXISTS c56_pronostic_initial (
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
  version_contenu       TEXT NOT NULL,
  cree_le               TEXT NOT NULL,
  UNIQUE (empreinte)
)
''',
  // ⚠️ `idx_c56_pi_identite` n'est PLUS créé : `cle_identite` est UNIQUE.
  'CREATE INDEX IF NOT EXISTS idx_c56_pi_cle '
      'ON c56_pronostic_initial(cle_course)',
  'CREATE INDEX IF NOT EXISTS idx_c56_pi_t0 '
      'ON c56_pronostic_initial(instant_t0)',

  // ─── 3. Paramètres figés (§4 : unicité du contenu par TRANSITIVITÉ) ─────
  //
  //  ⚠️ `empreinte_contenu` reste une FK NON unique : deux courses distinctes
  //     peuvent partager les mêmes paramètres. L'unicité porte sur
  //     `id_pronostic_initial`, et c'est ce qui rend le verrou opposable.
  //  ⚠️ Pas de `version_contenu` : voir l'inventaire de l'en-tête.
  '''
CREATE TABLE IF NOT EXISTS c56_parametre_fige (
  id                      TEXT PRIMARY KEY,
  id_pronostic_initial    TEXT NOT NULL,
  empreinte_contenu       TEXT NOT NULL,
  poids_effectifs         TEXT NOT NULL,
  poids_complets          TEXT NOT NULL,
  calibration             REAL NOT NULL,
  min_s REAL, max_s REAL, range_s REAL,
  ratio_norme             REAL,
  normalisation_effectuee INTEGER NOT NULL,
  motif_sortie            TEXT,
  cree_le                 TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial)
    REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  FOREIGN KEY (empreinte_contenu)
    REFERENCES c56_contenu_parametres(empreinte_contenu) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial)
)
''',
  'CREATE INDEX IF NOT EXISTS idx_c56_pf_contenu '
      'ON c56_parametre_fige(empreinte_contenu)',

  // ─── 4. Scores bruts : le verrou ────────────────────────────────────────
  '''
CREATE TABLE IF NOT EXISTS c56_score_brut (
  id                   TEXT PRIMARY KEY,
  id_pronostic_initial TEXT NOT NULL,
  numero               TEXT NOT NULL,
  score_brut           REAL NOT NULL,
  cree_le              TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial)
    REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial, numero)
)
''',

  // ─── 5. Scores normalisés ───────────────────────────────────────────────
  '''
CREATE TABLE IF NOT EXISTS c56_score_normalise (
  id                   TEXT PRIMARY KEY,
  id_pronostic_initial TEXT NOT NULL,
  numero               TEXT NOT NULL,
  score_normalise      REAL NOT NULL,
  rang_initial         INTEGER NOT NULL,
  cree_le              TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial)
    REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial, numero)
)
''',

  // ─── 6. Actualisations (Q5 : le champ peut évoluer) ─────────────────────
  '''
CREATE TABLE IF NOT EXISTS c56_actualisation (
  id                        TEXT PRIMARY KEY,
  id_pronostic_initial      TEXT NOT NULL,
  instant_actualisation     TEXT NOT NULL,
  nombre_partants_actualise INTEGER NOT NULL,
  numeros_actualises        TEXT NOT NULL,
  champ_evolue              INTEGER NOT NULL,
  contenu                   TEXT NOT NULL,
  version_contenu           TEXT NOT NULL,
  cree_le                   TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial)
    REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT
)
''',
  'CREATE INDEX IF NOT EXISTS idx_c56_act_pi '
      'ON c56_actualisation(id_pronostic_initial)',

  // ─── 7. Références externes — ARB-17 INCHANGÉ (S2 : pas de FK origine) ──
  '''
CREATE TABLE IF NOT EXISTS c56_reference_externe (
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
  cree_le              TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial)
    REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial, auteur, classement)
)
''',
  'CREATE INDEX IF NOT EXISTS idx_c56_ref_pi '
      'ON c56_reference_externe(id_pronostic_initial)',
  'CREATE INDEX IF NOT EXISTS idx_c56_ref_orig '
      'ON c56_reference_externe(empreinte_origine)',

  // ─── 8. Verrou T−10 ─────────────────────────────────────────────────────
  '''
CREATE TABLE IF NOT EXISTS c56_verrou (
  id                   TEXT PRIMARY KEY,
  id_pronostic_initial TEXT NOT NULL,
  cible_t10            TEXT NOT NULL,
  instant_verrouillage TEXT NOT NULL,
  etat                 TEXT NOT NULL,
  cree_le              TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial)
    REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial)
)
''',
];

/// Ordre de DESTRUCTION : les ENFANTS d'abord, les PARENTS ensuite.
///
/// ⚠️ CET ORDRE N'EST PAS COSMÉTIQUE. Les huit tables sont reliées à
///    `c56_pronostic_initial` par `ON DELETE RESTRICT`, et `c56_parametre_fige`
///    l'est aussi à `c56_contenu_parametres`. Avec les clés étrangères ACTIVES
///    — et elles le restent pendant toute la migration, voir la note dans
///    `migrerVersV6` — un `DROP TABLE` d'un parent encore référencé échoue.
///    Détruire les enfants en premier est la seule façon de reconstruire sans
///    jamais désactiver les contraintes.
const List<String> kOrdreDestructionV6 = <String>[
  'c56_parametre_fige',
  'c56_score_brut',
  'c56_score_normalise',
  'c56_actualisation',
  'c56_reference_externe',
  'c56_verrou',
  'c56_contenu_parametres',
  'c56_pronostic_initial',
];

/// Extrait la version de format portée par un contenu sérialisé.
///
/// Rend `null` si le contenu n'est pas un objet JSON, ou s'il ne porte aucun
/// champ de version. **Aucune valeur par défaut n'est inventée** : l'appelant
/// doit refuser, pas interpréter. C'est le cœur d'ARB-22.
String? versionDepuisContenu(String? contenu) {
  if (contenu == null) return null;
  final brut = contenu.trim();
  if (brut.isEmpty) return null;
  final Object? decode;
  try {
    decode = jsonDecode(brut);
  } on FormatException {
    return null;
  }
  if (decode is! Map) return null;
  final v = decode[kCleVersionDansContenu];
  if (v is! String) return null;
  final propre = v.trim();
  return propre.isEmpty ? null : propre;
}

/// Version de contenu reconnue par ce code.
///
/// ⚠️ Une version non listée est REFUSÉE, jamais interprétée « au mieux ».
const Set<String> kVersionsContenuConnues = <String>{kVersionContenuV1};

/// Vrai si [v] est une version que ce code sait lire.
bool versionContenuConnue(String? v) =>
    v != null && kVersionsContenuConnues.contains(v);

/// ★ MIGRATION v5 → v6, CIBLÉE, TRANSACTIONNELLE, NON DESTRUCTIVE.
///
/// ── STRATÉGIE (ARB-46, complément §1) ───────────────────────────────────
///
///   `CREATE TABLE → INSERT SELECT → contrôles → DROP → RENAME → index`
///   est la formulation générale du complément. La séquence RÉELLEMENT
///   retenue ici est :
///
///     0. contrôles de refus, AVANT toute écriture ;
///     1. `CREATE TABLE _bak_v5_<t> AS SELECT * FROM <t>` (sauvegarde) ;
///     2. `DROP TABLE` des enfants puis des parents ;
///     3. `CREATE TABLE <t>` au NOM DÉFINITIF, DDL v6 ;
///     4. `INSERT INTO <t> (colonnes explicites) SELECT ... FROM _bak_v5_<t>` ;
///     5. `DROP TABLE _bak_v5_<t>` ;
///     6. `meta.version_schema`.
///
///   ⚠️ POURQUOI PAS DE `RENAME`, ET POURQUOI CELA VAUT MIEUX.
///      `ALTER TABLE x RENAME TO y` est la seule étape du complément qui pose
///      deux problèmes mesurés, tous deux évités par la création au nom
///      définitif :
///        · l'autoindex d'une table renommée peut conserver un nom qui
///          référence l'ancienne table, ce qui rend la structure imprévisible ;
///        · le RENAME s'accompagne d'une réécriture des références `FK` des
///          tables ENFANTS ; en créer une seconde version du parent pendant que
///          les enfants pointent encore l'ancien nom produit des états
///          intermédiaires que `PRAGMA foreign_key_check` ne voit pas.
///      Créer directement au nom définitif supprime les deux. Le résultat
///      structurel est celui qu'exige le complément ; seule l'étape
///      intermédiaire change, et elle change vers MOINS de risque.
///
///   ⚠️ AUCUNE DÉSACTIVATION DE `PRAGMA foreign_keys`, ET VOICI LA MESURE QUI
///      L'IMPOSE. Trois voies ont été sondées sur SQLite 3.46.1 :
///        · `PRAGMA defer_foreign_keys = ON` DANS la transaction : le `DROP` et
///          le `RENAME` passent, `PRAGMA foreign_key_check` rend **vide**, et
///          pourtant le `COMMIT` échoue en `FOREIGN KEY constraint failed`.
///          Cause : `ON DELETE RESTRICT` est une action IMMÉDIATE, et
///          `defer_foreign_keys` ne diffère que le CONTRÔLE des FK, pas les
///          actions `RESTRICT`. Un `fk_check` vide ne prouverait donc rien.
///          ⇒ voie ÉCARTÉE, elle échoue au point le plus tardif possible.
///        · `PRAGMA foreign_keys = OFF` : fonctionne (mesuré), mais SQLite
///          ignore ce changement S'IL EST EXÉCUTÉ DANS UNE TRANSACTION — donc
///          inapplicable depuis `onUpgrade`, exactement comme le complément le
///          prévient.
///        · **Détruire les enfants avant les parents, FK ACTIVES** : mesuré
///          `COMMIT OK`, `integrity_check` = `ok`, `foreign_key_check` vide,
///          et contre-épreuve d'insertion orpheline REFUSÉE après coup.
///          ⇒ c'est la voie retenue. Elle ne désactive rien, donc il n'y a
///          rien à réactiver ni à prouver sur la réactivation.
///
/// ── REFUS AVANT ÉCRITURE (le refus est NON DESTRUCTIF par construction) ──
///
///   Trois familles de refus sont évaluées AVANT le premier `CREATE _bak` :
///     1. une table v5 attendue manque ;
///     2. `cle_identite` est NULL sur au moins une ligne ;
///     3. `cle_identite` est dupliqué sur au moins deux lignes ;
///     4. une ligne de contenu ne porte aucune version de format EXploitable,
///        ou en porte une que ce code ne connaît pas.
///   Dans les quatre cas la migration lève, la transaction est annulée, et la
///   base reste **exactement** dans son état d'origine.
///
/// ── CE QUE CETTE FONCTION NE FAIT PAS ───────────────────────────────────
///
///   · elle ne touche à AUCUNE des 18 tables historiques ;
///   · elle n'écrit jamais dans `c56_score_brut`, `c56_score_normalise` ni
///     `c56_verrou` autrement que par recopie à l'identique ;
///   · elle n'attribue aucune version de contenu à une ligne qui n'en porte
///     pas : elle refuse.
Future<void> migrerVersV6(
  Database db,
  int ancienne,
  int nouvelle, {
  bool dansUneTransactionExistante = false,
}) async {
  // ⚠️ `nouvelle` est REQUISE : sans elle, un appelant qui migre délibérément
  //    vers v5 (les preuves historiques du LOT 1 le font) déclencherait la v6
  //    et se retrouverait avec un schéma qu'il n'a pas demandé.
  if (nouvelle < kVersionSchemaV6) return;
  if (ancienne >= kVersionSchemaV6) return;

  Future<void> corps(DatabaseExecutor d) async {
    // ── 0. Barrière de downgrade, avant tout. ────────────────────────────
    final lecture = await d.rawQuery('PRAGMA user_version');
    final surDisque =
        (lecture.isEmpty ? 0 : (lecture.first.values.first as int?)) ?? 0;
    if (surDisque > kVersionSchemaV6) {
      throw StateError(
        'refus de migration v6 : la base est en v$surDisque, ce code '
        'implémente v$kVersionSchemaV6. Aucune table supprimée, aucune ligne '
        "modifiée. Une version plus récente de l'application est requise.",
      );
    }

    // ── 1. La v5 doit être RÉELLEMENT en place avant de la reconstruire. ──
    //
    //   ⚠️ CETTE FONCTION N'APPLIQUE PAS LA v5 ELLE-MÊME, ET C'EST VOULU.
    //      L'appliquer ici dupliquerait la connaissance de la v5 dans deux
    //      fichiers, et un import croisé entre `schema_v5_c56.dart` et ce
    //      fichier créerait un cycle. L'ordre est donc tenu par l'appelant
    //      — `migrerSchema`, qui applique `migrerVersV5` puis `migrerVersV6`
    //      — et toute v5 absente est REFUSÉE ici, nommément, plutôt que créée
    //      silencieusement.
    for (final table in kTablesC56V6) {
      final sql = await d.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type='table' AND name=?",
        <Object?>[table],
      );
      if (sql.isEmpty) {
        throw StateError(
          'refus de migration v6 : $kMotifRefusV6TableV5Absente — la table '
          '« $table » n\'existe pas après application de la v5. Aucune '
          'écriture n\'a été effectuée.',
        );
      }
    }

    // ── 2. CONTRÔLES DE REFUS — tous AVANT la première écriture. ─────────
    //
    //   ⚠️ ORDRE VOULU : ces contrôles ne modifient rien. Les placer après le
    //      premier `CREATE _bak` rendrait le refus destructif (tables
    //      temporaires à nettoyer) alors qu'il doit laisser la base intacte.
    await _verifierIdentitesMigrables(d);
    final versions = await _verifierVersionsContenu(d);

    // ── 3. Sauvegarde des huit tables (données ET colonnes d'origine). ────
    //
    //   `CREATE TABLE ... AS SELECT *` copie les VALEURS et les noms de
    //   colonnes, sans contrainte. C'est exactement ce qu'on veut : une
    //   sauvegarde doit être fidèle, pas structurée.
    for (final table in kTablesC56V6) {
      await d.execute(
        'CREATE TABLE ${_nomSauvegardeV5(table)} AS SELECT * FROM $table',
      );
    }

    // ── 4. Destruction, ENFANTS D'ABORD, contraintes ACTIVES. ─────────────
    for (final table in kOrdreDestructionV6) {
      await d.execute('DROP TABLE $table');
    }
    //   ⚠️ Les index explicites tombent avec leur table. `idx_c56_pi_identite`
    //      n'a donc pas besoin d'un `DROP INDEX` : il disparaît avec
    //      `c56_pronostic_initial`, et n'est pas recréé. Un `DROP INDEX` sur un
    //      index déjà supprimé lèverait — et annulerait la migration pour rien.

    // ── 5. Création au NOM DÉFINITIF, DDL v6. ────────────────────────────
    for (final instruction in kInstructionsCreationV6) {
      await d.execute(instruction);
    }

    // ── 6. Recopie, PARENTS D'ABORD, listes de colonnes EXPLICITES. ──────
    //
    //   ⚠️ Aucune étoile : chaque colonne est nommée. Une étoile recopierait
    //      les colonnes dans l'ordre physique, qui n'est pas garanti identique
    //      entre la table détruite et la table créée. Elle recopierait aussi
    //      silencieusement toute colonne ajoutée plus tard.
    for (final table in kTablesC56V6) {
      // ⚠️ `version_contenu` n'entre dans la recopie QUE si une version a été
      //    établie pour cette table, c'est-à-dire si elle contenait au moins
      //    une ligne (voir `_verifierVersionsContenu`). La colonne est
      //    `NOT NULL` sans valeur par défaut : l'omettre pour une table VIDE
      //    est donc légitime — il n'y a aucune ligne à remplir — tandis que la
      //    mentionner sans valeur dans le `SELECT` déséquilibrerait la
      //    correspondance colonnes/valeurs et ferait échouer la migration.
      final version = versions[table];
      final colonnes = <String>[];
      final valeurs = <String>[];
      for (final c in _colonnesDe(table)) {
        if (c == 'version_contenu') {
          if (version == null) continue;
          colonnes.add(c);
          valeurs.add("'${_echapper(version)}'");
          continue;
        }
        colonnes.add(c);
        valeurs.add(c);
      }
      await d.execute(
        'INSERT INTO $table (${colonnes.join(', ')}) '
        'SELECT ${valeurs.join(', ')} FROM ${_nomSauvegardeV5(table)}',
      );
    }

    // ── 7. Contrôles APRÈS recopie, AVANT validation. ────────────────────
    //
    //   ⚠️ Un `integrity_check` ici ne remplace pas celui des tests : il
    //      transforme un défaut silencieux en échec de migration, donc en
    //      annulation. C'est la différence entre « la migration a produit une
    //      base incohérente » et « la migration a refusé ».
    final integrite = await d.rawQuery('PRAGMA integrity_check');
    final verdict =
        integrite.isEmpty ? 'inconnu' : '${integrite.first.values.first}';
    if (verdict != 'ok') {
      throw StateError(
        'refus de migration v6 : `PRAGMA integrity_check` rend « $verdict » '
        'après recopie. La migration est annulée ; la base reste dans son '
        'état d\'origine.',
      );
    }
    final orphelins = await d.rawQuery('PRAGMA foreign_key_check');
    if (orphelins.isNotEmpty) {
      throw StateError(
        'refus de migration v6 : `PRAGMA foreign_key_check` signale '
        '${orphelins.length} référence(s) orpheline(s) après recopie. La '
        'migration est annulée ; la base reste dans son état d\'origine.',
      );
    }

    // ── 8. Purge des sauvegardes : aucune structure temporaire résiduelle. ─
    for (final table in kTablesC56V6) {
      await d.execute('DROP TABLE ${_nomSauvegardeV5(table)}');
    }

    // ── 9. Version écrite DANS la même transaction que le DDL. ───────────
    await d.insert(
      'meta',
      <String, Object?>{
        'cle': 'version_schema',
        'valeur': '$kVersionSchemaV6',
        'maj_le': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  if (dansUneTransactionExistante) {
    await corps(db);
  } else {
    await db.transaction(corps);
  }
}

/// Nom de la table de sauvegarde temporaire d'une table v5.
String _nomSauvegardeV5(String table) => '_bak_v5_$table';

/// Échappe une valeur textuelle pour une insertion SQL littérale.
///
/// ⚠️ Utilisé UNIQUEMENT pour des constantes de code (`kVersionContenuV1`),
///    jamais pour une valeur venue de la base : les valeurs de la base sont
///    recopiées par référence de colonne (`SELECT c FROM ...`), ce qui les
///    transporte sans les réécrire et donc sans risque d'altération.
String _echapper(String v) => v.replaceAll("'", "''");

/// Colonnes recopiées, par table, dans l'ordre EXACT du DDL v6.
///
/// ⚠️ Cette table est la contrepartie explicite du « aucune étoile ». Elle est
///    confrontée au DDL par test : une colonne ajoutée au DDL sans être
///    ajoutée ici ferait échouer la recopie, ce qui est préférable à un
///    `INSERT` silencieusement incomplet.
const Map<String, List<String>> _colonnesParTableV6 = <String, List<String>>{
  'c56_contenu_parametres': <String>[
    'empreinte_contenu',
    'contenu',
    'version_contenu',
    'cree_le',
  ],
  'c56_pronostic_initial': <String>[
    'id',
    'cle_course',
    'cle_identite',
    'empreinte',
    'instant_t0',
    'heure_depart',
    'discipline',
    'discipline_normalisee',
    'nombre_partants',
    'numeros_analyses',
    'arrivee_groupes',
    'arrivee_definitive',
    'statut_course',
    'version_moteur',
    'version_schema',
    'contenu',
    'version_contenu',
    'cree_le',
  ],
  'c56_parametre_fige': <String>[
    'id',
    'id_pronostic_initial',
    'empreinte_contenu',
    'poids_effectifs',
    'poids_complets',
    'calibration',
    'min_s',
    'max_s',
    'range_s',
    'ratio_norme',
    'normalisation_effectuee',
    'motif_sortie',
    'cree_le',
  ],
  'c56_score_brut': <String>[
    'id',
    'id_pronostic_initial',
    'numero',
    'score_brut',
    'cree_le',
  ],
  'c56_score_normalise': <String>[
    'id',
    'id_pronostic_initial',
    'numero',
    'score_normalise',
    'rang_initial',
    'cree_le',
  ],
  'c56_actualisation': <String>[
    'id',
    'id_pronostic_initial',
    'instant_actualisation',
    'nombre_partants_actualise',
    'numeros_actualises',
    'champ_evolue',
    'contenu',
    'version_contenu',
    'cree_le',
  ],
  'c56_reference_externe': <String>[
    'id',
    'id_pronostic_initial',
    'auteur',
    'classement',
    'acquis_le',
    'heure_depart',
    'preuve_temporelle',
    'disponible_avant_t10',
    'marge_minutes',
    'libelle_source',
    'retenu',
    'motif_ecart',
    'empreinte_origine',
    'cree_le',
  ],
  'c56_verrou': <String>[
    'id',
    'id_pronostic_initial',
    'cible_t10',
    'instant_verrouillage',
    'etat',
    'cree_le',
  ],
};

List<String> _colonnesDe(String table) {
  final c = _colonnesParTableV6[table];
  if (c == null) {
    throw StateError(
      'refus de migration v6 : aucune liste de colonnes déclarée pour '
      '« $table ». Recopier à l\'aveugle détruirait la correspondance entre '
      'les colonnes d\'origine et les colonnes d\'arrivée.',
    );
  }
  return c;
}

/// Refuse si une identité nulle ou dupliquée empêche la contrainte v6.
///
/// ⚠️ Ces deux refus sont la contrepartie honnête de
///    `cle_identite TEXT NOT NULL UNIQUE` : la v5 autorisait NULL et les
///    doublons. Une base v5 qui en contient ne PEUT PAS devenir v6 sans qu'on
///    invente une identité ou qu'on supprime une ligne. On refuse, en nommant
///    les lignes fautives — jamais en les réparant d'office.
Future<void> _verifierIdentitesMigrables(DatabaseExecutor d) async {
  final nulles = await d.rawQuery(
    'SELECT COUNT(*) AS n FROM c56_pronostic_initial '
    'WHERE cle_identite IS NULL',
  );
  final nbNulles = (nulles.isEmpty ? 0 : (nulles.first['n'] as int?)) ?? 0;
  if (nbNulles > 0) {
    throw StateError(
      'refus de migration v6 : $kMotifRefusV6IdentiteNulle — $nbNulles '
      'ligne(s) de `c56_pronostic_initial` n\'ont pas d\'identité de course. '
      'La v6 exige `cle_identite NOT NULL` : la migration ne peut pas '
      'satisfaire la contrainte sans inventer une identité, ce qui est '
      'interdit. Aucune écriture n\'a été effectuée : la base est intacte. '
      'Ces lignes doivent être traitées explicitement avant de migrer.',
    );
  }

  final doublons = await d.rawQuery(
    'SELECT cle_identite, COUNT(*) AS n FROM c56_pronostic_initial '
    'GROUP BY cle_identite HAVING COUNT(*) > 1',
  );
  if (doublons.isNotEmpty) {
    final exemples = doublons
        .take(5)
        .map((r) => '${r['cle_identite']} ×${r['n']}')
        .join(', ');
    throw StateError(
      'refus de migration v6 : $kMotifRefusV6IdentiteDupliquee — '
      '${doublons.length} identité(s) apparaissent plusieurs fois '
      '($exemples). La v6 exige `cle_identite UNIQUE` : la migration ne peut '
      'pas satisfaire la contrainte sans supprimer une ligne, ce qui est '
      'interdit. Aucune écriture n\'a été effectuée : la base est intacte.',
    );
  }
}

/// Détermine la version de contenu de chaque table versionnée, ou refuse.
///
/// Rend une map `table → version`, SANS entrée pour les tables qui ne sont pas
/// versionnées (voir l'inventaire de l'en-tête).
Future<Map<String, String>> _verifierVersionsContenu(
  DatabaseExecutor d,
) async {
  final resultat = <String, String>{};
  for (final table in kTablesAvecVersionContenu) {
    // Toutes les tables versionnées portent une colonne `contenu` : c'est cette
    // enveloppe qui porte le champ de version.
    final lignes = await d.rawQuery('SELECT id_alias, contenu FROM ('
        'SELECT rowid AS id_alias, contenu FROM $table)');
    if (lignes.isEmpty) {
      // ⚠️ Table VIDE : aucune donnée ancienne à qui attribuer une version.
      //    On n'écrit donc AUCUNE version ici : la colonne est `NOT NULL`,
      //    mais il n'y a aucune ligne à remplir. La valeur servira aux
      //    écritures futures du producteur, qui la portera lui-même.
      continue;
    }
    final versions = <String>{};
    for (final ligne in lignes) {
      final v = versionDepuisContenu(ligne['contenu'] as String?);
      if (v == null) {
        throw StateError(
          'refus de migration v6 : $kMotifRefusV6VersionAbsente — une ligne '
          'de `$table` (rowid ${ligne['id_alias']}) porte un contenu '
          'sérialisé SANS champ de version `$kCleVersionDansContenu`. '
          'ARB-22 interdit d\'attribuer une version arbitraire à un contenu '
          'ancien : la migration refuse plutôt que de déclarer connu un '
          'format qu\'elle n\'a pas écrit. Aucune écriture n\'a été '
          'effectuée : la base est intacte.',
        );
      }
      if (!versionContenuConnue(v)) {
        throw StateError(
          'refus de migration v6 : $kMotifRefusV6VersionInconnue — une ligne '
          'de `$table` (rowid ${ligne['id_alias']}) déclare le format « $v », '
          'que ce code ne connaît pas (connus : '
          '${kVersionsContenuConnues.join(', ')}). ARB-22 exige de REFUSER '
          'une version inconnue au lieu de l\'interpréter avec des règles '
          'périmées. Aucune écriture n\'a été effectuée : la base est '
          'intacte.',
        );
      }
      versions.add(v);
    }
    if (versions.length != 1) {
      throw StateError(
        'refus de migration v6 : $kMotifRefusV6VersionInconnue — les lignes '
        'de `$table` déclarent ${versions.length} formats différents '
        '(${versions.join(', ')}). Une table ne peut pas recevoir une unique '
        'version par ligne sans arbitrer entre des contenus hétérogènes. '
        'Aucune écriture n\'a été effectuée : la base est intacte.',
      );
    }
    resultat[table] = versions.single;
  }
  return resultat;
}
