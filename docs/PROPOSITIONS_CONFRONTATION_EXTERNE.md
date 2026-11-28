# PROPOSITIONS MATHÉMATIQUES ET FONCTIONNELLES

> **Statut : AUCUNE PROPOSITION DE CE DOCUMENT N'EST IMPLÉMENTÉE.**
> Chacune est soumise à la validation conjointe Genspark + ChatGPT, puis à
> l'utilisateur. Aucune formule, aucun poids, aucun seuil, aucun mécanisme
> protégé n'a été touché.
>
> **Ce que chaque proposition contient**, conformément à la demande :
> fonctionnement actuel · problème identifié · solution · formules ·
> justification · avantages · limites · risques.
>
> **Ce que ce document refuse de faire** : inventer une source, supposer une
> indépendance non démontrée, attribuer une valeur ajoutée non mesurée.

---

## Préambule — deux contraintes qui s'appliquent à TOUTES les propositions

### C1. Le non-double-comptage de l'information

L'IA interne exploite **déjà** les cotes (critère `cote`, poids 0,05) et la
divergence (`divergence`). Mesure : DATAHIPPIQUE est à **ρ = +0,9971** du
marché sur l'échantillon étudié.

Conséquence : toute proposition qui injecterait DATAHIPPIQUE comme signal
indépendant **compterait deux fois la même information**, en la faisant passer
pour un second avis. C'est l'erreur à éviter.

**Ce que ρ = +0,9971 démontre** : une proximité très élevée sur l'échantillon
étudié. **Ce qu'il ne démontre pas** : que DATAHIPPIQUE n'utilise que les
cotes. L'indépendance reste **NON DÉMONTRÉE**.

### C2. Aucune formule sans donnée qui la nourrisse

Une formule appliquée à une donnée absente produit une neutralité, pas une
prédiction. L'audit des 19 critères (`AUDIT_FONCTIONNEL_19_CRITERES.md`) montre
4 critères neutralisés dont 1 seul par défaut de mécanique. Toute proposition
qui suppose une donnée disponible doit d'abord établir sa couverture mesurée.

---

## P1 — Records et distances : rendre la distance comparable

### Fonctionnement actuel

`distSpec` (distance spécialité) compare la distance de la course à celles des
courses passées du cheval. Mesure : `σ = 23,59`, **168 valeurs distinctes** sur
452 partants — le critère fonctionne.

Le `record` (meilleure réduction kilométrique) est stocké brut. Mesure :
couverture **31,0 %** (140/452).

### Problème identifié

Deux défauts distincts :

1. **Le record n'est pas normalisé par la distance.** Une réduction
   kilométrique de 1'12" sur 2 700 m et une de 1'12" sur 1 600 m ne sont pas
   comparables : la seconde est nettement plus rapide au kilomètre. Le score
   traite pourtant la valeur brute.
2. **La couverture est structurellement limitée au trot.** En plat et en
   obstacle, la réduction kilométrique n'existe pas. Le maximum atteignable est
   donc 47,5 % des partants, pas 100 %.

### Solution proposée

**Normalisation par la distance**, puis conversion en un écart relatif à la
moyenne de la course :

```
rk_normalise(cheval) = reduction_km(cheval)            [déjà en s/km]
z(cheval)            = (rk_normalise - μ_course) / σ_course
score_record         = clamp(50 - 25 × z, 0, 100)
```

où `μ_course` et `σ_course` sont calculés **sur les seuls partants de la
course** ayant un record connu.

Pour la couverture : **ne pas produire de score** quand le record est absent,
et laisser le poids se redistribuer (voir P4).

### Justification

La réduction kilométrique est **déjà** une grandeur normalisée par la distance —
c'est sa définition même. Le défaut n'est donc pas dans la donnée mais dans le
fait que le barème actuel la traite comme une valeur absolue. Le z-score
intra-course est la transformation minimale qui rend les chevaux comparables
entre eux.

### Avantages

- Le score devient **relatif à l'opposition**, ce qui est la question posée
  (« ce cheval est-il rapide *dans cette course* ? »).
- Aucune donnée nouvelle n'est requise.
- La couverture partielle devient un non-problème si P4 est adoptée.

### Limites

- Le z-score suppose une dispersion raisonnable. Sur 3 chevaux avec record,
  `σ_course` est très instable.
