# ARBITRAGES MATHÉMATIQUES — PRÉSENTATION INTÉGRALE
## Les onze arbitrages du §16 et ARB-57, avec les neuf éléments exigés

Date : 13 décembre 2026. Branche `main`. **Aucun de ces arbitrages n'est appliqué.**
Chaque fiche renvoie aux mesures du document `docs/RECHERCHE_MATHEMATIQUE_CHANTIER56.md`
et aux journaux versionnés de `outils/recherche_math/resultats/`.

**Avertissement de vocabulaire, exigé par la consigne.** Deux coefficients différents portent
le nom β dans ce projet, et les confondre serait une faute :

| Symbole | Où | Valeur | Rôle |
|---|---|---|---|
| **β (calibration softmax)** | §3, §7 de la recherche | **0,0620** | Pente de `pᵢ = softmax(β·Cᵢ)`, estimée par maximum de vraisemblance. C'est un paramètre **proposé**, non branché (ARB-A11) |
| **β (chantier 56)** | `controlerCourseT0`, formule `S` | **1** (figé, protégé) | Curseur entre « ignorer l'actualisation » (0) et « ignorer t₀ » (1) dans `Sᵢ = Bᵢ + β·[Cᵢ(t) − Cᵢ(t₀)] + λ·Eᵢ(t)` |

Ces deux β n'ont **ni la même unité, ni la même fonction, ni la même source**. Le β du chantier 56
reste à **1**, λ à **0**, et les 18 coefficients externes restent **désactivés**. Rien dans ce
document ne les modifie.

---

# ARB-A11 — Seuils comparés à une probabilité plutôt qu'à un score

### 1. Fonctionnement actuel
Le seuil d'un type de pari (`seuilSimpleGagnant 80`, `seuilGagnantPlace 50`, `seuilSimplePlace 65`,
`seuilCoupleGagnant 75`, `seuilCouplePlace 60`, `seuilTierce 35`) est comparé au **score affiché du
favori** dans `recommandation_pari_service.dart:372-425`. Ce score affiché vient de
`_normaliserScores` : `affiché = r·normé + (1 − r)·brut`, avec `r` = 0,40 (≤ 6 partants),
0,60 (7–12), 0,75 (≥ 13), et `normé = 100` pour le premier.
Quand le taux observé est sous la cible, `ajusterSeuil` relève le seuil de ±2 au plus par appel,
selon `Δseuil = (cible − taux) × 0,015`.

### 2. Anomalie démontrée `[MESURÉ]` `10_criteres.log`, `50_seuils_arb57.log`
**Le score affiché du premier monte quand le champ grandit, alors que sa fréquence de victoire baisse.**

| Partants | Courses | Affiché moyen du 1er | ≥ 80 (seuil SG) | Le 1er gagne |
|---|---|---|---|---|
| ≤ 6 | 125 | 78,9 | 47,2 % | **28,8 %** |
| 7–12 | 1 208 | 85,4 | 95,0 % | **24,8 %** |
| ≥ 13 | 1 201 | 90,7 | **100 %** | **18,1 %** |

À score affiché égal (tranche ≥ 85) : 33,3 % (≤ 6), 27,5 % (7–12), 18,1 % (≥ 13).
Pente de la fréquence de victoire par écart-type de score affiché : **−0,12 point [−1,88 ; +1,49]**.
**Le score affiché du favori ne prédit pas sa réussite.** Les seuils fixes comparés à ce score
sélectionnent donc en priorité les courses où l'IA a le moins de chances.

### 3. Solutions disponibles
- **(a) Garder tel quel.** Aucun risque, aucune amélioration : la boucle reste inopérante.
- **(b) Exprimer les seuils en probabilité** : `pᵢ = exp(β·Cᵢ) / Σⱼ exp(β·Cⱼ)`, β = 0,0620,
  `C` = score brut, somme sur les partants de la course.
- **(c) Exprimer les seuils en probabilité *et* recaler les cibles** (indissociable de ARB-RM4).

### 4. Preuves chiffrées
- Calibration de la décision : score/100 donne une **ECE de 36,33 points** ; `softmax(β·C)` donne
  **0,73 point**. `[MESURÉ]` `40_externes_probabilites_labo.log`
- Monotonie rétablie : probabilité moyenne du premier 36,3 % / 25,5 % / 17,8 % contre fréquences
  observées 28,8 % / 24,8 % / 18,1 %. L'ordre est correct ; **trop optimiste en petit champ**
  (125 courses : intervalle large). `[MESURÉ]`
- Seuils exprimés en probabilité : `p ≥ 0,15` → gagne 23,5 %, payé au Placé 49,8 % ;
  `p ≥ 0,25` → **29,5 % / 57,7 %** ; `p ≥ 0,40` → **38,5 % / 71,8 %**. La réponse est **monotone**,
  donc un seuil adaptatif possède enfin un point d'équilibre. `[MESURÉ]`
- À comparer aux seuils actuels : de 65 à 90, le taux de victoire des courses retenues passe de
  21,8 % à 20,4 % seulement. `[MESURÉ]`

### 5. Recommandation motivée
**Option (b), en premier, isolément de ARB-RM4.** C'est la **condition** de tout le reste :
sans une variable de décision monotone, aucun réglage de cible, aucun apprentissage de seuil ne
peut converger. La transformation est la seule qui (i) laisse le classement inchangé, (ii) somme
à 1 dans la course, (iii) décroît mécaniquement quand le champ grandit. Un seul paramètre, estimé
hors épreuve. La normalisation d'affichage peut rester en place : elle est monotone.

### 6. Effets sur les connaissances historiques
**Aucun recalcul.** Les seuils acquis sous l'ancienne règle restent ce qu'ils sont. Le changement
modifie *ce à quoi* le seuil est comparé ; il ne réécrit pas les décisions passées. Les taux
affichés dans les historiques conservent leur valeur d'origine.

### 7. Conséquences sur poids, seuils, apprentissages futurs
- **Poids** : inchangés. Les 19 poids ne dépendent pas de la variable de décision.
- **Seuils** : les six valeurs par défaut restent, mais leur **échelle change**. Une migration doit
  donc fixer une **date de rupture** et une conversion écrite (par exemple : conserver la valeur
  numérique et la réinterpréter comme probabilité, ou repartir des défauts).
- **Apprentissage** : la boucle `ajusterSeuil` peut enfin converger. Effet secondaire mesuré :
  `PoidsIndices` est calculé sur Δ1 = « favori dans les 3 premiers » (0,483 mesuré) ; il ne dépend
  pas de la variable de décision, donc pas de changement.

### 8. Risques
- Un seuil numériquement inchangé mais réinterprété sur une autre échelle **change silencieusement
  toutes les recommandations**. C'est le risque principal : il exige une migration explicite et testée.
- Petit champ (≤ 6 partants) : calibration **trop optimiste**, non corrigée faute de données (125 courses).
- La qualité de `p` reste celle du score brut : la probabilité ne crée pas d'information.
- La somme à 1 dans la course suppose que **tous** les partants sont connus ; un partant manquant
  biaise `p` vers le haut.

### 9. Fichiers concernés
`lib/services/ia_pronostic_engine.dart` (fonction pure à côté de `_appliquerNormalisation`,
`_normaliserScores`), `lib/services/recommandation_pari_service.dart:372-480`,
`lib/services/ia_memory_models.dart` (seuils par défaut l. 2278-2283, `ajusterSeuil` l. 2291),
`lib/services/recherche/variantes_mathematiques.dart` (`probabilitesVictoire`, non branchée).

---

# ARB-RM4 — Les cibles des seuils sont hors d'atteinte

### 1. Fonctionnement actuel
Cibles de taux de réussite : Simple Gagnant **30 %**, Simple Placé **35 %** ou **50 %** selon le
type, Gagnant+Placé **35 %**, Couplé Gagnant **45 %**, Couplé Placé **40 %**, Tiercé **35 %**
(les valeurs exactes sont dans `ia_memory_models.dart`). `ajusterSeuil` pousse le seuil vers le
haut tant que le taux est sous la cible.

### 2. Anomalie démontrée `[MESURÉ]` `50_seuils_arb57.log`
Les cibles sont **inatteignables dans les bornes** :
- Simple Gagnant : taux possible **20,4 % à 25,5 %** pour une cible de **30 %** ;
- Simple Placé : **46,7 % à 47,2 %** pour une cible de **50 %**.

Rejeu simplifié sur 72 jours : `seuilSimpleGagnant` 80 → **87,5** (butée haute 92) ;
`seuilSimplePlace` 65 → **67,6**. Conséquence pratique : un seuil qui monte ne rend pas le pari
plus sûr, il le rend **plus rare**, puis le fait disparaître au profit du type suivant de la cascade.

