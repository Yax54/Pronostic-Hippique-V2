# RAPPORT FINAL — CHANTIER 56 / É1-C — MANDAT 3

**Date :** 4 décembre 2026.
**Branche :** `main` uniquement. **Aucun push.** (`origin/main...HEAD` = `0 4`)
**Commit de ce jalon :** `2fee5eb` (précédent : `5dd9f61`).
**Objet :** initialisation réelle des sources S2/L0, finalisation des tests, reprise
d'É1-C et des parties A et B du mandat 2.

---

## §0 — RÉPONSE DIRECTE AU PRINCIPE POSÉ

> **« Une source non chargée n'est jamais une source vide. »**

Ce principe était **violé par mon propre service** avant ce mandat. Je l'ai
mesuré, démontré par le code, puis corrigé. Le service ne conclut plus à une
absence à partir d'une source qu'il n'a pas lue.

---

## §1 — POINT D'INITIALISATION RÉEL DES SOURCES (démontré par le code)

### §1.1 — S2 (`ResultatOfficielRepository`) : **JAMAIS chargée au moment de la purge**

`[MESURÉ]` Inventaire exhaustif de tous les appels à `charger()` sur cette classe :

| Appelant | Emplacement | Circonstance |
|---|---|---|
| `enregistrer()` | `resultat_officiel_repository.dart:701` | écriture seulement |
| `restaurerDepuisBackup()` | `:941` | restauration seulement |
| **Aucun autre** | — | `grep -rn "ResultatOfficielRepository.instance.charger" lib/` ⇒ **0 résultat** |

`[MESURÉ]` Le lecteur `entreePourIdentite` (`:669`) lit `_shards[mois]?[cle]`
**sans appeler `charger()`**. Sur une source non chargée, il retourne `null`
pour **toutes** les courses.

`[DÉRIVÉ]` **`null` signifie donc deux choses incompatibles** : « résultat
réellement absent » et « source jamais lue ». Sans préparation, la purge aurait
supprimé des pronostics protégés en toute bonne foi. **C'est le défaut que
vous avez suspecté, et il est confirmé.**

### §1.2 — L0 (`ArriveeOfficielleService`) : **chargée avant `runApp`**

`[MESURÉ]` `main.dart:113` exécute `await ArriveeOfficielleService.instance.charger()`,
**avant** `runApp` (`:185`). Second appelant : `zone_turf_service.dart:894`.

`[DÉRIVÉ]` L0 est normalement prête au déclenchement de la purge. Cela ne
dispense pas de vérifier son état : le service contrôle `estCharge` et
`derniereErreur` dans les deux cas.

### §1.3 — Pourquoi les mocks étaient impossibles

`[MESURÉ]` Les deux services ont un **constructeur privé**
(`ResultatOfficielRepository._()` `:498`, `ArriveeOfficielleService._()` `:373`).
Ils **ne peuvent pas être sous-classés**. Toute vérification devait donc
utiliser les **écrivains réels**, ce qui a été fait (§3).

---

## §2 — DISTINCTION DES ÉTATS DE SOURCE (8 états, dont 3 honnêtement déclarés)

`[MESURÉ]` Le champ `dependances` de `RapportPurge` déclare, pour chaque source :

| État déclaré | Sens exact | Effet sur la décision |
|---|---|---|
| `sourcePrete` | lue sans erreur | la lecture fait foi |
| `sourceDouteuse` | lue **en erreur** (`derniereErreur != null`) | **AUCUNE conclusion d'absence** — refus explicite |
| `sourceIndisponible` | `charger()` a levé | **AUCUNE conclusion d'absence** — refus explicite |

`[HYPOTHÈSE]` assumée et **documentée comme telle** : le service ne peut pas
distinguer « chargée et réellement vide » de « chargée et vide parce que le
stockage est vide par accident ». `charger()` ne fournit pas cette information.
**Cette distinction n'est donc pas prétendue.**

---

## §3 — PRÉPARATION EXPLICITE DE S2 (autorisée au §3 du mandat)

