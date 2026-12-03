# ÉTUDE MATHÉMATIQUE INDÉPENDANTE — POINT 6 — GENSPARK
## Importance des informations PMU dans le Pronostic IA + PMU

**Chantier** : 56 · **Auteur** : Genspark · **Date** : 3 décembre 2026
**Statut** : étude **indépendante**. Aucune formule de l'autre IA n'a été consultée.
Aucun code fonctionnel n'a été modifié. Aucune formule n'est intégrée au moteur.
**Document non poussé sur GitHub** (interdiction en vigueur).

> ⚠️ **Avertissement de lecture, à ne pas sauter.**
> Cette étude est **partiellement empirique et partiellement théorique**, et le document
> dit **exactement** où se situe la frontière. Les résultats empiriques portent sur
> **41 courses** et **444 participations**. C'est un échantillon **insuffisant pour
> valider des coefficients définitifs**. Il est en revanche **suffisant pour réfuter**
> certaines hypothèses, et c'est l'usage qui en est fait ici.
>
> **Aucun coefficient de ce document n'est présenté comme validé.** Ce qui est mesuré
> est marqué **MESURÉ**. Ce qui est proposé est marqué **PROPOSITION**. Ce qui est
> incertain est marqué **INCERTAIN**.

---

# 1. Objet et méthode

## 1.1 — Question posée

Le point 6 demande trois études : importance **individuelle** de chaque information PMU,
importance **relative** entre informations PMU, importance **globale** du PMU par rapport
au pronostic IA initial. Puis une formule.

## 1.2 — Méthode effectivement suivie

1. **Vérification des conditions suspensives** (§6.11 du document de référence) — §2.
2. **Recherche d'un corpus empirique réel** dans le dépôt — §3.
3. **Contrôle de la validité temporelle** des variables — §4. **C'est l'étape décisive.**
4. **Mesure de l'information prédictive** de chaque variable — §5.
5. **Mesure de l'apport marginal au-delà de la cote** — §6. **C'est le résultat central.**
6. **Traitement des neuf biais** — §7.
7. **Formule proposée** — §8.
8. **Limites déclarées** — §9.

## 1.3 — Ce que la méthode garantit et ce qu'elle ne garantit pas

**Garantit** : chaque chiffre de ce document est reproductible par le script décrit en
annexe §10 ; aucune valeur n'est reprise d'un commentaire de code sans vérification.

**Ne garantit pas** : la représentativité de l'échantillon (§9.1), ni la stabilité des
coefficients (§9.2). Le document ne prétend donc **pas** que la formule du §8 est la
bonne. Il prétend qu'elle est la **seule que ces données autorisent** aujourd'hui.

---

# 2. Conditions suspensives du §6.11 — RÉPONSES

Le document de référence posait trois questions et une règle : *« Si l'une de ces trois
réponses est négative, les deux études seront ENTIÈREMENT THÉORIQUES. »*

## Question 1 — Le dépôt `depot_pronostics_externes.dart` est-il effectivement alimenté ?

**RÉPONSE : OUI. MESURÉ.**

- `lib/providers/pmu_provider.dart:576` appelle
  `DepotPronosticsExternes.instance.conserver(...)`, depuis
  `_conserverPronostic` (`:491`), elle-même appelée à `:468` par `unawaited(...)`.
- La méthode est atteinte depuis `loadEquidiaPronostics`. Le chemin existe donc en
  production, il n'est pas du code mort.
- Le contenu conservé comprend : `auteur`, `plateforme`, `classement`, `acquisLe`,
  `heureDepart`, `preuveTemporelle`, `utilisableAvantCourse`, `discipline`,
  `hippodrome`, `reunion`, `course`, `dateCourse`.

**Mais — et cette réserve est essentielle** : ce que le dépôt conserve est le
**classement** publié par DATAHIPPIQUE, **pas** les données élémentaires. Il ne conserve
ni cote, ni musique, ni gains. **Le dépôt ne permet donc PAS, à lui seul, l'étude du
§6.4.** Il permet seulement de mesurer la performance du classement DATAHIPPIQUE, ce qui
est un autre objet.

**Réserve supplémentaire, mesurée** : `pourCourse(...)` (`:406`) n'a **aucun appelant dans
`lib/`**. Mesure : `grep -rn "pourCourse" lib/` → **1 occurrence, la déclaration**. Les
seuls appelants sont des **tests** (`test/audit/pronostics_externes_conservation_test.dart`,
`test/audit/chaine_pronostic_datahippique_test.dart`). Le contenu est donc **écrit mais
jamais relu par l'application**. C'est un fait, non un jugement : l'étude peut s'appuyer
sur les données, mais aucun écran ne les utilise aujourd'hui.

## Question 2 — L'historique des mouvements de cotes est-il conservé au-delà de la journée ?

**RÉPONSE : NON. MESURÉ. C'est un NON net.**

| Couche | Portée | Preuve |
|---|---|---|
| `_historique` (snapshots bruts) | **RAM seule**, plafonnée à **20** snapshots par cheval | `cote_tracker_service.dart:118`, `:555-560` |
| Purge des snapshots | **au-delà de 3 h** | `:651-654` |
| `_mouvements` (mouvements agrégés) | RAM + SharedPreferences (`cote_tracker_mouvements_v1`) | `:153`, `:304-332` |
| Purge des mouvements | **au-delà de 6 h** après la date de course | `:656-672` |
| Fenêtre de suivi active | **35 minutes** avant le départ | `:486-488` |
| Fenêtre du critère R | **0 à 30 minutes** avant le départ | `:353-356` |

Conséquences opposables :

1. Il n'existe **aucun historique de cotes multi-jours**. Les 20 snapshots représentent
   au mieux **1 heure** à 3 min/snapshot (le code le dit explicitement à `:559`).
2. Toute mesure de l'effet des **mouvements de cotes** sur plusieurs courses est
   **impossible** avec les données de l'application.
3. **Il ne s'agit pas d'un défaut à corriger** : la purge à 3 h/6 h est un choix de
   conception cohérent avec un usage temps réel. Je le constate, je ne le juge pas.

## Question 3 — Les arrivées officielles sont-elles conservées ?

**RÉPONSE : OUI, et c'est mieux que « partiellement ». MESURÉ.**

