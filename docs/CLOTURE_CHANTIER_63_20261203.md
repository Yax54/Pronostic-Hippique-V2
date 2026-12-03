# CLÔTURE DU CHANTIER 63 — COHÉRENCE DES SCORES

**Date de clôture** : 3 décembre 2026
**Branche** : `main` (unique)
**État de départ du chantier** : `9dbc741cf7ed6850b7f442f219022dd477cd9234`
**Statut** : **TERMINÉ**

---

## 1. Objet du chantier

Répondre à la question posée au chantier 63 : pour une **même course, un même instant, un même état
des données et un même contexte décisionnel**, obtenir un **référentiel de scores cohérent dans
toute l'application** — une différence due à une **actualisation réelle** devant rester **possible
et explicable**, sans modifier aucun calcul pour faire coïncider artificiellement des résultats.

Ce chantier n'a **jamais** eu pour objet de supprimer les écarts : il a eu pour objet de
**distinguer** les écarts légitimes des écarts pathologiques.

---

## 2. Ce qui a été fait

### 2.1 — Intégrité de transmission des objets de domaine (`ec9cad3`)

**Trois pertes de champ démontrées puis corrigées** : `arriveeDefinitive`, `idFournisseur`,
`niveauIdentite`. `copyWith` introduit, sérialisation JSON rendue symétrique.

### 2.2 — Recalcul redondant de la cascade (`1fadfbe`)

`races_screen` appelait **deux portes publiques** pour la **même** course au même instant.
`cascadeRecommandation` — **pure et sans état** — était donc évaluée **deux fois**, et
`partantsParRangIA` construit **quatre fois** par cellule.

Correction : `IaPronosticEngine.decisionUnique()` et `conseilDepuisDecision()`, méthodes statiques
**additives**, appelant la **même** cascade avec les **mêmes** arguments et déléguant au **même**
adaptateur de présentation. `determinerConseilPublic` et `determinerTypePariPublic` sont
**conservées telles quelles** (points d'entrée publics utilisés par les tests A26 ; leur suppression
aurait été une régression).

**880 cas d'équivalence** vérifiés. Aucune formule modifiée.

### 2.3 — Divergence des deux formules de confiance : CARACTÉRISÉE, NON CORRIGÉE

Réserve **R-M1**, inscrite au **chantier 56**. 18 tests de caractérisation. Aucune correction
tentée : la divergence n'a pas été qualifiée de défaut sans démonstration.

### 2.4 — Cohérence de la cote transmise : PROUVÉE sur 9 sites de production

15 tests.

### 2.5 — Fraîcheur, invalidation, concurrence, persistance, pureté (§21)

Mesures sur les chemins de production réels :

- dans le TTL de 15 min, une cote modifiée **n'est pas vue**, l'ancien score est servi, le **TOP3
  peut différer** ;
- **à donnée identique**, cache et recalcul donnent des scores **strictement identiques** ⇒ l'écart
  vient de **la donnée, pas de la formule** ;
- critère R inter-isolate **opérant** (clé producteur == clé moteur) ;
- **ordre de publication** : aucun écrasement d'un résultat récent par un ancien ;
- persistance : scores et rangs conservés, **aucun marqueur d'état des paramètres** ;
- **pureté de `cascadeRecommandation` PROUVÉE** (7 paramètres requis, 0 impureté).

### 2.6 — Barrière de reset (`1cedc0b`, **PRÉSERVÉE**)

Registre `_chargementsEnVol` typé `Map<String, _ChargementEnVol>`, génération-taguée. Retrait
conditionné par **identité** de l'opération. Garde à la publication comparant la génération capturée
à la génération courante. Classe `_ChargementEnVol` en fin de fichier.

**Conservation expressément ordonnée par l'arbitrage final.** Validée par
`test/v19_b5b_reset_cote_test.dart`, `test/v34_b5c_rdr01c_barriere_test.dart`,
`test/v28_b5c_rdr02_batch_post_reset_test.dart`, `test/v10_a6s_production_path_test.dart`.

### 2.7 — Arbitrage final : RETRAIT du réalignement des fiches de référence (`e258c0c`)

Trois pièces avaient été introduites en `1cedc0b` :

| Pièce | Fichier | Sort |
|---|---|---|
| `IaPronostic.copyWithDynamique` | `ia_memory_models.dart` | **supprimée intégralement** |
| `IaMemoryService.realignerSurAnalysePubliee` + `_memeClassement` | `ia_memory_service.dart` | **supprimées intégralement** |
| `DataRefreshService._realignerFichesDynamiques` + son appel | `data_refresh_service.dart` | **supprimées intégralement** |

**Motif** : elles réécrivaient cinq champs d'une fiche de **référence** à partir d'une analyse
ultérieure — exactement ce que la règle métier interdit. La divergence entre pronostic historique et
analyse dynamique est **légitime et voulue** : les deux sources portent des états **différents par
construction** (l'une est une référence figée au premier enregistrement, l'autre une analyse
courante).