```dart
if (!_s2.estCharge) await _s2.charger();
s2Douteuse = _s2.derniereErreur != null;
etats['s2'] = s2Douteuse ? 'sourceDouteuse' : 'sourcePrete';
```

**Les 6 contraintes du §3, une par une :**

| # | Contrainte | Respectée ? | Preuve |
|---|---|---|---|
| 1 | Pas de second mécanisme | **OUI** | réutilise `charger()`, `[MESURÉ]` idempotent (`:573` `if (_charge) return`) |
| 2 | Aucun rechargement inutile | **OUI** | `if (!estCharge)` — test S3 : stockage vidé après chargement, la purge n'a **pas** rechargé (`supprimes == 0`) |
| 3 | Ne pas écraser un état plus récent | **OUI** | même garde ; `[MESURÉ]` `charger()` écrase `_shards` |
| 4 | Ne pas masquer une erreur de chargement | **OUI** | `derniereErreur` est **public** et consulté ; test S4 : shard corrompu ⇒ `sourceDouteuse` ⇒ `supprimes == 0` |
| 5 | Aucune requête réseau supplémentaire | **OUI** | `[MESURÉ]` `_chargerInterne` ne lit que `SharedPreferences` |
| 6 | Ne modifier aucun autre consommateur | **OUI** | `[MESURÉ]` aucun fichier protégé modifié (§6) |

---

## §4 — SIMULATION STRICTEMENT LECTURE SEULE

`[MESURÉ]` `charger()` n'est appelé **que si `!estCharge`** : une simulation ne
peut donc pas détruire une entrée L0 vivante à rang vide (limite R-3).
`[MESURÉ]` test S5 : après une simulation, l'archive L0 est intacte et la clé de
fréquence 24 h n'est **pas** consommée.

---

## §5 — LES 17 ÉCHECS : ERREURS DE PRÉPARATION, PAS RÉGRESSIONS

`[MESURÉ]` Le fichier `e1c_purge_pronostics_test.dart` **n'appelait aucun mock
`SharedPreferences`**. `injecterDependancesPourTest(depot:, s2: null, l0: null)`
ne signifie **pas** « S2 vide » : cela signifie « utiliser le singleton de
production ». Ce singleton n'était jamais chargé ⇒ `charger()` levait ⇒
`sourceIndisponible` ⇒ tout était conservé.

**Conséquence logique vérifiée** `[DÉRIVÉ]` : les tests attendant une
**conservation** passaient (B2–B4, C1, E1, F2, G3, J, K2, K3, M, N, O) ; seuls
les 17 attendant une **suppression** ou un motif précis échouaient. **Un service
régressé aurait fait échouer les deux familles.** La répartition observée
démontre l'erreur de préparation.

**Correction appliquée** — état réellement chargé **et vide** :
```dart
SharedPreferences.setMockInitialValues(<String, Object>{});
ResultatOfficielRepository.instance.oublierChargementPourTest();
ResultatOfficielRepository.instance.derniereErreur = null;  // MESURÉ : oublié par le reset
await ResultatOfficielRepository.instance.charger();
```
**Aucune assertion retirée. Aucun contrôle d'erreur neutralisé. Aucun lecteur
contourné.** Le test **S1b** conserve la garantie demandée : préparation
**impossible** ⇒ `supprimes == 0`.

---

## §6 — CONTRÔLE RÉEL DES FICHIERS PROTÉGÉS ENTRE COMMITS (A9)

`[MESURÉ]` Empreinte SHA-256 (12 premiers caractères) de chaque fichier
protégé, comparée entre `8d4f702` (avant É1-C) et l'arbre de travail :

