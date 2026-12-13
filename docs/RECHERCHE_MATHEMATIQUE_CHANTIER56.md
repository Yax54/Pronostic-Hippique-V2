# Recherche mathématique — chantier 56 (PC-14, PC-04, PC-05, PC-06, PC-07, PC-20, NA-20)

Document persistant, alimenté au fil des expériences. Rien ici ne modifie la production.
Étiquettes : `[MESURÉ]` (sortie d'un script conservé), `[DÉMONTRÉ]` (algèbre), `[DÉRIVÉ]`, `[HYPOTHÈSE]`, `[NON MESURABLE]`.

## 0. Où sont les pièces

| Pièce | Chemin |
|---|---|
| Scripts (copie versionnée) | `outils/recherche_math/*.py` |
| Sorties chiffrées (copie versionnée) | `outils/recherche_math/resultats/*.log` |
| Harnais d'extraction (producteur + moteur réels) | `test/recherche/extraction_corpus_recherche_test.dart` (inactif sans `RECHERCHE_CORPUS`) |
| Corpus (hors dépôt, 754 Mo) | `/home/user/recherche_math/corpus/{brut,admissible,rapports,extraits,temoin_avant_course}` |
| Répertoire de travail d'origine | `/home/user/recherche_math/{scripts,resultats}` |

Reconstitution complète, dans l'ordre : `01_collecte_corpus.py 2026-10-01 2026-12-11` → `02_admissibilite_et_preparation.py`
→ `03_programmes_admissibles.py` → `RECHERCHE_CORPUS=/home/user/recherche_math/corpus flutter test test/recherche/extraction_corpus_recherche_test.dart` (23 min)
→ `05_collecte_rapports.py` → `06_jeu_analyse.py` → scripts `10_…` et suivants. Les scripts lisent des chemins absolus sous `/home/user/recherche_math`.

## 1. PC-14 étape 0 — le jeu de données et son admissibilité temporelle

**Provenance.** API publique PMU (`online.turfinfo.api.pmu.fr/rest/client/61/programme/…`), lue une fois, fichiers conservés tels que reçus.
72 journées, du 01/10/2026 au 11/12/2026. 2 632 courses de réunions françaises ; 2 614 avec arrivée ; 5 336 fichiers ;
SHA-256 de l'ensemble brut `0b1a49a768bae0e4a771ea50864b2ef8b6b8405a453252f6e8c7502dfc4ff781`. `[MESURÉ]` `02_admissibilite.log`

**Jeu d'analyse.** 2 534 courses, 30 378 partants, rejoués chronologiquement dans `ZoneTurfService.chargerProgramme` puis
`IaPronosticEngine.analyserCourseAvecCriteres` ; ELO alimenté par `EloService.mettreAJourApresArrivee` après chaque course (2 534 « persistee »).
Les 80 courses manquantes sont écartées par le producteur lui-même (voir §10, constat annexe). `[MESURÉ]` `04_extraction.log`, `06_jeu.log`

**Fidélité.** Score brut pondéré + normalisation recalculés en Python contre le `scoreIA` rendu par le moteur :
écart maximal 1,8·10⁻¹³ sur 30 378 partants. Les variantes Python partent donc exactement des valeurs de production. `[MESURÉ]` `10_criteres.log`

**Contrôles de fuite temporelle.** `[MESURÉ]` `02_admissibilite.log`, `00_temoin_apres.log`

| Contrôle | Résultat |
|---|---|
| L1 cote de référence (`dernierRapportReference`) | médiane 30 min avant le départ ; 30 712 / 31 354 strictement avant ; 2 388 courses dont tous les partants ont une cote antérieure au départ |
| L2 cote directe (`dernierRapportDirect`) | 31 389 / 31 453 postérieures au départ : **inutilisable**, retirée du corpus admissible |
| L3 musique | 1er jeton = place de la dernière course antérieure : 25 850 / 25 965 ; = place du jour : 3 224 / 25 965 (coïncidences) |
| L4 historique détaillé | 0 ligne datée du jour ou après, sur 141 251 |
| L5 témoin avant/après (13/12/2026, 57 courses lues ≥ 20 min avant le départ puis après l'arrivée, 746 partants) | musique, nombre de courses, victoires, places, gains, déferrage, œillères, inédit, avis, supplément, engagement, corde, handicap, historique : **0 différence** ; driver et statut : 4 (non-partants tardifs) ; cote de référence : 731 différentes |

Conséquences :
1. Les critères tirés de la musique, des gains et de l'historique sont admissibles. `[MESURÉ]`
2. La cote de référence finale est celle d'environ T−30 min. Elle est admissible pour un pronostic émis à T−30 ou après,
   **pas pour un pronostic du matin** : toute mesure ci-dessous qui contient la cote vaut « pronostic à T−30 ». `[MESURÉ]` (L5 : elle bouge jusque-là)
3. En production, `zone_turf_service.dart:1676-1683` lit d'abord la cote directe, puis la référence. Avant la course, la cote directe est un relevé en cours
   (témoin du 13/12 : présente pour 252 partants sur 281, relevé vieux de 4,7 min en médiane) : elle est admissible. Sur une course passée, elle est
   postérieure au départ : tout rejeu, backtest ou Laboratoire qui **recalcule** les notes d'une course terminée contient la cote finale. `[MESURÉ]` par lecture + L2

**Découpage.** Apprentissage : jours 0 à 47 (01/10 → 17/11, 1 687 courses). Épreuve : jours 48 à 71 (18/11 → 11/12, 847 courses, 787 à cote admissible).
Fixé avant toute mesure, jamais déplacé. Intervalles à 95 % par rééchantillonnage des **journées** (les courses d'un même jour ne sont pas indépendantes).

**Limites du jeu.** Poids par défaut (aucun apprentissage rejoué) ; critère R (mouvement de cote) neutre faute de relevés ; critère entraîneur constant ;
ELO parti de zéro le 01/10 ; 72 jours d'une seule saison (automne).

## 2. Section A — les 19 critères `[MESURÉ]` `10_criteres.log`

### 2.1 Échelles, valeurs neutres, saturation

| Critère | min–max | moyenne | σ dans la course | valeur modale (part) | courses où il est constant |
|---|---|---|---|---|---|
| forme | 0–100 | 36,6 | 20,4 | 0 (10,6 %) | 1,1 % |
| gains | 0–100 | 58,9 | 24,4 | 100 (8,2 %) | 1,6 % |
| record | 0–100 | 51,7 | 21,2 | 50 (67,0 %) | 25,8 % |
| cote | 10–92 | 25,2 | 16,7 | **10 (38,3 %)** | 0 % |
| constance | 0–100 | 41,9 | 22,9 | 0 (9,6 %) | 1,1 % |
| victoires | 0–100 | 12,0 | 15,5 | 0 (61,1 %) | 11,3 % |
| discipline | 50–90 | 61,3 | 13,4 | 50 (65,8 %) | 14,5 % |
| distSpec | 0–100 | 51,1 | 20,5 | 41 (8,4 %) | 1,1 % |
| jockey | 26–100 | 51,5 | 13,7 | 50 (77,4 %) | 20,2 % |
| repos | 10–96 | 67,7 | 23,8 | 92,6 (5,5 %) | 0,9 % |
| hippo | 0–100 | 50,1 | 8,9 | 50 (64,6 %) | 18,2 % |
| entraîneur | 50–50 | 50 | 0 | 50 (100 %) | 100 % |
| elo | 19–55 | 44,8 | 5,3 | 50 (56,7 %) | 19,4 % |
| terrain | 0–100 | 47,3 | 13,4 | 50 (72,4 %) | 53,6 % |
| divergence | 25–90 | 66,4 | 19,5 | **90 (33,7 %)** | 0,8 % |
| poidsRel | 15–85 | 49,3 | 9,0 | 50 (74,0 %) | 54,1 % |
| progression | 38–68 | 54,5 | 3,6 | 62 (18,9 %) | 11,4 % |
| mouvCote | 50–50 | 50 | 0 | 50 (100 %) | 100 % (rejeu sans relevés) |
| placeDepart | 38–65 | 49,8 | 3,8 | 50 (80,5 %) | 81,1 % |

Constats :
- **Saturation de la cote** : 38,3 % des partants sont au plancher 10 (cote ≥ 20,8). Le critère ne distingue plus un 21/1 d'un 150/1.
- **Saturation de la divergence** : un partant sur trois est au plafond 90 (NA-03 confirmé à l'échelle).
- **ELO** : plage 19–55 ; un cheval inconnu vaut 50, un cheval noté ne dépasse jamais 55 (NA-12 confirmé : avoir couru fait baisser la note).
- Sept critères ont une valeur neutre chez plus de 60 % des partants : ils ne parlent que pour une minorité de chevaux.

### 2.2 Pouvoir discriminant de chaque critère seul

Concordance = probabilité que le gagnant ait une note supérieure à un perdant de la même course (0,5 = hasard).

| Critère | Concordance [IC 95 %] | | Critère | Concordance [IC 95 %] |
|---|---|---|---|---|
| **cote** | 0,739 [0,730 ; 0,749] | | repos | 0,544 [0,532 ; 0,555] |
| divergence | 0,638 [0,627 ; 0,651] | | progression | 0,540 [0,531 ; 0,550] |
| constance | 0,612 [0,600 ; 0,622] | | jockey | 0,539 [0,533 ; 0,547] |
| forme | 0,609 [0,596 ; 0,620] | | record | 0,535 [0,526 ; 0,546] |
| distSpec | 0,604 [0,591 ; 0,618] | | terrain | 0,518 [0,510 ; 0,526] |
| gains | 0,594 [0,581 ; 0,606] | | elo | 0,516 [0,506 ; 0,528] |
| victoires | 0,585 [0,576 ; 0,594] | | placeDepart | 0,516 [0,511 ; 0,522] |
| | | | discipline | 0,514 [0,506 ; 0,521] |
| | | | hippo | 0,511 [0,502 ; 0,520] |
| **poidsRel** | **0,471 [0,463 ; 0,479] — inversé** | | entraîneur, mouvCote | 0,500 (constants) |

Références : score IA brut 0,672 [0,659 ; 0,683] ; marché (1/cote de référence) 0,747 [0,738 ; 0,756].

- **Anomalie nouvelle — `poidsRel` est orienté à l'envers.** `[MESURÉ]` Le critère récompense le cheval moins chargé que la moyenne ; or le gagnant est
  plus souvent le cheval plus chargé (en handicap, le poids suit la valeur). Intervalle entièrement sous 0,5.
- La divergence tire toute sa valeur de la cote : voir §4 (PC-04).

### 2.3 Corrélations dans la course, doubles comptes

Corrélations calculées sur les notes centrées par course (pas tous chevaux confondus, cf. expertise §8.7) :
forme ~ constance **+0,856** ; cote ~ divergence +0,573 ; forme ~ distSpec +0,509 ; constance ~ distSpec +0,490 ; forme ~ victoires +0,478.
Nombre effectif de dimensions : 11,5 sur 17 critères variables.

Double compte démontré : forme + constance + victoires + distSpec portent 37,9 % du poids effectif et 46,5 % de l'influence, pour une seule source (la musique).

### 2.4 Contribution effective au classement

Colonnes : poids effectif moyen ; part d'influence (poids × σ dans la course) ; ablation = effet de la mise à zéro du poids ;
coefficient du logit conditionnel multivarié ajusté sur l'apprentissage (z = coefficient / erreur type).

| Critère | Poids | Influence | 1er change | Δ taux 1er | Δ log-loss épreuve | Logit z |
|---|---|---|---|---|---|---|
| forme | 21,1 % | 25,8 % | 27,5 % | **+1,14 pt** | **−0,0212** | −0,7 |
| gains | 11,0 % | 16,1 % | 17,6 % | −1,58 | +0,0030 | +1,9 |
| record | 8,5 % | 10,7 % | 13,1 % | −0,59 | +0,0016 | +2,5 |
| cote | 6,8 % | 6,8 % | 11,4 % | −2,37 | +0,0366 | **+21,2** |
| constance | 7,6 % | 10,4 % | 9,2 % | +1,07 | −0,0091 | +1,8 |
| victoires | 3,4 % | 3,1 % | 4,1 % | 0,00 | +0,0005 | +3,3 |
| discipline | 1,7 % | 1,4 % | 1,5 % | +0,16 | −0,0001 | −1,0 |
| distSpec | 5,8 % | 7,2 % | 8,3 % | −0,04 | −0,0016 | +0,9 |
| jockey | 5,1 % | 4,2 % | 5,2 % | −0,12 | −0,0008 | +0,5 |
| repos | 2,2 % | 3,1 % | 4,1 % | −0,20 | +0,0015 | +3,9 |
| hippo | 2,9 % | 1,5 % | 0,8 % | −0,12 | +0,0003 | −1,1 |
| entraîneur | 2,9 % | 0 % | 0 % | 0 | 0 | 0 |
| elo | 3,6 % | 1,1 % | 0,7 % | +0,04 | +0,0006 | −0,3 |
| terrain | 3,6 % | 2,9 % | 2,0 % | 0,00 | +0,0007 | +0,4 |
| divergence | 2,9 % | 3,4 % | 4,2 % | −0,39 | +0,0135 | +6,4 |
| poidsRel | 2,2 % | 1,2 % | 0,9 % | −0,24 | −0,0009 | +0,6 |
| progression | 2,2 % | 0,5 % | 0,5 % | 0,00 | +0,0003 | +4,1 |
| mouvCote | 4,4 % | 0 % | 0 % | 0 | 0 | 0 |
| placeDepart | 2,2 % | 0,5 % | 0,4 % | 0,00 | +0,0003 | +2,0 |

Lecture (Δ négatif de log-loss = le pronostic est **meilleur sans** le critère) :
- **La forme, premier poids du moteur, dégrade le pronostic à sa pondération actuelle** : la retirer améliore le taux du premier (+1,14 pt) et la log-loss.
  Elle n'est pas inutile seule (concordance 0,609) ; elle est sur-pondérée et redondante avec constance, victoires et distSpec.
- **La cote porte l'essentiel de l'information** (z = 21) avec 6,8 % du poids.
- 7,3 % du poids effectif (entraîneur, mouvCote) est porté par des constantes dans ce rejeu ; en production le mouvement de cote varie dans la fenêtre des 30 min.

### 2.5 Comparaison hors échantillon (787 courses d'épreuve à cote admissible)

| Pronostic | 1er = gagnant [IC 95 %] | Top 3 | Log-loss [IC 95 %] |
|---|---|---|---|
| Hasard | 7,8 % | 25,3 % | 2,4596 |
| **IA actuelle** (score brut, poids par défaut) | **21,1 %** [18,5 ; 24,1] | 39,7 % | 2,3144 [2,2592 ; 2,3660] |
| 17 critères sans cote ni divergence, poids ajustés | 18,6 % [15,5 ; 21,4] | 37,5 % | 2,3554 |
| 19 critères, poids ajustés par logit conditionnel | 26,6 % [23,4 ; 29,7] | 47,7 % | 2,1102 |
| **Marché seul** (favori de la cote de référence) | **27,4 %** [24,5 ; 30,6] | 47,8 % | 2,0872 [2,0286 ; 2,1473] |
| Marché + score IA | 27,7 % | 48,4 % | 2,0885 |
| Marché + 17 critères | 27,1 % | 47,7 % | 2,0950 |

Écarts appariés (mêmes courses) :
- IA actuelle − marché : log-loss **+0,2271 [+0,1775 ; +0,2691]** ; taux du premier **−6,35 pts [−9,79 ; −2,90]**. L'IA actuelle est moins bonne que le favori du marché. Significatif.
- 19 critères ré-pondérés − IA actuelle : log-loss **−0,2041 [−0,2479 ; −0,1510]** ; taux du premier **+5,46 pts [+2,44 ; +8,30]**. Significatif.
- (Marché + score IA) − marché : +0,0013 [−0,0068 ; +0,0092]. **Aucun apport démontré** du score IA au-delà de la cote.
- (Marché + 17 critères) − marché : +0,0077 [−0,0051 ; +0,0213]. Idem.

Conclusions `[MESURÉ]`, portée : pronostic à T−30, poids par défaut, automne 2026.
1. Avec ses poids par défaut, l'IA fait mieux que le hasard et **moins bien que le favori du marché**.
2. Les mêmes 19 notes, autrement pondérées, rejoignent le marché : la perte vient de la **pondération**, pas des données.
3. Hors cote, les 17 autres critères font 18,6 % : l'information propre du moteur est réelle mais inférieure à celle de la cote.
4. Rien ne montre, sur 787 courses, que le moteur ajoute de l'information à la cote de T−30. Certains critères gardent un signal à cote donnée
   (progression z = +3,8 ; repos +3,4 ; victoires +2,9 ; record +2,6 ; forme **−2,1**), trop faible pour ressortir hors échantillon à cet effectif.

## 3. PC-20 — normalisation et taille du peloton `[MESURÉ]` `10_criteres.log`

Formule actuelle : `affiché = r·normé + (1 − r)·brut`, `r` = 0,40 (≤ 6 partants), 0,60 (7–12), 0,75 (≥ 13) ; le premier a `normé = 100`.

| Partants | Courses | Brut moyen du 1er | Affiché moyen du 1er | ≥ 75 (« FAVORI IA ») | ≥ 80 (seuil Simple Gagnant) | **Le 1er gagne** |
|---|---|---|---|---|---|---|
| ≤ 6 | 125 | 64,8 | 78,9 | 80,0 % | 47,2 % | **28,8 %** |
| 7–12 | 1 208 | 63,5 | 85,4 | 99,9 % | 95,0 % | **24,8 %** |
| ≥ 13 | 1 201 | 62,7 | 90,7 | 100 % | 100 % | **18,1 %** |

**Anomalie démontrée.** Le score affiché du premier **monte** avec la taille du champ alors que sa fréquence de victoire **baisse**.
Dans un champ de 13 partants ou plus, le premier dépasse toujours 85 et franchit tous les seuils ; il gagne 18 fois sur 100.
Dans un champ de 6 ou moins, il gagne 29 fois sur 100 et n'atteint 80 qu'une fois sur deux. À score affiché égal (tranche 85 et plus) :
33,3 % (≤ 6), 27,5 % (7–12), 18,1 % (≥ 13). Les seuils fixes comparés à ce score sélectionnent donc en priorité les courses où l'IA a le moins de chances.

Biais de champ des critères relatifs (moyenne ≤ 6 / 7–12 / ≥ 13) : gains 49,4 / 52,3 / 63,8 (rapport au maximum du champ, qui croît avec le nombre de partants) ;
cote 44,1 / 29,1 / 21,9 ; forme 52,4 / 39,8 / 33,8.

**Formule proposée (variante isolée, non branchée).** Remplacer, pour toute décision, le score affiché par une probabilité de victoire :
`pᵢ = exp(β·Cᵢ) / Σⱼ exp(β·Cⱼ)`, somme sur les partants de la course, `Cᵢ` = score brut, β = 0,0620 (maximum de vraisemblance sur l'apprentissage).
- Justification : c'est la seule transformation monotone du score brut qui (a) laisse le classement inchangé, (b) somme à 1 dans la course,
  (c) décroît mécaniquement quand le champ grandit. Un seul paramètre, estimé hors épreuve.
- Mesure : probabilité moyenne du premier 36,3 % / 25,5 % / 17,8 % contre fréquences observées 28,8 % / 24,8 % / 18,1 %. L'ordre est rétabli ;
  l'accord est bon à 7 partants et plus, **trop optimiste dans les petits champs** (125 courses, intervalle large) : une calibration par taille de champ reste à mesurer (§7).
- Limite : la qualité de `p` reste celle du score brut (§2.5). La normalisation d'affichage peut rester telle quelle : elle est monotone et ne change aucun rang.
- Intégration future : `ia_pronostic_engine.dart` (fonction pure à côté de `_appliquerNormalisation`), seuils de `recommandation_pari_service.dart:380-480` exprimés en probabilité.
  Mécanisme protégé (seuils, normalisation) : **arbitrage ARB-A11**.
- Tests nécessaires : somme à 1 ; invariance du classement ; décroissance avec N à scores égaux ; non-régression des rangs sur le corpus.

Égalités de scores (section B) : aucun ex æquo exact en tête sur 2 534 courses ; écart 1er–2e inférieur à 0,05 point dans 17 courses, à 0,5 dans 171 (6,7 %),
à 1 dans 354 (14,0 %) ; 63 courses contiennent deux partants de score brut identique à 9 décimales (hors tête).

## 4. PC-04 — divergence forme/cote `[MESURÉ]` `20_variantes_criteres.log`

**Formule actuelle** (`zt_models.dart:831-857`) : `cote attendue = 1000 / forme` bornée [1,5 ; 50] ; `ratio = cote attendue / cote` ; paliers 25 à 90 ; neutre (50) sous une cote de 2,5.

**Anomalie confirmée à l'échelle.**
- Note moyenne par tranche de cote : [1 ; 2,5[ 50,0 · [2,5 ; 4,4[ **90,0** · [4,4 ; 8[ 86,8 · [8 ; 15[ 77,8 · [15 ; 30[ 63,6 · ≥ 30 42,7. Corrélation avec −ln(cote) : 0,683.
  Le critère est une seconde note de cote, décroissante, avec un trou pour les grands favoris.
- 10 240 partants sur 30 378 (33,7 %) sont au plafond 90.
- À cote donnée, il n'apporte rien de démontré : z = +1,9 ; Δ log-loss d'épreuve −0,0022 [−0,0048 ; +0,0004].

**« Paris de valeur »** — 1 € Simple Gagnant, dividendes officiels, 787 courses d'épreuve :

| Sélection | Paris | Gagnants | ROI [IC 95 %] |
|---|---|---|---|
| Tous les partants | 9 541 | 8,3 % | −25,0 % [−31,0 ; −19,0] |
| Divergence actuelle ≥ 60 (règle de `roi_value_service.dart:257`) | 5 333 | 11,5 % | −9,5 % [−15,8 ; −2,6] |
| Divergence actuelle ≥ 80 | 4 115 | 12,6 % | −12,0 % [−19,0 ; −3,9] |
| Divergence actuelle ≤ 38 (« faux favori ») | 1 395 | 1,4 % | −45,9 % [−70,5 ; −20,8] |
| **V-D1** `ln(p_modèle / p_marché)` ≥ 0,2 | 4 889 | 4,2 % | −36,4 % [−47,3 ; −24,6] |
| V-D1 ≥ 0,5 | 3 475 | 3,1 % | −47,0 % [−58,0 ; −34,5] |
| V-D1 ≥ 0,8 | 2 306 | 2,2 % | −53,1 % [−66,4 ; −38,3] |
| V-D1 ≤ −0,5 | 1 689 | 17,7 % | −11,5 % [−23,4 ; +1,0] |

Lecture :
- La règle actuelle « divergence ≥ 60 » retient 56 % des partants, ceux de cote 2,5 à 15. Son ROI (−9,5 %) est celui de cette tranche de cotes
  (§7 : −12 à −17 % entre 3 et 12), pas un signe de valeur. Elle perd moins que la moyenne parce qu'elle évite les gros outsiders. **Aucune sélection n'est gagnante.**
- **Variante V-D1 écartée.** L'expertise proposait `ln(p_modèle / p_marché)` (modèle = 16 critères hors cote, ajusté sur l'apprentissage).
  Elle est mathématiquement fondée, mais comme règle de sélection elle fait **pire** : quand le modèle sans cote contredit le marché, c'est le marché qui a raison.
  Sur l'apprentissage son coefficient à cote donnée est positif (z = +6,0) ; hors échantillon l'apport est nul (Δ log-loss +0,0031 [−0,0084 ; +0,0131]).
- Recommandation : ne pas présenter la divergence comme un détecteur de valeur. Deux options à arbitrer (ARB-A4) : (a) neutraliser le critère (50) ;
  (b) le laisser tel quel en le renommant. Dans les deux cas, retirer le libellé « pari de valeur » fondé sur lui. Aucune formule de remplacement n'est démontrée.
- Fichiers : `zt_models.dart:831`, `roi_value_service.dart:257`, `roi_tab_value.dart`. Tests : note = 50 partout (option a) ; libellés.

## 5. PC-05 — discipline (G) et distance (H) `[MESURÉ]` `20_variantes_criteres.log`

**Rectification de l'expertise (NA-04, C-3).** Dans le chemin réel du producteur, le « record » n'est pas une réduction kilométrique :
`zone_turf_service.dart:4236-4250` multiplie la meilleure réduction (à distance strictement identique) par la distance de la course et écrit un **temps total**.
Les valeurs mesurées le confirment dans toutes les disciplines (tableau ci-dessous : 115 à 280 secondes en médiane, jamais 70 à 80).
`distance / record` est donc bien une vitesse en m/s. **Il n'y a pas d'erreur d'unité.** L'anomalie vient des paliers.

| Discipline | Record médian (s) | Vitesse médiane (m/s) | Record présent | Valeurs de G quand il est présent |
|---|---|---|---|---|
| Attelé | 205,2 | 13,3 | 25,2 % | 85 : 3 612 sur 3 727 |
| Monté | 206,6 | 13,3 | 31,7 % | 85 : 778 sur 786 |
| Plat | 115,2 | 16,0 | 48,8 % | 85 × modulateur de catégorie (74,8 / 78,2 / 85 / 90,1) |
| Haies | 259,2 | 13,8 | 32,4 % | idem |
| Steeple | 279,7 | 13,2 | 36,2 % | idem |

- Paliers du code : 9, 10,5 et 12 m/s. Vitesse minimale observée 9,4 ; **99,4 % des records dépassent 12** : le palier maximal est toujours atteint.
- Le modulateur de catégorie est commun à toute la course. Dans une course, G vaut donc une constante si le cheval a déjà couru exactement cette distance, 50 sinon.
  Concordance de G : 0,514 [0,506 ; 0,521] ; de l'indicatrice « un record existe » : 0,513 [0,506 ; 0,520]. **G est cette indicatrice.**
- H (distSpec) n'est pas une simple copie de la forme dans le chemin réel : à forme et constance données, z = +7,5. La branche « copie » (forme × 1,15 ou × 0,90)
  ne concerne que les chevaux sans historique à ±100 m. La rectification de C-3 (« devient une copie de A ») ne vaut que pour cette branche.

**Variantes isolées.**
- V-G1 : `G = 50 + 5 × (médiane des réductions du champ − ma réduction)`. Concordance 0,536, identique à celle du critère C (record) : 0,535. À critère C donné, z = +1,5.
  **Écartée : c'est l'information du critère C, comptée une seconde fois.**
- G neutralisé (50) : Δ log-loss −0,0001 [−0,0009 ; +0,0007]. H neutralisé : −0,0016 [−0,0058 ; +0,0028]. Aucun effet mesurable (poids 1,7 % et 5,8 %).

Recommandation : G ne mesure pas une aptitude à la discipline. Le corriger par de nouveaux paliers reviendrait à dupliquer C. Options (ARB-A5) : neutraliser G, ou le garder
en le décrivant pour ce qu'il est (« a déjà couru cette distance »). Aucun gain de pronostic n'est à attendre dans un sens ou dans l'autre. H : ne pas modifier.

## 6. PC-06 — musique, ELO, références de cotes `[MESURÉ]` `20_variantes_criteres.log`

Les fonctions forme, constance et victoires ont été réécrites en Python ; écart avec le moteur : **0 sur 30 378 partants** pour chacune. Les variantes partent de là.

### 6.1 Musique

236 903 performances lues dans les musiques du corpus.

| Constat | Effectif |
|---|---|
| Performances ignorées par l'expression actuelle (ni lues ni comptées) | 7 503 (3,2 %) : place + `s` 4 944 ; place + `c` 812 ; `A` + `s`/`c` 394 ; code `T` 679 ; code `J` 455 ; `0s` 131 ; divers 88 (`21_controles_musique_v3.log`) |
| … selon la course du jour | steeple 4 030, haies 2 032, cross 1 105, plat 257, trot 79 |
| **Jetons `0`** (place au-delà de la 9ᵉ), traités comme non-partant et **ignorés** | **26 849 (11,3 %)** |

- NA-07 confirmé : pour un cheval d'obstacle, les courses de steeple et de cross ne comptent pas.
- **Anomalie nouvelle (RM-01).** `_parserMusique` range `0a`, `0p`… dans le groupe « non-partant » et les ignore. Or `0` signifie « arrivé au-delà de la 9ᵉ place » :
  sur 1 742 musiques commençant par `0`, la dernière course antérieure de l'historique détaillé porte une place ≥ 10 dans 1 636 cas, < 10 dans 8, aucune place chiffrée dans 98
  (`21_controles_musique_v3.log`). Une contre-performance est donc effacée de la forme au lieu d'être comptée. 42,7 % des notes de forme en sont modifiées.
- Les codes `J`, `G`, `U`, `C`, `E` (502 performances) restent ignorés par toutes les variantes : leur sens n'a pas été vérifié.

| Variante | Forme, toutes courses | Forme, obstacle (351) | Constance, toutes | Constance, obstacle |
|---|---|---|---|---|
| Actuel | 0,609 [0,596 ; 0,620] | 0,623 [0,589 ; 0,657] | 0,612 | 0,605 |
| V-M1 : suffixes `s c o` acceptés ; codes `T`, `R` comptés comme incidents | 0,612 | **0,647** [0,615 ; 0,678] | 0,615 | 0,628 |
| V-M2 : `0` = 10ᵉ place | 0,618 [0,607 ; 0,630] | 0,631 | 0,619 | 0,609 |
| **V-M3 : V-M1 + V-M2** | **0,620** [0,609 ; 0,630] | 0,644 | **0,623** | **0,634** |

Effet sur le score IA complet, poids inchangés (épreuve) :
- V-M3, 847 courses : Δ log-loss **−0,0107 [−0,0194 ; −0,0009]** (amélioration significative) ; Δ taux du premier +0,71 pt [−0,61 ; +1,91] (non significatif).
- V-M1, 137 courses d'obstacle : Δ log-loss **−0,0537 [−0,1144 ; −0,0041]** ; Δ taux du premier +5,11 pts [−0,02 ; +10,26].

Recommandation : **V-M3**. Amélioration démontrée sur la log-loss, favorable sans être établie sur le taux du premier. Formule protégée : arbitrage ARB-A7.
Intégration : `zt_models.dart:337` (`_parserMusique`) et `ia_pronostic_engine.dart` (`_extrairePositions`) — les deux expressions doivent rester identiques ;
classes de suffixes `[amhpsco]`, codes d'incident `[AaTtRr]`, et `0x` rendu comme position 10 non pénalisée.
Tests : `1s2c` lu comme [1, 2] ; `0a` lu comme position 10 ; `Ts`, `Ah` pénalités ; parenthèses d'année ignorées ; non-régression sur une musique de trot sans `0`.
Conséquence : toutes les notes forme, constance, victoires, distSpec, divergence changent ; date de rupture à écrire.

### 6.2 ELO

- 13 152 partants sur 30 378 ont une note (ELO parti de zéro le 01/10). Rating : min 1 354, médiane 1 500, max 1 640.
- Note du critère : 37,9 en moyenne pour un cheval connu, 50 pour un inconnu. **99,5 % des chevaux connus sont sous 50 ; 98,6 % des chevaux connus qui gagnent aussi.**
- Dans les 1 607 courses mêlant connus et inconnus, les connus gagnent plus souvent (8,9 % contre 7,2 %) et sont notés plus bas.

Variante V-E1 : `note = 50 + (rating − 1500) / 8` (même pente, point neutre à la valeur initiale).
- Courses mixtes : concordance 0,520 [0,504 ; 0,536] → **0,585 [0,571 ; 0,601]**. Courses où tous sont connus : inchangée (transformation affine).
- À forme donnée, l'ELO ainsi centré porte une information propre : z = +6,9.
- Effet sur le score IA complet : nul (Δ log-loss −0,0003 [−0,0011 ; +0,0006]) parce que le critère pèse 3,6 % et varie peu.

Recommandation : V-E1 corrige une incohérence démontrée, sans effet mesurable sur le pronostic à poids actuels. Arbitrage ARB-A8. Fichier : `zt_models.dart:757`.
Tests : rating 1 500 → 50 ; inconnu → 50 ; monotonie ; bornes [0 ; 100]. La variante à incertitude (type Glicko) n'a pas été mesurée : 72 jours d'historique ELO ne suffisent pas.

### 6.3 Cotes : niveau, mouvement, référence

Mesure faite entre la cote de référence (T−30) et la cote finale. La cote finale est postérieure au départ : elle sert ici de borne d'information, pas de donnée de pronostic.
- `Δ = ln(cote réf.) − ln(cote finale)` : écart-type 0,534. La cote bouge beaucoup dans la dernière demi-heure.
- Logit sur [niveau final, mouvement] : niveau 1,064 (z = 31,3) ; **mouvement à niveau final donné −0,014 (z = −0,2)**.
  Une fois la dernière cote connue, le chemin qui y a mené n'apporte rien. `[MESURÉ]`
- Conséquences :
  1. Le critère D (cote) doit lire la cote la plus récente admissible ; c'est ce que fait β = 1 pour la composante cote (§8).
  2. Le critère R (mouvement) ajouté à D compte deux fois la même cote et extrapole la tendance. Rien ne le justifie sur cet intervalle. `[MESURÉ]` pour T−30 → départ ;
     `[NON MESURABLE]` ici pour matin → T−30 (aucune cote du matin dans le corpus).
  3. Variation relative ou écart de logarithmes : les deux sont des fonctions monotones du même rapport ; le classement des mouvements est identique (concordance 0,656 dans les deux cas).
     Le logarithme n'améliore pas le pouvoir prédictif ; il rend les paliers symétriques (4 → 2 et 2 → 4 valent −0,693 et +0,693, contre −50 % et +100 %). Intérêt de cohérence seulement.
  4. NA-23 (référence = premier relevé observé) reste vrai par lecture ; son effet ne peut pas être mesuré sans relevés horodatés (PC-21).

## 7. Section E — probabilités `[MESURÉ]` `40_externes_probabilites_labo.log`

Sept grandeurs à ne pas confondre, avec la mesure de l'écart entre chacune :

| Grandeur | Définition | Mesure |
|---|---|---|
| Score IA | somme pondérée de notes, puis normalisation d'affichage | lu comme une probabilité (score/100) : erreur de calibration **36,3 points** ; un score de 66 correspond à 12 % de victoires |
| Probabilité estimée | `softmax(β·score brut)` dans la course, β = 0,0620 | erreur de calibration 0,73 pt ; log-loss 2,3144 |
| Probabilité du marché | `(1/cote) / Σ(1/cote)` | `Σ(1/cote)` vaut 1,154 en médiane : `1/cote` seul surestime de 15 % ; normalisée : erreur 0,61 pt ; log-loss 2,0873 |
| Probabilité calibrée | paramètres ajustés hors épreuve (γ = 1,029 pour le marché ; marché + IA) | 0,58 pt et 0,37 pt |
| Probabilité de paiement | probabilité d'être dans les places payées (2 de 4 à 7 inscrits, 3 à partir de 8), modèle de Harville | erreur 2,1 pts ; **trop optimiste en haut** : 80,7 % prévus → 64,3 % payés |
| Probabilité de bénéfice net | probabilité que le retour dépasse la mise | Gagnant+Placé du favori IA : payé 47,2 %, bénéfice net 28,5 % |
| Espérance | `p × dividende − 1` | le dividende final vaut 0,905 × la cote lue à T−30 en médiane (0,59 à 1,27) : la cote lue n'est pas le prix payé |

**Favori de l'IA, 1 € par pari, 2 534 courses, dividendes officiels :**

| Pari | Payé | Bénéfice net > 0 | Retour | ROI [IC 95 %] |
|---|---|---|---|---|
| Simple Gagnant | 21,8 % | 21,8 % | 88,5 % | −11,5 % [−21,3 ; −0,9] |
| Simple Placé | 47,2 % | 47,2 % | 85,1 % | −14,9 % [−19,9 ; −9,6] |
| Gagnant+Placé (1 € + 1 €) | 47,2 % | **28,5 %** | 86,8 % | −13,2 % [−19,7 ; −5,9] |

Quand le favori IA est placé sans gagner en Gagnant+Placé, le retour est inférieur à la mise dans 68,6 % des cas. « Payé » et « gagnant » ne sont pas synonymes.

**Rendement par tranche de cote** (toutes courses à cote admissible) : [1 ; 2[ −12,4 % · [2 ; 3[ +1,9 % [−9,1 ; +12,0] · [3 ; 5[ −14,2 % · [5 ; 8[ −12,1 % · [8 ; 12[ −17,4 % ·
[12 ; 20[ −10,8 % · [20 ; 40[ **−27,4 %** · ≥ 40 **−40,8 %**. Le biais favori/outsider est net ; aucune tranche n'est significativement positive.

**Paris à espérance estimée positive** (`p` = marché + IA, cote de référence) : 410 paris, ROI réel **−34,8 % [−56,1 ; −10,4]**.
Une espérance calculée avec la cote de T−30 et une probabilité qui ne bat pas le marché ne désigne pas de pari rentable. `[MESURÉ]`

**Méthodes d'amélioration, par ordre de preuve.**
1. Démontrée : remplacer toute lecture « score = probabilité » par `softmax(β·C)` dans la course (§3). Erreur de calibration 36 points → 0,7 point.
2. Démontrée : normaliser `1/cote` par la somme de la course avant tout calcul d'espérance ou de Kelly (PC-08).
3. Démontrée comme nécessaire, non résolue : la probabilité de paiement par Harville surestime les favoris ; un facteur de correction (Henery, Stern) est à ajuster — non fait.
4. Théorique : combinaison marché + IA. Sa calibration est la meilleure (0,37 pt) mais sa log-loss n'est pas meilleure que celle du marché seul (§2.5).

Intégration : une fonction pure `probabilitesVictoire(scoresBruts, beta)` et `probabilitesPaiementPlace(p, nbPlaces)` ; β stocké comme constante datée, réestimée hors production.
Tests : somme = 1 ; invariance par translation des scores ; Harville à 2 partants ; places = 2 de 4 à 7 inscrits.

## 8. Section B — formule `Sᵢ(t) = Bᵢ + [Cᵢ(t) − Cᵢ(t₀)] + λ·Eᵢ(t)`

**Algèbre** `[DÉMONTRÉ]`. Avec `Bᵢ = Cᵢ(t₀)` : `S = C(t₀) + β·[C(t) − C(t₀)] + λE = (1 − β)·C(t₀) + β·C(t) + λE`.
- À β = 1 et λ = 0 : `S ≡ C(t)`. `B` s'élimine : le score figé n'a aucune influence sur le classement. La formule est une identité, pas un modèle.
- Conditions de l'équivalence, lues dans `controlerCourseT0` : mêmes numéros des deux côtés (intersection) ; `C(t)` calculé avec les **poids figés à t₀** ;
  paramètres de normalisation figés en rejeu, redérivés en actualisation. Donc `S ≡ C(t ; poids de t₀)`, qui diffère du score « vivant » dès que l'apprentissage a déplacé les poids entre-temps.
- β est le curseur entre « ignorer l'actualisation » (0) et « ignorer t₀ » (1).

**β = 1 est-il le bon choix ?** `[MESURÉ]` pour la composante cote, sur T−30 → départ : à dernier niveau de cote donné, le mouvement n'apporte rien (§6.3, z = −0,2).
La dernière cote suffit ; garder une part de la cote de t₀ (β < 1) ou amplifier le mouvement (β > 1) ne serait pas justifié. C'est un appui mesuré pour β = 1.
`[NON MESURABLE]` ici pour l'intervalle matin → T−30 et pour les autres causes d'écart (non-partants, changement de driver) : il faut des couples (C(t₀), C(t)) réels.

**Arrondis** `[MESURÉ]` `40_…log`. `B + (C − B)` diffère de `C` d'au plus 1,4·10⁻¹⁴ (errata C-6).
- Plus petit écart non nul entre deux rangs consécutifs sur 30 378 partants : 6,1·10⁻⁵. Aucun classement d'écart non nul ne peut être inversé par l'arrondi.
- En revanche 63 courses (2,5 %) contiennent des partants de score brut **strictement égal** (174 partants, jamais en tête). Pour 4 de ces groupes,
  `B + (C − B)` n'est plus égal après arrondi : l'ordre entre ex æquo dépend alors du bruit d'arrondi.
- Recommandation : départage explicite et déterministe des égalités (numéro croissant) partout où un rang est attribué. Hors mécanisme protégé (ne change aucun score).
  Fichier : `ia_pronostic_engine.dart` (tris de `analyserCourseAvecCriteres` et de `controlerCourseT0`). Test : deux partants de notes identiques, B différents, rang stable.

**Double comptabilisation.** `E` ne doit contenir aucune donnée déjà notée par un des 19 critères. Mesuré au §9 : le « recul au départ » perd tout son effet à score IA donné
(z +5,3 → +1,2) : il est déjà dans les critères. Les cotes sont déjà comptées trois fois (D, O, R).

**Formulation supérieure ?** Deux candidates, aucune démontrée supérieure à ce jour :
- `S = (1 − β)·C(t₀) + β·C(t)` avec β estimé : non mesurable sans couples (t₀, t) ; l'indice disponible pointe vers β = 1.
- `ln pᵢ = a·ln p_marché,ᵢ + b·Cᵢ + cste` (combinaison en log-probabilités, §2.5) : a = 0,950 (z = 24,2), b = 0,114 par 10 points (z = 3,5) sur l'apprentissage ;
  hors échantillon, pas meilleure que le marché seul (Δ log-loss +0,0013 [−0,0068 ; +0,0092]). **Non retenue.**

Conclusion : la formule actuelle est valide, et à β = 1, λ = 0 elle ne fait rien d'autre que recalculer `C`. La garder est sans risque ; aucune alternative n'est démontrée meilleure.

## 9. Section C — les coefficients externes `[MESURÉ]` `40_externes_probabilites_labo.log`

Champs lus dans `/participants`. Admissibilité vérifiée par le témoin L5 (aucune différence entre la lecture d'avant course et celle d'après).
Colonnes : fréquence ; fréquence de victoire avec/sans (courses mixtes) ; coefficient de logit conditionnel et z — seul, à score IA donné, à cote donnée. Ajustés sur l'apprentissage.
Seuil de signification pour 13 tests simultanés : |z| ≥ 2,89.

| Champ | Fréq. | Gagne avec / sans | Seul (z) | À score IA donné (z) | À cote donnée (z) |
|---|---|---|---|---|---|
| Déferré des 4 (trot) | 21,4 % | 9,0 % / 5,7 % | +0,80 (+5,9) | **+0,67 (+4,9)** | +0,38 (+2,6) |
| Déferré antérieurs | 2,2 % | 6,1 % / 7,3 % | +0,23 (+0,9) | +0,21 (+0,8) | +0,14 (+0,5) |
| Déferré postérieurs | 7,9 % | 8,8 % / 6,9 % | +0,76 (+5,0) | **+0,67 (+4,3)** | +0,30 (+1,8) |
| Protégé seul | 8,2 % | 7,3 % / 7,4 % | +0,16 (+1,1) | +0,19 (+1,3) | −0,05 (−0,4) |
| Œillères australiennes | 6,7 % | 7,4 % / 9,5 % | −0,37 (−3,2) | −0,32 (−2,7) | −0,24 (−2,0) |
| Œillères classiques | 3,6 % | 8,3 % / 8,9 % | −0,05 (−0,3) | −0,02 (−0,2) | −0,03 (−0,2) |
| Cheval inédit | 3,8 % | 7,6 % / 9,3 % | −0,11 (−0,6) | **+0,65 (+3,5)** | +0,19 (+1,0) |
| Changement de driver | 1,2 % | 11,5 % / 8,0 % | +0,33 (+1,4) | +0,43 (+1,8) | +0,44 (+1,8) |
| Avis entraîneur positif | 5,4 % | 17,6 % / 5,9 % | +1,08 (+11,5) | **+0,73 (+7,5)** | +0,18 (+1,7) |
| Avis entraîneur négatif | 3,3 % | 1,0 % / 7,9 % | −1,75 (−4,2) | **−1,51 (−3,6)** | −0,34 (−0,8) |
| Changement de poids | 1,8 % | 9,2 % / 9,2 % | −0,05 (−0,2) | −0,11 (−0,4) | −0,04 (−0,2) |
| Corde (plat) | 29,3 % | — | −0,10 (−0,8) | −0,09 (−0,7) | 0,00 (0,0) |
| Recul au départ (trot) | 7,0 % | 9,4 % / 5,4 % | +0,77 (+5,3) | +0,19 (+1,2) | +0,24 (+1,5) |

Non mesurables dans ce corpus : supplément, engagement, jument pleine (constants) ; DATAHIPPIQUE, enjeux et masses, combinaisons PMU d'avant course (absents des données lues).
Grandeurs de spécification (`f`, `θ`, `t₀`) : ce ne sont pas des coefficients, rien à estimer.

**Lecture.**
- Cinq champs ont un effet établi **à score IA donné** : déferré des 4, déferré des postérieurs, avis positif, avis négatif, cheval inédit. Ils apportent une information que les 19 critères n'ont pas.
- **À cote donnée, aucun ne passe le seuil.** Le marché a déjà intégré ces informations (le déferrage et l'avis sont publics).
- Redondance : le recul au départ est déjà dans les critères (z +5,3 → +1,2). Le cheval inédit a un effet nul seul et positif à score donné : il corrige la note basse que le moteur donne à un cheval sans musique.
- Interactions : déferré des 4 et déferré des postérieurs ont le même coefficient (+0,67) ; « antérieurs seuls » n'a pas d'effet. La variable utile est « postérieurs déferrés ».

**Formule `S = C + λ·E`, `E = Σ aₖ·xₖ`, coefficients ajustés sur l'apprentissage, mesurée sur l'épreuve :**

| Variante | 1er = gagnant | Log-loss | Écart à λ = 0 |
|---|---|---|---|
| λ = 0 (production) | 20,43 % | 2,3199 | — |
| 13 champs | 21,25 % | 2,2917 | Δ log-loss **−0,0282 [−0,0479 ; −0,0081]** ; Δ 1er +0,83 pt [−1,26 ; +2,97] |
| 5 champs significatifs | 21,37 % | 2,2949 | Δ log-loss **−0,0250 [−0,0428 ; −0,0068]** ; Δ 1er +0,94 pt [−0,92 ; +2,61] |
| Marché seul → marché + 13 champs | 27,45 % → 27,06 % | 2,0872 → 2,0879 | Δ log-loss +0,0006 [−0,0063 ; +0,0074] |

- **Démontré** : un `E` à cinq champs améliore la probabilité estimée par l'IA (log-loss), hors échantillon.
- **Non démontré** : une amélioration du taux du premier ; un apport au-delà de la cote.
- Ordre de grandeur : un coefficient de 0,67 équivaut à 0,67 / β = 10,8 points de score brut. Ce n'est **pas** une valeur à activer : elle dépend de β, du jeu et des poids en vigueur.

**Méthode de pondération recommandée** (aucune valeur optimale n'est proposée) :
1. Coder chaque champ en indicatrice centrée dans la course (`xₖ − moyenne du champ`), pour que `E` ne déplace pas le niveau moyen des scores.
2. Estimer tous les `aₖ` ensemble par logit conditionnel, à score `C` donné, avec pénalité (ridge), sur une fenêtre d'apprentissage strictement antérieure.
3. N'activer un champ que si son intervalle hors échantillon exclut zéro après correction pour tests multiples, sur au moins deux périodes disjointes.
4. λ n'est pas un paramètre séparé : `λ·aₖ` est identifiable, pas λ et `aₖ` séparément. Fixer λ = 1 et porter l'échelle dans les `aₖ`, ou l'inverse.

**Conditions avant toute activation** : seconde période indépendante (autre saison) confirmant les cinq signes ; effet stable par discipline ; date de rupture.
**Les 18 coefficients restent désactivés et λ = 0** : rien n'est modifié en production.

## 10. PC-07 / section D — apprentissage `[MESURÉ]` `30_apprentissage.log`, `50_seuils_arb57.log`

### 10.1 Méthode

La règle d'apprentissage a été réécrite en Python d'après `ia_memory_service.dart:4371-4712` (global), `4713-4898` (par discipline) et `ia_memory_models.dart:1012-1090` (projection),
puis rejouée sur les 2 534 courses dans l'ordre des départs, une mise à jour par résultat. Contrôle : `projeter(poids par défaut)` égale les poids effectifs lus dans le moteur à 7·10⁻¹⁸ près.
Chaque course est notée avec les poids en vigueur le matin de sa journée (mesure préquentielle : aucun poids n'a vu la course qu'il note).

Limites du rejeu : la règle des poids est une réécriture d'après lecture du code ; seule la projection a été comparée numériquement au moteur, la mise à jour elle-même ne l'a pas été ;
un pronostic par course pour toutes les courses (en production, seules les courses chargées sont mémorisées) ; les règles de base des neuf premiers résultats
ne sont pas rejouées ; les corrélations servant au gel sont recalculées tous les cinq résultats ; notes de critères indépendantes des poids (vrai par construction du moteur).

### 10.2 Ce que fait la règle actuelle

| Critère | Poids initial | Jour 24 | Fin | Bornes | Note moyenne | Discrimination moyenne |
|---|---|---|---|---|---|---|
| cote | 6,76 % | **40,00 %** | **40,00 %** | [5 ; 40] plafond | 25,2 | −0,003 |
| forme | 21,13 % | 16,42 % | 16,42 % | [5 ; 55] | 36,6 | −0,045 |
| constance | 7,61 % | 16,49 % | 16,45 % | [3 ; 25] | 41,9 | −0,054 |
| distSpec | 5,82 % | 12,26 % | 12,24 % | [0,5 ; 18] | 51,1 | −0,084 |
| gains | 10,99 % | 4,04 % | 4,06 % | [4 ; 40] plancher | 58,9 | −0,109 |
| record | 8,45 % | 3,03 % | 3,04 % | [3 ; 35] plancher | 51,7 | −0,099 |
| les 13 autres | 39,2 % | 7,7 % | 7,7 % | tous à 0,02 point de leur plancher | 12 à 68 | −0,011 à −0,129 |

- **Les 19 discriminations moyennes sont négatives** (NA-06 confirmé sur données réelles). Leur corrélation avec la note moyenne du critère est **−0,909** :
  le signal d'apprentissage mesure d'abord le niveau moyen de la note, pas son lien avec l'arrivée. Sa corrélation avec le pouvoir prédictif réel est 0,704.
- **En moins de 24 jours les poids sont en butée et n'en bougent plus** : cote au plafond, 15 critères à moins de 0,1 point de leur plancher. Variation quotidienne des poids : 0,48 point en seconde moitié.
  L'état final est fixé par les bornes de la projection, pas par les données.
- Gel par corrélation : 2 470 gels appliqués ; en fin de rejeu la seule paire au-dessus de 0,85 est forme/constance (r = 0,876 tous chevaux confondus).
- Poids par discipline (fenêtre de 20 courses, sans mémoire) : ils restent mobiles et diffèrent d'une discipline à l'autre (plat : forme 6,7 %, gains 17,7 %, cote 38,6 % ; monté : forme 21,0 %, cote 25,7 %).

**Effet sur le pronostic** (épreuve, 847 courses) :

| Règle | 1er = gagnant | Top 3 | Concordance | Log-loss |
|---|---|---|---|---|
| V0 poids par défaut, sans apprentissage | 20,43 % | 39,79 % | 0,6584 | 2,3199 |
| **V1 règle actuelle** | **23,49 %** | 44,86 % | 0,7050 | 2,2208 |
| V2 actuelle, absents de l'arrivée exclus | 23,49 % | 45,73 % | 0,7084 | 2,2086 |
| V3 moyennes divisées par la somme des coefficients | 21,25 % | 43,13 % | 0,6918 | 2,2519 |
| V4 = V3 + notes centrées par course | 21,25 % | 43,13 % | 0,6897 | 2,2558 |
| V5 gradient vrai (note du gagnant − note attendue), même pas | 25,03 % | 48,09 % | 0,7267 | 2,1560 |
| V5 lent (pas × 0,1) | 23,97 % | 46,12 % | 0,7171 | 2,1825 |
| **V6 maximum de vraisemblance quotidien, projeté dans les bornes actuelles** | **26,33 %** | — | **0,7320** | **2,1336** |
| V7 = V6 sans bornes ni projection | 26,21 % | — | 0,7368 | 2,1189 |

Écarts appariés sur l'épreuve, intervalle à 95 % par journées :

| Comparaison | Δ 1er = gagnant (pts) | Δ concordance | Δ log-loss |
|---|---|---|---|
| V1 − V0 | **+3,07 [+0,86 ; +5,11]** | **+0,047 [+0,036 ; +0,056]** | **−0,099 [−0,119 ; −0,078]** |
| V2 − V1 | 0,00 [−0,92 ; +0,95] | +0,004 [0,000 ; +0,007] | **−0,012 [−0,018 ; −0,007]** |
| V3 − V1 | **−2,24 [−3,85 ; −0,74]** | **−0,013 [−0,018 ; −0,008]** | **+0,031 [+0,023 ; +0,038]** |
| V5 − V1 | +1,53 [−0,93 ; +3,94] | **+0,022 [+0,014 ; +0,029]** | **−0,065 [−0,080 ; −0,048]** |
| V5 lent − V1 | +0,47 [−1,58 ; +2,58] | **+0,012 [+0,005 ; +0,019]** | **−0,038 [−0,053 ; −0,025]** |
| V6 − V1 | +2,83 [−0,23 ; +5,79] | **+0,027 [+0,017 ; +0,038]** | **−0,087 [−0,111 ; −0,060]** |
| V6 − V5 | +1,30 [−0,57 ; +3,07] | +0,005 [−0,001 ; +0,011] | **−0,023 [−0,034 ; −0,009]** |
| V7 − V6 (coût des bornes) | −0,12 [−1,94 ; +1,57] | +0,005 [−0,004 ; +0,012] | −0,015 [−0,032 ; +0,007] |

**Lecture.**
1. **La règle actuelle améliore le pronostic par rapport aux poids par défaut**, de façon établie (+3,07 points). L'apprentissage existant ne doit donc pas être présenté comme nuisible.
2. Elle y parvient par un effet de bord : le biais d'échelle favorise les critères de note moyenne basse, et la cote (moyenne 25) est aussi le critère le plus informatif et le plus sous-pondéré au départ.
   C'est un état de butée heureux, pas un réglage appris : il ne peut plus évoluer et ne dépend plus des résultats.
3. **Corriger seulement les dénominateurs (V3) dégrade le résultat**, de façon établie (−2,24 points). `[MESURÉ]` La correction rend le signal fidèle au pouvoir prédictif (corrélation 0,954) ;
   17 discriminations sur 19 deviennent positives, les poids montent ensemble et la projection les renormalise. État final (`21_controles_musique_v3.log`) : cote 29,2 % au lieu de 40 % ;
   record 11,3 %, victoires 8,5 %, divergence 7,6 % ; constance au plancher (3 %) parce que le gel par corrélation la bloque pendant que les autres montent. **Variante écartée** :
   la correction « évidente » de NA-06 ne doit pas être appliquée isolément.
4. Un gradient vrai (V5) fait mieux que la règle actuelle sur la log-loss et la concordance, mais au pas actuel il est instable (26 points de poids déplacés par jour).
5. **La meilleure variante mesurée est V6** : chaque jour, estimer les 19 coefficients par maximum de vraisemblance (logit conditionnel pénalisé) sur tout l'historique antérieur,
   ramener les coefficients négatifs à zéro, puis appliquer la projection existante. Meilleure que V1 sur la concordance et la log-loss (établi) ; +2,83 points sur le taux du premier (non établi à 95 %).
   Stable : 1,97 point de poids déplacé par jour en seconde moitié. Les bornes actuelles ne coûtent rien de mesurable (V7 − V6).
6. Données incorrectes : arrivée inversée dans 5 % des courses avant apprentissage → V1 : −0,24 point [−0,69 ; +0,22] ; V5 lent : +0,35 [−0,12 ; +0,85]. Aucune dégradation établie.
   Les deux règles sont peu sensibles à 5 % d'erreurs de résultat (V1 parce qu'elle est en butée).

**Formule proposée (V6), non branchée.**
`θ = argmax Σ_courses [ θ·x_gagnant − ln Σ_j exp(θ·x_j) ] − (ρ/2)·‖θ‖²`, `x` = 19 notes / 10, ρ = 0,01 ; `w = projeter( max(θ, 0) / Σ max(θ, 0) )`.
- Justification : c'est la fonction de coût dont `softmax(β·C)` est le modèle ; elle est concave (un seul optimum), sans pas d'apprentissage ni momentum à régler, sans dépendance à l'ordre des courses.
- Limites : exige de conserver les notes et l'arrivée d'un historique suffisant (ici 10 jours au moins, ≈ 350 courses) ; mesurée sur une seule période ; l'écart sur le taux du premier n'est pas établi.
- Conséquences : remplace `_apprendreParGradient`, le momentum, le gel par corrélation et les règles de base ; laisse la projection, les bornes et les poids par discipline (à ré-estimer par discipline avec repli sur le global).
- Fichiers : `ia_memory_service.dart` (protégé) ; un estimateur pur dans un nouveau fichier. Tests : concavité (deux départs, même optimum) ; invariance à l'ordre ; projection idempotente ; aucun recalcul rétroactif des pronostics.
- **Mécanisme protégé : arbitrage ARB-A6.** Rien n'est modifié.

### 10.3 Seuils adaptatifs : la boucle ne peut pas atteindre ses cibles

Le seuil d'un type de pari est comparé au score affiché du favori ; il est relevé quand le taux de réussite est sous la cible, abaissé sinon.

| Score affiché du favori | Courses | Inscrits (moy.) | Gagne | Payé au Placé |
|---|---|---|---|---|
| < 75 | 26 | 6,1 | 15,4 % | 53,8 % |
| [75 ; 80[ | 101 | 8,8 | 27,7 % | 55,4 % |
| [80 ; 85[ | 503 | 10,1 | 21,7 % | 46,7 % |
| [85 ; 90[ | 1 055 | 12,0 | 22,6 % | 47,2 % |
| [90 ; 95[ | 839 | 14,6 | 20,0 % | 45,8 % |

- Pente de la fréquence de victoire par écart-type de score affiché : **−0,12 point [−1,88 ; +1,49]**. Le score affiché du favori ne prédit pas sa réussite. `[MESURÉ]`
  Cause : §3, il croît avec la taille du champ.
- Relever le seuil ne relève donc pas le taux : de 65 à 90, le taux de victoire des courses retenues passe de 21,8 % à 20,4 % ; le taux de paiement au Placé de 47,2 % à 46,2 %.
- Les cibles sont hors d'atteinte dans les bornes : Simple Gagnant, taux possible 20,4 à 25,5 % pour une cible de 30 % ; Simple Placé, 46,7 à 47,2 % pour une cible de 50 %.
  **Le seuil part donc en butée haute**, quel que soit le résultat des paris. Rejeu simplifié sur 72 jours : Simple Gagnant 80 → 87,5 (butée 92) ; Simple Placé 65 → 67,6.
- Conséquence pratique : un seuil qui monte ne rend pas le pari plus sûr, il le rend plus rare, puis le fait disparaître au profit du type suivant de la cascade.
- Avec la probabilité `softmax(β·C)` comme variable de décision, la réponse est monotone : p ≥ 0,15 → gagne 23,5 %, payé 49,8 % ; p ≥ 0,25 → 29,5 %, 57,7 % ; p ≥ 0,40 → 38,5 %, 71,8 %.
  C'est la condition pour qu'un seuil adaptatif ait un point d'équilibre.

Recommandation : exprimer les seuils en probabilité (§3) avant toute autre retouche de la boucle ; vérifier pour chaque cible qu'elle est atteignable. Seuils protégés : **ARB-A11**, plus **ARB-RM4** (cibles).

### 10.4 Autres mécanismes

- `PoidsIndices` : `poids += 0,01 × (Δ − 0,33)` puis bornes [0,15 ; 0,55] et division par la somme. Après division, seul l'écart de chaque Δ à leur moyenne compte.
  Tant que l'ordre des trois Δ ne change pas, les poids dérivent dans le même sens jusqu'aux bornes. `[DÉMONTRÉ]` Δ1 (favori dans les 3 premiers) mesuré : 0,483.
- Règles de base (NA-18) : actives seulement sous 10 résultats ; le poids de la cote y monte dans trois branches et ne baisse dans aucune. Lu, non rejoué.
- « Score de calibration » : `50 + (performance moyenne des courses à forte variance − celle des courses à faible variance)`. Ce n'est pas une calibration. La variance des scores affichés
  dépend du coefficient de normalisation, donc de la taille du champ (§3) : la grandeur compare en réalité grands et petits champs. `[DÉRIVÉ]` Une calibration réelle est décrite au §7.
- Corrélations pour le gel : calculées tous chevaux confondus. Dans la course, forme/constance vaut 0,856 (au-dessus du seuil 0,85 aussi) ; les autres paires passent sous 0,60.

## 11. ARB-57 — places réellement payées : étude mathématique `[MESURÉ]` `30_apprentissage.log` (D5), `50_seuils_arb57.log` (D9)

**Vérité terrain.** 2 534 courses, dividendes officiels du Simple Placé.
- 4 à 7 inscrits : 214 courses, **2 dividendes publiés dans 214 cas**. 8 inscrits et plus : 2 320 courses, 3 dividendes dans 2 317 cas, 4 dans 3 cas (ex æquo).
- La règle « 2 places de 4 à 7 inscrits, 3 à partir de 8 » donne le nombre de dividendes dans 2 522 courses sur 2 522 hors ex æquo. Elle porte sur les **inscrits**, pas sur les partants.

**Règles de verdict du favori IA comparées au paiement officiel :**

| Règle | Taux mesuré (vrai : 47,16 %) | Bons à tort | Mauvais à tort | Champs de 4 à 7 inscrits |
|---|---|---|---|---|
| R0 actuelle : rang ≤ 3 | 48,34 % | 30 | 0 | 66,4 % au lieu de 52,3 % ; 30 erreurs sur 214 |
| **R1 réglementaire, sur les inscrits** | **47,16 %** | 0 | 0 | 52,3 % ; 0 erreur |
| R2 substitut : nombre de partants analysés | 46,96 % | 0 | 5 | 52,3 % ; 0 erreur |
| R3 abstention si partants ≤ 7 | 46,38 % sur 2 290 courses | 0 | 0 | 244 courses sans verdict (9,6 %) |

**Conséquences mathématiques de l'erreur.**
- Biais du taux : +1,18 point tous champs confondus ; **+14,0 points** dans les petits champs. Toujours dans le même sens (surestimation) : R0 n'a aucune erreur opposée.
- Seuil : `Δseuil = (cible − taux) × 0,015`. Le taux surestimé abaisse chaque ajustement de 0,0178 point. Le point d'équilibre théorique se déplace d'autant que le biais :
  la boucle se croirait à 50 % quand le taux réel de paiement est 48,82 % (36,0 % si la mémoire ne contenait que des petits champs).
- Indice « réussite » (Δ3) : surestimé de 0,0118, soit +0,000118 par appel sur son poids.
- Mécanismes associés atteints : `_precisionParType` (taux affichés), `tauxReussiteAuMoment` et `precisionIA` des pronostics suivants, `poidsIndices`, seuils du Simple Placé et du Gagnant+Placé.
  Non atteints : les 19 poids (leur signal n'utilise pas le verdict), l'ELO.
- **Ordre de grandeur.** Cette erreur est un biais de second ordre sur une boucle qui, au premier ordre, ne peut pas atteindre sa cible (§10.3).
  La corriger rend la mesure exacte ; elle ne rend pas la boucle fonctionnelle.

**Traitement des effectifs inconnus.** `IaPronostic` ne conserve pas le nombre d'inscrits ; il conserve les partants analysés (`scoresIA.length`).
- Les inscrits sont au moins aussi nombreux que les partants analysés. Donc **partants analysés ≥ 8 ⇒ trois places payées, sans ambiguïté**. `[DÉMONTRÉ]` 2 290 courses sur 2 534 (90,4 %).
- Partants analysés ≤ 7 : 244 courses ; dans 30 d'entre elles (12,3 %) les inscrits étaient 8 ou plus et trois places ont été payées. Le substitut R2 se trompe alors, dans le sens « compté mauvais à tort » (5 favoris).
- Règle proposée : inscrits connus (L0 `declares` ou dépôt officiel, `inscrits_course.dart`) → R1 ; sinon partants analysés ≥ 8 → rang ≤ 3 ; sinon **aucun verdict** (`null`),
  retiré du numérateur et du dénominateur. Ne jamais retomber sur « rang ≤ 3 ». C'est le comportement de `estBonConseilPlaceReglementaire` (`variante_bon_conseil_place.dart`), à compléter par la branche « ≥ 8 partants ».
- Coût maximal : 9,6 % des courses sans verdict si les inscrits ne sont jamais connus ; zéro erreur sur les autres.

**Correction prospective recommandée.** Appliquer la règle ci-dessus aux seuls résultats enregistrés à partir d'une date de rupture écrite ; conserver le nombre d'inscrits dans le pronostic au moment où il est émis
(champ optionnel, lecture rétro-compatible) ; exclure les non-partants (§12).

**Risques d'une correction rétroactive.**
1. Donnée manquante : pour les pronostics anciens de 7 partants ou moins, le nombre d'inscrits n'est pas reconstituable sans relire le programme d'origine.
2. Non-linéarité : chaque ajustement de seuil est borné à ±2 par appel et à des butées ; la projection des poids est non linéaire. L'effet cumulé de l'erreur ne se soustrait pas : il faudrait rejouer toute la suite dans l'ordre.
3. Historique tronqué : la mémoire est limitée à 600 pronostics et 90 jours ; la suite complète n'existe plus.
4. Un rejeu serait un second apprentissage sur les mêmes courses, ce que les règles du projet interdisent, et rendrait les statistiques d'avant et d'après non comparables sans le dire.
Conclusion : **pas de correction rétroactive des seuils ni des poids.** Les taux affichés peuvent, eux, être recalculés à l'affichage avec la règle exacte là où les inscrits sont connus, sans toucher à l'état appris.

**Conditions de reprise d'un apprentissage cohérent.** (1) verdict = places payées, inscrits connus, sinon pas de verdict ; (2) non-partants exclus ; (3) inscrits conservés à l'émission ;
(4) date de rupture écrite dans la fiche de suivi et dans le journal d'apprentissage ; (5) décision explicite sur les seuils Simple Placé et Gagnant+Placé acquis sous l'ancienne règle :
les laisser (écart mesuré : de l'ordre d'un point de seuil) ou les remettre à leur valeur par défaut — à arbitrer, aucune remise automatique.

## 12. NA-20 — chevaux absents du classement `[MESURÉ]` `20_variantes_criteres.log`, `30_apprentissage.log`

Deux populations distinctes tombent dans la branche `rangReel == 0` (« mauvais », coefficient 1,0) de `ia_memory_service.dart:4472` :

| Population | Effectif | Nature | Traitement correct |
|---|---|---|---|
| Partants ayant couru sans être classés (disqualifiés, arrêtés, tombés) | 5 108 sur 30 378 (16,8 %) ; attelé 24,0 %, monté 31,6 %, plat 1,0 %, haies 20,8 %, steeple 19,1 % | ont réellement perdu | « mauvais » : le traitement actuel est défendable |
| Non-partants | 813 sur 31 191 inscrits (2,61 %) ; 655 courses sur 2 534 en comptent au moins un | n'ont pas couru | à exclure : ni bon ni mauvais |

- Le producteur écarte déjà les non-partants connus au chargement (`zone_turf_service.dart:1671`). Seuls les non-partants déclarés **après** le pronostic entrent dans l'apprentissage.
  Fréquence observée sur le témoin du 13/12 : 4 partants sur 746 (0,54 %) entre une lecture faite au moins 20 min avant le départ et l'arrivée.
- Leurs notes ressemblent à celles des autres chevaux : forme 35,1 (perdants 32,8 ; tous 36,6) ; constance 39,6 (38,0 ; 41,9).
- **Borne de l'effet sur les poids** : même si tous les non-partants étaient tardifs, ils feraient 4,37 % de la liste « mauvais » et déplaceraient sa moyenne de +0,10 point (forme),
  soit −0,001 sur une discrimination dont l'ordre de grandeur est −0,05 à −0,13. **Effet négligeable sur les 19 poids.** `[MESURÉ]`
- L'effet réel est ailleurs : quand le favori de l'IA est un non-partant tardif, `rangFavoriIaDansArrivee` est nul et le pronostic est compté comme un échec dans les taux, les seuils et les indices.
  C'est une erreur de donnée, indépendante de toute méthode. Fréquence non mesurable ici (il faut des pronostics réels).
- Variante large mesurée (V2 : tous les absents de l'arrivée exclus des deux listes) : Δ log-loss −0,012 [−0,018 ; −0,007] par rapport à la règle actuelle, taux du premier inchangé.
  Petit gain établi, mais il retire aussi de vrais perdants ; je ne la recommande pas.

Recommandation : exclure les seuls non-partants (statut officiel du dépôt de résultats, `statutsPartants`), dans l'apprentissage et dans le verdict du pronostic
(favori non-partant → pronostic sans verdict). Prospectif, sans recalcul. Décidable sans étude complémentaire (confirme l'exception proposée par l'expertise).
Fichiers : `ia_memory_service.dart:3901` (`enregistrerResultat`) et `:4472` — protégé, ARB-A6. Tests : non-partant tardif absent des deux listes ; favori non-partant → ni réussite ni échec ; disqualifié toujours « mauvais ».

## 13. Section F — validité scientifique du Laboratoire `[MESURÉ]` `40_externes_probabilites_labo.log`

**Ce qui est valide.**
- La simulation divise par la somme des poids multipliés : à multiplicateurs neutres elle rend le classement du score brut. La référence « avant » (même simulation, multiplicateurs à 1) est donc comparable à « après ».
- La comparaison est appariée (mêmes courses), ce qui est la bonne structure.

**Ce qui ne l'est pas.**

1. *Indicateur TOP3 non comparable entre champs.* Part des trois premiers de l'IA dans les trois premières places :

| Partants | Courses | IA | Hasard (3/N) | Rapport |
|---|---|---|---|---|
| ≤ 6 | 125 | 64,0 % | 54,7 % | 1,17 |
| 7–9 | 488 | 50,7 % | 37,1 % | 1,37 |
| 10–12 | 720 | 42,5 % | 27,1 % | 1,57 |
| 13–15 | 822 | 35,2 % | 21,6 % | 1,63 |
| ≥ 16 | 379 | 34,7 % | 18,3 % | 1,90 |

   Le chiffre brut baisse quand le champ grandit alors que l'IA y fait mieux par rapport au hasard. Deux fenêtres de composition différente ne sont pas comparables.
   Remède : rapporter au hasard (rapport ou différence avec k/N), ou stratifier par taille de champ.

2. *Fenêtres trop courtes.* Dispersion du taux « 1er = gagnant » mesuré sur un bloc de courses consécutives : 50 courses ± 10,4 points ; 100 ± 8,0 ; 250 ± 5,3 ; 600 ± 3,2 (intervalle à 95 %).
   Une fenêtre de 7 jours (≈ 250 courses au plus) ne distingue pas deux réglages séparés de moins de 5 points.

3. *Effectif nécessaire pour comparer deux réglages* (test apparié, 80 % de puissance, 5 % bilatéral, `N ≈ 7,85·d/Δ²`, `d` = part des courses où le premier change) :
   d = 10 % : 7 850 courses pour 1 point, 1 962 pour 2 points, 313 pour 5 points. Exemple mesuré (forme × 0) : d = 9,6 %, Δ = +1,14 point, erreur type 0,65 point : non établi sur 2 534 courses.
   La dépendance entre courses d'une même journée gonfle l'erreur type de 6 % seulement : le rééchantillonnage par journées est correct mais change peu.

4. *Surapprentissage par essais répétés.* On tire 20 réglages au hasard, on garde le meilleur sur la fenêtre, on le mesure hors fenêtre (300 répétitions) :

| Fenêtre | Gain apparent du réglage retenu | Gain réel hors fenêtre | Réglages retenus qui dégradent |
|---|---|---|---|
| 50 courses | +4,13 points | +0,06 | 47 % |
| 100 | +3,12 | +0,15 | 34 % |
| 250 | +2,29 | +0,34 | 23 % |
| 600 | +1,75 | +0,39 | 20 % |

   Essayer des curseurs jusqu'à voir un gain fabrique ce gain. Sur 50 courses, le « meilleur » réglage n'est pas meilleur une fois sur deux.

5. *Pas de séparation entre apprentissage et expérimentation.* Le Laboratoire évalue sur les pronostics de la mémoire, ceux-là mêmes qui ont servi à régler les poids. `[DÉRIVÉ]` par lecture de `simulation_service.dart`.
   Un réglage choisi et mesuré sur le même jeu est optimiste (point 4).

6. *ROI simulé.* Mesurable seulement avec les dividendes officiels (fait par PC-10). Son intervalle est très large : favori IA, 2 534 courses, −11,5 % [−21,3 ; −0,9].
   Sur quelques dizaines de paris, un ROI ne dit rien.

7. *Cote des courses passées.* Si les notes sont recalculées sur une course terminée, la cote lue est celle d'après le départ (§1). Le Laboratoire doit rejouer les notes **conservées à l'émission**, jamais des notes recalculées.

**Protocole pour qu'une conclusion du Laboratoire soit recevable.**
1. Deux jeux disjoints dans le temps : réglage sur le plus ancien, verdict sur le plus récent, lu une seule fois.
2. Comparaison appariée course par course ; indicateurs : taux du premier, concordance, log-loss de `softmax(β·score)` ; TOP3 rapporté au hasard.
3. Intervalle à 95 % par rééchantillonnage des journées, affiché avec l'effectif ; aucune conclusion si l'intervalle contient zéro.
4. Effectif minimal affiché d'après `N ≈ 7,85·d/Δ²` ; en dessous, le résultat est marqué « indicatif ».
5. Nombre de réglages essayés compté et affiché ; seuil de décision corrigé en conséquence (Bonferroni) ou verdict rendu sur le seul jeu d'épreuve.
6. Graine, liste des courses et version des poids enregistrées avec chaque résultat (reproductibilité).
7. Le Laboratoire n'écrit jamais dans la mémoire d'apprentissage ; une application en production passe par un arbitrage.

Les scripts `10_`, `20_`, `30_`, `40_`, `50_` appliquent ce protocole et servent de référence pour l'intégration (PC-11, transmise).

## 14. Constats annexes relevés en chemin (non mathématiques, à transmettre)

- **RM-02.** `_estHippodromeFrancais` (`zone_turf_service.dart:2798-2799, 2847`) écarte `CAEN` et `CROISE LAROCHE` par liste noire. Le PMU les donne en France (`pays.code = FRA`) :
  80 courses sur 2 614 (3,1 %) du corpus ne sont jamais chargées (Le Croisé-Laroche 54, Caen 26). `[MESURÉ]` `06_jeu.log`. Non corrigé (hors périmètre de cette consigne).
- **RM-03.** Égalités exactes de score brut : 63 courses (§8). Départage déterministe recommandé.
- **RM-04.** `poidsRel` orienté à l'envers (§2.2) : en galop, concordance 0,440 [0,425 ; 0,457] ; inversé 0,560 [0,543 ; 0,575]. Neutralisé : Δ log-loss −0,0020 [−0,0032 ; −0,0006] ;
  inversé : −0,0038 [−0,0063 ; −0,0010] (galop, épreuve). À cote donnée il n'apporte rien (z = −0,4) : le poids porté reflète la valeur que le handicapeur prête au cheval, déjà dans la cote. Critère protégé : ARB-RM1.

## 15. Synthèse : démontré, théorique, écarté

**Améliorations démontrées hors échantillon (variantes isolées, rien d'activé).**

| Variante | Mesure établie | Non établi |
|---|---|---|
| Probabilité `softmax(β·C)` à la place du score affiché pour décider | calibration 36,3 → 0,7 point ; seule variable monotone avec la réussite | — |
| Musique V-M3 (suffixes d'obstacle, `0` = 10ᵉ) | log-loss −0,0107 [−0,0194 ; −0,0009] ; obstacle −0,0537 [−0,1144 ; −0,0041] | taux du premier |
| Poids ré-estimés par vraisemblance (V6) contre règle actuelle | log-loss −0,087 ; concordance +0,027 | taux du premier (+2,83 [−0,23 ; +5,79]) |
| `E` à cinq champs externes contre λ = 0 | log-loss −0,0250 [−0,0428 ; −0,0068] | taux du premier ; apport au-delà de la cote |
| `poidsRel` inversé ou neutralisé (galop) | log-loss −0,0038 / −0,0020 | taux du premier |
| ELO centré sur 1 500 | concordance du critère 0,520 → 0,585 (courses mixtes) | effet sur le pronostic (nul à poids actuels) |
| Verdict Placé réglementaire R1 | 0 erreur sur 2 534 contre 30 | — |

**Seulement théoriques** : combinaison marché + IA ; β estimé de la formule du chantier 56 ; correction de Harville pour le paiement ; ELO à incertitude ; logarithme pour le mouvement de cote.

**Écartées, avec motif** : V-D1 divergence `ln(p_modèle/p_marché)` (pire que l'existant comme sélection) ; V-G1 discipline par réduction relative (doublon du critère record) ;
V3/V4 dénominateurs corrigés seuls (dégradent, établi) ; V2 large exclusion des absents (retire de vrais perdants) ; correction d'unité de NA-04 (il n'y a pas d'erreur d'unité).

**Fait général à garder en tête.** Sur 787 courses d'épreuve, aucun pronostic construit ici ne fait mieux que le favori de la cote de T−30 (27,4 %), et aucune sélection de paris n'a un rendement positif établi.
L'IA actuelle (21,1 % avec les poids par défaut, 23,5 % après apprentissage) fait mieux que le hasard (7,8 %) et moins bien que le marché.

## 16. Arbitrages nécessaires

| Réf. | Objet | Options | Ma recommandation | Protégé |
|---|---|---|---|---|
| ARB-A11 | Seuils et taille du champ (§3, §10.3) | garder ; exprimer les seuils en probabilité | probabilité `softmax(β·C)` ; c'est la condition de tout le reste | oui |
| ARB-RM4 | Cibles des seuils (30 %, 50 %…) | garder ; les recaler sur des valeurs atteignables | à décider après ARB-A11 ; cibles actuelles hors d'atteinte | oui |
| ARB-A6 | Apprentissage (§10.2) | garder ; V6 ; V5 lent | V6, après confirmation sur une seconde période ; ne pas corriger les dénominateurs seuls | oui |
| ARB-A6 bis | Non-partants (§12) | garder ; exclure | exclure, prospectif | oui |
| ARB-57 | Verdict Placé (§11) | A garder ; B règle réglementaire + abstention ; C substitut | B, prospectif, date de rupture ; pas de rétroactif | oui |
| ARB-A7 | Musique (§6.1) | garder ; V-M1 ; V-M3 | V-M3 | oui |
| ARB-A8 | ELO (§6.2) | garder ; centrer sur 1 500 | centrer ; effet nul sur le pronostic | oui |
| ARB-A4 | Divergence (§4) | garder ; neutraliser ; renommer | retirer le libellé « valeur » ; pas de formule de remplacement | oui |
| ARB-A5 | Discipline (§5) | garder ; neutraliser | indifférent pour le pronostic ; décrire ce qu'il mesure | oui |
| ARB-RM1 | `poidsRel` (§14) | garder ; neutraliser ; inverser | neutraliser | oui |
| ARB-RM2 | Critère R en plus de la cote (§6.3) | garder ; neutraliser | à instruire avec des relevés horodatés (PC-21) | oui |
| ARB-RM3 | `E` à cinq champs (§9) | λ = 0 ; préparer | λ = 0 maintenu ; collecte et seconde période d'abord | oui |
| ARB-A13 | Référence du mouvement de cote | inchangé | dépend de PC-21 | oui |

## 17. Instructions d'intégration pour la suite (sans refaire la recherche)

1. **Ne rien activer sans arbitrage.** Toutes les variantes sont en Python, hors production ; `lib/` n'a pas été modifié par cette recherche.
2. Variantes Dart isolées et testées, non branchées : `lib/services/recherche/variantes_mathematiques.dart` et `test/recherche/variantes_mathematiques_test.dart` (§19).
3. Ordre conseillé si les arbitrages sont favorables : ARB-A11 (probabilité) → ARB-57 et non-partants (verdicts exacts) → ARB-A7 (musique) → ARB-A6 (apprentissage). Chaque étape écrit sa date de rupture.
4. Pour re-mesurer après une modification : relancer l'extraction (23 min) puis `10_` à `50_`. Comparer aux journaux de `outils/recherche_math/resultats/`. Ne jamais déplacer la frontière apprentissage/épreuve (jour 48).
5. Pour étendre le corpus : `01_collecte_corpus.py <début> <fin>` puis la chaîne du §0. Une seconde saison est la donnée qui manque le plus.
6. Données manquantes à collecter en production (PC-21) : cote par cheval horodatée à l'émission et à T−10 ; nombre d'inscrits dans `IaPronostic` ; statut non-partant au résultat.

## 18. Travaux mathématiques non terminés

- β de la formule du chantier 56 : non mesurable sans couples réels (C(t₀), C(t)) ; protocole : conserver les deux scores et la cote aux deux instants (PC-21), puis logit conditionnel sur `[C(t₀), C(t) − C(t₀)]`.
- Critère R (mouvement de cote) en conditions réelles ; NA-23 : mêmes données manquantes.
- Correction de Harville pour la probabilité de paiement (facteur de Henery ou de Stern) : à ajuster sur l'apprentissage.
- Calibration par taille de champ de `softmax(β·C)` dans les champs de 6 partants et moins (125 courses : trop peu).
- Variante V6 par discipline, et sa confirmation sur une seconde période.
- ELO à incertitude ; critères jockey, hippodrome, terrain à petits effectifs (lissage bayésien) : non mesurés.
- Probabilités d'ordre pour Couplé, Tiercé, Quarté+, Quinté+ : non traitées.
- Poids appris réels de l'application : les mesures utilisent les poids par défaut et un rejeu de l'apprentissage, pas l'état d'un appareil.

## 19. Variantes Dart isolées (non branchées)

`lib/services/recherche/variantes_mathematiques.dart` — fonctions pures, sans état, appelées par aucun fichier de production (test VM-18) :

| Fonction | Section | Arbitrage requis avant branchement |
|---|---|---|
| `probabilitesVictoire(scoresBruts, beta)` ; `kBetaSoftmaxRecherche20261213 = 0,0620` | §3, §7 | ARB-A11 |
| `probabilitesPaiementPlace(p, nbPlaces)` (Harville ; trop optimiste pour les favoris) | §7 | — (information) |
| `positionsMusiqueVariante(musique)` (V-M3) | §6.1 | ARB-A7 |
| `noteEloCentree(rating)` (V-E1) | §6.2 | ARB-A8 |
| `verdictPlaceAvecEffectifInconnu(rang, nbInscrits, nbPartantsAnalyses)` | §11 | ARB-57 |
| `estimerCoefficientsParVraisemblance(notes, gagnants, rho)` ; `poidsPositifsNormalises` (V6) | §10.2 | ARB-A6 |
| `effectifMinimalComparaison(partDiscordante, delta)` | §13 | — (PC-11) |

Tests : `test/recherche/variantes_mathematiques_test.dart`, VM-01 à VM-18, `+18`, tous réussis. Les valeurs attendues viennent d'un calcul indépendant en Python
(`outils/recherche_math/60_references_variantes_dart.py`, journal `resultats/60_references_variantes_dart.log`), pas du code Dart.

## 20. Empreintes des données dérivées (hors dépôt)

Le corpus n'est ni dans le dépôt ni dans le bundle (754 Mo sur disque). Il se reconstitue par la chaîne du §0 tant que l'API publique sert ces dates.
```
e244babb397c6befd3c26703f1351db4c379877ddbc5a94b2d647b81c7f09cb6  /home/user/recherche_math/corpus/extraits/jeu.json
0225f5845903ef0b2c0514df837b012a885c67890da83f595de664f978dde4d0  /home/user/recherche_math/corpus/extraits/criteres.jsonl
ee8f9630b01af0c348c01236560f056dddbee8c01bac76771501a07d4e3c9c86  /home/user/recherche_math/corpus/arrivees.json
f395ed2f88655452e1d4dd59dc541054e080c226451bb97a2710c05309e30aae  /home/user/recherche_math/corpus/admissible/manifest.json
brut : 5 336 fichiers, SHA-256 d'ensemble 0b1a49a768bae0e4a771ea50864b2ef8b6b8405a453252f6e8c7502dfc4ff781 ; rapports : 2614 fichiers ; témoin : 58 fichiers
```