- `ArriveeOfficielleService` : shards **mensuels** `arrivee_officielle_complete_v1_YYYY-MM`
  (`arrivee_officielle_service.dart:126`), **aucune purge par date**, file d'attente
  durable `kArriveePendingKey` (`:143`, 11 sites d'écriture).
- `ResultatOfficielRepository` : shards mensuels `resultat_officiel_pmu_v1_YYYY-MM`
  (`resultat_officiel_repository.dart:456`), et le commentaire du fichier déclare
  explicitement **« Ce repository ne purge RIEN »**.
- Table SQLite `pronostics` : `resultat_officiel TEXT` + index dédié
  (`schema_sqlite.dart:369`, `:378`). Un pronostic avec résultat est **permanent**
  (`kTablesAPurgeExplicite = ['pronostics']` ne purge que les **sans** résultat).

## 2.4 — Verdict sur la nature de l'étude

La règle du §6.11 est : une seule réponse négative ⇒ études entièrement théoriques.
**La question 2 est négative.**

**Mais** la recherche du §3 a trouvé un corpus qui rend l'étude **partiellement
empirique** sur un autre support que celui prévu par le §6.11. Je le déclare donc
exactement ainsi :

> **Cette étude est EMPIRIQUE pour l'importance individuelle et relative des
> informations (§5, §6) — sur 41 courses.**
> **Elle est THÉORIQUE pour l'effet des mouvements de cotes (§7.2), faute d'historique.**
> **Elle est THÉORIQUE pour la comparaison au classement DATAHIPPIQUE, dont le corpus
> de référence n'existe pas sur disque.**

---

# 3. Le corpus empirique — découverte et inventaire

## 3.1 — Ce que la recherche a trouvé

**MESURÉ.** Il existe dans le dépôt un corpus PMU réel que le document de référence
ignorait :

- `test/fixtures_corpus/` — **89 fichiers**, **4,8 Mo**
  - `manifest.json`
  - **44** fichiers `*_participants.json`
  - **44** fichiers `*_perfdet.json`
- `test/fixtures/recherche_pmu/multi/` — **313 fichiers** (programme + rapports)
- `test/fixtures/recherche_pmu/rapports/` — **50 fichiers**

## 3.2 — Contenu du corpus `fixtures_corpus` (le seul exploitable)

**MESURÉ**, lu dans `manifest.json` :

| Caractéristique | Valeur |
|---|---|
| Courses | **44** |
| Dates | **5** : 20, 21, 22, 23 et 26 novembre 2026 |
| Disciplines | ATTELE 8 · MONTE 8 · HAIE 8 · PLAT 8 · STEEPLECHASE 8 · CROSS 4 |
| Hippodromes | **13** (VINCENNES 8, LE BOUSCAT 8, AUTEUIL 8, LYON-PARILLY 5, …) |
| Participations | **471** |
| Partants par course | **5 à 18** |
| Courses ≥ 5 partants avec ≥ 4 arrivées | **41** (jeu de travail) |
| Participations du jeu de travail | **444** |

## 3.3 — Complétude réelle des variables par participant

**MESURÉ** sur les 471 participations :

| Champ | Disponible | Taux |
|---|---|---|
| `statut` | 471 | **100,0 %** |
| `dernierRapportDirect` (cote) | 463 | **98,3 %** |
| `dernierRapportReference` | 462 | **98,1 %** |
| `musique` | 453 | **96,2 %** |
| `ordreArrivee` (résultat) | 343 | **72,8 %** |
| `placeCorde` | 127 | **27,0 %** |
| `reductionKilometrique` | 343 | 72,8 % — **INUTILISABLE, voir §4.1** |

Le corpus porte **40 champs par participant**. Il contient notamment, et c'est nouveau
par rapport à l'inventaire du chantier 63 : `avisEntraineur`, `deferre`, `oeilleres`,
`nombreVictoires`, `nombrePlaces`, `nombreCourses`, `gainsParticipant` décomposé
(`gainsCarriere`, `gainsVictoires`, `gainsPlace`, `gainsAnneeEnCours`),
`commentaireApresCourse`, `handicapDistance`, `tempsObtenu`, `nombreIndicateurTendance`.

## 3.4 — Ce que ce corpus ne contient PAS

- **Aucun pronostic DATAHIPPIQUE.** Le sous-dossier `recherche_pmu/` contient des
  **rapports de paris** (`typePari`, `dividende`, `combinaison`), pas des classements.
- **Aucune enjeu, aucune masse d'enjeux.** Confirme le `grep` du chantier 63.
- **Un seul instant de cote** par cheval (`rapport` + `rapportReference`), pas de série.
- **Aucun historique multi-jours.**

⟹ **La troisième étude du §6.3 (importance globale du PMU par rapport à l'IA) ne peut PAS
être mesurée sur ce corpus**, faute du classement DATAHIPPIQUE. Elle reste théorique (§6.5).

---

# 4. Contrôle de validité temporelle — DEUX FUITES DÉTECTÉES

Cette section est la plus importante du document. Sans elle, tous les chiffres du §5
seraient faux.

## 4.1 — Fuite n° 1 : `reductionKilometrique` et `tempsObtenu` sont POST-COURSE

**MESURÉ.** Sur `20112026_R1C1` (ATTELE, 2100 m) :

| n° | Cheval | Arrivée | `reductionKilometrique` | `tempsObtenu` | `tempsObtenu / 2,1 km` |
|---|---|---|---|---|---|
| 1 | LERIKA DU CHENE | 2 | 71400 | 149940 | **71 400** |
| 2 | LOUANGE CASTELETS | 12 | 72100 | 151370 | 72 081 |
| 3 | LADY BIRD JENILAT | 1 | 71400 | 149900 | 71 381 |
| 4 | LIBERTINE DJOB | 10 | 71900 | 151060 | 71 933 |
| 5 | LOU DU DONJON | 7 | 71700 | 150530 | 71 681 |

`tempsObtenu / distance` **reproduit** `reductionKilometrique` à l'arrondi près.
Ce sont donc les performances **de la course elle-même**, mesurées pendant son
déroulement.

**Preuve statistique indépendante** : la corrélation intra-course entre
`reductionKilometrique` et le rang d'arrivée atteint **ρ = 0,984** sur 15 courses où la
variable est renseignée. Une variable qui prédit une course avec ρ = 0,98 n'est pas un
prédicteur : c'est le résultat.

**Conséquence** : `reductionKilometrique` et `tempsObtenu` sont **INTERDITS** dans toute
formule de pronostic. Ils sont postérieurs au départ. Leur usage constituerait
l'**information obtenue après la limite autorisée**, que le §6.5 du document de référence
interdit explicitement.

**Portée de l'interdiction** : ces deux champs ne sont pas utilisés par le moteur IA
actuel (vérifié : `scoreRecord` lit `p.record`, pas `reductionKilometrique` du
participant courant). **Aucun défaut de production n'est donc en cause ici.** La
constatation concerne l'**exploitabilité du corpus**, pas la correction du code.

## 4.2 — Fuite n° 2 : la `musique` inclut parfois la course courante

**MESURÉ.** Sur 329 participations ayant à la fois une arrivée et une musique, le
**premier élément** de la musique est égal à la place d'arrivée de la course courante
dans **40 cas, soit 12,2 %**.

Exemple : `LERIKA DU CHENE`, arrivée **2e**, musique `6a6a4a4m1a6a6a` → premier élément
**6** ≠ 2. Pas de fuite sur ce cas.

Contre-exemple : `LADY BIRD JENILAT`, arrivée **1re**, musique `1a7aDa4aDaDa3a` → premier
élément **1** = arrivée. Fuite probable.

**Interprétation retenue — INCERTAIN** : il peut s'agir d'une fuite réelle (la musique
aurait été rafraîchie après la course) ou d'une **coïncidence** (une musique commence par
« 1 » dans bien des cas). Avec 12,2 % et un test naïf, **je ne peux pas trancher**.

**Décision de méthode** : je **n'utilise pas** le premier élément de la musique dans les
mesures du §5. Le signal « dernière performance » y est testé mais son résultat est
marqué **CONTAMINÉ**.

## 4.3 — Fuite n° 3, écartée : la cote

**Testé.** La cote `dernierRapportDirect` est-elle la cote finale (post-départ) ?
**NON, et c'est vérifié autrement** : `dernierRapportDirect` et `dernierRapportReference`
diffèrent sur 410 des 431 participations où les deux existent (§7.2). Si les deux étaient
post-course, elles seraient identiques. Elles ne le sont pas.
**Le corpus porte donc bien des cotes d'AVANT-COURSE.** C'est ce qui rend le §5 et le §6
légitimes.

---

# 5. ÉTUDE 1 — Importance INDIVIDUELLE de chaque information

## 5.1 — Protocole

Pour chaque course, on calcule la corrélation de Spearman **intra-course** entre le signal
et le rang d'arrivée (1 = meilleur). Le signe est **orienté** pour que « positif » signifie
toujours « va dans le sens de la performance ». On agrège sur les courses.

Pourquoi Spearman intra-course et pas une corrélation globale : la corrélation globale
serait dominée par les différences **entre** courses (un lot faible, un lot fort). Ce qui
nous intéresse est la capacité à **classer à l'intérieur d'une course**.

## 5.2 — Résultats MESURÉS

| Signal | Courses | ρ moyen | ρ médian | ρ > 0 |
|---|---|---|---|---|
| **Cote de référence** (bas = bon) | 40 | **0,406** | 0,443 | 33/40 |
| **Cote courante** (bas = bon) | 40 | **0,398** | 0,397 | 35/40 |
| Gains année en cours (haut = bon) | 40 | 0,279 | 0,317 | 32/40 |
| Gains carrière (haut = bon) | 40 | 0,190 | 0,167 | 31/40 |
| Nombre de victoires (haut) | 37 | 0,075 | 0,088 | 22/37 |
| Nombre de places (haut) | 40 | 0,043 | 0,063 | 23/40 |
| Nombre de courses (haut) | 40 | **−0,019** | −0,000 | 19/40 |
| Âge | 14 | 0,262 | 0,296 | 12/14 |
| Corde (bas = bon) | 12 | −0,060 | −0,150 | 5/12 |
| Poids (bas = bon) | 4 | −0,068 | −0,035 | 2/4 |
| *Réduction km* | 15 | *0,984* | — | **REJETÉ §4.1** |

## 5.3 — Lecture

**Un seul signal franchit nettement le seuil de l'utilité : la cote** (courante ou de
référence), avec ρ ≈ 0,40 et une régularité de 33-35 courses sur 40. C'est un résultat
attendu — le marché agrège de l'information — mais il est **mesuré sur ce corpus**, pas
supposé.