- Le plat et l'obstacle restent sans record : le critère y sera **structurellement
  absent**, pas neutralisé.

### Risques

- **Risque de double comptage avec `distSpec`** : les deux critères parlent de
  distance. Il faut vérifier empiriquement leur corrélation avant de valider.
- Un `clamp` à 25 est un choix de barème : il modifie la distribution des
  scores et donc **le classement**. C'est une décision à valider, pas un détail.

---

## P2 — Compatibilité de discipline

### Fonctionnement actuel

`discipline` vaut 60,77 en moyenne (min 50, max 90,10, **6 valeurs**, σ = 16,31).
Le barème actuel favorise un cheval dont la discipline de la course correspond à
sa discipline de prédilection.

### Problème identifié

La discipline n'est pas une **préférence** mais une **contrainte de
participation**. Un cheval de trot attelé ne court pas en steeple-chase. Le
critère mesure donc quelque chose qui est déjà déterminé par l'engagement :
il produit de la variance là où il n'y a pas d'incertitude.

Mesure : seules **6 valeurs distinctes** sur 452 partants, dont la valeur
plancher 50 est très fréquente.

### Solution proposée

Deux options, **mutuellement exclusives** :

**Option A — requalifier le critère.** Ne plus mesurer « le cheval aime-t-il
cette discipline ? » mais « **le cheval est-il performant dans la discipline
où il est engagé aujourd'hui ?** » :

```
taux_reussite_discipline = (nb_top3 dans la discipline) / (nb_courses dans la discipline)
score_discipline = 50 + 50 × (taux_reussite_discipline - taux_moyen_course)
```

**Option B — requalifier le poids.** Constater que le critère est
structurellement peu informatif et **réduire son poids** au profit de critères
mesurablement discriminants.

### Justification

L'option A conserve le poids et change le sens (meilleur usage de la donnée).
L'option B accepte que le critère soit faible et en tire les conséquences.
**Il faut choisir**, pas appliquer les deux : ce serait contradictoire.

### Avantages

- Option A : exploite une donnée déjà acquise et conservée.
- Option B : ne demande aucune donnée nouvelle, réduit le bruit.

### Limites

- Option A : le taux de réussite est calculé sur l'historique du cheval, qui
  peut être mince. Il faut un seuil d'abstention (voir P4).
- Option B : modifier un poids est une modification de mécanisme protégé, qui
  exige une validation explicite.

### Risques

- **Risque de circularité** : si `discipline` et `distSpec` mesurent tous deux
  l'adéquation à l'engagement, les renforcer ensemble double le signal.
  À vérifier par corrélation mesurée avant validation.

---

## P3 — Jockeys et drivers

### Fonctionnement actuel

`jockey` vaut 52,19 (min 26, max 100, **10 valeurs**, σ = 13,99). Couverture
d'entrée : **75 / 452 partants (16,6 %)**.

### Problème identifié

Le critère fonctionne **quand la donnée existe**, mais elle n'existe que dans
16,6 % des cas. Cause mesurée : le nom du jockey des courses passées n'est
conservé que depuis la correction du décodage (`d6aa0ce`). Les courses
antérieures n'en ont pas.

**Ce n'est donc pas un défaut de formule, mais un déficit d'historique en cours
de reconstitution.**

### Solution proposée

**Aucune formule nouvelle.** Deux actions techniques :

1. **Continuer d'accumuler** l'association datée (cheval, jockey, date, course),
   exactement comme pour l'entraîneur. La couverture se reconstitue d'elle-même.
2. **Distinguer jockey et driver** dans le stockage. Mesure à faire : le PMU
   publie-t-il `driver` et `jockey` comme deux champs distincts, ou un seul
   selon la discipline ? Tant que ce n'est pas mesuré, les fusionner serait une
   supposition.

### Justification

Proposer une formule sur une donnée à 16,6 % de couverture reviendrait à
optimiser sur un sixième de la population. La priorité est la **couverture**,
pas le barème.

### Avantages

- Aucun risque : on ne touche à aucune formule.
- La couverture est mesurable et progresse.

### Limites

- Le délai de reconstitution dépend de l'usage réel.
- Si `jockey` et `driver` sont deux champs distincts, la séparation exigera une
  migration de stockage (mais **pas** de réécriture des données existantes).

### Risques

