# RAPPORT CONSOLIDÉ — CHANTIER GLOBAL DES CONNAISSANCES

**État : travaux en cours, jalon identité atteint. Aucun push. Aucune formule implémentée.**

Chaque affirmation ci-dessous renvoie à une **mesure** (commande exécutée ou sortie de
test). Les points non mesurés sont étiquetés **[NON MESURÉ]** et les limites sont
déclarées, pas contournées.

---

# PARTIE 1 — CE QUI A ÉTÉ CORRIGÉ ET POURQUOI

## 1.1 Le défaut fondateur : l'identité du cheval était jetée au décodage

**Mesure** : sur les 44 fichiers `/participants` réels (471 partants), `idCheval` est
publié sur **471/471 (100 %)**, vaut **exactement** `'<nom>-<mère>-<père>'` dans
**471/471** cas, et aucun nom n'apparaît avec deux identifiants différents.

**Défaut** : `PmuParticipant.fromJson` ne lisait ni `idCheval`, ni `nomMere`, ni
`nomPere`. L'identifiant composite authentique — le seul qui distingue deux homonymes —
était **détruit à l'entrée**, rendant D-11 inapplicable.

**Correction** : décodage de `idCheval`, `nomMere`, `nomPere`, `race`, année de course ;
transmission jusqu'à `ZtPartant` (qui ne portait **aucun** identifiant) ; conservation
sous clé `idFournisseur` **à côté** de l'identité interne, jamais fusionnée ; lecture
par identité fournisseur en priorité, repli par nom conservé.

**Limite déclarée** : le PMU publie `idCheval` sur **0 des 10 407** participants de
courses **passées**. La stabilité **historique** de l'identifiant n'est donc **pas
démontrable** avec les données disponibles. Je ne le prétends pas.

## 1.2 Le défaut `robe` — et son ampleur réelle

**Mesure** : `robe` est un **objet** `{code, libelleCourt, libelleLong}` sur
**467/471** partants (**99,2 %**), jamais une chaîne, absent 4 fois. Les 9 autres champs
castés en `String?` sont tous des chaînes.

**Conséquence réelle, mesurée après correctif** : décodage de **471/471 partants, 0
échec** (contre 4/471 décodables avant, 467 levant une exception que
`fetchParticipants` propageait via `rethrow`).

**Correction** : lecture de la valeur publiée (`libelleCourt` → `libelleLong` → `code`).
Aucune donnée inventée.

**[NON MESURÉ]** : je n'ai pas de trace d'exécution **en production réelle** (appareil,
réseau PMU) permettant d'affirmer que ce chemin était effectivement emprunté à chaque
lancement. Ce que je mesure est que, sur les données authentiques, il levait.

## 1.3 Le repli par nom pouvait mélanger deux homonymes

**Défaut** : `statsEntraineurCsv` interrogeait `performancesParNom` et
`_associationsEntraineurDuCheval` par nom normalisé. Deux chevaux homonymes de parents
différents partageaient donc le même nom normalisé : le repli attribuait à l'un les
courses de l'autre — la fusion que D-11 interdit.

**Correction** (`_filtreHomonymes`) — règle volontairement asymétrique :

| Cas | Traitement | Raison |
|---|---|---|
| contenu **sans** `idFournisseur` | **conservé** | connaissance historique non résolue : on préserve le rapprochement futur |
| contenu **avec** le même `idFournisseur` | conservé | même cheval |
| contenu **avec** un `idFournisseur` **différent** | **écarté** | appartenance à l'autre cheval démontrée ⇒ l'inclure serait un mélange |

Aucune donnée n'est supprimée : elle est seulement exclue **de ce calcul**.

## 1.4 Année de course ≠ année de naissance

**Correction** : `anneeNaissanceDerivee` renommé `anneeNaissanceApprochee`, documenté
comme approximation **à ±1 an** (`âge` = années révolues à la date de course).