**Deux signaux sont faibles mais réels** : gains année (0,279) et gains carrière (0,190),
avec une régularité de 31-32/40. Ils portent une information, mais nettement moins.

**Trois signaux sont statistiquement nuls** (ρ < 0,10, régularité ≈ 50 %) : nombre de
victoires, nombre de places, nombre de courses. **Le nombre de courses est même
légèrement négatif** : sur cet échantillon, un cheval très couru n'est pas meilleur.

**Deux signaux sont non concluants par manque de données** : corde (27 % de couverture,
ρ négatif) et poids (4 courses exploitables seulement).

## 5.4 — Redondance avec les 19 critères existants — POINT CRITIQUE

Le §6.4 exige d'étudier la **redondance** de chaque information PMU avec les 19 critères.
Je dois donc confronter le tableau §5.2 au moteur existant.

**MESURÉ dans `ia_pronostic_engine.dart` :**

| Signal PMU | Critère IA qui le consomme déjà | Poids | Verdict |
|---|---|---|---|
| Cote courante | **D — `cote`** (`_scoreCote`, `:604`) : `95 − 28·ln(cote)` | **0,08** | **DÉJÀ EXPLOITÉ** |
| Cote de référence | **R — `mouvCote`** via `MouvementCote.scoreIA` | **0,06** | **DÉJÀ EXPLOITÉ** |
| Gains carrière | **B — `gains`** (`_scoreGains`, `:565`) : `gains/maxGains` | **0,13** | **DÉJÀ EXPLOITÉ** |
| Gains année | **Q — `progression`** (`scoreProgression`) | **0,03** | **DÉJÀ EXPLOITÉ** |
| Nombre de victoires | **F — `victoires`** : `nbVictoires × 22` | **0,04** | **DÉJÀ EXPLOITÉ** |
| Nombre de places | **E — `constance`** (`_scoreConstance`, musique) | 0,09 | **PARTIELLEMENT** |
| Corde | **S — `placeDepart`** | **0,03** | **DÉJÀ EXPLOITÉ** |
| Poids | **P — `poidsRel`** | **0,03** | **DÉJÀ EXPLOITÉ** |