### 3. Solutions disponibles
- **(a) Garder les cibles.** Le seuil part en butée, la cascade se vide.
- **(b) Recaler chaque cible sur une valeur atteignable**, mesurée par la fréquence observée de la
  variable de décision retenue (ce qui suppose ARB-A11 traité d'abord).
- **(c) Supprimer la boucle** et figer les seuils à une valeur choisie une fois.

### 4. Preuves chiffrées
Cellules du tableau du §10.3 : taux de victoire des courses retenues par tranche de score affiché
15,4 % / 27,7 % / 21,7 % / 22,6 % / 20,0 % ; taux de paiement au Placé 53,8 % / 55,4 % / 46,7 % /
47,2 % / 45,8 %. Aucune cible de 30 % ou 50 % n'est accessible. `[MESURÉ]`

### 5. Recommandation motivée
**Option (b), et seulement après ARB-A11.** Recaler des cibles sur un score non monotone
n'aurait aucun sens : on ne peut pas viser un taux quand l'outil de mesure n'en est pas corrélé.
Une cible doit être fixée sur la **fréquence observée de la variable de décision**, avec une marge
inférieure à la fréquence maximale atteignable. Je ne propose pas de valeur chiffrée : elle dépend
de la distribution de `p` après ARB-A11, non mesurée sur les 125 courses de petit champ.

### 6. Effets sur les connaissances historiques
**Aucun recalcul.** Les seuils acquis restent. Le historique des taux affichés garde sa valeur.

### 7. Conséquences sur poids, seuils, apprentissages futurs
- **Poids** : aucun effet direct.
- **Seuils** : c'est le cœur du sujet. Si (a) est retenu, la boucle reste en butée et se vide.
  Si (b), la boucle peut se stabiliser.
- **Apprentissage** : la fixation de cibles atteignables est la **condition de non-divergence**.
  Une cible inatteignable produit une dérive monotone, pas un apprentissage.

### 8. Risques
- Recaler une cible **à la baisse** revient à accepter un taux de réussite plus faible : c'est un
  choix de produit, pas une correction technique. Il doit être explicite.
- Fixer une cible trop proche de la fréquence maximale rend la boucle instable (oscillation).
- Les 18 coefficients externes étant désactivés, la cible du Tiercé repose sur un modèle non enrichi.

### 9. Fichiers concernés
`lib/services/ia_memory_models.dart` (cibles et `ajusterSeuil`), `lib/services/recommandation_pari_service.dart`.

---

# ARB-A6 — Apprentissage : la règle actuelle est en butée, V6 est meilleure

### 1. Fonctionnement actuel
`_apprendreParGradient` (`ia_memory_service.dart:4371`), appelé par `enregistrerResultat` (l. 4076),
sur une fenêtre de 50 résultats. Récence `exp(-1,2·i/n)`, facteur de champ `log10(N)` clampé
[0,5 ; 1,4], poids des bons 1,0/0,6/0,5/0,3 et des mauvais 0,4/0,5/0,7/1,0. La **discrimination**
est `(moyenne des bons − moyenne des mauvais)/100`, **divisée par le nombre d'entrées**.
Pas `lr = 0,08·min(1, n/20)·(0,3 si n<30)`, momentum 0,3, facteurs par critère 1 / 0,5 / 0,4 / 0,3,
gel si corrélation ≥ 0,85. Puis `IaPoidsAdaptatifs.projeter` applique bornes individuelles et
part enrichie clampée [0,18 ; 0,40]. Somme brute des défauts : **1,26**.

### 2. Anomalie démontrée `[MESURÉ]` `30_apprentissage.log`
- **Les 19 discriminations moyennes sont négatives** (NA-06 confirmé sur données réelles).
  Leur corrélation avec la note moyenne du critère est **−0,909** : le signal mesure d'abord le
  **niveau moyen** de la note, pas son lien avec l'arrivée. Corrélation avec le pouvoir prédictif
  réel : 0,704 seulement.
- **En moins de 24 jours, les poids sont en butée et n'en bougent plus** : cote au plafond
  **40,00 %**, 15 critères à moins de 0,1 point de leur plancher. Variation quotidienne des poids :
  0,48 point en seconde moitié. **L'état final est fixé par les bornes, pas par les données.**
- Gel par corrélation : **2 470 gels** appliqués ; paire forme/constance à 0,876 en fin de rejeu.

### 3. Solutions disponibles
- **(a) Garder.** La règle actuelle **améliore** le pronostic (+3,07 pts sur les poids par défaut) — elle n'est pas nuisible.
- **(b) Corriger seulement les dénominateurs** (V3) — **dégrade** (voir ci-dessous).
- **(c) Gradient vrai** (V5) — meilleur, mais instable au pas actuel (26 points de poids par jour).
- **(d) Maximum de vraisemblance quotidien** (V6), projeté dans les bornes existantes.

### 4. Preuves chiffrées
Épreuve : 847 courses. Écarts appariés, intervalles à 95 % par **journées** :

| Comparaison | Δ 1er = gagnant (pts) | Δ concordance | Δ log-loss |
|---|---|---|---|
| V1 − V0 (règle actuelle contre défauts) | **+3,07 [+0,86 ; +5,11]** | +0,047 [+0,036 ; +0,056] | −0,099 [−0,119 ; −0,078] |
| **V3 − V1 (dénominateurs corrigés)** | **−2,24 [−3,85 ; −0,74]** | **−0,013** | **+0,031** |
| V5 − V1 | +1,53 [−0,93 ; +3,94] | +0,022 | −0,065 |
| **V6 − V1** | +2,83 [−0,23 ; +5,79] | **+0,027 [+0,017 ; +0,038]** | **−0,087 [−0,111 ; −0,060]** |
| V6 − V5 | +1,30 [−0,57 ; +3,07] | +0,005 | −0,023 |
| V7 − V6 (coût des bornes) | −0,12 [−1,94 ; +1,57] | +0,005 | −0,015 [−0,032 ; +0,007] |

- **V6 est meilleure que V1** sur la concordance et la log-loss : **établi**. Sur le taux du
  premier (+2,83 pts), l'intervalle contient zéro : **non établi**.
- V6 est **stable** : 1,97 point de poids déplacé par jour en seconde moitié (contre 26 pour V5).
- **Les bornes actuelles ne coûtent rien de mesurable** (V7 − V6 non significatif).
- **La correction « évidente » de NA-06 dégrade** : V3 rend le signal fidèle (corrélation 0,954,
  17 discriminations sur 19 positives), les poids montent ensemble, la projection les renormalise,
  et le résultat est **moins bon de 2,24 points**. C'est le résultat le plus contre-intuitif de
  toute l'étude, et il est **mesuré**, pas supposé.
- Robustesse : arrivée inversée dans 5 % des courses → V1 : −0,24 pt [−0,69 ; +0,22] ; V5 lent :
  +0,35 [−0,12 ; +0,85]. **Aucune dégradation établie.** `[MESURÉ]`

### 5. Recommandation motivée
**Option (d), V6, mais après confirmation sur une seconde période** — et **jamais (b) seule**.
Motif : V6 est meilleure de façon établie sur deux des trois mesures, stable, sans pas
d'apprentissage ni momentum à régler, sans dépendance à l'ordre des courses, et concave (optimum
unique). Le fait que la correction fidèle des dénominateurs **dégrade** montre que le problème
n'est pas le dénominateur mais la **nature du signal** ; V6 change le signal, V3 ne fait que le
rééchelonner.

### 6. Effets sur les connaissances historiques
**Aucun recalcul rétroactif.** V6 remplacerait `_apprendreParGradient`, le momentum, le gel par
corrélation et les règles de base **à partir d'une date de rupture écrite**. Les poids acquis
restent ceux qu'ils sont : ils sont l'état courant, et le projet interdit un second apprentissage
sur les mêmes courses.

### 7. Conséquences sur poids, seuils, apprentissages futurs
- **Poids** : changement de mécanisme. La projection, les bornes et les poids par discipline sont
  **conservés** ; `PoidsIndices` n'est pas touché.
- **Seuils** : indirectement, via les taux. `Δseuil` dépend du taux observé, qui dépend des poids.
- **Apprentissage** : V6 exige de **conserver les notes des 19 critères et l'arrivée** d'un
  historique suffisant (≈ 350 courses, 10 jours au moins). C'est une exigence de stockage nouvelle.
- Si V6 est retenu, il faudra ré-estimer par discipline avec repli sur le global.

### 8. Risques
- **Mesurée sur une seule période.** Le §18 le dit : une seconde saison est la donnée qui manque le plus.
- Le gain sur le taux du premier n'est **pas** établi : présenter V6 comme « +2,83 points de
  gagnants » serait une affirmation fausse.
- Exigence de stockage : sans les notes historiques, V6 ne peut pas tourner. Sur un appareil où
  la mémoire est limitée à 600 pronostics / 90 jours, la fenêtre pourrait être trop courte.
- **V6 supprime le gel par corrélation.** Or forme/constance sont corrélées à 0,876 : sans gel,
  deux critères redondants se renforcent mutuellement. La pénalité ridge (ρ = 0,01) atténue mais
  ne remplace pas le gel. **Point à vérifier avant tout branchement.**

### 9. Fichiers concernés
`lib/services/ia_memory_service.dart` (PROTÉGÉ : `_apprendreParGradient` l. 4371,
`_apprendreParDiscipline` l. 4713, `_mettreAJourCalibration` l. 4899, `_detecterCorrelationsCriteres`,
`enregistrerResultat` l. 3901, appels l. 4076-4078), `lib/services/ia_memory_models.dart`
(`projeter` l. 1012, `_remplirGroupe` l. 905, `bornesIndividuelles` l. 871),
`lib/services/recherche/variantes_mathematiques.dart` (`estimerCoefficientsParVraisemblance`,
`poidsPositifsNormalises`, non branchées).

---

# ARB-A6 bis — Les non-partants comptés comme des échecs

### 1. Fonctionnement actuel
`ia_memory_service.dart:4472` : `rangReel = arriveeStr.indexOf(numero) + 1`. Un cheval absent de
l'arrivée obtient `rangReel == 0`, donc classé dans la branche « mauvais » avec coefficient 1,0.

### 2. Anomalie démontrée `[MESURÉ]` `30_apprentissage.log`
Deux populations **très différentes** tombent dans la même branche :

| Population | Effectif | Nature | Traitement correct |
|---|---|---|---|
| Partants ayant couru sans être classés (disqualifiés, arrêtés, tombés) | **5 108 / 30 378 (16,8 %)** | ont réellement perdu | « mauvais » : **défendable** |
| **Non-partants** | **813 / 31 191 inscrits (2,61 %)** | n'ont pas couru | **à exclure : ni bon ni mauvais** |

655 courses sur 2 534 comptent au moins un non-partant. Le producteur écarte déjà les non-partants
**connus au chargement** (`zone_turf_service.dart:1671`) ; seuls ceux déclarés **après** le
pronostic entrent dans l'apprentissage. Fréquence observée sur le témoin : **4 partants sur 746
(0,54 %)** entre une lecture à ≥ 20 min du départ et l'arrivée. `[MESURÉ]`

### 3. Solutions disponibles
- **(a) Garder tel quel** : un non-partant est compté comme un échec.
- **(b) Exclure les seuls non-partants** du numérateur et du dénominateur, dans l'apprentissage
  **et** dans le verdict (favori non-partant → pronostic **sans verdict**).
- **(c) Variante large** (V2) : exclure **tous** les absents de l'arrivée — **non recommandée**.

### 4. Preuves chiffrées
- **Borne de l'effet sur les poids** : même si tous les non-partants étaient tardifs, ils feraient
  **4,37 %** de la liste « mauvais » et déplaceraient sa moyenne de **+0,10 point** (forme),
  soit **−0,001** sur une discrimination dont l'ordre de grandeur est −0,05 à −0,13.
  **Effet négligeable sur les 19 poids.** `[MESURÉ]`
- **L'effet réel est ailleurs** : quand le favori de l'IA est un non-partant tardif,
  `rangFavoriIaDansArrivee` est nul et le pronostic est compté comme un **échec** dans les taux,
  les seuils et les indices. C'est une **erreur de donnée**, indépendante de toute méthode.
- Variante large V2 : Δ log-loss **−0,012 [−0,018 ; −0,007]**, taux du premier inchangé. Gain établi
  mais elle **retire aussi de vrais perdants** (les disqualifiés).

### 5. Recommandation motivée
**Option (b), prospective, sans recalcul.** Décidable sans étude complémentaire. Le motif n'est pas
d'améliorer les poids (l'effet est négligeable, mesuré) mais de **cesser de compter un cheval qui
n'a pas couru comme un cheval qui a perdu**. C'est une correction d'exactitude, non d'optimisation.
**Ne pas retenir (c)** : exclure les disqualifiés retirerait 16,8 % des partants dont on sait
pertinemment qu'ils ont perdu.

