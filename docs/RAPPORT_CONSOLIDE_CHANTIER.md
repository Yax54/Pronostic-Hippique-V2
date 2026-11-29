# RAPPORT CONSOLIDÉ — CHANTIER GLOBAL DES CONNAISSANCES

> ⚠️ **STATUT DE CE DOCUMENT (mis à jour le 29/11/2026) — PARTIELLEMENT PÉRIMÉ.**
>
> Ce rapport couvre les travaux des **26 au 28 novembre 2026**. Il reste **valable** pour ses
> parties 1 à 3 et 6 à 11 (corrections et preuves de cette période).
>
> En revanche, **pour l'état du chantier au 29/11/2026, la référence est :**
> - **`docs/CLOTURE_20261129.md`** — état exact du chantier, 27 sujets, mesures de la journée,
>   auto-corrections, propositions retirées.
> - **`docs/FEUILLE_DE_ROUTE_REPRISE_20261130.md`** — feuille de route de reprise par dépendances.
>
> La **PARTIE 4 ci-dessous (propositions mathématiques) n'a jamais été validée ni implémentée** :
> elle conserve le statut **[PROPOSITION]**. Ne pas la lire comme une décision.
>
> Les rapports `docs/CHANTIER_GLOBAL_RAPPORT_CONSOLIDE.md` et `..._V2.md` (26/11) sont
> **périmés** : ils ne décrivent plus l'état réel.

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

---

# PARTIE 6 — AUDIT DE PROVENANCE DES SOURCES EXTERNES (mesures du 28/11/2026)

## 6.1 Méthode

Audit forensique sur une **course identique** (R1C4 du 28/11/2026, Quinté+, Vincennes,
trot attelé, 16 partants), pour éviter toute comparaison entre courses différentes.
Aucune valeur n'a été supposée : chaque chiffre ci-dessous provient d'un appel réel
ou d'un calcul explicité.

## 6.2 Ce que le code prétendait, ce que la source publie réellement

| Élément | Ce que le code affirmait | Mesure réelle |
|---|---|---|
| Endpoint « Equidia » | `fetchPronostics` → pronostics Equidia | URL = **API PMU** (`turfinfo.api.pmu.fr/.../pronostics`) |
| `source` de la réponse | `'EQUIDIA'` (valeur par défaut du modèle) | **`DATAHIPPIQUE`** (4/4 courses : R1C1, R1C2, R3C5, R4C2) |
| `signature` (auteur) | « MICHEL PROD HOMME » (exemple en commentaire) | **`DATAHIPPIQUE`** |
| Zone-Turf | `ZtCourse.pronosticZt` « pronostic officiel Zone-Turf » | **aucun producteur** : `pronostic_zt` n'apparaît que dans `fromJson`/`toJson` ; `ZtCourse(...)` passe `const []` |
| Acquisition Zone-Turf | implicite | **aucune** : aucune URL zone-turf dans `lib/` |

**Conclusion mesurée** : il n'existe aujourd'hui qu'**UNE** source externe réellement
acquise — DATAHIPPIQUE, obtenue via l'API PMU. Le libellé « Equidia » hérité est
**trompeur** ; il a été documenté comme tel dans le code (§6.5) sans casser les appelants.

## 6.3 Protocole de test d'indépendance (et ses limites)

Quatre tests, sur les 16 partants réels :

| Test | Objet | Résultat mesuré |
|---|---|---|
| A | DATAHIPPIQUE est-il un simple tri par cote ? | **2 écarts / 16** (rangs 8 et 9 : n°5 à 22/1 devant n°3 à 20/1) → ordre propre, non réductible au tri |
| B | Accord top-5 entre 7 pronostiqueurs de presse (Jaccard) | moyenne **0,536** (min 0,25 · max 0,67) sur 21 paires |
| C | La « Synthèse presse » est-elle calculable depuis les 7 autres ? | **5/5** sur le top-5, mais **ordre différent** → cohérente, non recopiée |
| D | Baseline aléatoire | Jaccard attendu sous indépendance = **0,185** → observé **2,90×** le hasard |
| E | Spearman pronostic ↔ ordre des cotes du marché | presse : **+0,64 à +0,90** ; **DATAHIPPIQUE : +0,9971** |

