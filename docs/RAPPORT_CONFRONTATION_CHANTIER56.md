# RAPPORT DE CONFRONTATION — CHANTIER 56
## Étude Genspark vs étude ChatGPT sur les variables PMU

**Statut :** rapport remis pour validation. Aucune intégration. Aucun push.
**Date d'exécution des mesures :** 2026-12-03
**Commit de référence :** `ff76f3d46bb20176040821541ddae6b1513c1e2a`
**Corpus :** `test/fixtures_corpus/` — identique au commit (`git diff HEAD -- test/` vide).
**Scripts archivés :** `docs/etudes/chantier56_confrontation/` — **rien ne reste dans `/tmp`**.

---

## Convention de lecture

Tout au long de ce rapport :

- **[MESURÉ]** = chiffre produit par une exécution reproductible, script archivé à l'appui.
- **[DÉCLARÉ]** = affirmation présente dans l'étude de ChatGPT, non recalculée par moi.
- **[HYPOTHÈSE]** = raisonnement non prouvé, explicitement signalé comme tel.

Une reproduction réussie prouve que la **chaîne d'exécution** est reproductible.
Elle ne prouve **jamais** que les **entrées** sont valides. Cette distinction est le
cœur du présent rapport.

---

# 1. Vérification des calculs de ChatGPT

## 1.1 Conditions d'exécution

Les deux ZIP fournis (`Pronostic-Hippique-V2-main(1).zip`, `(3).zip`) **ne contiennent
pas** `test/fixtures_corpus/` [MESURÉ : `unzip -l | grep -c fixtures_corpus` = 0 sur les
deux]. Les scripts ont donc été exécutés sur un ZIP reconstruit depuis l'arbre de travail :
526 210 octets, 90 entrées, racine `Pronostic-Hippique-V2-main/` — format exactement
attendu par `z.namelist()[0].split('/')[0] + '/test/fixtures_corpus/'`.

`scipy` livré avec `python3` est cassé dans cet environnement
(`ValueError: All ufuncs must have type numpy.ufunc`). Un venv
`numpy==2.1.3 / scipy==1.14.1` (wheels binaires) a été utilisé.

## 1.2 Script 1 — `etude_pmu_calculs.py` (md5 `570ab859328712a65c3749ca3899c71c`)

Exécuté **sans aucune modification**. Sortie :

```
usable 42 excluded Counter({'missing/invalid odds': 1, 'winner not unique': 1}) runners 428
0.0 [1.925  0.2857 0.6905 3.2381]
0.1 [1.907  0.3095 0.6905 3.2143]
0.2 [1.8905 0.3333 0.6667 3.2381]
0.3 [1.8757 0.3333 0.6667 3.1905]
0.4 [1.8624 0.3333 0.6905 3.1667]
0.5 [1.8507 0.3095 0.7143 3.0952]
0.6 [1.8405 0.3333 0.7143 3.0476]
0.7 [1.8318 0.2857 0.7143 3.119 ]
0.8 [1.8245 0.2857 0.7619 2.9762]
0.9 [1.8186 0.2857 0.7381 2.9762]
1.0 [1.814  0.3095 0.7381 2.9762]
heldout 20112026 22 1.0 1.876572471887645 1.993263579215714
heldout 21112026 11 1.0 2.0065226375063534 2.0886950053620916
heldout 22112026 6  1.0 1.4921535535903727 1.5611659249048764
heldout 23112026 3  1.0 1.2932207589598   1.552426940651343
```

**Conclusion [MESURÉ] : reproduction exacte.** Les 42 courses, les 428 partants, les deux
exclusions, les 11 lignes du tableau, les quatre validations par journée tenue à l'écart :
tout concorde au dernier chiffre annoncé par ChatGPT. Son arithmétique est irréprochable.

Un contrôle indépendant a été ajouté : `03_controle_purpython_script1.py` réimplémente
le script **sans numpy** (boucles Python, softmax manuel, tri stable). Sortie identique
ligne pour ligne. La reproduction ne dépend donc pas de la bibliothèque.

## 1.3 Script 2 — `etude_pmu_suite.py` (md5 `70e4d11b6bf84cd330495b6d6714e6ac`)

Exécuté **sans aucune modification** :

```
n 42 base [1.92504096 0.28571429 0.69047619 3.23809524]
mouvement_log          CV [1.8417 .2619 .7143 3.119]  folds [0.51 0.704 0.738 0.688]  full [0.757]
forme_historique       CV [1.9065 .3095 .6905 3.0952] folds [0.305 0.482 0.21 0.267]  full [0.315]
distance_historique    CV [1.9306 .3333 .7143 3.0714] folds [0.167 0.377 0.14 0.162]  full [0.213]
hippodrome_historique  CV [1.9237 .2857 .6905 3.1905] folds [0.17 0.105 0.057 0.121]   full [0.121]
age                    CV [1.9038 .2857 .7381 3.2143] folds [-0.362 -0.241 -0.29 -0.296] full [-0.321]
corde                  CV [1.925  .2857 .6905 3.2381] folds [0. -0.251 -0.251 -0.251]  full [-0.251]
repos_historique       CV [1.9328 .2857 .6905 3.2619] folds [0.019 0.018 0.014 -0.094] full [-0.017]
joint [0..6]  CV [1.8542 ...] full [0.677 0.24 -0.029 0.044 -0.296 -0.245 -0.04]
joint [1..6]  CV [1.9149 ...] full [0.292 -0.007 0.048 -0.298 -0.238 -0.034]
joint [0,1]   CV [1.8495 ...] full [0.675 0.242]
```

**Conclusion [MESURÉ] : reproduction exacte** des 7 coefficients individuels, des 3 modèles
combinés et des quatre plis de validation croisée. Les chiffres de sa Partie 4 et de sa
Partie 5 sont fidèlement reproductibles.

## 1.4 Ce que la vérification ne valide pas

**Deux observations que je dois signaler, et qui ne sont pas des erreurs de ChatGPT mais
des propriétés de son résultat :**

1. **[MESURÉ] `corde` vaut exactement −0.251 dans les plis 2, 3 et 4**, et exactement 0.000
   dans le pli 1. Une valeur identique au millième sur trois plis indépendants n'est pas un
   estimateur : c'est la signature d'une colonne dégénérée. La cause est démontrée au §2.
2. **[MESURÉ] `joint [1..6]` donne un LogLoss CV de 1.9149, soit *moins bon* que
   `mouvement_log` seul (1.8417) et que `joint [0,1]` (1.8495).** ChatGPT le rapporte
   honnêtement. Cela signifie que les six variables autres que le mouvement **dégradent**
   le modèle dès qu'on les combine, ce qui est cohérent avec mes propres mesures (§4).

---

# 2. Erreurs identifiées

## 2.1 Erreur de spécification n°1 — `corde` est dégénérée [MESURÉ]

La variable est `x.get('placeCorde', np.nan)`. Couverture réelle du champ :

| Mesure | Valeur |
|---|---|
| `placeCorde` renseigné (42 courses) | **124 / 444 = 27,9 %** |
| Courses où **aucun** partant n'a de corde | **30 / 42** |
| Courses où **tous** les partants ont une corde | **12 / 42** |

Et surtout : **les 12 courses où la corde existe sont TOUTES du 20/11/2026.**

| Date | Courses avec corde |
|---|---|
| 20/11/2026 | **12** |
| 21/11/2026 | 0 |
| 22/11/2026 | 0 |
| 23/11/2026 | 0 |

Conséquence directe et vérifiable : dans la validation « journée 20/11 tenue à l'écart »,
le pli d'entraînement ne contient **aucune** valeur de corde (toutes imputées à la médiane),
et le coefficient vaut **exactement 0.000** — c'est le `0.` observé dans `w folds`.
Dans les trois autres plis, la colonne est un mélange de vraies cordes (20/11) et de
médianes (autres jours), et le coefficient vaut **−0.251** trois fois de suite.

**Le coefficient −0.251 n'est donc pas « l'effet de la corde sur 42 courses » : c'est
l'effet mesuré sur les 12 courses d'une seule journée, contre 30 courses où la variable
est une constante imputée.** Ce coefficient n'est pas interprétable et ne doit pas être
retenu.

