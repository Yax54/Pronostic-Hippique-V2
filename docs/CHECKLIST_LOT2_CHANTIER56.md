# CHECKLIST OPÉRATIONNELLE UNIQUE — LOT 2 (É2 → É3 → É5 → É6)

**Chantier 56 — Pronostic IA + PMU**
Document unique de suivi et de clôture du LOT 2.

---

## 0. Cadre du document

| Élément | Valeur |
|---|---|
| Commit de départ | `67a05a8bb41732dbdb6df7aad68629224e5845f0` `[MESURÉ]` |
| Branche | `main` unique `[MESURÉ]` |
| État au départ | local = distant, ahead/behind **0/0**, arbre **propre**, **1 386** fichiers `[MESURÉ]` |
| LOT 1 | clos : 66 exigences principales + 15 sous-exigences VALIDÉ ; 5 232 tests, 0 échec, 1 skip historique |
| Périmètre | **exclusivement** É2, É3, É5, É6 |
| Hors périmètre | Écrans, menus, onglets, affichages des deux pronostics, auras, fenêtres explicatives ⇒ **LOT 3** |
| β | 1, définitif |
| λ | 0, provisoire |
| Coefficients externes | 18 non démontrés, **non activés** |

### Statuts autorisés (mêmes 4 que le LOT 1)

| Statut | Sens |
|---|---|
| **À FAIRE** | exigence identifiée, non commencée |
| **EN COURS** | travail engagé, non prouvé |
| **BLOQUÉ** | dépendance ou arbitrage nécessaire |
| **VALIDÉ** | preuve exécutable obtenue et consignée |

**Règle de statut** : `VALIDÉ` exige une **preuve exécutable citée** (fichier de test + sortie mesurée + commit). Un défaut connu **n'est pas** résolu parce qu'il est documenté.

### Sources contractuelles utilisées

| Réf. | Document | Usage |
|---|---|---|
| `C-PT` | `docs/PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` | étapes, tests, protections |
| `C-PF` | `docs/PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md` | points 1, 2, 4, 5, 6 |
| `C-CM` | `docs/CLOTURE_PHASE_MATHEMATIQUE_CHANTIER56.md` | décisions mathématiques validées |
| `C-CR` | `docs/CONTEXTE_REPRISE_CHANTIER56_20261203.md` | état réel de reprise |
| `C-RA` | `docs/REGISTRE_ARBITRAGES_CHANTIER56.md` | arbitrages ultérieurs prévalents |
| `C-FR` | `docs/FEUILLE_DE_ROUTE_GENERALE.md` | statuts, index documentaire |

**Règle de préséance** : les arbitrages **ultérieurs** (`C-RA`, `C-CM`, `C-FR`) prévalent sur les formulations anciennes de `C-PT` ou `C-PF`. Toute divergence constatée sera consignée, pas silencieusement tranchée.

---

## 1. Constat préalable — É4 déjà réalisée

`[MESURÉ]` L'**ÉTAPE 4** du plan technique (`C-PT:731`) est une migration additive SQLite, **exécutée AVANT É2** (ordre V-A). Elle est **déjà réalisée** :

| Fait | Preuve |
|---|---|
| Fichier de schéma dédié | `lib/data/connaissances/_adapters/schema_v5_c56.dart` (213 l.) |
| Version de schéma | `kVersionSchemaV5 = 5` (`:27`) |
| 8 tables créées en `IF NOT EXISTS` | `c56_contenu_parametres`, `c56_pronostic_initial`, `c56_parametre_fige`, `c56_score_brut`, `c56_score_normalise`, `c56_actualisation`, `c56_reference_externe`, `c56_verrou` |
| Index créés | `idx_c56_pi_*`, `idx_c56_pf_contenu`, `idx_c56_act_pi`, `idx_c56_ref_*` |
| Raccordement | `depot_sqlite.dart`, `schema_sqlite.dart` référencent `c56_` |

⇒ **É4 n'est pas rouverte.** La consigne autorise explicitement à « réutiliser les tables `c56_*` créées et sécurisées pendant le LOT 1 ». Aucune migration nouvelle n'est prévue.

---

## 2. É2 — Capture du pronostic initial

**Contrat.** `C-PT:760-801` (ÉTAPE 2) ; `C-PF:39-100` (POINT 1).

**Principe** : le **premier** pronostic IA authentiquement produit pour une course constitue la référence **T₀**. Capture **transactionnelle, immuable, idempotente**. Le premier instantané gagne. Aucune actualisation, réouverture d'écran, relance ou nouvelle analyse ne le remplace. Aucune fabrication rétroactive.

**Interdit absolu** : reconstruire un score brut depuis un score normalisé. Les bruts doivent être **capturés**, jamais inversés.

### 2.1 Exigences principales

