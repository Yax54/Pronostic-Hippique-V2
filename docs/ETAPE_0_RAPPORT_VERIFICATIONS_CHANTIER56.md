# ÉTAPE 0 — RAPPORT DE VÉRIFICATIONS TECHNIQUES — CHANTIER 56

**Date :** 2026-12-03
**Nature :** vérifications et consolidation documentaire. **Aucune ligne de `lib/` ou `test/` modifiée.**
**Branche :** `main` · **HEAD :** `ff76f3d46bb20176040821541ddae6b1513c1e2a`
**Autorisation :** É0 uniquement. **Aucun passage à É1.**

### Convention d'étiquetage

`[MESURÉ]` constaté avec référence de ligne · `[DÉRIVÉ]` déduction explicite · `[DÉCLARÉ]` affirmé · `[HYPOTHÈSE]` non démontré · `[CORRIGÉ]` rectification · `[NON MESURABLE]`

---

# 1. BILAN DE PRISE EN COMPTE DES ARBITRAGES S1 À S5 ET V

| # | Votre décision | Intégration | Conséquence sur le plan |
|---|---|---|---|
| **S1** | Unicité de l'empreinte, avec vérification du périmètre | **A révélé une erreur de conception dans mon schéma v2** — §2.1 | Schéma corrigé : séparation contenu / référence |
| **S2** | Protection des données référencées ; sinon instantané minimal immuable | **Résolu** — §2.2 | Schéma corrigé : instantané minimal, plus de FK vers une table purgable |
| **S3** | Type réel de `ordreArrivee` | **Résolu — mon type était trop vague** — §2.3 | `TEXT` → trois colonnes typées |
| **S4** | Migration additive **groupée** | **Retenu** — §2.4 | Une seule migration, `kVersionSchema` 4 → 5 |
| **S5** | Contrôle obligatoire de l'état statique | **Résolu** — §3 | Aucune correction appliquée ; mesure seulement |
| **V** | **V-A** : la persistance avant son utilisation | **Retenu** — §5 | É0 → É1 → **É4** → É2 → É3 → É5 → É6…É12 |

---

# 2. RÉSULTATS DES VÉRIFICATIONS TECHNIQUES

## 2.1 S1 — Le périmètre de l'unicité : mon schéma v2 était faux `[CORRIGÉ]`

### Ce que j'avais écrit

```sql
c56_parametre_fige
  id_pronostic_initial TEXT NOT NULL
  empreinte_contenu    TEXT NOT NULL UNIQUE    ← ICI
```

### Pourquoi c'est faux `[DÉRIVÉ]`

`UNIQUE` sur une colonne de `c56_parametre_fige` est **global à la table**. Conséquence : si deux courses différentes (par exemple deux courses de même discipline le même jour, avant tout apprentissage) produisent des paramètres strictement identiques, la **seconde insertion échoue**.

Cela viole directement trois de vos conditions :

- « Ne jamais empêcher la conservation de plusieurs pronostics ayant un classement ou des scores identiques » ;
- « Ne jamais confondre deux pronostics de courses différentes » ;
- « Une contrainte UNIQUE est acceptable **uniquement si sa portée correspond effectivement à l'objet qui doit être unique** ».

**L'objet qui doit être unique n'est pas le paramètre figé — c'est le CONTENU des paramètres.**

### Correction retenue `[DÉRIVÉ]`

Deux tables au lieu d'une. La contrainte porte sur le contenu, jamais sur la référence.

```
c56_contenu_parametres            ← l'objet unique
  empreinte_contenu  TEXT PRIMARY KEY
  contenu            TEXT NOT NULL
  cree_le            TEXT NOT NULL

c56_parametre_fige                ← la référence, PAS unique
  id                      TEXT PRIMARY KEY
  id_pronostic_initial    TEXT NOT NULL
  empreinte_contenu       TEXT NOT NULL   -- FK, AUCUN UNIQUE
  ...
```

`[DÉRIVÉ]` **Les trois identités sont désormais distinctes**, comme vous l'exigez :

| Identité | Support |
|---|---|
| Identité d'une **course** | `cle_course` (`Identifiants.cleCourse`) + `cle_identite` (`cleCourseIdentite`) |
| Identité d'un **pronostic** | `c56_pronostic_initial.empreinte` (unique : deux pronostics identiques **de même course** se dédupliquent) |
| Identité d'un **instantané de paramètres** | `c56_contenu_parametres.empreinte_contenu` (unique **par contenu**, partageable entre courses) |

### Le précédent existe déjà dans le code `[MESURÉ]`

`schema_sqlite.dart` emploie exactement ce motif d'unicité **à portée restreinte** :

| Ligne | Index |
|---|---|
| `:63` | `CREATE UNIQUE INDEX idx_chevaux_fournisseur ON chevaux(id_fournisseur) WHERE …` |
| `:138` | `CREATE UNIQUE INDEX idx_courses_identite … WHERE cle_identite IS NOT NULL` |
| `:165` | `CREATE UNIQUE INDEX idx_courses_identite_naturelle …` |

`[DÉRIVÉ]` L'unicité partielle est un **motif validé du projet**, pas une invention. La correction s'y conforme.

### Immutabilité des instantanés mutualisés `[DÉRIVÉ]`

Vos exigences « garantir l'immuabilité » et « ne jamais modifier rétroactivement un instantané partagé » se satisfont par la règle déjà écrite du projet (`schema_sqlite.dart:9-24`, principe 1) : **ajout seul, aucun `UPDATE`**.

`[DÉRIVÉ]` Une correction de paramètre crée un **nouveau** `empreinte_contenu`. L'ancien reste, intact, et les pronostics qui le référencent continuent de le référencer. **Aucune écriture de mise à jour n'est autorisée sur `c56_contenu_parametres`.**

### Verdict S1