### 6. Effets sur les connaissances historiques
**Aucun recalcul.** Les 813 non-partants déjà comptés restent comptés. À partir de la date de
rupture, ils sont exclus. La comparabilité avant/après doit être **écrite** dans le journal
d'apprentissage.

### 7. Conséquences sur poids, seuils, apprentissages futurs
- **Poids** : effet borné à −0,001 sur une discrimination de −0,05 à −0,13 (`[MESURÉ]`). Négligeable.
- **Seuils** : effet réel — le taux affiché cesse d'être faussé par des échecs inexistants.
- **Apprentissage** : la liste « mauvais » devient plus propre ; les dénominateurs des taux
  changent (les pronostics avec favori non-partant sortent du dénominateur).

### 8. Risques
- Exiger le **statut officiel** (`statutsPartants`) : sans lui, impossible de distinguer un
  disqualifié d'un non-partant. Si le statut manque, il faut **conserver** le comportement actuel
  plutôt que de deviner.
- Effet sur les taux **affichés** : ils peuvent changer de quelques dixièmes de point. À documenter.
- Un pronostic « sans verdict » réduit le dénominateur ; si les cas sont nombreux, les taux
  deviennent bruités sur de petits effectifs.

### 9. Fichiers concernés
`lib/services/ia_memory_service.dart` (**PROTÉGÉ** : `enregistrerResultat` l. 3901, NA-20 l. 4472),
`lib/services/ia_memory_models.dart` (`nbInscrits` absent de `IaPronostic` — champ à ajouter),
`lib/services/zone_turf_service.dart` (filtre non-partants l. 1671).

---

# ARB-57 — Places réellement payées : le verdict Placé est faux dans 30 cas sur 2 534

### 1. Fonctionnement actuel
`IaMemoryService._estBonConseilParType` (l. 6247) juge un conseil Placé par **`rang ≤ 3`**, quel
que soit le nombre de places effectivement payées.

### 2. Anomalie démontrée `[MESURÉ]` `30_apprentissage.log` (D5), `50_seuils_arb57.log` (D9)
**Vérité terrain** sur 2 534 courses, dividendes officiels du Simple Placé :
- **4 à 7 inscrits : 214 courses, 2 dividendes publiés dans 214 cas** (aucune exception).
- 8 inscrits et plus : 2 320 courses, 3 dividendes dans 2 317 cas, 4 dans 3 cas (ex æquo).
- La règle « 2 places de 4 à 7 inscrits, 3 à partir de 8 » donne le bon nombre dans
  **2 522 courses sur 2 522** hors ex æquo. Elle porte sur les **inscrits**, pas sur les partants.

| Règle | Taux mesuré (vrai : 47,16 %) | Bons à tort | Mauvais à tort | Champs 4–7 inscrits |
|---|---|---|---|---|
| **R0 actuelle : rang ≤ 3** | 48,34 % | **30** | 0 | **66,4 % au lieu de 52,3 %** |
| **R1 réglementaire, sur les inscrits** | **47,16 %** | **0** | **0** | 52,3 % ; 0 erreur |
| R2 substitut : partants analysés | 46,96 % | 0 | 5 | 52,3 % |
| R3 abstention si partants ≤ 7 | 46,38 % sur 2 290 courses | 0 | 0 | 244 courses sans verdict (9,6 %) |

**Biais** : +1,18 point tous champs confondus, **+14,0 points en petit champ**. Toujours dans le
même sens (surestimation) : R0 n'a **aucune** erreur opposée.

### 3. Solutions disponibles
- **(A) Garder `rang ≤ 3`.**
- **(B) Règle réglementaire + abstention** : inscrits connus → places payées officielles ; sinon
  partants analysés ≥ 8 → `rang ≤ 3` ; sinon **aucun verdict** (`null`), hors numérateur et
  dénominateur. Ne **jamais** retomber sur `rang ≤ 3`.
- **(C) Substitut** partants analysés (R2) : 5 erreurs.

