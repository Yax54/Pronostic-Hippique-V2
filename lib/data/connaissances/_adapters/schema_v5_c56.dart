// ═══════════════════════════════════════════════════════════════════════════
//  ★ CHANTIER 56 / É4-C §8.5 — DDL DES HUIT TABLES `c56_*` (SCHÉMA v5)
//
//  ⚠️ CE FICHIER EST ADDITIF : il ne modifie, ne recrée et ne supprime AUCUNE
//     des 18 tables de la v4. Les instructions ci-dessous ne contiennent que
//     des `CREATE TABLE` et des `CREATE INDEX`, tous en `IF NOT EXISTS`.
//
//  ⚠️ POURQUOI `IF NOT EXISTS` PARTOUT : §14 exige une migration IDEMPOTENTE.
//     Une migration interrompue puis rejouée doit produire exactement le même
//     résultat. Un `CREATE TABLE` nu échouerait au second passage et
//     laisserait la transaction en échec — donc un retour arrière alors que
//     rien n'était cassé.
//
//  ⚠️ CE QUI N'EST **PAS** FAIT ICI, VOLONTAIREMENT :
//     · aucune `ALTER TABLE` sur une table v4 (la migration v5 est purement
//       additive) ;
//     · aucune `DROP` ;
//     · aucun `DELETE` ;
//     · aucune recopie de données : v5 n'infère rien des tables existantes.
//
//  Source du DDL : `docs/PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` §3.2.1,
//  avec les corrections S1, S2, S3 et Q5 déjà intégrées (§3.2.2).
// ═══════════════════════════════════════════════════════════════════════════
library;

/// Version du schéma que ce fichier réalise.
const int kVersionSchemaV5 = 5;

/// Les huit tables ajoutées par la v5, dans l'ordre de création.
///
/// ⚠️ L'ORDRE N'EST PAS DÉCORATIF : `c56_parametre_fige` référence
///    `c56_pronostic_initial` et `c56_contenu_parametres`. SQLite accepte une
///    FK vers une table non encore créée, mais l'ordre rend le DDL lisible et
///    la vérification de cohérence plus simple.
const List<String> kTablesC56 = <String>[
  'c56_contenu_parametres',
  'c56_pronostic_initial',
  'c56_parametre_fige',
  'c56_score_brut',
  'c56_score_normalise',
  'c56_actualisation',
  'c56_reference_externe',
  'c56_verrou',
];

/// Instructions de création de la v5, idempotentes par construction.
const List<String> kInstructionsCreationV5 = <String>[
  // ─── 1. Contenu des paramètres : L'OBJET UNIQUE (S1) ─────────────────────
  //
  //  ⚠️ IMMUABILITÉ : `contenu` n'est jamais mis à jour. Une correction
  //     produit une NOUVELLE empreinte, donc une NOUVELLE ligne. La contrainte
  //     est portée par le fait qu'aucune méthode d'UPDATE n'existe ; le
  //     schéma la rend lisible.
  '''
CREATE TABLE IF NOT EXISTS c56_contenu_parametres (
  empreinte_contenu  TEXT PRIMARY KEY,
  contenu            TEXT NOT NULL,
  cree_le            TEXT NOT NULL
)
''',

  // ─── 2. Pronostic initial (S3 : états d'arrivée séparés) ────────────────
  '''
CREATE TABLE IF NOT EXISTS c56_pronostic_initial (
  id                    TEXT PRIMARY KEY,
  cle_course            TEXT NOT NULL,
  cle_identite          TEXT,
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
  cree_le               TEXT NOT NULL,
  UNIQUE (empreinte)
)
''',
  'CREATE INDEX IF NOT EXISTS idx_c56_pi_cle '
      'ON c56_pronostic_initial(cle_course)',
  'CREATE INDEX IF NOT EXISTS idx_c56_pi_identite '
      'ON c56_pronostic_initial(cle_identite)',
  'CREATE INDEX IF NOT EXISTS idx_c56_pi_t0 '
      'ON c56_pronostic_initial(instant_t0)',

  // ─── 3. Paramètres figés : la RÉFÉRENCE (S1 : aucun UNIQUE sur le contenu)
  //
  //  ⚠️ `empreinte_contenu` est une FK, PAS unique : deux courses distinctes
  //     peuvent légitimement partager les mêmes paramètres. L'unicité porte
  //     sur `id_pronostic_initial` — un pronostic n'a qu'un jeu de paramètres
  //     figés, et c'est ce qui rend le verrou opposable.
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

  // ─── 4. Scores bruts : LE VERROU ────────────────────────────────────────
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
  cree_le                   TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial)
    REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT
)
''',
  'CREATE INDEX IF NOT EXISTS idx_c56_act_pi '
      'ON c56_actualisation(id_pronostic_initial)',

  // ─── 7. Références externes : instantané minimal, SANS FK (S2) ──────────
  //
  //  ⚠️ `empreinte_origine` est une TRACE d'audit, PAS une FK. Une FK vers une
  //     table purgeable soit casse à la purge, soit la bloque
  //     (`ON DELETE RESTRICT`). Mesuré et documenté en S2.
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