**C'est le résultat le plus important de cette section, et il est défavorable au projet
tel qu'il était formulé.**

> **Les 4 signaux les plus prédictifs du corpus PMU (cote, cote de référence, gains
> carrière, gains année) sont DÉJÀ tous consommés par le moteur IA, pour un poids cumulé
> de 0,08 + 0,06 + 0,13 + 0,03 = 0,30.**

Il n'existe donc **pas** de « richesse PMU inexploitée » sur les variables qui prédisent.
Les variables PMU non exploitées (nombre de courses, nombre de places isolé, avis
d'entraîneur, déferrage, œillères) sont précisément celles dont le §5.2 montre qu'elles
ne prédisent **rien** ou presque.

**Formulation rigoureuse, et c'est celle que je retiens** : le PMU n'apporte pas
d'information **nouvelle sur les variables prédictives** ; il apporte un **même signal
mesuré à un instant plus tardif**. Ce n'est pas la même chose, et c'est là que réside le
seul gain possible (voir §6.5).

---

# 6. ÉTUDE 2 — Importance RELATIVE : apport marginal au-delà de la cote

## 6.1 — Pourquoi cette étude est la seule qui décide

Le §5 mesure la corrélation de chaque signal **avec** le résultat. Mais deux signaux
corrélés au résultat sont souvent corrélés **entre eux**. Ajouter un signal déjà contenu
dans la cote n'apporte rien : c'est la **double comptabilisation**, biais n° 1 du §6.5.

La seule question opérationnelle est donc : **quel gain de classement obtient-on en
ajoutant ce signal À la cote ?**

## 6.2 — Protocole

Base : classement par **z-score de la cote** (standardisation intra-course ; plus bas =
meilleur). Puis, pour un signal candidat, on calcule
`score = z(cote) − w · z(signal)`, avec `w = 0,30`. On mesure ensuite le taux de
**Top-1** (le cheval classé 1er gagne) et de **Top-3** (le cheval classé 1er est dans les
trois premiers). Référence = `w = 0`, cote seule.

## 6.3 — Résultats MESURÉS (41 courses)

| Signal ajouté | Top-1 | Top-3 | Verdict |
|---|---|---|---|
| **Aucun (cote seule)** | **39,0 %** | **68,3 %** | référence |
| Corde | 41,5 % | 70,7 % | **+2,5 / +2,4 pt — non concluant (n faible, 27 % couverture)** |
| Cote de référence | 39,0 % | 65,9 % | **0 / −2,4 pt — REDONDANT avec la cote** |
| Avis entraîneur | 34,1 % | 65,9 % | **−4,9 / −2,4 pt — DÉGRADE** |
| Gains année | 31,7 % | 65,9 % | **−7,3 / −2,4 pt — DÉGRADE** |
| Gains carrière | 31,7 % | 56,1 % | **−7,3 / −12,2 pt — DÉGRADE** |
| Dernière perf musique | 29,3 % | 58,5 % | **−9,7 / −9,8 pt — DÉGRADE (et contaminé §4.2)** |
| Taux victoire V/C | 29,3 % | 53,7 % | **−9,7 / −14,6 pt — DÉGRADE** |
| Nombre de places | 26,8 % | 48,8 % | **−12,2 / −19,5 pt — DÉGRADE** |
| Nombre de victoires | 24,4 % | 48,8 % | **−14,6 / −19,5 pt — DÉGRADE** |

## 6.4 — Lecture, et elle est sévère

**AUCUN signal PMU n'améliore le classement par la cote.** Tous, sauf la corde (non
concluante) et la cote de référence (neutre), le **dégradent** de 5 à 20 points.

Ce résultat n'est pas une opinion : c'est une mesure sur 41 courses. Il s'explique
mécaniquement. La cote est un agrégateur d'information de marché ; les autres variables
sont des **approximations bruitées** des mêmes faits. Les injecter revient à ajouter du
bruit à un estimateur déjà bon.

**Sensibilité au poids `w`** — MESURÉ, avec « gains année » :

| `w` | Top-1 | Top-3 |
|---|---|---|
| 0,0 | 39,0 % | 68,3 % |
| 0,1 | 34,1 % | 65,9 % |
| 0,2 | 34,1 % | 65,9 % |
| 0,3 | 31,7 % | 65,9 % |
| 0,5 | 26,8 % | 65,9 % |
| 0,8 | 22,0 % | 58,5 % |
| 1,2 | 19,5 % | 58,5 % |

La dégradation est **monotone** en `w`. Il n'existe **aucun intervalle** où le signal
améliore le classement. Ce n'est donc pas un problème de réglage : c'est un problème de
**pertinence du signal**.

## 6.5 — Étude 3 — Importance GLOBALE du PMU par rapport au pronostic IA

**Ne peut PAS être mesurée sur ce corpus** : aucun pronostic DATAHIPPIQUE n'y figure
(§3.4), et le dépôt `DepotPronosticsExternes` n'en contient aucun sur disque (§2, Q1).

**Ce que la mesure du §6.4 permet néanmoins d'affirmer, rigoureusement et sans extrapoler :**

> **Si le Pronostic IA + PMU doit s'appuyer sur les informations PMU du corpus, l'optimum
> mesuré est de ne PAS les utiliser pour modifier le classement — à l'exception de la
> cote, déjà exploitée à 0,08 par le critère D.**

**Cette conclusion heurte le projet, et je le dis sans la contourner.** Le §6.3 du document
de référence demande « dans quelle mesure les informations PMU peuvent modifier le
classement initial ». Ma réponse mesurée est : **très peu, et pas par les variables
disponibles ici.**

**Mais elle ne condamne pas le projet**, pour une raison que le §5.4 a isolée et qu'il
faut énoncer précisément :

