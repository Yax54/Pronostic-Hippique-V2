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

> ═══════════════════════════════════════════════════════════════════════════
> **RECTIFICATION DU 14/12/2026 — DETTE DOCUMENTAIRE SOLDÉE (ARB-A11).**
>
> Les chiffres **14,82 %** et **23,02 %** qui figuraient ici étaient **deux
> grandeurs distinctes**, présentées comme comparables. Leur écart annoncé
> (« sous le point ») était donc **arith-métiquement sans fondement**. Ce
> paragraphe est remplacé par la mesure `outils/71_arb_a11_calibration.py`
> (journal : `outils/71_arb_a11.log`).
>
> Trois fautes précises sont corrigées :
>
> | # | Faute d'origine | Correction |
> |---|---|---|
> | 1 | 25 270 chevaux au lieu de **30 378** : les 5 108 partants sans `place` étaient exclus, donc les **perdants n'étaient jamais pénalisés** | la log-loss porte sur **tous** les partants |
> | 2 | 14,82 % = p attribuée au **gagnant** ; 23,02 % = fréquence de victoire du **1er sélectionné**. Deux quantités différentes | couple comparable = **p(1er sélectionné) vs fréquence de victoire du 1er** |
> | 3 | log-loss **2,1384** = valeur par COURSE, calculée sur les seuls gagnants | log-loss par **PARTANT** = **0,1906** — les deux échelles ne se comparent pas |
>
> **Hiérarchie de confiance** : les chiffres de ce §2 sont `[MESURÉ]`. La
> **version antérieure était fausse** et ne doit plus être citée.
> ═══════════════════════════════════════════════════════════════════════════

Corpus : `/home/user/recherche_math/corpus/extraits/jeu.json`.

**Populations réelles** `[MESURÉ]` :

| Population | Partants | Avec place | Sans place |
| --- | --- | --- | --- |
| Total | **30 378** | 25 270 | **5 108** |

Courses à gagnant unique : **2 531** — apprentissage 1 685 (jour < 48), **épreuve 846** (jour ≥ 48).

**Évaluation sur TOUS les partants (perdants compris), β = 0,0620** :

| Population | Chevaux évalués | Log-loss / partant | Brier | ECE | p moyenne du gagnant | p du 1er sélectionné | fréquence de victoire du 1er |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Apprentissage | 20 039 | 0,1892 | 0,07332 | **0,0012** | 0,1303 | 0,2248 | 0,2243 |
| **Épreuve** | **10 300** | **0,1906** | **0,07261** | **0,0058** | 0,1224 | **0,2223** | **0,2045** |

**Lecture `[DÉMONTRÉ]` — le couple enfin comparable** : sur l'épreuve, le
softmax attribue au 1er sélectionné **22,23 %** de victoire ; ce cheval gagne
**20,45 %** du temps. **Écart : +1,78 point.** Ce n'est ni « sous le point »
(ancienne affirmation, sans fondement) ni une faute grave : c'est un
**optimisme modéré, du même ordre que la fréquence de base**.

L'**ECE de 0,0058** établit la calibration `[MESURÉ]` : sur l'épreuve, l'écart
moyen entre probabilité annoncée et fréquence observée est de **0,58 point de
pourcentage**. Le softmax est donc **calibré**, et c'est sa seule qualité
démontrée.

**Le classement n'est pas amélioré, et il ne pouvait pas l'être** : `softmax(β·C)` est une
transformation **monotone** de `C`. Le 1er du classement reste le 1er. Ce que le softmax
apporte n'est **pas** un meilleur classement : c'est un **nombre interprétable** là où le
score n'en fournissait aucun.

**Fiabilité de l'épreuve** `[MESURÉ]` : les tranches hautes sont **peu peuplées**, et je
ne le masque pas —