| Fichier protégé | sha256 tronqué | Verdict |
|---|---|---|
| `lib/services/ia_memory_service.dart` | `87b65f1dcb7d` | **IDENTIQUE** |
| `lib/services/arrivee_officielle_service.dart` | `e8858f901a49` | **IDENTIQUE** |
| `lib/data/connaissances/_adapters/pont_elo.dart` | `534e5cbd4471` | **IDENTIQUE** |
| `lib/services/resultat_officiel_repository.dart` | `0d96491a7cbb` | **IDENTIQUE** |
| `lib/services/chaine_financiere_officielle.dart` | `6235901d80d8` | **IDENTIQUE** |
| `lib/data/connaissances/_adapters/schema_sqlite.dart` | `3e0857715a2d` | **IDENTIQUE** |
| `lib/main.dart` | — | **+14 lignes**, accroche autorisée après `runApp` |

`[MESURÉ]` `git diff --stat 8d4f702..HEAD` sur ces 7 fichiers ⇒ **`lib/main.dart | 14 ++++++` et rien d'autre.**

---

## §7 — CONTRÔLES SQLITE (A9)

`[MESURÉ]` Sur une base créée par le dépôt de production (FFI, base temporaire) :

| Contrôle | Résultat |
|---|---|
| `versionSchema()` | **4** |
| `PRAGMA integrity_check` | **ok** |
| `PRAGMA foreign_key_check` | **`[]` — aucune violation** |
| `PRAGMA foreign_keys` | **1** (actif) |
| Tables `c56_*` | **aucune** |
| `kVersionSchema` | **4** (aucune migration) |
| Colonnes `pronostics` | `id, cle_course, date_course, contenu, empreinte, resultat_officiel, archive, cree_le, maj_le` |

---

## §8 — RÉSULTATS DES TESTS

### §8.1 — Suite intégrale

`[MESURÉ]` `flutter test` ⇒ **`12:41 +4644 ~1: All tests passed!`**
soit **4 644 réussis, 1 skip, 0 échec, 0 blocage**.

**Décomposition vérifiée :**
- 4 577 (base au commit `6246456`, `[DÉCLARÉ]`)
- + 44 (É1-C, fichier initial)
- + 23 (É1-C, sources réelles)
- **= 4 644** ✓

> **Note d'honnêteté** : un premier passage avait donné `+4646`. L'écart de +2
> provenait d'un **fichier de diagnostic temporaire** (`zz_diag_tmp_test.dart`,
> 2 `test()`) que j'avais laissé dans `test/`. Il a été supprimé, et la suite
> **relancée intégralement** pour obtenir le compte officiel ci-dessus.
> Je ne présente donc pas `4 646` comme résultat : c'était un artefact.

### §8.2 — Tests É1-C

| Fichier | Tests | Résultat |
|---|---|---|
| `e1c_purge_pronostics_test.dart` | **44** | **44/44** |
| `e1c_purge_sources_reelles_test.dart` | **23** | **23/23** |
| **Total É1-C** | **67** | **67/67** |

> Écart avec votre attente `44 + 14 = 58` : j'ai livré **23** nouveaux tests au
> lieu de 14, parce que 9 scénarios supplémentaires (groupe S) étaient
> nécessaires pour couvrir le §6 du mandat 3. Vous aviez autorisé :
> « Si des tests supplémentaires sont nécessaires, actualiser le total attendu. »
> Le total attendu devient **4 644**, et il est **atteint exactement**.

### §8.3 — Tests de concurrence et d'initialisation