> **Le corpus ne contient qu'UN instant de cote.** Or le §6.3 ne demande pas « la cote
> est-elle prédictive » (elle l'est, et l'IA le sait déjà), mais « **ce qui a changé
> depuis le pronostic initial** apporte-t-il quelque chose ». Le corpus ne peut pas
> répondre à cette question, parce qu'il n'a pas de série temporelle.

**La valeur du PMU n'est donc pas dans la variable, elle est dans l'INSTANT.** Le PMU
mesure à T−10 ce que l'IA a mesuré à T−3 h. C'est cette **fraîcheur** qui constitue le
seul apport démontrable — et elle n'est **pas mesurable** avec les données actuelles.

## 6.6 — Ce que je refuse de faire

Je refuse d'écrire : « le PMU apporte X % ». Aucune mesure de ce document ne le soutient.
Je refuse également d'écrire : « le PMU ne sert à rien ». Le corpus ne contient pas
l'information nécessaire pour le conclure.

**Position exacte de cette étude** : le PMU **n'apporte pas d'information nouvelle sur les
variables qu'il publie** ; il peut apporter une information **temporellement plus récente
sur ces mêmes variables** ; cette plus-value temporelle est **le seul objet qui mérite une
formule**, et elle **n'est pas encore mesurable**.

---

# 7. Traitement des NEUF biais exigés au §6.5

## 7.1 — Double comptabilisation des informations déjà exploitées

**MESURÉ et traité au §5.4.** Les quatre signaux prédictifs sont déjà consommés pour un
poids cumulé de **0,30** sur 1,26 (soit 23,8 % de la somme des poids). Toute formule qui
les réinjecterait avec un coefficient positif créerait une **double comptabilisation
mécanique**.

**Règle proposée — PROPOSITION** : toute information dont le critère IA correspondant a un
poids `w_i > 0` ne peut recevoir de coefficient d'ajustement **que si l'on démontre un
apport marginal positif** (§6.4). Sur ce corpus, **aucune** ne le démontre.

## 7.2 — Biais du critère R

**MESURÉ, et il est massif.** Sur 431 participations où cote et référence existent :

| Statistique | Valeur |
|---|---|
| Écart relatif moyen `(cote − ref) / ref` | **+23,15 %** |
| Écart relatif médian | **+2,63 %** |
| Écart-type | **72,22 %** |
| `|écart| ≥ 10 %` | **344 / 431 (79,8 %)** |
| `|écart| ≥ 20 %` | **271 / 431 (62,9 %)** |
| `écart = 0` | **21 / 431 (4,9 %)** |

**Lecture.** La médiane (+2,63 %) et la moyenne (+23,15 %) divergent d'un facteur 9 :
la distribution est **fortement asymétrique à droite**, tirée par des cotes de référence
très basses (chevaux à 1,1 puis 5,0). L'écart-type de 72 % montre que le « mouvement » est
**extrêmement dispersé**.

**Conséquence sur le critère R.** `MouvementCote.scoreIA` applique un barème **en paliers
fixes** (±10 %, ±20 %, ±40 %) sur `variationPct`. Avec un écart-type de 72 %, la majorité
des chevaux tombe dans les paliers extrêmes (90 ou 15) plutôt que dans le neutre. **Le
critère sature.** Ce n'est pas un défaut de formule : c'est un **effet de distribution**
que le barème ne prévoyait pas.

**Ce que je propose — PROPOSITION** : ne pas toucher au barème (protégé). Mais dans la
formule ligne 2, **ne pas réinjecter le mouvement de cote**, déjà porté par le critère R
à 0,06 et déjà saturé. Le réinjecter doublerait un signal déjà extrême.

**Biais de comparaison initial/T−10 — RAPPEL, non mesurable ici.** Le document de
référence (§6.1) note que le pronostic du matin a R = 50 (neutre, hors fenêtre) tandis que
le pronostic T−10 a R actif. **Les deux pronostics ne sont donc pas calculés sur la même
échelle de critère.** Ce biais est **structurel et certain** ; il est seulement
**non quantifiable** sans série temporelle. **La formule doit le neutraliser
explicitement** (§8.3).

## 7.3 — Normalisation relative des scores

**MESURÉ** (`ia_pronostic_engine.dart:226-244`). `_normaliserScores` est un **mélange**,
pas un min-max pur :

```
ratioNorme = n ≤ 6 ? 0,40 : n ≤ 12 ? 0,60 : 0,75
score[k]   = norme[k] · ratioNorme + brut[k] · (1 − ratioNorme)
norme[k]   = ((brut[k] − min) / (max − min)) · 100
```

avec sortie immédiate si `n < 3` ou `range ≤ 1,0`.

**Trois conséquences, toutes mesurables dans le code :**

1. **Les scores sont relatifs à la course.** Ajouter un cheval modifie le min et le max,
   donc **tous** les scores. Un score n'a de sens que **dans sa course**.
2. **Les scores sont interdépendants — c'est le biais n° 4.** Améliorer un cheval abaisse
   mécaniquement les autres, à formule constante.
3. **Les scores ne sont pas comparables entre instants.** Le score T−10 d'un cheval ne se
   compare pas à son score du matin, car `min` et `max` ont changé.

**Règle proposée — PROPOSITION** : la formule ligne 2 doit opérer sur les **scores bruts**
(avant normalisation), jamais sur les scores affichés. Le §3.2 du document de référence
l'exige déjà pour l'attribution des auras ; je l'étends ici au calcul de l'ajustement.
**Deux échelles ne doivent jamais être mélangées** — c'est exactement ce que le §5 des
dernières précisions demandait.

## 7.4 — Effets indirects sur les autres chevaux

Conséquence directe du §7.3. **MESURÉ dans le code** : le commentaire BL1-A19
(`:390-401`) documente qu'à somme de poids 1,26 un score composite peut dépasser 100, et
qu'après `clamp()` la somme passe à 1,00 avec un décalage mesuré d'environ **+7 points par
cheval, l'ordre restant identique**.

**Traitement proposé — PROPOSITION, et il répond au cas d'aura du §3.1 :**

