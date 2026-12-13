# Recherche mathématique — chantier 56 (PC-14, PC-04, PC-05, PC-06, PC-07, PC-20, NA-20)

Document persistant, alimenté au fil des expériences. Rien ici ne modifie la production.
Étiquettes : `[MESURÉ]` (sortie d'un script conservé), `[DÉMONTRÉ]` (algèbre), `[DÉRIVÉ]`, `[HYPOTHÈSE]`, `[NON MESURABLE]`.

## 0. Où sont les pièces

| Pièce | Chemin |
|---|---|
| Scripts (copie versionnée) | `outils/recherche_math/*.py` |
| Sorties chiffrées (copie versionnée) | `outils/recherche_math/resultats/*.log` |
| Harnais d'extraction (producteur + moteur réels) | `test/recherche/extraction_corpus_recherche_test.dart` (inactif sans `RECHERCHE_CORPUS`) |
| Corpus (hors dépôt, ~300 Mo) | `/home/user/recherche_math/corpus/{brut,admissible,rapports,extraits,temoin_avant_course}` |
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
3. En production, `zone_turf_service.dart:1676-1683` lit d'abord la cote directe, puis la référence. Sur une course passée, la cote directe est
   postérieure au départ : tout rejeu, backtest ou Laboratoire fait sur des courses terminées contient la cote finale. `[MESURÉ]` par lecture + L2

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
| Performances ignorées par l'expression actuelle (ni lues ni comptées) | 7 503 (3,2 %) : suffixe `s` 5 909, `c` 955, `h` 466 (codes `T`, `R`), divers 173 |
| … selon la course du jour | steeple 4 030, haies 2 032, cross 1 105, plat 257, trot 79 |
| **Jetons `0`** (place au-delà de la 9ᵉ), traités comme non-partant et **ignorés** | **26 849 (11,3 %)** |

- NA-07 confirmé : pour un cheval d'obstacle, les courses de steeple et de cross ne comptent pas.
- **Anomalie nouvelle (RM-01).** `_parserMusique` range `0a`, `0p`… dans le groupe « non-partant » et les ignore. Or `0` signifie « arrivé au-delà de la 9ᵉ place » :
  contrôle L3, le premier jeton vaut 0 exactement quand la dernière place antérieure est ≥ 10 (25 850 concordances sur 25 965). Une contre-performance
  est donc effacée de la forme au lieu d'être comptée. 42,7 % des notes de forme en sont modifiées.

| Variante | Forme, toutes courses | Forme, obstacle (351) | Constance, toutes | Constance, obstacle |
|---|---|---|---|---|
| Actuel | 0,609 [0,596 ; 0,620] | 0,623 [0,589 ; 0,657] | 0,612 | 0,605 |
| V-M1 : suffixes `s c o`, codes `T R` acceptés | 0,612 | **0,647** [0,615 ; 0,678] | 0,615 | 0,628 |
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
