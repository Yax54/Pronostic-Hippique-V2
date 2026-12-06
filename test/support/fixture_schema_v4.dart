// ═══════════════════════════════════════════════════════════════════════
//  FIXTURE v4 — DDL FIGÉ, INDÉPENDANT DU SCHÉMA DE PRODUCTION
//
//  ⚠️ CE FICHIER NE DOIT JAMAIS IMPORTER `schema_sqlite.dart`, NI CONNAÎTRE
//     UNE SEULE TABLE `c56_*`. C'est la condition de non-circularité de la
//     preuve §8.7 (« neuve v5 ≡ migrée v5 ») : si la fixture v4 était
//     produite par le schéma courant, la comparaison porterait la v5 sur
//     elle-même.
//
//  ⚠️ CE DDL EST CELUI DE LA v4, COPIÉ TEL QUEL, ET IL NE DOIT PLUS BOUGER.
//     Une v6 de production ne doit PAS modifier ce fichier : une migration
//     se vérifie contre le schéma HISTORIQUE, pas contre le schéma courant.
// ═══════════════════════════════════════════════════════════════════════

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Instructions de création de la v4, dans leur ordre d'origine.
const List<String> kInstructionsCreationV4 = <String>[
  '''CREATE TABLE meta (
  cle     TEXT PRIMARY KEY,
  valeur  TEXT NOT NULL,
  maj_le  TEXT NOT NULL
)''',
  '''CREATE TABLE chevaux (
  id                TEXT PRIMARY KEY,
  nom_normalise     TEXT NOT NULL,
  nom_affichage     TEXT NOT NULL,
  niveau_identite   TEXT NOT NULL,
  id_fournisseur    TEXT,
  annee_naissance   INTEGER,
  sexe              TEXT,
  cree_le           TEXT NOT NULL,
  maj_le            TEXT NOT NULL
)''',
  '''CREATE TABLE chevaux_alias (
  id_cheval       TEXT NOT NULL,
  alias_normalise TEXT NOT NULL,
  provenance      TEXT NOT NULL,
  cree_le         TEXT NOT NULL,
  PRIMARY KEY (id_cheval, alias_normalise),
  FOREIGN KEY (id_cheval) REFERENCES chevaux(id) ON DELETE RESTRICT
)''',
  '''CREATE TABLE entites_nommees (
  id             TEXT PRIMARY KEY,
  role           TEXT NOT NULL,
  nom_normalise  TEXT NOT NULL,
  nom_affichage  TEXT NOT NULL,
  cree_le        TEXT NOT NULL
)''',
  '''CREATE TABLE courses (
  id               TEXT PRIMARY KEY,
  date_course      TEXT NOT NULL,
  reunion          INTEGER NOT NULL,
  course           INTEGER NOT NULL,
  hippodrome       TEXT NOT NULL DEFAULT '',  libelle          TEXT,
  discipline       TEXT,
  distance         INTEGER,
  categorie        TEXT,
  etat_terrain     TEXT,
  type_piste       TEXT,
  nb_participants  INTEGER,
  arrivee          TEXT,
  statut           TEXT NOT NULL DEFAULT 'connue',
  source           TEXT NOT NULL,
  charge_brute     TEXT,
  empreinte_source TEXT,
  -- ★ v3 — identité VALIDÉE `date + réunion + course` (sans hippodrome).
  --   Clé de RAPPROCHEMENT entre producteurs ; `id` reste la clé technique.
  cle_identite     TEXT,
  cree_le          TEXT NOT NULL,
  maj_le           TEXT NOT NULL,
  UNIQUE (date_course, reunion, course, hippodrome)
)''',
  '''CREATE TABLE participations (
  id                TEXT PRIMARY KEY,
  id_course         TEXT NOT NULL,
  id_cheval         TEXT,
  nom_cheval_brut   TEXT NOT NULL,
  numero_programme  INTEGER NOT NULL,
  id_jockey         TEXT,
  id_entraineur     TEXT,
  nom_jockey_brut   TEXT,
  nom_entraineur_brut TEXT,
  discipline        TEXT,
  place_officielle  INTEGER,
  place_depart      INTEGER,
  poids_kg          REAL,
  reduction_km      REAL,
  gains_carriere    REAL,
  gains_annee       REAL,
  musique           TEXT,
  deferre           TEXT,
  charge_brute      TEXT,
  cree_le           TEXT NOT NULL,
  maj_le            TEXT NOT NULL,
  UNIQUE (id_course, numero_programme),
  FOREIGN KEY (id_course) REFERENCES courses(id) ON DELETE RESTRICT
)''',
  '''CREATE TABLE performances (
  id               TEXT PRIMARY KEY,
  id_cheval        TEXT,
  nom_cheval_brut  TEXT NOT NULL,
  discipline       TEXT,
  date_perf        TEXT,
  hippodrome       TEXT,
  place            INTEGER,
  reduction_km     REAL,
  gains            REAL,
  distance         INTEGER,
  etat_terrain     TEXT,
  musique          TEXT,
  source           TEXT NOT NULL,
  charge_brute     TEXT,
  cree_le          TEXT NOT NULL,
  UNIQUE (id_cheval, date_perf, hippodrome, source)
)''',
  '''CREATE TABLE observations (
  id          TEXT PRIMARY KEY,
  type        TEXT NOT NULL,
  id_course   TEXT,
  id_cheval   TEXT,
  horodatage  TEXT NOT NULL,
  contenu     TEXT NOT NULL,
  empreinte   TEXT NOT NULL,
  source      TEXT NOT NULL,
  cree_le     TEXT NOT NULL,
  UNIQUE (empreinte)
)''',
  '''CREATE TABLE elo_ratings (
  id             TEXT PRIMARY KEY,
  nom_origine    TEXT NOT NULL,
  nom_normalise  TEXT NOT NULL,
  discipline     TEXT NOT NULL,
  rating         REAL NOT NULL,
  nb             INTEGER NOT NULL,
  var            REAL NOT NULL,
  id_cheval      TEXT,
  cree_le        TEXT NOT NULL,
  maj_le         TEXT NOT NULL,
  UNIQUE (nom_normalise, discipline)
)''',
  '''CREATE TABLE elo_etats (
  cle     TEXT PRIMARY KEY,
  valeur  TEXT NOT NULL,
  maj_le  TEXT NOT NULL
)''',
  '''CREATE TABLE rapports (
  id                TEXT PRIMARY KEY,
  date_rapport      TEXT NOT NULL,
  empreinte         TEXT NOT NULL UNIQUE,
  schema_version    INTEGER NOT NULL DEFAULT 1,
  contenu           TEXT NOT NULL,
  contenu_normalise TEXT NOT NULL,
  taille_origine    INTEGER NOT NULL,
  cree_le           TEXT NOT NULL
)''',
  '''CREATE TABLE rapports_sources (
  empreinte  TEXT NOT NULL,
  source     TEXT NOT NULL,
  position   INTEGER NOT NULL DEFAULT -1,
  chemin     TEXT,
  cree_le    TEXT NOT NULL,
  PRIMARY KEY (empreinte, source, position)
)''',
  '''CREATE TABLE bilans (
  id              TEXT PRIMARY KEY,
  type            TEXT NOT NULL,
  periode_debut   TEXT,
  periode_fin     TEXT,
  annee           INTEGER,
  mois            INTEGER,
  semaine         INTEGER,
  contenu         TEXT NOT NULL,
  empreinte       TEXT NOT NULL,
  schema_version  INTEGER NOT NULL DEFAULT 1,
  cree_le         TEXT NOT NULL,
  UNIQUE (empreinte)
)''',
  '''CREATE TABLE bilans_references (
  id_bilan   TEXT NOT NULL,
  role       TEXT NOT NULL,
  empreinte  TEXT NOT NULL,
  ordre      INTEGER NOT NULL,
  PRIMARY KEY (id_bilan, role, ordre),
  FOREIGN KEY (id_bilan) REFERENCES bilans(id) ON DELETE RESTRICT
)''',
  '''CREATE TABLE pronostics (
  id                 TEXT PRIMARY KEY,
  cle_course         TEXT,
  date_course        TEXT,
  contenu            TEXT NOT NULL,
  empreinte          TEXT NOT NULL,
  resultat_officiel  TEXT,
  archive            INTEGER NOT NULL DEFAULT 0,
  cree_le            TEXT NOT NULL,
  maj_le             TEXT NOT NULL,
  UNIQUE (empreinte)
)''',
  '''CREATE TABLE tickets (
  id         TEXT PRIMARY KEY,
  date_ticket TEXT,
  contenu    TEXT NOT NULL,
  empreinte  TEXT NOT NULL,
  cree_le    TEXT NOT NULL,
  UNIQUE (empreinte)
)''',
  '''CREATE TABLE conflits (
  id             TEXT PRIMARY KEY,
  categorie      TEXT NOT NULL,
  cle_entite     TEXT,
  description    TEXT NOT NULL,
  valeur_locale  TEXT,
  valeur_distante TEXT,
  resolution     TEXT NOT NULL DEFAULT 'en_attente',
  cree_le        TEXT NOT NULL
)''',
  '''CREATE TABLE journal_operations (
  id           TEXT PRIMARY KEY,
  operation    TEXT NOT NULL,
  etape        TEXT NOT NULL,
  statut       TEXT NOT NULL,
  detail       TEXT,
  horodatage   TEXT NOT NULL
)''',
  'CREATE INDEX idx_chevaux_nom ON chevaux(nom_normalise)',
  'CREATE UNIQUE INDEX idx_chevaux_fournisseur ON chevaux(id_fournisseur) WHERE id_fournisseur IS NOT NULL',
  'CREATE INDEX idx_alias_nom ON chevaux_alias(alias_normalise)',
  'CREATE UNIQUE INDEX idx_entites_role_nom ON entites_nommees(role, nom_normalise)',
  'CREATE INDEX idx_courses_date ON courses(date_course)',
  'CREATE INDEX idx_courses_date_reunion ON courses(date_course, reunion)',
  'CREATE INDEX idx_courses_discipline ON courses(discipline)',
  'CREATE INDEX idx_courses_hippodrome ON courses(hippodrome)',
  'CREATE INDEX idx_courses_empreinte ON courses(empreinte_source)',
  'CREATE UNIQUE INDEX idx_courses_identite ON courses(cle_identite) WHERE cle_identite IS NOT NULL',
  'CREATE UNIQUE INDEX idx_courses_identite_naturelle ON courses(date_course, reunion, course)',
  'CREATE INDEX idx_part_course ON participations(id_course)',
  'CREATE INDEX idx_part_cheval ON participations(id_cheval)',
  'CREATE INDEX idx_part_jockey ON participations(id_jockey)',
  'CREATE INDEX idx_part_entraineur ON participations(id_entraineur)',
  'CREATE INDEX idx_perf_cheval ON performances(id_cheval)',
  'CREATE INDEX idx_perf_date ON performances(date_perf)',
  'CREATE INDEX idx_perf_discipline ON performances(discipline)',
  'CREATE INDEX idx_obs_course ON observations(id_course)',
  'CREATE INDEX idx_obs_type ON observations(type)',
  'CREATE INDEX idx_obs_horodatage ON observations(horodatage)',
  'CREATE INDEX idx_elo_discipline ON elo_ratings(discipline)',
  'CREATE INDEX idx_elo_cheval ON elo_ratings(id_cheval)',
  'CREATE INDEX idx_elo_nom ON elo_ratings(nom_normalise)',
  'CREATE INDEX idx_rapports_date ON rapports(date_rapport)',
  'CREATE INDEX idx_rapports_schema ON rapports(schema_version)',
  'CREATE INDEX idx_rapports_sources_source ON rapports_sources(source)',
  'CREATE INDEX idx_bilans_type ON bilans(type)',
  'CREATE INDEX idx_bilans_periode ON bilans(periode_debut, periode_fin)',
  'CREATE INDEX idx_bilans_ref_empreinte ON bilans_references(empreinte)',
  'CREATE INDEX idx_pronostics_date ON pronostics(date_course)',
  'CREATE INDEX idx_pronostics_archive ON pronostics(archive)',
  'CREATE INDEX idx_pronostics_resultat ON pronostics(resultat_officiel)',
  'CREATE INDEX idx_tickets_date ON tickets(date_ticket)',
  'CREATE INDEX idx_conflits_categorie ON conflits(categorie)',
  'CREATE INDEX idx_conflits_resolution ON conflits(resolution)',
  'CREATE INDEX idx_journal_operation ON journal_operations(operation)'
];

/// Crée une base v4 NEUVE dans [chemin], sans passer par le code de
/// production : aucune migration, aucun `onUpgrade`, aucun schéma v5.
Future<Database> creerBaseV4(String chemin) async {
  final db = await databaseFactoryFfi.openDatabase(
    chemin,
    options: OpenDatabaseOptions(
      version: 4,
      onCreate: (d, _) async {
        for (final instruction in kInstructionsCreationV4) {
          await d.execute(instruction);
        }
      },
    ),
  );
  return db;
}