| Test | Ce qui est démontré |
|---|---|
| **S1** | S2 non chargée ⇒ le service la prépare, `dependances['s2'] == 'sourcePrete'`, suppression correcte |
| **S1b** | Préparation **impossible** ⇒ `supprimes == 0` — **la garantie du principe** |
| **S2** | `estCharge` passe de `false` à `true` |
| **S3** | Pas de rechargement inutile : stockage vidé après chargement, l'état mémoire survit |
| **S4** | Shard corrompu ⇒ `sourceDouteuse` ⇒ conservation |
| **S5** | Simulation sans mutation, sans consommation des 24 h |
| **S7** | Deux simulations concurrentes, aucune erreur |
| **S8** | Deux exécutions concurrentes : `total + restant == 20`, aucun double suppression |
| **L1–L3** | Concurrence, correction officielle, restauration |
| **P1–P6** | S2 via `enregistrer` / `entreePourIdentite` **réels** (P5 shard illisible, P6 angle mort de la file d'attente) |
| **Q1–Q5** | L0 réelle |
| **R13–R14** | R8 avec **lecteurs de production** |

### §8.4 — Test de mutation (non-vacuité)

`[MESURÉ]` Neutralisation de R8 (`admissible: true` → `false`) ⇒ **12 échecs**,
`Expected: <100> Actual: <0>`. Code restauré et vérifié. **Les tests ne sont pas
décoratifs.**

---

## §9 — LIMITES RÉSIDUELLES (aucune n'est masquée)

| # | Limite | Nature |
|---|---|---|
| **R-1** | **Aucun volume réel mesuré.** Le nombre de candidats d'une base de production est inconnu. Le plafond de 100 par passage n'a jamais été confronté à un volume réel. | `[NON MESURABLE]` ici |
| **R-2** | `_decoderMapEntrees` a son propre `catch (_) { return null; }` (`:646`) : une **file d'attente corrompue est silencieusement avalée**, sans signal. *(MAJ 12/12/2026 : limite levée par É10 renforcée / PC-01 — la file est désormais écrite, et une file illisible est signalée ; `_decoderMapEntrees` n'existe plus. Voir `docs/RAPPORT_CLOTURE_E1C_CHANTIER56.md` §1.2.)* | `[MESURÉ]` |
| **R-3** | Une entrée L0 à rang vide **existe en mémoire** (`arrivee()` renvoie `[]`) mais **disparaît au rechargement** : `lireOrdreArrivee` rejette les listes vides (`:666`). | `[MESURÉ]` |
| **R-4** | **`archive = 1` n'est jamais écrit par le code de production.** La branche de protection par archivage est **inatteignable** en l'état. | `[MESURÉ]` |
| **R-5** | `oublierChargementPourTest()` ne réinitialise **pas** `derniereErreur` — risque de contamination entre tests (corrigé dans mes deux harnais). | `[MESURÉ]` |
| **R-6** | Le service **ne peut pas distinguer** « chargée et réellement vide » de « chargée et vide par accident ». Aucune API ne le permet. | `[DÉRIVÉ]` |
| **Z1** | `upsertCourse` écrit `statut` **inconditionnellement** (`:992`) : un `COURSE_ANNULEE` peut être **écrasé**. La branche `ADMISSIBLE` (R8) n'est donc pas protégée contre un écrasement de statut. Risque **borné, non éliminé**. | `[MESURÉ]` |

---

## §10 — IDENTIFICATION DE « L'IA INTERACTIVE » (B6)

> **Ma conclusion antérieure était FAUSSE. Je la corrige.**

`[MESURÉ]` **« L'IA interactive » existe : c'est « Conseil IA ».**

| Élément | Emplacement |
|---|---|
| Type d'alerte | `AlertType.conseilIA` — `alert_service.dart:90` |
| Libellé affiché | `'🎯 Conseil IA'` — `:105` |
| Couleur / icône | `0xFF4CAF7D` — `:120` / `Icons.stars` — `:135` |
| Producteur | `recalculerCoursesConseilIA` — `:2957` (3 états : OFF / ON sans critères / ON avec critères) |
| Filtrage | `_filtrerCoursesSelonCriteresConseils` — `:2928` |
| Anti-doublon | `verifierNouvellesCoursesConseilIA` — `:2870` |
| Déclencheur | `data_refresh_service.dart:950-959`, à chaque rafraîchissement (15 min) |
| Émission | `_addAlert` — `:1579` → `_sendNativeNotification` |
| Persistance | `conseil_ia_notifies_v1` (`:2789`), `conseil_ia_resume_date` (`:2791`) |
| Critères utilisateur | `conseils_filtres_actifs`, `..._types_paris`, `..._hippodromes`, `..._disciplines`, `..._confiance_min` |
| Score employé | `c.partantsParRangIA.first.scoreIA` (`:3001`) |