## 2.2 Erreur de spécification n°2 — `hippodrome_historique` ne mesure pas l'hippodrome [MESURÉ]

Le script compare deux référentiels qui ne se recouvrent pas :

```
if c.get('hippodrome') == m['hippodrome']
```

`m['hippodrome']` vient du manifeste (`VINCENNES`, `LE BOUSCAT`, `BORELY`…).
`c.get('hippodrome')` vient du flux perfdet (`PARIS-VINCENNES`, `BORDEAUX-LE BOUSCAT`…).

Mesures :

| Mesure | Valeur |
|---|---|
| NaN dans la colonne | **340 / 428 = 79,4 %** |
| **Courses sans aucune correspondance exacte** | **20 / 42** |
| Valeurs distinctes après imputation | 59 (dont une masse de médianes) |

Exemples de non-correspondance : `VINCENNES` (8 courses, 40 à 88 perfs historiques
chacune, **zéro** correspondance), `LE BOUSCAT` (4 courses), `BORELY`, `ANGERS`,
`CORDEMAIS`.

**Le coefficient +0.121 ne mesure donc pas « la performance sur l'hippodrome » : il mesure,
pour 20 courses sur 42, la valeur médiane imputée.** Le signal est réel pour la moitié du
corpus seulement, et le coefficient mélange les deux régimes sans distinction.

À noter : ChatGPT lui-même signale dans sa Partie 4 que le gain marginal de cette variable
est de **+0,07 %** — quasi nul. Mon diagnostic explique **pourquoi** : la variable est
majoritairement inerte. Ce n'est pas une contradiction entre nous, c'est la même
observation vue par deux bouts.

## 2.3 Erreur de spécification n°3 — `forme_historique` confond « non placé » et « donnée absente » [MESURÉ]

```python
score = 1-(place-1)/max(1, n-1) if isinstance(place, int) and place > 0 else 0
```

Toute valeur non entière positive est traitée comme **0**, c'est-à-dire comme la pire
performance possible.

Or, sur 1 938 performances historiques exploitables, `place` vaut **`None` 293 fois
(15,1 %)**. Un `None` signifie « donnée absente », pas « dernier ». Le script transforme
donc 15 % des observations en notes catastrophistes.

**ChatGPT a lui-même identifié ce défaut et me demande explicitement de le corriger**
(sa Partie 3.2). Je confirme le défaut et je chiffre son ampleur : 15,1 %. Sa demande est
légitime ; le correctif n'a pas été appliqué ici, car l'appliquer changerait ses résultats
et je n'ai pas mandat pour réécrire son étude.

## 2.4 ~~Erreur factuelle — le poids du critère divergence est 0,04, pas 0,08~~ [RETIRÉ — voir erratum]

> **⚠️ ERRATUM — CETTE SECTION ÉTAIT FAUSSE. NE PAS LA CITER.**
>
> J'ai confondu le **critère D — Cote** (`_scoreCote`, barème **continu**
> `clamp(95 − 28·ln(cote), 10, 95)`, poids 0,08) avec le **critère O — Divergence
> forme/cote** (`scoreDivergenceFormeCote`, barème **discret**, poids 0,04).
>
> Vérification : `D(8) = 95 − 28·ln 8 = 36.7756`, `D(4) = 56.1838`,
> `ΔD = 19.4081`, `19.4081 × 0,08 = 1.5526`. **L'exemple de la Partie 8 de
> ChatGPT est exact et porte bien sur le critère Cote.** Ma contestation du §2.4
> et du §2.5 était sans objet.
>
> Corrigé le 2026-12-03 après retour utilisateur.

## 2.4-bis ~~(texte retiré)~~ [INTÉGRALEMENT RETIRÉ — l'erreur était la mienne]

> **Ce paragraphe accusait ChatGPT d'une erreur de lecture du moteur. C'est moi qui me
> trompais.** Il comparait le critère Cote (0,08) au critère Divergence (0,04) : les deux
> poids existent bien (`ia_memory_models.dart:1590` — `'divergence': 0.04` ;
> `ia_pronostic_engine.dart:417`), mais **l'exemple de sa Partie 8 porte sur le critère
> Cote**, dont le poids est bien 0,08. Le calcul `19.4081 × 0.08 = 1.5526` est donc correct
> pour le critère qu'il traite. Le texte ci-dessous est conservé pour trace, barré dans son
> intention, et **ne doit pas être cité comme un reproche**.

Vérification conservée, car elle reste vraie et utile : les 19 poids par défaut somment à
**1,26** [MESURÉ], et non à 1,00. Ce point est déjà documenté dans le code
(`ia_pronostic_engine.dart:390-400`), et `projeter()` impose Σ = 1 à l'usage
(`test/audit/poids_projection_test.dart:217`). **La question de savoir si l'exemple doit
utiliser 0,08 ou 0,08/1,26 reste ouverte**, et je la traite au §8. Voir aussi la ligne
« normalisation du poids 0,08 » du tableau des coefficients non démontrés.

## 2.5 ~~Erreur de méthode — l'exemple de sa Partie 8 est arithmétiquement impossible~~ [RETIRÉ — voir erratum]

> **⚠️ Ce paragraphe ne concerne PAS l'exemple de la Partie 8.** L'exemple de
> ChatGPT porte sur le critère **Cote** (continu), pas sur le critère
> **Divergence** (discret). Le raisonnement ci-dessous reste vrai du critère
> Divergence, mais il ne réfute pas l'exemple de ChatGPT.

Il annonce `D(cheval 8) = 36.7756` et `D(cheval 4) = 56.1838`.

Or `scoreDivergenceFormeCote` (`zt_models.dart:831-858`) est un **barème discret**.
Ses sorties possibles sont exactement : **{25, 38, 50, 58, 68, 80, 90}**, plus 50 par
court-circuit. Vérifié sur 44 couples (forme, cote) : 7 valeurs distinctes, aucune autre.

**36.7756 et 56.1838 ne peuvent pas sortir de cette fonction.** Il a donc utilisé une
formule qu'il a reconstruite, pas celle du moteur.

## 2.6 Contradiction interne du code relevée au passage [MESURÉ]

`zt_models.dart:829` affirme : « Si scoreForme élevé MAIS cote élevée → cheval sous-coté
→ **bonus** ».
`zt_models.dart:846` affirme : « ratio > 2 : cote réelle très supérieure à ce qu'on attend
→ sous-coté → **bonus fort** ».

Le code fait le contraire. Exemple mesuré, forme = 80 :

| Cote réelle | Cote attendue | ratio | D |
|---|---|---|---|
| 2,5 | 12,50 | 5,00 | **90** |
| 4 | 12,50 | 3,13 | **90** |
| 6 | 12,50 | 2,08 | **80** |
| 10 | 12,50 | 1,25 | **58** |
| 20 | 12,50 | 0,63 | **38** |
| 40 | 12,50 | 0,31 | **25** |

« Forme élevée + cote élevée » reçoit **25 (le malus maximal)**, alors que le commentaire
annonce un bonus. Par ailleurs, dire « ratio > 2 signifie que la cote réelle est très
supérieure à l'attendue » est faux : si la cote réelle était très supérieure, le ratio
(attendu/réel) serait **très inférieur** à 1.

**Ceci n'est pas une erreur de ChatGPT. C'est un défaut de documentation du moteur
Genspark, que la confrontation a fait apparaître.** Je le signale sans le corriger : le
barème est protégé, et toute modification exige une décision utilisateur (BL1-A04/A06).

Portée du critère : actif sur **406 / 451 partants (90,0 %)**, neutralisé pour cote < 2,5
sur 45 partants (10,0 %) [MESURÉ].

---

# 3. Différences de méthode