**Vérification d'intégrité** : `git diff e242e9d -- lib/` ne montre **qu'un seul fichier**,
`zone_turf_service.dart` — celui que l'ordre exigeait de préserver. Hors lui, `lib/` est
**strictement identique** à l'état d'avant l'ajout des trois pièces.

---

## 3. Preuve par réfutation

Les trois pièces ont été restaurées (`git checkout 1cedc0b -- lib/`), les tests relancés, puis la
version corrigée restaurée. **W.6 échoue**, avec la divergence mesurée champ par champ sur la fiche
de référence :

| Champ | Référence (attendu) | Après un cycle (ancien code) |
|---|---|---|
| `scoresIA` n°1 | `67.91686068393656` | `68.83956144207617` |
| `scoresIA` n°2 | `55.17495001017787` | `46.737118716646684` |
| `varianceScores` | `234.71452259550284` | **`null`** |

Un cycle de rafraîchissement réécrivait donc bien la fiche de référence, **y compris en effaçant la
variance**. Ce n'est pas une opinion : c'est une mesure.

---

## 4. État du code à la clôture

### 4.1 — Les trois mécanismes retirés : ABSENTS

| Mécanisme | Occurrences dans `lib/` | Occurrences dans `test/` |
|---|---|---|
| `copyWithDynamique` | **0** | 2 |
| `realignerSurAnalysePubliee` | **0** | 1 |
| `_realignerFichesDynamiques` | **0** | 2 |
| `_memeClassement` | **0** | 0 |
| **Total** | **0** | **5 occurrences sur 4 lignes** |

Les **5 occurrences** se répartissent sur **4 lignes** du seul fichier
`test/z63_articulation_cotes_test.dart` :

- l.1179 — **deux** occurrences (`copyWithDynamique`, `realignerSurAnalysePubliee`)
- l.1180 — une (`_realignerFichesDynamiques`)
- l.1303 — une (`copyWithDynamique`)
- l.1527 — une (`_realignerFichesDynamiques`)

Toutes sont des **commentaires de traçabilité** documentant le retrait. **Aucune ligne de code.**

### 4.2 — Protections du moteur IA : INTACTES

| Élément protégé | Contrôle | État |
|---|---|---|
| 19 critères | `ScoresCriteres.toJson` : `f g r c k v d ds j rp hp en el tr dv pr pg mc pd` — **19 clés** | intact |
| Poids initiaux et appris | non touchés | intact |
| Seuils IA | non touchés | intact |
| Descente de gradient | non touchée | intact |
| TOP3 learning | non touché | intact |
| ELO | non touché | intact |
| Calibration | non touchée | intact |
| Normalisation (`_normaliserScores`) | non touchée | intact |
| Critère R + fenêtre 30 min | non touchés | intact |
| `cascadeRecommandation` (règles internes) | non touchée | intact |
| Règles PMU, calculs de gain | non touchés | intact |
| `_maxPronostics = 600` (`:181`) | non touché | intact |
| `_maxPronosticsAge = 90` (`:183`) | non touché | intact |

**Protection du pronostic IA initial — trois gardes anti-doublon**, toutes en place :
`enregistrerPronostic` `:3454`, `enregistrerPronosticsBatch` `:3603`, reconstruction de journée
`:6905`.

**Aucun recalcul rétroactif.** Aucune formule modifiée. TTL 15 min et poll 3 min **inchangés**.

---

## 5. Validations finales

### 5.1 — Les trois suites complètes

Exécutées **successivement**, jamais simultanément (pour éviter les conflits SQLite déjà rencontrés).

| Suite | Graine | Début | Fin | Temps tests | Résultat | EXIT | Échecs |
|---|---|---|---|---|---|---|---|
| **A** — ordre normal | — | 16:39:32 | 16:52:04 | 12:26 | `+4447 ~1` All tests passed! | **0** | **0** |
| **B** | `20260612` | 16:54:25 | 17:07:02 | 12:31 | `+4447 ~1` All tests passed! | **0** | **0** |
| **C** | `77314429` | 17:11:03 | 17:23:38 | 12:29 | `+4447 ~1` All tests passed! | **0** | **0** |

**4447 réussis · 0 échec · 1 ignoré · EXIT 0**, aux trois graines.
**Toutes vertes au premier passage** : aucune n'a dû être réexécutée pour obtenir un résultat vert.
`grep -ac "[E]"` = **0** sur les trois journaux.

**Le test ignoré** est `A26-COEX-2.1` (`test/a26_coexistence_bareme_test.dart:251`), ignoré par un
`skip:` explicite portant sa justification : preuve historique devenue fausse par construction après
la correction A26, le contrat actuel étant vérifié par `test/a26_convergence_test.dart`.
**Antérieur à ce chantier, non introduit par lui.**

### 5.2 — Analyse statique

| Métrique | Valeur |
|---|---|
| Erreurs | **0** |
| Avertissements | **0** |
| Informations | **69** |
| Informations dans `lib/` | **0** |