**Garde-fou** : l'approximation n'est **jamais** transmise à `identiteComposite`
(l'appel de production passe explicitement `anneeNaissance: null`). Une erreur de ±1 an
créerait deux identités pour le même cheval — exactement l'effet inverse de celui
recherché.

## 1.5 Les tables `chevaux` / `entites_nommees` n'avaient aucun producteur

**Mesure** : `upsertCheval` → **0 appelant**, `ajouterAlias` → **0**,
`upsertEntiteNommee` → **0** dans `lib/`.

**Correction** : `ResolveurIdentite` enregistre l'identité au niveau que les données
permettent (`fournisseur` > `composite` > `provisoire`), conserve la graphie observée en
alias et l'identifiant fournisseur comme alias, et enregistre les entités nommées
**avec leur rôle** (jockey/driver/entraîneur/hippodrome). Raccordé dans
`ZoneTurfService` à chaque chargement de partants.

## 1.6 Conservation des pronostics externes — trois maillons manquants

**Mesure** : `insererPronostic` → **0 producteur** ; la table `pronostics` n'avait
**aucun lecteur** (l'écriture était un cul-de-sac) ; la conservation Equidia vivait en
**RAM seule** (`PmuProvider._equidiaCache`) ; `IaPronosticEngine` ne contenait **aucune**
occurrence d'« equidia »/« externe »/« confrontation » ; `pronosticZt` n'était lu que par
3 écrans.

**Correction** : service `DepotPronosticsExternes` (écriture + lecteur
`chargerPronosticsParDate`), déduplication **par auteur revendiqué** — un Equidia relayé
par le PMU produit la **même** empreinte, donc **une** ligne.

**Preuves exécutées** : `[X1] ecrit 0→1` · `[X4] relais PMU du MÊME auteur → doublon,
lignes inchangées` · `[X4] auteur DIFFÉRENT → ecrit` · `[X5] fuite_temporelle` ·
`[X2] R3C4 → 2, R3C9 → 0` · `[X3] après redémarrage → 2 relus`.

## 1.7 Non-fuite temporelle : publication ET acquisition

**Correction** : deux horodatages contrôlés, de natures différentes.

- `publieLe` — déclaré par la source, **falsifiable** (antidatage possible).
- `acquisLe` — instant réel d'obtention par notre système, **factuel**.

Règles : `acquisLe > départ` ⇒ **refus** ; `publieLe > départ` ⇒ **refus** ; départ
**inconnu** ⇒ conservation avec `utilisableAvantCourse: false`, exclue de toute mesure
A/B/C ultérieure.

**Preuve de rigueur** (incident de test instructif) : en ajoutant ce contrôle, mon
propre test a échoué — il soumettait un pronostic pour une course de `2026-11-20`, donc
**déjà partie**. Le contrôle a refusé (`fuite_temporelle`), ce qui démontre qu'il
fonctionne même quand l'appelant ne fait pas attention.

## 1.8 Correction de mon propre diagnostic sur les deux `cleCourse`

Je **retire** l'accusation d'anomalie architecturale. Vérification faite : ce sont deux
**espaces de clés disjoints** — `identifiants.cleCourse` alimente `courses.cle_course` /
`pronostics.cle_course` ; `corpus_performances.cleCourse` alimente
`observations.id_course`. Aucune collision possible. Le vrai constat est ailleurs : la
table `courses` n'a **aucun écrivain**, donc aucune connaissance de course n'est
conservée.

---

# PARTIE 2 — ÉTAT MESURÉ DU RACCORDEMENT DU DÉPÔT

Sur les **45 méthodes** de l'interface `DepotConnaissances` :

**Alimentées et consultées** : `enregistrerObservation` · `chargerObservation` ·
`chargerObservationsParCheval` · `chargerObservationsParType` (ajouté) ·
`insererPerformancesEnLot` · `performancesParNom` · `performancesDuCheval` ·
`upsertElo` / `upsertEloEnLot` / `lireEloEnLot` / `tousLesElo` / `compterElo` ·
`journaliser` · `lireMeta` / `ecrireMeta` · `insererRapport` / `ajouterCopieRapport` /
`compterRapports` · `insererBilan` / `ajouterReferenceBilan` ·
`enregistrerConflit` / `compterReferencesOrphelines` · `chargerPronosticsParDate`
(ajouté) · `insererPronostic` (producteur ajouté) · `upsertCheval` / `ajouterAlias` /
`upsertEntiteNommee` (producteur ajouté).

**Toujours sans appelant** : `chevauxParNom` · `insererPerformance` (doublon mort de
`insererPerformancesEnLot`) · `tousLesBilans` · `tousLesRapports` · `copiesDuRapport` ·
`lireElo` · `ecrireEtatElo` · `journalDeLOperation` · `versionSchema`, et 8 compteurs
(`compterChevaux`, `compterEntites`, `compterBilans`, `compterConflits`,
`compterCopiesRapport`, `compterPronostics`, `compterPronosticsAvecResultat`).

**Qualification §6** : ces méthodes relèvent de « **conservé mais non transmis** ». Elles
ne sont pas des défauts en soi : ce sont des interfaces disponibles que rien n'appelle
encore. Je ne les supprime pas (aucune suppression sans preuve de leur rôle).

---

# PARTIE 3 — CE QUI RESTE OUVERT (sans omission)

## 3.1 Table `courses` — aucun producteur

Aucune connaissance de course n'est persistée. Conséquence : impossible de rattacher un
pronostic à une course par clé, donc impossible de confronter puis de noter. **C'est le
prochain maillon**, et il touche à la structure des clés : il doit passer par la
proposition consolidée, pas par une correction improvisée.

## 3.2 Cascade `_dateIso` non quantifiée sur les 19 critères

Prouvé au niveau **producteur** (395 performances, **183/183** dates ISO via le vrai
chemin `ZoneTurfService.chargerProgramme`). **Non quantifié** au niveau de la couverture
critère par critère via `_histosDepuisCorpus`.

## 3.3 Liaisons non auditées

jockey/driver · hippodrome · distance · discipline · historiques de cotes · résultats
officiels · matrices de critères · connaissance d'apprentissage · `EloService`.

## 3.4 Acquisition authentique des trois sources externes — NON DÉMONTRÉE

Vous avez raison de le pointer : j'ai démontré la **conservation**, pas
l'**acquisition**. État réel :

| Source | Acquisition | Statut |
|---|---|---|
| Equidia | `PmuApiService.fetchPronostics` existe | **aucun appelant de production** — jamais branchée sur le conserveur |
| PMU | `pronostics` dans le Programme ? | **[NON MESURÉ]** — non vérifié |
| Zone Turf | `pronostic_zt` lu du JSON | **lu mais jamais transmis** au conserveur |

**Ce que cela veut dire** : la couche de conservation est prête et prouvée, mais **aucune
des trois sources n'y est encore raccordée**. C'est le travail suivant, et il est
substantiel.

## 3.5 Deux anomalies terrain constatées, non corrigées

`scoreTerrain` rend **55,00** (bonus positif) sur **une seule** observation
(`nbC < 2`), et **0,00** à des chevaux ayant couru sur ce terrain sans jamais placer
(24 cas). Six intitulés de pénétromètre n'ont **aucun** équivalent historique. Ces
points relèvent du **barème** : ils vont dans la proposition métier, pas dans une
correction technique.

## 3.6 Suite de tests

Une exécution complète est en cours. La dernière mesure **terminée** était
`3861 tests, All tests passed` — **avant** les ajouts récents. Je ne peux donc **pas**
affirmer aujourd'hui que la suite est verte.

---

# PARTIE 4 — PROPOSITIONS MATHÉMATIQUES ET FONCTIONNELLES

**Aucune n'est implémentée. Toutes sont soumises à l'étude conjointe.**

## 4.0 Séparation stricte des deux apprentissages

- **Θ** = les 19 poids adaptatifs existants. **Interdit d'écriture** par la couche
  externe. Sa descente de gradient continue de s'appuyer **uniquement** sur le pronostic
  **initial indépendant** et sa matrice des 19 critères.
- **Φ** = nouvel état de confiance externe (source × discipline × situation). N'entre
  **jamais** dans un score de critère ni dans Θ.

`Θ + matrice → P_initial`, puis `f(P_initial, sources, Φ) → P_final`. Le résultat
officiel évalue les deux étages **séparément**.

## 4.1 Lecture par rang (les sources publient un classement, pas des scores)

Pour `N` partants et une source `s`, rang `r_s(c)` :

```
π_s(c) = (N - r_s(c)) / (N - 1)        ∈ [0,1]
```

`π_s` est **indéfini** pour un cheval non cité — jamais 0 par défaut, car
« non cité » ≠ « dernier ».

## 4.2 Consensus pondéré par la confiance

```
Π(c) = Σ_s φ_s · π_s(c) / Σ_s φ_s        (sur les s où π_s(c) existe)
```

Une seule source disponible ⇒ `Π` est cette source. Aucune ⇒ `Π = ∅` ⇒ couche
**entièrement court-circuitée**.

## 4.3 Confiance d'une source : mesurée, jamais postulée

```
φ_s(D) = (n_eff · ρ_s + n0 · 0.5) / (n_eff + n0)
n_eff  = Σ_j exp(-(t - t_j)/τ)
```

Deux définitions candidates de `ρ_s`, **à trancher ensemble** :

- **ρ_s^(A)** — corrélation de rang (Spearman) source ↔ arrivée. Mesure toute la
  sélection. Limite : sensible aux non-partants.
- **ρ_s^(B)** — taux de réussite du TOP-`k` comparé au hasard `k/N`. Robuste,
  interprétable. Limite : n'exploite que la tête.

**Ma recommandation** : `ρ_s^(B)` d'abord (peu de données requises), `ρ_s^(A)` ensuite.

## 4.4 Indépendance — déduplication par AUTEUR

Deux pronostics sont **le même** si `(auteurRevendique, classement)` est identique. La
déduplication se fait sur **l'auteur**, pas sur la plateforme. Dans `Π`, on ne garde que
la meilleure source du groupe d'indépendance ; les autres comptent comme corroboration
avec un poids **strictement inférieur**.

## 4.5 Ajustement borné, relatif à la moyenne

```
Π̄ = moyenne(Π)  sur les partants où Π est défini
Δ(c) = λ · C_int · κ(c) · (Π(c) - Π̄)
P_final(c) = P_initial(c) · (1 + Δ(c))      puis renormalisation
```

Propriétés **vérifiables mécaniquement** : `Π = ∅ ⇒ Δ = 0` exactement (neutralité
stricte) ; `|Δ|` borné ; aucune écriture dans Θ.

## 4.6 Confiance interne `C_int` et `κ(c)` — À ÉTUDIER, NON VALIDÉS

Vous avez raison d'exiger une analyse approfondie : **aucune valeur n'est validée**.

- `C_int` par **dispersion** des scores internes : hypothèse à éprouver (une course plate
  n'est pas nécessairement incertaine ; un écart-type élevé peut venir d'un score
  aberrant isolé).
- `κ(c)` par **couverture** des critères : hypothèse à éprouver (19 critères n'ont pas un
  poids égal ; compter une couverture brute suppose une équipondération qui n'existe
  pas).

**Je ne recommande aucune de ces deux formes en l'état.** Elles doivent être comparées
à des alternatives (par exemple `C_int` mesurée historiquement par discipline, et `κ(c)`
pondérée par le poids réel du critère).

## 4.7 Mesures A/B/C (§23)

| Mesure | Objet |
|---|---|
| **A** | `P_initial` vs arrivée officielle |
| **B** | chaque source seule vs arrivée |
| **C** | `P_final` vs arrivée |
| **A→C** | comptage des **améliorations ET des dégradations** — pas seulement la moyenne |

## 4.8 Rapprochement historique — proposition (votre demande explicite)

Les performances passées n'ont **aucun** `idCheval` (0/10 407). Leur résolution ne doit
pas être abandonnée. Proposition, sans fusion arbitraire :

1. **Conserver l'attribut brut** (`nom_cheval_brut`) — déjà fait.
2. **Conserver la provenance et la date** — déjà fait.
3. **Rattacher par identité fournisseur uniquement quand elle est démontrée** : une
   performance passée se rattache au cheval `X` si, à cette date, `X` courait avec
   l'identifiant fournisseur connu. Cela suppose de conserver les `idCheval` des
   **courses courantes** (fait) et de les apparier aux historiques par
   `(date, hippodrome, numPmu)` — **[NON IMPLÉMENTÉ, À DISCUTER]**.
4. **Maintenir les identités non résolues séparées**, avec la possibilité de les
   rapprocher plus tard.
5. **Jamais** de fusion sur le seul nom normalisé.

---

# PARTIE 5 — ÉTAT GIT ET CONFORMITÉ

- Branche `main`, HEAD `ca4630a`, **9 commits locaux non poussés** sur `origin/main`
  (`92d75af`).
- Aucun push, aucun reset, aucun revert, aucun force-push, aucun tag, aucun APK, aucun ZIP.
- Aucun mécanisme protégé modifié : ni gradient, ni poids, ni seuils, ni barèmes, ni
  formules de critères, ni apprentissage TOP3, ni calibration de confiance.
- **Aucune nouvelle formule implémentée.**
- `flutter analyze lib/` → **No issues found**.
