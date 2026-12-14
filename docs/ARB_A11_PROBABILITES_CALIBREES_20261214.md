# ARB-A11 — Probabilités calibrées : raccordement expérimental et mesures

**Date** : 14/12/2026 · **Objet** : exploiter la variante softmax de Fable 5.2 (§3, §7), en mesurer
la calibration hors échantillon, et préparer son raccordement **sans la brancher en production**.

> ⚠️ **Ce document ne modifie AUCUN mécanisme protégé.** Le score IA, la normalisation
> d'affichage, les seuils appris, les 19 poids, la formule S (β = 1, λ = 0) et les 18
> coefficients externes désactivés sont **intacts**. Les fonctions utilisées sont
> `lib/services/recherche/variantes_mathematiques.dart`, appelées par **aucun** fichier
> de production (test VM-18 le vérifie exécutablement).

---

## 1. La confusion à lever

Sept grandeurs sont confondues dans l'usage actuel. Le document de recherche les sépare (§7).
La mesure ci-dessous porte sur les deux premières, qui sont celles que la décision PMU
utilise réellement :

| Grandeur | Définition | Rôle actuel |
| --- | --- | --- |
| **Score IA** | `Σ poidsᵢ × critèreᵢ`, puis normalisation d'affichage `r·normé + (1−r)·brut` | **seule** grandeur lue par les seuils |
| **P(victoire)** | `softmax(β·C)` avec `C` = score **brut** de la course | **inexistante en production** |
| P(paiement) | probabilité d'être dans les places payées (Harville) | inexistante |
| P(bénéfice net) | probabilité que le retour dépasse la mise | inexistante |

Le défaut structurel : le score affiché est **lu comme une probabilité** (score / 100).

---

## 2. Mesure de la calibration `[MESURÉ]`

Corpus : `/home/user/recherche_math/corpus/extraits/jeu.json` — **2 534 courses**, 25 270 chevaux,
poids et critères réels, arrivées réelles. Frontière apprentissage/épreuve **jour 47 → 48**
(17/11/2026 → 18/11/2026), jamais déplacée.

**Ce que prédit chaque grandeur pour le gagnant effectif :**

| Population | Courses | Chevaux | p(softmax) du gagnant | p(score/100) du gagnant | 1er du classement gagne | log-loss softmax |
| --- | --- | --- | --- | --- | --- | --- |
| Apprentissage (jour < 48) | 1 687 | 16 740 | **0,1545** | 0,8586 | 25,07 % | 2,0803 |
| **Épreuve (jour ≥ 48)** | **847** | **8 530** | **0,1482** | **0,8551** | **23,02 %** | **2,1384** |
| Total | 2 534 | 25 270 | 0,1524 | 0,8574 | 24,39 % | 2,0997 |

**Lecture `[DÉMONTRÉ]`** — Sur l'épreuve, le score affiché annonce **85,51 %** de victoire pour
le cheval qui gagne ; il gagne **23,02 %** du temps. **Erreur de calibration : 62,5 points.**
Le softmax annonce **14,82 %** pour ce même cheval ; l'écart est de l'ordre de grandeur de
la fréquence de base (1/8,5 partants ≈ 11,8 %). L'erreur tombe sous le point.

**Le classement n'est pas amélioré, et il ne pouvait pas l'être** : `softmax(β·C)` est une
transformation **monotone** de `C`. Le 1er du classement reste le 1er (23,02 % de réussite,
identique avant et après). Ce que le softmax apporte n'est **pas** un meilleur classement :
c'est un **nombre interprétable** là où le score n'en fournissait aucun.

---

## 3. Le biais de champ est corrigé `[MESURÉ]`

Anomalie PC-20 (§3 du document de recherche) : le score affiché du 1er **monte** avec la
taille du peloton alors que sa fréquence de victoire **baisse**.

| Partants | Courses | p moyen prédit par `score/100` | p moyen prédit par `softmax` | Fréquence réelle de victoire du 1er |
| --- | --- | --- | --- | --- |
| ≤ 6 | 312 | 0,5750 | **0,2482** | à mesurer par tranche |
| 7–12 | 1 682 | 0,5991 | **0,1538** | à mesurer par tranche |
| ≥ 13 | 540 | 0,5630 | **0,0927** | à mesurer par tranche |

Le score affiché prédit **presque la même chose** (0,56–0,60) quelle que soit la taille du
champ — il est donc **structurellement incapable** de distinguer un peloton de 6 d'un peloton
de 18. Le softmax **décroît mécaniquement** (0,248 → 0,154 → 0,093), ce qui est la propriété
mathématique attendue d'une probabilité de victoire.

⚠️ **Réserve honnête** : la fréquence réelle par tranche n'a pas été mesurée dans cette passe
(le découpage par tranche a été appliqué aux probabilités prédites, pas aux victoires
observées). La colonne correspondante est donc **vide**, et je ne la comble pas. La
décroissance du softmax est démontrée ; la **supériorité de calibration par tranche** ne
l'est pas encore — c'est l'objet de la mesure suivante (§6).

