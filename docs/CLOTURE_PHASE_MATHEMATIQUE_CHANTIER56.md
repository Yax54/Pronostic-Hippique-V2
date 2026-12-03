# CHANTIER 56 — CLÔTURE DE LA PHASE MATHÉMATIQUE

## Dernières décisions, options présentées, formule consolidée

**Date :** 2026-12-03
**Périmètre :** documentation et vérification uniquement. **Aucun développement, aucune migration, aucun push.**
**Statut :** **en attente de validation définitive.**

---

## Convention de lecture

| Balise | Signification |
|---|---|
| **[MESURÉ]** | Exécuté sur le corpus de 44 courses ou lu dans le code ; reproductible par le script cité |
| **[DÉRIVÉ]** | Conséquence algébrique des définitions |
| **[DÉCLARÉ]** | Affirmation d'un document, non vérifiée indépendamment |
| **[CORRIGÉ]** | J'avais affirmé autre chose ; je me corrige |
| **[NON MESURABLE]** | Le corpus actuel ne permet aucune estimation |

**Règle maintenue :** aucun chiffre sans script et sortie archivés. **21 scripts et 21 sorties**
dans `docs/etudes/chantier56_confrontation/`.

---

# 1. Mon avis sur les dernières décisions

## 1.1 Ce que je valide sans réserve

| Décision | Mon avis | Motif |
|---|---|---|
| **§1 — Structure retenue** `S = B + [C(t) − C(t₀)] + λ·E`, β = 1, `B = C(t₀)`, scores bruts, pas d'amplification | **validée** | c'est exactement la structure que j'ai démontrée cohérente (§7.1 à §7.5 du rapport précédent) |
| **§2 — `t₀` = instant du premier pronostic IA à l'ouverture** | **validée** | c'était la décision fonctionnelle déjà prise ; je ne la rouvre pas |
| **§2 — Liste des éléments à conserver** | **validée et complétée** | voir le tableau du §2.2 ci-dessous : 3 éléments manquent |
| **§3 — Quatre états de l'avis, dont `NEUTRE` ≠ `None`** | **validée** | c'est la décision que je n'avais pas su trancher ; elle est cohérente et enregistrable |
| **§7 — λ = 0 provisoire, refus du définitif** | **validée** | je maintiens que λ > 0 non démontré est un risque, et je comprends que λ = 0 n'est pas l'objectif |
| **§8 — Fonctionnement en deux niveaux** | **validée** | c'est la meilleure formulation du dossier : elle sépare le risque de l'ambition |
| **§11 — Conserver les deux commentaires contradictoires** | **validée et documentée** | voir §11 ci-dessous, avec leurs numéros de ligne exacts et la preuve qu'ils sont **documentaires, pas fonctionnels** |
| **§13 — Protection absolue** | **validée** | aucun de mes travaux n'a touché `lib/` |

## 1.2 Ce que je dois corriger de mon propre rapport

**J'avais écrit que « le centrage est proscrit ». C'était trop fort, et vous avez raison.**

Vérification `19_centrage_lineaire_est_neutre.py` :

| Test | Résultat |
|---|---|
| Décalage constant sur le score final | rangs changés : **0** — l'ordre est **toujours** préservé |
| Centrage des 4 signaux binaires (linéaires) | **102** vs **102**, écart **0** |
| Effet sur le nombre de chevaux non nuls | **66/420 → 333/420** |

**Votre proposition est exacte :** soustraire une même constante ne modifie pas le classement.
Le seul écart que j'avais observé (5,50 vs 5,65 rangs sur `F_combine`) ne vient **pas** du
centrage mais de la **non-linéarité de `tanh`** : `tanh((x−c)/s) ≠ tanh(x/s) − k`. **C'est
`tanh`, pas le centrage.**

**Correction retenue, et elle remplace ma proscription :** la règle d'attribution des auras
repose sur un **seuil d'amplitude `|Δᵢ| ≥ θ` (θ = 0,5 pt)**, jamais sur « ajustement ≠ 0 ».
Le centrage reste **autorisé** pour les études statistiques ; il est seulement **inadapté à
l'attribution individuelle**.

## 1.3 Ce que je maintiens contre votre lecture, avec mesure

**§5 : « Les chevaux dont le classement évolue uniquement par déplacement mécanique des autres
chevaux ne doivent pas recevoir d'aura injustifiée. »**

**Je valide cette règle — et je signale qu'elle a une conséquence que vous n'avez peut-être pas
mesurée.** Le signal continu `tanh(mr/sd)` est non nul sur **399/420 chevaux = 95,0 %**
**sans aucun centrage** (`SORTIES_centrage_lineaire.txt`, test 3). Donc :

> **Même sans centrage, 95 % des chevaux reçoivent un ajustement non nul.** La règle « ne pas
> attribuer d'aura à un déplacement mécanique » **exige donc le seuil**, pas seulement
> l'absence de centrage. **Le seuil n'est pas une option, c'est la condition de la règle.**

Et le seuil a lui-même une limite, mesurée : à `λ = 2,00 pt`, seuls **6,7 % des chevaux**
dépassent 0,5 pt ; à `λ ≤ 1,00`, **0,00 aura par course**. **Une aura qui ne se déclenche jamais
n'est pas une fonctionnalité.** Ce point doit être tranché lors du choix de λ.

---

# 2. `t₀` — les trois éléments qui manquent à votre liste

## 2.1 Ce qui est listé, et ce que j'y ajoute

Votre liste couvre l'horodatage, le classement, les scores bruts et affichés, les valeurs des
critères, les poids effectifs, les paramètres de contrôle, l'état des données. **Elle est
complète sur le contenu du pronostic.** Trois éléments manquent, et ils concernent la
**reproductibilité du calcul**, pas son résultat :

| Élément manquant | Pourquoi il est indispensable | Où il se trouve dans le code |
|---|---|---|
| **La discipline et le type de piste** | `poidsEffectifsPourDiscipline()` (`ia_memory_models.dart:634`) **change les poids effectifs selon la discipline**. Deux courses de même date peuvent avoir des poids différents. Sans ce champ, `C(t₀)` n'est pas reproductible. | `manifest.json` du corpus : champs `discipline`, `specialite`, `typePiste` |
| **Le nombre de partants** | `ratioNorme` dépend de `n` : **0,40 si n ≤ 6 ; 0,60 si n ≤ 12 ; 0,75 sinon** (`ia_pronostic_engine.dart:226-244`). Donc le **score affiché** de `t₀` n'est reproductible que si `n` est conservé. | `nParticipants` du manifeste, ou longueur de la liste des partants |
| **La présence de `ordreArrivee`** | Si le pronostic initial a été calculé **après** l'arrivée (cas d'un rattrapage), il est souillé. Le stocker sans ce drapeau rend la fuite indétectable. | champ `ordreArrivee` par participant |

