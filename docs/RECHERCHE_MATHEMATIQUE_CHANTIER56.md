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
