/// Schéma physique de la base structurée (SQLite).
///
/// Consigne §5 : SQLite pour les catégories volumineuses et structurées, avec
/// index, relations et écritures individuelles. Consigne D-17 : SQLite comme
/// technologie privilégiée, avec justification par compatibilité, fiabilité,
/// maintenance, transactions et testabilité.
///
/// Règles de conception appliquées ici :
///
/// 1. **Aucune donnée source n'est perdue.** Les tables qui reçoivent un contenu
///    d'origine (`courses`, `participations`, `rapports`, `bilans`,
///    `observations`) conservent le contenu brut dans une colonne texte. Une
///    migration ne remplace jamais l'original par une projection.
/// 2. **Aucun plafond.** Aucune table ne porte de limite de volume ni de purge
///    automatique (§11).
/// 3. **Aucune déduplication par date.** Les rapports sont identifiés par
///    empreinte de contenu (§13). La date reste un attribut indexé, jamais une
///    clé.
/// 4. **`fnum2` n'est jamais supprimé.** Il reste dans le contenu conservé ; la
///    version normalisée est une colonne séparée, ce qui rend la normalisation
///    réversible (§13).
/// 5. **Les références de bilan pointent la version EXACTE du rapport utilisé**
///    (§13), avec `ordre` pour préserver ordre et multiplicité.
/// 6. **Les ratings ELO conservent leur clé d'origine verbatim** (`id`), de
///    sorte que la valeur restaurée est identique bit à bit (§12).
library;

import 'package:sqflite/sqflite.dart'
    show ConflictAlgorithm, Database, DatabaseExecutor;

import 'schema_v5_c56.dart';
import 'schema_v6_c56.dart' show migrerVersV6;

/// Version du schéma. Toute évolution incrémente cette valeur et ajoute les
/// instructions de migration correspondantes.
///
/// ★ É4-C §8.1 (autorisation explicite) — 4 → 5. La v5 est **purement
///   additive** : huit tables `c56_*` sont ajoutées, aucune table existante
///   n'est modifiée, recréée ni supprimée. Voir `schema_v5_c56.dart`.
///
/// ★ ARB-46 (LOT 2, autorisation explicite) — 5 → 6. La v6 est **ciblée** :
///   elle reconstruit les huit tables `c56_*` pour porter
///   `cle_identite TEXT NOT NULL UNIQUE`, supprime l'index `idx_c56_pi_identite`
///   devenu redondant, et versionne explicitement les contenus sérialisés
///   (ARB-22). **Aucune des 18 tables historiques n'est touchée.** Voir
///   `schema_v6_c56.dart` et `migrerVersV6`.
const int kVersionSchema = 6;