| Tranche prédite | Chevaux | p prédite moy. | Fréq. observée | Écart |
| --- | --- | --- | --- | --- |
| [0,0 ; 0,1[ | 7 700 | 0,0544 | 0,0584 | −0,0040 |
| [0,1 ; 0,2[ | 2 061 | 0,1351 | 0,1295 | +0,0056 |
| [0,2 ; 0,3[ | 386 | 0,2379 | 0,2021 | +0,0358 |
| [0,3 ; 0,4[ | 116 | 0,3396 | 0,3103 | +0,0293 |
| [0,4 ; 0,5[ | **29** | 0,4378 | 0,3793 | +0,0585 |
| [0,5 ; 0,6[ | **8** | 0,5493 | 0,5000 | +0,0493 |

L'erreur de calibration est **concentrée dans le haut de l'échelle**, là où les effectifs
sont les plus faibles : 8 chevaux dans la tranche [0,5 ; 0,6[. Aucune conclusion solide
n'est possible au-delà de 0,4.

---

## 3. Le biais de champ est corrigé `[MESURÉ]`

Anomalie PC-20 (§3 du document de recherche) : le score affiché du 1er **monte** avec la
taille du peloton alors que sa fréquence de victoire **baisse**.

> **RECTIFICATION** : les trois cellules vides du §3 précédent sont désormais **remplies**
> (`outils/71_arb_a11.log`). Les chiffres de probabilité prédite qui figuraient ici
> (0,2482 / 0,1538 / 0,0927) étaient également faux : ils provenaient de la même
> population tronquée. Les valeurs ci-dessous sont la mesure réelle sur l'épreuve.

| Tranche de peloton | Courses | Chevaux | p prédite moy. (softmax) | Fréq. réelle de victoire du 1er | Log-loss | ECE |
| --- | --- | --- | --- | --- | --- | --- |
| ≤ 6 | **26** | 144 | 0,1985 | **0,1538** | 0,3235 | 0,0655 |
| 7–12 | 407 | 4 059 | 0,1468 | **0,2359** | 0,2138 | 0,0118 |
| ≥ 13 | 413 | 6 097 | 0,0935 | **0,1768** | 0,1720 | 0,0016 |
| ≤ 8 | 115 | 822 | 0,1823 | 0,2174 | 0,2646 | 0,0365 |
| 9–14 | 512 | 6 008 | 0,1236 | 0,2207 | 0,1961 | 0,0088 |
| ≥ 15 | 219 | 3 470 | 0,0880 | 0,1598 | 0,1635 | 0,0010 |

Le score affiché prédit **presque la même chose** (0,56–0,60 selon l'ancienne mesure, elle
aussi à refaire) quelle que soit la taille du champ — il est donc **structurellement
incapable** de distinguer un peloton de 6 d'un peloton de 18. Le softmax **décroît
mécaniquement** (0,1985 → 0,1468 → 0,0935), ce qui est la propriété mathématique attendue
d'une probabilité de victoire, et son ECE **s'améliore** avec la taille du champ
(0,0655 → 0,0118 → 0,0016).

⚠️ **Réserve honnête, mesurée** : la tranche **≤ 6 partants ne compte que 26 courses**
(144 chevaux). Son ECE de 0,0655 — le plus mauvais — repose donc sur un effectif trop
faible pour être concluant. La décroissance du softmax est démontrée sur les trois
tranches ; la **supériorité de calibration dans les petits champs** ne l'est pas.

**Par discipline (épreuve)** `[MESURÉ]` — les disciplines les plus irrégulières sont aussi
les moins calibrées, ce qui est cohérent :

| Discipline | Courses | Log-loss | ECE | Fréq. 1er |
| --- | --- | --- | --- | --- |
| ATTELE | 365 | 0,1758 | **0,0016** | 0,2027 |
| PLAT | 263 | 0,2039 | 0,0113 | 0,1863 |
| MONTE | 81 | 0,1865 | 0,0061 | 0,2593 |
| HAIE | 79 | 0,2001 | 0,0171 | 0,2658 |
| STEEPLECHASE | 47 | 0,2520 | 0,0380 | 0,1489 |
| CROSS | **11** | 0,2541 | 0,0021 | 0,0909 |

CROSS (11 courses) et STEEPLECHASE (47) sont **trop peu fournis** pour toute conclusion.

---

## 4. β n'est pas définitivement optimal — et ce n'est pas β = 1 `[MESURÉ]`

> **RECTIFICATION** : les valeurs de log-loss de ce tableau (2,1809 … 2,3214) étaient
> calculées **par course sur les gagnants seuls**. Elles ne se comparent pas à la
> log-loss par partant du §2. La comparaison qui décide est l'**IC apparié** ci-dessous.

Sensibilité mesurée **sur l'épreuve seule** (846 courses appariées), log-loss **par partant** :

**Comparaison appariée β = 0,040 vs β = 0,0620** `[MESURÉ]` :

| Grandeur | Valeur |
| --- | --- |
| Courses appariées | **846** |
| Différence moyenne de log-loss (0,040 − 0,062) | **+0,00829** |
| Écart-type des différences | 0,21221 |
| Erreur standard | 0,00730 |
| **IC 95 %** | **[−0,00601 ; +0,02259]** |

**`[DÉMONTRÉ]`** : l'intervalle contient zéro, donc la différence **n'est PAS significative**
au seuil de 5 %. **β = 0,0620 est un bon point, pas un optimum prouvé** — mais je ne peux
pas non plus démontrer qu'un autre β serait meilleur. La valeur retenue par Fable reste
**défendable**, et je ne la modifie pas sans mesure qui la condamne.

**Robustesse numérique vérifiée** `[MESURÉ]` : le calcul décale les scores par leur maximum
(`v − max`) avant exponentiation. Aucun NaN ni infini n'apparaît à β = −0,062, 0, 1e−9,
1e−6, 0,062, 5 et 500 ; l'écart maximal de somme à 1 est de **2,22 × 10⁻¹⁶**.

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

## 6. Mesures restant à produire

> **État au 14/12/2026** : les trois premières mesures de cette liste, inscrites comme
> « non faites » dans la version précédente, sont désormais **faites** et figurent aux §2,
> §3 et §4. Le journal `outils/71_arb_a11.log` en est la preuve exécutable.

- [x] ~~Fréquence réelle de victoire du 1er **par tranche de peloton**~~ → **MESURÉ §3**
      (0,1538 / 0,2359 / 0,1768), avec la réserve sur la tranche ≤ 6 partants (26 courses).
- [x] ~~Intervalle de confiance de l'écart de log-loss entre β = 0,040 et β = 0,062~~ →
      **MESURÉ §4** : IC 95 % [−0,00601 ; +0,02259], non significatif.
- [x] ~~Erreur de calibration **par tranche** du softmax~~ → **MESURÉ §2** : ECE global
      0,0058 sur l'épreuve ; erreur concentrée au-delà de 0,4 (8 chevaux dans [0,5 ; 0,6[).
- [ ] **LA SEULE MESURE QUI RESTE** : la calibration `score/100` sur la population
      complète. La version précédente annonçait « 85,51 % prédits / 23,02 % observés »,
      mais **ce chiffre n'est pas reproductible** par le script 71 : il faudrait projeter
      le score brut sur 0–100 et refaire l'ECE. **Je ne le réaffirme pas.**
- [ ] Harville est **mesuré trop optimiste** sur les favoris (80,7 % prévus / 64,3 % payés, §7) :
      le facteur correctif (Henery, Stern) **n'est pas ajusté**. Toute P(paiement) issue de
      Harville est donc **provisoire** et ne doit alimenter aucune décision.

---

## 7. Décision attendue

**ARB-A11** : autoriser, refuser, ou différer le remplacement de la lecture « score = probabilité »
par `softmax(β·C)` dans la course ?

- **Si autorisé** : les 7 seuils doivent être réexprimés dans la nouvelle échelle, avec une
  **date de rupture** et une **sauvegarde** préalable ; l'ancienne échelle reste restaurable.
- **Si refusé** : rien ne change, le score affiché continue d'être lu comme une probabilité
  — erreur réelle **non chiffrée à ce jour** (l'ancienne valeur « 62,5 points » n'est pas
  reproductible, cf. §6), et ARB-RM4 reste indécidable.
- **Si différé** : les mesures du §6 sont produites d'abord ; aucune décision n'est prise sur
  une base incomplète.

**Ma recommandation** : **autoriser le principe**, mais **en deux temps** — d'abord brancher
`probabilitesVictoire` **en lecture seule** (affichage diagnostique, aucun seuil modifié),
mesurer l'écart de recommandations sur le corpus, *puis* seulement réexprimer les seuils.
Un branchement direct des seuils sans mesure intermédiaire changerait le comportement de
production sur la seule foi d'un β non prouvé optimal.
