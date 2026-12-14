# V6 — MESURES RÉELLES, RÉSULTAT NÉGATIF ASSUMÉ

Date : 2026-12-14. Scripts 73 → 76, journaux conservés dans `outils/`.
Population : apprentissage 1 687 courses (< jour 48), épreuve 847 courses (≥ jour 48).
Étiquettes : `[MESURÉ]` = chiffre produit par un script exécuté ; `[NON MESURABLE]` = aucune donnée disponible.

---

## 0. Ce que je dois dire d'emblée

**V6 bat l'IA actuelle. Mais le marché bat V6, et nos critères n'ajoutent rien au
marché.** Les trois affirmations sont mesurées séparément et ne se contredisent pas.
La troisième est un résultat négatif majeur que je ne cherche pas à habiller.

---

## 1. Trois anomalies du script 73 — expliquées avant d'être publiées

### A1 — ρ ∈ [0,001 ; 0,5] sont indiscernables `[MESURÉ]`

Script 73 : les cinq valeurs de ρ donnent la **même** log-loss à la 5ᵉ décimale
(0,17871) et **5 itérations** identiques.

Cause mesurée (script 74, É1, notes 0-100) : `[MESURÉ]`

| ρ | θ_forme | θ_cote | θ_progression |
|---|---|---|---|
| 0,00 | −0,17314 | +3,39928 | +3,27421 |
| 0,01 | −0,17089 | +3,39873 | +3,25322 |
| 1,00 | −0,03031 | +3,34053 | +1,99792 |
| 10,00 | +0,20642 | +2,85550 | +0,47004 |
| 100,00 | +0,31807 | +1,29538 | +0,07021 |
| 1000,00 | +0,11025 | +0,23551 | +0,00925 |

La diagonale de la Hessienne vaut Σπx² ≈ 8,4 × 10⁶ sur des notes 0-100.
**ρ = 0,01 y est 8,4 × 10⁸ fois plus petit : numériquement absent.**
La régularisation de Fable 5.2 ne mord que si les notes sont ramenées à l'unité.
Script 74 la divise par 100 : ρ devient effectif dès 1,0 et dominant à 10,0.

**Conclusion** : le ρ = 0,01 « comme Fable » est inopérant sur nos notes brutes.
Ce n'est pas une erreur de Fable ; c'est une incompatibilité d'échelle que le
script 73 n'avait pas vue.

### A2 — Comparer A et C au même β n'est pas une comparaison à température égale `[MESURÉ]`

β optimal choisi **sur l'apprentissage seul** (script 74, É2) :
A19 → β* = 0,0620 ; V6-19 → β* = 0,0800 ; A-18 → 0,0620 ; V6-18 → 0,0800.

La normalisation θ → poids⁺ change l'échelle du logit, donc le β équivalent.
Chaque modèle est désormais évalué à **son** β, choisi sans regarder l'épreuve.

### A3 — θ direct ≠ poids⁺ normalisés `[MESURÉ]`

Trois évaluations de V6 sur l'épreuve : θ-direct (β=1) 2,12016 ; θ normalisé
β=0,0620 2,12850 ; θ normalisé β*=0,0800 2,12089. **Les trois sont équivalents**
(écart ≤ 0,0084). La normalisation est donc une projection de production sans
effet sur le classement. Elle n'était toutefois pas le modèle estimé : le script 73
la présentait comme telle. Rectifié.

---

## 2. V6 contre l'IA actuelle — l'effet de méthode, isolé

Mêmes 19 critères, seule la méthode d'estimation change (comparaison **C vs A**,
celle qui isole la méthode). Épreuve, 847 courses à gagnant unique. `[MESURÉ]`

| modèle | ll/course | Brier | ECE | top1 | top3 | top5 |
|---|---|---|---|---|---|---|
| A19 historique | 2,32000 | 0,07261 | 0,0107 | 0,2045 | 0,4492 | 0,6572 |
| C19 V6 | **2,12089** | **0,06950** | **0,0100** | **0,2589** | **0,5721** | **0,7565** |

Δ log-loss apparié par course = **−0,19911**, IC 95 % **[−0,23862 ; −0,15959]**,
**SIGNIFICATIF** `[MESURÉ]`. V6 gagne sur les cinq métriques.

Par discipline `[MESURÉ]` — V6 gagne partout :

| discipline | n | A19 | C19 |
|---|---|---|---|
| ATTELE | 365 | 2,4011 | 2,1178 |
| PLAT | 263 | 2,3481 | 2,2205 |
| MONTE | 81 | 2,2627 | 2,0757 |
| HAIE | 79 | 2,1154 | 2,0624 |
| STEEPLECHASE | 47 | 2,0536 | 1,8215 |
| CROSS | 11 | 1,9864 | 1,8737 |