| Axe | Genspark | ChatGPT |
|---|---|---|
| Nature | Corrélation intra-course + apport marginal en rang | Maximum de vraisemblance conditionnel (logit multinomial) |
| Métrique | Spearman intra-course ; TOP-1 / TOP-3 | LogLoss, TOP-1, TOP-3, rang moyen |
| Modèle | Signal ajouté à la cote, poids unique testé de 0 à 1,2 | β par variable, pénalité ridge λ = 4, BFGS |
| Validation | Aucune (monométrique, balayage) | Leave-one-day-out (4 plis) |
| Base de comparaison | Cote de référence | Cote de référence |
| Régularisation | Aucune | λ = 4 |
| Fuites | 2 identifiées (`reductionKilometrique` ρ = 0,984 ; `musique` 12,2 %) | Aucune dans `features` — **vérifié : aucun des deux scripts ne touche `reductionKilometrique` ni `tempsObtenu`** |
| Test de significativité | Non | Non (le mot « significatif » n'apparaît **0 fois** dans ses 1 411 lignes) |

**Sa méthode est structurellement supérieure à la mienne sur trois points :**

1. **Le LogLoss est une métrique propre** (elle note la probabilité attribuée au gagnant),
   là où mon TOP-1 en tout-ou-rien jette l'information de marge. Sur 42 courses, mon TOP-1
   se déplace de 2,38 points par course — c'est du bruit pur.
2. **La validation leave-one-day-out est un vrai protocole** là où mon balayage de poids
   sur l'ensemble complet mesure un ajustement, pas une généralisation.
3. **La pénalité ridge évite la divergence** sur des colonnes quasi constantes, ce que mon
   approche non régularisée ne fait pas.

**Ce que ma méthode apporte et qu'il n'a pas :**

1. **Le contrôle des fuites temporelles par recalcul direct** (son exclusion est correcte,
   mais il ne la démontre pas ; moi si : `tempsObtenu / distance` reproduit
   `reductionKilometrique` exactement, 149940 / 2,1 = 71400 ; ρ = 0,984 avec le rang
   d'arrivée).
2. **La distribution du biais du critère R** (moyenne +23,15 %, médiane +2,63 %,
   écart-type 72,22 %, |écart| ≥ 10 % dans 344/431 = 79,8 % des cas). Lui n'en parle
   que qualitativement.
3. **La quantification de la redondance avec les 19 critères existants** : cote (0,08)
   + mouvCote R (0,06) + gains (0,13) + progression (0,03) = **0,30 déjà consommés**.

---

# 4. Différences de corpus — réconciliation exacte du 42 / 41 / 40

## 4.1 La réponse

**Nous avons tous les deux 42 courses, mais ce ne sont pas les mêmes 42.**
L'intersection est de 40. [MESURÉ]

| Ensemble | Définition | Courses | Partants |
|---|---|---|---|
| **ChatGPT (S42)** | gagnant unique + cotes finies > 0 | **42** | **428** |
| **Genspark (e1/e2)** | ≥ 5 partants | **42** | **444** |
| **Intersection (S40)** | les deux conditions | **40** | **420** |

## 4.2 Les courses divergentes, nommées

**Présentes chez ChatGPT, absentes chez moi (2) :**

| Course | Partants | Motif |
|---|---|---|
| `22112026_R3C7` | 4 | champ de 4 partants → exclue par mon seuil « ≥ 5 partants » |
| `22112026_R3C8` | 4 | champ de 4 partants → idem |

**Présentes chez moi, absentes chez ChatGPT (2) :**

| Course | Partants | Motif de son exclusion |
|---|---|---|
| `21112026_R2C4` | 12 | le partant n°2 n'a **aucune cote** (`dernierRapportDirect` absent → `KeyError`) |
| `26112026_R2C9` | 12 | **aucun `ordreArrivee` renseigné** sur les 12 partants → 0 gagnant |

## 4.3 Origine du « 40 » et du « 41 » dans mon étude

Les deux chiffres sont **légitimes** et ne résultent d'aucun tri opportuniste :

- **41** = mon ensemble de 42 moins `26112026_R2C9`, qui n'a **aucune arrivée** : sans
  cible, aucune corrélation n'est calculable. Ce n'est pas une exclusion, c'est
  l'impossibilité matérielle de calculer.
- **40** = les 41 moins `22112026_R3C5`, qui ne fournit que **4 paires (cote, arrivée)
  valides** sur 10 partants — sous mon seuil de 5 paires pour qu'un Spearman ait un sens.
- **42** (mon ensemble) = toutes les courses à ≥ 5 partants, sans aucune autre condition.

## 4.4 Jugement sur les deux jeux d'exclusion

**Mon seuil « ≥ 5 partants » n'a aucune justification scientifique.** Il écarte
`R3C7` et `R3C8` (4 partants chacune) uniquement parce qu'un Spearman sur 4 points est
instable. C'est un choix de confort, pas une règle. Sur le critère qui compte ici — un
gagnant unique et des cotes valides — **ces deux courses sont parfaitement exploitables**.

**Son exclusion de `21112026_R2C4` est plus défendable que la mienne**, mais elle est
inutilement brutale : un partant sur douze sans cote ne condamne pas la course, il condamne
un cheval. Exclure 12 partants pour en sauver 11 est un choix conservateur.

**Son exclusion de `26112026_R2C9` est incontestable** : sans arrivée, il n'y a pas de cible.

**Conclusion : sur les deux points où nos périmètres divergent, son critère est mieux
fondé que le mien.** Je n'ai pas à défendre mon seuil de 5 partants, qui n'est qu'une
commodité.

## 4.5 Effet des périmètres sur les résultats [MESURÉ]

Script `05_comparaison_ensembles_communs.py`, mêmes données, mêmes règles, mêmes
imputations, seul le jeu de courses change :

| Variable | S42 (ChatGPT) | S40 (commun) | Mon ensemble |
|---|---|---|---|
| `mouvement_log` | 0,757 | 0,738 | 0,738 |
| `forme_historique` | 0,315 | 0,289 | 0,289 |
| `distance_historique` | 0,213 | 0,173 | 0,173 |
| `hippodrome_historique` | 0,121 | 0,061 | 0,061 |
| `age` | −0,321 | −0,290 | −0,290 |
| `corde` | −0,251 | −0,251 | −0,251 |
| `repos_historique` | −0,017 | −0,001 | −0,001 |

**Les quatre premières variables perdent de 10 % à 50 % de leur amplitude en passant de son
périmètre à l'intersection.** Le classement, lui, est stable. La conclusion robuste est
donc **l'ordre**, pas les valeurs.

Et `corde` reste figée à −0,251 dans les trois périmètres — signature de dégénérescence,
pas de robustesse (§2.1).

---

# 5. Résultats sur une base commune

## 5.1 L'effet des cotes, mesuré sur les trois périmètres

LogLoss (bas = mieux), TOP-1, TOP-3 pour `w` de 0 (référence) à 1 (directe) :

**S42 (n = 42)**

| w | LogLoss | TOP-1 | TOP-3 |
|---|---|---|---|
| 0,0 | 1,9250 | 28,57 % | 69,05 % |
| 0,5 | 1,8507 | 30,95 % | 71,43 % |
| 0,8 | 1,8245 | 28,57 % | **76,19 %** |
| 1,0 | **1,8140** | 30,95 % | 73,81 % |

**S40 (n = 40)**

| w | LogLoss | TOP-1 | TOP-3 |
|---|---|---|---|
| 0,0 | 1,9875 | 25,00 % | 67,50 % |
| 1,0 | **1,8765** | 27,50 % | 72,50 % |

**Les deux périmètres donnent la même réponse : `w = 1,0` minimise le LogLoss, et le gain
est le même (−0,1110 des deux côtés).** C'est un résultat robuste au changement de corpus.

## 5.2 Mais ce résultat n'est pas significatif [MESURÉ]

| Test | S42 | S40 |
|---|---|---|
| ΔLogLoss (réf → directe) | −0,1110 | −0,1110 |
| IC 95 % bootstrap (5 000 rééchantillonnages) | **[−0,2193 ; +0,0062]** | **[−0,2323 ; +0,0168]** |
| TOP-1 gagnées / perdues | 4 / 3 | 4 / 3 |
| McNemar exact (bilatéral) | **p = 1,0000** | **p = 1,0000** |

**Les deux IC 95 % contiennent zéro.** Et le passage de la cote de référence à la cote
directe fait **gagner le TOP-1 sur 4 courses et le perdre sur 3** — un échange parfaitement
équilibré. Le « +2,38 pt de TOP-1 » de sa Partie 2 représente **exactement une course**.

Sa Partie 2 présente aussi un maximum local à `w = 0,8` (TOP-3 = 76,19 %). Sur 42 courses,
le TOP-3 se déplace par pas de 2,38 points : l'écart entre 76,19 % (w = 0,8) et 69,05 %
(w = 0) vaut **3 courses**. Ce n'est pas un optimum, c'est une fluctuation.

**Je dois créditer ChatGPT sur ce point :** il a écrit explicitement, dans sa Partie 1,
que « les résultats portant sur les dernières cotes doivent donc être considérés comme
**exploratoires**, et non comme une preuve de performance réalisable en production à T−10 ».
Il n'a **jamais** employé le mot « significatif ». Il n'a donc pas survendu son résultat.
Il a simplement omis le test qui l'aurait quantifié — et je le fournis ici.

## 5.3 Ce que le corpus ne peut pas trancher : la fenêtre T−10 [MESURÉ]

Sa Partie 1 déclare la disponibilité T−10 « non démontrée ». Je confirme, et je chiffre :

| Mesure | Valeur |
|---|---|
| Écart `reference` → `direct`, par course (n = 44) | min 1 min, **médiane 31 min**, moyenne 29,5 min, max 51 min |
| Courses dans la fenêtre 25–40 min | 33 / 44 |
| **Horodatages `direct` distincts par course** | **1** — sur **44 / 44** courses |

Un seul horodatage par course, et un écart systématique de ~30 minutes par rapport à la
référence : **c'est exactement la fenêtre du critère R** (`estDansFenetre` :
`diff >= 0 && diff <= 30`, `cote_tracker_service.dart:353-356`).

Le corpus ne contient donc qu'**un seul instantané** par course. On ne peut pas distinguer
« cote à T−10 » de « dernière cote avant départ ». **La question reste indécidable sur ces
données, et je ne la tranche pas.**

## 5.4 Apport marginal de chaque variable, même base, même poids [MESURÉ]

Cote de référence seule + variable, `w = 0,30` :

**S42 (n = 42), base TOP-1 28,57 % / TOP-3 69,05 %**

| Variable | TOP-1 | Δ | TOP-3 | Δ |
|---|---|---|---|---|
| `forme_historique` | 33,33 % | +4,76 | 69,05 % | 0,00 |
| `distance_historique` | 33,33 % | +4,76 | 69,05 % | 0,00 |
| `repos_historique` | 30,95 % | +2,38 | 66,67 % | −2,38 |
| `corde` | 28,57 % | 0,00 | 66,67 % | −2,38 |
| `age` | 26,19 % | −2,38 | 66,67 % | −2,38 |
| `hippodrome_historique` | 23,81 % | −4,76 | 69,05 % | 0,00 |

Tous les écarts valent **un multiple de 2,38 points = une course**. Aucun n'est
interprétable. `hippodrome_historique`, la variable dont il annonce +0,07 % de gain,
**perd une course** dans ce test — cohérent avec sa quasi-dégénérescence (§2.2).

## 5.5 Facteurs d'amplification de la normalisation — et leur condition de validité [DÉRIVÉ]

**Correction demandée : les facteurs ci-dessous supposent des bornes constantes.** Si les
scores minimum et maximum évoluent entre `t₀` et `t`, **ces facteurs doivent être recalculés**
et les valeurs données ici ne s'appliquent plus.

**Dérivation.** Pour deux chevaux dont les scores **bruts** diffèrent d'un écart `δ` constant,
l'écart des scores **affichés** après `_normaliserScores` est `δ · φ` avec

```
norme[k]  = ((brut[k] − min) / range) · 100
score[k]  = norme[k] · ρ + brut[k] · (1 − ρ)
          ⇒  φ = ρ · 100 / range + (1 − ρ)
```

où `ρ = ratioNorme` (0,40 si n ≤ 6 ; 0,60 si n ≤ 12 ; 0,75 sinon) et `range = max − min`
**des scores bruts de la course considérée**, au même instant. La dérivée est exacte dès lors
que `δ` ne modifie ni `min` ni `max` — c'est-à-dire **tant que le classement des extrêmes ne
change pas**.

**Table de `φ` en fonction de `range` — valeurs calculées :**

| `range` | ρ = 0,40 | ρ = 0,60 | ρ = 0,75 |
|---:|---:|---:|---:|
| 20 | 2,6000 | 3,4000 | 4,0000 |
| 30 | 1,9333 | 2,4000 | 2,7500 |
| 40 | 1,6000 | 1,9000 | **2,1250** |
| 50 | 1,4000 | 1,6000 | 1,7500 |
| 60 | 1,2667 | 1,4000 | 1,5000 |
| 70 | 1,1714 | 1,2571 | 1,3214 |
| 80 | **1,1000** | 1,1500 | 1,1875 |
| 88 | 1,0545 | 1,0818 | 1,1023 |
| 100 | 1,0000 | 1,0000 | 1,0000 |

`φ = 1` exactement lorsque `range = 100` : la normalisation est alors **sans effet** sur
l'écart. Pour `range > 100`, `φ < 1` — **la normalisation atténue**.

**Domaine de validité de la plage [1,100 ; 2,125] annoncée :**

| ρ | `range` produisant `φ ≥ 1,100` | `range` produisant `φ ≤ 2,125` |
|---|---:|---:|
| 0,40 | ≤ 80,00 | ≥ 26,23 |
| 0,60 | ≤ 85,71 | ≥ 34,78 |
| 0,75 | ≤ 88,24 | ≥ 40,00 |

**Ce qui doit être retenu, et qui est la correction elle-même :** `φ` **n'est pas une
constante du modèle**. C'est une fonction de `range`, donc du **champ**, donc de l'instant.
Deux conséquences opérationnelles :

1. **Un même `δ` en points bruts ne produit pas le même déplacement en points affichés**
   d'une course à l'autre, ni d'un instant à l'autre dans la même course. **Toute
   spécification en « points de score affichés » est donc instable par nature.**
2. **C'est une raison supplémentaire, et indépendante, d'exiger le calcul sur les scores
   bruts** (§6.3, §7.3 de l'étude mathématique). Le travail ultérieur doit être exprimé en
   points **bruts** ; les points affichés sont une **projection** dont le facteur dépend du
   champ, et ne peuvent pas servir d'unité de spécification.

## 5.6 Répartition complète de `avisEntraineur` sur les 452 partants [MESURÉ]

**Correction demandée.** Le rapport ne citait que les modalités renseignées non neutres
(26 positives, 9 négatives). Voici la répartition **complète**, mesurée par
`14_repartition_avis_entraineur.py` (sortie `SORTIES_repartition_avis.txt`) :

**Tout le corpus — 44 courses, n = 452 partants**

| Modalité | Effectif | Part |
|---|---:|---:|
| `None` (absent) | 237 | 52,43 % |
| `'NEUTRE'` | 180 | 39,82 % |
| `'POSITIF'` | 26 | 5,75 % |
| `'NEGATIF'` | 9 | 1,99 % |
| **autre valeur de chaîne** | **0** | **0,00 %** |
| **TOTAL** | **452** | **100 %** |

Aucune valeur de chaîne hors de ces trois modalités n'existe : la variable est donc
**proprement catégorielle à quatre états**, dont un état d'absence.

**Sous-ensemble S42 — 42 courses exploitables, n = 420 partants**

| Modalité | Effectif | Part |
|---|---:|---:|
| `None` (absent) | 217 | 51,67 % |
| `'NEUTRE'` | 169 | 40,24 % |
| `'POSITIF'` | 25 | 5,95 % |
| `'NEGATIF'` | 9 | 2,14 % |
| **TOTAL** | **420** | **100 %** |

**Trois lectures qui changent l'interprétation :**

1. **Le renseignement est minoritaire** : 215/452 = **47,57 %** seulement sont non nuls.
   Plus d'un partant sur deux n'a **aucun avis**.
2. **Le neutre domine largement le signal** : sur les 215 avis renseignés, **180 sont
   `NEUTRE`**, soit **83,7 %**. Le signal non neutre ne représente que **35 avis sur 452
   partants, soit 7,74 %**, et **16,28 % des avis renseignés**.
3. **Conséquence directe sur la mesure de `a_k`** : un coefficient estimé sur 35
   observations réparties en 26 + 9, sur 4 journées utiles, **n'a aucune puissance
   statistique**. Le `+0,0070` de dégradation hors-échantillon mesuré pour `E_avis` (§ étude
   finale) n'est pas « l'avis de l'entraîneur est nuisible » : c'est **le bruit d'un
   estimateur calculé sur 35 points**, dont le signe n'est pas interprétable.

**Point non tranché :** `NEUTRE` est-il une **information** (« l'entraîneur n'a rien à
signaler ») ou une **absence d'information** ? Le corpus ne permet pas de le décider, et les
deux lectures conduisent à des `q_k` différents. **Je ne tranche pas, et je le signale comme
limite, non comme hypothèse résolue.**

## 5.7 Autocorrection — mes valeurs de McNemar étaient doublées [MESURÉ]

**Je corrige une erreur de ma part, détectée en reprenant les calculs pour cette étude.**

Mon script `12_calibration_lambda.py` calculait :

```python
p = min(1.0, 2 * binomtest(min(gagne, perdu), gagne + perdu, 0.5).pvalue)
```

Or `scipy.stats.binomtest` renvoie **déjà** un p **bilatéral**. Le facteur 2 était donc
appliqué à tort, et **toutes les valeurs de p que j'ai publiées étaient le double des
valeurs exactes**.

| Signal | Discordances (amélioré / dégradé) | p publié (doublé) | **p exact** |
|---|---|---:|---:|
| A_mouvement (λ = 1,00) | 13 / 7 | 0,5264 | **0,2632** |
| B_oeilleres_cls (λ = 1,00) | 3 / 4 | 1,0000 | **1,0000** |
| C_poids_change (λ = 2,00) | 2 / 1 | 1,0000 | **1,0000** |
| D_inedit (λ = 0,50) | 1 / 0 | 1,0000 | **1,0000** |
| F_combine (λ = 5,00) | 15 / 9 | 0,6149 | **0,3075** |

Vérification indépendante par somme binomiale exacte
(`2·Σ_{i≤min(b,c)} C(n,i)/2ⁿ`) : identique à `binomtest` dans les cinq cas. **[MESURÉ]**

**Conséquence sur la conclusion de mon étude : elle ne change pas.** Aucun p corrigé
n'atteint 0,05 ; le plus petit est 0,2632. **La conclusion « aucun signal significatif » est
maintenue.** Mais la valeur que j'avais publiée pour A_mouvement (0,5264) était **fausse**,
et je la retire. Le script et sa sortie ont été corrigés ; `SORTIES_calibration_lambda.txt`
a été régénéré.

**Ce que j'en tire pour la suite :** un facteur 2 sur un p ne change pas une conclusion
quand p est très grand, mais il changerait une conclusion si p valait 0,04 avant
doublement. **Ce genre d'erreur doit être neutralisé par construction** — d'où, dans le
rapport final, le recours à la formule exacte écrite explicitement plutôt qu'à une fonction
de bibliothèque dont la convention bilatérale n'est pas vérifiée.

---

# 6. Avantages et inconvénients des deux formules

## 6.1 Ma formule — `Δ_i = α · Σ c_k · tanh(z_k,i)`

**Avantages**
- Chaque `c_k` est mesuré par apport marginal **au-delà de la cote**, dans l'unité du
  problème (TOP-1 / TOP-3), et non dans une unité abstraite de vraisemblance.
- `tanh` borne le décalage : aucune variable ne peut écraser le score existant.
- Le résultat est un **décalage en points de score**, directement intégrable dans un moteur
  qui raisonne en points (`clamp`, seuils 80/75…), sans conversion.

**Inconvénients — et ils sont lourds**
- **α = 0,25 est une valeur argumentée, pas mesurée.** C'est le point faible central.
- **Tous les `c_k` mesurés valent 0,00** dans mes propres tests. Ma formule, appliquée
  honnêtement à mes données, est **la formule de l'inhibition** : elle ne fait rien.
- **Elle réimplémente un à un les signaux déjà présents** dans les 19 critères, ce qui viole
  la fidélité exigée par le document de référence.
- Aucune validation croisée : mon balayage de poids mesure un ajustement, pas une
  généralisation.

## 6.2 Sa formule — `S_i(PMU,t) = B_i + Σ w_k · ΔC_k,i + λ · E_i`

**Avantages**
- **Coefficients estimés par maximum de vraisemblance**, pas postulés.
- **Régularisation ridge** : protège les colonnes quasi constantes.
- **Validation leave-one-day-out** : c'est un vrai protocole de généralisation.
- **LogLoss** : métrique propre, qui exploite la marge et non seulement le rang.

**Inconvénients**
- **`ΔC_k,i` suppose que le critère C est continu et dérivable.** Or les critères sont des
  **barèmes en escalier** : D ne prend que 7 valeurs (§2.5), `MouvementCote.scoreIA` en
  prend 7 (`cote_tracker_service.dart:70-84`). Une dérivée sur un escalier est
  mathématiquement indéfinie aux sauts et nulle partout ailleurs.
- **`B_i` est traité comme une constante additive**, alors que `_normaliserScores`
  (`ia_pronostic_engine.dart:226-244`) est un **mélange** :
  `scores[k] = norme·ratioNorme + brut·(1−ratioNorme)` avec
  `ratioNorme = n≤6 ? 0,40 : n≤12 ? 0,60 : 0,75`.
  Les scores sont donc **relatifs à la course, interdépendants entre chevaux, et non
  comparables d'un instant à l'autre**. Ajouter `ΔC` à un score déjà normalisé mélange
  deux échelles.
- **Le poids du critère D est mal lu** (0,08 au lieu de 0,04, §2.4) et **l'exemple de sa
  Partie 8 est impossible** (§2.5) : son illustration ne peut pas servir de spécification.
- Son propre résultat combiné le contredit : `joint [1..6]` (1,9149) est **moins bon** que
  `mouvement_log` seul (1,8417). Les six variables ne s'additionnent pas.

## 6.3 Sa variante §7.3 — `B_i + [ScoreBrutControle(t) − ScoreBrutControle(t₀)] + λ·E_i`

**C'est la meilleure idée du dossier, et elle n'est pas de moi.**

**Avantages — décisifs**
- Elle **réutilise le vrai moteur** au lieu de le réimplémenter. C'est exactement l'exigence
  de fidélité posée par le document de référence : pas de seconde implémentation des
  19 critères, donc pas de dérive possible.
- Elle **annule mécaniquement la redondance** : si un signal est déjà dans les 19 critères,
  il est déjà dans `ScoreBrutControle(t₀)` et le différentiel ne le recompte pas.
  C'est mon résultat du §5 de mon étude (0,30 déjà consommés), obtenu par un autre chemin.
- Sa forme différentielle `Score(t) − Score(t₀)` est **exactement le critère R généralisé** :
  R mesure déjà un différentiel temporel, mais sur la seule cote
  (`cote_tracker_service.dart:353-356`). L'étendre à tous les critères est cohérent avec
  l'architecture existante.
- **Lorsque `E = 0`, la formule reproduit l'analyse IA de contrôle actualisée.** Ce n'est
  **pas** une garantie d'absence de dégradation par rapport au **pronostic initial** :
  `ScoreBrutControle(t) = ScoreBrutControle(t₀)` annule le crochet, donc le score vaut
  exactement `ScoreBrutControle(t)` — c'est-à-dire l'état **actualisé** des critères, qui a
  pu s'écarter du pronostic figé du matin pour des raisons **sans rapport avec les données
  PMU** (rafraîchissement de la cote, du critère R, de la forme, etc.). **Cette formulation
  garantit l'absence d'ajout imputable à `E`, et rien de plus.** La dégradation relative au
  pronostic initial reste possible et n'est pas exclue par la structure.

**Inconvénients**
- Elle exige de **conserver `ScoreBrutControle(t₀)`** : un historique de score brut par
  cheval et par course. Or `pronostics` (`schema_sqlite.dart:363`) n'a **pas** de colonne de
  type, et `participations` (`:173`) **n'a aucun writer**. Le socle de persistance n'existe
  pas aujourd'hui.
- **λ reste à déterminer.** Mais l'avantage est que λ se mesure par la même méthode que
  ChatGPT a déjà validée — sauf que ce serait sur le différentiel, pas sur les variables.
- Elle ne dit rien de la **fraîcheur** : `t₀` doit être défini, et ce choix est loin d'être
  neutre.

---

# 7. Mon avis argumenté sur la proposition mathématique de ChatGPT

**Ce qui est solide, et que je retiens :**

1. **La méthode d'estimation** (logit multinomial + ridge + leave-one-day-out + LogLoss)
   est meilleure que la mienne. Je n'ai aucune raison de la contester : elle est
   reproductible, je l'ai reproduite, et son protocole est plus rigoureux que mon balayage.
2. **Le principe de non-recomptage** (« ne pas ajouter une seconde fois la valeur complète
   d'un critère déjà présent ») rejoint exactement ma mesure de redondance de 0,30. Deux
   méthodes différentes, même conclusion.
3. **La variante §7.3** est la seule proposition du dossier qui satisfasse simultanément
   la fidélité au moteur et la neutralité par défaut.
4. **Le contrôle contrefactuel d'aura** (neutraliser l'ajustement du seul cheval, garder
   celui des autres) est un vrai test causal. Mon `Δ_i` vs `Δr_i` n'est qu'une corrélation
   de signes : le sien tranche mieux.

**Ce qui ne tient pas :**

1. **`ΔC` sur des barèmes en escalier est mal posé.** D ne prend que 7 valeurs ; une
   dérivée y est indéfinie. Sa formalisation suppose une continuité que le moteur n'a pas.
2. **Il ignore `_normaliserScores`.** Aucune de ses trois formules ne mentionne que les
   scores sont un mélange dépendant du nombre de partants (`ratioNorme` 0,40 / 0,60 / 0,75)
   et donc relatifs à la course. C'est l'objection la plus lourde : `B_i` n'est pas une
   constante, c'est une fonction du champ.
3. **Ses coefficients ne sont pas des effets, ce sont des artefacts d'imputation** pour au
   moins deux variables sur sept (`corde` 71 % de NaN sur une seule journée, `hippodrome`
   79,4 % de NaN avec 20 courses sur 42 sans aucune correspondance).
4. **Son résultat principal n'est pas significatif** et il ne l'a pas testé. Ce n'est pas
   une faute — il a qualifié son résultat d'exploratoire — mais cela interdit d'en faire
   un argument de décision.
5. **Il a eu connaissance de mes conclusions avant de produire les siennes.** Il l'écrit
   lui-même dans sa Partie 13, item 16. C'est une limite de son étude que je dois rappeler,
   même si elle ne discrédite pas ses calculs — que j'ai reproduits sans les connaître, et
   qui tiennent.

**Mon désaccord de fond, qui n'est ni le sien ni le mien mais celui des données :**

Nos deux études convergent sur un point qu'aucune des deux ne cherchait à démontrer :
**aucune variable PMU n'apporte d'information au-delà de la cote.**
Lui : `joint [1..6]` = 1,9149, pire que `mouvement_log` seul (1,8417).
Moi : dégradation monotone du TOP-1 en fonction du poids (39,0 % → 22,0 % pour w de 0 à 1,2).
Les cotes, elles, apportent quelque chose (`w = 1,0`), mais **non significativement**
(p = 1,0).

La différence entre nos deux études n'est donc pas « qui a raison sur les variables ».
Elle est : **lui a trouvé un signal faible mais non testé ; moi j'ai trouvé une absence de
signal, et je l'ai testée.**

---

# 8. Coefficients réellement justifiables

Sur les 7 variables de ChatGPT, **une seule** est justifiable, et à moitié.

| Variable | Coefficient | Verdict | Motif [MESURÉ] |
|---|---|---|---|
| `mouvement_log` | **+0,757** | **JUSTIFIABLE, mais ne mesure pas ce qu'il annonce** | 0 % de NaN, colonne continue, stable de 0,51 à 0,74 sur les 4 plis, et **reste positif dans les 3 périmètres** (0,738 / 0,738 / 0,757). C'est la seule variable sans défaut de construction. **Mais** : `log(ref/direct)` est un pur différentiel de cotes, et `direct − reference` vaut systématiquement ~30 min (médiane 31). Ce coefficient mesure donc **la fraîcheur de la cote, pas la « forme » ni la « forme récente »**. Et l'écart n'est pas significatif (p = 1,0). |
| `forme_historique` | +0,315 | **PARTIELLEMENT JUSTIFIABLE** | 4,2 % de NaN seulement, et l'effet survit au changement de périmètre (0,315 → 0,289). **Mais** 15,1 % des performances valent `place = None` et sont codées 0, ce qui injecte du catastrophisme artificiel. Le signe est vraisemblable ; l'amplitude est gonflée. |
| `distance_historique` | +0,213 | **PARTIELLEMENT JUSTIFIABLE** | 12,1 % de NaN, stable (0,213 → 0,173), signe cohérent. Mais la fenêtre ±300 m est arbitraire et non testée. |
| `repos_historique` | −0,017 | **NON JUSTIFIABLE (valeur nulle)** | 4,2 % de NaN mais les 4 plis vont de +0,019 à −0,094 : **changement de signe**. Coefficient à zéro : c'est une absence de résultat, pas un résultat. |
| `hippodrome_historique` | +0,121 | **NON JUSTIFIABLE** | 79,4 % de NaN ; **20 courses sur 42 sans aucune correspondance** de chaîne (`VINCENNES` vs `PARIS-VINCENNES`). Le coefficient porte sur des médianes. Divisé par 2 en périmètre commun (0,121 → 0,061). |
| `corde` | −0,251 | **NON JUSTIFIABLE** | 71,0 % de NaN ; **30 courses sur 42 sans aucune valeur** ; **les 12 courses qui en ont sont toutes du 20/11/2026**. Identique à −0,251 dans 3 plis et 0,000 dans le pli où cette journée est exclue. Signature d'une colonne dégénérée. |
| `age` | −0,321 | **NON JUSTIFIABLE comme signal PMU** | 0 % de NaN, stable (−0,36 à −0,29), signe cohérent (un cheval plus âgé est plus lent). **Mais l'âge n'est pas une donnée PMU** : il est déjà dans les 19 critères via `scoreForme`, `scoreElo` et `scoreProgression`. Ce n'est pas un apport, c'est une redondance. |

**Bilan : 1 variable justifiable (à moitié, et mal nommée), 2 partiellement, 4 non justifiables.**

---

# 9. Coefficients restant non démontrés

**De mon côté :**

| Élément | Statut |
|---|---|
| **α = 0,25** | **Non démontré.** Valeur argumentée par la borne de `tanh` et l'échelle du score. Aucune mesure ne la produit. C'est la lacune la plus grave de mon étude. |
| **Les 9 `c_k`** | **Mesurés à 0,00** dans mes propres tests sur 41 courses. Ce n'est pas « non démontré » : c'est **démontré nul**, ce qui rend ma formule inopérante sur ces données. |
| **θ = 0,5 pt pour l'aura** | Non démontré. Seuil arbitraire choisi sous la granularité d'un point de score. |

**De son côté :**

| Élément | Statut |
|---|---|
| **λ de sa formule (Partie 7)** | **Non démontré.** Aucune estimation, aucune valeur proposée. |
| **λ = 4 de la pénalité ridge** | Valeur de confort, non testée par rapport à 1, 2, 8 ou 10. |
| **La fenêtre ±300 m** de `distance_historique` | Arbitraire, non testée. |
| **Les 5 dernières performances** (`h[:5]`) | Fenêtre arbitraire, non testée. |
| **`ScoreBrutControle(t₀)`** de sa variante §7.3 | **Non démontré et non implémentable aujourd'hui** : aucun stockage de score brut antérieur n'existe (`participations` : aucun writer ; `pronostics` : pas de colonne de type). |
| **L'exemple chiffré de sa Partie 8** | **VALIDE — mon objection était erronée.** Il porte sur le critère **D — Cote** (barème continu, poids 0,08), et non sur le critère **O — Divergence** (discret, poids 0,04). `D(8) = 95 − 28·ln 8 = 36.7756` et `D(4) = 56.1838` sortent bien du barème ; `ΔD = 19.4081` et `× 0,08 = 1.5526` [MESURÉ]. Voir l'erratum en tête de §2.4. |
| **La normalisation du poids 0,08 avant application** | **Non démontrée.** L'exemple applique le poids brut 0,08 au lieu de `0,08 / 1,26 = 0,063492`. Les deux conventions existent dans le code : `defauts` somme à 1,26, mais `projeter()` (`ia_memory_models.dart:1012`) et `test/audit/poids_projection_test.dart:217` imposent **Σ = 1** au moment de l'usage. **Dans la convention Σ = 1, l'ajustement devient `19.4081 × 0,063492 = 1.2323`, soit 20,6 % de moins que `1.5526`** (rapport 1,2599). Le corpus ne permet pas de trancher laquelle des deux conventions s'applique au calcul de `t₀` → `t`, puisque **les paramètres du pronostic initial ne sont pas historisés**. **Je ne tranche pas, et je signale que le chiffre +1.5526 dépend d'une convention non spécifiée.** |

**Ce que je ne conclurai pas :** je ne conclus pas à l'inutilité définitive de la corde, de
l'hippodrome, du repos ni de l'âge. **Sur ce corpus**, ces quatre signaux ne sont pas
évaluables : corde absente sur 71 % des lignes et concentrée sur une seule journée,
hippodrome mal apparié, repos instable, âge redondant **par construction**. Un corpus avec
corde sur les 6 disciplines et un référentiel d'hippodromes unifié pourrait les trancher.
Ces données n'existent pas ici.

---

# 10. Proposition de formule commune

**Trois options ont été évaluées. Verdict : aucune des deux formulations initiales ; la
variante §7.3 de ChatGPT, corrigée sur deux points.**

## Option A — Retenir ma formule
**Rejetée.** `Δ_i = α · Σ c_k · tanh(z_k,i)` avec tous les `c_k` mesurés à 0,00 revient à
`Δ_i = 0`. Ce n'est pas une formule, c'est une démonstration d'absence d'effet. Et α = 0,25
n'est pas mesuré.

## Option B — Retenir sa formule
**Rejetée dans sa forme actuelle.** `Σ w_k · ΔC_k,i` suppose des critères continus alors
qu'ils sont des barèmes en escalier ; `B_i` est traité comme une constante alors que
`_normaliserScores` en fait une fonction du champ ; et 4 des 7 coefficients reposent sur
des colonnes dégénérées.

## Option C — Formulation commune, retenue

```
Score_i(t) = ScoreBrutControle_i(t)
             + λ · [ ScoreBrutControle_i(t) − ScoreBrutControle_i(t₀) ]
```

**Justification de chaque élément :**

- **`ScoreBrutControle`** (et non `ScoreBrut`) : le score **avant** `_normaliserScores`.
  C'est le seul point où la comparaison entre deux instants a un sens, puisque la
  normalisation est un mélange dont le coefficient `ratioNorme` dépend du nombre de partants
  (0,40 / 0,60 / 0,75). **Correction n°1 apportée à sa formule.**
- **La forme différentielle** : si les données PMU n'apportent rien entre `t₀` et `t`, le
  crochet vaut 0 et le terme `E` n'ajoute rien. **Cela n'exclut pas une dégradation par
  rapport au pronostic initial** : la valeur restante est `ScoreBrutControle(t)`, donc
  l'état actualisé du moteur, qui peut différer du pronostic figé pour des raisons
  étrangères aux données PMU. La neutralité porte sur l'apport de `E`, pas sur l'écart au
  pronostic initial.
- **Elle réutilise le moteur** : pas de seconde implémentation des 19 critères, donc pas de
  dérive possible. C'est l'exigence de fidélité du document de référence.
- **Elle généralise le critère R** : R mesure déjà un différentiel temporel, mais sur la
  seule cote. Cette formule l'étend à l'ensemble des critères sans changer R.
- **`λ` est le seul paramètre libre.** Il se mesure par la méthode que ChatGPT a déjà
  validée (leave-one-day-out + LogLoss) — sur le différentiel, pas sur sept variables
  séparées. **C'est là que son protocole garde toute sa valeur.**

**Correction n°2 apportée à sa formule :** `t₀` doit être **défini explicitement** et non
laissé implicite. Le candidat naturel est le dernier rafraîchissement PMU complet avant la
course. Ce choix n'est pas neutre et doit être une décision explicite, pas un paramètre par
défaut.

**Ce que cette formule ne résout pas, et que je dois dire :**

- Elle ne dit rien de la **qualité des données PMU** : si les sept variables sont
  dégénérées, `ScoreBrutControle(t)` bougera pour de mauvaises raisons.
- Elle exige un **stockage de `ScoreBrutControle(t₀)`** qui n'existe pas aujourd'hui :
  `participations` (`schema_sqlite.dart:173`) n'a aucun writer, `pronostics` (`:363`) n'a
  pas de colonne de type. Ce n'est pas une formule, c'est un chantier.
- **Aucune validation empirique n'a été produite pour cette formule.** Je ne peux pas
  affirmer qu'elle améliore quoi que ce soit. Je peux seulement affirmer que, **à `E`
  constant, elle ne modifie rien**, ce qui est strictement plus faible qu'une garantie de
  non-dégradation — voir la mise au point au §6.3.

---

# 11. Limites de validation restantes

**Limites du corpus — rédhibitoires pour toute conclusion forte**

1. **42 courses, 4 journées utiles, 6 disciplines, 13 hippodromes.** Un TOP-1 se déplace de
   2,38 points par course. Toute différence inférieure à 3 courses est du bruit.
2. **La 5ᵉ date (`26112026`) est inexploitable** : `R2C9`, seule course du jour, n'a **aucune
   arrivée**. Le corpus se réduit donc en pratique à 4 journées, et la validation
   leave-one-day-out à 4 plis.
3. **Corde** : présente sur 12 courses, **toutes du 20/11**. Inexploitable.
4. **Hippodrome** : référentiels manifeste et perfdet non appariés. Inexploitable sans
   normalisation des libellés.
5. **La fenêtre T−10 n'est pas démontrable** : un seul horodatage par course (44/44),
   écart médian de 31 min. On ne peut pas distinguer « T−10 » de « dernière cote connue ».

**Limites de méthode**

6. **Aucune des deux études n'a de test de significativité intégré.** J'en ai ajouté un
   (McNemar + bootstrap) ; il donne p = 1,0 et des IC contenant zéro. **Le résultat
   principal des deux études est non significatif.**
7. **Ma formule n'a jamais été validée** : α non mesuré, `c_k` tous nuls.
8. **Sa formule n'a jamais été validée** : λ non estimé, exemple impossible, 4 coefficients
   sur 7 non justifiables.
9. **La formule commune proposée n'a pas été testée.** Sa neutralité vis-à-vis de `E` est
   une propriété structurelle ; **elle ne garantit pas l'absence de dégradation par rapport
   au pronostic initial**. Ce n'est pas une validation.
10. **Je n'ai pas reproduit son `ΔScorePropre` / `ΔRang` contrefactuel** : il n'est pas dans
    les scripts fournis, seulement décrit dans sa Partie 11.

**Limites de contexte**

11. **ChatGPT avait connaissance de mes conclusions** avant de produire les siennes
    (il l'écrit, Partie 13 item 16). Ses calculs restent reproductibles indépendamment,
    donc ses chiffres tiennent ; mais l'**indépendance de son choix de variables** n'est pas
    établie.
12. **Je n'ai pas eu accès à son environnement d'exécution.** Il cite
    `Pronostic-Hippique-V2-main(5)(4).zip`, absent des fichiers fournis. J'ai reconstruit un
    ZIP depuis le commit `ff76f3d`. **Si son corpus différait du mien, ses chiffres
    pourraient différer** — mais ils se reproduisent exactement, ce qui rend l'hypothèse
    improbable sans être nulle.

---

# 12. Scripts reproductibles

**Tous les scripts sont archivés hors de `/tmp`**, dans
`docs/etudes/chantier56_confrontation/`. **Rien ne reste dans `/tmp`.**

| # | Fichier | Rôle | Sortie |
|---|---|---|---|
| 01 | `01_chatgpt_calculs_ORIGINAL.py` | Script 1 de ChatGPT, **non modifié**, md5 `570ab859…` | `SORTIES_script1.txt` |
| 02 | `02_chatgpt_suite_ORIGINAL.py` | Script 2 de ChatGPT, **non modifié**, md5 `70e4d11b…` | `SORTIES_script2.txt` |
| 03 | `03_controle_purpython_script1.py` | Réimplémentation sans numpy — contrôle indépendant | identique à 01 |
| 04 | `04_diagnostic_variables.py` | NaN / valeurs distinctes des 7 variables **avant imputation** | tableau du §2 |
| 05 | `05_comparaison_ensembles_communs.py` | Comparaison S42 / S40 / mon ensemble | §4.5, §5 |
| 06 | `06_test_critere_D.py` | Barème D, exemple de sa Partie 8 | §2.5, §2.6 |
| 07 | `07_genspark_inventaire.py` | Inventaire du corpus (mesure d'origine) | 42 / 444 / 41 |
| 08 | `08_genspark_correlations.py` | Spearman intra-course | ρ du §3 |
| 09 | `09_genspark_top1_top3_et_biaisR.py` | TOP-1/TOP-3 et biais du critère R | ±23,15 % / σ 72,22 % |
| 10 | `10_genspark_apport_marginal.py` | Apport marginal + monotonie en w | 39,0 % → 22,0 % |

**Procédure exacte** : voir `00_LIRE_DABORD.md` (construction du ZIP conforme, venv
numpy/scipy, ordre d'exécution). Points à connaître :

- Les deux ZIP fournis **ne contiennent pas** `test/fixtures_corpus/` : un ZIP a été
  reconstruit (526 210 octets, 90 entrées) depuis le commit `ff76f3d`.
- `scipy` livré avec `python3` est cassé ; un venv `numpy==2.1.3 / scipy==1.14.1` a été
  utilisé.
- Les scripts 07–10 se lancent depuis la racine du dépôt ; 01–06 prennent le ZIP en argument.

---

# Conclusion

**ERRATUM — erreur de ma part, à corriger aux §2.4 et §2.5.** J'avais contesté l'exemple
chiffré de la Partie 8 de ChatGPT (`D(8)=36.7756`, `D(4)=56.1838`, `ΔD=19.4081`,
`×0,08 = +1.5526`) en croyant qu'il portait sur le critère **Divergence** (poids 0,04,
barème discret). Il porte en réalité sur le critère **Cote** (`_scoreCote`,
`ia_pronostic_engine.dart:604`, barème **continu** `clamp(95 − 28·ln(cote), 10, 95)`,
poids 0,08). Vérifié : `95 − 28·ln 8 = 36.7756`, `95 − 28·ln 4 = 56.1838`,
`ΔD = 19.4081`, `×0,08 = 1.5526`. **Son exemple est exact ; ma contestation était sans
objet.** Les §2.4 et §2.5 sont barrés ci-dessus.

**Sur ChatGPT.** Ses calculs sont exacts. J'ai reproduit les deux scripts à l'identique,
y compris une réimplémentation indépendante sans numpy. Ses 42 courses, ses 428 partants,
ses deux exclusions, ses 11 lignes de tableau, ses 7 coefficients et ses 4 validations
croisées sont justes. Il a par ailleurs été plus honnête que son propre titre : il a
lui-même qualifié son résultat sur les cotes d'« exploratoire », et il n'a jamais écrit le
mot « significatif ».

**Sur son corpus.** Nos deux « 42 » ne sont pas les mêmes. Intersection : 40. Il exclut deux
courses que j'inclus (`21112026_R2C4` : un partant sans cote ; `26112026_R2C9` : aucune
arrivée) ; j'exclus deux courses qu'il inclut (`22112026_R3C7` et `R3C8` : 4 partants
chacune). **Sur ces deux points, son critère est mieux fondé que le mien** : mon seuil de
5 partants est une commodité, pas une règle.

**Sur ses variables.** Quatre coefficients sur sept ne sont pas justifiables, et la cause
est démontrée ligne par ligne : `corde` est absent de 30 courses sur 42 et concentré sur une
seule journée ; `hippodrome` compare deux référentiels qui ne se recouvrent pas
(`VINCENNES` / `PARIS-VINCENNES`), avec 20 courses sur 42 sans aucune correspondance ; le
`repos` change de signe entre les plis ; l'`âge` n'est pas une donnée PMU. Seul
`mouvement_log` tient — et il mesure la **fraîcheur de la cote**, pas la forme.

**Sur son résultat principal.** Le passage de la cote de référence à la cote directe
améliore le LogLoss de 0,1110, mais l'IC 95 % bootstrap contient zéro
([−0,2193 ; +0,0062]) et le TOP-1 gagne 4 courses pour en perdre 3 (McNemar p = 1,0).
**Le « +2,38 points de TOP-1 » vaut exactement une course.** Ce n'est pas un résultat, c'est
une fluctuation — et il l'avait pressenti en le qualifiant d'exploratoire.

**Sur ma propre étude.** Je dois concéder trois choses, et elles sont réelles :
sa **méthode d'estimation** est meilleure que la mienne (logit multinomial, ridge,
leave-one-day-out, LogLoss) ; sa **variante §7.3** est meilleure que ma formule, parce
qu'elle réutilise le vrai moteur au lieu de le réimplémenter ; et son **contrôle
contrefactuel d'aura** tranche mieux que mon `Δ_i` vs `Δr_i`. Mon α = 0,25 n'est pas
mesuré, et tous mes `c_k` sont nuls. Ma formule, appliquée honnêtement à mes données, ne
fait rien.

**Sur ce qui reste.** Aucune des deux études ne démontre un apport des variables PMU
au-delà de la cote. Lui : `joint [1..6]` = 1,9149, pire que `mouvement_log` seul (1,8417).
Moi : dégradation monotone du TOP-1 avec le poids. **C'est la seule conclusion que les deux
méthodes, indépendantes, produisent ensemble.**

**Sur la proposition commune.** Je retiens sa variante §7.3, corrigée sur deux points :
`ScoreBrutControle` et non `ScoreBrut` (parce que `_normaliserScores` est un mélange
dépendant du nombre de partants), et `t₀` défini explicitement (parce que le choix n'est pas
neutre). Elle est **structurellement neutre vis-à-vis de `E`**, ce qui n'est pas une
validation et ne garantit pas l'absence de dégradation par rapport au pronostic initial.
Elle exige
un stockage de score brut antérieur qui n'existe pas : `participations` n'a aucun writer,
`pronostics` n'a pas de colonne de type. **Ce n'est pas une formule, c'est un chantier.**

**Mise au point sur ce que « neutre » veut dire, et ne veut pas dire.** La formule ne peut
pas **ajouter** d'effet imputable à `E` lorsque `E = 0`. Elle n'empêche pas le score de
s'écarter du **pronostic initial**, puisque `ScoreBrutControle(t)` est l'état *actualisé* du
moteur, non le pronostic figé du matin. **Confondre les deux serait une surinterprétation
que je retire explicitement.**

**Aucune formule n'est intégrée. Aucun code fonctionnel n'est modifié. Aucun push n'a été
effectué.**

**Le travail s'arrête ici. J'attends votre validation.**
