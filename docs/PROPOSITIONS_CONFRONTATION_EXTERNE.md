# ÉTAT MESURÉ DU RACCORDEMENT DES CONNAISSANCES
## et propositions de conception de la couche de confrontation externe

**Statut : propositions soumises à discussion conjointe Genspark / ChatGPT — AUCUNE FORMULE N'EST IMPLÉMENTÉE.**
**Aucun mécanisme protégé n'a été modifié. Aucun push.**

Toutes les valeurs de ce document sont **mesurées** par comptage ou exécution. Chaque
affirmation indique sa commande de vérification. Les affirmations non vérifiées sont
explicitement étiquetées **[NON MESURÉ]**.

---

# PARTIE A — ÉTAT MESURÉ DU RACCORDEMENT

## A.1 Les deux mécanismes `cleCourse` : rôles respectifs

L'instruction était de vérifier le rôle respectif et l'existence d'une correspondance
fiable **avant** de conclure à une anomalie. Résultat de la vérification :

| | `identifiants.cleCourse` | `corpus_performances.cleCourse` |
|---|---|---|
| Portée | **publique**, `lib/data/connaissances/_core/identifiants.dart:177` | **privée** (statique) à un service |
| Signature | `dateCourse`, `reunion`, `course`, `hippodrome` (4) | `dateStr`, `numR`, `numC` (3) |
| Sortie | `co_<sha256[0:16]>` | `'<AAAA-MM-JJ>\|R<n>\|C<n>'` |
| Appelants réels dans `lib/` | **1** (`migrateur_elo.dart:307` utilise `identiteComposite` ; l'import existe dans 5 fichiers mais **aucun** appel `Identifiants.cleCourse`) | **4** (`corpus_performances.dart:145,172,240,288`) |

**Vérification** : `grep -rn "Identifiants\." lib/` → **0 résultat**. Les symboles
d'identifiants sont appelés **sans préfixe de classe** (fonctions de haut niveau) :
`normaliserNom` 9 appels, `cleEntiteNommee` 1, `identiteComposite` 1,
`idInterneProvisoire` **0**, `identiteFournisseur` **0**, `cleParticipation` **0**.

### Conclusion sur ce point — correction de mon diagnostic antérieur

Je retire l'accusation d'« anomalie architecturale ». Ce sont **deux espaces de clés
distincts**, et ils ne se rencontrent pas :

- `cleCourse` (identifiants) produit la clé de la colonne **`courses.cle_course`**
  (`depot_sqlite.dart:925`, paramètre `String? cleCourse` de `insererPronostic`).
- `corpus_performances.cleCourse` produit la clé **`observations.id_course`**
  (`enregistrerObservation(idCourse: ...)`).

**La table `courses` n'a AUCUN écrivain.** Mesure : `upsertCourse` → **0 appelant**,
`insererCourse` → inexistant, `listerCourses` → **0 appelant**. Les seules occurrences
de `'courses'` dans `lib/` sont des **littéraux JSON** (`json['courses']`), pas la table.

**Correspondance fiable : elle n'existe pas, mais elle n'est pas *nécessaire* aujourd'hui**
— parce que la table `courses` est vide en production. Le risque n'est donc pas une
collision active, mais **l'impossibilité future de rattacher un pronostic à une course**
(`insererPronostic(cleCourse:)` n'a aucun écrivain non plus).

**Proposition A.1** : ne pas fusionner les deux mécanismes. Le mécanisme validé
(`identifiants.dart`) reste **la seule autorité pour `courses.cle_course` et
`pronostics.cle_course`**. Le `cleCourse` du corpus reste une **clé technique
d'indexation d'observations**, à documenter comme telle (renommage en
`cleObservationCourse` dans la proposition, pas appliqué). Aucune réécriture de données.

## A.2 Écart de schéma `courses` UNIQUE à 4 colonnes

`UNIQUE (date_course, reunion, course, hippodrome)` — 4 parties, alors que la clé
validée est `date + réunion + course` avec l'hippodrome **dans le hachage**.
**[NON MESURÉ]** : aucune collision réelle observée, la table étant vide.
**Proposition A.2** : conserver la contrainte (elle est plus stricte, donc sans danger)
et documenter que l'hippodrome y est redondant avec la clé hachée. Pas de migration.

## A.3 Méthodes du dépôt réellement alimentées en production

Mesure exhaustive sur les **45 méthodes** de l'interface `DepotConnaissances`,
appelants comptés hors `_adapters/`, `_core/depot.dart`, `_migration/` :

**Alimentées / consultées en production :**
`enregistrerObservation` 2 · `chargerObservation` 2 · `chargerObservationsParCheval` 1 ·
`insererPerformancesEnLot` 1 · `performancesParNom` 2 · `performancesDuCheval` 1 ·
`upsertElo` 1 · `upsertEloEnLot` 1 · `lireEloEnLot` 1 · `tousLesElo` 4 ·
`compterElo` 6 · `compterPerformances` 1 · `journaliser` 12 · `lireMeta` 2 ·
`ecrireMeta` 2 · `insererRapport` 1 · `ajouterCopieRapport` 1 · `insererBilan` 1 ·
`ajouterReferenceBilan` 1 · `enregistrerConflit` 3 · `compterReferencesOrphelines` 3 ·
`compterRapports` 2.

**Jamais appelées par le code de production (0 appelant) :**
`ajouterAlias` · `upsertCheval` · `upsertEntiteNommee` · `chevauxParNom` ·
`insererPerformance` (singulier) · `insererPronostic` · `listerCourses` (inexistante) ·
`tousLesBilans` · `tousLesRapports` · `copiesDuRapport` · `lireElo` · `ecrireEtatElo` ·
`journalDeLOperation` · `versionSchema` · et les compteurs `compterChevaux`,
`compterEntites`, `compterBilans`, `compterConflits`, `compterCopiesRapport`,
`compterPronostics`, `compterPronosticsAvecResultat`.

**Qualification (§6) :**
- `upsertCheval`, `ajouterAlias`, `upsertEntiteNommee` → **« conservé mais non
  transmis »** : le dépôt sait les écrire, aucun producteur ne les appelle. Les tables
  `chevaux`, `chevaux_alias`, `entites_nommees` sont donc **vides ou issues de la seule
  migration**.
- `insererPronostic` → **« transmis mais non exploité »** côté écriture : **aucun
  producteur**. C'est le point dur pour les pronostics externes (Partie B).
- `insererPerformance` (singulier) → **doublon mort** de `insererPerformancesEnLot`.

## A.4 Incohérence d'identité cheval entre deux écritures — DÉFAUT MESURÉ

- **Performances** : `identifiantPerformanceCheval(nomBrut, discipline)` →
  `perf:<nom_normalisé>|<discipline>` (`corpus_performances.dart:485`).
- **Observations entraîneur** : la production passe
  `idCheval: nomCheval.isNotEmpty ? nomCheval : 'numPmu:${e.key}'`
  (`zone_turf_service.dart:3105`) → le **nom brut du jour**, non normalisé, sans
  discipline.

**Conséquence mesurée** : `chargerObservationsParCheval(idCheval:)` cherche une égalité
exacte. Une variante de graphie (casse, accent, apostrophe) casse la liaison, alors que
la normalisation existe déjà et n'est pas utilisée.

**Correction technique autorisée (relevant de la transmission de données authentiques,
§4)** : normaliser l'identité au point d'écriture **et** au point de lecture, en
réutilisant `normaliserNom()` — sans fusionner deux chevaux sur le seul nom normalisé
(le niveau `provisoire` reste explicite). **Non appliquée à ce stade** : elle touche la
sémantique d'identité et sera soumise avec la proposition B.

## A.5 Pronostics externes — état mesuré de la chaîne

| Étage | PMU | Equidia | Zone Turf |
|---|---|---|---|
| Modèle | `EquidiaPronostics` (via `pmu_models`) | `EquidiaPronostics` + `EquidiaSelection` présents | `ZtCourse.pronosticZt` (`List<int>`) |
| Acquisition | `PmuApiService.fetchPronostics` (l.255) | idem — **0 appelant** de `fetchPronostics` hors `loadEquidiaPronostics` | lue du JSON ZT (`j['pronostic_zt']`) |
| Conservation | **mémoire seule** : `PmuProvider._equidiaCache` | idem | **aucune** : `pronosticZt` est un champ de modèle, pas une observation |
| Exploitation IA | **aucune** : `IaPronosticEngine` ne contient **aucune** occurrence de `equidia`, `equidia`, « externe », « confrontation » | **aucune** | **aucune** (voir ci-dessous) |
| Affichage | — | — | 3 écrans : `conseils_screen:1506`, `course_detail_screen:602`, `programme_screen:871` |

**Vérifications** : `grep -rn "fetchPronostics\|loadEquidiaPronostics" lib/ test/` →
seulement la définition et son unique appel interne au provider. `grep -n "equidia"
lib/services/ia_pronostic_engine.dart` → **0 résultat**. `grep -rn "pronosticZt" lib/` →
lecture **uniquement** dans `zt_models` (sérialisation) et **affichage** dans 3 écrans ;
`zone_turf_service` le **propage** (`1580`, `2052`) et le **vide** (`632`) sans jamais
l'exploiter pour le calcul.

**Qualification (§6)** : les trois sources sont **« disponibles mais non conservées »**
et **« conservées (en RAM) mais non transmises »** au moteur. Ce n'est donc pas
« inopérant par nature » : c'est un **raccordement manquant**, ce que vous avez confirmé.

## A.6 Persistance — DÉMONTRÉE (§4)

Instrument `test/audit/persistance_connaissances_test.dart`, exécuté sur SQLite réel :

```
[P1] avant fermeture   : perf=4 · csv="ENTRAINEUR P|25|75|0|0|0"
[P1] après réouverture : perf=4 · csv="ENTRAINEUR P|25|75|0|0|0"
[P4] observations retrouvées par id_cheval = 4
[P2] instantané : tables=18 · observations=4 · performances=4
[P2] dépôt neuf : avant restauration=0 · après=4
[P2] après restauration : csv="ENTRAINEUR P|25|75|0|0|0"
[P3] après double restauration : perf=4
All tests passed!  EXIT=0
```

Démontré : survie à fermeture/réouverture, sauvegarde (`VACUUM INTO`), restauration dans
un dépôt vierge, idempotence, et transport de `id_cheval` par l'instantané.
**Non démontré** : que ces connaissances soient celles de la production (§A.4 montre
que l'identité y diffère).

---

# PARTIE B — PROPOSITIONS MATHÉMATIQUES ET FONCTIONNELLES

> **Aucune de ces formules n'est implémentée.** Elles sont soumises à discussion
> conjointe. Les §B.1 à §B.10 couvrent la couche externe ; les §B.11+ couvrent les
> défauts de connaissance interne qui doivent être réglés **avant** toute formule.

## B.0 Principe non négociable : séparer les deux apprentissages

Deux objets mathématiques **disjoints**, jamais mélangés :

- **Θ** = le vecteur des 19 poids adaptatifs existant (`IaPoidsAdaptatifs`). **Interdit
  d'écriture** par la couche externe. Sa descente de gradient continue de s'appuyer
  **exclusivement** sur le pronostic **initial indépendant** et sa matrice des 19
  critères (§6 de vos réponses).
- **Φ** = le nouvel état de confiance externe (par source × discipline × situation).
  Il n'entre **jamais** dans le calcul d'un score de critère ni dans Θ.

La confrontation est une transformation **aval** : `Θ + matrice → P_initial`, puis
`f(P_initial, sources, Φ) → P_final`. Le résultat officiel évalue les deux étages
**séparément**.

## B.1 Représentation d'un pronostic (rang, pas score)

Une source externe publie un **classement**, pas des scores. Après l'avoir démontré, je
propose une lecture par rang :

Pour une course de `N` partants et une source `s`, soit `r_s(c) ∈ {1..N}` le rang du
cheval `c` publié par `s`. On définit la **pression normalisée** :

```
π_s(c) = (N - r_s(c)) / (N - 1)        ∈ [0,1],  1 = tête de sélection
```

`π_s = 1` pour le favori de la source, `0` pour le dernier cité, **et `π_s` est
indéfini (absent) pour un cheval que la source ne cite pas** — jamais 0 par défaut,
car « non cité » ≠ « dernier ». C'est la distinction qui empêche de pénaliser un
outsider simplement ignoré.

## B.2 Agrégation externe **pondérée par la confiance**, pas par un coefficient fixe

```
Π(c) = Σ_s  φ_s · π_s(c)  /  Σ_s φ_s        (sur les s où π_s(c) existe)
```

avec `φ_s ∈ [0,1]` la **confiance historique mesurée** de la source `s` (§B.3).
**Pas de 80/20 ni de constante arbitraire** : si une seule source est disponible,
`Π` est cette source ; si aucune ne l'est, `Π = ∅` et **la couche est entièrement
court-circuitée** (§B.6). `Π` est donc un **consensus pondéré**, où une source peu
fiable ne peut pas tirer le consensus.

## B.3 Confiance d'une source : mesurée, pas postulée

`φ_s` ne doit pas être un nombre choisi. Proposition : une **fiabilité observée** avec
un **a priori faiblement informatif** et une **décroissance temporelle** (car une source
change de pronostiqueur) :

```
φ_s(D) = (n_eff · ρ_s + n0 · 0.5) / (n_eff + n0)
n_eff  = Σ_j exp(-(t - t_j)/τ)        (τ ≈ 180 jours, à discuter)
n0     = 5                            (poids de l'a priori, à discuter)
```

où `ρ_s` est la performance observée de la source. **Deux définitions candidates de
`ρ_s`, à trancher ensemble** :

- **ρ_s^(A) — pouvoir de discrimination du rang** : corrélation de rang (Spearman)
  entre `r_s` et l'arrivée officielle, remise à l'échelle `[0,1]`. Avantage : mesure
  toute la sélection, pas seulement la tête. Limite : sensible aux non-partants.
- **ρ_s^(B) — taux de réussite du TOP-`k`** : part des courses où le gagnant figure
  dans les `k` premiers de la source, comparée au hasard `k/N`.
  Avantage : interprétable, robuste. Limite : n'exploite que la tête.

**Ma recommandation** : `ρ_s^(B)` pour démarrer (robuste, peu de données requises), puis
`ρ_s^(A)` en second rideau. **Aucune implémentation avant arbitrage.**

## B.4 Indépendance des sources — déduplication OBLIGATOIRE

Vous avez raison : un pronostic Equidia relayé par le PMU **n'est pas** deux avis.
Proposition :

1. **Provenance** conservée à trois niveaux : `source_publiante`, `auteur_revendique`
   (le `signature` d'Equidia : « MICHEL PROD HOMME »), `horodatage`.
2. **Empreinte d'indépendance** : deux pronostics sont **le même** si leur
   `(auteur_revendique, classement)` est identique. La déduplication se fait donc sur
   **l'auteur**, pas sur la plateforme.
3. Dans `Π`, on ne garde que la **meilleure source du groupe d'indépendance** (celle de
   plus grand `φ_s`), et les autres sont **comptées une fois, comme corroboration**,
   avec un poids de corroboration **strictement inférieur** (proposition : `φ_s / 3`,
   valeur à discuter, jamais 1).

Cela interdit mathématiquement qu'une fausse indépendance double l'influence.

## B.5 Ajustement du pronostic final : formule **argumentée et bornée**

Le risque principal est de « copier » la source externe. Trois garde-fous :

```
Δ(c) = λ · C_int · κ(c) · (Π(c) - Π(c))          ← écart au consensus
```

Plus précisément, je propose un ajustement **relatif à la moyenne**, pour que la
confrontation ne déplace que les **écarts**, jamais le niveau global :

```
Π̄ = moyenne(Π)  sur les partants où Π est défini
Δ(c) = λ · C_int · κ(c) · (Π(c) - Π̄)
P_final(c) = P_initial(c) · (1 + Δ(c))      puis renormalisation à l'échelle initiale
```

- **λ ∈ [0, λ_max]** : amplitude maximale de l'influence externe, **`λ_max ≈ 0.25`**
  (proposition : jamais plus du quart d'un score). À discuter.
- **C_int** : confiance dans l'analyse **interne** (§B.7) — si l'interne est très sûr,
  on bouge peu.
- **κ(c)** : disponibilité de connaissance **pour ce cheval** (§B.8) — on n'ajuste pas
  un cheval dont l'interne ne sait rien.

**Propriétés visées, vérifiables** : si `Π = ∅` → `Δ = 0` exactement ; si toutes les
sources sont d'accord avec l'interne → `Δ ≈ 0` ; `|Δ|` est borné par `λ·λ_max` ; le
classement final ne peut pas s'inverser sur une paire où l'interne domine fortement.

## B.6 Absence de source externe : NEUTRALITÉ STRICTE

Contrainte absolue de vos réponses. Implémentation logique : `Π = ∅ ⇒ Δ(c) = 0 ∀c ⇒
P_final = P_initial` **au bit près**. Aucun chemin de code de la couche externe ne doit
pouvoir écrire dans `P_initial`. C'est un **test mécanique** exigible (§B.9).

## B.7 Confiance interne `C_int` — sans nouvel arbitraire

Proposition : `C_int` dérivée de la **dispersion des scores internes**, pas d'une
constante :

```
C_int = clamp( (écart-type des P_initial) / (écart-type de référence), 0, 1 )
```

Une course où l'interne sépare nettement les chevaux est une course où l'interne « sait »
→ peu d'ajustement. Une course plate (tous à 50) est incertaine → l'externe peut aider.
**Alternative à discuter** : `C_int` = taux de réussite historique interne **par
discipline**, mesuré sur les pronostics conservés ayant un résultat officiel.

## B.8 `κ(c)` — ne jamais ajuster ce qu'on ne connaît pas

`κ(c)` reflète le **taux de couverture des critères** pour ce cheval. Proposition :
`κ(c) = (nombre de critères non neutres pour c) / 19`, en réutilisant la matrice
existante. Corollaire important : un cheval à couverture faible **ne subit pas**
d'ajustement externe — on ne remplace pas une ignorance interne par la copie d'un tiers.

## B.9 Mesures A/B/C exigées (§23) et tests

Pour chaque course avec résultat officiel postérieur à la mise en service :

| Mesure | Objet |
|---|---|
| **A** | `P_initial` vs arrivée officielle |
| **B** | chaque source `s` seule vs arrivée |
| **C** | `P_final` vs arrivée |
| **A→C** | l'ajustement a-t-il **amélioré** ou **dégradé** ? (comptage des deux sens, pas seulement la moyenne) |

**Tests mécaniques exigibles** : (i) `Π=∅ ⇒ Δ=0` bit à bit ; (ii) aucune écriture dans
`Θ` par la couche externe (vérifiable par égalité de `IaPoidsAdaptatifs.effectif()`
avant/après) ; (iii) déduplication d'auteur ; (iv) bornes de `|Δ|` ; (v) non-fuite
temporelle : un pronostic publié après `heureDepart` est **rejeté** à l'écriture.

## B.10 Conservation des pronostics externes — proposition de modèle

Aujourd'hui `insererPronostic` existe mais **n'a aucun producteur**. Proposition de
modèle de ligne (à valider, **non implémenté**) :

```
pronostics(empreinte PK, cle_course, source_publiante, auteur_revendique,
           horodatage_publication, heure_depart_course, discipline, hippodrome,
           classement_json, resultat_officiel, archive)
```

La clé validée `identifiants.cleCourse` (4 parties, hachée) devient **la seule
autorité** de `cle_course`. `empreinte` protège l'idempotence. `heure_depart_course`
permet le **contrôle de non-fuite** (§B.9 v). Conservation sans purge tant que le
résultat officiel n'est pas connu (§25).

## B.11 Défauts internes à régler AVANT toute formule externe

Vous l'avez exigé : « rendre les connaissances réellement accessibles et exploitables ».
Trois points mesurés bloquent toute évaluation honnête de l'externe :

1. **Identité incohérente** (§A.4) — l'externe serait confronté à un interne dont les
   connaissances ne se rattachent pas au même cheval.
2. **`cle_course` sans producteur** (§A.1) — impossible de rattacher un pronostic à une
   course, donc impossible de le confronter puis de le noter.
3. **Tables `chevaux` / `entites_nommees` sans producteur** (§A.3) — la résolution
   d'identité reste au niveau `provisoire` (nom normalisé), ce qui exclut la levée
   d'homonymie que seule une identité fournisseur autoriserait.

**Ordre proposé** : A.4 → A.1 (producteur de course) → A.3 (producteur d'entités) →
puis B.10 (conservation) → puis B.1–B.9 (formules).

## B.12 Ce que je ne propose PAS

- Pas de 20ᵉ critère. Pas de second moteur. Pas de modification directe des 19 poids.
- Pas de coefficient arbitraire (80/20, 70/30, ou tout autre nombre choisi sans mesure).
- Pas de copie du classement externe dans le classement final.
- Pas d'activation de `Φ` sans validation : la couche apprentissage externe sera
  **calculée mais neutre** (`λ = 0`) jusqu'à décision explicite.

---

# PARTIE C — CE QUI RESTE OUVERT

- **Non quantifié** : effet de cascade du correctif `_dateIso` sur la couverture des 19
  critères **via** `_histosDepuisCorpus` (prouvé au niveau producteur : 395 performances,
  183/183 dates ISO, mais pas au niveau de la couverture par critère).
- **Non traité** : liaisons jockey/driver, hippodrome, distance, discipline, historiques
  de cotes, résultats officiels, matrices de critères, connaissance d'apprentissage.
- **Non arbitré** : `ρ_s^(A)` vs `ρ_s^(B)` (§B.3) ; valeurs de `λ_max`, `τ`, `n0`,
  corroboration `φ_s/3` (§B.4–B.5).
- **Non relancée** : suite complète après le dernier commit. Dernière mesure connue :
  3861 tests verts **avant** l'ajout de l'instrument de persistance.

État git : `main`, HEAD `cffde55`, **4 commits locaux non poussés** sur `origin/main`
(`92d75af`). Aucun reset, aucun revert, aucun force-push, aucun tag, aucun APK.