- **Risque de biais de sélection** : si les 16,6 % couverts ne sont pas
  représentatifs (par exemple, seulement certaines disciplines), le score
  appris sur cette sous-population pourrait être biaisé. À mesurer avant
  d'augmenter le poids.

---

## P4 — Entraîneurs : abstention explicite et redistribution de poids

### Fonctionnement actuel

`entraineur` : **σ = 0,0000**, une seule valeur (50) sur 452 partants.
Cause mesurée : `nomEntraineur` dans les courses passées est disponible à
**0 / 1 938**. L'entraîneur **actuel** est toujours connu (471/471), mais
l'attribution rétroactive est interdite (§10).

L'association datée est construite. Le seuil `minCourses = 3` n'est pas encore
atteint — mesuré : une seule association donne `statsEntraineurCsv = ""`.

### Problème identifié

Le critère **occupe un poids** tout en ne différenciant rien. Sa contribution
est `50 × poids_entraineur` : une **constante additive** identique pour tous
les chevaux d'une course. Elle déplace la moyenne, jamais le classement.

Autrement dit : **le poids de l'entraîneur est un poids mort**, et il réduit
d'autant la capacité discriminante des 15 critères qui fonctionnent.

### Solution proposée

**Redistribution du poids d'un critère non calculable**, mécanisme général
applicable aux quatre critères neutralisés :

```
critères_calculables = { c : score_calculable(c) }
Σ_poids_effectifs     = Σ poids(c) pour c ∈ critères_calculables
poids_effectif(c)     = poids(c) / Σ_poids_effectifs
score_base            = Σ score(c) × poids_effectif(c)
```