Par taille de peloton `[MESURÉ]` — V6 gagne partout sauf sur ≤ 6 (n = 26, non concluant) :

| peloton | n | A19 | C19 |
|---|---|---|---|
| ≤ 6 | 26 | 1,7916 | 1,7469 |
| 7-8 | 89 | 1,9200 | 1,8236 |
| 9-12 | 318 | 2,1914 | 1,9874 |
| 13-15 | 278 | 2,4977 | 2,2685 |
| ≥ 16 | 135 | 2,6224 | 2,3993 |

---

## 3. LE RÉSULTAT QUI COMPTE : V6 N'EST QUE LE MARCHÉ

### 3.1 V6 met 40,5 % de son poids sur la cote `[MESURÉ]`

θ_cote = **+2,8555** contre +0,13 à +0,52 pour les autres. Rapport θ/historique :
**+42,2** pour la cote, +15,2 pour victoires, +37,8 pour divergence, +19,8 pour repos.
`poids⁺_cote = 0,405440`.

### 3.2 Le marché seul bat V6 `[MESURÉ]`

Probabilité du marché = (1/cote) renormalisée sur la course. Épreuve, 846 courses
où tous les partants ont une cote valide :

| modèle | ll/course | Brier | ECE | top1 | top3 | top5 |
|---|---|---|---|---|---|---|
| **MARCHÉ (1/cote)** | **1,96141** | **0,06669** | **0,0056** | **0,2967** | **0,6442** | **0,8310** |
| C19 V6 19 critères | 2,12089 | 0,06950 | 0,0100 | 0,2589 | 0,5721 | 0,7565 |
| A19 historique | 2,32000 | 0,07261 | 0,0107 | 0,2045 | 0,4492 | 0,6572 |

Δ marché vs A19 : −0,35859, IC **SIGNIFICATIF** `[MESURÉ]`.
**La cote brute, sans aucun modèle, est le meilleur prédicteur disponible.**

### 3.3 Ablation : sans la cote, V6 perd l'essentiel de son avantage `[MESURÉ]`

| modèle | ll/course | top1 | top3 |
|---|---|---|---|
| A-18 hors cote | 2,36378 | 0,1939 | 0,4196 |
| C-18 V6 hors cote | 2,23658 | 0,2045 | 0,5000 |
| C19 V6 avec cote | 2,12089 | 0,2589 | 0,5721 |

V6 conserve un gain propre **sans** la cote (Δ = −0,08342, IC [−0,10938 ; −0,05746],
SIGNIFICATIF) `[MESURÉ]` : la méthode a une valeur réelle, mais elle est **2,4 fois
plus faible** que le gain apparent (−0,19911). L'essentiel de la victoire de V6
sur A19 était la cote.

### 3.4 Test à décalage : nos critères n'ajoutent rien au marché `[MESURÉ]`

Modèle `u_j = ln m_j + θ·x_j`. θ = 0 ⇒ aucun apport. Estimation sur l'apprentissage
(1 685 courses à cote complète), évaluée sur l'épreuve (846 courses). `[MESURÉ]`

| modèle | ll/course | top1 | top3 |
|---|---|---|---|
| marché seul | 1,96141 | 0,2967 | 0,6442 |
| marché + 19 critères | 1,96243 | 0,2967 | 0,6383 |

Δ = **+0,00103**, IC 95 % **[−0,00566 ; +0,00772]** → **NON significatif** `[MESURÉ]`.

**Aucune preuve que nos 19 critères apportent une information que la cote ne
contient pas déjà.** L'apport individuel maximal est +0,00076 (retrait de `distSpec`),
soit 0,04 % de la log-loss : négligeable.

θ conditionnel au marché — les plus forts `[MESURÉ]` : `repos` +0,34925,
`progression` +0,28144, `victoires` +0,22062, `cote` +0,21236, `hippo` −0,15051,
`discipline` −0,14773. `entraineur` et `mouvCote` : θ = 0,00000 exactement.

---

## 4. Deux anomalies de données, mesurées

### 4.1 Deux critères sont constants sur toutes les courses `[MESURÉ]`

Script 74, É5 — variance intra-course :

| critère | var. moyenne | % courses variance nulle | θ |
|---|---|---|---|
| `entraineur` | 0,00 | **100,0 %** | +0,00000 |
| `mouvCote` | 0,00 | **100,0 %** | +0,00000 |
| `placeDepart` | 14,18 | 79,7 % | +0,27615 |
| `poidsRel` | 87,99 | 52,6 % | +0,03751 |
| `terrain` | 224,91 | 51,8 % | +0,07420 |
| `elo` | 23,72 | 27,9 % | −0,02775 |
| `record` | 457,19 | 27,9 % | +0,27358 |