Soit `Δa_i` l'ajustement **propre** appliqué au cheval `i` (la seule grandeur que la
formule calcule), et `Δr_i` la variation de son **rang**. L'aura se décide sur `Δa_i`
seul, jamais sur `Δr_i`. Un cheval dont `Δa_i > 0` mais `Δr_i > 0` (il recule) a un
**ajustement propre positif** et un **déplacement relatif défavorable** : il ne reçoit
**aucune aura orange**, conformément à la décision de l'utilisateur. La distinction est
donc **calculable** : elle est exactement `Δa_i` vs `Δr_i`, et non une inférence sur le
score affiché.

## 7.5 — Divergence des formules de confiance (réserve R-M1)

**MESURÉ : il existe DEUX formules de confiance, non identiques.**

| Site | Formule | Base | Plafond |
|---|---|---|---|
| `ia_pronostic_engine.dart:826-855` (`genererPronostic`) | `40 + scoreBrut·0,55`, puis facteur variance `(variance/150).clamp(0,70,1,05)`, puis facteur calibration | 40 | 95 |
| `zt_models.dart:1396-1440` (`ZtCourse.confianceIA`) | `40 + scoreBrut·0,55`, puis facteur calibration `(calib/50).clamp(0,85,1,10)` | 40 | 95 |

`scoreBrut = qualiteFavori(0,40) + dominance(0,40) + cohesionTop3(0,20)` est **identique**
dans les deux. La différence est que la première applique **en plus** un facteur de
variance du champ, que la seconde n'applique pas.

**Ce n'est PAS une divergence de formule de base** : c'est un **facteur supplémentaire**
sur un seul des deux chemins. Deux courses identiques peuvent donc afficher deux
confiances différentes selon l'écran appelant. **C'est la réserve R-M1, et elle est
confirmée.**

**Traitement dans la formule ligne 2 — PROPOSITION** : la ligne 2 **ne doit pas dépendre
de la confiance** tant que R-M1 n'est pas arbitrée. Sinon elle hériterait de l'ambiguïté.
Je renvoie R-M1 au chantier 56 sans la trancher, comme le document de référence l'exige.

## 7.6 — Risque de surajustement

**MESURÉ au §6.4** : la dégradation est monotone en `w`. Le surajustement n'est donc pas
un risque théorique, il est **observé** dès `w = 0,1`. Toute formule à coefficient positif
sur ces variables **surajuste**.

## 7.7 — Risque de privilégier excessivement les favoris

**MESURÉ et il est réel** : le classement par la cote est **par construction** le
classement des favoris. Toute formule qui s'appuie sur la cote **reproduit le classement
des favoris**. C'est exactement ce que le §6.3 interdit de faire.

**Ce que cela implique pour la formule** : elle ne peut pas être un classement par la cote.
Elle doit être un **écart au classement IA**, ce qui est une autre construction (§8).

## 7.8 — Risque de dégrader un pronostic initial pertinent

**Non mesurable sur ce corpus** (pas de pronostic IA dans le corpus, pas de DATAHIPPIQUE).
**Traitement proposé — PROPOSITION** : la formule doit comporter un **mécanisme
d'inhibition**. Si l'ajustement demandé est inférieur à un seuil `θ`, on n'ajuste **pas**
et la ligne 2 reproduit la ligne 1. C'est la seule protection **structurelle** contre ce
risque, indépendante de la qualité des coefficients.

## 7.9 — Risque d'utiliser des informations postérieures à la limite

**DÉJÀ OBSERVÉ DANS LE CORPUS — §4.1 et §4.2.** Deux champs sur quarante sont contaminés
(`reductionKilometrique`, `tempsObtenu`) et un troisième est suspect (`musique`).

**Traitement — PROPOSITION, et c'est une règle dure :** la formule doit être alimentée
**exclusivement** par des champs dont l'instant d'observation est **antérieur au départ**,
et cet instant doit être **prouvé** par notre horloge, non déclaré par la source. C'est
exactement le contrat déjà écrit dans `DepotPronosticsExternes` (`kPreuveAcquisitionAvantDepart`,
`kPreuveDepartInconnu`). **Je propose de réutiliser cette preuve plutôt que d'en inventer
une seconde.**

---

# 8. FORMULE PROPOSÉE — PROPOSITION (aucun coefficient n'est validé)

## 8.1 — Principe : une formule d'INHIBITION, pas d'amplification

Puisque aucune variable PMU disponible n'améliore le classement (§6.4), la seule formule
honnête est celle qui **limite** l'ajustement au strict nécessaire.

```
Δ_i = α · Σ_k  c_k · sat_k( v_k,i )
```

où :

| Symbole | Définition | Valeur proposée | Justification |
|---|---|---|---|
| `Δ_i` | ajustement propre du cheval `i`, en points de score brut | — | grandeur à calculer |
| `α` | **coefficient global d'influence PMU** | **0,25** | **PROPOSITION**, voir §8.2 |
| `c_k` | coefficient de l'information `k` | voir §8.3 | **PROPOSITION**, voir §8.3 |
| `v_k,i` | valeur normalisée intra-course de l'information `k` | z-score | évite l'échelle absolue |
| `sat_k` | saturation douce | `tanh` | borne l'effet des extrêmes (§7.2) |

## 8.2 — Justification de α = 0,25

**`α` est le seul coefficient qui ne peut pas être mesuré ici**, faute du pronostic IA
initial dans le corpus (§6.5). Je le construis donc par **argument borné**, et je le
déclare comme tel.

- **Borne haute, rejetée** : `α = 1` donnerait au PMU un poids égal au pronostic IA.
  Rejeté : le §6.7 du document de référence interdit de reproduire le classement des
  favoris, et le §6.4 mesuré montre que le PMU **dégrade**.
- **Borne basse, rejetée** : `α = 0` annulerait le chantier. Rejeté : le §6.5 identifie
  un apport **temporel** réel, non mesuré ici mais non nul.
- **Valeur retenue, `α = 0,25`** : elle borne l'effet PMU à **25 % de l'écart-type** des
  scores bruts de la course. Un cheval ne peut donc pas être déplacé de plus d'un quart
  de la dispersion du champ par le seul PMU.

**Cette justification est un argument, pas une preuve.** Elle doit être **révisée** dès
qu'un corpus avec pronostic IA existera. Je le dis explicitement.