**Ne pas faire** : remplacer la valeur manquante par 50 (c'est ce qui se passe
aujourd'hui) — cela revient à injecter une constante arbitraire dans une
somme pondérée.

### Justification

La somme des poids vaut 1,000. Retirer un critère sans redistribuer son poids
fait mécaniquement baisser tous les scores de `50 × poids`. Redistribuer
conserve l'échelle 0-100 **et** rend la totalité du poids aux critères qui
informent.

### Avantages

- Effet **mesurable et immédiat** sur la discrimination, sans aucune donnée
  nouvelle.
- Mécanisme **général** : il traite les 4 critères neutralisés avec la même
  règle, sans traitement ad hoc.
- Il ne modifie aucun barème de critère.

### Limites

- **Attention** : ceci touche la **normalisation des poids**, explicitement
  protégée. Ce n'est donc **pas** une correction technique ; c'est une
  proposition soumise à validation.
- Le classement peut changer substantiellement. Il faut une mesure
  avant/après sur les 44 courses avant toute décision.
- Un critère non calculable pour **un seul** cheval d'une course pose une
  question différente d'un critère non calculable pour **toute** la course.
  La redistribution doit être décidée **par course**, pas par cheval, sinon
  deux chevaux de la même course ne seraient pas notés sur la même échelle.

### Risques

- **Risque de sur-pondération** : si `terrain` devient calculable demain, la
  redistribution changerait à nouveau. Il faut que ce soit **stable** et
  déterministe, pas dépendant d'un état transitoire.
- **Risque d'illusion** : redistribuer augmente la variance des scores, ce qui
  *paraît* une amélioration. Seule une mesure A/B/C (P11) peut établir une
  valeur ajoutée réelle.

---

## P5 — Terrains : séparer la SURFACE de l'ÉTAT

### Fonctionnement actuel

`terrain` : **σ = 0,0000**, une seule valeur (50) sur 452 partants.

**Cause MESURÉE** (`terrain_discriminant_mesure_test.dart`, 452 partants) :

| Indicateur | Valeur |
|---|---|
| `statsTerrainCsv` non vide | 251 / 452 (**55,5 %**) |
| `course.piste` non vide | 280 / 452 (**61,9 %**) |
| **les deux** renseignés | 238 / 452 (**52,7 %**) |
| score ≠ 50 | **0 / 452 (0,0 %)** |

Valeurs de `course.piste` : `{herbe, gazon, pouzzolane, vide}`.
Valeurs de `statsTerrainCsv` : `{bon, souple, ...}`.

Exemples mesurés :
```
piste="pouzzolane" csv="bon|1|0|1"           -> score=50.00
piste="pouzzolane" csv="bon|3|0|0"           -> score=50.00
piste="pouzzolane" csv="souple|1|0|0;bon|1|0|0" -> score=50.00
```

### Problème identifié

`scoreTerrain` compare la **surface** (`herbe`, `pouzzolane`) à l'**état**
(`bon`, `souple`). Les deux vocabulaires sont **disjoints par construction** :
aucune valeur de l'un ne peut égaler une valeur de l'autre. La comparaison
échoue systématiquement, et la branche rend 50.

**Sur 238 partants où les deux côtés sont renseignés, le score ne bouge jamais.**

Ce n'est donc **pas** un problème de donnée : c'est une **clé de rapprochement
erronée**.

### Solution proposée

**Deux critères distincts, pour deux informations distinctes :**

```
score_surface(cheval, surface_course) = taux_top3 sur la surface, ramené à 50
score_etat(cheval, etat_course)       = taux_top3 sur l'état, ramené à 50
```

Formules, avec seuil d'abstention :

```
si nb_courses_surface < seuil : score_surface = null (non calculable)
sinon : score_surface = 50 + 50 × (taux_top3 - taux_moyen_course)

idem pour score_etat
```

**Le poids actuel de `terrain` serait alors scindé**, sa répartition étant une
décision métier.

### Justification

Un cheval peut être excellent sur **herbe** et médiocre sur **terrain lourd**.
Ce sont deux dimensions orthogonales. Les confondre — ou pire, les comparer
l'une à l'autre — ne peut produire aucune information. C'est le seul défaut
de mécanique **purement technique** identifié dans l'audit.

### Avantages

- **Le seul correctif de ce document qui ne demande aucune décision de barème
  pour être justifié** : il répare une comparaison qui n'a pas de sens.
- 52,7 % des partants ont déjà les deux informations : le gain est immédiat.
- Aucune donnée nouvelle n'est nécessaire.

### Limites

- Scinder un critère en deux modifie la table de poids : c'est une décision
  métier, pas une correction.
- L'état du terrain de la course doit être connu **avant** la course
  (`course.piste` porte la surface, pas l'état). À vérifier : l'état réel
  n'est parfois publié qu'après. C'est un point de non-fuite temporelle à
  trancher avant implémentation.

### Risques

- **Risque de fuite temporelle** : si l'état du terrain n'est connu qu'après la
  course, l'utiliser serait exactement la fuite que le §24 interdit.
  **C'est le risque principal de cette proposition.**
- **Risque de données minces** : `pouzzolane` n'apparaît que sur 3 courses. Un
  taux calculé là-dessus serait du bruit.

---

## P6 — Critères applicables par discipline

### Fonctionnement actuel

Les 19 critères sont calculés pour **toutes** les disciplines. Certains n'ont
pas de sens hors trot (`record` = réduction kilométrique), d'autres sont
structurellement absents (obstacle).

Mesure : couverture `record` = 31,0 %, alors que le trot représente 47,5 % des
partants.

### Problème identifié

Un critère non applicable produit 50. Quatre critères à 50 sur 19, c'est
**21 % de la capacité discriminante** immobilisée — dont une part qui n'est pas
un défaut mais une **non-applicabilité légitime**.

### Solution proposée

**Table d'applicabilité déclarée**, par discipline, associée à la
redistribution (P4) :

```
applicable(critère, discipline) ∈ {oui, non, inconnu}

Si non       : critère exclu, poids redistribué
Si inconnu   : critère maintenu à 50, poids NON redistribué
```

La distinction `non` / `inconnu` est essentielle : « ne s'applique pas » et
« on ne sait pas encore » ne doivent pas être traités pareil.

### Justification

Le §6 du mandat exige exactement cette distinction : une neutralité peut être
légitime, non applicable, ou un défaut. Les confondre interdit toute mesure
d'amélioration.

### Avantages

- Rend explicite ce qui est aujourd'hui implicite.
- Permet de **mesurer** le poids mort réel (différence entre `non` et `inconnu`).
- Aucun barème modifié.

### Limites

- La table d'applicabilité est une **décision métier** : elle doit être établie
  avec l'utilisateur, pas déduite par moi.
- Elle doit être **stable** : une discipline qui « devient » applicable ne doit
  pas changer les scores historiques.

### Risques

- **Risque de complexité** : une table par discipline et par critère = 19 × 6 =
  114 décisions. C'est un chantier de décision, pas de code.
- **Risque de sur-ajustement** : exclure un critère parce qu'il « ne marche pas »
  est différent de l'exclure parce qu'il « ne s'applique pas ». La table doit
  être justifiée par la nature du critère, pas par sa performance observée.

---

## P7 — Divergence

### Fonctionnement actuel

`divergence` vaut 68,84 (min 25, max 90, **7 valeurs**, σ = 21,51) — le critère
fonctionne. Il détecte l'écart entre la forme et la cote.

### Problème identifié

`divergence` **dépend déjà de la cote**. Or la cote est aussi un critère
(`cote`, poids 0,05). Deux critères qui partagent la même source d'information
peuvent **double-compter**.

De plus, `divergence` a une moyenne de **68,84**, très au-dessus de 50 : le
critère est structurellement **optimiste**, ce qui déplace la distribution.

### Solution proposée

**Mesurer d'abord**, avant toute formule. Trois mesures à faire :

1. **Corrélation `cote` ↔ `divergence`** sur les 452 partants. Si |ρ| est élevé,
   le double comptage est établi.
2. **Distribution de `divergence`** : pourquoi une moyenne de 68,84 ?
3. **Pouvoir discriminant** : `divergence` classe-t-elle différemment de `cote` ?

**Aucune correction n'est proposée avant ces mesures.** Proposer une formule
ici reviendrait à optimiser sans savoir si le problème existe.

### Justification

C'est l'application directe de la contrainte C1 : le non-double-comptage ne se
suppose pas, il se mesure. La même exigence s'applique à DATAHIPPIQUE
(ρ = +0,9971) et doit s'appliquer **en interne**.

### Avantages

- Aucune modification de mécanisme avant d'avoir établi le défaut.
- La mesure est peu coûteuse et réutilisable.

### Limites

- Sans mesure, aucune conclusion.
- Si le double comptage est confirmé, la correction touchera un barème.

### Risques

- **Risque de découverte tardive** : si `divergence` et `cote` sont fortement
  corrélées, cela signifie que **deux** poids sur 19 portent la même
  information, soit ~10 % de la capacité discriminante.

---

## P8 — Rapprochement d'identité historique

### Fonctionnement actuel

`identifiants.dart` fournit trois niveaux : `fournisseur`, `composite`,
`provisoire`. `normaliserNom()` rapproche des graphies **sans jamais prouver
une identité**. Le PMU publie `idCheval = '<nom>-<mère>-<père>'` sur
**471/471 partants** mesurés.

### Problème identifié

Le rapprochement historique entre un cheval d'aujourd'hui et ses courses
passées repose sur le nom normalisé quand l'identifiant fournisseur manque.
Deux homonymes peuvent alors être confondus — ce que D-11 interdit.

Un filtre existe déjà (`_filtreHomonymes`), qui écarte les observations
portant un `idFournisseur` **différent**. Mais il ne peut rien faire quand
l'identifiant est **absent** des deux côtés.

### Solution proposée

**Rapprochement à trois niveaux, du plus sûr au moins sûr**, avec refus explicite
du dernier :

```
Niveau 1 : idFournisseur identique            → même cheval (certain)
Niveau 2 : idFournisseur absent des deux côtés
           ET nom normalisé identique
           ET année de naissance identique
           ET sexe identique                    → même cheval (probable)
Niveau 3 : nom normalisé identique seulement   → REFUS de conclure
```

Le niveau 3 ne fusionne pas. Il **signale** le cas pour examen.

### Justification

`idCheval = '<nom>-<mère>-<père>'` contient déjà deux discriminants (mère et
père) qui ne sont pas exploités quand on ne compare que le nom. Le niveau 2
utilise des attributs **déjà acquis** sans introduire de fusion par le nom seul.

### Avantages

- Réduit les faux appariements sans jamais en créer.
- Utilise des données déjà présentes (`nomMere`, `nomPere`, `anneeNaissance`).
- Respecte D-11 : le niveau 3 refuse de conclure.

### Limites

- Le niveau 2 exige que l'année de naissance soit fiable. `anneeNaissanceApprochee`
  existe et est explicitement **approchée** : elle ne peut pas servir de
  discriminant strict.
- Le niveau 3 génère une file d'examen qui doit être traitée, sinon elle
  s'accumule.

### Risques

- **Risque de faux positif au niveau 2** : deux chevaux de même nom, même
  année, même sexe, mêmes parents sont improbables mais pas impossibles
  (jumeaux d'élevage). Le risque est faible, pas nul.
- **Risque d'explosion combinatoire** sur les gros corpus.

---

## P9 — Confiance interne de l'IA

### Fonctionnement actuel

L'IA produit un score par cheval (somme pondérée des 19 critères) et un
classement. **Aucune mesure de confiance** n'est attachée à ce classement.

### Problème identifié

Un classement calculé sur 15 critères opérationnels et un classement calculé
sur 8 critères disponibles ne sont pas présentés différemment. L'utilisateur
ne peut pas distinguer « l'IA sait » de « l'IA devine ».

### Solution proposée

**Indice de couverture**, purement descriptif, **sans influencer le pronostic** :

```
couverture = (Σ poids des critères calculables) / (Σ tous les poids)
taux_dispersion = σ des scores_base des partants de la course

confiance = couverture × f(taux_dispersion)
```

avec `f` croissante : plus les scores sont dispersés, plus le classement est
tranché.

**Cette confiance N'AJUSTE RIEN.** Elle est **affichée**, pas utilisée.

### Justification

Une information sur la qualité de l'information est utile en soi. Mais
l'utiliser pour ajuster le pronostic serait ajouter un 20ᵉ poids adaptatif —
explicitement interdit par le §19.

### Avantages

- Aucun risque pour le pronostic : c'est un affichage.
- Rend visible le poids mort mesuré dans l'audit (21 % des critères neutralisés).
- Permet à l'utilisateur de juger.

### Limites

- Une confiance affichée mais non validée peut induire en erreur.
- `f` est un paramètre arbitraire : le choix de sa forme est une décision.

### Risques

- **Risque de fausse assurance** : afficher « confiance 85 % » sans avoir établi
  que cette valeur correspond à une fréquence de réussite serait un faux
  résultat. **Il faut soit la calibrer, soit ne pas afficher de pourcentage.**

---

## P10 — Évaluation de DATAHIPPIQUE

### Fonctionnement actuel

DATAHIPPIQUE est acquis via l'API PMU et conservé :
`source = signature = 'DATAHIPPIQUE'` mesuré sur 4/4 courses. La conservation
inclut `auteur`, `plateforme`, `classement`, `acquisLe`, `preuveTemporelle`.

**Aucune influence sur le pronostic.** C'est volontaire.

### Problème identifié

Aucun mécanisme n'existe pour **mesurer** la valeur prédictive de DATAHIPPIQUE
a posteriori. La donnée est collectée mais jamais évaluée.

### Solution proposée

**Protocole d'évaluation rétrospective, sans influence sur le pronostic :**

```
Pour chaque course ayant un résultat officiel ET un pronostic DATAHIPPIQUE
utilisable (preuveTemporelle = acquisition_avant_depart) :

  top5_source  = 5 premiers du classement DATAHIPPIQUE
  top5_ia      = 5 premiers du classement IA
  arrivee      = 5 premiers de l'arrivée officielle

  score_source = |top5_source ∩ arrivee| / 5
  score_ia     = |top5_ia     ∩ arrivee| / 5
  hasard       = 5 / nb_partants

  valeur_ajoutee = score_source - score_ia
```

Trois conditions **non négociables** :
1. `preuveTemporelle = acquisition_avant_depart` (pas de fuite) ;
2. dénominateur explicite (nombre de courses évaluables) ;
3. comparaison à une **ligne de base aléatoire** `5 / nb_partants`.

### Justification

C'est le §23 (mesure de valeur ajoutée A/B/C) appliqué à une source externe.
Sans ligne de base aléatoire, un score de 2/5 peut sembler bon alors qu'il est
exactement le hasard.

### Avantages

- Aucun risque : aucune influence sur le pronostic.
- La donnée s'accumule déjà.
- Le protocole est **falsifiable** : il peut conclure « DATAHIPPIQUE n'apporte
  rien ».

### Limites

- Nécessite un volume : sur 44 courses, l'intervalle de confiance sera large.
- **Ne dit rien de l'indépendance** : un score élevé de DATAHIPPIQUE peut
  simplement refléter que le marché est bon.

### Risques

- **Risque d'interprétation** : conclure « DATAHIPPIQUE est meilleur que l'IA »
  alors que DATAHIPPIQUE est à ρ = +0,9971 du marché, donc qu'il mesure
  essentiellement le marché.
- **Risque d'échantillon** : 44 courses ne suffisent pas à trancher.

---

## P11 — Confrontation interne / externe

### Fonctionnement actuel

**Aucune confrontation n'existe.** DATAHIPPIQUE est conservé, jamais comparé.

### Problème identifié

La confrontation naïve (moyenner les deux classements) **double-compterait**
l'information, puisque DATAHIPPIQUE est à ρ = +0,9971 du marché et que l'IA
exploite déjà les cotes.

### Solution proposée

**Confrontation conditionnée à la mesure d'indépendance**, en trois paliers :

```
Palier 1 — MESURER (aucune influence)
  ρ_effectif = corrélation de rang entre classement DATAHIPPIQUE et
               classement IA, sur les courses évaluables

Palier 2 — SI |ρ_effectif| > 0.90
  → l'information est REDONDANTE. Aucune confrontation.
    DATAHIPPIQUE sert uniquement de CONTRÔLE (accord/désaccord signalé).

Palier 3 — SI |ρ_effectif| ≤ 0.90
  → divergence réelle. La confrontation devient possible,
    mais reste soumise à validation (voir risques).
```

**Aucune formule de fusion n'est proposée** avant que le palier 2 ou 3 soit
mesuré.

### Justification

Le palier 2 est la conséquence directe de la mesure ρ = +0,9971 : si les deux
classements sont quasi identiques, les combiner n'ajoute aucune information et
en fabrique une fausse. Le palier 3 n'est proposé que si la mesure le justifie.

### Avantages

- Le mécanisme **refuse de s'activer** quand la redondance est établie.
- Il est mesurable et réversible.

### Limites

- Tant que ρ reste à 0,9971, il n'y a **rien à confronter**.
- Le seuil 0,90 est un choix, à valider.

### Risques

- **Risque majeur** : introduire un ajustement externe non validé. C'est
  exactement ce que les consignes interdisent.
- **Risque de circularité** : utiliser DATAHIPPIQUE pour « corriger » l'IA alors
  que les deux mesurent le marché revient à moyenner le marché avec lui-même.

---

## P12 — Ajustements de classement

### Fonctionnement actuel

Le classement est produit par le score de base (Σ critère × poids). Aucun
ajustement post-calcul n'existe.

### Problème identifié

**Aucun problème n'est établi.** Proposer un ajustement de classement sans avoir
mesuré un défaut de classement serait une formule sans fondement — exactement
ce que les consignes interdisent.

### Solution proposée

**Aucune formule.** Une exigence de mesure préalable :

```
1. Mesurer le classement actuel contre les arrivées officielles :
     score_top5 = |top5_ia ∩ arrivee| / 5
     hasard     = 5 / nb_partants
2. Si score_top5 ≤ hasard : le classement n'apporte rien → le problème est
   dans les scores, PAS dans le classement. Un ajustement serait un pansement.
3. Si score_top5 > hasard : mesurer OÙ le classement se trompe
   (favoris ? outsiders ? une discipline ?)
4. Seulement alors, une formule d'ajustement peut être proposée.
```

### Justification

Un ajustement de classement corrige un **biais identifié**. Sans mesure du
biais, il n'y a rien à corriger.

### Avantages

- Aucun risque : on ne touche à rien.
- La mesure est indispensable **de toute façon**.

### Limites

- Retarde toute action corrective jusqu'à la mesure.

### Risques

- **Risque d'attentisme** : repousser indéfiniment. C'est pourquoi la mesure 1
  doit être faite **avant** de discuter d'une formule.

---

## P13 — Séparation de l'apprentissage interne et externe

### Fonctionnement actuel

L'apprentissage ajuste les 19 poids internes par descente de gradient, avec
momentum, coefficients d'apprentissage, planchers et plafonds. **Tous ces
mécanismes sont protégés.**

DATAHIPPIQUE n'entre dans **aucun** apprentissage.

### Problème identifié

Aucun — et c'est le point à préserver. Le risque est qu'une proposition
future injecte DATAHIPPIQUE dans l'apprentissage interne, créant un 20ᵉ poids
adaptatif (interdit §19) ou un second moteur.

### Solution proposée

**Cloisonnement mécanique, pas seulement conventionnel :**

```
Apprentissage INTERNE  : 19 poids, gradient, momentum, planchers
                         → INCHANGÉ, ne lit jamais une donnée externe

Apprentissage EXTERNE  : confiance accordée à chaque source externe
                         → objet SÉPARÉ, ne touche jamais les 19 poids
                         → aucune écriture dans IaPoidsAdaptatifs
```

L'apprentissage externe, quand il sera conçu, portera sur :
```
confiance_source(s) ∈ [0, 1]
```
et **rien d'autre**. Il ne peut pas modifier un score de critère.

### Justification

Le §19 interdit un 20ᵉ poids adaptatif et un second moteur. Le §20 exige
d'apprendre la confiance des sources externes **sans coefficient arbitraire**.
Le cloisonnement est la traduction mécanique de ces deux exigences.

### Avantages

- Rend l'interdiction **vérifiable par le code**, pas seulement par la consigne.
- Permet d'évaluer DATAHIPPIQUE sans risque de contamination.

### Limites

- Suppose que l'apprentissage externe soit un jour conçu : ce document ne
  propose **aucune formule** pour `confiance_source(s)`.
- Sans données suffisantes, `confiance_source` resterait indéterminée.

### Risques

- **Risque de dérive** : un cloisonnement conventionnel se contourne. Il doit
  être **testé** (un test qui échoue si un chemin externe écrit dans les poids).
- **Risque d'illusion de séparation** : deux apprentissages sur les mêmes
  données restent couplés statistiquement même s'ils sont séparés dans le code.

---

## Tableau de synthèse des 13 propositions

| # | Proposition | Nature | Donnée nouvelle ? | Touche un mécanisme protégé ? | Risque principal |
|---|---|---|---|---|---|
| P1 | Records et distances | formule | non | barème `record` | double comptage avec `distSpec` |
| P2 | Discipline | formule **ou** poids | non | oui si option B | circularité avec `distSpec` |
| P3 | Jockeys / drivers | **couverture** | non | non | biais de sélection |
| P4 | Entraîneurs / redistribution | normalisation | non | **oui** (normalisation) | illusion de variance |
| P5 | Terrains | **mécanique** | non | scission de critère | **fuite temporelle** |
| P6 | Applicabilité par discipline | déclaration | non | oui | sur-ajustement |
| P7 | Divergence | **mesure d'abord** | non | à déterminer | découverte tardive |
| P8 | Identité historique | mécanique | non | non | faux positif niveau 2 |
| P9 | Confiance interne | **affichage** | non | non | fausse assurance |
| P10 | Évaluation DATAHIPPIQUE | protocole | non | non | échantillon trop mince |
| P11 | Confrontation externe | **conditionnelle** | non | oui | ajustement non validé |
| P12 | Ajustements classement | **mesure d'abord** | non | — | attentisme |
| P13 | Séparation apprentissages | **cloisonnement** | non | protège l'existant | dérive |

### Les trois propositions classées par solidité

1. **P5 (terrains)** — la seule dont le défaut est **mesuré à 0/452** et dont le
   correctif ne demande aucune décision de barème. Risque : fuite temporelle.
2. **P4 (redistribution)** — effet mesurable immédiat, mécanisme général, mais
   touche la normalisation des poids.
3. **P10 (évaluation DATAHIPPIQUE)** — aucun risque, aucune influence, mais
   nécessite du volume pour conclure.

### Les propositions qui n'ont PAS de formule, et pourquoi

**P7, P12, et P11 (palier 1)** n'incluent volontairement aucune formule. Elles
exigent une **mesure préalable** parce que le défaut n'est pas établi. Proposer
une formule dans ces cas serait exactement le défaut dénoncé : une optimisation
sans diagnostic.

---

## Ce que ces propositions ne font pas

1. **Aucune n'est implémentée.** Aucun test n'a été modifié pour les faire
   paraître fondées.
2. **Aucune ne suppose une indépendance de DATAHIPPIQUE.** ρ = +0,9971 reste
   qualifié de proximité mesurée, l'indépendance restant **NON DÉMONTRÉE**.
3. **Aucune ne crée un 20ᵉ poids adaptatif** ni un second moteur (§19).
4. **Aucune ne modifie un mécanisme protégé sans le déclarer.** Les
   propositions P2, P4, P6, P11 le touchent et le disent explicitement.