**Unicité ACCEPTÉE, mais déplacée vers `c56_contenu_parametres`.** La mutualisation est **préparée** (la structure la permet) sans être **activée** (aucun dédoublonnage n'est implémenté en É2).

`[DÉRIVÉ]` Conforme à votre « Ne pas mettre en œuvre une mutualisation complexe sans bénéfice démontré » : le gain reste `[NON MESURABLE]` avant constitution du corpus.

## 2.2 S2 — Références externes et purge : la FK était le mauvais choix `[CORRIGÉ]`

### Ce que j'avais écrit

```sql
c56_reference_externe
  empreinte_pronostic_ext TEXT NOT NULL   -- référence vers pronostics.empreinte
```

### Le risque mesuré

| Fait | Référence |
|---|---|
| `pronostics` est dans `kTablesAPurgeExplicite` | `schema_sqlite.dart:450` |
| Purge prévue à 90 jours pour les pronostics **sans** résultat | `politiques_conservation.dart:165-176` |
| `resultat_officiel` **n'a aucun écrivain** | §2.7 ci-dessous |

`[DÉRIVÉ]` Une référence vers une ligne purgeable est une **référence qui peut casser**. Exactement ce que vous interdisez : « Une purge ne doit jamais casser une référence nécessaire à l'exploitation d'un pronostic conservé. »

### Ce qui protégerait — et ce qui ne protège pas

`[MESURÉ]` L'intégrité référentielle **est active** : `PRAGMA foreign_keys = ON` (`depot_sqlite.dart:154`), et les FK existantes emploient toutes `ON DELETE RESTRICT` (`schema_sqlite.dart:75`, `:196`, `:354`).

`[DÉRIVÉ]` Conséquence en deux temps :

1. **Aucune suppression en cascade non désirée** — votre exigence est satisfaite **structurellement** : `RESTRICT` interdit la cascade.
2. **Mais** `RESTRICT` bloque la purge : une ligne `pronostics` référencée par `c56_reference_externe` **ne pourrait plus être supprimée**, ce qui figerait indéfiniment des pronostics **sans** résultat officiel — contraire à votre politique.

`[DÉRIVÉ]` **La FK est donc le mauvais outil ici** : elle protège en bloquant, là où il faut protéger en rendant la référence inutile.

### Solution retenue : instantané minimal et immuable — votre seconde branche

Vous écrivez : « Si cette protection ne peut pas être garantie correctement, proposer la conservation d'un instantané minimal et immuable des informations réellement utilisées. »

**Cette branche est retenue.** Justification mesurée : les trois usages que vous nommez exigent un **petit nombre de champs**, pas la copie du contenu.

| Usage que vous exigez | Champs strictement nécessaires |
|---|---|
| Reproduire les calculs | `classement` (liste des numéros) |
| Vérifier la disponibilité temporelle | `acquisLe`, `heureDepart`, `preuveTemporelle` |
| Évaluer ultérieurement les coefficients externes | `auteur` (indépendance), `classement`, `retenu` |

`[DÉRIVÉ]` **Six champs, pas le contenu entier.** Conforme à votre « Ne pas recopier systématiquement l'intégralité des données externes ».

```
c56_reference_externe
  id                    TEXT PRIMARY KEY
  id_pronostic_initial  TEXT NOT NULL          -- FK, ON DELETE RESTRICT (vers c56, jamais purgé)
  auteur                TEXT NOT NULL          -- indépendance de l'avis
  classement            TEXT NOT NULL          -- JSON List<int>, tel que publié
  acquis_le             TEXT NOT NULL
  heure_depart          TEXT                   -- null = inconnu
  preuve_temporelle     TEXT NOT NULL
  disponible_avant_t10  INTEGER                -- 1/0/NULL
  marge_minutes         INTEGER                -- heureDepart - acquisLe
  libelle_source        TEXT NOT NULL          -- provenance, pour l'audit
  retenu                INTEGER NOT NULL
  motif_ecart           TEXT
  empreinte_origine     TEXT NOT NULL          -- empreinte d'origine, TRACE non contraignante
  cree_le               TEXT NOT NULL
```

`[DÉRIVÉ]` **`empreinte_origine` est une trace, PAS une clé étrangère.** Elle permet l'audit et le rapprochement, **sans créer de dépendance** : la purge de `pronostics` ne casse rien.

### Les six vérifications que vous demandez

| # | Vérification | Résultat |
|---|---|---|
| 1 | Intégrité référentielle | `[MESURÉ]` `PRAGMA foreign_keys = ON` actif ; FK internes `c56_*` en `RESTRICT` |
| 2 | Conséquences des suppressions | `[DÉRIVÉ]` Aucune cascade possible ; la purge de `pronostics` n'affecte **aucune** ligne `c56_*` |
| 3 | Sauvegardes / restaurations | `[MESURÉ]` `backup_service.dart:411` énumère les clés ; les tables `c56_*` devront y être vérifiées (test d'É4) |
| 4 | Conservation après résultat officiel | `[MESURÉ]` `pronostics_archives` : `conservationPermanente: true` (`politiques_conservation.dart:178-186`) |
| 5 | Résultats officiels **tardifs** | `[MESURÉ]` `chaine_financiere_officielle.dart:250-275` gère la transition `provisoireDevenueDefinitive` (`:399`) |
| 6 | Absence de suppression en cascade | `[DÉRIVÉ]` Garantie par `RESTRICT` + absence de `ON DELETE CASCADE` dans le schéma |

`[DÉRIVÉ]` **Verdict S2 :** la solution ne propose **aucune nouvelle règle métier**. Elle **supprime** une dépendance fragile et **trace** l'origine sans la contraindre. La politique de conservation reste celle du §17.3 (Q4).

## 2.3 S3 — Le type réel de `ordreArrivee` : mon `TEXT` était trop vague `[CORRIGÉ]`

### Le fait mesuré

`[MESURÉ]` **Il n'existe aucune racine `ordreArrivee` dans `ZtCourse` ni `ZtPartant`.** `ordreArrivee` est un champ **du JSON PMU au niveau de la course**, lu par `arrivee_officielle_service.dart`.

`[MESURÉ]` Sa nature, documentée `arrivee_officielle_service.dart:40-44` :

> « `ordreArrivee` est **NATIVEMENT** un `List<List<int>>` : un groupe de plusieurs numéros signifie « ex æquo à ce rang ». »

`[MESURÉ]` Le modèle porte **deux** représentations (`zt_models.dart:30`, `:43`) :

| Champ | Type | Propriété |
|---|---|---|
| `arriveeOfficielle` | `List<int>` | **APLATISSEMENT** — ne peut pas représenter deux ex æquo : `[5,7]` et `[7,5]` y sont indiscernables (`:36-43`) |
| `arriveeGroupes` | `List<List<int>>?` | Structure **exacte**, groupes préservés |

`[MESURÉ]` `zt_models.dart:39-43` : « `null` = groupes **NON CONNUS** (aucune donnée, ou structure invalide). **Ne jamais en déduire une absence d'ex æquo.** »

### Les états réels, mesurés dans le lecteur

`[MESURÉ]` `lireOrdreArrivee` (`arrivee_officielle_service.dart:659-682`) retourne `null` si :

- absent (`brut is! List`) ;
- vide (`brut.isEmpty`) ;
- un groupe n'est pas une liste, ou est vide ;
- un numéro n'est pas un entier > 0.

`[MESURÉ]` Docstring `:621-628` : « Retourne `null` — et n'invente rien — si : le statut n'est pas `ARRIVEE_DEFINITIVE_COMPLETE` ; `ordreArrivee` est absent, vide, ou n'est pas une liste de listes ; un rang contient un numéro qui n'est pas un entier > 0 ; un rang est vide ; la date de la course n'est pas lisible dans `courseKey`. »

`[MESURÉ]` États distincts disponibles :

| État | Source | Représentation |
|---|---|---|
| Arrivée **définitive complète** | `estArriveeDefinitiveComplete` (`:630-636`) | groupes présents |
| Arrivée **provisoire** | `arriveeDefinitive == false` (`resultat_officiel_repository.dart:258`) | `estProvisoire` |
| Définition **inconnue** | `arriveeDefinitive == null` (`:275`) | `estDefinitiveInconnue` |
| Arrivée **absente / vide / malformée** | `lireOrdreArrivee` → `null` | `null` |
| Course **annulée** | statut (mécanisme existant) | à vérifier en É2 |

### Correction du schéma `[DÉRIVÉ]`

Une seule colonne `etat_ordre_arrivee TEXT` **confondait cinq états distincts** — exactement ce que vous interdisez : « Ne pas assimiler automatiquement deux états différents. »

Trois colonnes typées les séparent :

```
arrivee_groupes      TEXT     -- JSON List<List<int>>, NULL = groupes NON CONNUS
arrivee_definitive   INTEGER  -- 1 = définitive, 0 = provisoire, NULL = inconnue
statut_course        TEXT     -- statut PMU tel que publié
```

`[DÉRIVÉ]` **`NULL` et `'[]'` restent distincts** : `NULL` = inconnu, `'[]'` n'est **jamais** écrit (car `lireOrdreArrivee` refuse une liste vide et rend `null`). Cette distinction est portée par le code existant, pas par une convention nouvelle.

`[DÉRIVÉ]` **`arriveeOfficielle` aplati n'est pas conservé** : il perd les ex æquo. Conserver l'aplati serait conserver une information **dégradée** — contraire au principe 1 de `schema_sqlite.dart`.

> **Votre réserve, enregistrée :** « La conservation de cet état à t₀ constitue une preuve **partielle** de non-fuite temporelle, et non une preuve suffisante à elle seule. » `[DÉRIVÉ]` Elle est donc un **indicateur parmi d'autres**, jamais un certificat. Les autres contrôles (É3 : disponibilité de chaque donnée) restent obligatoires.

## 2.4 S4 — Migration additive groupée

**Retenu : une migration groupée.**

`[MESURÉ]` Le mécanisme existe et est idempotent (`schema_sqlite.dart:468-515`) :

- `migrerSchema(db, ancienne, nouvelle)` avec retour immédiat si `ancienne >= nouvelle` ;
- vérification de présence avant chaque `ALTER` (`PRAGMA table_info`) ;
- `CREATE UNIQUE INDEX IF NOT EXISTS`.

`[MESURÉ]` `kVersionSchema = 4` (`:32`). **Cible : 5.**

**Contenu de la migration unique :** les 8 tables `c56_*` du §4, tous les index, dans le bloc `if (ancienne < 5)`.

`[DÉRIVÉ]` Vos neuf contrôles (installation neuve, migration depuis versions existantes, conservation, intégrité, sauvegardes, imports/exports, erreurs, absence d'application partielle, compatibilité purge) deviennent **les tests d'É4**. Aucun n'est exécuté ici.

`[DÉRIVÉ]` **Aucune modification destructive** : uniquement des `CREATE TABLE` et des `CREATE INDEX`. Aucun `ALTER` sur une table existante n'est nécessaire (le schéma `c56_*` est entièrement nouveau).

## 2.5 V — Ordre V-A, et vérification de la dépendance É1 → É4

**Vous demandez de vérifier que les opérations d'É1 ne dépendent pas de tables créées en É4.**

**Résultat : É1 NE DÉPEND PAS d'É4.** `[DÉRIVÉ]`

| Opération d'É1 | Table touchée | Créée par |
|---|---|---|
| Écrire `resultat_officiel` | `pronostics` | **schéma v1 (existant)** |
| Lire le pronostic à marquer | `pronostics` | **existant** |
| Lire le résultat officiel | `resultat_officiel_repository` (SharedPreferences, shards) | **existant** |

`[DÉRIVÉ]` **Aucune table `c56_*` n'est utilisée par É1.** Votre distinction est donc satisfaite sans aménagement : **la conception de la politique** (déjà validée) et **son raccordement technique** (É1) se font **entièrement sur l'existant**.

Votre ordre est donc **directement applicable** : **É0 → É1 → É4 → É2 → É3 → É5 → É6…É12.**

---

# 3. `_dernierDiagnosticDiscipline` — RÉSULTAT PRÉCIS

C'est le point que vous avez désigné comme **contrôle obligatoire**. Voici l'inventaire exhaustif.

## 3.1 Inventaire complet `[MESURÉ]`

`grep -rn "_dernierDiagnosticDiscipline\|dernierDiagnosticDiscipline" lib/ test/` — **5 lignes retournées, dans 2 fichiers**, correspondant à **3 sites distincts dans `lib/` + 1 site dans `test/`.**

| Ligne retournée | Site | Rôle |
|---|---|---|
| `ia_pronostic_engine.dart:44` | Site 1 | **Déclaration** : `static DiagnosticDiscipline? _dernierDiagnosticDiscipline;` |
| `ia_pronostic_engine.dart:47` | Site 2 (ligne 1/2) | **Getter public**, tête de signature : `static DiagnosticDiscipline? get dernierDiagnosticDiscipline =>` |
| `ia_pronostic_engine.dart:48` | Site 2 (ligne 2/2) | Suite du corps du getter : `_dernierDiagnosticDiscipline;` |
| `ia_pronostic_engine.dart:52` | Site 3 | **Écrivain** : affectation dans `_majDiagnosticDiscipline` |
| `d13_d16_d27_test.dart:166` | Site 4 | **Unique lecteur** de tout le dépôt, dans un test |

`[MESURÉ]` Le getter s'étendant sur deux lignes physiques (`:47` et `:48`), le nombre de **lignes** retournées par `grep` (5) diffère du nombre de **sites de code** (4). Aucune conclusion ne doit être tirée du nombre brut de lignes sans cette distinction.

`grep -rn "_majDiagnosticDiscipline" lib/ test/` — **3 occurrences :**

| Occurrence | Contexte |
|---|---|
| `:51` | Déclaration |
| `:71` | Appel dans `analyserCourse` |
| `:151` | Appel dans `analyserCourseAvecCriteres` |

## 3.2 Le résultat décisif

> **`[MESURÉ]` Le getter `dernierDiagnosticDiscipline` n'a AUCUN consommateur dans `lib/`.**

`[MESURÉ]` Ses seules occurrences sont sa déclaration (`:44`), sa définition (`:47-48`) et son écriture (`:52`). Aucun écran, aucun service, aucun outil de diagnostic ne l'appelle.

`[MESURÉ]` L'unique usage du getter est `test/data/connaissances/d13_d16_d27_test.dart:166` :

```dart
test('le diagnostic est exposé par le moteur après analyse', () {
  expect(IaPronosticEngine.dernierDiagnosticDiscipline, isNull,
      reason: 'aucune analyse n\'a encore eu lieu dans ce processus de test');
});
```

`[DÉRIVÉ]` **Ce test n'appelle pas le moteur** : il vérifie le contrat du champ à l'état initial. Il resterait vert même après introduction de l'analyse de contrôle, **à condition que le test s'exécute avant tout calcul** — ce qui est son cas.

## 3.3 Effets de bord : évaluation des quatre risques que vous nommez

| Risque | Évaluation | Justification |
|---|---|---|
| **Consommateurs** | **NUL** `[MESURÉ]` | Aucun dans `lib/` |
| **Écrasement entre deux analyses** | **RÉEL mais latent** `[DÉRIVÉ]` | Le registre est « dernier appel gagne ». Une analyse de contrôle intercalée écrase la valeur, mais **personne ne la lit** |
| **Concurrence** | **NUL** `[DÉRIVÉ]` | Dart exécute par isolate, mono-thread. `analyserCourse` est **synchrone** (`:63-122`, aucune `await`). Aucune entrelacement **pendant** un appel |
| **Perturbation du diagnostic du moteur initial** | **NUL sur le calcul** `[DÉRIVÉ]` | `_majDiagnosticDiscipline` n'alimente **que** le registre. `[MESURÉ]` Le diagnostic n'entre dans aucun score : `_calculerScoreBrutEtCriteres` (`:249-451`) ne le lit jamais |

`[DÉRIVÉ]` **Le calcul du diagnostic n'est pas perturbé** : il est recalculé à chaque appel depuis `course.type`, à partir de `diagnostiquerDiscipline` (`:52-57`). Seul le **registre mémorisé** est écrasé.

## 3.4 `extraireScoresCriteres` n'écrit PAS le registre `[MESURÉ]`

`:124-139` — `extraireScoresCriteres` appelle `_calculerScoreBrutEtCriteres` **sans** `_majDiagnosticDiscipline`. `[DÉRIVÉ]` Le registre est donc déjà **partiellement** isolé : un producteur sur quatre n'y touche pas. C'est un précédent utile.

## 3.5 Verdict S5 et solution proposée — **non appliquée**

**Verdict : aucun consommateur, donc aucun risque fonctionnel observable aujourd'hui. Le risque est latent.**

`[DÉRIVÉ]` Le risque se matérialiserait si un futur consommateur lisait le getter après une analyse de contrôle. **Ce n'est pas un risque inventé, c'est un risque non encore actif.**

**Solution proposée — à votre validation, NON appliquée :**

> La méthode sœur de contrôle **n'appelle pas `_majDiagnosticDiscipline`**. Elle construit son diagnostic par un appel **direct** à `diagnostiquerDiscipline(...)` (`diagnostic_alimentation.dart:130`), identique à celui de `:52-57`, **sans écrire le registre statique**.

`[DÉRIVÉ]` Propriétés de cette solution :

| Propriété | Vérification |
|---|---|
| Le comportement du moteur existant est **inchangé** | `analyserCourse` et `analyserCourseAvecCriteres` gardent leurs appels `:71` et `:151` |
| Aucun consommateur existant n'est affecté | `[MESURÉ]` il n'y en a aucun |
| Aucun nouvel état partagé n'est créé | Le contrôle n'écrit **rien** de statique |
| Le diagnostic du contrôle reste obtenu | Par appel direct, sans registre |
| Précédent dans le code | `extraireScoresCriteres` (`:124-139`) fait déjà sans |

`[DÉRIVÉ]` **Alternative écartée :** rendre le registre par-calcul (paramètre au lieu de statique) — cela **modifierait** `analyserCourse`, ce que Q1 interdit.

## 3.6 Ce que le test d'É2 devra mesurer `[DÉRIVÉ]`

Votre §8 l'exige : « Aucun nouvel état adaptatif ne doit être partagé de manière susceptible de perturber le fonctionnement normal de notre IA. »

Le test n°5 d'É2 devient donc **double** :

1. **Avant** la solution : mesurer que le registre est bien écrasé par une analyse de contrôle intercalée (le défaut latent est **documenté par la mesure**).
2. **Après** : mesurer que le registre est **inchangé** — et que `analyserCourse` continue de l'écrire normalement.

`[DÉRIVÉ]` Un risque non mesuré avant correction ne peut pas être déclaré corrigé.

---

# 4. SCHÉMA SQLITE CONSOLIDÉ

**Base de travail acceptée au §7 de votre message. Ce qui suit en est la version corrigée après S1, S2, S3.**

## 4.1 Le principe de séparation, rendu structurel

Votre §7 exige une « séparation absolue entre pronostics initiaux, pronostics ajustés, informations externes et apprentissage ». Elle est assurée par **quatre familles de tables disjointes** :

| Famille | Tables | Écrit par |
|---|---|---|
| **Pronostic initial** (figé) | `c56_pronostic_initial`, `c56_score_brut`, `c56_score_normalise` | É2 |
| **Paramètres de référence** | `c56_contenu_parametres`, `c56_parametre_fige` | É2 |
| **Actualisation** (pronostic ajusté) | `c56_actualisation`, `c56_verrou` | É5, É8 |
| **Information externe** | `c56_reference_externe` | É3 |
| **Apprentissage** | **Aucune table `c56_*`** | `IaMemoryService` (inchangé) |

`[DÉRIVÉ]` **Aucune table `c56_*` n'est lue ni écrite par un mécanisme d'apprentissage.** La séparation n'est pas une convention : elle est l'absence de chemin.

## 4.2 Les huit tables

```sql
-- ─── 1. Contenu des paramètres : L'OBJET UNIQUE (S1) ────────────────────
CREATE TABLE c56_contenu_parametres (
  empreinte_contenu  TEXT PRIMARY KEY,   -- sha256 normalisé (empreinte_contenu.dart)
  contenu            TEXT NOT NULL,      -- JSON, AJOUT SEUL, jamais d'UPDATE
  cree_le            TEXT NOT NULL
);
-- AUCUN index supplémentaire : PK suffit.
-- IMMUABILITÉ : aucune méthode d'UPDATE ne sera écrite. Une correction
--              produit une NOUVELLE empreinte.

-- ─── 2. Pronostic initial (S3 : trois colonnes d'arrivée distinctes) ─────
CREATE TABLE c56_pronostic_initial (
  id                  TEXT PRIMARY KEY,
  cle_course          TEXT NOT NULL,       -- Identifiants.cleCourse
  cle_identite        TEXT,                -- Identifiants.cleCourseIdentite (rapprochement)
  empreinte           TEXT NOT NULL,       -- contenu du pronostic
  instant_t0          TEXT NOT NULL,       -- ISO-8601 UTC
  heure_depart        TEXT,                -- null = inconnu, JAMAIS deviné
  discipline          TEXT NOT NULL,
  discipline_normalisee TEXT NOT NULL,
  nombre_partants     INTEGER NOT NULL,    -- Q5 : champ RÉEL analysé
  numeros_analyses    TEXT NOT NULL,       -- Q5 : JSON List<String>, identité réelle
  arrivee_groupes     TEXT,                -- S3 : JSON List<List<int>>, NULL = INCONNU
  arrivee_definitive  INTEGER,             -- S3 : 1 définitive / 0 provisoire / NULL inconnue
  statut_course       TEXT,                -- S3 : statut PMU tel que publié
  version_moteur      TEXT NOT NULL,
  version_schema      INTEGER NOT NULL,
  contenu             TEXT NOT NULL,       -- JSON : classement, labels, libellés
  cree_le             TEXT NOT NULL,
  UNIQUE (empreinte)
);
CREATE INDEX idx_c56_pi_cle      ON c56_pronostic_initial(cle_course);
CREATE INDEX idx_c56_pi_identite ON c56_pronostic_initial(cle_identite);
CREATE INDEX idx_c56_pi_t0       ON c56_pronostic_initial(instant_t0);

-- ─── 3. Paramètres figés : la RÉFÉRENCE (S1 : aucun UNIQUE ici) ─────────
CREATE TABLE c56_parametre_fige (
  id                    TEXT PRIMARY KEY,
  id_pronostic_initial  TEXT NOT NULL,
  empreinte_contenu     TEXT NOT NULL,     -- FK vers le contenu, PAS unique
  poids_effectifs       TEXT NOT NULL,     -- JSON : 19 clés RÉELLEMENT utilisées
  poids_complets        TEXT NOT NULL,     -- JSON : IaPoidsAdaptatifs.toJson()
  calibration           REAL NOT NULL,     -- IaCalibrationRegistry.value
  min_s                 REAL,
  max_s                 REAL,
  range_s               REAL,
  ratio_norme           REAL,
  normalisation_effectuee INTEGER NOT NULL, -- 0 = sortie anticipée
  motif_sortie          TEXT,              -- 'range<=1.0' | 'n<3' | ''
  cree_le               TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial) REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  FOREIGN KEY (empreinte_contenu)    REFERENCES c56_contenu_parametres(empreinte_contenu) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial)            -- UN pronostic a UN jeu de paramètres
);
CREATE INDEX idx_c56_pf_contenu ON c56_parametre_fige(empreinte_contenu);

-- ─── 4. Scores bruts : LE VERROU ────────────────────────────────────────
CREATE TABLE c56_score_brut (
  id                   TEXT PRIMARY KEY,
  id_pronostic_initial TEXT NOT NULL,
  numero               TEXT NOT NULL,
  score_brut           REAL NOT NULL,
  cree_le              TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial) REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial, numero)
);

-- ─── 5. Scores normalisés ───────────────────────────────────────────────
CREATE TABLE c56_score_normalise (
  id                   TEXT PRIMARY KEY,
  id_pronostic_initial TEXT NOT NULL,
  numero               TEXT NOT NULL,
  score_normalise      REAL NOT NULL,
  rang_initial         INTEGER NOT NULL,
  cree_le              TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial) REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial, numero)
);

-- ─── 6. Actualisations (Q5 : le champ peut évoluer) ─────────────────────
CREATE TABLE c56_actualisation (
  id                         TEXT PRIMARY KEY,
  id_pronostic_initial       TEXT NOT NULL,
  instant_actualisation      TEXT NOT NULL,   -- heure RÉELLE, jamais théorique
  nombre_partants_actualise  INTEGER NOT NULL,
  numeros_actualises         TEXT NOT NULL,   -- Q5 : JSON, identité à l'actualisation
  champ_evolue               INTEGER NOT NULL, -- 0/1 : comparé à t0
  contenu                    TEXT NOT NULL,
  cree_le                    TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial) REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT
);
CREATE INDEX idx_c56_act_pi ON c56_actualisation(id_pronostic_initial);

-- ─── 7. Références externes : instantané minimal, SANS FK (S2) ──────────
CREATE TABLE c56_reference_externe (
  id                   TEXT PRIMARY KEY,
  id_pronostic_initial TEXT NOT NULL,
  auteur               TEXT NOT NULL,
  classement           TEXT NOT NULL,      -- JSON List<int>, tel que publié
  acquis_le            TEXT NOT NULL,
  heure_depart         TEXT,               -- null = inconnu
  preuve_temporelle    TEXT NOT NULL,
  disponible_avant_t10 INTEGER,            -- 1/0/NULL
  marge_minutes        INTEGER,            -- heureDepart - acquisLe
  libelle_source       TEXT NOT NULL,
  retenu               INTEGER NOT NULL,
  motif_ecart          TEXT,
  empreinte_origine    TEXT NOT NULL,      -- TRACE d'audit, PAS une FK
  cree_le              TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial) REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial, auteur, classement)
);
CREATE INDEX idx_c56_ref_pi   ON c56_reference_externe(id_pronostic_initial);
CREATE INDEX idx_c56_ref_orig ON c56_reference_externe(empreinte_origine);

-- ─── 8. Verrou T−10 ─────────────────────────────────────────────────────
CREATE TABLE c56_verrou (
  id                   TEXT PRIMARY KEY,
  id_pronostic_initial TEXT NOT NULL,
  cible_t10            TEXT NOT NULL,
  instant_verrouillage TEXT NOT NULL,
  etat                 TEXT NOT NULL,   -- verrouille | actualisation_absente | course_annulee | reportee
  cree_le              TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial) REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial)
);
```

## 4.3 Ce que le schéma corrige par rapport à la v2

| # | Correction | Cause |
|---|---|---|
| 1 | `UNIQUE` déplacé de `c56_parametre_fige` vers `c56_contenu_parametres` | S1 : la portée ne correspondait pas à l'objet unique |
| 2 | FK vers `pronostics` **supprimée** ; `empreinte_origine` devient une trace | S2 : une FK vers une table purgable bloque ou casse |
| 3 | `etat_ordre_arrivee TEXT` → `arrivee_groupes` + `arrivee_definitive` + `statut_course` | S3 : cinq états étaient confondus |
| 4 | Ajout de `cle_identite` (`cleCourseIdentite`) | Rapprochement indépendant de la graphie de l'hippodrome |
| 5 | Ajout de `numeros_analyses` / `numeros_actualises` | Q5 : identité réelle des chevaux analysés |
| 6 | Ajout de `discipline_normalisee` | `poidsEffectifsPourDiscipline` normalise ; la discipline brute ne suffit pas |

`[DÉRIVÉ]` **Aucune colonne de statistiques.** §5.5 du plan fonctionnel : « ne pas stocker inutilement ». Les 10 objets du §3.4 restent couverts.

## 4.4 Ce qui reste à vérifier en É4 (non vérifié ici)

| # | Point |
|---|---|
| 1 | Frais d'écriture réels : 6 tables par pronostic ⇒ combien d'`INSERT` par course ? |
| 2 | `backup_service.dart:411` : les tables `c56_*` doivent-elles y être déclarées ? |
| 3 | `kTablesPermanentes` : `c56_*` doit-il y figurer (protection contre une purge future) ? |
| 4 | Taille réelle d'une ligne `c56_score_brut` × partants (É11) |

---

# 5. ORDRE DÉFINITIF DES ÉTAPES

## 5.1 L'ordre que vous avez retenu

```
É0  Vérifications techniques et validation du périmètre          ✔ FAIT
É1  Conservation, purge, raccordement du résultat officiel
É4  Migration additive groupée du socle SQLite (v4 → v5)
É2  Capture et conservation des données de référence à t₀
É3  Exploitation du chemin existant de lecture des externes
É5  Analyse IA de contrôle à paramètres figés
É6  Trois mesures M1 / M2 / M3
É7  Historisation, archivage, purge
É8  Affichage deux lignes, auras (sans seuil θ)
É9  Intégration transverse
É10 Non-régression
É11 Performance et stockage
É12 Porte du Niveau 2
```

## 5.2 Graphe de dépendances vérifié

```
É0 ──► É1 ──► É4 ──► É2 ──► É3 ──► É5 ──► É6 ──► É8 ──► É9 ──► É10 ──► É11 ──► É12
              │                              │
              └──────────► É7 ◄──────────────┘
                   (dépend de É1 et É4)
```

| Étape | Dépend de | Vérifié |
|---|---|---|
| É1 | É0 | `[DÉRIVÉ]` Ne touche que `pronostics` (existant) — **pas de dépendance à É4** |
| É4 | É1 | `[DÉRIVÉ]` La migration crée `c56_*` ; elle n'exige d'É1 que la règle de purge arrêtée |
| É2 | **É4** | `[MESURÉ]` Écrit dans `c56_*` ⇒ **les tables doivent exister** |
| É3 | É2 | `[DÉRIVÉ]` Écrit `c56_reference_externe` ⇒ exige `c56_pronostic_initial` |
| É5 | É2, É3 | `[DÉRIVÉ]` Lit l'instantané et les références |
| É6 | É5 | `[DÉRIVÉ]` Mesure les trois pronostics |
| É7 | É1, É4 | `[DÉRIVÉ]` Archive les tables `c56_*` et dépend de la purge raccordée |
| É8 | É5 | `[DÉRIVÉ]` Affiche le résultat du contrôle |
| É9 | É5, É8 | `[DÉRIVÉ]` |
| É10 | toutes | — |
| É11 | É2, É5, É7 | — |
| É12 | — | — |

`[DÉRIVÉ]` **L'inversion signalée dans la v1 est corrigée** : É4 précède É2. La persistance existe avant son utilisation.

`[DÉRIVÉ]` **É3 n'est plus parallélisable** : elle écrit dans `c56_reference_externe` et dépend donc de É2. **Aucune étape supprimée, aucun objectif modifié** — seule la position d'É3 change.

---

# 6. RISQUES ET BLOCAGES RÉELLEMENT IDENTIFIÉS

| # | Risque | Nature | Portée |
|---|---|---|---|
| **R1** | `_dernierDiagnosticDiscipline` écrasé par le contrôle | **Latent, non actif** — aucun consommateur `[MESURÉ]` | Solution proposée §3.5, non appliquée |
| **R2** | `pronostics.cle_course` est un **hash irréversible** (`identifiants.dart:177-190` : `'co_' + sha256[0:16]`) | **Réel** — bloque tout rapprochement direct par clé | É1 : passer par `contenu` (dateCourse/reunion/course) ou par `cle_identite` |
| **R3** | Le `courseKey` du résultat est **réversible** (`'R{n}C{n}_{ddmmyyyy}'`, `:115-119`) mais **d'un autre espace** que `cle_course` | **Réel** — deux espaces de clés distincts | É1 : la traduction passe par `IdentiteCoursePmu.construire(date, reunion, course)` |
| **R4** | `resultat_officiel` sans écrivain ⇒ purge jamais désarmée | **Réel, mesuré** | Objet même d'É1 |
| **R5** | `IaPoidsAdaptatifs.fromJson` **n'appelle pas `clamp()`** (`ia_memory_models.dart:1465-1466`, volontaire) | **Réel** — un instantané corrompu se propagerait sans erreur | É5 : garde-fou de reproduction obligatoire |
| **R6** | Trois états mutables partagés : `_dernierDiagnosticDiscipline` (`:44`), `IaCalibrationRegistry._calibrationScore` (statique, `zt_models.dart:20`), `IaMemoryService.instance` | **Réel** | Le contrôle doit **lire** et **n'écrire aucun** des trois |
| **R7** | `poidsEffectifsPourDiscipline` construit une **nouvelle** Map à chaque appel (`Map.from` ou littéral, `:634-676`) | **Aucun risque d'aliasing** `[MESURÉ]` | Bonne nouvelle : la copie dans l'instantané est sûre |
| **R8** | `poidsEffectifsPourDiscipline` dépend de l'état de `poidsParDiscipline` **au moment de l'appel**, avec repli en cascade | **Réel** — deux courses de même discipline peuvent recevoir des poids différents | Déjà traité : conserver la table **effective**, pas la discipline seule |
| **R9** | Volume : 6 tables par pronostic | **Non mesuré** | É11 |
| **R10** | `backup_service.dart` n'inclut pas les futures tables `c56_*` | **Réel** | É4, test dédié |

`[DÉRIVÉ]` **Aucun risque n'est un blocage d'É1.** R2 et R3 contraignent la **méthode** de raccordement, pas sa faisabilité.

---

# 7. FICHIERS CONCERNÉS PAR É1

| Fichier | Lignes | Rôle dans É1 |
|---|---|---|
| `lib/data/connaissances/_adapters/depot_sqlite.dart` | `:1236-1262` | `insererPronostic` — modèle d'écriture à imiter |
| `lib/data/connaissances/_adapters/depot_sqlite.dart` | `:1264-1280` | `chargerPronosticsParDate` — **seul lecteur existant** |
| `lib/data/connaissances/_core/depot.dart` | `:511-532` | Interface : déclarer la nouvelle méthode |
| `lib/services/resultat_officiel_repository.dart` | `:662-680` | `entreePourCourseKey`, `entreePourIdentite` — **API de lecture disponible** |
| `lib/services/resultat_officiel_repository.dart` | `:258`, `:275` | `estProvisoire`, `estDefinitiveInconnue` |
| `lib/services/chaine_financiere_officielle.dart` | `:250-275` | Point où le résultat devient connu |
| `lib/data/connaissances/_core/identifiants.dart` | `:177-190`, `:212-222` | `cleCourse` (irréversible), `cleCourseIdentite` |
| `lib/data/connaissances/_adapters/schema_sqlite.dart` | `:363-378` | Table `pronostics` — **NE PAS MODIFIER** |
| `lib/data/connaissances/_core/politiques_conservation.dart` | `:165-186` | **NE PAS MODIFIER** |
| `test/data/connaissances/depot_sqlite_test.dart` | `:55`, `:441` | Assertions existantes sur `kTablesAPurgeExplicite` — **doivent rester vertes** |

`[DÉRIVÉ]` **Aucun fichier de `lib/services/ia_*` dans É1.** Le moteur IA n'est pas touché.

---

# 8. PÉRIMÈTRE EXACT DES MODIFICATIONS D'É1

## 8.1 Ce qui sera ajouté

| # | Modification | Fichier | Nature |
|---|---|---|---|
| 1 | `Future<bool> marquerResultatOfficiel({required String empreinte, required String resultatOfficiel})` | `depot.dart` (interface) + `depot_sqlite.dart` | **Nouvelle** méthode |
| 2 | `Future<int> marquerResultatsDeLaCourse({required String dateCourse, required String resultatOfficiel})` | idem | **Nouvelle** méthode, en lot |
| 3 | Un raccordement appelant `marquerResultatsDeLaCourse` quand un résultat définitif devient disponible | `chaine_financiere_officielle.dart` ou service dédié | **Nouvel** appel |

## 8.2 Ce qui ne sera PAS fait

| Interdit | Motif |
|---|---|
| Aucun `DELETE` | La purge n'est pas du périmètre d'É1 |
| Aucune modification de `kTablesAPurgeExplicite` | Politique validée, inchangée |
| Aucune modification de `politiques_conservation.dart` | **Vous l'avez explicitement interdit** (« Ne pas proposer une nouvelle politique ») |
| Aucune modification de `schema_sqlite.dart` | Relève d'É4 |
| Aucun `UPDATE` de `contenu` | Principe 1 : l'original n'est jamais remplacé |
| Aucune modification de `lib/services/ia_*` | Protection absolue (§11) |
| Aucune nouvelle table | Relève d'É4 |

## 8.3 La méthode de raccordement, compte tenu de R2 et R3 `[DÉRIVÉ]`

```
1. Lire les pronostics de la date :  chargerPronosticsParDate(dateCourse)
2. Pour chacun, décoder contenu → (dateCourse, reunion, course)
3. Construire IdentiteCoursePmu.construire(date, reunion, course)
4. Lire le résultat : ResultatOfficielRepository.entreePourIdentite(identite)
5. Si estExploitable ET !estProvisoire :
     marquerResultatOfficiel(empreinte: ..., resultatOfficiel: <arrivée>)
   Sinon : ne rien écrire  ← un résultat provisoire n'est pas un résultat
```

`[DÉRIVÉ]` **Aucune dépendance à `cle_course` inversible.** Le décodage du `contenu` fournit les trois composantes ; `IdentiteCoursePmu` reconstruit la clé de l'autre espace. **R2 et R3 sont contournés sans réimplémenter d'identifiant.**

`[DÉRIVÉ]` **Un résultat provisoire n'écrit rien** : `[MESURÉ]` `chaine_financiere_officielle.dart:261-275` documente qu'une entrée provisoire n'est pas exploitable, et `:399` gère la transition `provisoireDevenueDefinitive`. `[DÉRIVÉ]` Écrire un provisoire comme définitif figerait la purge sur une arrivée qui peut changer — **défaut évité**.

---

# 9. TESTS ET CRITÈRES DE VALIDATION D'É1

| # | Test | Ce qu'il prouve |
|---|---|---|
| 1 | Pronostic marqué avec résultat ⇒ **non purgable** | La règle de purge s'applique (`Q4`) |
| 2 | Pronostic **sans** résultat ⇒ purgable à 90 j | La règle reste inchangée |
| 3 | `contenu` **bit à bit identique** avant/après marquage | Aucune donnée source perdue |
| 4 | `test/data/connaissances/depot_sqlite_test.dart` **reste vert** | `kTablesAPurgeExplicite` non modifié |
| 5 | **Aucune** donnée historique nécessaire à l'évaluation ou à l'apprentissage n'est supprimée | Votre §Q4, **test bloquant** |
| 6 | Un résultat **provisoire** n'écrit **rien** | R5 évité : pas de gel sur une arrivée provisoire |
| 7 | Un résultat **tardif** (définitif après provisoire) est bien écrit | Votre §S2, cas « résultats officiels tardifs » |
| 8 | Le marquage est **idempotent** : deux appels ⇒ même état | Robustesse |
| 9 | `PRAGMA integrity_check` = `ok` après marquage | Intégrité SQLite (votre §S4) |
| 10 | `PRAGMA foreign_key_check` ne signale **rien** | Votre §S2, intégrité référentielle |

**Critères de validation d'É1 :**

- Les **10 tests verts** ;
- **aucune** modification de `politiques_conservation.dart`, `schema_sqlite.dart`, ni `lib/services/ia_*` ;
- `git status --porcelain` montre **uniquement** les fichiers du §7 ;
- les 45 fichiers d'étude intacts.

---

# 10. ÉTAT GIT ET CONSERVATION

| Élément | Valeur `[MESURÉ]` |
|---|---|
| Branche | `main` (seule ; `origin/main` distant non poussé) |
| HEAD | `ff76f3d46bb20176040821541ddae6b1513c1e2a` |
| `git status --porcelain -- lib/ test/` | **0 ligne** — `lib/` et `test/` intacts |
| Fichiers d'étude | **45** dans `docs/etudes/chantier56_confrontation/` |
| Push GitHub | **aucun** |

**Documents du chantier :**

| Document | État `[MESURÉ]` |
|---|---|
| `docs/CLOTURE_PHASE_MATHEMATIQUE_CHANTIER56.md` | **1100** lignes, §16 et §17 (avenants 1 et 2) |
| `docs/PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` | **1297** lignes, **13 étapes** — **mis à jour par É0** (schéma consolidé, ordre V-A, graphe) |
| `docs/ETAPE_0_RAPPORT_VERIFICATIONS_CHANTIER56.md` | **722** lignes — **ce rapport** |

`[MESURÉ]` Total des trois documents : **3119** lignes. Aucun document antérieur n'a été supprimé.

---

# 11. CE QUI ATTEND VOTRE VALIDATION AVANT É1

| # | Point | Décision requise |
|---|---|---|
| 1 | **Schéma corrigé du §4.2** | Accepté comme base d'É4 ? |
| 2 | **Solution S5 du §3.5** (méthode sœur sans écriture du registre) | Appliquée en É2 ? |
| 3 | **Méthode de raccordement du §8.3** | Validée pour É1 ? |
| 4 | **Ordre §5** (É3 après É2, non parallélisable) | Confirmé ? |

**Aucune modification de `lib/` ou `test/`. Aucune migration. Aucun développement. `main` seule. Aucun push. Aucun passage à É1.**

**J'arrête le travail ici et j'attends votre validation.**