## 8.3 — Coefficients par information, et leur justification mesurée

| Information | `c_k` proposé | Justification **mesurée** |
|---|---|---|
| **Cote courante** | **0,00** | Déjà portée par le critère D (0,08). Apport marginal nul (§6.4, corde exceptée). **Double comptabilisation interdite (§7.1).** |
| **Cote de référence** | **0,00** | Déjà portée par le critère R (0,06). Apport marginal mesuré : **0 / −2,4 pt** (§6.3). Redondant. |
| **Mouvement de cote (variation)** | **0,00** | Barème R **saturé** par une dispersion d'écart-type 72,22 % (§7.2). Réinjecter doublerait un signal déjà extrême. |
| **Gains carrière** | **0,00** | Déjà porté par le critère B (**0,13**, le plus lourd). Apport marginal **−7,3 / −12,2 pt** (§6.3). |
| **Gains année** | **0,00** | Déjà porté par Q (0,03). Apport marginal **−7,3 / −2,4 pt**, monotone en `w` (§6.4). |
| **Nombre de victoires** | **0,00** | Déjà porté par F (0,04). ρ = 0,075 (nul) et apport marginal **−14,6 pt**. |
| **Nombre de places** | **0,00** | ρ = 0,043 (nul), apport marginal **−12,2 pt**. |
| **Nombre de courses** | **0,00** | ρ = **−0,019** (négatif). Aucun apport. |
| **Corde** | **0,00** | Déjà porté par S (0,03). Couverture 27 %, +2,5 pt sur 12 courses : **non concluant**, insuffisant pour un coefficient. |
| **Avis entraîneur** | **0,00** | Mesuré pour la première fois ici : apport marginal **−4,9 pt**. |
| **Déferrage / œillères** | **0,00** | **Non mesuré** (couverture insuffisante). Aucun coefficient sans mesure. |
| **Enjeux / masses** | **0,00** | **Non collectés** (grep du chantier 63 : aucune occurrence). |
| **Classement DATAHIPPIQUE** | **0,00** | **Aucun corpus de référence** (§3.4, §6.5). Non mesurable ⇒ pas de coefficient. |
| **Réduction km / temps** | **INTERDIT** | **Post-course** (§4.1, ρ = 0,984). Information après la limite. |

**Conséquence assumée : tous les `c_k` valent 0,00.** Ce n'est pas un abandon : c'est le
résultat honnête de la mesure. Une formule dont tous les coefficients sont nuls donne
`Δ_i = 0`, donc **la ligne 2 reproduit la ligne 1**. C'est exactement ce que le §6.5
mesure comme optimal sur ces données.

## 8.4 — La seule composante que je maintiens, et pourquoi

Il reste **une** grandeur que le corpus ne peut pas invalider, parce qu'il ne la contient
pas : **la fraîcheur**. Elle ne porte pas sur *quelle* information, mais sur *quand* elle
a été observée.

```
F_k,i = 1              si l'information k du cheval i a été acquise à T−10
      = 0              sinon
```

**Règle proposée — PROPOSITION :** aucune information ne peut recevoir `c_k > 0` si sa
preuve d'acquisition avant départ n'est pas établie. **Ce n'est pas un coefficient, c'est
un filtre d'admission.** Il réutilise `kPreuveAcquisitionAvantDepart` (§7.9).

## 8.5 — Traitement des données manquantes, contradictoires, extrêmes

| Cas | Traitement proposé |
|---|---|
| **Donnée manquante** | `z = 0` (neutre). **Jamais** de remplacement par une moyenne de champ : le §7.3 interdit d'inventer. Le cheval n'est ni pénalisé ni favorisé. |
| **Donnée contradictoire** | Non traitée par la formule. Les informations sont **indépendantes** dans la somme ; une contradiction se traduit par des `z` de signes opposés qui se compensent. **Aucun arbitrage caché.** |
| **Valeur extrême** | `sat_k = tanh(z)` : borne dans `]−1, +1[`, donc **aucune valeur ne peut dominer**. Répond au §7.2 mesuré (écart-type 72 %). |

## 8.6 — Attribution directe / indirecte — méthode exacte

**C'est la réponse au point 12 de l'inventaire des points ouverts et au cas d'aura du §3.1.**

Pour chaque cheval `i`, après application de la formule, on dispose de :

- `Δ_i` = ajustement **propre** (calculé par la formule, sur score **brut**) ;
- `rang_avant(i)` et `rang_après(i)`, donc `Δr_i = rang_avant − rang_après`.

**Règle d'attribution, sans ambiguïté :**

| Condition | Aura |
|---|---|
| `Δ_i > +θ` **et** `rang_après < rang_avant` | **JAUNE** — progression propre et relative concordantes |
| `Δ_i < −θ` **et** `rang_après > rang_avant` | **ORANGE** — recul propre et relatif concordants |
| `Δ_i > +θ` **mais** `rang_après ≥ rang_avant` | **AUCUNE** — progression propre, recul relatif : cas du cheval n°8 de l'utilisateur |
| `Δ_i < −θ` **mais** `rang_après ≤ rang_avant` | **AUCUNE** — recul propre, progression relative |
| `|Δ_i| ≤ θ` | **AUCUNE** — mouvement dû aux autres chevaux |
| `Δ_i ≠ 0` **mais** `rang_après = rang_avant` | **AUCUNE** — changement de score sans changement de position |

**`θ` proposé : 0,5 point de score brut** — PROPOSITION. Justification : en dessous, le
déplacement est inférieur à l'arrondi d'affichage (`toStringAsFixed(0)`), donc invisible
et non vérifiable par l'utilisateur.

**Ce que cette table garantit, et c'est exactement la demande :** aucune aura ne peut être
attribuée à un mouvement provoqué par les ajustements d'**autres** chevaux. Le cas où un
cheval monte en score brut mais recule au classement produit **zéro aura**, pas une aura
orange.

## 8.7 — Exemple chiffré

Course à 8 partants. Trois chevaux reçoivent un ajustement propre :