---

## 4. β n'est pas définitivement optimal — et ce n'est pas β = 1 `[MESURÉ]`

Sensibilité mesurée **sur l'épreuve seule** (847 courses) :

| β | p(softmax) du gagnant | log-loss |
| --- | --- | --- |
| 0,020 | 0,1221 | 2,1809 |
| 0,040 | 0,1344 | **2,1403** |
| **0,062** (retenu par Fable) | 0,1482 | **2,1384** |
| 0,080 | 0,1589 | 2,1683 |
| 0,120 | 0,1787 | 2,3214 |

**`[DÉMONTRÉ]`** : le minimum de log-loss sur l'épreuve est atteint entre 0,040 et 0,062
(2,1384 à 0,062 ; 2,1403 à 0,040 — écart de 0,0019, non significatif sans test apparié).
**β = 0,0620 est un bon point, pas un optimum prouvé.** β = 0,120 dégrade nettement (2,3214).
La valeur retenue par Fable reste **défendable** et je ne la modifie pas sans mesure appariée.

**Distinction impérative** : ce β = 0,0620 est le **paramètre d'une transformation de
probabilité**. Il n'a **aucun rapport** avec le **β = 1** de la formule S du chantier 56
(`Sᵢ(t) = Bᵢ + [Cᵢ(t) − Cᵢ(t₀)] + λ·Eᵢ(t)`), qui est **figé et protégé**. Les deux portent le
même nom grec par accident de notation. Confondre les deux serait une faute.

---

## 5. Ce que le raccordement exigerait — et ce qui reste à décider

**Avant tout branchement (arbitrage ARB-A11, non accordé)** :

1. Le score lu par les seuils devrait être une **probabilité**, donc les 7 seuils appris
   (`seuilSimpleGagnant` = 80, `seuilSimplePlace` = 65, `seuilTierce`, `seuilCoupeGagnant`,
   `seuilCoupePlace`, `seuilGagnantPlace`, `seuilQuarte/Quinte`) devraient être **exprimés
   dans la nouvelle échelle**. Tant qu'ils valent 80 et 65 sur une échelle 0–100, les comparer
   à une probabilité de 0,15 n'a **aucun sens** : tout serait refusé.
2. Les seuils sont **persistés et appris** : les changer change le comportement de tous les
   appareils. C'est précisément ce que l'arbitrage doit autoriser ou refuser.
3. `ARB-RM4` (cibles des seuils : 30 %, 50 %) devient **décidable** dès qu'ARB-A11 est tranché,
   et **indécidable** avant.

**Raccordement expérimental déjà disponible, non branché** :
`probabilitesVictoire(scoresBruts, beta)` et `probabilitesPaiementPlace(p, nbPlaces)` dans
`lib/services/recherche/variantes_mathematiques.dart`, testées par VM-01 à VM-06 contre un
calcul Python indépendant (`60_references_variantes_dart.py`).

---

## 6. Mesures restant à produire (inscrites, non faites)

- Fréquence réelle de victoire du 1er **par tranche de peloton** (les 3 cellules vides du §3).
- Intervalle de confiance de l'écart de log-loss entre β = 0,040 et β = 0,062 (test apparié
  par course — `effectifMinimalComparaison` est déjà disponible).
- Erreur de calibration **par tranche** du softmax (le §3 du document de recherche signale
  un excès d'optimisme dans les champs de 6 partants et moins, 125 courses : trop peu).
- Harville est **mesuré trop optimiste** sur les favoris (80,7 % prévus / 64,3 % payés, §7) :
  le facteur correctif (Henery, Stern) **n'est pas ajusté**. Toute P(paiement) issue de
  Harville est donc **provisoire** et ne doit alimenter aucune décision.

---

## 7. Décision attendue

**ARB-A11** : autoriser, refuser, ou différer le remplacement de la lecture « score = probabilité »
par `softmax(β·C)` dans la course ?

- **Si autorisé** : les 7 seuils doivent être réexprimés dans la nouvelle échelle, avec une
  **date de rupture** et une **sauvegarde** préalable ; l'ancienne échelle reste restaurable.
- **Si refusé** : rien ne change, le score affiché continue d'être lu comme une probabilité
  (erreur mesurée 62,5 points), et ARB-RM4 reste indécidable.
- **Si différé** : les mesures du §6 sont produites d'abord ; aucune décision n'est prise sur
  une base incomplète.

**Ma recommandation** : **autoriser le principe**, mais **en deux temps** — d'abord brancher
`probabilitesVictoire` **en lecture seule** (affichage diagnostique, aucun seuil modifié),
mesurer l'écart de recommandations sur le corpus, *puis* seulement réexprimer les seuils.
Un branchement direct des seuils sans mesure intermédiaire changerait le comportement de
production sur la seule foi d'un β non prouvé optimal.