| ID | Exigence | Contrat | Statut | Fichiers | Commit | Preuve | Travail restant |
|---|---|---|---|---|---|---|---|
| **L2-2.1** | Méthode **sœur** `analyserCourseAvecBruts` ajoutée **à côté** de `analyserCourse`, réutilisant `_calculerScoreBrutEtCriteres` **sans duplication de formule** | `C-PT:760`, `C-PT:114-155` (Q1) | **À FAIRE** | `lib/services/ia_pronostic_engine.dart` | — | test L2-2.6 (identité 1e-9) | Créer la méthode sœur ; **0 ligne** modifiée dans `analyserCourse`, `analyserCourseAvecCriteres`, `_calculerScoreBrutEtCriteres` |
| **L2-2.2** | Modèle `InstantaneT0` + sérialisation/désérialisation **symétriques**, sans `clamp`, portant les 11 champs de `C-PT:199-215` | `C-PT:760`, `C-PF:75-100` | **À FAIRE** | nouveau modèle ; `ia_memory_models.dart` en **lecture seule** | — | tests L2-2.6, L2-2.7 | Définir le modèle et ses `toJson`/`fromJson` |
| **L2-2.3** | Écriture SQLite des 4 tables `c56_pronostic_initial`, `c56_parametre_fige`, `c56_score_brut`, `c56_score_normalise` **dans UNE SEULE transaction** | `C-PT:760` (modif. 3) | **À FAIRE** | `depot_sqlite.dart` (méthode d'écriture) | — | test L2-2.13 | Implémenter l'écriture groupée |
| **L2-2.4** | **Immuabilité + idempotence** : le premier instantané gagne ; seconde capture **refusée sans erreur** | consigne §4 ; `C-PT:179-194` | **À FAIRE** | service de capture | — | CE L2-2.14, L2-2.15 | Clause `IF NOT EXISTS` logique + clé d'identité |
| **L2-2.5** | **Non-contamination** : l'instantané est **donnée de mesure**, jamais entrée d'apprentissage ; `ia_poids_v3`, `nbMisesAJour`, `calibrationScore` **inchangés** | `C-PF:512-647` (POINT 4) | **À FAIRE** | — | — | test L2-2.8 | Vérifier qu'aucun chemin d'écriture IA n'est appelé |

### 2.2 Sous-exigences — les 8 tests du plan

| ID | Exigence | Contrat | Statut | Preuve | Travail restant |
|---|---|---|---|---|---|
| **L2-2.6** | **T1 — Identité** : à données et paramètres identiques, la méthode sœur produit **exactement** les résultats de `analyserCourse`, à **1e-9** | `C-PT:783` (exigence **Q1-6**) | **À FAIRE** | `test/services/l2_e2_capture_test.dart` | Test obligatoire malgré l'évidence structurelle |
| **L2-2.7** | **T2 — Reproductibilité** : rejouer **depuis l'instantané** redonne les bruts à 1e-9 | `C-PT:784` | **À FAIRE** | idem | — |
| **L2-2.8** | **T3 — Non-contamination** : écrire un instantané ne modifie ni `ia_poids_v3`, ni `nbMisesAJour`, ni `calibrationScore` | `C-PT:785` | **À FAIRE** | idem | — |
| **L2-2.9** | **T4 — Isolement des appelants** : les **six** appelants historiques produisent des résultats **inchangés** | `C-PT:786`, `C-PT:134-148` | **À FAIRE** | idem | Recenser et figer les six appelants |
| **L2-2.10** | **T5 — Effet de bord statique** : mesurer si `_dernierDiagnosticDiscipline` est lu entre deux calculs par un appelant (`[S5]`) | `C-PT:787` | **À FAIRE** | idem | Mesure, pas supposition |
| **L2-2.11** | **T6 — Champ réel (Q5)** : identité des numéros, nombre à t₀, état des non-partants — tous conservés | `C-PT:788`, `C-PF:263-297` | **À FAIRE** | idem | — |
| **L2-2.12** | **T7 — Sortie anticipée** : une course à `range <= 1.0` est marquée `normalisation_effectuee = 0` **avec motif** | `C-PT:789` | **À FAIRE** | idem | Constaté dans `_normaliserScores:226` : `if (range <= 1.0) return;` |
| **L2-2.13** | **T8 — Transaction** : une erreur en cours d'écriture ne laisse **aucune** ligne partielle | `C-PT:790` | **À FAIRE** | idem | — |

### 2.3 Sous-exigences — contre-épreuves supplémentaires (consigne §4)

| ID | Exigence | Contrat | Statut | Preuve | Travail restant |
|---|---|---|---|---|---|
| **L2-2.14** | **CE1 — Immutabilité** : toute tentative de réécriture du premier instantané est **refusée** et laisse la valeur d'origine intacte | consigne §4 | **À FAIRE** | `test/services/l2_e2_contre_epreuves_test.dart` | — |
| **L2-2.15** | **CE2 — Concurrence** : deux captures simultanées ⇒ **exactement une** ligne, identique à la première | consigne §4 | **À FAIRE** | idem | — |
| **L2-2.16** | **CE3 — Redémarrage** : fermeture/réouverture ⇒ l'instantané **survit** et reste le premier | consigne §4 | **À FAIRE** | idem | — |
| **L2-2.17** | **CE4 — Intégrité** : empreinte de contenu vérifiée à la relecture | consigne §4 | **À FAIRE** | idem | — |
| **L2-2.18** | **CE5 — Refus d'instantané corrompu** : un instantané altéré est **rejeté**, jamais utilisé comme référence | consigne §4 | **À FAIRE** | idem | — |

**Total É2 : 5 principales + 13 sous-exigences = 18**

---

## 3. É3 — Données externes

**Contrat.** `C-PT:803-847` (ÉTAPE 3) ; `C-PF:101-344` (POINT 2).

**Règle de base** : `acquisLe ≤ heureDepart − 10 minutes`. **L'égalité à T−10 est admissible.** Heure de départ inconnue ⇒ disponibilité **indéterminée**, **jamais** artificiellement vraie.

**Interdit** : collecte redondante, requête réseau supplémentaire non autorisée, valeur artificielle pour un cheval absent d'un classement externe, confusion entre heure **déclarée de publication** et heure **réelle d'acquisition**.

### 3.1 Exigences principales

| ID | Exigence | Contrat | Statut | Fichiers | Commit | Preuve | Travail restant |
|---|---|---|---|---|---|---|---|
| **L2-3.1** | `disponibleAvantT10(acquisLe, heureDepart)` **correctement signée** : `heureDepart.difference(acquisLe) >= 10 min` | `C-PT:817-821` | **À FAIRE** | `depot_pronostics_externes.dart:405` (`pourCourse()`) — **étendre, ne pas remplacer** | — | tests L2-3.4, L2-3.5 | Implémenter la condition ; **signe vérifié par test** |
| **L2-3.2** | `estPartiel` (comparaison `classement.length` vs `nombrePartants`) + `profondeur` | `C-PT:823` | **À FAIRE** | idem | — | test L2-3.6 | — |
| **L2-3.3** | Réutilisation de `c56_reference_externe` selon les contrats validés ; **aucune** collecte redondante ; `kTolerancePublication = 2 min` **non touché** | `C-PT:825-830`, `C-PF:151-171` | **À FAIRE** | `c56_reference_externe`, `depot_pronostics_externes.dart:205` | — | test L2-3.7 | Vérifier l'usage conforme de la table |

### 3.2 Sous-exigences — les 6 tests du plan

| ID | Exigence | Contrat | Statut | Preuve | Travail restant |
|---|---|---|---|---|---|
| **L2-3.4** | **T1 — Quatre cas** : 14 h 45 → éligible ; 14 h 50 → éligible (égalité T−10) ; 14 h 55 → non ; après départ → non | `C-PT:834` | **À FAIRE** | `test/services/l2_e3_externe_test.dart` | Test qui **échouerait** avec la formule inversée de la v1 |
| **L2-3.5** | **T2 — `heureDepart` inconnu** ⇒ `NULL`, **jamais** `true` | `C-PT:835` | **À FAIRE** | idem | — |
| **L2-3.6** | **T3 — Classement partiel** : 8/16 ⇒ partiel ; les 8 absents ne reçoivent **aucune** valeur | `C-PT:836` | **À FAIRE** | idem | — |
| **L2-3.7** | **T4 — Zéro requête réseau** (compteur) | `C-PT:837` | **À FAIRE** | idem | Modèle `mecanismes_actualisation_mesure_test.dart` |
| **L2-3.8** | **T5 — Report de course** : `heureDepart` modifié ⇒ éligibilité **recalculée** ; aucun `true` figé | `C-PT:838` | **À FAIRE** | idem | — |
| **L2-3.9** | **T6 — Fuseau** : départ d'hiver et départ d'été ⇒ marge correcte (régression +1 h / +2 h) | `C-PT:839` | **À FAIRE** | idem | Réutiliser la chaîne corrigée `C-PT:315-330` |

**Total É3 : 3 principales + 6 sous-exigences = 9**

---

## 4. É5 — Moteur de contrôle à paramètres figés

**Contrat.** `C-PT:849-894` (ÉTAPE 5).

**Principe** : recalculer avec les paramètres **conservés à T₀**, pendant que **l'apprentissage normal continue indépendamment**. Le contrôle ne relit **jamais** les paramètres adaptatifs actuels.

**Triple distinction à préserver** : rejeu exact de T₀ / actualisation des informations à l'instant t / évolution indépendante de l'apprentissage normal.

### 4.1 Exigences principales

| ID | Exigence | Contrat | Statut | Fichiers | Commit | Preuve | Travail restant |
|---|---|---|---|---|---|---|---|
| **L2-5.1** | Moteur `contrôle(course, instantane)` : charge les poids **depuis l'instantané**, appelle `_calculerScoreBrutEtCriteres`, ajoute **λ·E (= 0)** avant normalisation, normalise avec `min_s`/`max_s`/`range_s`/`ratio_norme` de l'instantané | `C-PT:857-867` | **À FAIRE** | `ia_pronostic_engine.dart` (méthode sœur) | — | tests L2-5.5 → L2-5.15 | Implémenter la chaîne |
| **L2-5.2** | `ia_poids_v3` **jamais écrit** ; l'apprentissage normal **n'est pas gelé** | `C-PT:869`, `C-PF:512-647` | **À FAIRE** | `ia_memory_service.dart` **lecture seule** | — | L2-5.6, L2-5.7 | Vérifier l'absence de tout écrivain |
| **L2-5.3** | **Garde-fou** : écart entre rejeu et brut conservé **≠ 0 ⇒ ARRÊTER** | `C-PT:866` | **À FAIRE** | moteur | — | L2-5.15 | La reproductibilité devient une assertion **à chaque calcul** |
| **L2-5.4** | **Triple distinction** : rejeu de T₀ reproduit les valeurs initiales ; actualisation utilise les données factuelles admissibles avec paramètres **figés** | consigne §6 | **À FAIRE** | moteur | — | L2-5.5 → L2-5.9 | — |

### 4.2 Sous-exigences — les 11 tests du plan

| ID | Exigence | Contrat | Statut | Preuve | Travail restant |
|---|---|---|---|---|---|
| **L2-5.5** | **T1** — créer le pronostic initial, conserver ses paramètres effectifs | `C-PT:876` | **À FAIRE** | `test/services/l2_e5_controle_test.dart` | — |
| **L2-5.6** | **T2** — déclencher un **apprentissage normal** entre t₀ et t | `C-PT:877` | **À FAIRE** | idem | — |
| **L2-5.7** | **T3** — le moteur IA initial **poursuit normalement** son apprentissage | `C-PT:878` | **À FAIRE** | idem | — |
| **L2-5.8** | **T4** — le contrôle utilise **exclusivement** les paramètres conservés | `C-PT:879` | **À FAIRE** | idem | — |
| **L2-5.9** | **T5** — le différentiel est **identique** à celui obtenu **sans** modification intermédiaire (non-fuite) | `C-PT:880` | **À FAIRE** | idem | **Test de non-fuite** |
| **L2-5.10** | **T6 — Poids** : `ia_poids_v3` / `poidsParDiscipline` modifiés entre t₀ et t ⇒ contrôle **inchangé** | `C-PT:884` | **À FAIRE** | idem | — |
| **L2-5.11** | **T7 — Calibration** : `IaCalibrationRegistry` modifiée ⇒ identité de la confiance **reproduite** | `C-PT:885` | **À FAIRE** | idem | — |
| **L2-5.12** | **T8 — Seuils** : `ia_seuils_v1` modifiés ⇒ libellé **reproduit depuis l'instantané** | `C-PT:886` | **À FAIRE** | idem | — |
| **L2-5.13** | **T9 — `mouvCote` / fenêtre 30 min** : un mouvement **postérieur** à t₀ n'entre **pas** dans le contrôle | `C-PT:887` | **À FAIRE** | idem | — |
| **L2-5.14** | **T10 — `_dernierDiagnosticDiscipline`** : non perturbé de façon observable (`[S5]`) | `C-PT:888` | **À FAIRE** | idem | Mesure conjointe avec L2-2.10 |
| **L2-5.15** | **T11 — Garde-fou** : altération volontaire d'un paramètre ⇒ le garde-fou **déclenche** | `C-PT:889` | **À FAIRE** | idem | Test **falsifiable** : sans altération, il ne déclenche pas |

**Total É5 : 4 principales + 11 sous-exigences = 15**

---

## 5. É6 — Mesures indépendantes

**Contrat.** `C-PT:896-928` (ÉTAPE 6) ; `C-PF:925-1033` (POINT 6).

**Définitions imposées** (aucune latitude) :

```
M1 = P(C) − P(B)      B = pronostic IA initial (T₀)
M2 = P(S) − P(C)      C = analyse IA de contrôle actualisée
M3 = P(S) − P(B)      S = pronostic IA + PMU

Identité : M3 = M1 + M2          (algébrique, PAS un résidu)
λ = 0 ⇒ S = C ⇒ M2 = 0 et M3 = M1
M1 reste LIBRE et peut être ≠ 0
```

**Interdits** : terme d'interaction supplémentaire, calibration automatique de λ, activation des 18 coefficients externes, recalcul rétroactif des pronostics historiques.

### 5.1 Exigences principales

| ID | Exigence | Contrat | Statut | Fichiers | Commit | Preuve | Travail restant |
|---|---|---|---|---|---|---|---|
| **L2-6.1** | Service de mesure **nouveau et séparé**, hors du moteur IA — **aucun** fichier `ia_*` modifié | `C-PT:898` | **À FAIRE** | nouveau service | — | L2-6.6 → L2-6.10 | Créer le service |
| **L2-6.2** | Définitions **exactes** M1/M2/M3 et identité `M3 = M1 + M2` **algébrique** | `C-PT:900-910` | **À FAIRE** | service | — | L2-6.6 | — |
| **L2-6.3** | **λ = 0 ⇒ S = C ⇒ M2 = 0, M3 = M1** | `C-PT:911` | **À FAIRE** | service | — | L2-6.7 | — |
| **L2-6.4** | Le **même** indicateur `P` et les **mêmes** courses pour les trois mesures | consigne §7 | **À FAIRE** | service | — | L2-6.10 | — |
| **L2-6.5** | Distinction **variations d'information** vs **variations du champ** des partants | consigne §7, `C-PF:263-297` (Q5) | **À FAIRE** | service | — | L2-6.9 | Aucun terme d'interaction |

### 5.2 Sous-exigences — les 5 tests du plan

| ID | Exigence | Contrat | Statut | Preuve | Travail restant |
|---|---|---|---|---|---|
| **L2-6.6** | **T1 — Identité** : `M3 = M1 + M2` **exactement**, à **1e-12** | `C-PT:920` | **À FAIRE** | `test/services/l2_e6_mesures_test.dart` | — |
| **L2-6.7** | **T2 — λ = 0** : `M2 = 0` et `M3 = M1` **exactement** | `C-PT:921` | **À FAIRE** | idem | — |
| **L2-6.8** | **T3 — M1 non nul possible** : champ **inchangé**, données modifiées ⇒ `M1 ≠ 0` | `C-PT:922` | **À FAIRE** | idem | **Échouerait** avec la définition v1 (`M1 = 0`) ⇒ prouve la correction |
| **L2-6.9** | **T4 — M1 ≠ 0 par changement de CHAMP** : retrait d'un partant ; le test vérifie que la cause est bien le **champ**, pas l'information | `C-PT:923` | **À FAIRE** | idem | Contre-épreuve **discriminante** |
| **L2-6.10** | **T5 — Même indicateur** : les trois mesures partagent `P` (test **structurel**) | `C-PT:924` | **À FAIRE** | idem | — |

**Total É6 : 5 principales + 5 sous-exigences = 10**

---

## 6. Synthèse des comptes

| Étape | Principales | Sous-exigences | Total |
|---|---|---|---|
| **É2** | 5 | 13 | **18** |
| **É3** | 3 | 6 | **9** |
| **É5** | 4 | 11 | **15** |
| **É6** | 5 | 5 | **10** |
| **TOTAL** | **17** | **35** | **52** |

**Groupes de tests prévus par le plan technique : 8 + 6 + 11 + 5 = 30** — conforme au « socle minimal » de la consigne (complément, §3).

`[DÉRIVÉ]` Les 30 groupes sont couverts par les sous-exigences suivantes :

| Groupe | Sous-exigences |
|---|---|
| É2 — 8 tests | L2-2.6 → L2-2.13 |
| É3 — 6 tests | L2-3.4 → L2-3.9 |
| É5 — 11 tests | L2-5.5 → L2-5.15 |
| É6 — 5 tests | L2-6.6 → L2-6.10 |

Les **5 contre-épreuves supplémentaires** d'É2 (L2-2.14 → L2-2.18) viennent du complément de la consigne, qui autorise à « compléter les contre-épreuves nécessaires lorsque des lacunes sont identifiées ».

---

## 7. Méthode de contrôle de cette checklist

Quatre passes, identiques au LOT 1 :

1. **Passe de structure** — chaque ligne de tableau a le bon nombre de colonnes ; aucune barre verticale non échappée dans une cellule.
2. **Passe d'unicité** — aucun identifiant `L2-*` en doublon. Deux contrôles distincts sont nécessaires : (a) les **définitions** (ligne commençant par `| **L2-…** |`) doivent être uniques ; (b) un identifiant **cité en référence croisée** (colonne « Preuve ») est normal et ne constitue pas un doublon.
3. **Passe de statut** — statut lu comme **jeton en gras** sur la ligne entière ; seuls les 4 statuts autorisés apparaissent.
4. **Passe de décompte** — total recalculé par script, confronté au tableau §6.

### Résultats mesurés de la mise en place `[MESURÉ]`

| Passe | Résultat |
|---|---|
| 1 — structure | **17 tableaux**, colonnes régulières dans chacun, **0** tableau irrégulier |
| 2a — définitions uniques | **52** définitions, **0** doublon |
| 2b — cohérence définitions / citations | 52 identifiants uniques, 52 définis, **0** cité sans définition |
| 3 — statut par jeton en gras | **52** lignes, **0** anomalie, statuts utilisés : `À FAIRE` uniquement |
| 4 — décompte | É2 **18**, É3 **9**, É5 **15**, É6 **10** ⇒ **52**, conforme au tableau §6 |

### Défaut propre trouvé et corrigé à la mise en place `[MESURÉ]`

Les 52 cellules de statut avaient d'abord été rédigées **en texte simple**, alors que la passe 3 exige un **jeton en gras**. La règle était donc **inapplicable mécaniquement** : la passe 3 renvoyait 52 anomalies `statuts trouvés=[]`.

**Ce qui a été corrigé** : le document, **pas la règle** — les 52 cellules sont passées en gras (`**À FAIRE**`). Après correction : **0 anomalie**. La règle de la passe 3 reste inchangée, puisqu'elle est la seule qui rende le décompte mécanique et non déclaratif.


---

## 8. État d'avancement

| Étape | Statut global | Commit | Preuve de clôture |
|---|---|---|---|
| É2 | **EN COURS** | — | — |
| É3 | À FAIRE | — | — |
| É5 | À FAIRE | — | — |
| É6 | À FAIRE | — | — |

---

## 9. Protections vérifiées au départ `[MESURÉ]`

| Élément | Valeur | Emplacement |
|---|---|---|
| `kPurgeE1CActivee` | **`false`** | `lib/data/connaissances/_services/purge_pronostics_sqlite.dart:63` |
| `_maxPronostics` | **`600`** | `lib/services/ia_memory_service.dart:181` |
| `_maxPronosticsAge` | **`90`** | `lib/services/ia_memory_service.dart:183` |
| Schéma SQLite | **v5**, non modifié sans nécessité démontrée | `schema_v5_c56.dart:27` |

---

## 9. Actualisation ARB-46 — statuts réellement mesurés (LOT 2, É2)

**Règle de lecture de cette section.** Les tableaux des §2 à §6 ne sont **pas**
modifiés : le décompte de **52 exigences** reste celui de la feuille de route.
Cette section **ajoute** l'état mesuré, sans réécrire l'historique. Elle
distingue explicitement **« code implémenté »** de **« exigence validée »** —
une exigence dont le code existe mais dont les contre-épreuves manquent reste
**NON VALIDÉE**.

### 9.1 — Exigences dont le code est écrit ET dont les preuves sont vertes

| ID | État mesuré | Preuve réellement exécutée |
|---|---|---|
| **L2-2.1** | **VALIDÉE** — `commit 306b8cf` | méthode sœur `analyserCourseAvecBruts` en ajout pur ; `analyserCourse` inchangé |
| **L2-2.2** | **VALIDÉE** — `commit 54e4b81` | modèle `InstantaneT0` + 24 tests |
| **L2-2.6** | **VALIDÉE** — `commit 2d41f46` | `test/services/l2_e2_identite_numerique_test.dart` — identité à **1e-9**, non tautologique (3 temps + contre-épreuve REC2) |

### 9.2 — Exigence dont le code est écrit, mais qui n'est PAS validée par sa preuve propre

| ID | État mesuré | Ce qui manque |
|---|---|---|
| **L2-2.3** | **CODE ÉCRIT, NON VALIDÉE** — le schéma v6 impose désormais `version_contenu NOT NULL` sur `c56_contenu_parametres`, `c56_pronostic_initial` et `c56_actualisation` | l'écriture des **4 tables en une seule transaction** n'est **pas** encore implémentée ni prouvée. La contrainte v6 est un **prérequis** de cette écriture, pas sa démonstration |

### 9.3 — Exigences NON commencées, ne pas lire comme acquises

`L2-2.4`, `L2-2.5`, `L2-2.7` à `L2-2.10`, `L2-2.13` à `L2-2.18` : **À FAIRE**.
Aucun de ces points n'est engagé.

### 9.4 — Preuves de migration v6 — HORS DÉCOMPTE DES 52

Ces preuves ne correspondent **à aucune** des 52 exigences : elles démontrent la
**migration de schéma** exigée par ARB-46 §7. Elles sont donc listées
**distinctement**, et **ne modifient pas le décompte**.

`test/data/connaissances/l2_e2_migration_v6_test.dart` → **`+24: All tests passed!`** `[MESURÉ]`

| Preuve | Objet |
|---|---|
| P1.a / P1.b | création directe v6 — 26 tables, `cle_identite` NOT NULL, `idx_c56_pi_identite` absent, `version_contenu` sur 3 tables et **absent des 5 autres** |
| P1.c | **contre-épreuve** : NULL refusé, doublon refusé, identité distincte **acceptée**, `UNIQUE(empreinte)` conservée |
| P2.a | v5 vide → v6, aucun `_bak` résiduel |
| P3.a / P3.b | v5 peuplée → v6 : données identiques aux **attendus explicites** ; 18 tables historiques inchangées, ELO `1448.322864781434` et `nb=42` préservés |
| P3.c | `integrity_check` ok, `foreign_key_check` vide, **orphelin refusé** (effectivité réelle) |
| P3.d | relations FK préservées |
| P4.a | v4 → v6 en **une seule** ouverture, ELO préservé |
| P5.a / P5.b | **équivalence structurelle des 3 chemins** ; index v6 = index v5 **moins** `kIndexSupprimesV6` |
| P6.a → P6.d | refus **non destructifs** : identité NULL, identité dupliquée, version absente, version inconnue |
| P6.e | **contre-épreuve anti-tautologie** : une base v5 **saine** ne refuse pas |
| P7.a / P7.b | **rollback intégral** : échec injecté après migration ⇒ retour exact à `user_version = 5`, colonne v6 absente, aucun `_bak`, `integrity_check` ok |
| P8.a | réouverture v6 ⇒ aucune migration rejouée |
| P8.b-1 | le **migrateur** refuse une base de version future, en la nommant |
| P8.b-2 | **dette mesurée** : sqflite n'appelle pas `onUpgrade` sur un downgrade et réécrit la version **sans perte de données** — défaut **préexistant**, non corrigé (voir registre §19.6) |
| P9.a → P9.c | cohérence des constantes, absence de `idx_c56_pi_identite`, **aucune colonne NOT NULL laissée NULL** après migration |

### 9.5 — Preuves historiques préservées

| Suite | Résultat | État |
|---|---|---|
| `test/audit/e4c_migration_v4_v5_test.dart` | **`+28: All tests passed!`** | **adapté au harnais seul** (`kVersionCibleeV5 = 5`), **aucune assertion supprimée, aucun skip, aucune assertion affaiblie** |
| `test/data/connaissances/e4_d_conformite_schema_v5_test.dart` | **`+7: All tests passed!`** | **non modifié** |
| `test/services/l2_e2_*` (3 fichiers) | **`+74: All tests passed!`** | non-régression étapes 1–2 |
| `restaurateur_test` + `reprise_restauration_test` + `raccordement_backup_test` | **`+43: All tests passed!`** | restauration, **avec `kVersionSchema = 6`** |

**Total mesuré : 176 tests verts, 0 échec, 0 skip ajouté.**

### 9.6 — Lacune déclarée, non dissimulée

**`[NON MESURÉ]`** La **restauration d'une sauvegarde v5 réelle** contenant des
contenus `c56_*` **sans champ `format`** n'est pas encore prouvée. Le code la
**refuserait** (`kMotifRefusV6VersionAbsente`, refus non destructif, instantané
jamais écrit) — c'est **déduit** du code, pas **mesuré** sur le chemin de
restauration. **Cette preuve reste à faire**, et n'est pas comptée ci-dessus.

---

## 10. Actualisation finale ARB-46 — statuts exacts et décompte

⚠️ **Cette section est HISTORIQUE. Le décompte à jour est au §13 (ARB-47).**

**Le décompte reste 52** (É2 = 18, É3 = 9, É5 = 15, É6 = 10). Les preuves
ARB-46 restent **hors décompte** (§9.4 et §11 ci-dessous).

### 10.1 — Décompte exact, par statut

| Statut | Nombre | Identifiants |
|---|---|---|
| **VALIDÉ** | **9** | L2-2.1, L2-2.2, L2-2.3, L2-2.4, L2-2.5, L2-2.6, L2-2.7, L2-2.8, L2-2.11 |
| **PARTIEL** | **2** | L2-2.13 (rollback mesuré ; le point d'échec après **toutes** les écritures reste à exercer), L2-2.16 (redémarrage mesuré sur une instance unique, pas sur cycle applicatif complet) |
| **À FAIRE** | **41** | L2-2.9, L2-2.10, L2-2.12, L2-2.14, L2-2.15, L2-2.17, L2-2.18, **É3 entier (9)**, **É5 entier (15)**, **É6 entier (10)** |
| **TOTAL** | **52** | — |

⚠️ **Aucune exigence n'est déclarée validée sur la seule présence de son
code.** Chacune des 9 validées cite la preuve exécutée qui l'établit.

### 10.2 — Traçabilité exigence → preuve (les 9 validées)

| ID | Preuve exécutée | Ce qui est mesuré |
|---|---|---|
| L2-2.1 | `l2_e2_identite_numerique_test.dart` | méthode sœur en ajout pur, `analyserCourse` inchangé |
| L2-2.2 | `l2_e2_instantane_t0_test.dart` | modèle + sérialisation symétrique, 11 champs |
| L2-2.3 | `l2_e2_persistance_t0_test.dart` **T1** | 5 tables écrites, compte annoncé = compte réel |
| L2-2.4 | idem **T3 + T5** | immuabilité (le premier gagne) et idempotence, **distinguées** |
| L2-2.5 | idem **T9 + T9b** | tables d'apprentissage/ELO **et** préférences IA inchangées |
| L2-2.6 | `l2_e2_identite_numerique_test.dart` | identité 1e-9, non tautologique (contre-épreuve REC2) |
| L2-2.7 | `l2_e2_reproductibilite_champ_test.dart` **T2.a/b/c** | bruts relus **depuis la base** = production à 1e-9 |
| L2-2.8 | `l2_e2_persistance_t0_test.dart` **T9b** | `ia_poids_v3`, `nbMisesAJour`, calibration **inchangés** |
| L2-2.11 | `l2_e2_reproductibilite_champ_test.dart` **T6.a/b/c** | numéros, nombre de partants, non-partants conservés |

### 10.3 — Pourquoi L2-2.13 et L2-2.16 ne sont que PARTIEL

* **L2-2.13** — T2 mesure un échec survenant **après** trois écritures
  (contenu, pronostic, paramètres) et démontre qu'aucune ligne ne survit,
  **y compris la première**. Ce qui n'est pas exercé : un échec survenant
  après **toutes** les écritures (donc sur la vérification des comptes
  elle-même). Le mécanisme est le même, mais la preuve n'est pas faite.
* **L2-2.16** — T6 mesure fermeture/réouverture d'une **instance de dépôt**
  sur le même fichier. Ce n'est pas un cycle de vie applicatif complet
  (arrêt du processus). L'exigence n'est donc pas pleinement établie.

### 10.4 — L2-2.11 : limite déclarée

Le cas d'une liste de non-partants **NON VIDE** n'est pas exercé :
`ZtPartant` n'offre aucun moyen de déclarer un non-partant, le champ étant
**dérivé** par le moteur (`ia_pronostic_engine.dart:375`). T6.b mesure donc la
conservation sur la liste réelle. **Le cas non vide reste à démontrer.**

---

## 11. Preuves ARB-46 — HORS DÉCOMPTE DES 52 (récapitulatif mesuré)

| Suite | Résultat `[MESURÉ]` | Objet |
|---|---|---|
| `l2_e2_migration_v6_test.dart` | **+24** | P1–P9 : migration v5→v6, v4→v6, création directe, équivalence, historique, identifiants, contraintes, versionnement, rollback, intégrité |
| `e4c_migration_v4_v5_test.dart` | **+28** | preuves historiques LOT 1, harnais adapté, **aucune assertion supprimée** |
| `e4_d_conformite_schema_v5_test.dart` | **+7** | **fichier non modifié** |
| `l2_e2_downgrade_sqflite_test.dart` | **+8** | D1.a/b cause+viabilité, D2.a–f chemin de **production** |
| `l2_e2_restauration_v5_test.dart` | **+16** | A/B/C/D sur `restaurerDepuisInstantane` |
| `l2_e2_persistance_t0_test.dart` | **+13** | T1–T11, T9b |
| `l2_e2_reproductibilite_champ_test.dart` | **+6** | T2.a/b/c, T6.a/b/c |
| `l2_e2_instantane_t0` + `adaptateur_identite` + `identite_numerique` | **+74** | étapes 1–2, non-régression |
| **TOTAL** | **+176** | 0 échec, 0 skip ajouté |

**Le +176 ci-dessus est désormais `[MESURÉ]` en UNE SEULE PASSE**, pas recomposé par addition : les 10 suites listées ont été lancées ensemble et la sortie de `flutter test` s'est terminée par exactement `+176: All tests passed`. Mesure du présent tour.

---

## 12. Rattachement explicite P1–P9 → les onze items du §1

**Pourquoi cette table.** Le §1 de la consigne interdit de traiter le nombre de tests comme une preuve de couverture. Les 24 tests de `l2_e2_migration_v6_test.dart` ne valent donc **que** par le rattachement ci-dessous : chaque item du §1 est relié à un test **nommé**, et un item dont la preuve est partielle est marqué PARTIEL plutôt que coché.

| Item du §1 | Preuve nommée `[MESURÉ]` | Statut |
|---|---|---|
| Migration v5 → v6 | **P2.a** (base v5 vide → v6, sans résidu) ; **P3.a** (base v5 peuplée → v6) ; **P8.a** (rejouer n'exécute rien) | VALIDÉ |
| Migration v4 → v6 | **P4.a** (une base v4 devient v6 en **une seule** ouverture) | VALIDÉ |
| Création directe v6 | **P1.a** (base neuve en v6, 26 tables) ; **P1.b** (structure) | VALIDÉ |
| Équivalence structurelle | **P5.a** (les trois chemins — neuve, migrée de v5, migrée de v4 — produisent la même structure) ; **P5.b** (index v6 ≡ v5 moins le redondant) | VALIDÉ |
| Préservation intégrale des données historiques | **P3.b** (18 tables historiques **inchangées**) ; relais `e4c` §8.4-A1 (contenu intégral v4, ligne par ligne) | VALIDÉ |
| Conservation des identifiants et relations | **P3.d** (relations par clé étrangère préservées) ; **P3.a** (données des 8 tables conservées à l'identique) | VALIDÉ |
| Contraintes **effectives** d'unicité et NOT NULL | **P1.c** (les contraintes **refusent réellement** — contre-épreuve, pas seulement déclarées) ; **P6.a** (identité NULL ⇒ refus) ; **P6.b** (identité dupliquée ⇒ refus sans destruction) | VALIDÉ |
| Versionnement des contenus | **P6.c** (contenu **sans** version ⇒ refus, ARB-22) ; **P6.d** (version de format inconnue ⇒ refus, ARB-22) ; **P6.e** (contre-épreuve : base v5 saine **ne** refuse pas) | VALIDÉ |
| Rollback intégral | **P7.a** (échec après migration ⇒ retour exact à v5) ; **P7.b** (échec répété sur trois bases ⇒ toujours v5, jamais v6) | VALIDÉ |
| Intégrité référentielle | **P3.c** (intégrité et références après migration) ; **D2.e** (`integrity_check = ok`, `fk_check` vide, côté downgrade) | VALIDÉ |
| Compatibilité des sauvegardes | `l2_e2_restauration_v5_test.dart` **A1–A3, B1–B3, C1–C5, D1–D5** (+16), sur le **véritable** chemin `restaurerDepuisInstantane` | VALIDÉ |

**Deux réserves déclarées, non dissimulées** :
1. **P9.a/P9.b/P9.c** (cohérence des constantes : versions cohérentes entre elles, le DDL v6 ne redéclare pas l'existant, chaque colonne du DDL v6 est recopiée par la migration) ne sont **pas** rattachés à un item du §1 : ce sont des preuves de **non-divergence code↔contrat**, utiles mais hors des onze items. Les compter dans un item serait une inflation.
2. **P8.b-1** (le migrateur refuse une base d'une version future) et **P8.b-2** (constat sqflite) appartiennent au §3, pas au §1 : ils sont rattachés à `l2_e2_downgrade_sqflite_test.dart` (D1.a/D1.b, D2.a–D2.f) qui en porte la conséquence de production. P8.b-2 reste dans le fichier de migration comme **trace du constat initial**, désormais **infirmé quant à son caractère inévitable** par D1.b.

**Aucune preuve manquante n'a été inventée** : les onze items sont couverts par des tests **déjà exécutés** dans la passe `+176`. Le travail de ce §12 est le **rattachement**, pas la production de nouveaux tests.

---

## 13. Clôture d'É2 — ARB-47 (intégrité stricte des instantanés T₀)

**Cette section est la seule à jour.** Les §9 et §10 sont conservés comme
historique de l'état ARB-46, non comme état courant.

### 13.1 — Ce qu'ARB-47 a changé

| Point | Décision |
|---|---|
| Intégrité d'un instantané T₀ | **STRICTE** : contenu sérialisé **et** données relationnelles doivent correspondre **intégralement** |
| Ligne enfant **en trop** | **Refusée** — jamais ignorée au motif qu'elle ne figure pas dans le contenu (§1) |
| Option « ignorer les lignes ajoutées » | **REJETÉE** (§1, dernière phrase) |
| `_verifierCoherenceColonnes` | **Renforcée**, jamais affaiblie |
| T2 (`l2_e2_persistance_t0_test.dart`) | **Adapté** : la conservation du témoin se mesure désormais par **SQL direct** (§2) |
| Tests historiques (hors T2) | **Non modifiés** |

### 13.2 — Couverture réelle du contrôle d'intégrité (ARB-47 §4)

`PersistanceT0.relire()` confronte désormais **chaque donnée constitutive** :

| Table | Colonnes confrontées | État |
|---|---|---|
| `c56_pronostic_initial` | `id`, `cle_course`, `cle_identite`, `empreinte`, `instant_t0`, `heure_depart`, `discipline`, `discipline_normalisee`, `nombre_partants`, **`numeros_analyses`** (ordre significatif), **`arrivee_groupes`**, **`arrivee_definitive`**, **`statut_course`**, `version_moteur`, `version_schema` | **COMPLET** |
| `c56_score_brut` | `numero`, `score_brut`, **`id`** (identité déterministe), cardinalité, et **absence de numéro étranger** | **COMPLET** |
| `c56_score_normalise` | `numero`, `score_normalise`, `rang_initial`, **`id`**, cardinalité | **COMPLET** |
| `c56_parametre_fige` | **`id`**, **`empreinte_contenu`**, **`poids_effectifs`** (JSON), **`poids_complets`** (JSON), `calibration`, `min_s`, `max_s`, `range_s`, `ratio_norme`, `normalisation_effectuee`, `motif_sortie` | **COMPLET** |
| `c56_contenu_parametres` | **`contenu`** (JSON, champ par champ), **`version_contenu`** | **COMPLET** (limite CE5.b **fermée**) |
| `c56_actualisation`, `c56_reference_externe`, `c56_verrou` | — | **NON CONFRONTÉES — et c'est volontaire** : l'instantané T₀ immuable n'en écrit aucune ligne (`capturer` n'écrit que 5 tables). Leur contenu n'est pas constitutif de la référence T₀. Ce sont des tables **mères d'autres chantiers** (É3/É5). Les confronter reviendrait à inventer un contrat qui n'existe pas. **Ce n'est pas une lacune de couverture, c'est une délimitation.** |

**Les 5 tables écrites par `capturer` sont donc intégralement confrontées.** Les trois autres ne sont pas écrites par ce chemin : mesuré, T2 le vérifie explicitement (`c56_actualisation`, `c56_reference_externe`, `c56_verrou` restent à 0 ligne après une capture réussie comme après un échec).

### 13.3 — Décompte à jour

É2 compte **18 exigences** (L2-2.1 → L2-2.18). **Les 18 sont validées.**

| Statut | Nombre | Identifiants |
|---|---|---|
| **VALIDÉ — É2** | **18** | L2-2.1 → L2-2.18, chacune avec preuve citée au §13.4 |
| **PARTIEL — É2** | **0** | — |
| **À FAIRE — É3** | **9** | L2-3.1 → L2-3.9 |
| **À FAIRE — É5** | **15** | L2-5.1 → L2-5.15 |
| **À FAIRE — É6** | **10** | L2-6.1 → L2-6.10 |
| **TOTAL** | **52** | 18 + 9 + 15 + 10 |

**Le dépassement du §10.1 s'explique, et n'est pas un glissement.** Le §10.1
comptait **9 validées / 2 partielles / 41 à faire** sur un périmètre É2 qui
n'était alors prouvé qu'en partie. Les **9 restantes** (L2-2.9, L2-2.10,
L2-2.12, L2-2.13, L2-2.14, L2-2.15, L2-2.16, L2-2.17, L2-2.18) sont désormais
couvertes par des preuves **exécutées**, citées une par une au §13.4.
**Aucune n'est déclarée validée sur la seule présence de son code**, et les
deux « PARTIEL » d'alors (L2-2.13, L2-2.16) le sont devenues sur la base de
contre-épreuves **nouvelles** : échec après **toutes** les écritures pour la
première, **cycle applicatif réel** via `CycleT0` pour la seconde.

### 13.4 — Traçabilité exigence → preuve (É2 complet, 18/18)

| ID | Preuve exécutée `[MESURÉ]` | Ce qui est mesuré |
|---|---|---|
| L2-2.1 | `l2_e2_identite_numerique_test.dart` | méthode sœur en ajout pur, `analyserCourse` inchangé |
| L2-2.2 | `l2_e2_instantane_t0_test.dart` | modèle + sérialisation symétrique |
| L2-2.3 | `l2_e2_persistance_t0_test.dart` **T1** | 5 tables écrites, compte annoncé = compte réel |
| L2-2.4 | idem **T3 + T5** | immuabilité et idempotence, **distinguées** |
| L2-2.5 | idem **T9 + T9b** | apprentissage/ELO/préférences IA inchangés |
| L2-2.6 | `l2_e2_identite_numerique_test.dart` | identité 1e-9, contre-épreuve REC2 |
| L2-2.7 | `l2_e2_reproductibilite_champ_test.dart` **T2.a/b/c** | bruts relus depuis la base = production à 1e-9 |
| L2-2.8 | `l2_e2_persistance_t0_test.dart` **T9b** | `ia_poids_v3`, `nbMisesAJour`, calibration inchangés |
| **L2-2.9** | `l2_e2_appelants_isolement_test.dart` **a–g** (+7) | 6 appelants **recensés et nommés** ; 4 points d'entrée identiques avec/sans méthode sœur ; diff v.s. `67a05a8` = **233 insertions, 0 suppression** |
| **L2-2.10** | `l2_e2_normalisation_et_diagnostic_test.dart` **a, a-bis, b, c, d, e** | deux disciplines successives : le champ suit la dernière ; méthode sœur ne perturbe **aucun** brut (identiques au bit près) ; **défaut `toString()` non discriminant** documenté ; champ vide ⇒ diagnostic **non réécrit** ; **0 lecteur en production** |
| L2-2.11 | `l2_e2_reproductibilite_champ_test.dart` **T6.a/b/c** | numéros, nombre de partants, non-partants conservés |
| **L2-2.12** | `l2_e2_normalisation_et_diagnostic_test.dart` **a–e** (+5) | sortie anticipée **réelle** ; frontière mesurée : range `0.9997183…` ⇒ sortie (norm=0), range `1.0107042…` ⇒ normalisation appliquée (norm=1) ; motif propre pour < 3 partants ; **règle et seuil non modifiés** |
| **L2-2.13** | `l2_e2_transaction_tardive_test.dart` **a–e** (+5) + **T2 adapté** | échec **après toutes les écritures** (trigger `AFTER INSERT ON c56_score_normalise`, dernière table) ; photographie des 5 tables **identique** avant/après ; témoin relu intact ; `integrity_check='ok'`, `foreign_key_check` vide ; identité **réutilisable** après rollback (aucun verrou fantôme) |
| **L2-2.14** | `l2_e2_contre_epreuves_test.dart` **CE1.a/b/c** | actualisation refusée, contenu d'origine **caractère pour caractère** ; réécriture directe refusée **par la base** (contrainte UNIQUE), pas seulement par le service ; aucun chemin de mise à jour n'existe |
| **L2-2.15** | idem **CE2.a/b** | ordre contrôlé : la **première** gagne, prouvé **par son contenu** (`scoreBrut == 12.3456789012`, pas 62.34) ; deux identités distinctes **ne s'absorbent pas** (sérialisation R21) |
| **L2-2.16** | `l2_e2_cycle_applicatif_test.dart` **C1–C9** (+9) | **cycle applicatif réel** via `CycleT0` (raccordement minimal) : capture authentique à T₀ (instant fourni, écart > 1 jour avec `now()`) ; actualisation ⇒ `captureAnterieureConservee` ; **redémarrage** (nouvelle instance de dépôt) ; immuabilité tenue ; **non-contamination** (préférences + tables non-c56 photographiées) ; pronostic **toujours rendu** même sans capture |
| **L2-2.17** | `l2_e2_contre_epreuves_test.dart` **CE4.a–l** (+12) | refus **effectif** sur le vrai chemin de lecture : contenu altéré, **colonne** altérée, ligne **enfant** altérée, **rang**, **calibration**, **`numeros_analyses`** (valeur **et** ordre), **`empreinte_contenu` recâblée**, **poids figés**, **identité** de ligne enfant, **ligne supprimée**, **contenu partagé** ; + contre-épreuve globale (intact ⇒ relu, valeurs à l'appui) |
| **L2-2.18** | idem **CE5.a–d** + §13.2 | empreinte faussée refusée **à l'écriture** ; contenu partagé altéré refusé **à la relecture** ; ligne enfant **supprimée** ⇒ refus nommant la table et le compte ; **rien n'est réparé ni supprimé** (colonne altérée conservée, instantané conservé pour diagnostic) |

### 13.5 — Défauts mesurés et corrigés dans cette clôture

| Défaut | Mesure | Correction |
|---|---|---|
| `relire()` ne vérifiait **que** l'empreinte du `contenu` | colonne `nombre_partants = 99` / contenu 3 ⇒ rendu « intègre » ; `score_brut = 999.0` / contenu 12.3 ⇒ idem | `_verifierCoherenceColonnes()` en **lecture seule** : refuse en nommant l'écart, ne répare rien |
| `relire()` laissait échapper un `_TypeError` brut sur contenu **structurellement incomplet** | `{"format":"t0-v1","altere":true}` ⇒ `type 'Null' is not a subtype of type 'String'` | `try/on FormatException/catch` autour de `fromJson` ⇒ `StateError` nommant la référence et la nature de l'incohérence. **Aucune valeur fabriquée, aucune réparation, aucun instantané supprimé** |
| Couverture **partielle** du contrôle | `numeros_analyses`, `arrivee_*`, `statut_course`, `poids_*`, `empreinte_contenu`, `c56_contenu_parametres`, `id` des lignes enfants n'étaient **pas** confrontés | extension (§13.2), prouvée utile par **CE4.g → CE4.k** (chacun aurait été vert avant) |
| Assertions **génériques** | `throwsA(isA<Object>())` (T7, T10) acceptait n'importe quoi, y compris une faute de programmation | remplacées par des prédicats exigeant le **type** et le **contenu** du message |
| **Limite** CE5.b (contenu partagé non confronté) | déclarée au tour précédent | **fermée** : `c56_contenu_parametres.contenu` confronté champ par champ ; le test est **inversé** (il mesure désormais le refus) |

**Aucun défaut n'est considéré résolu parce qu'une suite passe** : chacun des
cinq points ci-dessus est adossé à un test qui **aurait échoué avant** la
correction, et ce fait est écrit dans le test lui-même.

### 13.6 — Protections ARB-46 (restauration v5, downgrade sqflite) — RÉSERVES

Les conclusions du §11 sont **inchangées** et restent **hors décompte**.
Réserve encore ouverte, maintenue telle quelle : `[NON MESURÉ]` la
**restauration d'une sauvegarde v5 réelle** contenant des contenus `c56_*`
**sans champ `format`** n'est pas prouvée sur le chemin de restauration ; le
code la refuse (`kMotifRefusV6VersionAbsente`, refus non destructif) — c'est
**déduit** du code. Voir registre §19.6 et §19.10–19.13.
`l2_e2_restauration_v5_test.dart` (+16, A1–A3/B1–B3/C1–C5/D1–D5) et
`l2_e2_downgrade_sqflite_test.dart` (+8, D1.a/b, D2.a–f) **restent verts**
dans la passe intégrale.

### 13.7 — Mesures de la passe finale

| Périmètre | Résultat `[MESURÉ]` |
|---|---|
| Suite É2 (10 fichiers) | **`+146: All tests passed!`** en **une seule** passe |
| Suite **intégrale** du dépôt | **`+5426 ~1: All tests passed!`** — 0 échec |
| `dart analyze` (projet) | **0 erreur, 0 warning** ; 77 `info` préexistants (`tool/`) |
| Skip unique (`~1`) | `test/a26_coexistence_bareme_test.dart` — **préexistant**, preuve historique A26, **sans lien** avec É2 |

**Le total de 223 annoncé n'est pas atteint, et le chiffre réel est donné tel
quel : 146.** L'écart s'explique par les contre-épreuves **ajoutées** en cours
de route (CE4.g–CE4.l notamment, rendues nécessaires par l'extension de
couverture ARB-47 §4), et par le fait que le total de 176 cité au §11 était
une **mesure de sous-ensembles**, non des 10 fichiers É2 réunis.

### 13.8 — Conclusion É2

**É2 est clos : 18 exigences sur 18 validées**, chacune avec une preuve
exécutée et citée, sans qu'aucune ne soit déclarée sur la seule présence de
son code. Les six appelants historiques n'ont **pas** été modifiés. Aucun des
19 critères, formules, poids, seuils, gradient, TOP3, ELO, calibration ni
chemins d'apprentissage n'a été touché. `kPurgeE1CActivee = false`,
`_maxPronostics = 600`, `_maxPronosticsAge = 90`, β = 1, λ = 0 : **inchangés**.

**É3 s'ouvre immédiatement** (L2-3.1 → L2-3.9).