**`entraineur` et `mouvCote` ne peuvent pas être appris : ils ne varient jamais
dans une course.** Leur θ = 0 n'est pas un jugement de V6, c'est une impossibilité
mathématique. Ces deux critères sont, dans le corpus, de la donnée absente.

Conséquence directe : `mouvCote` fait partie du chantier ARB-RM2 / PC-21. Cette
mesure **confirme par les chiffres** que l'axe mouvement de cote est vide dans
l'historique — ce que la consigne dit déjà (« ne fabriquez aucune série
historique de cotes »).

### 4.2 Stabilité de θ entre deux moitiés disjointes `[MESURÉ]`

Corrélation θ moitié1 / moitié2 = **+0,9562**. Mais **4 signes sur 19 divergent** :
`hippo`, `elo`, `terrain`, `poidsRel`. Leurs θ sont faibles (|θ| < 0,24) : ce sont
des critères dont V6 ne peut pas déterminer le sens. `cote` (+2,37 / +2,57) et
`divergence` (+0,96 / +1,14) sont en revanche très stables.

**V6 n'est donc pas globalement instable, mais 4 critères sont non identifiables
en l'état.** Aucun d'eux ne doit être activé sur la foi de V6 seul.

---

## 5. Redondance `divergence` ↔ `cote` — instruite pour ARB-A4 `[MESURÉ]`

| mesure | valeur |
|---|---|
| r globale divergence ↔ probabilité marché | **+0,4111** |
| r intra-course moyen (1 670 courses) | **+0,4397** |

Sur 1 670 courses où les deux varient, la corrélation intra-course est **+0,44**.
Le critère `divergence` mesure donc **pour une part substantielle la cote
elle-même**, pas un signal indépendant. C'est exactement la redondance qu'ARB-A4
demande d'instruire **avant** toute réintégration de variante.

À noter : dans le modèle à décalage, `divergence` n'apporte que +0,00040 au-delà
du marché. Cohérent avec r = +0,44.

---

## 6. Résultats financiers — aucun modèle n'est rentable `[MESURÉ]`

Mise 1 sur le favori de chaque modèle, épreuve, 846 courses, cote réelle :

| modèle | n | gagnés | net | ROI |
|---|---|---|---|---|
| MARCHÉ (1/cote) | 846 | 251 (0,297) | −375,00 | **−44,33 %** |
| A19 historique | 846 | 173 (0,204) | −356,40 | −42,13 % |
| C19 V6 | 846 | 219 (0,259) | −306,90 | **−36,28 %** |
| A-18 hors cote | 846 | 164 (0,194) | −326,40 | −38,58 % |
| C-18 V6 hors cote | 846 | 173 (0,204) | −324,50 | −38,36 % |

V6 est le moins mauvais (−36,28 %), **mais aucun modèle ne rentabilise la mise**.
La meilleure sélection ne suffit pas à couvrir la marge du pari mutuel.

**Portée limitée, à déclarer** : ce calcul mise sur le favori de chaque modèle à
cote fixe, sans mise adaptée à la confiance, sans Kelly, sans filtrage par seuil.
Il mesure la **qualité de sélection**, pas la performance d'une stratégie de mise
réelle. Aucune conclusion sur la rentabilité d'une stratégie optimisée n'est tirée.

---

## 7. Ce qui est démontré, ce qui ne l'est pas

**Démontré `[MESURÉ]` :**
1. V6 (maximum de vraisemblance) bat la descente de gradient à critères identiques :
   −0,199 log-loss/course, IC [−0,23862 ; −0,15959], sur 847 courses.
2. Le gain survit à la dé-cotation, mais réduit à −0,083 : la méthode a une valeur
   propre, réelle, plus faible que le gain apparent.
3. La cote seule (1/cote) bat tous nos modèles : 1,96141 contre 2,12089 (V6).
4. Nos 19 critères n'ajoutent **rien** de significatif au marché : +0,00103,
   IC [−0,00566 ; +0,00772].
5. `entraineur` et `mouvCote` sont constants sur 100 % des courses : non apprenables.
6. `divergence` corrèle à +0,44 avec la cote intra-course : redondance substantielle.
7. ρ = 0,01 est inopérant sur notes 0-100 ; effectif seulement après mise à l'échelle.
8. Aucun modèle n'est rentable au PMU : ROI de −36 % à −44 %.

**NON démontré — et je ne le déclarerai pas :**
- Que V6 doive remplacer la descente de gradient en production. Le remplacement
  reste **non autorisé** : il exige la seconde période indépendante (§4), que le
  corpus NOV/DEC rend désormais possible mais que **je n'ai pas encore exploitée**.