/// Instructions de création, dans l'ordre d'exécution.
const List<String> kInstructionsCreation = <String>[
  // ---------------------------------------------------------------- métadonnées
  '''
CREATE TABLE meta (
  cle     TEXT PRIMARY KEY,
  valeur  TEXT NOT NULL,
  maj_le  TEXT NOT NULL
)
''',

  // ------------------------------------------------------------------- chevaux
  // Identité permanente (§7). `nom_normalise` est un attribut, pas une preuve.
  '''
CREATE TABLE chevaux (
  id                TEXT PRIMARY KEY,
  nom_normalise     TEXT NOT NULL,
  nom_affichage     TEXT NOT NULL,
  niveau_identite   TEXT NOT NULL,
  id_fournisseur    TEXT,
  annee_naissance   INTEGER,
  sexe              TEXT,
  cree_le           TEXT NOT NULL,
  maj_le            TEXT NOT NULL
)
''',
  'CREATE INDEX idx_chevaux_nom ON chevaux(nom_normalise)',
  // Un identifiant fournisseur attesté ne peut désigner qu'un seul cheval.
  // L'unicité est partielle (les identifiants internes provisoires n'en ont pas).
  'CREATE UNIQUE INDEX idx_chevaux_fournisseur ON chevaux(id_fournisseur) '
      'WHERE id_fournisseur IS NOT NULL',

  // Alias : un nom corrigé ou une graphie différente n'est jamais une fusion
  // automatique, mais une trace conservée (D-11, §7).
  '''
CREATE TABLE chevaux_alias (
  id_cheval       TEXT NOT NULL,
  alias_normalise TEXT NOT NULL,
  provenance      TEXT NOT NULL,
  cree_le         TEXT NOT NULL,
  PRIMARY KEY (id_cheval, alias_normalise),
  FOREIGN KEY (id_cheval) REFERENCES chevaux(id) ON DELETE RESTRICT
)
''',
  'CREATE INDEX idx_alias_nom ON chevaux_alias(alias_normalise)',

  // Entités nommées : jockeys, drivers, entraîneurs, hippodromes.
  // Le rôle sépare jockey et driver (§9) : un même patronyme peut exercer les
  // deux, et un hippodrome n'est pas une personne.
  '''
CREATE TABLE entites_nommees (
  id             TEXT PRIMARY KEY,
  role           TEXT NOT NULL,
  nom_normalise  TEXT NOT NULL,
  nom_affichage  TEXT NOT NULL,
  cree_le        TEXT NOT NULL
)
''',
  'CREATE UNIQUE INDEX idx_entites_role_nom '
      'ON entites_nommees(role, nom_normalise)',

  // ------------------------------------------------------------------- courses
  // Fait hippique authentique. `empreinte_source` permet de détecter qu'une
  // nouvelle réponse PMU est identique à celle déjà connue (§10) sans relire
  // le contenu complet.
  '''
CREATE TABLE courses (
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
)
''',
  'CREATE INDEX idx_courses_date ON courses(date_course)',
  'CREATE INDEX idx_courses_date_reunion ON courses(date_course, reunion)',
  'CREATE INDEX idx_courses_discipline ON courses(discipline)',
  'CREATE INDEX idx_courses_hippodrome ON courses(hippodrome)',
  'CREATE INDEX idx_courses_empreinte ON courses(empreinte_source)',
  // ★ v3 — identité VALIDÉE `date + réunion + course`, SANS hippodrome.
  //
  //   `id` reste la clé technique (mécanisme `Identifiants.cleCourse`, qui
  //   inclut l'hippodrome) ; `cle_identite` est la clé de RAPPROCHEMENT.
  //   L'index est UNIQUE : il est donc MÉCANIQUEMENT impossible que deux
  //   lignes représentent la même course. Si deux producteurs décrivent la
  //   même course avec des graphies d'hippodrome différentes, le second
  //   `INSERT` est refusé au lieu de créer un doublon silencieux.
  'CREATE UNIQUE INDEX idx_courses_identite '
      'ON courses(cle_identite) WHERE cle_identite IS NOT NULL',
  // ★ v4 — L'IDENTITÉ VALIDÉE DEVIENT UNE CONTRAINTE DE LA TABLE.
  //
  //   DÉFAUT MESURÉ, ET POURQUOI `cle_identite` NE SUFFISAIT PAS.
  //   La contrainte `UNIQUE(date_course, reunion, course, hippodrome)` inclut
  //   l'HIPPODROME. Or la source PMU publie elle-même DEUX graphies du même
  //   lieu (mesuré le 28/11/2026) :
  //       libelleCourt = 'VINCENNES'
  //       libelleLong  = 'HIPPODROME DE PARIS-VINCENNES'
  //   Deux producteurs qui choisissent l'une ou l'autre obtenaient donc deux
  //   lignes légitimes au regard de cette contrainte, pour UNE seule course.
  //
  //   MESURE des clés techniques pour cette course unique :
  //       VINCENNES                     -> co_8061a014b66c619e
  //       PARIS-VINCENNES               -> co_5249d819969bd4f4
  //       HIPPODROME DE PARIS-VINCENNES -> co_0aeb0dbec56ba3ae
  //       (hippodrome vide ou absent)   -> co_ec570566fd3eea0f
  //   ⇒ QUATRE clés techniques pour UNE course.
  //
  //   L'index UNIQUE sur `cle_identite` ne protège que les lignes écrites
  //   depuis la v3 : une ligne ANTÉRIEURE (cle_identite NULL) échappe à la
  //   contrainte, et le producteur suivant en crée une seconde.
  //
  //   CET INDEX FERME LA PORTE AU NIVEAU DE LA TABLE : trois colonnes, aucune
  //   graphie, aucune clé calculée. C'est l'identité validée
  //   `date + réunion + course` rendue mécaniquement infalsifiable.
  'CREATE UNIQUE INDEX idx_courses_identite_naturelle '
      'ON courses(date_course, reunion, course)',

  // ------------------------------------------------------------- participations
  // Le contexte (discipline, terrain, poids, place) vit ici, pas sur le cheval
  // (D-19). `nom_cheval_brut` est conservé même quand l'identité est résolue :
  // c'est la trace qui permet de contester une résolution.
  '''
CREATE TABLE participations (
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
)
''',
  'CREATE INDEX idx_part_course ON participations(id_course)',
  'CREATE INDEX idx_part_cheval ON participations(id_cheval)',
  'CREATE INDEX idx_part_jockey ON participations(id_jockey)',
  'CREATE INDEX idx_part_entraineur ON participations(id_entraineur)',

  // -------------------------------------------------------------- performances
  // Performance individuelle authentique issue du PMU (une ligne par
  // participation passée reconnue). Distincte de la participation : elle peut
  // exister sans que la course correspondante soit connue en détail (§8).
  '''
CREATE TABLE performances (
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
)
''',
  'CREATE INDEX idx_perf_cheval ON performances(id_cheval)',
  'CREATE INDEX idx_perf_date ON performances(date_perf)',
  'CREATE INDEX idx_perf_discipline ON performances(discipline)',

  // ------------------------------------------------------- observations locales
  // Connaissance NON rediffusée par le PMU (cote horodatée, composition connue
  // à un instant donné). Sa perte est irréversible : conservation permanente.
  '''
CREATE TABLE observations (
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
)
''',
  'CREATE INDEX idx_obs_course ON observations(id_course)',
  'CREATE INDEX idx_obs_type ON observations(type)',
  'CREATE INDEX idx_obs_horodatage ON observations(horodatage)',

  // --------------------------------------------------------------- ratings ELO
  // `id` = clé d'origine verbatim (« NOM|DISCIPLINE »), ce qui garantit que la
  // valeur restaurée est exactement celle d'avant migration (§12).
  // `id_cheval` reste NULLABLE : un rating d'identité non résolue est conservé
  // et jamais supprimé (D-20).
  '''
CREATE TABLE elo_ratings (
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
)
''',
  'CREATE INDEX idx_elo_discipline ON elo_ratings(discipline)',
  'CREATE INDEX idx_elo_cheval ON elo_ratings(id_cheval)',
  'CREATE INDEX idx_elo_nom ON elo_ratings(nom_normalise)',

  // États d'apprentissage ELO (marqueurs de format, registre, horodatage).
  // Conservés tels quels : aucune valeur n'est recalculée ni fusionnée.
  '''
CREATE TABLE elo_etats (
  cle     TEXT PRIMARY KEY,
  valeur  TEXT NOT NULL,
  maj_le  TEXT NOT NULL
)
''',

  // ------------------------------------------------------------------ rapports
  // Identifié par l'empreinte de son CONTENU, jamais par sa date (§13).
  // `contenu` = contenu d'origine intégral (donc `fnum2` inclus).
  // `contenu_normalise` = projection réversible destinée à la comparaison.
  '''
CREATE TABLE rapports (
  id                TEXT PRIMARY KEY,
  date_rapport      TEXT NOT NULL,
  empreinte         TEXT NOT NULL UNIQUE,
  schema_version    INTEGER NOT NULL DEFAULT 1,
  contenu           TEXT NOT NULL,
  contenu_normalise TEXT NOT NULL,
  taille_origine    INTEGER NOT NULL,
  cree_le           TEXT NOT NULL
)
''',
  'CREATE INDEX idx_rapports_date ON rapports(date_rapport)',
  'CREATE INDEX idx_rapports_schema ON rapports(schema_version)',

  // Une ligne par copie physique rencontrée, toutes sources confondues
  // (collection principale, bilans hebdomadaires, bilans mensuels). C'est la
  // preuve de redondance qui autorise, et seulement ensuite, l'élimination des
  // copies excédentaires (§13).
  '''
CREATE TABLE rapports_sources (
  empreinte  TEXT NOT NULL,
  source     TEXT NOT NULL,
  position   INTEGER NOT NULL DEFAULT -1,
  chemin     TEXT,
  cree_le    TEXT NOT NULL,
  PRIMARY KEY (empreinte, source, position)
)
''',
  'CREATE INDEX idx_rapports_sources_source ON rapports_sources(source)',

  // -------------------------------------------------------------------- bilans
  // Agrégats historiques conservés. La référence vers un rapport vise une
  // EMPREINTE, donc une version exacte : un bilan ne repointe jamais vers la
  // dernière version disponible (§13).
  '''
CREATE TABLE bilans (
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
)
''',
  'CREATE INDEX idx_bilans_type ON bilans(type)',
  'CREATE INDEX idx_bilans_periode ON bilans(periode_debut, periode_fin)',

  // Références d'un bilan vers les versions exactes de rapports utilisées.
  // `ordre` conserve l'ordre et la multiplicité, qui influencent les résultats.
  '''
CREATE TABLE bilans_references (
  id_bilan   TEXT NOT NULL,
  role       TEXT NOT NULL,
  empreinte  TEXT NOT NULL,
  ordre      INTEGER NOT NULL,
  PRIMARY KEY (id_bilan, role, ordre),
  FOREIGN KEY (id_bilan) REFERENCES bilans(id) ON DELETE RESTRICT
)
''',
  'CREATE INDEX idx_bilans_ref_empreinte ON bilans_references(empreinte)',

  // ---------------------------------------------------------------- pronostics
  // Pronostic figé. `resultat_officiel` non nul ⇒ conservation permanente.
  // Aucune colonne de score n'est recalculée par la migration (§3, §17).
  '''
CREATE TABLE pronostics (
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
)
''',
  'CREATE INDEX idx_pronostics_date ON pronostics(date_course)',
  'CREATE INDEX idx_pronostics_archive ON pronostics(archive)',
  'CREATE INDEX idx_pronostics_resultat ON pronostics(resultat_officiel)',

  // ------------------------------------------------------------- données financières
  '''
CREATE TABLE tickets (
  id         TEXT PRIMARY KEY,
  date_ticket TEXT,
  contenu    TEXT NOT NULL,
  empreinte  TEXT NOT NULL,
  cree_le    TEXT NOT NULL,
  UNIQUE (empreinte)
)
''',
  'CREATE INDEX idx_tickets_date ON tickets(date_ticket)',

  // ------------------------------------------------------------------- conflits
  // Trace des divergences rencontrées (identité, état d'apprentissage, valeur
  // divergente). Un conflit n'est jamais résolu silencieusement (§16, D-24) :
  // il est conservé pour traitement explicite.
  '''
CREATE TABLE conflits (
  id             TEXT PRIMARY KEY,
  categorie      TEXT NOT NULL,
  cle_entite     TEXT,
  description    TEXT NOT NULL,
  valeur_locale  TEXT,
  valeur_distante TEXT,
  resolution     TEXT NOT NULL DEFAULT 'en_attente',
  cree_le        TEXT NOT NULL
)
''',
  'CREATE INDEX idx_conflits_categorie ON conflits(categorie)',
  'CREATE INDEX idx_conflits_resolution ON conflits(resolution)',

  // ------------------------------------------------------------------ journal
  // Trace des opérations de migration, restauration et sauvegarde. Permet la
  // reprise après interruption et l'idempotence (§14).
  '''
CREATE TABLE journal_operations (
  id           TEXT PRIMARY KEY,
  operation    TEXT NOT NULL,
  etape        TEXT NOT NULL,
  statut       TEXT NOT NULL,
  detail       TEXT,
  horodatage   TEXT NOT NULL
)
''',
  'CREATE INDEX idx_journal_operation ON journal_operations(operation)',
];