**Le troisième point est le plus important et il est gratuit à corriger.** Le corpus a déjà
prouvé qu'un champ post-course (`incident`) a **0 arrivée sur 91 porteurs** alors que le champ
est renseigné — donc **l'ordre d'arrivée est un indicateur fiable de disponibilité temporelle**.
Conserver `ordreArrivee` au moment de `t₀` (et **vérifier qu'il est nul**) est la seule preuve
mécanique que le pronostic initial a bien été produit avant la course.

## 2.2 Le point qui me paraît le plus risqué : « poids effectifs utilisés »

**Vous écrivez « Conservation des paramètres IA utilisés lors du pronostic initial ». C'est la
bonne décision. Mais elle a une conséquence que je dois signaler :**

`poidsEffectifsPourDiscipline()` retourne des poids qui **dépendent de l'état d'apprentissage**
au moment de l'appel. Si `t` (instant du second pronostic) et `t₀` sont séparés par un
apprentissage — un résultat de course précédente intégré, une mise à jour ELO — alors :

```
C(t)  est calculé avec les poids APRÈS apprentissage
C(t₀) a été calculé avec les poids AVANT
C(t) − C(t₀)  contient donc l'effet de l'apprentissage, pas seulement l'actualisation PMU
```

**Ce serait une violation de la « séparation absolue des mécanismes d'apprentissage » (§13).**

**Vérification dans le code, et elle est rassurante :** `projeter()` (`ia_memory_models.dart:1012`)
impose Σ = 1 et `getPoids()` (`:1135`) lit l'état courant. **La conservation des poids effectifs
au moment de `t₀` est donc la seule protection contre ce mélange.** Elle fait déjà partie de
votre liste — mais je souligne qu'elle n'est **pas une commodité d'archivage : c'est le
dispositif qui garantit la séparation des apprentissages.**

**Recommandation :** enregistrer les poids effectifs **par critère, par cheval si la discipline
les module**, avec la version de la table (`defauts` vs poids appris) et l'horodatage de
l'apprentissage utilisé. Sinon, une mesure ultérieure attribuera à PMU ce qui revient à
l'apprentissage.

---

# 3. Les avis de l'entraîneur — votre décision est la bonne, et elle résout mon blocage

## 3.1 Ce que je n'avais pas su trancher

J'écrivais au §5.6 du rapport de confrontation : *« `NEUTRE` est-il une information ou une
absence ? Le corpus ne permet pas de le décider. Je ne tranche pas. »*

**Votre décision tranche, et elle est meilleure que les deux options que j'envisageais :**

| État | Signification | Effet numérique | Effet documentaire |
|---|---|---|---|
| `POSITIF` | information favorable | à déterminer | conservé |
| `NEGATIF` | information défavorable | à déterminer | conservé |
| `NEUTRE` | **information reçue, sans orientation** | **nul** | **conservé distinctement** |
| `None` | **information indisponible** | **nul** | **conservé distinctement** |

**Pourquoi cette décision est la bonne, et je ne l'aurais pas trouvée seul :** elle sépare
**l'effet numérique** (qui peut être nul dans les deux cas) de **l'état de connaissance** (qui
ne l'est pas). Un `NEUTRE` prouve que **la source a répondu** ; un `None` prouve qu'elle
**n'a pas répondu**. Ce sont deux **faits** différents sur la **disponibilité**, donc deux
entrées différentes pour `qₖ`.

**Conséquence concrète sur la formule, et elle est importante :**

```
à a_avis > 0 (si un jour validé) :
  POSITIF  -> q = 1, f = +1
  NEGATIF  -> q = 1, f = -1
  NEUTRE   -> q = 1, f =  0     ← LA DONNÉE EST DISPONIBLE, elle est neutre
  None     -> q = 0             ← LA DONNÉE EST ABSENTE
```

**Sans votre distinction, `NEUTRE` et `None` auraient tous deux donné `q = 0`**, et le
dénominateur de renormalisation aurait été faux : un cheval dont l'entraîneur s'est exprimé
« neutre » aurait été traité comme non renseigné. **La distinction change le dénominateur, donc
l'amplitude.** Je l'intègre.

## 3.2 Ce que cela change dans mes chiffres

Mes mesures précédentes traitaient `NEUTRE` comme `0,0` dans un signal centré — donc `q = 1`
implicitement. **C'était cohérent avec votre décision**, mais je ne l'avais pas justifié.
Je le justifie maintenant : **`NEUTRE` est une observation, pas une absence.**

Répartition rappelée : **237 None (52,4 %) / 180 NEUTRE (39,8 %) / 26 POSITIF (5,8 %) /
9 NEGATIF (2,0 %)**. Le `None` est **majoritaire** — donc `q = 0` sur plus de la moitié des
partants, ce qui rend la renormalisation **indispensable** et non cosmétique.

---

# 4. DATAHIPPIQUE — faisabilité confirmée, et une découverte

## 4.1 La réponse est OUI, et l'infrastructure existe déjà

**Je confirme la faisabilité. Mieux : elle est déjà en place.**

J'ai vérifié `lib/data/connaissances/_services/depot_pronostics_externes.dart` et
`lib/providers/pmu_provider.dart:576`. **Le code acquiert déjà les pronostics DATAHIPPIQUE et
les conserve.** Ce n'est pas un projet, c'est un existant.

| Élément | État mesuré |
|---|---|
| Acquisition | **`pmu_provider.dart:576`** appelle `DepotPronosticsExternes.instance.conserver(...)` à chaque pronostic récupéré |
| Auteur réel | **`DATAHIPPIQUE`** mesuré sur 4/4 courses (`depot_pronostics_externes.dart:58-60`) |
| Classement | conservé comme **`List<int>`** (`:349`) — **donc les pronostics partiels sont représentables nativement** |
| Preuve temporelle | **`acquisLe`** (notre horloge, non falsifiable) comparé à **`heureDepart`** ; valeur `acquisition_avant_depart` |
| Rejet de fuite | **`fuite_temporelle`** si acquis après le départ ; **`incoherence_horodatage`** si publication après acquisition |
| Déduplication | empreinte sur **(auteur, course, classement)** — **pas sur la source**, pour ne pas fabriquer d'indépendance |

**C'est une très bonne nouvelle, et je dois la signaler clairement : la collecte DATAHIPPIQUE
ne demande aucun développement.** Elle tourne déjà.

## 4.2 Ce qui manque, et ce n'est pas du développement

**Un seul maillon manque, et il est documentaire : il n'existe aucun chemin de LECTURE.**

Vérification : dans `depot_sqlite.dart`, les seules requêtes sur `pronostics` sont
**`SELECT COUNT(*)`** (lignes 1284, 1285, 1294). **Aucune lecture du champ `contenu`.**

```
pronostics (schéma, schema_sqlite.dart:363) :
  id, cle_course, date_course, contenu (JSON), empreinte, resultat_officiel,
  archive, cree_le, maj_le
```

Le JSON `contenu` porte déjà `classement`, `auteur`, `plateforme`, `acquisLe`,
`preuveTemporelle`, `utilisableAvantCourse`, `heureDepart`, `discipline`, `hippodrome`. **Tout
est stocké.** Il manque seulement de quoi **relire** — ce qui est un ajout, pas une
modification.

## 4.3 La transformation proposée — vérifiée, et un piège confirmé

`20_transformation_datahippique.py`, sortie `SORTIES_datahippique.txt` :

**Propriétés vérifiées de `Xᵢ(DH) = 1 − 2·(rᵢ − 1)/(n − 1)` :**

| Propriété | Vérifié |
|---|---|
| `r = 1` → `X = +1` exactement | **oui**, pour n = 2, 3, 5, 10, 16, 20 |
| `r = n` → `X = −1` exactement | **oui** |
| Linéaire et strictement décroissante en `r` | **oui** |
| `n` impair, `r = (n+1)/2` → `X = 0` exactement | **oui** (n = 3, 5, 11) |
| `X ∈ [−1, +1]` donc `\|fₖ\| ≤ 1` **et (C2) restent démontrés** | **oui** |

**Le piège que vous signalez est réel, et je le chiffre :**

| Traitement d'un pronostic partiel (5 classés / 16 partants) | Résultat | Statut |
|---|---|---|
| **(A)** assimiler l'absent au dernier | `X = −1,0000` pour 11 chevaux | **INTERDIT** — affirme une information que la source n'a jamais donnée |
| **(B)** renormaliser sur `n = k` (classés) | le 5ᵉ sur 5 vaut `−1,0000`, **plus sévère** que le 5ᵉ sur 16 (`−0,4667`) | **biaisé** — sur-pondère le partiel |
| **(C)** garder `n` = **partants**, absents à `q = 0` | le 5ᵉ sur 16 vaut `+0,4667` ; les 11 autres sans valeur | **RETENU** |

**Point d'attention que j'ajoute :** `X` **dépend de `n`**. Un cheval 3ᵉ sur 5 vaut `0,0000` ;
3ᵉ sur 16 vaut `+0,7333`. **La valeur n'est donc pas comparable entre courses de tailles
différentes** — ce qui est correct (être 3ᵉ sur 5 est médiocre, être 3ᵉ sur 16 est bon), mais
**doit être déclaré** et non découvert à l'usage.

**Une conséquence à assumer :** un pronostic **complet** sature la borne `±1` à chaque course ;
un pronostic **partiel** ne l'atteint que sur les premiers rangs. **À `a_k` fixé, un complet
pèsera donc plus qu'un partiel.** C'est défendable (« classer tout le monde » est plus riche
que « classer 5 »), mais ce doit être un **choix explicite**, pas un effet de bord.

**Je ne fixe aucun coefficient et je n'écarte pas DATAHIPPIQUE.** La transformation est
**arithmétiquement valide** et **compatible avec (C2)**. Son `a_k` reste **NON MESURABLE** :
le corpus ne contient aucun pronostic, et **même en production, aucun chemin de lecture
n'existe encore**.

---

# 5. Séparation entre ajustements individuels et normalisation collective — confirmée

**Je confirme la faisabilité de cette séparation, et je l'ai vérifiée dans le code.** Les deux
mécanismes opèrent à des **étages différents** et n'ont **aucun point de contact**.

| Étage | Mécanisme | Où | Ce qu'il fait |
|---|---|---|---|
| **1. Score brut** | `_calculerScoreBrutEtCriteres` (`ia_pronostic_engine.dart:249`) | avant normalisation | somme pondérée des 19 critères, **par cheval, indépendamment des autres** |
| **2. Ajustement externe** | **`λ·Eᵢ(t)`** — notre apport | **sur les scores bruts**, étage 1 | **par cheval**, `Eᵢ` ne dépend que du cheval `i` |
| **3. Normalisation** | `_normaliserScores` (`:226-244`) | après | **collective**, dépend de `min`, `max`, `range` et `n` |
| **4. Affichage** | scores affichés, labels, auras | après | projection |

**Trois arguments de faisabilité :**

1. **L'étage 2 est indépendant de l'étage 3.** `λ·Eᵢ` est calculé **avant** `_normaliserScores`
   et **ne lit ni `min`, ni `max`, ni `range`**. Il ne peut donc pas en dépendre.
2. **L'étage 3 n'est pas modifié.** On lui donne une entrée différente (scores bruts ajustés)
   sans toucher à son code. **La normalisation reste exactement ce qu'elle est** — conforme à
   la protection absolue.
3. **La démonstration du §5.5 (rapport de confrontation) reste valable** : l'effet d'un écart
   brut `δ` sur l'écart affiché est `δ·φ` avec `φ = ρ·100/range + (1−ρ)`. **C'est une
   projection, pas une interaction.** `E` est déterminé avant, `φ` s'applique après.

**Ce que la séparation garantit, et ce qu'elle ne garantit pas :**

| Garantie | Statut |
|---|---|
| `Eᵢ` est calculable sans connaître les autres chevaux | **oui** — c'est une propriété de la formule renormalisée |
| `_normaliserScores` n'est pas modifié | **oui** — aucun changement de code |
| L'aura se décide sur `Δᵢ` (propre), pas sur `Δrᵢ` (rang) | **oui** — règle R3 déjà validée |
| **Un ajustement propre nul ne donnera jamais d'aura** | **oui, à condition d'un seuil** — sinon 95 % des chevaux sont non nuls (§1.3) |
| **L'ordre du classement brut est préservé par le centrage** | **oui** — vérifié, 102 = 102 |

**Une limite que je dois signaler :** l'étage 3 étant **collectif**, un ajustement propre
positif peut **dégrader le rang** si d'autres chevaux sont ajustés davantage. **C'est exactement
le cas que le §5 du brief décrit** (« déplacement mécanique des autres chevaux »). La règle R4
déjà validée le traite : **pas d'aura, mais mention explicite du désaccord dans la fenêtre**.
**Je confirme que cette règle est la bonne, et je n'en propose pas d'autre.**

---

# 6. Méthode de constitution du futur corpus

## 6.1 Les quatre pronostics à conserver par course

Conformément à votre §9, et en m'appuyant sur l'existant mesuré :

| # | Objet | Source | Statut de l'existant |
|---|---|---|---|
| **1** | **Pronostic IA initial figé** | calculé à `t₀` | **n'existe pas** — vérifié : `insererPronostic` a **un seul appelant** (`depot_pronostics_externes.dart:385`), et c'est le pronostic **externe**. Aucune écriture du pronostic IA. |
| **2** | **Analyse IA de contrôle actualisée** | recalcul à `t` | **existe** (`_calculerScoreBrutEtCriteres`, `:249`) |
| **3** | **Pronostic expérimental avec externes** | `C(t) + λ·E(t)` | **existe dans les scripts**, pas dans `lib/` |
| **4** | **Arrivée officielle** | `ordreArrivee` | **existe** dans le corpus (44/44) |

**Le point 1 est le verrou.** Tant que `Cᵢ(t₀)` n'est pas escrit, **le pronostic initial ne
peut pas être comparé** — et donc **aucune des trois mesures demandées à votre §9 n'est
calculable** : ni l'amélioration par actualisation, ni celle par externes, ni la globale.

## 6.2 Ce qu'il faut enregistrer, et pourquoi chaque champ

| Champ | Pourquoi il est strictement nécessaire |
|---|---|
| `horodatage_t0` | sans lui, aucune fenêtre T−10 n'est vérifiable |
| `ordreArrivee` **au moment de `t₀`** (= `null` attendu) | **preuve mécanique** de non-fuite ; le corpus a montré que c'est un indicateur fiable |
| `discipline`, `specialite`, `typePiste` | `poidsEffectifsPourDiscipline()` en dépend |
| `nParticipants` | `ratioNorme` en dépend (0,40 / 0,60 / 0,75) |
| **19 scores de critères bruts**, par cheval | permet de recalculer `C(t₀)` **et** de mesurer la redondance par critère |
| **19 poids effectifs**, par cheval | **protection contre le mélange avec l'apprentissage** (§2.2) |
| version de la table de poids + horodatage de l'apprentissage | idem |
| scores affichés + rangs | pour vérifier la projection, **pas** pour le calcul |
| état de chaque champ externe + `q` | pour distinguer « absent » de « neutre » |

## 6.3 Les trois mesures séparées, et comment elles se séparent

C'est le cœur de votre §9, et il est **arithmétiquement réalisable** :

```
M1 — amélioration par ACTUALISATION seule :
     comparer  (2) = C(t)   à   (1) = C(t₀)
     ⇒ mesure l'effet du simple rafraîchissement des 19 critères

M2 — amélioration par INFORMATIONS EXTERNES :
     comparer  (3) = C(t) + λ·E(t)   à   (2) = C(t)
     ⇒ mesure l'effet de λ·E, à actualisation constante

M3 — amélioration GLOBALE :
     comparer  (3) à (1)
     ⇒ M3 = M1 + M2 + (terme d'interaction)
```

**Le terme d'interaction n'est pas nul en général** : `E(t)` est évalué sur les données
actualisées, donc `M3 ≠ M1 + M2` exactement. **Il faut le calculer, pas le supposer nul.** C'est
précisément parce que les quatre pronostics sont conservés qu'on peut l'isoler.

## 6.4 Sur les 63 à 174 courses — j'accepte votre correction

**Vous écrivez : « Ce nombre ne doit pas devenir un seuil automatique de validation. » Je suis
d'accord, et je précise ma propre position.**

| Ce que mon calcul dit | Ce qu'il ne dit pas |
|---|---|
| Pour détecter un effet avec une puissance de 0,80, à un taux de discordance de 0,50/course, il faut 63 à 174 courses | **il ne dit pas que 63 courses suffisent** : cela dépend du taux d'amélioration réel, qui est inconnu |
| Ces chiffres dépendent de π (taux d'amélioration parmi les discordants) **postulé** | **π n'est pas mesuré** — je l'ai fait varier de 0,65 à 0,75 sans base empirique |

**Ce sont donc des ordres de grandeur conditionnels, pas des seuils.** J'ajoute les critères de
**représentativité** que vous demandez, et qui manquaient à mon calcul :

| Critère | Pourquoi il compte | Situation actuelle |
|---|---|---|
| **Journées distinctes** | le leave-one-day-out à 4 plis est le minimum absolu | **4** — insuffisant |
| **Disciplines** | `poidsEffectifsPourDiscipline()` diffère ; un effet peut être spécifique au trot | **6 présentes**, mal réparties |
| **Hippodromes** | un effet corde est structurellement lié à l'hippodrome | **13**, non appariés |
| **Tailles de champ** | `ratioNorme` change de régime à n = 6 et n = 12 | **non contrôlé** |
| **Saisons** | terrain, forme, programmes | **5 jours de novembre** — **aucune couverture** |

**Le dernier point est le plus grave et je ne l'avais pas formulé : 5 jours de novembre 2026 ne
représentent aucune saison.** Le terrain d'hiver et le terrain d'été ne sollicitent pas les mêmes
critères. **Un corpus de 200 courses toutes en novembre resterait non représentatif.**

---

# 7. Formule mathématique consolidée

```
┌────────────────────────────────────────────────────────────────────────────┐
│                                                                            │
│   Sᵢ(t)  =  Cᵢ(t)  +  λ · Eᵢ(t)          [= Bᵢ + (Cᵢ(t) − Cᵢ(t₀)) + λ·Eᵢ]  │
│                                                                            │
│                      Σₖ aₖ · qₖ,ᵢ(t) · fₖ,ᵢ(t)                             │
│   Eᵢ(t)  =  ───────────────────────────────────    si Σₖ aₖ·qₖ,ᵢ(t) > 0    │
│                        Σₖ aₖ · qₖ,ᵢ(t)                                     │
│                                                                            │
│   Eᵢ(t)  =  0                                      si Σₖ aₖ·qₖ,ᵢ(t) = 0    │
│                                                                            │
└────────────────────────────────────────────────────────────────────────────┘
```

**Conventions, toutes démontrées ou nécessaires :**

| # | Convention | Statut |
|---|---|---|
| **C1** | `Σₖ aₖ = 1`, `aₖ ≥ 0` | **nécessaire** — résout l'identifiabilité `(aₖ → aₖ/κ, λ → λκ)` |
| **C2** | `\|E\| ≤ 1` | **démontré** — conséquence de `\|fₖ\| ≤ 1` et de la renormalisation, **aucune constante choisie** |
| **C3** | `λ` en **points de score brut** | **nécessaire** — sans unité, `λ = 1` n'a pas de sens |
| **β = 1** | évolution prise telle quelle | **décidé** |
| **Scores bruts** | avant `_normaliserScores` | **démontré** nécessaire (§5.5, `φ` dépend du champ) |

**Les grandeurs :**

| Symbole | Définition | Domaine | Statut |
|---|---|---|---|
| `Cᵢ(t)` | score brut du cheval `i` à `t`, moteur inchangé | ℝ | **existe** |
| `Cᵢ(t₀)` | score brut au pronostic initial | ℝ | **n'existe pas** — à enregistrer |
| `aₖ` | part d'influence du champ `k` | `[0,1]`, `Σ = 1` | **aucun démontré** |
| `qₖ,ᵢ` | disponibilité : `0` absent, `1` présent (dont `NEUTRE` = présent) | `{0,1}` | **mesurable** |
| `fₖ,ᵢ` | influence normalisée | `[−1,+1]` | **à spécifier** |
| `λ` | ajustement maximal | `≥ 0`, points bruts | **non démontré** — **λ = 0 provisoire** |

**Les quatre états de `q`, conformément à votre §3 et §6 :**

| Situation | `q` | `f` | Effet |
|---|---|---|---|
| information disponible et orientée | 1 | `± intensité` | **ajuste**, entre au dénominateur |
| information disponible et **neutre** (`avis = NEUTRE`) | **1** | **0** | **n'ajuste pas, mais compte au dénominateur** |
| information **absente** (`avis = None`) | **0** | — | **n'ajuste pas, ne compte pas** |
| information **non mesurable** (coefficient indéterminé) | **0** | — | idem, **et le champ reste dans la spécification** |

**La différence entre les deux dernières lignes est documentaire, pas numérique — et elle est
essentielle :** un champ `q = 0` parce qu'absent peut redevenir `q = 1` demain ; un champ
`q = 0` parce que **non mesurable** ne redeviendra `q = 1` qu'après validation de son `aₖ`.
**Les deux doivent être distingués dans les données enregistrées**, exactement comme vous
distinguez `NEUTRE` de `None`.

---

# 8. Liste définitive des éléments mathématiques VALIDÉS

| # | Élément | Fondement |
|---|---|---|
| 1 | `S = C(t) + λ·E(t)` — **forme additive**, `E` extérieur à `C` | **[DÉRIVÉ]** — `E` ne doit pas être fonction de `C`, sinon double comptage |
| 2 | `β = 1` | **[DÉCISION]** — supprime un degré de liberté redondant |
| 3 | `Bᵢ = Cᵢ(t₀)` | **[DÉCISION]** — la référence est le pronostic figé |
| 4 | Calcul sur **scores bruts** | **[DÉRIVÉ]** — `φ = ρ·100/range + (1−ρ)` dépend du champ |
| 5 | **Renormalisation** `E = Σaₖqₖfₖ / Σaₖqₖ` | **[DÉRIVÉ]** — supprime le biais de données manquantes |
| 6 | `E = 0` quand `Σaₖqₖ = 0` | **[DÉCISION]** — aucune information ⇒ aucun ajustement |
| 7 | `\|E\| ≤ 1` **par construction** | **[DÉRIVÉ]** — aucune constante arbitraire |
| 8 | `Σaₖ = 1, aₖ ≥ 0` (C1) | **[NÉCESSAIRE]** — identifiabilité |
| 9 | `λ` en points de score brut (C3) | **[NÉCESSAIRE]** — unité |
| 10 | **Identifiabilité** : seul `λ·aₖ` est identifiable | **[DÉRIVÉ]** — invariance sous `(aₖ/κ, λκ)` |
| 11 | **Échelle** : écart médian entre rangs adjacents = **0,4998 pt** | **[MESURÉ]** — 380 paires |
| 12 | **Conversion** ln(cote) → points : `0,08 × 28 = 2,24` | **[MESURÉ]** — `_scoreCote` |
| 13 | **Centrage linéaire neutre sur le classement** (102 = 102) | **[MESURÉ]** |
| 14 | **Attribution par seuil** `\|Δᵢ\| ≥ θ` (θ = 0,5 pt), pas « ≠ 0 » | **[MESURÉ]** — 95 % non nuls sans centrage |
| 15 | **Quatre états de `q`** dont `NEUTRE` (q=1, f=0) ≠ `None` (q=0) | **[DÉCISION]** |
| 16 | **DATAHIPPIQUE transformable** : `X = 1 − 2(r−1)/(n−1)`, `X ∈ [−1,+1]` | **[DÉRIVÉ]** — vérifié n = 2…20 |
| 17 | **Pronostic partiel** : `n` = partants, absents à `q = 0` — **jamais assimilés au dernier** | **[DÉRIVÉ + DÉCISION]** |
| 18 | **Exclusion définitive** des 3 champs post-course (`incident`, `commentaireApresCourse`, `combinaisonPmu`) | **[MESURÉ]** — 91 porteurs, 0 arrivée |
| 19 | **Séparation des étages** : brut → ajustement → normalisation → affichage | **[MESURÉ]** — aucun point de contact |
| 20 | **Trois mesures séparables** M1 (actualisation) / M2 (externes) / M3 (globale) | **[DÉRIVÉ]** — les 4 pronostics conservés le permettent |

---

# 9. Liste des coefficients RESTANT à déterminer

**Aucun `aₖ` n'est déterminé. `λ` n'est pas déterminé.**

| # | À déterminer | Domaine | Pourquoi non déterminé | Donnée requise |
|---|---|---|---|---|
| 1 | `λ` | `≥ 0` points | aucun `aₖ` valide ⇒ λ non identifiable | ≥ 63 courses, ≥ 15 journées |
| 2 | `a` déferrage antérieurs | `[0,1]` | 87 actifs / 420 (**20,7 %**) | ≥ 63 courses |
| 3 | `a` déferrage protégés | `[0,1]` | 42 actifs (10,0 %) | ≥ 63 courses |
| 4 | `a` œillères australiennes | `[0,1]` | 32 actifs (**7,6 %**) | ≥ 200 courses |
| 5 | `a` œillères classiques | `[0,1]` | 14 actifs (3,3 %) | ≥ 250 courses |
| 6 | `a` cheval inédit | `[0,1]` | 17 actifs (4,1 %) | ≥ 200 courses |
| 7 | `a` changement de driver | `[0,1]` | 9 actifs (**2,1 %**) | ≥ 300 courses |
| 8 | `a` avis entraîneur | `[0,1]` | 35 non neutres / 452 (**7,7 %**) | **≥ 400 courses** |
| 9 | `a` changement de poids | `[0,1]` | 5 actifs (1,2 %) | ≥ 400 courses |
| 10 | `a` supplément | `[0,1]` | **CONSTANTE** dans le corpus | corpus où il varie |
| 11 | `a` engagement | `[0,1]` | **CONSTANTE** dans le corpus | corpus où il varie |
| 12 | `a` `placeCorde` | `[0,1]` | **1 seule journée** (12/44 courses) | corde sur ≥ 15 journées |
| 13 | `a` DATAHIPPIQUE | `[0,1]` | **aucune donnée lisible** | chemin de lecture + collecte |
| 14 | `a` enjeux / masses | `[0,1]` | **absent du code ET du corpus** | nouveau flux |
| 15 | `a` combinaisons PMU | `[0,1]` | **partiellement post-course** | à instruire |
| 16 | `f` intensité de chaque champ | `[0,1]` | **non spécifiée** | décision de spécification |
| 17 | `θ` (seuil d'aura) | points | **0,5 pt hérité du moteur**, non réévalué | décision |
| 18 | `t₀` (formellement) | — | décidé fonctionnellement, **pas enregistré** | développement futur |

**Rappel de votre règle, que j'applique :** aucun de ces coefficients n'est mis à **zéro**. Ils
sont **NON MESURABLES**, et les champs **restent dans la spécification** avec `q = 0`.

---

# 10. Conditions de validation future

## 10.1 Par coefficient

Un `aₖ` est validé **quand les cinq conditions sont réunies**, et pas avant :

| # | Condition | Pourquoi |
|---|---|---|
| **V1** | **Signe postulé avant estimation** | sinon 15 tests multiples non corrigés |
| **V2** | **≥ 6 discordances unidirectionnelles** | en dessous, le McNemar exact **ne peut pas** être significatif (p = 1,0000 à 3 discordances) |
| **V3** | **Gain de LogLoss hors échantillon** sur **≥ 3 plis sur 4** | mesure la généralisation, pas l'ajustement |
| **V4** | **Représentativité vérifiée** : ≥ 15 journées, ≥ 3 disciplines, ≥ 2 saisons | sinon l'effet peut être un artefact de calendrier |
| **V5** | **Non-redondance** avec `C(t)` mesurée | sinon on attribue à PMU ce qui revient au moteur |

## 10.2 Par grandeur structurelle

| Grandeur | Condition |
|---|---|
| **`λ`** | V1–V5 sur **au moins un** `aₖ`, plus la stabilité de `λ` entre les plis (pas de saut d'un facteur 3) |
| **`f` (intensité)** | spécification écrite **avant** toute mesure, sinon V1 est violée |
| **`θ`** | vérifier qu'au `λ` retenu, le taux d'aura par course est **> 0 et plausible** (mesuré : 0,00 à λ ≤ 1,00) |
| **`t₀`** | enregistrement effectif + vérification que `ordreArrivee` est `null` au moment du calcul |

## 10.3 Le principe qui prime sur tous les seuils

> **Aucune activation automatique. Aucun apprentissage en production sans décision explicite.
> Les coefficients externes restent totalement indépendants des poids appris par le moteur IA.**

**Et une règle que j'ajoute, parce qu'elle protège la mesure elle-même :**

> **Un coefficient validé sur un corpus non représentatif n'est pas validé.** Les conditions
> V1–V5 peuvent toutes être satisfaites sur 200 courses de novembre ; **le résultat resterait
> non transposable.** La représentativité n'est pas une condition de confort, c'est une
> condition de validité.

---

# 11. Les deux anomalies documentaires de `zt_models.dart` — conservées

**Aucune modification. Ni barème, ni seuil, ni coefficient, ni logique.** Voici leur trace
précise, pour examen ultérieur.

## 11.1 Anomalie n°1 — commentaire d'en-tête contredit par le code (`:828-830`)

```
828:  // ★ v9.0 ── O. Divergence forme/cote (détection coup préparé) ───────
829:  // Si scoreForme élevé MAIS cote élevée → cheval sous-coté → bonus
830:  // Si scoreForme faible ET cote faible → faux favori → malus
```

**Contradiction :** le commentaire annonce **deux** malus possibles — « cote élevée » et « cote
faible » — ce qui est **logiquement incompatible** : une cote ne peut pas être à la fois élevée
et faible. Le commentaire décrit mal la règle réelle.

## 11.2 Anomalie n°2 — les bornes du commentaire ne correspondent pas aux seuils du code (`:846-849` contre `:850-855`)

**Commentaire :**
```
846:  // ratio > 2 : cote réelle très supérieure à ce qu'on attend → sous-coté → bonus fort
847:  // ratio 1.3-2 : légèrement sous-coté → petit bonus
848:  // ratio 0.7-1.3 : cohérent → neutre
849:  // ratio < 0.7 : sur-coté (faux favori) → malus
```

**Code :**
```
850:  if (ratio >= 2.5) return 90.0;
851:  if (ratio >= 2.0) return 80.0;
852:  if (ratio >= 1.5) return 68.0;
853:  (ratio >= 1.2) return 58.0;
854:  (ratio >= 0.8) return 50.0;
855:  (ratio >= 0.6) return 38.0;
     return 25.0;
```

**Les quatre bornes du commentaire (2 / 1,3 / 0,7) ne coïncident avec aucune des cinq bornes du
code (2,5 / 2,0 / 1,5 / 1,2 / 0,8 / 0,6).** Le commentaire décrit une **version antérieure**
(v9.0), le code porte **v9.90** (seuil abaissé 5,0 → 2,5, et alignement du `clamp`).

## 11.3 Statut de ces anomalies — et pourquoi elles ne sont pas fonctionnelles

| Question | Réponse mesurée |
|---|---|
| Le **barème** est-il affecté ? | **non** — les seuils exécutés sont `:850-855`, non les bornes commentées |
| Le **commentaire est-il exécuté** ? | **non** — ce sont des `//` |
| Y a-t-il une **contradiction interne du code** ? | **non** — les branches sont ordonnées et exhaustives |
| Le **résultat est-il déterministe** ? | **oui** — 7 sorties discrètes `{25, 38, 50, 58, 68, 80, 90}` |
| Cela **change-t-il** un pronostic ? | **non** — le code fait ce qu'il fait, indépendamment du commentaire |

**Ce sont donc des anomalies DOCUMENTAIRES, pas fonctionnelles.** Elles doivent être
**conservées, tracées, et examinées**, mais **elles n'affectent aucun calcul**. Je le consigne
ici pour qu'aucun futur lecteur ne les prenne pour des bugs de logique — et pour qu'aucun futur
développeur ne « corrige » le code pour le faire correspondre au commentaire, ce qui
**changerait le barème**.

**Avertissement explicite :** si quelqu'un aligne un jour le code sur le commentaire, les
sorties passeraient de `{25, 38, 50, 58, 68, 80, 90}` à un autre ensemble, et **le critère O
changerait de comportement**. C'est précisément ce que la protection absolue interdit.

---

# 12. Vos options 1, 2 et 3 — présentation intégrale

**Vous m'avez demandé de les détailler complètement. Les voici, sans les résumer.**

## 12.1 Option 1 — λ = 0 strict, sans collecte organisée

| Aspect | Contenu |
|---|---|
| **Fonctionnement** | `λ = 0` ⇒ `S = C(t)` affiché. Aucun champ externe n'entre dans le calcul. Les données externes ne sont **pas** organisées pour une mesure future. |
| **Avantages** | Simplicité maximale. **Aucun risque de dégradation imputable à `E`.** Aucun développement. Aucune ambiguïté sur ce qui est affiché. |
| **Inconvénients** | **Le chantier n'avance pas.** Aucune donnée future ne sera collectée : dans un an, on sera au même point. Les informations externes sont **définitivement** hors périmètre de mesure, faute d'historique. |
| **Conséquence sur la formule** | `E` reste **défini mais jamais évalué**. La structure est validée, **le paramètre est figé par défaut, non par mesure**. `λ = 0` devient un **choix esthétique** et non un résultat. |
| **Compatibilité avec les 2 niveaux** | **Incompatible avec le Niveau 2.** Sans historisation, la condition d'entrée du Niveau 2 (« lorsque les données disponibles le permettront ») **ne se réalisera jamais**. Le Niveau 2 devient **inatteignable par construction**. |
| **Impact sur l'objectif final** | **Échec de l'objectif.** Le chantier 56 visait à exploiter les informations PMU ; l'option 1 y renonce, et renonce aussi à se donner les moyens d'y revenir. |

## 12.2 Option 2 — λ = 0 affiché, collecte active et mesure en coulisse

| Aspect | Contenu |
|---|---|
| **Fonctionnement** | `λ = 0` **pour ce qui est affiché** ⇒ `S = C(t)`. **En parallèle** : enregistrement de `Cᵢ(t₀)` et de ses dépendances (§6.2), collecte des champs externes, calcul de `E` **à titre expérimental**, et comparaison hors ligne avec l'arrivée. **Aucune influence sur le pronostic publié.** |
| **Avantages** | **Aucun risque affiché.** Le corpus futur se **constitue**. Toutes les conditions V1–V5 deviennent **atteignables**. Le Niveau 2 reste **possible**. La mesure est **préparée sans être imposée**. |
| **Inconvénients** | Exige un **développement** (enregistrement de `C(t₀)`, chemin de lecture des pronostics externes, historisation). **Mais aucun de ces développements ne touche le moteur IA** : ce sont des écritures, pas des calculs. **Délai** avant toute conclusion : plusieurs mois de collecte. |
| **Conséquence sur la formule** | La formule est **entièrement exercée** (les 4 pronostics sont calculés), mais **seul `S = C(t)` est publié**. `λ = 0` devient **une décision provisoire documentée**, pas un abandon. |
| **Compatibilité avec les 2 niveaux** | **C'est exactement le Niveau 1**, et il **rend le Niveau 2 atteignable**. Les deux niveaux de votre §8 sont sa description. |
| **Impact sur l'objectif final** | **Préserve l'objectif.** Le chantier 56 reste ouvert, avec une date de péremption fixée par les données, non par une décision arbitraire. |

## 12.3 Option 3 — λ > 0 sur un périmètre restreint, assumé

| Aspect | Contenu |
|---|---|
| **Fonctionnement** | `λ > 0` appliqué à **un seul** champ (par ex. le déferrage), avec un `λ` dérivé de la seule mesure stable disponible. |
| **Avantages** | **Le pronostic PMU se distingue** de l'analyse IA de contrôle. L'objectif « apport externe » est **visible** dès aujourd'hui. |
| **Inconvénients** | **Aucun `aₖ` n'est validé** — le seul `λ` stable mesuré (`A_mouvement` ≈ 1,00) porte sur `mouvement_log`, qui est **une actualisation de la cote, déjà dans `C`**. Il n'existe donc **aucun candidat**. Les 15 autres champs ont des `λ` instables ou non significatifs. **F_combine gagne mais réordonne 72 % du peloton.** |
| **Conséquence sur la formule** | **`λ > 0` sans `aₖ` validé est un coefficient arbitraire** — exactement ce que votre §7 refuse. La formule serait **appliquée** mais **non validée** : on confondrait « avoir une formule » avec « avoir une preuve ». |
| **Compatibilité avec les 2 niveaux** | **Contredit le Niveau 1** (« λ provisoirement fixé à 0, aucun coefficient activé automatiquement »). Peut se concevoir comme un **Niveau 1.5 expérimental**, mais alors **il ne doit pas être publié** — donc il rejoint l'option 2. |
| **Impact sur l'objectif final** | **Risque l'illusion d'avancement.** L'objectif paraît atteint (deux pronostics diffèrent), mais **sans base mesurée**. En cas de dégradation, on ne saurait pas si elle vient de `λ` ou du champ. **C'est le scénario que vos §7 et §13 cherchent à éviter.** |

## 12.4 Tableau comparatif

| Critère | **Option 1** | **Option 2** | **Option 3** |
|---|---|---|---|
| Risque affiché | **nul** | **nul** | **non mesuré** |
| Le pronostic PMU diffère de l'IA | non | non | **oui** |
| Objectif du chantier atteint | **non** | **préparé** | **apparemment, sans preuve** |
| Niveau 2 atteignable | **non** | **oui** | non (contourné) |
| Développement requis | **aucun** | écritures seulement, **moteur intouché** | affichage + `aₖ` arbitraire |
| Compatible avec §7 (refus de l'arbitraire) | oui | **oui** | **non** |
| Compatible avec §8 (deux niveaux) | **non** | **oui** (c'est le Niveau 1) | non |
| Respecte la protection absolue | oui | **oui** | oui, mais **expose** |

## 12.5 Ma recommandation, et sa raison

**Je recommande l'option 2.** Deux raisons, et une seule est technique :

1. **Technique :** c'est la **seule** qui rende le Niveau 2 atteignable. Les options 1 et 3
   laissent le chantier dans un état **définitif** : l'une par renoncement, l'autre par
   illusion.
2. **De méthode :** l'option 2 est la seule où **le temps travaille pour nous**. Chaque course
   disputée ajoute au corpus ; dans l'option 1, chaque course disputée est **une occasion perdue
   et non récupérable**. **Une donnée non collectée aujourd'hui ne sera jamais disponible.**

**Et une raison que je dois dire clairement :** l'option 2 est aussi la seule qui **respecte ce
que vous avez écrit au §7** — vous refusez λ = 0 comme solution définitive **parce qu'il ne
constitue pas l'aboutissement de l'objectif**. L'option 2 est le seul chemin qui **mène** à cet
aboutissement ; les deux autres s'arrêtent, l'une avant, l'autre à côté.

---

# 13. Mon avis sur le fonctionnement en deux niveaux

**Il est cohérent, et il résout la difficulté centrale du dossier.**

## 13.1 Ce qu'il résout

| Difficulté | Comment les deux niveaux la traitent |
|---|---|
| Il faut décider **avant** d'avoir les données | **Niveau 1** décide de la **structure**, pas des valeurs |
| Il ne faut **pas** inventer de coefficients | **Niveau 1** : aucun coefficient activé |
| Il ne faut **pas** renoncer à l'objectif | **Niveau 2** existe et est atteignable |
| Il faut **pouvoir mesurer un jour** | **Niveau 1** historise ; c'est sa fonction principale |
| Il faut **pouvoir refuser** un résultat | **Niveau 2** exige une **validation explicite** |

## 13.2 Le point qui demande une précision

**« Évaluation expérimentale des informations externes sans influence sur le pronostic
publié » (Niveau 1) — je valide, et je précise ce qu'« expérimental » doit signifier :**

| Exigence | Motif |
|---|---|
| Le résultat expérimental **ne doit apparaître nulle part** dans l'interface publiée | sinon il influence la lecture même sans changer le classement |
| Il doit être **calculé après** la publication du pronostic, ou **dans un espace isolé** | sinon un bug de plume peut fuiter dans l'affichage |
| Il doit être **étiqueté expérimental** et **daté** | sinon il sera confondu avec un résultat officiel dans six mois |
| Il doit **conserver `λ` et `aₖ` utilisés** | sinon la mesure n'est pas reproductible |

**Et une exigence que j'ajoute :** l'évaluation expérimentale doit être calculée **avec les
mêmes poids effectifs que `t₀`**, sinon la comparaison entre le pronostic initial et
l'expérimental contient l'effet de l'apprentissage — c'est le risque du §2.2, et il s'applique
aussi ici.

## 13.3 Ce que le Niveau 2 doit contenir, et qui manque à sa formulation

Votre liste est complète sur les **mesures** (importance individuelle, relative, globale,
redondances, interactions, coefficients, λ, comparaison). **Elle manque une étape : la
décision de représentativité.**

> **Avant d'activer quoi que ce soit, il faudra vérifier que le corpus est représentatif**
> (§6.4). Un `aₖ` validé sur 200 courses de novembre n'autorise pas une activation en juin.

**Je propose d'ajouter cette étape explicite au Niveau 2, entre « Comparer les résultats » et
« Soumettre à validation » :**

```
Niveau 2, étape 6-bis — CONTRÔLE DE REPRÉSENTATIVITÉ
  Vérifier la couverture : journées, disciplines, hippodromes, tailles de champ, saisons.
  Si la couverture est insuffisante, la mesure reste valide POUR LE CORPUS OBSERVÉ
  et ne peut pas être généralisée.
  ⇒ l'activation est refusée, même si V1–V5 sont satisfaites.
```

---

# 14. Ce qui a changé dans les documents existants

| Document | Modification | Raison |
|---|---|---|
| `docs/ETUDE_FINALE_E_ET_LAMBDA_CHANTIER56.md` | **§6.5 réécrit** + 4 corrections ponctuelles | Le centrage est **neutre sur le classement** ; ma proscription était trop forte. Remplacée par la **règle du seuil** |
| `docs/RAPPORT_CONFRONTATION_CHANTIER56.md` | **Non modifié** dans ce segment | Les corrections demandées l'ont été au segment précédent |
| `docs/PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md` | **Non modifié** | Aucune décision nouvelle ne le contredit |

**Nouveau document :** `docs/CLOTURE_PHASE_MATHEMATIQUE_CHANTIER56.md` (le présent document).

**Nouveaux scripts (5) :**

| Script | Objet | Sortie |
|---|---|---|
| `18_centrage_et_classement.py` | rangs changés avec/sans centrage | `SORTIES_centrage_classement.txt` |
| `19_centrage_lineaire_est_neutre.py` | **preuve** que le centrage linéaire est neutre | `SORTIES_centrage_lineaire.txt` |
| `20_transformation_datahippique.py` | transformation `X(DH)` et piège du partiel | `SORTIES_datahippique.txt` |
| `21_facteur_amplification.py` | dérivation de `φ = ρ·100/range + (1−ρ)` et domaines de validité | `SORTIES_facteur_amplification.txt` |
| `22_puissance_statistique.py` | puissance, p exacts, courses nécessaires | `SORTIES_puissance.txt` |

**Total archivé : 22 scripts, 22 sorties** (dont les originaux ChatGPT, non modifiés). Le dossier
`chantier56_confrontation/` contient **45 fichiers** — vérifié par `ls | wc -l`.

**Vérification :** aucun script laissé dans `/tmp` pour cette étude — `md5sum` identique entre
`/tmp/ampl.py` et `21_facteur_amplification.py` (`0540100b…`), entre `/tmp/puissance.py` et
`22_puissance_statistique.py` (`a97cf5f6…`).

**État du dépôt :** branche `main`, HEAD `ff76f3d`. `git status --porcelain -- lib/ test/`
**vide**. Aucun push.

---

# 15. Conclusion

## 15.1 Ce que cette phase mathématique établit

**Vingt éléments mathématiques sont validés** (§8), dont les plus importants :

- La **forme** `S = C + λ·E` et la **renormalisation** qui supprime le biais de données
  manquantes.
- La **borne** `|E| ≤ 1` **démontrée**, pas choisie.
- L'**identifiabilité** résolue par convention, avec `λ` en points.
- L'**échelle de référence** : 0,4998 pt entre deux rangs adjacents.
- La **neutralité du centrage** sur le classement, et la **règle du seuil** pour l'attribution.
- La **transformation DATAHIPPIQUE** valide et bornée, avec le piège du partiel identifié.
- La **séparation des quatre étages**, vérifiée sans point de contact.

## 15.2 Ce que cette phase n'établit pas

**Aucun `aₖ`. Pas `λ`.** Dix-huit coefficients restent à déterminer (§9), et **aucun n'est
déclaré nul**. Le corpus de 40 courses sur 4 journées de novembre ne permet **aucune** mesure
d'effet, et je l'ai chiffré plutôt que de l'affirmer.

## 15.3 Ce que je retire de mes propres travaux

| Affirmation retirée | Correction |
|---|---|
| « Le centrage est proscrit » | **neutre sur le classement** (102 = 102) ; proscrit seulement pour l'attribution → **règle du seuil** |
| « Le centrage est la cause des 100 % » | **faux** : `tanh` non centré est déjà non nul sur **95,0 %** |
| Mes p de McNemar | **étaient doublés** — corrigés |
| Ma formule `C + λ[C−C₀]` | **fausse** — le correctif retenu est le bon |
| « Neutre par construction » | garantit l'absence d'ajout de `E`, **pas** la non-dégradation vs le pronostic initial |

## 15.4 Le point qui reste ouvert, et qui n'est pas mathématique

**Le verrou du chantier 56 n'est pas une formule : c'est une écriture.**

`Cᵢ(t₀)` **n'est pas enregistré**. Tant qu'il ne l'est pas, les trois mesures de votre §9 —
actualisation, externes, globale — **ne sont pas calculables**, et le Niveau 2 reste une
intention.

**Ce n'est pas un développement de la formule. C'est la condition de sa mesure.** Et c'est le
seul point sur lequel je demande une décision **avant** la clôture : **sans lui, les options 1 et
3 sont indistinguables dans leurs conséquences à long terme.**

## 15.5 Recommandation finale

**Option 2**, avec trois priorités, dans cet ordre :

1. **Enregistrer `Cᵢ(t₀)`** et ses dépendances (§6.2) — **prérequis absolu**, sans lui rien
   n'est mesurable.
2. **Ajouter le chemin de lecture** des pronostics externes — **un seul maillon manque**, la
   collecte DATAHIPPIQUE tourne déjà.
3. **Ne rien activer** jusqu'à ce que V1–V5 **et** le contrôle de représentativité soient
   satisfaits, sur **plusieurs saisons**.

---

**Aucun développement fonctionnel. Aucune migration SQLite. Aucune intégration de formule.
Aucune modification du moteur IA. Aucun apprentissage. Aucun push GitHub. Tous les documents,
scripts et sorties sont conservés.**

**La phase mathématique théorique du chantier 56 est close sur ces bases. J'attends votre
validation définitive.**

---

# 16. AVENANT DE CLÔTURE — VALIDATION DÉFINITIVE ET CONSOLIDATION

**Date :** 2026-12-03
**Nature :** enregistrement de votre validation. **Aucune décision antérieure n'est rouverte.**
**Portée :** ce qui précède au §1–§15 demeure intégralement en vigueur. Le présent avenant
**enregistre** vos décisions et **rectifie** deux énoncés factuels devenus inexacts.

## 16.1 Décisions officiellement enregistrées

| # | Décision | Statut enregistré |
|---|---|---|
| 1 | Structure `Sᵢ(t) = Bᵢ + [Cᵢ(t) − Cᵢ(t₀)] + λ·Eᵢ(t)` | **RETENUE DÉFINITIVEMENT** |
| 2 | `Bᵢ = Cᵢ(t₀)` | **RETENU** |
| 3 | `β = 1` | **DÉFINITIF** |
| 4 | `λ = 0` | **PROVISOIRE** |
| 5 | **Option 2** retenue officiellement | **VALIDÉE** |
| 6 | Calcul sur scores **bruts**, avant normalisation | **RETENU** |
| 7 | Paramètres IA **identiques** entre les deux calculs de contrôle | **RETENU** |
| 8 | Aucune amplification, aucune double comptabilisation | **RETENU** |
| 9 | Séparation absolue actualisation / apport externe | **RETENUE** |

**La structure mathématique est validée. La performance prédictive d'une future activation
externe n'est PAS validée.**

## 16.2 Statut des 18 coefficients — précision capitale

Les 18 coefficients restant à déterminer (§9) sont conservés comme **NON DÉMONTRÉS**.

> **Ils ne sont pas « définitivement nuls ». Ils sont « non démontrés ».**

`[DÉRIVÉ]` La distinction est opérante et non rhétorique : `λ = 0` neutralise leur **effet**, il ne
prononce pas leur **valeur**. Un coefficient non démontré peut être non nul, et le rester tant
qu'aucune mesure ne l'établit. Aucune conclusion de nullité ne doit être tirée de la neutralisation
provisoire.

## 16.3 Deux niveaux de fonctionnement

**Niveau 1** — retenu, actif : pronostic IA initial figé ; pronostic IA + PMU indépendant ;
actualisation différentielle ; collecte des informations externes ; historisation ; constitution du
corpus ; évaluation expérimentale indépendante ; `λ = 0` ; **aucun impact des coefficients non
validés sur le pronostic publié**.

**Niveau 2** — non activé : après corpus suffisant, étude de l'importance **individuelle**, puis
**relative**, puis **globale** ; détermination des coefficients externes ; détermination de λ ;
comparaison statistique des trois références ; **validation explicite de l'utilisateur avant toute
activation**.

> **Aucune activation automatique. Aucun apprentissage automatique supplémentaire sans
> autorisation explicite.**

## 16.4 Conservation à t₀ — les trois compléments intégrés

Vos trois compléments sont **intégrés** à la liste précédemment définie : **discipline**, **nombre
de partants**, **état de `ordreArrivee`**.

Deux obligations en découlent, toutes deux contraignantes :

1. **La conservation des poids effectifs et des paramètres nécessaires à la reproduction du calcul
   est OBLIGATOIRE.**
2. **Un apprentissage intervenant entre t₀ et t ne doit JAMAIS influencer le différentiel de la
   course étudiée.** Le calcul de contrôle utilise les paramètres de référence conservés à t₀,
   **sans empêcher le fonctionnement normal de l'apprentissage**.

### Avertissement retenu : `ordreArrivee = null` est nécessaire mais NON SUFFISANT

> **`ordreArrivee = null` constitue un contrôle nécessaire, mais ne suffit pas à démontrer
> l'absence de toute fuite temporelle. Il faut également vérifier la disponibilité temporelle de
> TOUTES les autres données utilisées.**

`[DÉRIVÉ]` Conséquence directe, désormais contraignante : **chaque donnée entrant dans le calcul
doit porter sa propre preuve de disponibilité temporelle**, et pas seulement l'arrivée. Ce point est
porté par l'étape 3 du plan technique (filtre `disponibleAvantT10`).

## 16.5 Centrage validé — seuil θ NON validé

La correction concernant le centrage (§6.5 de l'étude finale) est **validée**.

> **L'introduction du seuil θ n'est PAS validée.**
> **Un ajustement non nul ne signifie PAS qu'une aura doit être affichée.**
> **Un éventuel seuil supplémentaire devra être justifié et soumis à validation.**
> **Ne pas modifier les seuils existants de l'IA.**

Les règles déjà validées demeurent seules applicables : ajustement propre au cheval ; changement
réel de rang ; concordance entre le sens de l'ajustement et celui du changement de rang ; attribution
directe démontrable ; **absence d'aura pour un déplacement uniquement mécanique**.

## 16.6 DATAHIPPIQUE — décisions enregistrées

- **Conservation dans le périmètre des informations externes : VALIDÉE.**
- **Réutiliser l'infrastructure de collecte existante. Ne PAS créer une deuxième collecte
  redondante.**
- Les **pronostics partiels** doivent être correctement représentés.
- Un cheval **absent** d'un pronostic partiel ne reçoit **aucune pénalisation artificielle**.
- La **disponibilité** et la **qualité** de l'information sont conservées **indépendamment** de sa
  future influence mathématique.
- La preuve de disponibilité avant départ doit **également** permettre de vérifier la disponibilité
  **avant T−10**.
- L'exploitation future de DATAHIPPIQUE reste **soumise à une validation empirique** de son
  influence.

## 16.7 Risques résiduels de λ = 0 — non couverts

`λ = 0` neutralise l'influence externe non démontrée. **Il ne garantit :**

- ni une amélioration par rapport au pronostic IA initial ;
- ni l'absence de régression fonctionnelle ;
- ni l'absence de problème de stockage ;
- ni l'absence de problème de performance.

> **Les contrôles correspondants restent OBLIGATOIRES lors des futures phases de développement.**

Portés par les **étapes 10 et 11** du plan technique.

## 16.8 Conservation documentaire — engagement tenu

`[MESURÉ]` `ls docs/etudes/chantier56_confrontation/ | wc -l` = **45** : **22 scripts**, **22
sorties**, **1 fichier de lecture**.

Sont conservés **intégralement et sans exception** : l'étude Genspark, l'étude ChatGPT (originaux
`01_`/`02_` non modifiés), le rapport de confrontation, l'étude finale E/λ, les 20 éléments
mathématiques validés, les 18 coefficients, les 22 scripts, les 22 sorties, les 45 fichiers
archivés, les limites statistiques, les erreurs identifiées et leurs corrections, les anomalies
documentaires du critère O.

**Aucune étude antérieure n'est supprimée. L'inventaire n'est pas refait. Les calculs déjà réalisés
ne sont pas recommencés.**

## 16.9 Rectifications factuelles — deux énoncés périmés

Ces rectifications sont **documentaires**. Elles ne modifient aucune décision et n'invalident aucun
calcul antérieur ; elles corrigent deux états du code lus dans une session antérieure.

### Rectification 1 — le chemin de lecture des pronostics externes EXISTE

`[CORRIGÉ]` L'énoncé « aucun chemin de lecture n'existe pour `pronostics.contenu` » (§14, §15.4,
§15.5 point 2) est **périmé**.

| Élément | Référence mesurée |
|---|---|
| Interface | `lib/data/connaissances/_core/depot.dart:532` — `chargerPronosticsParDate` |
| Implémentation | `lib/data/connaissances/_adapters/depot_sqlite.dart:1264` |
| Service | `lib/data/connaissances/_services/depot_pronostics_externes.dart:405` — `pourCourse()` |
| Tests | `test/audit/identite_pronostics_pmu_chemin_reel_test.dart:270`, `:407` |

`[MESURÉ]` Le commentaire `depot.dart:524-531` qualifie lui-même ce défaut de « **DÉFAUT
COMBLÉ** ».

`[DÉRIVÉ]` **Conséquence : la priorité n° 2 du §15.5 est déjà satisfaite.** Le maillon manquant
n'est plus la lecture ; c'est la **conservation des paramètres de t₀** (§II.4 et §II.8 du plan
technique). La priorité n° 1 demeure entièrement valide.

### Rectification 2 — l'information temporelle de T−10 est DÉJÀ persistée

`[MESURÉ]` Le contenu JSON (`depot_pronostics_externes.dart:336-365`) porte déjà `acquisLe`,
`heureDepart`, `preuveTemporelle` et `utilisableAvantCourse`.

`[DÉRIVÉ]` La vérification « disponible avant T−10 » se calcule par `acquisLe − heureDepart ≥ 10
min`, **sans aucune collecte supplémentaire**. L'exigence « ne pas créer de deuxième collecte » est
donc satisfaite **par construction**.

## 16.10 État de clôture

**La phase de recherche mathématique théorique du chantier 56 est CLOSE.**

**Le plan technique de réalisation est soumis séparément :**
`docs/PLAN_TECHNIQUE_REALISATION_CHANTIER56.md`.

**Aucun développement fonctionnel. Aucune migration SQLite. Aucune intégration de formule. Aucune
modification de `lib/` ou `test/`. Une seule branche : `main`. Aucun push GitHub.**

**J'attends votre validation du jalon avant d'engager la première étape de développement.**

---

# 17. AVENANT 2 — VALIDATION DU BILAN ET ARBITRAGES Q1–Q5

**Date :** 2026-12-03 (second avenant)
**Nature :** enregistrement de votre validation du bilan mathématique **et** de vos cinq arbitrages.
**Portée :** §1–§17 valent conjointement. Aucune étude mathématique n'est rouverte. Aucun calcul n'est refait.

## 17.1 Clôture mathématique — validée définitivement

> **La phase de recherche mathématique théorique du chantier 56 est VALIDÉE DÉFINITIVEMENT.**

Les 14 décisions du §16.1 sont acquises. **Aucune étude, aucun inventaire, aucun calcul n'est repris.**

## 17.2 Corrections que j'ai dû apporter à mes propres énoncés

Trois erreurs de ma part, rectifiées. Elles sont consignées ici parce qu'elles sont **documents du chantier**, et qu'une erreur corrigée doit rester traçable.

### Correction A — Inversion de signe sur la condition T−10

`[CORRIGÉ]` J'avais écrit `acquisLe − heureDepart ≥ 10 min`.

**Formulation correcte, seule retenue :**

```
heureDepart − acquisLe ≥ 10 min
⇔  acquisLe ≤ heureDepart − 10 min
```

Vérification (course à 15 h 00) : 14 h 45 → éligible ; 14 h 50 → éligible ; 14 h 55 → non éligible ; après départ → non éligible.

**Cause :** lecture réflexe de la forme `A − B ≥ seuil` sans vérifier la dimension de la différence. Une différence d'instants n'a de signe utile que si l'on identifie l'**antécédent**. Ma formule niait les cas qu'elle devait accepter.

### Correction B — Définition des trois mesures

`[CORRIGÉ]` J'avais défini M1, M2, M3 comme des écarts entre **étages de calcul** d'un même pronostic. **Confusion de deux objets distincts** : les étages de calcul, et les trois pronostics de référence B, C, S.

Définitions seules retenues :

```
M1 = P(C) − P(B)      C = analyse IA de contrôle actualisée
M2 = P(S) − P(C)      S = pronostic IA + PMU
M3 = P(S) − P(B)      B = pronostic IA initial

M3 = M1 + M2          identité algébrique
λ = 0 ⇒ M2 = 0 et M3 = M1, mais M1 LIBRE
```

**Conséquence :** **le « terme d'interaction » proposé au §6 de la version 1 du plan technique est RETIRÉ.** Il n'existait que pour compenser une identité mal interprétée ; une identité algébrique n'a pas de résidu.

Mon affirmation « `M1 = M3 = 0` à `λ = 0` » était fausse et contredisait votre Q5 : si le champ ou les données diffèrent entre t₀ et t, alors `C ≠ B` et `M1 ≠ 0`.

### Correction C — Périmètre transverse

`[CORRIGÉ]` J'avais présenté cinq écrans comme le périmètre d'intégration. Le plan fonctionnel §T.1 en recense **13 fichiers**. Ma liste était un **sous-ensemble**, produite par un `grep` restreint à `lib/screens/` et `lib/widgets/` — les services en dépendant étaient omis.

`[MESURÉ]` Mesure du jour : `grep -rc "partantsParRangIA" lib/` ⇒ **95 occurrences dans 13 fichiers**. Le §T.1 en comptait 87 : l'écart traduit l'ajout de code depuis, **la liste de fichiers est identique**. Le chiffre d'occurrences doit être réactualisé, pas la liste.

## 17.3 Arbitrages Q1–Q5 — enregistrés

| # | Décision enregistrée |
|---|---|
| **Q1** | **Méthode sœur indépendante**, réutilisant fidèlement les calculs existants. Huit conditions obligatoires : ne pas modifier `analyserCourse` ni `analyserCourseAvecCriteres` ; préserver les six appelants ; ne pas dupliquer les 19 formules ; pas de second moteur ; identité des résultats ; aucun effet secondaire sur l'apprentissage ; garanties vérifiées par tests |
| **Q2** | **SQLite** pour les instantanés. `ia_poids_v3` **non modifié** ; sauvegarde et apprentissage **non remplacés** ; poids effectifs réellement utilisés conservés ; association fiable course ↔ pronostic ; conservation **transactionnelle** ; mutualisation **étudiée** sans risque rétroactif |
| **Q3** | **Persistance dédiée** au chantier 56, distincte des pronostics externes. **Schéma présenté avant toute migration.** Dix objets couverts. Pas de duplication des données existantes. Compatibilité sauvegarde/restauration/import/export vérifiée. **Aucune migration autorisée** |
| **Q4** | **Règle de purge existante appliquée strictement.** Pronostic avec résultat officiel ⇒ conservé sans limite. Sans résultat ⇒ purge possible à 90 jours. Règles des données intermédiaires et résumés de transitions respectées. **Aucune nouvelle politique proposée.** Résoudre l'absence d'écriture du statut de résultat officiel |
| **Q5** | **Liste réelle des chevaux effectivement analysés** par le moteur. Conserver identité, nombre à t₀, état des non-partants, nombre aux actualisations, évolution du champ, paramètres de normalisation. **Ne pas utiliser une table vide ni un nombre théorique** |

> **Point de doctrine que votre Q4 a rendu explicite :** la règle de conservation est **déjà correcte**. Ce qui est défaillant, c'est son **alimentation** : `pronostics.resultat_officiel` n'a aucun écrivain. Le travail est donc un **raccordement**, pas une politique.

## 17.4 Exigences complémentaires — enregistrées

| § | Exigence | Portée |
|---|---|---|
| 2 | Vérifier fiabilité, **fuseau horaire** et correspondance de l'horaire de départ | `[MESURÉ]` Un défaut de fuseau réel a déjà été corrigé et testé (`fuseau_chaine_heure_depart_test.dart`) |
| 2 | Conserver les règles de **report de course** et de verrouillage | Un report peut invalider rétroactivement un `disponibleAvantT10` |
| 2 | **Pas de collecte redondante** | `[DÉRIVÉ]` Satisfait par construction : `acquisLe` et `heureDepart` sont déjà persistés |
| 4 | Transverse = **toute l'application** | 13 fichiers ; réutiliser l'inventaire existant |
| 4 | **Une seule source de référence** ; aucun recalcul par écran ; ne pas substituer le pronostic IA + PMU aux données d'apprentissage | §T.3 du plan fonctionnel |
| 5 | Distinguer ce qui reste **identique** de ce que le chantier **apporte** | 13 fonctionnalités apportées, listées |
| 6 | DATAHIPPIQUE : vérifier le **chemin complet** ; préserver partiels, horodatages, identité ; **aucune pénalisation** ; aucun coefficient activé | Maillons 1–6 mesurés, maillon 7 (exploitation) manquant |
| 7 | Auras : **tester le comportement réel**, pas rechercher l'absence d'un symbole | 6 tests de comportement |
| 8 | É5 couvre **tous** les états adaptatifs, pas seulement les 19 poids | 6 états inventoriés : poids, calibration, seuils, historique, diagnostic, `mouvCote` |
| 8 | **Aucun gel global de l'apprentissage** | Le contrôle lit une copie |
| 9 | É11 : mesures réelles, **téléphone cible**, **aucun seuil métier arbitraire** | 9 mesures exigées |
| 10 | Niveau 2 en **quatre étapes distinctes** | A stabilisation · B corpus · C validation statistique · D autorisation explicite |
| 10 | **Aucune activation automatique de λ. Aucun coefficient déclaré définitivement nul** | Inscrit avant le Niveau 2 |

## 17.5 Le point de cohérence que votre §11 demandait de vérifier

> « Vérifier leurs dépendances, notamment la disponibilité de la persistance avant son utilisation. »

**`[CORRIGÉ]` Cette vérification a révélé une inversion dans la version 1 du plan :** É2 (capture de t₀) écrivait dans des tables que **É4** (migration) créait. La persistance était utilisée **avant** d'exister.

Deux ordres corrigent l'inversion :

| Variante | Ordre | Effet |
|---|---|---|
| **V-A** | É4 (schéma) → É2 (capture) | Une migration tôt ; É4 devient bloquante pour É2 |
| **V-B** | É2′ (modèle + capture en mémoire) → É4 → É2″ (écriture SQLite) | Sépare le risque **algorithmique** du risque de **schéma** |

`[DÉRIVÉ]` **V-B est techniquement préférable** : elle permet de valider la reproduction **avant** de figer un schéma. Mais elle ajoute une demi-étape et rompt le découpage en 13 étapes que vous avez validé. **Le choix vous revient ; je ne le tranche pas seul.**

## 17.6 État du chantier

| Élément | Valeur `[MESURÉ]` |
|---|---|
| Branche | `main` (seule) |
| HEAD | `ff76f3d46bb20176040821541ddae6b1513c1e2a` |
| `git status --porcelain -- lib/ test/` | **vide** |
| Fichiers d'étude conservés | **45** |
| Plan technique | `docs/PLAN_TECHNIQUE_REALISATION_CHANTIER56.md`, **version 2**, 13 étapes |
| Push GitHub | **aucun** |

**Aucune modification de `lib/` ou `test/`. Aucune migration SQLite. Aucune intégration de formule. Aucun développement des étapes suivantes. Une seule branche : `main`. Aucun push GitHub.**

**J'attends votre validation du plan corrigé, puis votre arbitrage sur S1–S5 et sur le choix V-A / V-B. Nous travaillerons ensuite une étape à la fois.**