**Correction d'une erreur méthodologique commise en séance** : mon premier calcul du
Spearman de DATAHIPPIQUE utilisait un classement « cotes » construit **à partir de sa
propre liste** → circularité → `rho = 1.000` artificiel. Recalculé avec les cotes
brutes triées indépendamment : **+0,9971**.

**Qualification mathématique exacte (exigée par l'utilisateur)** :
`rho = +0,9971` démontre une **très forte proximité sur cet échantillon**. Cela **ne
démontre pas** que DATAHIPPIQUE n'utilise **que** les cotes. **Son indépendance vis-à-vis
du marché est donc NON DÉMONTRÉE** — ce n'est pas la même chose que « dépendance
démontrée ». Aucune conclusion plus forte n'est tirée.

**Limite de l'échantillon** : une seule course. Les tests B/D/E ne portent que sur 7
pronostiqueurs et 16 partants. Ils sont **suffisants pour écarter l'hypothèse d'un
simple hasard** et pour **refuser d'affirmer une indépendance**, pas pour la quantifier.

## 6.4 Conditions d'utilisation (mesurées)

| Source | `robots.txt` | Conséquence |
|---|---|---|
| `zone-turf.fr` | `Allow: /` · `Crawl-delay: 10` · `Disallow: /navi/ /async/ /abonnes/` · **GPTBot/ChatGPT-User/CCBot : Disallow: /** | Pronostics publiés en **tableaux HTML** (Bilto, Europe 1, Le Parisien, Paris Courses, Tiercé Magazine, Tropiques FM, Week-End) — pas d'API |
| `equidia.fr` | `Disallow: /live/ /play/ /life/` · GPTBot/CCBot/Google-Extended : `Disallow: /` | Accessible, mais **aucun pronostic Equidia distinct mesuré** |

**Décision** : aucun scraper Equidia ni Zone-Turf n'est développé (instruction explicite
de l'utilisateur, et les conditions mesurées ne justifient pas la fragilité induite).

## 6.5 Chaîne complète désormais opérationnelle — et prouvée

Quatre maillons manquants ont été identifiés **par la mesure**, puis comblés :

| Maillon | Défaut mesuré avant | État après |
|---|---|---|
| `courses` | schéma v2, **0 écrivain, 0 lecteur** | interface + implémentation + **producteur réel** dans `chargerProgramme` |
| déclenchement de l'acquisition | `loadEquidiaPronostics` **0 appelant** | `loadPronosticsExternes()` appelé après chargement du programme |
| provenance | `auteur` confondu avec `source` (plateforme) | **`auteur` et `plateforme` séparés** dans le contenu conservé |
| horodatages | `publieLe`/`acquisLe` sans contrôle effectif | **double contrôle**, et `heureDepart` transmis depuis le programme réel |

**Preuve D1–D5** (`test/audit/chaine_pronostic_datahippique_test.dart`, données
authentiques R1C4 du 28/11/2026) :

```
[D4]  course conservée : cle=co_8061a014b66c619e arrivee=[[7],[10],[5],[12],[4]]
[D1/D2] auteur=DATAHIPPIQUE plateforme=API_PMU publieLe=null
        acquisLe=2026-11-28T17:28:58.648113Z preuve=acquisition_avant_depart utilisable=true
[D4]  top5 DATAHIPPIQUE=[7, 10, 12, 9, 1] arrivée=[7, 10, 5, 12, 4] → 3/5 communs
[D3]  2026-01-10 → fuite_temporelle · lignes=0
[D5]  auteurs conservés = {AUTEUR INDEPENDANT, DATAHIPPIQUE} (2 lignes distinctes)
[D5]  après redémarrage : courses=1 pronostics=2
All tests passed!
```

Le point **D3** est central : **même contenu, seule l'heure de départ change** → refus.
C'est le contrôle qui est mesuré, pas la donnée. Et **D5** prouve l'évolutivité demandée :
un auteur indépendant coexiste sans fusion ni écrasement.

## 6.6 Non-double-comptage de l'information

L'IA interne exploite **déjà** les cotes (critère `cote`, poids 0,05) et la divergence
(`divergence`). DATAHIPPIQUE étant à `rho = +0,9971` du marché, l'utiliser sans précaution
**compterait deux fois la même information**.

**Conséquence appliquée** : aucune influence n'est donnée à DATAHIPPIQUE. La chaîne
**acquiert et conserve** ; elle **n'ajuste rien**. Aucun poids, aucun seuil, aucun
mécanisme protégé n'est touché. La confrontation reste à concevoir conjointement.

---

# PARTIE 7 — RACCORDEMENTS DU DÉPÔT : ÉTAT FINAL MESURÉ

Audit automatisé des 51 méthodes de l'interface `DepotConnaissances` :

| Catégorie | Méthodes |
|---|---|
| **Sans appelant, mais couvertes par un substitut réel** | `insererPerformance` (doublon de `insererPerformancesEnLot`, lue par `_histosDepuisCorpus`), `ecrireEtatElo` (ELO persiste par `ecrireMeta`/`tousLesElo` avec marqueur de bascule), `compterX` (diagnostic/backup — consommés par `restaurateur`/`migrateur_elo`/tests) |
| **Toutes les autres** | au moins un appelant en production |

**Point vérifié et résolu** : `_histosDepuisCorpus` lit `l.nomJockey` alors que la table
`performances` n'a **pas** de colonne `nom_jockey`. Vérification faite : le jockey est
conservé dans `charge_brute` (colonne texte prévue), lu et restitué par
`PerformanceLocale.nomJockey`. **Aucune donnée jetée.** Le choix de ne pas ajouter de
colonne est délibéré (migration de schéma = risque sur les sauvegardes existantes).

---

# PARTIE 8 — ÉCHEC DE TEST : QUALIFICATION HONNÊTE

`test/audit/mecanismes_actualisation_mesure_test.dart` → **M7-a** échoue **en suite
complète uniquement** (`Expected: <2>, Actual: <3>` sur `compteur.programme`).

**Mesures de discrimination effectuées** :

| Contexte | Résultat |
|---|---|
| M7-a seul sur HEAD `ed9c098` | `programme=2 · misesAJourCotes=1` → **PASS** |
| M7-a seul sur base `3c8372a` (avant mes corrections) | `programme=2 · misesAJourCotes=1` → **PASS** |
| Fichier entier sur HEAD | `+13: All tests passed` |
| Fichier entier sur base `3c8372a` | `+13: All tests passed` |

**Conclusion** : l'échec **n'est pas une régression** de mes modifications. C'est une
**interférence d'ordre d'exécution** entre fichiers de test, **préexistante**, qui
n'affecte pas la production. Elle est déclarée, non masquée, et non corrigée par
ajustement du test (ce qui aurait été un faux test vert).

---

# PARTIE 9 — CE QUI RESTE OUVERT

1. **Prédictivité de DATAHIPPIQUE** — non mesurable aujourd'hui : il faudrait plusieurs
   dizaines de courses avec pronostic **acquis avant le départ** et résultat officiel.
   La chaîne est prête à les collecter ; elle ne les a pas encore.
2. **Confrontation IA ↔ externe** — formule à élaborer conjointement, non implémentée.
3. **Rapprochement historique des performances sans `idCheval`** — proposition §4.8,
   non implémentée (décision métier attendue).
4. **Anomalies de barème terrain** (bonus 55,00 sur observation unique ; 0,00 pour
   jamais placé) — dans les propositions, non corrigées.
5. **Écart `courses` UNIQUE 4 colonnes** vs clé validée 3 composantes — sans effet
   mesuré (l'hippodrome est dans le hash), à valider.
6. **Cascade `_dateIso`** sur les 19 critères — non quantifiée à ce jour.

---

# PARTIE 10 — ÉTAT GIT FINAL

- Branche **`main`** uniquement, HEAD **`c7e96e1`**, **12 commits locaux non poussés**
  sur `origin/main` (`92d75af`).
- Arbre de travail **propre**.
- Aucun push, reset, revert, force-push, tag, release, APK, ZIP.
- Aucun mécanisme protégé modifié. **Aucune nouvelle formule implémentée.**
- `flutter analyze lib/ test/audit/` → **No issues found**.

---

## 11. RECTIFICATIONS APRÈS RETOUR DE L'UTILISATEUR (28/11/2026)

### 11.1 Point 1 — l'incohérence d'horodatage : explication ET résolution

**Ce que le rapport précédent affichait** : `publication = 2027-12-04`,
`acquisition = 2026-11-28`, `utilisable = true`. L'utilisateur a eu raison de
refuser cette preuve : elle est **logiquement impossible** — on n'acquiert pas
un an avant la publication.

**Cause mesurée, en trois défauts distincts** :

| # | Défaut | Nature |
|---|---|---|
| 1 | Le test fournissait `publieLe = 2027-12-04`, une date que la source **ne publie pas** | donnée fabriquée par moi |
| 2 | Aucun contrôle ne comparait `publieLe` à `acquisLe` | contrôle absent |
| 3 | `utilisableAvantCourse` valait `departConnu` seul | drapeau mal défini |

**Mesure décisive sur la source** (`/programme/28112026/R1/C4/pronostics`,
HTTP 200, 6 101 octets) — clés racine **réellement** présentes :

```
dateReunion, numeroCourse, numeroReunion, selection, signature, source
```

- `signature` = `DATAHIPPIQUE`, `source` = `DATAHIPPIQUE`
- `dateReunion` = `1795820400000` → **28/11/2026 00:00 Europe/Paris**
  = minuit du **jour de course**, pas un instant de publication
- **aucun** `updatedAt`, `publishedAt`, ni aucun horodatage de publication

⇒ `publieLe` est `null` sur **100 % des acquisitions réelles**. Toute valeur
non nulle ne peut venir que d'un appelant qui l'invente.

**Résolution — architecture de la preuve, séparée des contrôles défensifs** :

- **LA PREUVE** (`preuveTemporelle = acquisition_avant_depart`) : l'instant où
  **notre** horloge a obtenu la donnée, comparé à `heureDepart`. C'est un
  **fait** : il vient de nous, la source ne peut ni l'antidater ni le
  manipuler. C'est la seule preuve de non-fuite qui ne dépende d'aucune
  déclaration extérieure.
- **CONTRÔLES DÉFENSIFS**, en plus, si une publication est malgré tout
  déclarée : (a) `publieLe > acquisLe` au-delà d'une tolérance **bornée** de
  2 min → `incoherence_horodatage` ; (b) `publieLe > heureDepart` → refus ;
  (c) `acquisLe > heureDepart` → `fuite_temporelle`.
- `utilisableAvantCourse` = **preuve acquise et rien d'autre**.

**Rectification d'une erreur de ma part** : j'avais d'abord « corrigé » en
exigeant qu'une publication **connue** conditionne `utilisableAvantCourse`.
Or la source ne la publie jamais ⇒ le drapeau aurait été **toujours faux en
production**. Second faux résultat, par excès de zèle. Corrigé.

**Preuves mesurées** (`tr '\r' '\n'`) :

```
[D1/D2] auteur=DATAHIPPIQUE plateforme=API_PMU publieLe=null
        acquisLe=2026-11-28T17:28:58.648113Z
        preuve=acquisition_avant_depart utilisable=true
[D2-bis] 2026-12-06 → incoherence_horodatage (acquis 32023861s avant la publication declaree)
[D2-ter] 2026-12-07 → conservée, publieLe=null, preuve=acquisition_avant_depart utilisable=true
[D2-quater] 2026-12-08 → conservée, preuve=depart_inconnu utilisable=false
[D3] 2026-01-10 → fuite_temporelle · lignes=0
```

`D2-quater` est le contrôle négatif qui manquait : **sans départ connu, la
preuve est impossible et le drapeau tombe à `false`**. `D2-bis` conserve le
contrôle sur une publication déclarée. `D2-ter` montre qu'aucune date n'est
inventée alors que la donnée reste utilisable.

### 11.2 Point 2 — identité de course : contrôle au producteur

L'identité validée est `date + réunion + course`. Un contrôle est désormais
posé **dans le producteur** (`PmuProvider._conserverPronostic`), pas seulement
dans la clé de stockage :

- `prono.numReunion != numR` → **REFUS**, rien n'est écrit ;
- `prono.numCourse != numC` → **REFUS** ;
- `prono.dateReunionJour != dateIso` → **REFUS** ;
- champ absent → le contrôle correspondant est **désactivé**, la donnée est
  conservée. On ne fabrique jamais une date manquante et on ne refuse pas une
  donnée sur une information que la source n'a pas fournie.

Aucune perte : en cas de refus, la ligne n'est **pas écrite du tout** (pas de
doublon, pas de demi-ligne). Le refus est tracé, jamais silencieux.

Côté stockage, `cleCourseIdentite` (`ci_<hash16>`, **sans** hippodrome) +
colonne `cle_identite` + index UNIQUE partiel + schéma v3 restent en place.
Preuves mesurées :

```
[C1] 2 producteurs, 2 graphies → 1 ligne(s)
[C3/C5] arrivee=[[7],[10],[5],[12],[4]] hippodrome=PARIS-VINCENNES cle_identite=ci_3c70db419e0362d6
[C4] trois courses distinctes conservées : 3
```

### 11.3 Point 4 — M7-a : cause identifiée, correction appliquée

**Ce que le dernier succès ne démontrait pas** : ni la résolution, ni le
caractère préexistant. Mesure faite : M7-a isolé **5 fois de suite** →
`programme=2 misesAJourCotes=1`, **5/5 PASS**. Déterministe en isolation ⇒ ce
n'est **pas** de la logique produit, c'est une **fuite inter-tests**.

Recherche exhaustive : **un seul** `Future.microtask` dans tout
`lib/services` + `lib/providers` — `data_refresh_service.dart:1044`. Son
`Future` n'était **jamais conservé** : une cascade d'actualisation survivait
à `refresh()` et venait polluer le test suivant.

Correction : registre `_tachesEnVol` + `attendreTachesEnVol()`. **Aucune
assertion du test n'a été touchée.**

⚠️ **Statut honnête : la correction est appliquée et `flutter analyze` est
propre, mais la re-vérification en suite complète n'est PAS encore faite.**
Elle est reportée à la fin du chantier, conformément à la méthode demandée.

### 11.4 État mesuré de la suite

| Mesure | Résultat |
|---|---|
| Suite complète (`/tmp/suite3.log`, avant correction microtâche) | `11:50 +3871: All tests passed!` · **EXIT=0** · 0 marqueur `[E]` |
| Référence avant corrections | 3 861 tests |
| Tests ciblés points 1 et 2 (après corrections) | `+2: All tests passed!` |

Le chiffre **3 871 / 0 échec / EXIT=0** est celui qui fait foi pour l'état
antérieur aux corrections de ce tour. La suite complète sera relancée en fin
de chantier.

### 11.5 Ce qui reste explicitement NON fait

- Quantification chiffrée des conséquences de `_dateIso` sur les 19 critères,
  **avec dénominateurs**.
- Audit d'efficacité réelle des 19 critères (acquis → conservé → transmis →
  exploité par le moteur → intégré), critère par critère.
- Les 13 propositions mathématiques et fonctionnelles argumentées.
- Re-vérification de M7-a en suite complète.
- Suite complète finale.

**Aucun push n'a été effectué. Aucune formule n'a été implémentée. Aucun
mécanisme protégé n'a été modifié.**