Répartition des 69 : `test/audit/d18_recharger_poids_mesure_test.dart` 28 · `tool/m_dateiso.dart` 15 ·
`tool/m_cles.dart` 13 · `c3_garde_ecriture_financiere_globale_test.dart` 2 ·
`r21_sommeil_porte_synchrone_test.dart` 2 · `r21_section6_worker_lectures_test.dart` 2 ·
`poids_projection_test.dart` 2 · 1 chacun dans `b4_6_moteur_sur_arrivees_reelles_test.dart`,
`r21_t7_proprietaire_natif_test.dart`, `poids_plafonds_contrat_test.dart`,
`a4_lot1_reste_scenarios_test.dart`, `a4_lot1_analyse_nonregression_test.dart`.

**La référence « 61 infos » annoncée antérieurement est RETIRÉE comme fausse.** Le chiffre **69** est
le seul mesuré, vérifié stable sur plusieurs exécutions propres. **Critère de non-régression** :
**69, dont 0 dans `lib/`** — toute hausse du total ou toute apparition d'une information dans `lib/`
constitue une régression.

### 5.3 — Décompte des tests du fichier de référence

`test/z63_articulation_cotes_test.dart` : **21 tests répartis en 6 groupes**.

| Groupe | Tests | Objet |
|---|---|---|
| `Z63-R` (l.205) | 3 | articulation suivi 3 min / scores |
| `Z63-S` (l.443) | 2 | subsistance d'une ancienne recommandation |
| `Z63-T` (l.620) | 3 | `forceRefresh` pendant un chargement antérieur |
| `Z63-U` (l.807) | 5 | chargement antérieur à un reset — **préservés** |
| `Z63-V` (l.1095) | 2 | mécanismes existants face au TTL de 15 min |
| `Z63-W` (l.1191) | **6** | **protection du pronostic de référence — réécrit** |
| **Total** | **21** | |

*Décompte obtenu par mesure, non par relecture : 3 + 2 + 3 + 5 + 2 + 6 = 21.*

Le groupe **W** comptait 4 tests avant le retrait, il en compte **6** après réécriture (W.1 à W.6).
Les **15 autres tests** sont antérieurs au retrait ; le groupe `Z63-U` est expressément préservé.

**Le total de la suite est passé de `+4445` à `+4447`, soit +2**, entièrement attribuable à la
recomposition du groupe W. Ce n'est pas une anomalie : c'est une **augmentation cohérente** avec le
travail effectué. Aucun test n'a été supprimé.

---

## 6. Points ouverts, consignés, NON corrigés

Faute de dysfonctionnement démontré, ces trois points restent consignés sans correction — décision
attendue :

1. Fenêtre de mutualisation sous `forceRefresh`.
2. `_chargementsEnVol` non purgée au reset.
3. Absence de marqueur d'état des paramètres dans la persistance.

**Instabilité `W7`** : `b1_t12_lot2c_badge_widget_test.dart` → `W7` reste une **instabilité connue
et documentée** (ordre d'exécution sous la graine 77314429) qui passe en isolation. Le fait que son
fichier n'ait **pas** été modifié par ce chantier **ne démontre pas** sa préexistence : cette
affirmation serait un raisonnement non prouvé. Elle est **consignée comme instabilité non
élucidée**, sans revendication de cause. Le chantier 62 n'est **pas** rouvert.

**Validation Android réelle** : non faite, hors périmètre revendiqué.

**Refonte architecturale** : **NON engagée, non nécessaire**.

---

## 7. Réserve transmise

**R-M1** — divergence des deux formules de confiance existantes : caractérisée, **non corrigée**,
**rattachée au chantier 56**. Elle ne relève pas du chantier 63 et n'a pas été rouverte.

---

## 8. Chronologie des commits du chantier

Vingt commits au-dessus de `9dbc741` :

`ec9cad3` · `1fadfbe` · `57ee8ae` · `b5361d2` · `570579b` · `6a13d91` · `7f54be3` · `8c98293` ·
`d2b24a1` · `3759569` · `41f3794` · `da77dee` · `4fddbac` · `e242e9d` · `1cedc0b` · `bdb5b73` ·
`bbb7ac9` · `e258c0c` · `73d2741` · `c5c9e6b`

Aucun commit réécrit, aucun `force-push`, aucune branche secondaire.

---

## 9. Conclusion

Le chantier 63 est **terminé**. La question posée — un référentiel cohérent pour une même course, un
même instant, un même état des données — reçoit une réponse **mesurée** et non déclarative :
l'écart entre cache et recalcul provient de **la donnée**, jamais de la formule ; la divergence entre
pronostic historique et analyse dynamique est **légitime** et **protégée par des tests de
non-régression** ; les mécanismes qui la « corrigeaient » ont été **retirés** et leur nocivité est
**prouvée par réfutation**.

Les mécanismes protégés de l'IA sont **intacts**. Aucun recalcul rétroactif n'a été introduit.

Les chantiers **42** et **56** ne sont **pas** ouverts.