**Qualification exacte** `[DÉRIVÉ]` : c'est une fonctionnalité **réelle,
active, configurable et notifiante**. Ce n'est **pas** une interaction
conversationnelle. La formule juste est : **interactivité de configuration et de
notification, pas interactivité de dialogue.**

Document dédié : `docs/RECHERCHE_IA_INTERACTIVE_CHANTIER56.md`.

---

## §11 — DOCUMENTS ACTUALISÉS

| Document | Nature de la mise à jour |
|---|---|
| `CONCEPTION_E1C_PURGE_SQLITE_CHANTIER56.md` | **§17 réécrit** : 17.1 à 17.10 (arbitrages, limites R-1…R-6, faits d'initialisation démontrés) |
| `RECHERCHE_IA_INTERACTIVE_CHANTIER56.md` | **créé** — identification « Conseil IA », chaîne complète, correction de ma conclusion |
| `FEUILLE_DE_ROUTE_GENERALE.md` | **§24.5.1** : de « réflexion ouverte » à « **PRINCIPE RETENU** » (PMU seule) |
| `ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md` | **§17 ajouté** : B1 à B5, **retrait de ma thèse de redondance à 65 %** |
| `CONTEXTE_REPRISE_CHANTIER56_20261203.md` | **§7.1/§7.2/§7.4/§7.5** : état réel d'É1-C, ce qui est fait et ce qui ne l'est pas |
| `PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` | **§X ajouté** : É1-C implémentée, 3 écarts assumés vs VIII, tableau B1–B8 |
| `PREPARATION_AGENT_IA_INDEPENDANT.md` | **§9/§10 ajoutés** : B7, B8 — ce que l'agent devra réutiliser, 4 repères temporels |
| `RAPPORT_FINAL_E1C_MANDAT3_CHANTIER56.md` | **créé** — le présent rapport |

Soit **8 documents**, dont **3 créés**.

---

## §12 — ÉTAT GIT FINAL

`[MESURÉ]`
```
Branche        : main
HEAD           : 2fee5eb
Commit parent  : 5dd9f61
origin/main...HEAD : 0 4   (4 commits locaux, 0 en avance côté distant)
Arbre de travail : PROPRE (git status --short vide)
Push           : AUCUN
```

**Commits locaux non poussés (`[MESURÉ]`) :** `d36652e` (déjà mentionné par vous),
`6246456` (É1-B), `8d4f702` (docs R6), `5dd9f61` (É1-C/44 tests), `2fee5eb` (ce jalon).

> `origin/main...HEAD` = `0 4` signifie : **4 commits locaux absents du distant**.
> Je n'ai pas poussé. Le dépôt distant reste à `6246456` selon votre déclaration.

---

## §13 — CE QUE CE RAPPORT NE PROUVE PAS

- Il **ne prouve pas** que la purge est sûre en production : elle n'y a **jamais
  tourné**. Tous les essais portent sur des bases temporaires.
- Il **ne prouve pas** que le plafond de 100 est adapté : **aucun volume réel
  n'est connu** (R-1).
- Il **ne prouve pas** que `archive = 1` protège quoi que ce soit
  aujourd'hui : ce marqueur **n'est jamais posé** par le code de production (R-4).
- Il **ne prouve pas** que le statut `COURSE_ANNULEE` est fiable : il est
  **écrasable** (Z1).
- Il **ne prouve pas** que S2 « vide » signifie « aucun résultat » : cette
  distinction est **hors de portée** du service (R-6).
- Il **ne prouve pas** que la chaîne « Conseil IA » est exempte de défauts :
  **aucun audit de cette chaîne** n'a été conduit.

---

## §14 — POINT D'ARRÊT

**Aucune activation. Aucune migration. Aucune table `c56_*`. Aucun push.
Aucun É4. `kPurgeE1CActivee = false`.**

J'attends votre validation du jalon avant toute action supplémentaire.