| Cheval | Score brut avant | `Δ_i` | Score brut après | Rang avant | Rang après | `Δr_i` | Aura |
|---|---|---|---|---|---|---|---|
| 5 | 78,0 | +2,1 | 80,1 | 2 | 2 | 0 | **AUCUNE** (score change, rang non) |
| 8 | 74,5 | +1,8 | 76,3 | 3 | 4 | −1 | **AUCUNE** (progression propre, recul relatif — cas n°8) |
| 3 | 71,2 | −2,4 | 68,8 | 4 | 6 | −2 | **ORANGE** (recul propre et relatif concordants) |

Le cheval 8 **monte de 1,8 point** et **recule d'un rang** : il ne reçoit **aucune aura**.
C'est la distinction mathématique exigée : `Δ_i = +1,8` contre `Δr_i = −1`.

## 8.8 — Protocole de validation (à exécuter quand le corpus existera)

1. Constituer un corpus avec, pour chaque course : pronostic IA figé à T−3 h, cotes à
   T−3 h **et** à T−10, arrivée officielle.
2. Calculer `Δ_i` selon §8.1.
3. Comparer trois classements : ligne 1 seule, ligne 1 + `Δ`, ligne 1 + `Δ` avec `α = 0`.
4. Critère d'acceptation : la ligne 2 doit être **strictement meilleure** que la ligne 1
   sur le Top-1 et le Top-3, avec un test **apparié** (McNemar) et `p < 0,05`.
5. **Si le critère n'est pas atteint, la formule doit être rejetée** — et la ligne 2
   reproduira la ligne 1 avec un commentaire explicite.

**Aucune de ces cinq étapes n'est réalisable aujourd'hui.** Je le déclare plutôt que de
produire des coefficients décoratifs.

---

# 9. Limites déclarées

## 9.1 — Limite d'échantillon, chiffrée

**41 courses.** Pour un Top-1 à 39 %, l'intervalle de confiance à 95 % est d'environ
**±15 points** (erreur-type `√(0,39·0,61/41) ≈ 7,6 %`, soit ±14,9 %). Les écarts du §6.3
(de −2,4 à −19,5 points) sont donc, pour les plus petits, **dans le bruit**.

**Ce qui reste solide malgré cela** : la **monotonie** de la dégradation en `w` (§6.4) et
le **sens** de tous les effets. Un résultat qui se répète sur 7 valeurs de `w` n'est pas
un artefact d'échantillonnage.

**Ce qui n'est PAS solide** : la valeur exacte de chaque écart, et **la corde** (+2,5 pt
sur 12 courses) qui ne doit **surtout pas** être lue comme un gain.

## 9.2 — Limite de couverture

- 5 dates, 13 hippodromes, 6 disciplines. **Aucune saison complète**, aucune variation
  de terrain exploitée (`typePiste` = `null` dans le manifeste pour toutes les courses).
- 27 % de couverture sur la corde, 72,8 % sur les arrivées.
- **Aucun pronostic IA, aucun pronostic DATAHIPPIQUE.**

## 9.3 — Limite de statut

Aucun coefficient du §8 n'est validé. `α = 0,25` est un **argument**, pas une mesure.
Les `c_k = 0` sont, eux, **mesurés** — c'est la seule partie du §8 qui a une preuve.

## 9.4 — Limite d'indépendance

Cette étude a été produite sans accès à la proposition de l'autre IA. **Je n'ai échangé
aucun coefficient ni aucune formule.** Conformément au §6.7 du document de référence,
elle est présentée seule et attend la confrontation.

---

# 10. Reproductibilité

Toutes les mesures de ce document sont recalculables depuis le dépôt, sans réseau :

| Mesure | Source | Commande de principe |
|---|---|---|
| Corpus | `test/fixtures_corpus/manifest.json` | lecture JSON |
| Complétude §3.3 | 44 fichiers `*_participants.json` | comptage de champs |
| Fuite §4.1 | `tempsObtenu / distance` vs `reductionKilometrique` | comparaison |
| ρ §5.2 | Spearman intra-course | Python `statistics` |
| Apport marginal §6.3 | z-score + `w` | Python `statistics` |
| Biais R §7.2 | `(cote − ref)/ref` | Python `statistics` |
| Poids et formules | `ia_pronostic_engine.dart`, `ia_memory_models.dart` | lecture de code |

**Aucune valeur de ce document n'est reprise d'un commentaire de code sans vérification
directe.** Les commentaires ont servi de **pistes**, jamais de preuves.

---

# 11. Conclusion

1. **Le corpus existe** (44 courses, 471 participations) mais n'était pas référencé.
   L'étude n'est donc **pas entièrement théorique** — contrairement à ce que le §6.11
   laissait prévoir.
2. **Deux fuites temporelles** ont été trouvées dans le corpus. Sans ce contrôle, la
   réduction kilométrique aurait produit un « prédicteur » à ρ = 0,984.
3. **Un seul signal prédictif** : la cote (ρ ≈ 0,40). Il est **déjà exploité** par l'IA
   (critère D, 0,08).
4. **Les quatre signaux prédictifs sont tous déjà exploités** par les 19 critères, pour
   un poids cumulé de **0,30**.
5. **Aucun signal PMU n'améliore** le classement par la cote : ils le dégradent tous de
   5 à 20 points, de façon **monotone** en poids.
6. **La valeur du PMU n'est pas dans la variable, elle est dans l'instant.** C'est la
   seule hypothèse qui reste ouverte, et elle **n'est pas mesurable** avec les données
   actuelles.
7. **La formule proposée est une formule d'inhibition** : `α = 0,25`, tous les
   `c_k = 0,00`, filtre d'admission par preuve temporelle, attribution d'aura par
   `Δ_i` vs `Δr_i`.
8. **Aucun coefficient n'est validé.** Le protocole du §8.8 doit être exécuté sur un
   corpus approprié, et la formule **rejetée** si le critère n'est pas atteint.

**Cette étude n'autorise aucun développement.** Elle ne modifie ni les 19 critères, ni les
poids, ni les seuils, ni aucun mécanisme protégé. Elle attend la confrontation avec
l'étude de l'autre IA et la décision de l'utilisateur.

---

**Fin de l'étude indépendante Genspark — point 6, chantier 56.**
Aucun code fonctionnel modifié. Aucune migration SQLite. Aucune formule intégrée au
moteur. Aucun push GitHub.