### 4. Preuves chiffrées
Tableau ci-dessus. Démonstration complémentaire : **partants analysés ≥ 8 ⇒ trois places payées,
sans ambiguïté** (les inscrits sont au moins aussi nombreux que les partants analysés) — établi
sur **2 290 courses sur 2 534 (90,4 %)**. Pour les 244 courses à ≤ 7 partants analysés, dans
**30 cas (12,3 %)** les inscrits étaient ≥ 8 et trois places ont été payées : R2 se trompe alors
dans le sens « compté mauvais à tort » (5 favoris). `[MESURÉ]`

**Conséquences sur les mécanismes** :
- Seuil : `Δseuil = (cible − taux) × 0,015`. Le taux surestimé abaisse chaque ajustement de
  **0,0178 point**. La boucle se croirait à 50 % quand le taux réel est 48,82 %
  (36,0 % si la mémoire ne contenait que des petits champs). `[DÉRIVÉ]`
- Indice « réussite » (Δ3) : surestimé de 0,0118, soit **+0,000118 par appel** sur son poids.
- Atteints : `_precisionParType`, `tauxReussiteAuMoment`, `precisionIA` des pronostics suivants,
  `poidsIndices`, seuils du Simple Placé et du Gagnant+Placé.
- **Non atteints : les 19 poids** (leur signal n'utilise pas le verdict), **l'ELO**.

### 5. Recommandation motivée
**Option (B), prospective, avec date de rupture écrite.** C'est la seule règle qui donne
**0 erreur sur 2 534 courses** hors ex æquo, pour un coût maximal de **9,6 % de courses sans
verdict** et zéro sur les autres. Elle est **déjà implémentée** dans
`variante_bon_conseil_place.dart` (`estBonConseilPlaceReglementaire`), non branchée : il reste à
compléter la branche « ≥ 8 partants analysés ».
**Ordre de grandeur à ne pas exagérer** : l'erreur est un biais de **second ordre** sur une boucle
qui, au premier ordre, **ne peut pas atteindre sa cible** (ARB-RM4). La corriger rend la mesure
exacte ; elle ne rend pas la boucle fonctionnelle.

### 6. Effets sur les connaissances historiques
**Aucun recalcul automatique des anciens tickets.** Un Simple Placé déclaré perdu à tort reste tel
qu'il a été écrit : `enregistrerResultatPari` n'écrase jamais un résultat existant.
**Pourquoi le rétroactif est refusé** (quatre raisons mesurées) :
1. Donnée manquante : pour les anciens pronostics à ≤ 7 partants, le nombre d'inscrits n'est pas
   reconstituable sans relire le programme d'origine.
2. Non-linéarité : chaque ajustement est borné à ±2 par appel et à des butées ; la projection des
   poids est non linéaire. L'effet cumulé **ne se soustrait pas** : il faudrait rejouer toute la
   suite dans l'ordre.
3. Historique tronqué : la mémoire est limitée à 600 pronostics et 90 jours ; **la suite complète
   n'existe plus**.
4. Un rejeu serait un **second apprentissage** sur les mêmes courses — interdit — et rendrait les
   statistiques avant/après non comparables sans le dire.

**Ce qui reste possible sans rétroactif** : recalculer à l'**affichage** les taux, là où les
inscrits sont connus, sans toucher à l'état appris.

### 7. Conséquences sur poids, seuils, apprentissages futurs
Cinq conditions de reprise d'un apprentissage cohérent :
1. verdict = places payées effectivement ; inscrits connus, sinon pas de verdict ;
2. non-partants exclus (ARB-A6 bis) ;
3. **nombre d'inscrits conservé dans le pronostic à l'émission** (champ optionnel, lecture rétro-compatible) ;
4. **date de rupture écrite** dans la fiche de suivi et dans le journal d'apprentissage ;
5. décision explicite sur les seuils Simple Placé et Gagnant+Placé **acquis sous l'ancienne règle** :
   les laisser (écart de l'ordre d'un point de seuil) ou les remettre à leur valeur par défaut.
   **Aucune remise automatique.**

### 8. Risques
- **9,6 % de courses sans verdict** si les inscrits ne sont jamais connus : les taux deviennent
  plus bruités.
- La branche « ≥ 8 partants analysés → rang ≤ 3 » reste une **approximation** ; elle est
  démontrée sans erreur sur 2 290 courses, pas universellement.
- Régularisation éventuelle des tickets : **toute** régularisation rétroactive est exclue. Si vous
  la souhaitez, elle devra être un **geste explicite, manuel, tracé**, jamais un recalcul de masse.
- Le Couplé Placé (« deux des trois premières places » quel que soit le champ) est **conforme au
  règlement** : il n'est pas concerné par cette anomalie.

### 9. Fichiers concernés
`lib/services/ia_memory_service.dart` (**PROTÉGÉ** : `_estBonConseilParType` l. 6247,
`_mettreAJourPrecisionIA` l. 6467, seuils l. 6630-6695, deltas l. 6722-6758),
`lib/services/variante_bon_conseil_place.dart` (l. 44, déjà écrite, non branchée),
`lib/services/alert_service.dart` (repli sans rapport `E_SIMPLE_PLACE`),
`lib/utils/probabilites_marche.dart:202` (`placesPayeesSimplePlace`),
`lib/services/ia_memory_models.dart` (champ `nbInscrits` à ajouter).

---

# ARB-A7 — Musique : le jeton `0` efface une contre-performance

### 1. Fonctionnement actuel
`_parserMusique` (`zt_models.dart:337`) avec la regex
`(\()|(\))|([Aa][amhp])|([Dd][abmhp])|([Bb][amhp])|(0[amhp])|(1\d[amhp]|[2-9]\d[amhp]|[1-9][amhp])`.
Le groupe `(0[amhp])` range `0a`, `0p`… dans les **non-partants**, qui sont ignorés.
Une seconde expression, `_extrairePositions` dans `ia_pronostic_engine.dart`, doit rester identique.

### 2. Anomalie démontrée `[MESURÉ]` `21_controles_musique_v3.log`
- **7 503 performances (3,2 %)** sont ignorées par l'expression actuelle : place + `s` 4 944 ;
  place + `c` 812 ; `A` + `s`/`c` 394 ; code `T` 679 ; code `J` 455 ; `0s` 131 ; divers 88.
  Répartition : steeple 4 030, haies 2 032, cross 1 105, plat 257, trot 79. **NA-07 confirmé** :
  pour un cheval d'obstacle, les courses de steeple et de cross ne comptent pas.
- **Jetons `0` : 26 849 (11,3 %)** traités comme non-partants et **ignorés**.
  **RM-01 (anomalie nouvelle)** : sur **1 742** musiques commençant par `0`, la dernière course
  antérieure porte une place **≥ 10 dans 1 636 cas**, < 10 dans 8, aucune place chiffrée dans 98.
  Une **contre-performance est donc effacée** de la forme au lieu d'être comptée.
  **42,7 % des notes de forme en sont modifiées.**
- Codes `J`, `G`, `U`, `C`, `E` (502 performances) : ignorés par **toutes** les variantes, sens non vérifié.

### 3. Solutions disponibles
- **V-M1** : suffixes `s c o` acceptés ; codes `T`, `R` comptés comme incidents.
- **V-M2** : `0` = 10ᵉ place.
- **V-M3** = V-M1 + V-M2.

### 4. Preuves chiffrées

| Variante | Forme toutes courses | Forme obstacle | Constance toutes | Constance obstacle |
|---|---|---|---|---|
| Actuel | 0,609 [0,596 ; 0,620] | 0,623 | 0,612 | 0,605 |
| V-M1 | 0,612 | **0,647 [0,615 ; 0,678]** | 0,615 | 0,628 |
| V-M2 | 0,618 [0,607 ; 0,630] | 0,631 | 0,619 | 0,609 |
| **V-M3** | **0,620 [0,609 ; 0,630]** | 0,644 | **0,623** | **0,634** |

Effet sur le score IA complet, poids inchangés (épreuve) :
- **V-M3, 847 courses : Δ log-loss −0,0107 [−0,0194 ; −0,0009]** — **amélioration significative** ;
  Δ taux du premier +0,71 pt [−0,61 ; +1,91] — **non significatif**.
- V-M1, 137 courses d'obstacle : **Δ log-loss −0,0537 [−0,1144 ; −0,0041]** ;
  Δ taux du premier +5,11 pts [−0,02 ; +10,26] — non significatif.

### 5. Recommandation motivée
**V-M3.** Amélioration **démontrée** sur la log-loss, favorable sans être établie sur le taux du
premier. Les deux défauts sont réels et mesurés sur 236 903 performances : ignorer une
contre-performance est une **erreur de lecture**, pas un choix de modèle.

### 6. Effets sur les connaissances historiques
**Conséquence lourde, à dire franchement : toutes les notes de forme, constance, victoires,
distSpec et divergence changent.** Les notes passées **ne sont pas recalculées** : les pronostics
historiques gardent les notes qu'ils ont reçues. Mais les nouvelles notes ne sont plus comparables
aux anciennes. **Une date de rupture doit être écrite**, et les statistiques avant/après doivent
être présentées séparément.

### 7. Conséquences sur poids, seuils, apprentissages futurs
- **Poids** : changement indirect — les notes de 5 critères changent, donc les discriminations aussi.
  L'apprentissage réagira différemment, sans qu'on puisse prédire le sens.
- **Seuils** : via les taux.
- **Apprentissage** : la fenêtre de 50 résultats contiendra des notes d'avant et d'après rupture
  si le changement n'est pas daté. **La date de rupture est indispensable.**
- ELO non touché.

### 8. Risques
- **Rupture de comparabilité** : c'est le risque principal.
- Les codes `J`, `G`, `U`, `C`, `E` (502 performances) restent ignorés par V-M3 : leur sens n'est
  pas vérifié, aucune variante ne les traite.
- Les deux expressions (`_parserMusique` et `_extrairePositions`) doivent rester **identiques** :
  une divergence entre elles créerait deux lectures de la même musique.

### 9. Fichiers concernés
`lib/models/zt_models.dart:337` (`_parserMusique`), `:376` (`scoreForme`), `:418`
(`nbVictoiresRecentes`), `:562` (`scoreFormeDistanceSpecifique`), `:831`
(`scoreDivergenceFormeCote`), `:1037` (`scoreFormeLong`) ;
`lib/services/ia_pronostic_engine.dart` (`_extrairePositions`) ;
`lib/services/recherche/variantes_mathematiques.dart` (`positionsMusiqueVariante`,
`kPositionIncidentMusique`, non branchées).

---

# ARB-A8 — ELO : 99,5 % des chevaux notés sont sous la note neutre

### 1. Fonctionnement actuel
`scoreElo` (`zt_models.dart:757`) : `(eloRating − 1200) / 8`, inconnu → 50.
ELO de base `_eloDefaut = 1500`, `_kFactor = 32`, `_kDebutant = 48`, bornes [800 ; 2500].

### 2. Anomalie démontrée `[MESURÉ]` `20_variantes_criteres.log`
- **13 152 partants sur 30 378** ont une note (ELO parti de zéro le 01/10). Rating : min 1 354,
  médiane **1 500**, max 1 640.
- Note du critère : **37,9** en moyenne pour un cheval connu, **50 pour un inconnu**.
  **99,5 % des chevaux connus sont sous 50 ; 98,6 % des chevaux connus qui gagnent aussi.**
- Dans les **1 607 courses mêlant connus et inconnus**, les connus gagnent **plus souvent**
  (8,9 % contre 7,2 %) et sont notés **plus bas**. Le critère **pénalise** donc l'expérience.
- Plage effective du critère : 19–55 (contre 0–100 théorique).

### 3. Solutions disponibles
- **(a) Garder.**
- **(b) Centrer sur 1 500 (V-E1)** : `note = 50 + (rating − 1500) / 8`, même pente, point neutre à
  la valeur initiale.

### 4. Preuves chiffrées
- Courses mixtes : concordance **0,520 [0,504 ; 0,536] → 0,585 [0,571 ; 0,601]**. `[MESURÉ]`
- Courses où tous sont connus : **inchangée** (transformation affine : le classement ne change pas).
- À forme donnée, l'ELO ainsi centré porte une information propre : **z = +6,9**. `[MESURÉ]`
- **Effet sur le score IA complet : nul** (Δ log-loss −0,0003 [−0,0011 ; +0,0006]), parce que le
  critère pèse 3,6 % et varie peu. `[MESURÉ]`

### 5. Recommandation motivée
**Option (b).** Elle corrige une **incohérence démontrée** — un critère qui pénalise l'expérience —
sans effet mesurable sur le pronostic à poids actuels. C'est une correction de **justesse**, à
faible risque, dont il ne faut attendre **aucun gain de performance**. Présenter V-E1 comme une
amélioration du pronostic serait faux.

### 6. Effets sur les connaissances historiques
**Aucun recalcul.** Les ELO accumulés restent. Seule la **traduction rating → note** change, et
elle est affine : **le classement des chevaux connus entre eux ne change pas**. Les pronostics
historiques gardent leurs notes.

### 7. Conséquences sur poids, seuils, apprentissages futurs
- **Poids** : la discrimination du critère ELO change (0,516 → 0,585), donc l'apprentissage pourrait
  lui donner plus de poids. Effet non mesuré.
- **Seuils** : aucun effet direct.
- **Apprentissage** : l'ELO historique (`EloService`) n'est **pas** modifié ; seule la note dérivée change.

### 8. Risques
- Très faible. La transformation est affine et monotone.
- **La variante à incertitude (type Glicko) n'a pas été mesurée** : 72 jours d'historique ELO ne
  suffisent pas. Ne pas la présenter comme disponible.

### 9. Fichiers concernés
`lib/models/zt_models.dart:757` (`scoreElo`), `lib/services/elo_service.dart` (non modifié),
`lib/services/recherche/variantes_mathematiques.dart` (`noteEloCentree`, non branchée).

---

# ARB-A4 — Divergence forme/cote : ce n'est pas un détecteur de valeur

### 1. Fonctionnement actuel
`scoreDivergenceFormeCote` (`zt_models.dart:831`) : `cote attendue = 1000 / forme` bornée
[1,5 ; 50] ; `ratio = cote attendue / cote` ; **paliers 25 à 90** ; neutre (50) sous une cote de 2,5.
Poids par défaut : 4 %. `roi_value_service.dart:257` sélectionne les « paris de valeur » sur
« divergence ≥ 60 ».

### 2. Anomalie démontrée `[MESURÉ]` `20_variantes_criteres.log`
- Note moyenne par tranche de cote : [1 ; 2,5[ **50,0** · [2,5 ; 4,4[ **90,0** · [4,4 ; 8[ 86,8 ·
  [8 ; 15[ 77,8 · [15 ; 30[ 63,6 · ≥ 30 42,7. Corrélation avec −ln(cote) : **0,683**.
  **Le critère est une seconde note de cote, décroissante, avec un trou pour les grands favoris.**
- **10 240 partants sur 30 378 (33,7 %) sont au plafond 90.**
- À cote donnée, il n'apporte **rien de démontré** : z = +1,9 ; Δ log-loss d'épreuve
  **−0,0022 [−0,0048 ; +0,0004]**.

### 3. Solutions disponibles
- **(a) Neutraliser** le critère (valeur 50 constante).
- **(b) Garder en retirant le libellé « valeur »** — ne plus le présenter comme un détecteur de
  paris rentables.
- **(c) Remplacer** par `ln(p_modèle / p_marché)` (V-D1) — **écartée**.

### 4. Preuves chiffrées — « paris de valeur », 1 € Simple Gagnant, 787 courses d'épreuve

| Sélection | Paris | Gagnants | ROI [IC 95 %] |
|---|---|---|---|
| Tous les partants | 9 541 | 8,3 % | −25,0 % [−31,0 ; −19,0] |
| **Divergence ≥ 60 (règle actuelle)** | 5 333 | 11,5 % | **−9,5 % [−15,8 ; −2,6]** |
| Divergence ≥ 80 | 4 115 | 12,6 % | −12,0 % [−19,0 ; −3,9] |
| Divergence ≤ 38 (« faux favori ») | 1 395 | 1,4 % | −45,9 % [−70,5 ; −20,8] |
| V-D1 ≥ 0,2 | 4 889 | 4,2 % | −36,4 % [−47,3 ; −24,6] |
| V-D1 ≥ 0,5 | 3 475 | 3,1 % | −47,0 % [−58,0 ; −34,5] |
| V-D1 ≤ −0,5 | 1 689 | 17,7 % | −11,5 % [−23,4 ; +1,0] |

**Lecture.** « Divergence ≥ 60 » retient 56 % des partants, ceux de cote 2,5 à 15. Son ROI (−9,5 %)
est celui de cette **tranche de cotes**, pas un signe de valeur : elle perd moins que la moyenne
parce qu'elle **évite les gros outsiders**. **Aucune sélection n'est gagnante.**
**V-D1 écartée** : quand le modèle sans cote contredit le marché, **c'est le marché qui a raison**.
Sur l'apprentissage son coefficient est positif (z = +6,0) ; hors échantillon l'apport est nul
(Δ log-loss +0,0031 [−0,0084 ; +0,0131]).

### 5. Recommandation motivée
**Option (b)** — retirer le libellé « valeur », ne pas lui substituer de formule. Motif : le critère
n'est pas nuisible (poids 4 %, effet à cote donnée non significatif) et sa neutralisation n'apporte
rien de mesurable. Ce qui est **faux**, c'est de le présenter comme un détecteur de paris
rentables. **Le nom doit suivre la mesure, pas l'inverse.**

### 6. Effets sur les connaissances historiques
**Aucun recalcul.** Les tickets passés restent. Les libellés d'interface changent ; les chiffres non.

### 7. Conséquences sur poids, seuils, apprentissages futurs
- **Poids** : si neutralisé, le poids de 4 % est redistribué par la projection ; les autres critères
  montent légèrement. Effet non mesuré.
- **Seuils** : aucun effet direct.
- **Apprentissage** : la discrimination de ce critère changerait si neutralisé ; actuellement
  elle participe à la liste des 19.

### 8. Risques
- Retirer le libellé sans changer le calcul laisse un critère dont on sait qu'il **double** la cote
  (déjà comptée en D et en R, soit **trois fois**). C'est une redondance assumée, à documenter.
- Neutraliser change le classement des partants (le critère participe au score) — ce n'est pas neutre.

### 9. Fichiers concernés
`lib/models/zt_models.dart:831` (`scoreDivergenceFormeCote`), `lib/services/roi_value_service.dart:257`
(sélection « valeur »), `lib/services/ia_memory_models.dart` (poids par défaut 0,04).

---

# ARB-A5 — Discipline : le critère mesure « a déjà couru cette distance »

### 1. Fonctionnement actuel
`_scoreDisciplineCompatibilite` (`ia_pronostic_engine.dart:1697`) : vitesse = `distance / record`,
paliers à **9, 10,5 et 12 m/s**, modulés par la catégorie de course.

### 2. Anomalie démontrée `[MESURÉ]` — avec une rectification importante
**Rectification de l'expertise (NA-04, C-3).** Le record **n'est pas** une réduction kilométrique :
`zone_turf_service.dart:4236-4250` multiplie la meilleure réduction par la distance et écrit un
**temps total**. Valeurs mesurées : 115 à 280 secondes en médiane, jamais 70 à 80.
`distance / record` est donc bien une vitesse en m/s. **Il n'y a pas d'erreur d'unité.**
**L'anomalie vient des paliers.**

| Discipline | Record médian (s) | Vitesse médiane (m/s) | Record présent | Valeur de G quand présent |
|---|---|---|---|---|
| Attelé | 205,2 | 13,3 | 25,2 % | **85 : 3 612 sur 3 727** |
| Monté | 206,6 | 13,3 | 31,7 % | **85 : 778 sur 786** |
| Plat | 115,2 | 16,0 | 48,8 % | 85 × modulateur (74,8 / 78,2 / 85 / 90,1) |
| Haies | 259,2 | 13,8 | 32,4 % | idem |
| Steeple | 279,7 | 13,2 | 36,2 % | idem |

- Vitesse minimale observée **9,4** ; **99,4 % des records dépassent 12** : **le palier maximal est
  toujours atteint**.
- Le modulateur de catégorie est **commun à toute la course**. Donc dans une course, G vaut une
  **constante** si le cheval a couru exactement cette distance, 50 sinon.
- Concordance de G : **0,514 [0,506 ; 0,521]** ; indicatrice « un record existe » : 0,513.
  **G est cette indicatrice.** `[MESURÉ]`

### 3. Solutions disponibles
- **(a) Garder** en le décrivant pour ce qu'il est.
- **(b) Neutraliser** (50).
- **(c) Nouveaux paliers** — reviendrait à **dupliquer** le critère record (C).

### 4. Preuves chiffrées
- **V-G1** (médiane des réductions du champ) : concordance **0,536**, identique à celle du critère
  C (record) : 0,535. À critère C donné : z = +1,5. **Écartée : c'est l'information de C comptée
  une seconde fois.** `[MESURÉ]`
- **G neutralisé** : Δ log-loss **−0,0001 [−0,0009 ; +0,0007]**. **H neutralisé** :
  −0,0016 [−0,0058 ; +0,0028]. **Aucun effet mesurable** (poids 1,7 % et 5,8 %). `[MESURÉ]`
- H (distSpec) **n'est pas** une copie de la forme dans le chemin réel : à forme et constance
  données, **z = +7,5**. La branche « copie » ne concerne que les chevaux **sans historique à
  ±100 m**. La rectification de C-3 ne vaut que pour cette branche.

### 5. Recommandation motivée
**Option (a) — le garder en le décrivant correctement** (« a déjà couru exactement cette distance »).
Motif : aucun gain mesurable dans un sens ou dans l'autre, et le neutraliser redistribue 1,7 % de
poids sans bénéfice démontré. **H : ne pas modifier.** À noter : la correction de nouveaux paliers
serait une **faute**, puisqu'elle recréerait le critère C.

### 6. Effets sur les connaissances historiques
**Aucun recalcul.** Si (b) est retenu, les pronostics passés gardent leur score. Comparabilité
rompue sur un critère de 1,7 % de poids.

### 7. Conséquences sur poids, seuils, apprentissages futurs
- **Poids** : (b) redistribue 1,7 %. (a) : rien.
- **Seuils** : aucun effet mesuré.
- **Apprentissage** : la discrimination de G est quasi nulle ; le laisser ne nuit pas.

### 8. Risques
- **Ne pas corriger NA-04 en croyant à une erreur d'unité** : c'est la principale erreur à éviter,
  et elle était présente dans l'expertise initiale.
- Le descriptif de l'interface doit être rectifié ; c'est une modification de **texte**, sans risque.

### 9. Fichiers concernés
`lib/services/ia_pronostic_engine.dart:1697` (`_scoreDisciplineCompatibilite`), `:1739`
(`_scoreDistanceSpecialite`), `lib/services/zone_turf_service.dart:4236-4250` (record en temps total).

---

# ARB-RM1 — `poidsRel` : le critère est orienté à l'envers

### 1. Fonctionnement actuel
`scorePoids` (`zt_models.dart:863`), poids par défaut 5 % (« poids relatif »).

### 2. Anomalie démontrée `[MESURÉ]` `20_variantes_criteres.log`, §2.2
**Concordance 0,471 [0,455 ; 0,486] en galop — sous 0,5, donc INVERSÉE** (0,5 = hasard).
En galop : 0,440 [0,425 ; 0,457] ; inversé : 0,560 [0,543 ; 0,575].
Le critère est **constant** dans 54,1 % des courses (valeur neutre 50 chez 74 % des partants).

### 3. Solutions disponibles
- **(a) Garder.**
- **(b) Neutraliser** (50) : Δ log-loss **−0,0020 [−0,0032 ; −0,0006]** (galop, épreuve).
- **(c) Inverser** : Δ log-loss **−0,0038 [−0,0063 ; −0,0010]** (galop, épreuve).

### 4. Preuves chiffrées
- Les deux corrections **améliorent** la log-loss de façon établie (intervalles excluant zéro).
- **À cote donnée, il n'apporte rien** : **z = −0,4**. Le poids porté reflète la valeur que le
  handicapeur prête au cheval — information **déjà dans la cote**. `[MESURÉ]`
- Effet sur le taux du premier : non établi.

### 5. Recommandation motivée
**Option (b), neutraliser.** Motif : l'inversion (c) apporte un gain marginal **supplémentaire non
interprétable causalement** — un critère qui « marche à l'envers » est plus probablement du bruit
dans un sous-échantillon (galop) qu'un signal à exploiter. Neutraliser supprime une information
**inversée** sans prétendre en créer une. Le gain mesuré est faible (−0,0020 de log-loss) et il faut
le présenter comme tel.

### 6. Effets sur les connaissances historiques
**Aucun recalcul.** Le critère est **protégé** : c'est l'un des 19. La neutralisation change les
scores futurs. Comparabilité rompue sur un critère de 5 % de poids — non négligeable.

### 7. Conséquences sur poids, seuils, apprentissages futurs
- **Poids** : 5 % redistribués par la projection.
- **Seuils** : via les taux, indirectement.
- **Apprentissage** : le critère sortirait de la liste des 19 signaux, ou y resterait avec une note
  constante (variance nulle → discrimination indéfinie). **Point technique à traiter** : un critère
  constant peut provoquer une division par zéro dans le calcul de discrimination.
  **À vérifier avant tout branchement.**

### 8. Risques
- **Le risque de la division par zéro** (variance nulle) est réel : la neutralisation n'est pas
  une simple constante à écrire.
- Retirer une information du score peut dégrader le classement des partants. Non mesuré.
- La concordance de 0,471 est mesurée en **galop** ; le comportement en trot n'est pas le même
  (le poids porté y a un autre sens).

### 9. Fichiers concernés
`lib/models/zt_models.dart:863` (`scorePoids`), `lib/services/ia_memory_models.dart` (poids 0,05),
`lib/services/ia_pronostic_engine.dart:1809` (appel).

---

# ARB-RM2 — Critère R (mouvement de cote) : rien ne le justifie sur T−30 → départ

### 1. Fonctionnement actuel
`mouvCote` (poids 6 % par défaut), paliers sur la variation de cote.
`zone_turf_service.dart:1676-1683` lit d'abord `dernierRapportDirect`, puis `dernierRapportReference`.

### 2. Anomalie démontrée `[MESURÉ]` `20_variantes_criteres.log`
Mesure entre la cote de référence (**T−30**) et la cote finale. La cote finale est **postérieure au
départ** : elle sert de **borne d'information**, pas de donnée de pronostic.
- `Δ = ln(cote réf.) − ln(cote finale)` : **écart-type 0,534**. La cote bouge beaucoup dans la
  dernière demi-heure.
- Logit sur [niveau final, mouvement] : **niveau 1,064 (z = 31,3)** ;
  **mouvement à niveau final donné −0,014 (z = −0,2)**.
  **Une fois la dernière cote connue, le chemin qui y a mené n'apporte rien.**

### 3. Solutions disponibles
- **(a) Garder.**
- **(b) Neutraliser.**
- **(c) Remplacer la référence** par un relevé horodaté plus ancien (matin) — **impossible sans données**.

### 4. Preuves chiffrées
z = −0,2 : le mouvement n'apporte rien `[MESURÉ]`.
**Réserve explicite** : c'est mesuré pour T−30 → départ ; c'est **`[NON MESURABLE]`** ici pour
matin → T−30, **aucune cote du matin dans le corpus**.
Variation relative ou écart de logarithmes : les deux sont monotones du même rapport, **concordance
identique 0,656**. Le logarithme n'améliore pas le pouvoir prédictif ; il rend seulement les paliers
symétriques (4 → 2 et 2 → 4 valent −0,693 et +0,693, contre −50 % et +100 %).
**NA-23** (« référence = premier relevé observé ») reste vrai par lecture ; son effet ne peut pas
être mesuré sans relevés horodatés (PC-21).

### 5. Recommandation motivée
**À instruire avec des relevés horodatés (PC-21), pas maintenant.** Motif : le résultat est clair
pour l'intervalle T−30 → départ, mais **le cas intéressant est matin → T−30**, et il n'est **pas
mesurable** avec le corpus. Neutraliser sur la base d'une mesure qui ne couvre pas l'intervalle
visé serait une conclusion excessive. **C'est le seul arbitrage pour lequel je refuse de
recommander une action immédiate.**

### 6. Effets sur les connaissances historiques
**Aucun recalcul.** Si neutralisé, 6 % de poids redistribués.

### 7. Conséquences sur poids, seuils, apprentissages futurs
- Dans le corpus de rejeu, `mouvCote` est **constant à 50** (100 % des partants) : le rejeu n'avait
  aucun relevé. Donc **son poids n'a jamais pu être appris sur ces données**. Toute conclusion sur
  son poids est **invalide** dans le corpus de recherche.
- **Apprentissage** : un critère constant produit une discrimination indéfinie (variance nulle).
  Même point technique que ARB-RM1. À traiter.

### 8. Risques
- Neutraliser sur une mesure partielle : risque de **retirer un critère utile** dans l'intervalle
  non mesuré.
- À l'inverse, le garder expose à compter **deux fois** la même cote (D et R), la cote étant déjà
  comptée trois fois avec O (divergence).

### 9. Fichiers concernés
`lib/services/cote_tracker_service.dart` (`SnapshotCote`, `MouvementCote`),
`lib/services/admissibilite_temporelle_r.dart`, `lib/services/zone_turf_service.dart:1676-1683`,
`lib/models/zt_models.dart` (paliers), `lib/services/ia_memory_models.dart` (poids 0,06).

---

# ARB-RM3 — `E` à cinq champs externes : effet réel, mais pas au-delà de la cote

### 1. Fonctionnement actuel
Formule `S = C + λ·E`, avec **λ = 0** (protégé) et **les 18 coefficients externes désactivés**.
`E = Σ aₖ·xₖ` sur des champs lus dans `/participants`.

### 2. Anomalie démontrée `[MESURÉ]` `40_externes_probabilites_labo.log`
Seuil de signification pour **13 tests simultanés** : **|z| ≥ 2,89**.

| Champ | Fréq. | Gagne avec / sans | Seul (z) | **À score IA donné (z)** | **À cote donnée (z)** |
|---|---|---|---|---|---|
| Déferré des 4 (trot) | 21,4 % | 9,0 % / 5,7 % | +0,80 (+5,9) | **+0,67 (+4,9)** | +0,38 (+2,6) |
| Déferré postérieurs | 7,9 % | 8,8 % / 6,9 % | +0,76 (+5,0) | **+0,67 (+4,3)** | +0,30 (+1,8) |
| Avis entraîneur positif | 5,4 % | 17,6 % / 5,9 % | +1,08 (+11,5) | **+0,73 (+7,5)** | +0,18 (+1,7) |
| Avis entraîneur négatif | 3,3 % | 1,0 % / 7,9 % | −1,75 (−4,2) | **−1,51 (−3,6)** | −0,34 (−0,8) |
| Cheval inédit | 3,8 % | 7,6 % / 9,3 % | −0,11 (−0,6) | **+0,65 (+3,5)** | +0,19 (+1,0) |
| Recul au départ (trot) | 7,0 % | 9,4 % / 5,4 % | +0,77 (+5,3) | +0,19 (+1,2) | +0,24 (+1,5) |

- **Cinq champs ont un effet établi à score IA donné** : déferré des 4, déferré des postérieurs,
  avis positif, avis négatif, cheval inédit. Ils apportent une information que les 19 critères n'ont pas.
- **À cote donnée, AUCUN ne passe le seuil.** Le marché a déjà intégré ces informations : le
  déferrage et l'avis sont **publics**. `[MESURÉ]`
- Redondance : le recul au départ est déjà dans les critères (**z +5,3 → +1,2**).
  Le cheval inédit a un effet nul seul et positif à score donné : il corrige la **note basse** que
  le moteur donne à un cheval sans musique.

### 3. Solutions disponibles
- **(a) Maintenir λ = 0.**
- **(b) Activer `E`** avec les 5 champs établis.
- **(c) Attendre une seconde période** avant toute activation.

### 4. Preuves chiffrées
- `E` à cinq champs contre λ = 0 : **Δ log-loss −0,0250 [−0,0428 ; −0,0068]** — amélioration
  **établie**. `[MESURÉ]`
- **Non établis** : le taux du premier, et **tout apport au-delà de la cote** (le marché contient
  déjà l'information).
- Non mesurables dans ce corpus : supplément, engagement, jument pleine (**constants**) ;
  DATAHIPPIQUE, enjeux et masses, combinaisons PMU d'avant course (**absents**).

### 5. Recommandation motivée
**Option (a) : λ = 0 maintenu**, avec **collecte et seconde période d'abord**. Motif : le gain de
log-loss est réel **à score IA donné**, mais **nul à cote donnée**. Or la décision d'un pari se
prend dans un contexte où la cote est connue. Activer `E` reviendrait à ajouter une information
que le marché possède déjà — et l'étude de la combinaison marché + IA (§8) a montré que
**l'IA n'ajoute rien au marché** (+0,0013 [−0,0068 ; +0,0092]).
Les 18 coefficients restent donc **désactivés**, conformément à la protection.

### 6. Effets sur les connaissances historiques
**Aucun.** λ = 0 signifie que `E` n'entre pas dans `S`. Rien à recalculer.

### 7. Conséquences sur poids, seuils, apprentissages futurs
- **Poids** : si activé, les 19 poids devraient être **ré-estimés** en présence de `E` (les champs
  externes et les critères se chevauchent pour le recul au départ).
- **Seuils** : la variable de décision changerait d'échelle ; ARB-A11 devient un préalable.
- **Apprentissage** : une seconde période est indispensable. La mesure actuelle est faite sur
  l'échantillon qui a servi à ajuster les coefficients — **ce n'est pas une confirmation indépendante**.

### 8. Risques
- **Surapprentissage** : les coefficients sont ajustés sur l'apprentissage et évalués sur l'épreuve,
  mais le choix des 5 champs a été fait en regardant l'épreuve. Le §8 de votre consigne le rappelle :
  l'échantillon d'épreuve déjà utilisé n'est pas un échantillon neuf.
- **Double comptage** avec les 19 critères si les poids ne sont pas ré-estimés.
- Les données externes varient de qualité selon les hippodromes.

### 9. Fichiers concernés
`lib/services/ia_pronostic_engine.dart` (`controlerCourseT0`, `S = brutT0 + differentiel +
kLambdaT0·kEnergieT0NonCalculee`), `lib/services/zone_turf_service.dart` (lecture des champs
`/participants`), `lib/services/recherche/variantes_mathematiques.dart` (aucune fonction `E` :
non implémentée en Dart).

---

# ARB-A13 — Référence du mouvement de cote : dépend de PC-21

### 1. Fonctionnement actuel
La référence du mouvement est le **premier relevé observé** (NA-23), ou `dernierRapportReference`
selon le chemin. `zone_turf_service.dart:1676-1683` lit **d'abord** `dernierRapportDirect`.

### 2. Anomalie démontrée `[MESURÉ]` `02_admissibilite.log`
- Cote de **référence** : médiane **−30 min**, **30 712 / 31 354** relevés avant le départ.
  **Admissible.**
- Cote **directe** : **31 389 / 31 453 après le départ** → **inutilisable** pour un pronostic.
- Le code lit **direct d'abord** : sur une course terminée, il consomme donc une cote
  **postérieure au départ**.
- `dernierRapportReference` diffère de `dernierRapportDirect` dans **731 cas sur 746**.

### 3. Solutions disponibles
- **(a) Inchangé.**
- **(b) Inverser l'ordre de lecture** (référence d'abord, direct seulement si admissible).
- **(c) Introduire une garde d'admissibilité temporelle** sur la cote directe.

### 4. Preuves chiffrées
Admissibilité mesurée ci-dessus. Le témoin avant/après (57 courses, 746 partants) montre **0
différence** sur musique, nombre de courses, victoires, places, gains, déferrage, œillères, inédit,
avis, supplément, engagement, corde, handicap, historique — mais **`dernierRapportReference` diffère
dans 731 cas sur 746**. `[MESURÉ]`

### 5. Recommandation motivée
**Option (c), après PC-21.** Motif : lire une cote postérieure au départ n'est pas seulement un
problème de mouvement, c'est un problème de **fuite temporelle** qui affecte aussi le critère D
(cote). Mais la correction doit être mesurée, et elle ne peut l'être qu'avec des relevés horodatés.
**PC-21 est corrigé** (les cotes consommées et `instantT0` sont conservés) : la matière existe
désormais pour instruire cet arbitrage sur les **prochaines** courses, pas sur les anciennes.

### 6. Effets sur les connaissances historiques
**Aucun recalcul.** Les pronostics passés ont consommé ce qu'ils ont consommé.

### 7. Conséquences sur poids, seuils, apprentissages futurs
- **Poids** : D et R dépendent de la cote lue ; changer la référence change leurs notes.
- **Seuils** : via les taux.
- **Apprentissage** : les notes de cote des 50 derniers résultats changeraient de source.

### 8. Risques
- **Le risque est déjà réalisé** : lire une cote postérieure au départ, c'est pronostiquer avec une
  information du futur. Sur les courses passées du corpus, cela rend les mesures **optimistes**.
  Toute mesure de performance issue de ces données est donc à considérer comme une **borne
  supérieure**.
- Inverser l'ordre peut, dans de rares cas, priver le pronostic de toute cote (si la référence
  manque) : il faut alors un comportement explicite, pas une cote inventée.

### 9. Fichiers concernés
`lib/services/zone_turf_service.dart:1676-1683`, `lib/services/admissibilite_temporelle_r.dart`,
`lib/services/cote_tracker_service.dart`, `lib/services/instantane_t0.dart` (`CoteT0`).

---

# Sujets complémentaires exigés

## C-1. Régularisation éventuelle des tickets historiques

**Recommandation : aucune régularisation automatique. Aucun recalcul de masse.**
Quatre raisons **mesurées** (§11) : donnée manquante (inscrits non reconstituables pour les anciens
pronostics à ≤ 7 partants) ; non-linéarité (chaque ajustement borné à ±2, la projection des poids
est non linéaire — l'effet cumulé ne se soustrait pas) ; historique tronqué (600 pronostics / 90
jours : la suite complète n'existe plus) ; un rejeu serait un **second apprentissage** interdit.

**Ce qui reste permis** : recalculer à l'**affichage** les taux, là où les inscrits sont connus,
sans toucher à l'état appris. Si vous souhaitez une régularisation, elle devra être un **geste
explicite, ponctuel et tracé** — un ticket à la fois, jamais une boucle.

**Précision métier** : `enregistrerResultatPari` **n'écrase jamais** un résultat existant. Un ticket
mal jugé reste mal jugé. C'est une décision de conception, pas un défaut.

## C-2. Couplé non disponible en petit champ

**Constat `[MESURÉ]`** : la cascade de `recommandation_pari_service.dart:372-425` peut conseiller un
Couplé **sans vérifier que l'offre existe** pour la course. Or le PMU ne propose pas tous les paris
sur toutes les courses. Sur un champ de 4 à 7 partants, le Couplé peut être absent de l'offre.

**Recommandation** : vérifier `paris[]` (déjà lu pour détecter Quinté/Quarté, cf.
`zone_turf_service.dart` « la détection Quinté/Quarté se fait via la liste `paris[].typePari` »)
**avant** de conseiller un type de pari. Si l'offre est absente, passer au type suivant de la
cascade. **Aucun chiffre disponible** sur la fréquence de ce cas : aucune mesure n'a été faite,
et je ne l'invente pas. C'est une **correction de cohérence**, pas d'optimisation.

## C-3. Sauvegarde privée de la clé Android

**État** : `android/release-key.jks` présent (2 794 o, droits 600), ignoré par Git, absent de
l'historique. `key.properties` présent, droits 600. Template sans secret réel.
**Manque** : une archive **chiffrée**. Le script `sauvegarde_cle_signature.sh` existe et a été
éprouvé sur des clés jetables, mais il exige **une clé publique de votre part** (OpenPGP ou RSA PEM).
Tant qu'elle n'est pas fournie, **la clé n'existe qu'en clair, sur ce disque**.
**Gravité** : perdre cette clé interdit **définitivement** toute mise à jour de l'application sous
le même `applicationId` (`[DÉRIVÉ]` : la signature Android est immuable). C'est, avec l'absence de
transfert externe, la vulnérabilité la plus sérieuse de l'ensemble.

---

# Ce que je ne recommande pas, et pourquoi

| Proposition | Verdict | Motif mesuré |
|---|---|---|
| Corriger les dénominateurs de l'apprentissage (V3) | **Refusée** | Démontre une **dégradation** de 2,24 points |
| Remplacer la divergence par `ln(p_modèle/p_marché)` (V-D1) | **Refusée** | ROI de −36,4 % à −53,1 % : pire que l'existant |
| Corriger une prétendue erreur d'unité de NA-04 | **Refusée** | Il n'y a pas d'erreur d'unité : le record est un temps total |
| Nouveaux paliers du critère discipline | **Refusée** | Dupliquerait le critère record (C) |
| Exclure tous les absents de l'arrivée (V2) | **Refusée** | Retire de vrais perdants (5 108 disqualifiés) |
| Régularisation rétroactive des tickets | **Refusée** | Second apprentissage interdit ; historique tronqué |
| Présenter « divergence ≥ 60 » comme un pari de valeur | **Refusée** | ROI −9,5 %, celui de la tranche de cotes, aucune sélection gagnante |

---

# Rappel des protections, inchangées

19 formules et critères, poids IA, descente de gradient, seuils, TOP3 Learning, ELO historique,
calibration, normalisation de production, VerdictGain, verdicts B0/B1, règles B1-T12, mise par
composante du Gagnant+Placé, intitulé « Gain gagné », `reduce(MAX)`, périodes des stats IA,
`analyseJourneeComplete()`, cotes, **β = 1** (chantier 56), **λ = 0**, R = 30 min,
Σ poids bruts = **1,26**, `_maxPronostics = 600`, `_maxPronosticsAge = 90`, **18 coefficients
externes désactivés**, `kPurgeE1CActivee = false`, règles métier PMU.
**Aucun second moteur. Aucun double apprentissage. Aucun recalcul rétroactif.**