/// Tables dont le contenu est **permanent** : aucune purge automatique n'est
/// autorisée. Cette liste est vérifiée par les tests.
const List<String> kTablesPermanentes = <String>[
  'chevaux',
  'chevaux_alias',
  'entites_nommees',
  'courses',
  'participations',
  'performances',
  'observations',
  'elo_ratings',
  'elo_etats',
  'rapports',
  'rapports_sources',
  'bilans',
  'bilans_references',
  'tickets',
  'conflits',
];

/// Tables dont une partie est purgable selon une règle **explicite**.
/// Seuls les pronostics sans résultat officiel sont concernés (§11).
const List<String> kTablesAPurgeExplicite = <String>['pronostics'];

/// Migration de schéma EXPLICITE, additive et idempotente.
///
/// §14 : « Migration idempotente ». Cette fonction est donc rejouable sans
/// effet supplémentaire, et ne supprime ni ne réécrit aucune donnée existante.
///
/// DÉFAUT RÉEL QUE LA v2 CORRIGE (mesuré, non supposé) : la table
/// `performances` de la v1 ne portait ni la DISTANCE ni l'ÉTAT DU TERRAIN.
/// Or ce sont précisément les deux informations dont les critères ont besoin
/// (`scoreDistanceSpecialite` compare à ±100 m ; `scoreTerrain` compare l'état
/// du terrain). Sans ces colonnes, le corpus local n'aurait pu alimenter les
/// critères qu'en dégradant la donnée (« distance 0 » ou « terrain vide »),
/// c'est-à-dire en produisant des valeurs fausses présentées comme réelles.
/// Les deux colonnes sont donc ajoutées AVANT tout raccordement.
///
/// Aucune donnée n'est perdue : `ALTER TABLE ... ADD COLUMN` préserve les
/// lignes existantes, et la valeur par défaut est `NULL`, ce qui distingue
/// « non publié » de « 0 » (§9).
///
/// ★ ARB-46 (LOT 2, §3 de la consigne) — REFUS EXPLICITE D'UN DOWNGRADE.
///
///   ── DÉFAUT MESURÉ, AVANT CETTE GARDE ─────────────────────────────────
///
///   `[MESURÉ]` (preuves D1.a, D2.a-d de `test/audit/l2_e2_downgrade_sqflite_test.dart`)
///   ouvrir avec `version: 6` une base portant `user_version = 7` :
///
///     · ne lève **AUCUNE** exception ;
///     · **n'appelle pas** `onUpgrade` (donc cette fonction n'était jamais
///       atteinte : aucune garde placée ici ne pouvait protéger quoi que ce
///       soit) ;
///     · **réécrit silencieusement** `PRAGMA user_version` à 6 ;
///     · laisse `meta.version_schema` annoncer **7**.
///
///   La base se retrouvait donc dans un état **incohérent** : version SQLite 6,
///   métadonnée 7, schéma réel 7. Au démarrage suivant (version 6 == version
///   lue en fichier), sqflite n'ouvrait plus aucune transaction : la base
///   restait figée dans cet état, et toute écriture ultérieure s'appuyait sur
///   un schéma que ce code ne connaît pas.
///
///   ── CAUSE, LUE DANS LA SOURCE ET NON SUPPOSÉE ────────────────────────
///
///   `sqflite_common-2.5.6/lib/src/database_mixin.dart` :
///     · l.1145 `else if (options.version! < oldVersion)` n'exécute
///       `onDowngrade` **que s'il est non nul** ;
///     · l.1159 `if (oldVersion != options.version) await setVersion(...)`
///       s'exécute **inconditionnellement** ensuite.
///
///   Le dépôt ne déclarait aucun `onDowngrade` : la branche était donc vide, et
///   `setVersion` réécrivait la version. **Ce n'est pas un comportement
///   interne inévitable** : la sonde D1.b mesure qu'un `onDowngrade` qui lève
///   laisse version ET données intactes. Le défaut était donc **accessible
///   depuis notre application**, et il est corrigé au point d'ouverture.
///
///   ── CE QUE CETTE GARDE EST, ET CE QU'ELLE N'EST PAS ───────────────────
///
///   C'est une **seconde barrière**, redondante avec `onDowngrade` : elle
///   protège même si l'ouverture d'un futur appelant oubliait `onDowngrade`.
///   Elle ne remplace pas la première, elle la double. Les deux sont requises,
///   et les preuves D2.e/D2.f mesurent le chemin de production réel.
Future<void> migrerSchema(Database db, int ancienne, int nouvelle) async {
  // ── 0. Refus AVANT tout : une version FUTURE n'est pas rétrogradable.
  //      Placé en tête pour couvrir tout appelant direct de `migrerSchema`
  //      (outils, tests, restaurateur), indépendamment des options
  //      d'ouverture.
  final lectureVersion = await db.rawQuery('PRAGMA user_version');
  final versionSurDisque =
      (lectureVersion.isEmpty ? 0 : (lectureVersion.first.values.first as int?)) ??
          0;
  if (versionSurDisque > kVersionSchema) {
    throw StateError(
      'migration refusée : la base déclare le schéma v$versionSurDisque, '
      'alors que ce code implémente v$kVersionSchema. Une base écrite par une '
      'version PLUS RÉCENTE de l\'application n\'est jamais rétrogradée : son '
      'schéma peut décrire les mêmes tables avec une sémantique différente. '
      'Aucune écriture n\'a été effectuée, aucune version n\'a été modifiée : '
      'la base et ses données sont intactes. Utilisez la version de '
      'l\'application qui a produit cette base.',
    );
  }

  if (ancienne >= nouvelle) return;

  if (ancienne < 2) {
    // v1 → v2 : colonnes manquantes de `performances`. Ajout idempotent :
    // on vérifie d'abord la présence réelle de la colonne, car une migration
    // interrompue puis rejouée doit produire exactement le même résultat.
    final colonnes = await db.rawQuery('PRAGMA table_info(performances)');
    final existantes = colonnes
        .map((c) => (c['name'] as String?) ?? '')
        .toSet();
    if (!existantes.contains('distance')) {
      await db.execute('ALTER TABLE performances ADD COLUMN distance INTEGER');
    }
    if (!existantes.contains('etat_terrain')) {
      await db.execute(
          'ALTER TABLE performances ADD COLUMN etat_terrain TEXT');
    }
  }

  if (ancienne < 3) {
    // v2 → v3 : identité VALIDÉE `date + réunion + course`.
    //
    // L'ajout de colonne est ADDITIF : aucune ligne existante n'est supprimée
    // ni réécrite, et `cle_identite` reste NULL pour les courses déjà
    // conservées tant que le producteur ne les revoit pas. C'est volontaire :
    // on ne recalcule PAS rétroactivement une identité (§ « aucune
    // recomputation rétroactive »). Les lignes anciennes restent lisibles par
    // `id`, et leur `cle_identite` sera renseignée à la prochaine observation
    // de la même course.
    final colonnesCourses =
        await db.rawQuery('PRAGMA table_info(courses)');
    final existantesCourses = colonnesCourses
        .map((c) => (c['name'] as String?) ?? '')
        .toSet();
    if (!existantesCourses.contains('cle_identite')) {
      await db.execute(
          'ALTER TABLE courses ADD COLUMN cle_identite TEXT');
    }
    await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS '
        'idx_courses_identite ON courses(cle_identite) '
        'WHERE cle_identite IS NOT NULL');
  }

  if (ancienne < 4) {
    // v3 → v4 : l'identité VALIDÉE devient une contrainte de TABLE.
    //
    //  DÉFAUT MESURÉ QUE CETTE MIGRATION CORRIGE.
    //  `UNIQUE(date_course, reunion, course, hippodrome)` inclut l'hippodrome,
    //  et la source PMU publie elle-même deux graphies du même lieu (mesuré :
    //  'VINCENNES' et 'HIPPODROME DE PARIS-VINCENNES'). Deux lignes pouvaient
    //  donc représenter une seule course.
    //
    //  ⚠️ CETTE MIGRATION NE PEUT PAS ÊTRE ADDITIVE : elle ajoute une
    //     contrainte. Il faut donc d'abord VÉRIFIER qu'aucun doublon ne la
    //     viole, et échouer explicitement plutôt que de supprimer des lignes.
    //     On ne détruit JAMAIS de connaissance (§ « aucune perte de données »).
    final List<Map<String, Object?>> doublons = await db.rawQuery(
      'SELECT date_course, reunion, course, COUNT(*) AS n '
      'FROM courses GROUP BY date_course, reunion, course HAVING n > 1',
    );
    if (doublons.isNotEmpty) {
      // On ne supprime rien : on le signale. L'index ne sera pas créé, et
      // l'application continuera de fonctionner avec les lignes existantes.
      // Ce message est une CONSTANTE (pas de `print` de production) : il est
      // porté par la table `meta` pour être consultable par un diagnostic.
      await db.insert(
        'meta',
        <String, Object?>{
          'cle': 'index_identite_naturelle_differe',
          'valeur': '${doublons.length} identité(s) en doublon, '
              'index non créé, aucune ligne supprimée',
          'maj_le': DateTime.now().toUtc().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } else {
      await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS '
          'idx_courses_identite_naturelle '
          'ON courses(date_course, reunion, course)');
    }
  }

  // ★ É4-C §8.3 — La v5 est appelée ICI, en dernier, après toutes les
  //   migrations antérieures. Elle reçoit `ancienne` (et non `nouvelle`) :
  //   c'est la version de DÉPART qui décide s'il y a quelque chose à faire,
  //   exactement comme les blocs ci-dessus. `dansUneTransactionExistante:
  //   true` parce que `onUpgrade` de sqflite ouvre déjà la transaction — voir
  //   la documentation de `migrerVersV5` (piège du blocage mesuré dans la
  //   source de `sqflite_common`).
  await migrerVersV5(
    db,
    ancienne,
    dansUneTransactionExistante: true,
  );

  // ★ ARB-46 (LOT 2) — La v6 est appelée APRÈS la v5, et dans la MÊME
  //   transaction. L'ordre est porteur de sens : la v6 reconstruit les tables
  //   que la v5 vient de créer. Sur une base v4, les deux s'enchaînent donc en
  //   une seule passe (v4 → v5 → v6), ce qui rend le chemin v4 → v6 identique
  //   au chemin v5 → v6 et évite une seconde ouverture de base.
  //
  //   ⚠️ `ancienne` est passée telle quelle : c'est bien la version de DÉPART
  //      qui décide, comme pour les blocs précédents.
  //   ⚠️ `nouvelle` est transmise pour que `migrerVersV6` puisse se retirer
  //      quand l'appelant migre délibérément vers une version antérieure — les
  //      preuves historiques du LOT 1 le font, et elles doivent continuer de
  //      mesurer la v5 telle qu'elle était.
  await migrerVersV6(
    db,
    ancienne,
    nouvelle,
    dansUneTransactionExistante: true,
  );

  final maintenant = DateTime.now().toUtc().toIso8601String();
  await db.insert(
    'meta',
    <String, Object?>{
      'cle': 'version_schema',
      'valeur': '$nouvelle',
      'maj_le': maintenant,
    },
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
}

/// ★ É4-C §8.3 à §8.6 — MIGRATION v4 → v5, ADDITIVE ET TRANSACTIONNELLE.
///
/// ── CE QUE CETTE FONCTION FAIT, ET RIEN DE PLUS ─────────────────────────
///
///   Elle crée les huit tables `c56_*` décrites dans `schema_v5_c56.dart`,
///   dans **une seule transaction**, puis met à jour la ligne
///   `meta.version_schema`. Elle ne lit, ne réécrit et ne supprime **aucune**
///   ligne des 18 tables existantes.
///
/// ── POURQUOI UNE TRANSACTION EXPLICITE, ALORS QUE sqflite EN OUVRE DÉJÀ UNE
///
///   `onUpgrade` de sqflite est exécuté dans une transaction, mais une
///   transaction **implicite** ne donne pas la garantie que la version de
///   l'utilisateur (`PRAGMA user_version`) soit écrite au même moment que le
///   DDL. §8.6 exige que `user_version` revienne à 4 **après un échec
///   provoqué** : c'est la transaction explicite qui rend cette promesse
///   vérifiable, et non une convention.
///
/// ── §8.8 — AUCUN DOWNGRADE DESTRUCTIF ──────────────────────────────────
///
///   ⚠️ `onDatabaseDowngradeDelete` n'est utilisé NULLE part dans ce dépôt
///      (mesuré par test). Une base écrite par une version PLUS RÉCENTE que
///      l'application courante n'est **jamais** supprimée ni recréée : la
///      migration refuse, avec un diagnostic explicite, et la base reste
///      intacte. Refuser est réversible ; supprimer ne l'est pas.
///
///   ⚠️ CE QUE CELA NE PROTÈGE PAS, ET QU'IL FAUT DIRE : les APK déjà
///      distribuées ne sont pas protégées rétroactivement. Une APK ancienne
///      qui ouvrirait une base v5 ne peut pas être corrigée par ce code — elle
///      n'en contient pas la version. La protection vaut pour les versions
///      qui embarquent ce fichier, et pour elles seules.
Future<void> migrerVersV5(
  Database db,
  int ancienne, {
  List<String>? instructions,
  bool dansUneTransactionExistante = false,
}) async {
  if (ancienne >= kVersionSchemaV5) return;

  // ── 0. LE CORPS DE LA MIGRATION, PRIS TEL QUEL, SANS TRANSACTION PROPRE.
  //
  //   ★ POINT TECHNIQUE VÉRIFIÉ DANS LA SOURCE, ET NON SUPPOSÉ.
  //
  //   `sqflite_common-2.5.6/lib/sqlite_api.dart:311-321` documente, à propos
  //   de `Database.transaction` :
  //
  //       « DON'T use the database object in a transaction
  //         await database.execute('CREATE TABLE Test2 ...');
  //         // this will deadlock! »
  //
  //   Autrement dit, lorsqu'un appelant est DÉJÀ dans une transaction (c'est
  //   le cas de `onUpgrade`, que sqflite enveloppe), toute utilisation de
  //   l'OBJET `Database` — et non du `Transaction` — provoque un blocage.
  //   `inTransaction` n'existe pas sur `Database` (mesuré : absent de
  //   `sqlite_api.dart`), il n'y a donc AUCUN moyen de le deviner à
  //   l'exécution. Le statut est par conséquent DÉCLARÉ par l'appelant :
  //     · `dansUneTransactionExistante: true`  ⇒ appelée depuis `onUpgrade`
  //       (via `migrerSchema`) : on rejoint la transaction de sqflite et on
  //       n'en ouvre surtout pas une seconde ;
  //     · `false` (défaut) ⇒ appelée directement (test, outil) : on ouvre
  //       NOUS-MÊMES la transaction, seule façon d'obtenir la garantie
  //       « DDL et version ensemble » hors de `onUpgrade`.
  Future<void> corps(DatabaseExecutor d) async {
    // ── 1. Le contrôle de downgrade est fait AVANT toute écriture.
    //
    //   ⚠️ On interroge `PRAGMA user_version`, pas `ancienne` : c'est la valeur
    //      RÉELLEMENT portée par le fichier. Si elle est supérieure à la
    //      version que ce code sait produire, le fichier vient d'une version
    //      plus récente de l'application. On refuse SANS RIEN TOUCHER.
    //
    //   ⚠️ CE CONTRÔLE EST INDÉPENDANT DE `onDatabaseDowngradeDelete` : la
    //      fabrique n'est jamais configurée pour supprimer (mesuré par §8.8).
    //      Ce refus-ci est une seconde barrière, placée dans le code de
    //      migration lui-même, qui ne dépend d'aucune option d'ouverture.
    final lecture = await d.rawQuery('PRAGMA user_version');
    final surDisque =
        (lecture.isEmpty ? 0 : (lecture.first.values.first as int?)) ?? 0;
    if (surDisque > kVersionSchemaV5) {
      throw StateError(
        'refus de migration : la base est en v$surDisque, ce code '
        'implémente v$kVersionSchemaV5. Aucune table supprimée, aucune ligne '
        "modifiée. Une version plus récente de l'application est requise.",
      );
    }

    // ── 2. Création des huit tables, idempotente.
    for (final instruction in (instructions ?? kInstructionsCreationV5)) {
      await d.execute(instruction);
    }

    // ── 3. La version est écrite DANS la même transaction que le DDL.
    //   Si une instruction ci-dessus lève, la transaction est annulée : le DDL
    //   ET la version reviennent ensemble à leur état antérieur. C'est ce que
    //   §8.6 demande de démontrer à plusieurs points d'échec.
    await d.insert(
      'meta',
      <String, Object?>{
        'cle': 'version_schema',
        'valeur': '$kVersionSchemaV5',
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