- Que nos 19 critères aient une valeur prédictive propre. Le test à décalage dit
  le contraire, avec un intervalle qui contient zéro.
- L'optimalité de β = 0,0620 (déjà établi : écart non significatif avec 0,040).
- La rentabilité d'une stratégie de mise quelconque.

**Conséquence pour la suite, sans détour :** le chantier V6 n'est pas un gain de
performance à activer. C'est la **démonstration que notre moteur historique
n'exploite pas l'information disponible**, et que la cote — que nous lisons déjà —
en contient l'essentiel. Toute la valeur restante est dans ce que la cote ne dit
pas encore : l'offre réelle, les non-partants, la musique corrigée, le verdict
réglementaire. Ces chantiers sont déjà autorisés et déjà préparés.

---

## 8. Preuves

| script | journal | contenu |
|---|---|---|
| `outils/73_v6_maximum_vraisemblance.py` | `outils/73_v6.log` | version initiale, anomalies incluses |
| `outils/74_v6_honnete.py` | `outils/74_v6_honnete.log` | ρ gradué, β par modèle, identifiabilité, stabilité |
| `outils/75_v6_ablation_cote.py` | `outils/75_v6_ablation_cote.log` | ablation cote, marché, par discipline/peloton, ROI |
| `outils/76_v6_au_dela_du_marche.py` | `outils/76_v6_au_dela_du_marche.log` | modèle à décalage, apport au-delà du marché |

Tous reproductibles : `python3 outils/NN_*.py` depuis `recherche_math/` avec
`corpus/extraits/jeu.json`. Méthode de Newton identique à
`lib/services/recherche/variantes_mathematiques.dart:164`
(`estimerCoefficientsParVraisemblance`), vérifiée ligne à ligne le 2026-12-14.

---

## 9. Contrôle des 5 108 partants exclus — fait le 14/12/2026

**Question posée** : l'exclusion des partants sans `place` a-t-elle affecté les
mesures V6 ? **Réponse `[MESURÉ]` : NON — ces scripts ne les excluaient pas.**

**Population mesurée du corpus `jeu.json`** (comptage indépendant) :

| Grandeur | Valeur |
| --- | --- |
| Courses | 2 534 |
| Partants totaux | **30 378** |
| Partants avec `place` | 25 270 |
| Partants sans `place` | **5 108** |

Ces chiffres confirment exactement ceux du rapport ARB-A11
(`outils/71_arb_a11.log`). La troncature à 25 270 était donc bien un défaut
**du rapport ARB-A11 d'origine**, et de lui seul.

**Preuve que les scripts 73 → 76 n'étaient pas touchés** — ils itèrent la liste
complète et pénalisent explicitement les perdants :

```python
# outils/73_v6_maximum_vraisemblance.py:123-143
ps = c['partants']                    # ← TOUS les partants, aucun filtre
...
for pa in ps:                         # ← boucle sur les perdants AUSSI
    y = 1.0 if pa['num'] == g else 0.0
    brier += (p[pa['num']] - y) ** 2
    nch += 1
...
return dict(n=n, nch=nch, ll_course=ll / n, ll_cheval=ll / nch, ...)
```

| Script | Filtre d'exclusion des perdants | Statut |
| --- | --- | --- |
| `73_v6_maximum_vraisemblance.py` | **aucun** (`for pa in ps`, l.137) | non affecté |
| `74_v6_honnete.py` | **aucun** (`nch += 1` sur tout partant, l.153/278) | non affecté |
| `75_v6_ablation_cote.py` | **aucun** (`nch += 1`, l.234/273) | non affecté |
| `76_v6_au_dela_du_marche.py` | filtre sur la **cote** (l.63-75), pas sur `place` — et c'est **nécessaire** : sans cote, l'offset `ln(m)` n'est pas défini | non affecté sur la population, périmètre volontairement restreint et documenté |

**Conséquence** : **aucune expérimentation V6 n'a été refaite.** Les conclusions
des §1 à §7 — ρ inopérant, marché > V6, apport nul au-delà du marché — restent
valides telles quelles.

**Distinction d'échelle, inscrite pour éviter la faute** : `ll_course` et
`ll_cheval` sont **deux quantités différentes** produites par le même script.
`ll_course` divise par le nombre de **courses** ; `ll_cheval` divise par le
nombre de **partants**. Elles ne sont pas comparables entre elles, et une
`ll_course` ne peut jamais être comparée à une `ll_cheval` d'un autre rapport.
Le §2 de `ARB_A11_PROBABILITES_CALIBREES_20261214.md` a été corrigé pour cette
raison précise (2,1384 était une log-loss **par course**, 0,1906 une log-loss
**par partant**).

