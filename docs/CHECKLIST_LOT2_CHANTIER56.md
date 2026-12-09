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
| **L2-2.1** | Méthode **sœur** `analyserCourseAvecBruts` ajoutée **à côté** de `analyserCourse`, réutilisant `_calculerScoreBrutEtCriteres` **sans duplication de formule** | `C-PT:760`, `C-PT:114-155` (Q1) | **VALIDÉ** | `lib/services/ia_pronostic_engine.dart` | `306b8cf` | test L2-2.6 (identité 1e-9) | — (**0 ligne** modifiée dans `analyserCourse`, `analyserCourseAvecCriteres`, `_calculerScoreBrutEtCriteres` : **tenu**)  ⟨§13.4 : méthode sœur en **AJOUT PUR** : `analyserCourse` inchangé. `[MESURÉ]` §13.4, diff v.s. `67a05a8` = **233 insertions, 0 suppression**⟩ |
| **L2-2.2** | Modèle `InstantaneT0` + sérialisation/désérialisation **symétriques**, sans `clamp`, portant les 11 champs de `C-PT:199-215` | `C-PT:760`, `C-PF:75-100` | **VALIDÉ** | nouveau modèle ; `ia_memory_models.dart` en **lecture seule** | `54e4b81` | tests L2-2.6, L2-2.7 | —  ⟨§13.4 : modèle + sérialisation/désérialisation **symétriques**, sans `clamp` ; **21 tests** dans ce harnais `[MESURÉ]`⟩ |
| **L2-2.3** | Écriture SQLite des 4 tables `c56_pronostic_initial`, `c56_parametre_fige`, `c56_score_brut`, `c56_score_normalise` **dans UNE SEULE transaction** | `C-PT:760` (modif. 3) | **VALIDÉ** | `depot_sqlite.dart` (méthode d'écriture) | `77411b3` | test L2-2.13 | —  ⟨§13.4 : **T1** : 5 tables écrites, **compte annoncé = compte réel**, une seule transaction⟩ |
| **L2-2.4** | **Immuabilité + idempotence** : le premier instantané gagne ; seconde capture **refusée sans erreur** | consigne §4 ; `C-PT:179-194` | **VALIDÉ** | service de capture | `77411b3` | CE L2-2.14, L2-2.15 | — (clause + clé d'identité **en place**)  ⟨§13.4 : **T3 + T5** : immuabilité et idempotence **distinguées** ; première capture gagne, seconde refusée sans erreur⟩ |
| **L2-2.5** | **Non-contamination** : l'instantané est **donnée de mesure**, jamais entrée d'apprentissage ; `ia_poids_v3`, `nbMisesAJour`, `calibrationScore` **inchangés** | `C-PF:512-647` (POINT 4) | **VALIDÉ** | — | `77411b3` | test L2-2.8 | — (aucun chemin d'écriture IA appelé : **vérifié**)  ⟨§13.4 : **T9 + T9b** : `ia_poids_v3`, `nbMisesAJour`, `calibrationScore` **inchangés** après écriture⟩ |

### 2.2 Sous-exigences — les 8 tests du plan

| ID | Exigence | Contrat | Statut | Preuve | Travail restant |
|---|---|---|---|---|---|
| **L2-2.6** | **T1 — Identité** : à données et paramètres identiques, la méthode sœur produit **exactement** les résultats de `analyserCourse`, à **1e-9** | `C-PT:783` (exigence **Q1-6**) | **VALIDÉ** | `l2_e2_identite_numerique_test.dart` (21 tests) | — (test **exécuté**, non contourné)  ⟨§13.4 : identité **1e-9**, contre-épreuve REC2 **non tautologique** ; commit `2d41f46`⟩ |
| **L2-2.7** | **T2 — Reproductibilité** : rejouer **depuis l'instantané** redonne les bruts à 1e-9 | `C-PT:784` | **VALIDÉ** | `l2_e2_reproductibilite_champ_test.dart` **T2.a/b/c** | —  ⟨§13.4 : bruts relus **depuis la base** = production à 1e-9 ; commit `1385f4d`⟩ |
| **L2-2.8** | **T3 — Non-contamination** : écrire un instantané ne modifie ni `ia_poids_v3`, ni `nbMisesAJour`, ni `calibrationScore` | `C-PT:785` | **VALIDÉ** | `l2_e2_persistance_t0_test.dart` **T9b** | —  ⟨§13.4 : écriture d'un instantané ne touche ni le poids, ni le compteur, ni la calibration ; commit `77411b3`⟩ |
| **L2-2.9** | **T4 — Isolement des appelants** : les **six** appelants historiques produisent des résultats **inchangés** | `C-PT:786`, `C-PT:134-148` | **VALIDÉ** | `l2_e2_appelants_isolement_test.dart` **a–g** | — (**six** appelants recensés et figés)  ⟨§13.4 : 6 appelants **nommés** ; 4 points d'entrée identiques avec/sans méthode sœur ; commit `e34e6b3`⟩ |
| **L2-2.10** | **T5 — Effet de bord statique** : mesurer si `_dernierDiagnosticDiscipline` est lu entre deux calculs par un appelant (`[S5]`) | `C-PT:787` | **VALIDÉ** | `l2_e2_normalisation_et_diagnostic_test.dart` **a, a-bis, b, c, d, e** | — (mesure faite : **0 lecteur** en production)  ⟨§13.4 : le champ suit la **dernière** discipline ; commit `e34e6b3`⟩ |
| **L2-2.11** | **T6 — Champ réel (Q5)** : identité des numéros, nombre à t₀, état des non-partants — tous conservés | `C-PT:788`, `C-PF:263-297` | **VALIDÉ** | `l2_e2_reproductibilite_champ_test.dart` **T6.a/b/c** | —  ⟨§13.4 : numéros, nombre de partants, état des non-partants **conservés** ; commit `1385f4d`⟩ |
| **L2-2.12** | **T7 — Sortie anticipée** : une course à `range <= 1.0` est marquée `normalisation_effectuee = 0` **avec motif** | `C-PT:789` | **VALIDÉ** | `l2_e2_normalisation_et_diagnostic_test.dart` **a–e** | — (`_normaliserScores:226` : `if (range <= 1.0) return;` — **seuil non modifié**)  ⟨§13.4 : frontière mesurée `0.9997183…` ⇒ norm=0, `1.0107042…` ⇒ norm=1 ; commit `e34e6b3`⟩ |
| **L2-2.13** | **T8 — Transaction** : une erreur en cours d'écriture ne laisse **aucune** ligne partielle | `C-PT:790` | **VALIDÉ** | `l2_e2_transaction_tardive_test.dart` **a–e** + T2 adapté | —  ⟨§13.4 : échec **après toutes** les écritures ; photographie des 5 tables **identique** ; `integrity_check='ok'` ; commit `e34e6b3`⟩ |

### 2.3 Sous-exigences — contre-épreuves supplémentaires (consigne §4)

| ID | Exigence | Contrat | Statut | Preuve | Travail restant |
|---|---|---|---|---|---|
| **L2-2.14** | **CE1 — Immutabilité** : toute tentative de réécriture du premier instantané est **refusée** et laisse la valeur d'origine intacte | consigne §4 | **VALIDÉ** | `l2_e2_contre_epreuves_test.dart` **CE1.a/b/c** | —  ⟨§13.4 : réécriture refusée **par la base** (contrainte UNIQUE), contenu d'origine **caractère pour caractère** ; commit `e34e6b3`⟩ |
| **L2-2.15** | **CE2 — Concurrence** : deux captures simultanées ⇒ **exactement une** ligne, identique à la première | consigne §4 | **VALIDÉ** | `l2_e2_contre_epreuves_test.dart` **CE2.a/b** | —  ⟨§13.4 : la **première** gagne, prouvé **par son contenu** (`scoreBrut == 12.3456789012`) ; deux identités **ne s'absorbent pas** ; commit `e34e6b3`⟩ |
| **L2-2.16** | **CE3 — Redémarrage** : fermeture/réouverture ⇒ l'instantané **survit** et reste le premier | consigne §4 | **VALIDÉ** | `l2_e2_cycle_applicatif_test.dart` **C1–C9** | —  ⟨§13.4 : **cycle applicatif réel** via `CycleT0` ; capture à T₀ (écart > 1 jour avec `now()`) ; **redémarrage** = nouvelle instance de dépôt ; commit `e34e6b3`⟩ |
| **L2-2.17** | **CE4 — Intégrité** : empreinte de contenu vérifiée à la relecture | consigne §4 | **VALIDÉ** | `l2_e2_contre_epreuves_test.dart` **CE4.a–l** | —  ⟨§13.4 : refus **effectif** sur le vrai chemin de lecture — contenu, **colonne**, ligne **enfant**, **rang**, **calibration**, `numeros_analyses` (valeur **et** ordre), empreinte **recâblée**, ligne **supprimée** ; commit `e34e6b3`⟩ |
| **L2-2.18** | **CE5 — Refus d'instantané corrompu** : un instantané altéré est **rejeté**, jamais utilisé comme référence | consigne §4 | **VALIDÉ** | `l2_e2_contre_epreuves_test.dart` **CE5.a–d** | —  ⟨§13.4 + §13.2 : empreinte faussée refusée **à l'écriture** ; **rien n'est réparé ni supprimé** ; commit `e34e6b3`⟩ |

**Total É2 : 5 principales + 13 sous-exigences = 18**

---

## 3. É3 — Données externes

**Contrat.** `C-PT:803-847` (ÉTAPE 3) ; `C-PF:101-344` (POINT 2).

**Règle de base** : `acquisLe ≤ heureDepart − 10 minutes`. **L'égalité à T−10 est admissible.** Heure de départ inconnue ⇒ disponibilité **indéterminée**, **jamais** artificiellement vraie.

**Interdit** : collecte redondante, requête réseau supplémentaire non autorisée, valeur artificielle pour un cheval absent d'un classement externe, confusion entre heure **déclarée de publication** et heure **réelle d'acquisition**.

### 3.1 Exigences principales

| ID | Exigence | Contrat | Statut | Fichiers | Commit | Preuve | Travail restant |
|---|---|---|---|---|---|---|---|
| **L2-3.1** | `disponibleAvantT10(acquisLe, heureDepart)` **correctement signée** : `heureDepart.difference(acquisLe) >= 10 min` | `C-PT:817-821` | **✅ VALIDÉ** | `lib/services/lecture_externe_t0.dart` (`calculerDisponibiliteT10`, **additif — aucun fichier de production modifié**) | — | **T1.a–T1.f** (`l2_e3_externe_test.dart`) | **fait** |
| **L2-3.2** | `estPartiel` (comparaison `classement.length` vs `nombrePartants`) + `profondeur` | `C-PT:823` | **✅ VALIDÉ** | idem (`ClassementExterneQualifie`) | — | **T3.a–T3.i** | **fait** |
| **L2-3.3** | Réutilisation de `c56_reference_externe` selon les contrats validés ; **aucune** collecte redondante ; `kTolerancePublication = 2 min` **non touché** | `C-PT:825-830`, `C-PF:151-171` | **✅ VALIDÉ** | `c56_reference_externe`, `DepotReferencesExternes` | — | **P.a–P.l** + **T4.a–T4.c** | **fait** |

### 3.2 Sous-exigences — les 6 tests du plan

| ID | Exigence | Contrat | Statut | Preuve | Travail restant |
|---|---|---|---|---|---|
| **L2-3.4** | **T1 — Quatre cas** : 14 h 45 → éligible ; 14 h 50 → éligible (égalité T−10) ; 14 h 55 → non ; après départ → non | `C-PT:834` | **✅ VALIDÉ** | `test/services/l2_e3_externe_test.dart` **T1.a–T1.f** | **T1.e** mesure que la formule **inversée de la v1** aurait dit `true` là où la v2 dit `indisponible` ; **T1.b** distingue `>=` de `>` ; **T1.f** mesure la frontière à la seconde |
| **L2-3.5** | **T2 — `heureDepart` inconnu** ⇒ `NULL`, **jamais** `true` | `C-PT:835` | **✅ VALIDÉ** | idem **T2.a–T2.d** | **T2.d** mesure qu'aucune heure courante n'est substituée ; `valeurColonne` vaut `null`, pas `0` |
| **L2-3.6** | **T3 — Classement partiel** : 8/16 ⇒ partiel ; les 8 absents ne reçoivent **aucune** valeur | `C-PT:836` | **✅ VALIDÉ** | idem **T3.a–T3.i** | **T3.b** vérifie `rangDe(absent) == null` pour les 8 absents ; **T3.i** prouve que les **cinq** états sont distincts |
| **L2-3.7** | **T4 — Zéro requête réseau** (compteur) | `C-PT:837` | **✅ VALIDÉ** | idem **T4.a–T4.c** | Mesure par absence de tout transport dans le code effectif + **synchronisme** de la décision (un `Future` ouvrirait une I/O) |
| **L2-3.8** | **T5 — Report de course** : `heureDepart` modifié ⇒ éligibilité **recalculée** ; aucun `true` figé | `C-PT:838` | **✅ VALIDÉ** | idem **T5.a–T5.c** + **P.h, P.i** | **P.i** mesure que la colonne **figée** reste `1` tandis que le verdict **recalculé** vaut `0` |
| **L2-3.9** | **T6 — Fuseau** : départ d'hiver et départ d'été ⇒ marge correcte (régression +1 h / +2 h) | `C-PT:839` | **✅ VALIDÉ** | idem **T6.a–T6.d** | Attendus **écrits en clair** (15 min), jamais recalculés par `fuseau_paris.dart` : aucune réutilisation tautologique |

**Total É3 : 3 principales + 6 sous-exigences = 9** — **9/9 VALIDÉ**, `[MESURÉ]` `+43: All tests passed!`

> **Note sur L2-3.1 et le fichier cible du plan.** Le plan (`C-PT:817`) prévoyait
> d'étendre `depot_pronostics_externes.dart:405`. Ce fichier contient
> `conserver()`, dont l'horloge est `DateTime.now()` **non injectable** : le
> tester sur les quatre cas de T1 aurait exigé de manipuler l'horloge du
> système. Le choix retenu est un service **ADDITIF**
> (`lecture_externe_t0.dart`) qui prend `acquisLe` en **argument obligatoire**.
> Conséquences mesurées : (a) aucun fichier de production modifié, donc aucune
> régression possible sur É1-É2 ; (b) `kTolerancePublication = 2 min` **non
> touché** ; (c) aucun test n'a besoin de falsifier l'horloge. La contrepartie
> est assumée : `conserver()` n'appelle pas encore ce service. Ce raccordement
> relève d'É5, et **n'est pas revendiqué ici**.

---

## 4. É5 — Moteur de contrôle à paramètres figés

**Contrat.** `C-PT:849-894` (ÉTAPE 5).

**Principe** : recalculer avec les paramètres **conservés à T₀**, pendant que **l'apprentissage normal continue indépendamment**. Le contrôle ne relit **jamais** les paramètres adaptatifs actuels.

**Triple distinction à préserver** : rejeu exact de T₀ / actualisation des informations à l'instant t / évolution indépendante de l'apprentissage normal.

### 4.1 Exigences principales

| ID | Exigence | Contrat | Statut | Fichiers | Commit | Preuve | Travail restant |
|---|---|---|---|---|---|---|---|
| **L2-5.1** | Moteur `contrôle(course, instantane)` : charge les poids **depuis l'instantané**, appelle `_calculerScoreBrutEtCriteres`, ajoute **λ·E (= 0)** avant normalisation, normalise avec `min_s`/`max_s`/`range_s`/`ratio_norme` de l'instantané | `C-PT:857-867` | **VALIDÉ** | `ia_pronostic_engine.dart` (méthode sœur) | — | tests L2-5.5 → L2-5.15 | Implémenter la chaîne |
| **L2-5.2** | `ia_poids_v3` **jamais écrit** ; l'apprentissage normal **n'est pas gelé** | `C-PT:869`, `C-PF:512-647` | **VALIDÉ** | `ia_memory_service.dart` **lecture seule** | — | L2-5.6, L2-5.7 | Vérifier l'absence de tout écrivain |
| **L2-5.3** | **Garde-fou** : écart entre rejeu et brut conservé **≠ 0 ⇒ ARRÊTER** | `C-PT:866` | **VALIDÉ** | moteur | — | L2-5.15 | La reproductibilité devient une assertion **à chaque calcul** |
| **L2-5.4** | **Triple distinction** : rejeu de T₀ reproduit les valeurs initiales ; actualisation utilise les données factuelles admissibles avec paramètres **figés** | consigne §6 | **VALIDÉ** | moteur | — | L2-5.5 → L2-5.9 | — |

### 4.2 Sous-exigences — les 11 tests du plan

| ID | Exigence | Contrat | Statut | Preuve | Travail restant |
|---|---|---|---|---|---|
| **L2-5.5** | **T1** — créer le pronostic initial, conserver ses paramètres effectifs | `C-PT:876` | **VALIDÉ** | `l2_e5_controle_test.dart` T1a/T1b + `l2_e5_sqlite_reproductibilite_test.dart` Q1/Q2 | — |
| **L2-5.6** | **T2** — déclencher un **apprentissage normal** entre t₀ et t | `C-PT:877` | **VALIDÉ** | `l2_e5_controle_test.dart` T2 + `l2_e5_sqlite_reproductibilite_test.dart` Q3 | — |
| **L2-5.7** | **T3** — le moteur IA initial **poursuit normalement** son apprentissage | `C-PT:878` | **VALIDÉ** | `l2_e5_controle_test.dart` T3 + Q3 (mesure du delta effectif `[MESURÉ]` 8,548994e-3) | — |
| **L2-5.8** | **T4** — le contrôle utilise **exclusivement** les paramètres conservés | `C-PT:879` | **VALIDÉ** | `l2_e5_controle_test.dart` T4 + Q4/Q6 (contre-épreuve discriminante) | — |
| **L2-5.9** | **T5** — le différentiel est **identique** à celui obtenu **sans** modification intermédiaire (non-fuite) | `C-PT:880` | **VALIDÉ** | `l2_e5_controle_test.dart` T5 + Q3/Q6 | — |
| **L2-5.10** | **T6 — Poids** : `ia_poids_v3` / `poidsParDiscipline` modifiés entre t₀ et t ⇒ contrôle **inchangé** | `C-PT:884` | **VALIDÉ** | `l2_e5_controle_test.dart` T6 + Q4/Q6 (`poidsParDiscipline` muté, 4 niveaux mesurés) | — |
| **L2-5.11** | **T7 — Calibration** : `IaCalibrationRegistry` modifiée ⇒ identité de la confiance **reproduite** | `C-PT:885` | **VALIDÉ** | `l2_e5_controle_test.dart` T7 + Q2/Q4 (confiance à 1e-9) | — |
| **L2-5.12** | **T8 — Seuils** : `ia_seuils_v1` modifiés ⇒ libellé **reproduit depuis l'instantané** | `C-PT:886` | **VALIDÉ** | `l2_e5_controle_test.dart` T8 + Q2/Q4 (`libelleRang1`) | — |
| **L2-5.13** | **T9 — `mouvCote` / fenêtre 30 min** : un mouvement **postérieur** à t₀ n'entre **pas** dans le contrôle | `C-PT:887` | **VALIDÉ** | **Volet moteur** : `l2_e5_mouvcote_test.dart` P1/P2 + **ARB-51** `l2_e5_arb51_test.dart` A→I + Q8. **Volet raccordement** : `l2_e5_arb53_coordinateur_test.dart` — groupes K/L/M/N/O et tests nommés `PMU-2`, `PMU-4`, `PMU-6`, `PMU-7` — plus `l2_e5_cloture_restantes_test.dart` groupe ③ (C1/C2/C3), `l2_e5_arb55_raccordement_test.dart`, `l2_e5_arb55_restauration_test.dart`. | — |
| **L2-5.14** | **T10 — `_dernierDiagnosticDiscipline`** : non perturbé de façon observable (`[S5]`) | `C-PT:888` | **VALIDÉ** | `l2_e5_controle_test.dart` T10 | — |
| **L2-5.15** | **T11 — Garde-fou** : altération volontaire d'un paramètre ⇒ le garde-fou **déclenche** | `C-PT:889` | **VALIDÉ** | `l2_e5_controle_test.dart` T11 (falsifiable : intact ⇒ non ; altéré ⇒ oui) | — |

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
| **L2-6.1** | Service de mesure **nouveau et séparé**, hors du moteur IA — **aucun** fichier `ia_*` modifié | `C-PT:898` | **VALIDÉ** | `lib/services/mesure_m1_m2_m3.dart` (434 l., import unique `../models/zt_models.dart`) | à venir | `l2_e6_mesures_test.dart` groupe L2-6.1, 3 tests : le service rend des mesures **sans jamais appeler le moteur**, il est **pur** (deux appels identiques ⇒ résultat identique, ordre indifférent), et `kToleranceIdentite == 1e-12`. `[MESURÉ]` `git status` : **aucun** fichier `ia_*` dans le diff. | — |
| **L2-6.2** | Définitions **exactes** M1/M2/M3 et identité `M3 = M1 + M2` **algébrique** | `C-PT:900-910` | **VALIDÉ** | `mesure_m1_m2_m3.dart` : `m1 = pC − pB`, `m2 = pS − pC`, `m3 = pS − pB`, `sommeM1M2 = m1 + m2` calculée **comme une grandeur à part**, `ecartIdentite = (m3 − sommeM1M2).abs()` | à venir | groupe L2-6.2, 3 tests : T1 (3 + 6 = 9), T1 bis (valeurs non entières), T1 ter (moyenne sur 6 partants, division non exacte). `[MESURÉ]` `ecartIdentite` ≤ 1e-12 dans les trois. | — |
| **L2-6.3** | **λ = 0 ⇒ S = C ⇒ M2 = 0, M3 = M1** | `C-PT:911` | **VALIDÉ** | `mesure_m1_m2_m3.dart` : le service **transporte** λ sans jamais le corriger (`lambdaNul` = `lambda == 0.0`) ; aucun terme d'interaction | à venir | groupe L2-6.3, 3 tests. `[MESURÉ]` avec `kLambdaT0 == 0.0` **relevé dans le moteur** : `m2 == 0.0` et `m3 == m1` **sans aucune tolérance**. **Contre-épreuve** : λ = 1 ⇒ M2 = 15 ≠ 0, ce qui interdit un service qui rendrait toujours 0. | — |
| **L2-6.4** | Le **même** indicateur `P` et les **mêmes** courses pour les trois mesures | consigne §7 | **VALIDÉ** | `mesure_m1_m2_m3.dart` : `typedef IndicateurPerformance`, `_pSeul(P, partants)` est le **seul** point d'appel de `P`, invoqué trois fois avec **le même** `P` ; aucun autre indicateur n'existe dans le fichier | à venir | groupe L2-6.4, 3 tests : les trois P rendus sont confrontés à l'application **hors service** du même indicateur (moyenne, puis maximum — deux indicateurs qui ne se confondent pas : 55,75 vs 71,0) ; un `P` rendant `null` rend les **trois** P nuls, jamais un seul ; NaN et infini sont traités comme une **absence**, jamais comme 0. | — |
| **L2-6.5** | Distinction **variations d'information** vs **variations du champ** des partants | consigne §7, `C-PF:263-297` (Q5) | **VALIDÉ** | `mesure_m1_m2_m3.dart` : `enum CauseVariationM1 { information, champ, aucune }` ; `champIdentique = _setsEgaux(B,C) && _setsEgaux(B,S)` — comparaison sur les **NUMÉROS**, sur les **trois** états ; attribution : `m1 == 0` ⇒ `aucune`, sinon `champIdentique` ⇒ `information`, sinon ⇒ `champ`. **Aucun** terme d'interaction : `m1`, `m2`, `m3` sont trois soustractions indépendantes. | à venir | groupe L2-6.9, 3 tests, dont **T4 bis** (discriminant : même NOMBRE de partants, un numéro remplacé ⇒ le champ a changé) et **T4 ter** (B et C identiques, S différent ⇒ `champ`). | — |

### 5.2 Sous-exigences — les 5 tests du plan

| ID | Exigence | Contrat | Statut | Preuve | Travail restant |
|---|---|---|---|---|---|
| **L2-6.6** | **T1 — Identité** : `M3 = M1 + M2` **exactement**, à **1e-12** | `C-PT:920` | **VALIDÉ** | `test/services/l2_e6_mesures_test.dart` — T1, T1 bis, T1 ter | — |
| **L2-6.7** | **T2 — λ = 0** : `M2 = 0` et `M3 = M1` **exactement** | `C-PT:921` | **VALIDÉ** | idem — T2, T2 bis (contre-épreuve λ ≠ 0), T2 ter (λ transporté tel quel : 0,0 / 0,25 / 1,0 / −2,0) | — |
| **L2-6.8** | **T3 — M1 non nul possible** : champ **inchangé**, données modifiées ⇒ `M1 ≠ 0` | `C-PT:922` | **VALIDÉ** | idem — T3, T3 bis | **Échouerait** avec la définition v1 (`M1 = 0`) ⇒ prouve la correction. `[MESURÉ]` B = (70, 60) ⇒ P(B) = 65 ; C = S = (76, 62) ⇒ P(C) = 69 ⇒ **M1 = 4 ≠ 0**, `champIdentique == true`, `causeM1 == information`. **T3 bis** : champ ET données identiques ⇒ `m1 == 0.0` **exactement** ⇒ le ≠ 0 de T3 vient bien des données. |
| **L2-6.9** | **T4 — M1 ≠ 0 par changement de CHAMP** : retrait d'un partant ; le test vérifie que la cause est bien le **champ**, pas l'information | `C-PT:923` | **VALIDÉ** | idem — T4, T4 bis, T4 ter | Contre-épreuve **discriminante** `[MESURÉ]`, en trois temps : **(a)** retrait d'un partant, données des survivants identiques ⇒ M1 = 5, `causeM1 == champ` ; **(b)** T4 bis : 4 partants des deux côtés mais le n° 4 remplacé par un n° 5 de même score ⇒ `m1 == 0.0` **et** `champIdentique == false` — une comparaison fondée sur le **nombre** de partants aurait dit « identique » et serait **fausse** ; **(c)** T4 ter : B et C de même champ, S avec un partant de plus, et M1 = 4 ≠ 0 ⇒ `causeM1 == champ`. Le test **exécute** en local le verdict qu'un service ne comparant que B et C produirait (`information`) et vérifie qu'il **diffère** du verdict réel : le test est donc **discriminant**, sans qu'aucune ligne de production n'ait été mutée. |
| **L2-6.10** | **T5 — Même indicateur** : les trois mesures partagent `P` (test **structurel**) | `C-PT:924` | **VALIDÉ** | idem — T5, T5 bis, T5 ter | — |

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
| 3 — statut par jeton en gras | **52** lignes de `L2-x.y` dans §2→§5 ; statuts **mesurés** : `VALIDÉ` **52**, `PARTIEL` **0**, `À FAIRE` **0**. Répartition : É2 **18**, É3 **9**, É5 **15**, É6 **10** = **52**. **Existence des preuves vérifiée** : **24** harnais `l2_e*_test.dart` cités, **24** présents dans `test/`, **0** manquant. La contradiction §2 ↔ §6/§13 est levée : les 18 lignes d'É2 ont été réconciliées en **réutilisant** la traçabilité du §13.4 et les commits de création **mesurés** par `git log --diff-filter=A`, sans rejouer aucune exigence |
| 4 — décompte | É2 **18**, É3 **9**, É5 **15**, É6 **10** ⇒ **52**, conforme au tableau §6 |

### Défaut propre trouvé et corrigé à la mise en place `[MESURÉ]`

Les 52 cellules de statut avaient d'abord été rédigées **en texte simple**, alors que la passe 3 exige un **jeton en gras**. La règle était donc **inapplicable mécaniquement** : la passe 3 renvoyait 52 anomalies `statuts trouvés=[]`.

**Ce qui a été corrigé** : le document, **pas la règle** — les 52 cellules sont passées en gras (`**À FAIRE**`). Après correction : **0 anomalie**. La règle de la passe 3 reste inchangée, puisqu'elle est la seule qui rende le décompte mécanique et non déclaratif.


---

## 8. État d'avancement

| Étape | Statut global | Commit | Preuve de clôture |
|---|---|---|---|
| É2 | **VALIDÉ** (18/18) | voir §13 | `+` des harnais É2, §13.4 |
| É3 | **VALIDÉ** (9/9) | `ae0d2d0` et antérieurs | §3.2, registre ARB-49 |
| É5 | **VALIDÉ** (15/15) | `d4e4c3f` | §14.6 — sept PMU exécutées + `l2_e5_cloture_restantes_test.dart` (`+13`) |
| É6 | **VALIDÉ** (10/10) | commit local de clôture É6 | `l2_e6_mesures_test.dart` — `+17`, `No issues found!`, ×3 identique |

> `[MESURÉ]` **LOT 2 : 52 / 52, aucun PARTIEL, aucun À FAIRE.**
> Les statuts « EN COURS » et « À FAIRE » de ce tableau étaient **périmés** :
> ils dataient de l'ouverture du chantier et n'avaient jamais été réconciliés
> avec les §13, §14 et §6. Ce tableau est désormais aligné sur les preuves
> exécutées, pas sur l'historique.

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
| **VALIDÉ — É2** | **18** | L2-2.1 → L2-2.18 — lignes du §2 **réconciliées** dans ce tour : statut `VALIDÉ`, harnais nommé, commit de création `[MESURÉ]` par `git log --diff-filter=A`, mesure reprise du §13.4 |
| **VALIDÉ — É3** | **9** | L2-3.1 → L2-3.9, chacune avec preuve citée au §3.2 et au registre ARB-49 |
| **VALIDÉ — É5** | **15** | L2-5.1 → L2-5.15, chacune avec preuve **exécutée** citée au §14.6 — **L2-5.13 incluse** depuis le groupe ③ de `l2_e5_cloture_restantes_test.dart` |
| **PARTIEL** | **0** | — |
| **VALIDÉ — É6** | **10** | L2-6.1 → L2-6.10, chacune avec preuve **exécutée** citée au §5.1/§5.2 |
| **TOTAL** | **52** | 18 + 9 + 15 + 10 — **AUCUN PARTIEL, AUCUN À FAIRE** |

> **⚠️ RE-STATUT DU §6 (tour des raccordements) — 42 / 52, RÉTABLI PAR MESURE ;
> puis CLOSURE D'É6 → 52 / 52.**
>
> La consigne demandait : « Si une exigence dépend d'un raccordement non
> réalisé, elle doit rester PARTIEL. Ne pas chercher à maintenir
> artificiellement le chiffre 42/52. » L'examen exigence par exigence donne
> `[MESURÉ]` :
>
> | Exigence | Dépend d'un raccordement ? | Statut corrigé |
> |---|---|---|
> | L2-5.1 → L2-5.12 | NON — le moteur de contrôle et son instantané sont démontrés par des preuves exécutées indépendantes du chemin applicatif | **VALIDÉ** (12) |
> | **L2-5.13** | **OUI** — son contrat porte sur l'admissibilité **au niveau du raccordement** (mouvement tardif exclu du pronostic **verrouillé**) ; le verrou est désormais APPLIQUÉ et EXERCÉ | **VALIDÉ** |
> | **L2-5.14** | NON — le diagnostic de discipline est un effet interne du moteur, mesuré par T10 | **VALIDÉ** |
> | **L2-5.15** | NON — le garde-fou est falsifiable et mesuré par T11 | **VALIDÉ** |
>
> **Décompte à l'issue d'É5 : 42 / 52** (18 É2 + 9 É3 + **15** É5, **aucun PARTIEL**),
> restait É6 (10). **Décompte FINAL après É6 : 52 / 52.**
>
> **POURQUOI LE PASSAGE DE 41 → 42 N'EST PAS UNE CORRECTION COSMÉTIQUE.**
>
> Le décompte de 41 était JUSTE au moment où il a été écrit : il comptait
> L2-5.13 en PARTIEL parce que **la qualification temporelle n'avait aucun
> appelant de production** (`[MESURÉ]` : `grep -rn "calculerDisponibiliteT10"
> lib/` hors `lecture_externe_t0.dart` ne rendait aucune ligne) et qu'aucune
> contre-épreuve PMU n'était exécutée.
>
> Les deux conditions qui fondaient ce PARTIEL ont été **levées par des
> mesures**, pas par une réécriture du tableau :
>
> 1. **Les sept contre-épreuves PMU sont désormais EXÉCUTÉES** — §14.6.3, qui
>    était périmé, est corrigé et nomme pour chacune le fichier, le groupe et
>    la ligne.
> 2. **Le raccordement du verrou sur l'état B est exercé de bout en bout** —
>    `l2_e5_cloture_restantes_test.dart`, groupe ③ : acquisition PMU par
>    `DepotPronosticsExternes.conserver` (dépôt réel), qualification CALCULÉE
>    par `RaccordementT10.qualifierCourse`, actualisation B par
>    `PersistanceActualisationT0.enregistrer`, verrou par la clôture de
>    production, puis acquisition TARDIVE. Résultat `[MESURÉ]` :
>    `+13: All tests passed!`, dont C1/C2/C3.
>
> **La preuve discriminante, celle qui interdit de gonfler le chiffre.** Dans
> ③ C1, l'acquisition tardive est CONSERVÉE (`conserve == true`, PMU-4) mais
> son effet est nul : l'empreinte ET le contenu de `c56_pronostic_initial`
> sont **identiques octet pour octet** avant et après, le nombre de lignes
> `c56_actualisation` est **inchangé**, et une actualisation tentée après le
> verrou rend nommément `IssueActualisation.apresVerrou`. Un service qui
> laisserait passer le tardif échouerait sur ces quatre points simultanément.
>
> Décompte antérieur conservé pour l'historique : 41 / 52 (tour `77924e9`),
> 42 / 52 (tour `77924e9` lui-même, avant correction), 27 / 52 (§15),
> **52 / 52 (clôture d'É6)**.

### 6.1 CLOSURE D'É6 — de 42 / 52 à 52 / 52

> `[MESURÉ]` Les dix exigences d'É6 passent de **À FAIRE** à **VALIDÉ** sur la foi
> d'une seule exécution, reproduite trois fois :
>
> ```
> flutter test test/services/l2_e6_mesures_test.dart
> 00:06 +17: All tests passed!     EXIT=0     (×3, identique)
> flutter analyze lib/services/mesure_m1_m2_m3.dart \
>                 test/services/l2_e6_mesures_test.dart
> No issues found!
> ```
>
> | Exigence | Preuve exécutée | Mesure |
> |---|---|---|
> | L2-6.1 | groupe L2-6.1 (3 tests) | service hors moteur, pur, `kToleranceIdentite == 1e-12` |
> | L2-6.2 | T1 / T1 bis / T1 ter | `ecartIdentite ≤ 1e-12` sur valeurs entières, non entières et moyenne à 6 partants |
> | L2-6.3 | T2 / T2 bis / T2 ter | `m2 == 0.0` et `m3 == m1` **sans tolérance** à λ = 0 ; M2 = 15 à λ = 1 |
> | L2-6.4 | T5 / T5 bis / T5 ter | 55,75 (moyenne) ≠ 71,0 (maximum) ; `null` ⇒ trois P nuls ; NaN/infini ⇒ absence |
> | L2-6.5 | T4 / T4 bis / T4 ter | `champ` par retrait, par substitution à effectif constant, et par divergence C/S |
> | L2-6.6 | T1, T1 bis, T1 ter | M3 = M1 + M2 à 1e-12 |
> | L2-6.7 | T2, T2 bis, T2 ter | λ = 0 ⇒ M2 = 0, M3 = M1 |
> | L2-6.8 | T3, T3 bis | M1 = 4 ≠ 0 à champ inchangé ⇒ **l'ancienne définition `M1 = 0` échouerait ici** |
> | L2-6.9 | T4, T4 bis, T4 ter | M1 = 5 par retrait ; discriminant à effectif constant ; verdict du mutant **exécuté** et **différent** |
> | L2-6.10 | T5, T5 bis, T5 ter | un seul point d'appel de `P`, trois fois avec le **même** `P` |
>
> **Ce que la closure n'a PAS fait.** Aucun fichier `ia_*` n'a été créé ni
> modifié (`[MESURÉ]` : le service n'importe que `../models/zt_models.dart`).
> Aucun poids, aucune formule, aucun seuil, aucune tolérance, aucun critère
> n'a été touché. `λ = 0` **provisoire** et `β = 1` **définitif** sont
> inchangés : le service **reçoit** λ, il ne le calcule pas. Les 18 coefficients
> externes restent **non activés**. Aucun skip n'a été ajouté. La calibration
> n'a pas été modifiée.
>
> **Deux corrections de MESURE, pas d'assertion.** Deux défauts du harnais ont
> été corrigés, et chacun a été **mesuré** avant correction :
>
> 1. une assertion arithmétiquement fausse (`54.25` au lieu de `55.75` pour la
>    moyenne de 334,5 sur 6 partants) — la somme est désormais **vérifiée**
>    dans le test pour que le littéral ne soit jamais cru sur parole ;
> 2. un test T4 ter mal construit, où `B == C` rendait `M1 = 0` et où il n'y
>    avait donc **aucune** variation à attribuer : le service rendait `aucune`,
>    à juste titre. Le test a été reconstruit pour produire `M1 = 4 ≠ 0` avec
>    `B == C` en champ mais `S` divergent — la seule attribution correcte étant
>    alors `champ`. **Le service n'a pas été modifié.**
>
Aucune assertion métier n'a été assouplie, aucune tolérance élargie.

#### 6.1.1 — Contrôle de provenance du moteur `ia_pronostic_engine.dart`

> Ce contrôle a été fait **parce qu'un premier contrôle sommaire avait produit
> une affirmation fausse** (« moteur intact depuis le LOT 1 »), démentie par la
> mesure. Il est consigné ici pour que la provenance reste traçable.
>
> | Mesure `[MESURÉ]` | Commande | Résultat |
> |---|---|---|
> | Contrat d'É6 | `git diff --stat d4e4c3f HEAD -- 'lib/**/ia_*'` | **vide** ⇒ É6 n'a touché **aucun** `ia_*` |
> | Ajout de L2-2.1 | `git show --numstat 306b8cf -- …/ia_pronostic_engine.dart` | **+212 / −0** ⇒ **ajout pur**, `analyserCourse` intact |
> | Delta moteur depuis le LOT 1 | `git diff --numstat 67a05a8 HEAD -- …` | **+1046 / −32** |
> | Origine des 32 suppressions | `git show --numstat b659a7c -- …` | **+651 / −32** ⇒ **les 32 suppressions sont exactement celles de `b659a7c` (E5)**, et d'aucun autre commit |
>
> **Nature de ces 32 suppressions** : l'extraction du bloc de calcul de
> `confianceGlobale` dans `_calculerConfiance({required List<double> scoresTries,
> required double calibration})` (l. 1820). La formule est **réécrite à
> l'identique** — `qualiteFavori` 0,40, `dominance` /50 ×40, `cohesionTop3`
> ×0,20, `facteurVariance` `(variance/150).clamp(0.70, 1.05)` — et le seul
> changement de **contrat** est que la calibration est désormais **passée en
> paramètre** au lieu d'être lue sur `IaCalibrationRegistry` : la production
> passe la valeur vivante (comportement inchangé), le contrôle passe la valeur
> **figée à T₀**. C'est précisément l'objet d'É5, pas d'É6.
>
> **Aucune ligne de formule, aucun poids, aucun seuil n'a été modifié.**

`[MESURÉ]` Non-régression des cinq harnais É5, une seule exécution :
`flutter test` sur `l2_e5_controle_test.dart`, `l2_e5_mouvcote_test.dart`,
`l2_e5_extractions_reference_test.dart`, `l2_e5_arb51_test.dart`,
`l2_e5_sqlite_reproductibilite_test.dart` → **`+100: All tests passed!`**
`flutter analyze` sur les fichiers É5 → **`No issues found!`**

### 13.3.1 — Ce qui a changé dans ce décompte, et pourquoi il n'est pas gonflé

Le décompte était figé à **27/52** alors que des preuves existaient déjà. Les
**15 exigences É5** passent à `VALIDÉ` sur preuves **exécutées**, et non sur
présence de code :

| Bloc de preuves | Commit | Fichier | Vert |
|---|---|---|---|
| §1 — deux extractions contre référence indépendante | `9a3baa8` | `l2_e5_extractions_reference_test.dart` | +32 |
| §2 — `mouvCote` : gel en rejeu, actualisation en actualisation | `e6c22c7` | `l2_e5_mouvcote_test.dart` (+ T9 réaligné) | +9 |
| **ARB-51** — admissibilité temporelle de R (A→I) | `300f7c3` | `l2_e5_arb51_test.dart` | +27 |
| Chaîne de contrôle T1→T11 | `b659a7c`/`e6c22c7` | `l2_e5_controle_test.dart` | — |
| **Reproductibilité SQLite + non-contamination** (Q1→Q8) | `4f86d63` | `l2_e5_sqlite_reproductibilite_test.dart` | +8 |

**Aucune exigence de raccordement n'est validée sur la seule présence d'un
service isolé.** L2-5.1 → L2-5.15 portent sur le **moteur de contrôle** et son
instantané, dont l'existence opérationnelle est mesurée par les cinq harnais
ci-dessus. Les **quatre raccordements applicatifs** (§14.4) restent, eux,
**NON RÉALISÉS** et ne sont comptés dans aucune des 15 : ils font l'objet du
§14.6.2 ci-dessous, séparément.

### 13.3.2 — Preuves ARB-51, identifiables séparément

Exigence de traçabilité : les preuves ARB-51 ne doivent pas être noyées dans
celles d'É5.

| Contre-épreuve | Objet | Test | Mesure |
|---|---|---|---|
| **A** | rejeu T₀ inchangé malgré mouvements ultérieurs | `A1`–`A3` | rejeu identique |
| **B** | acquis avant T−10 ⇒ admissible dans la fenêtre de R | `B1`–`B2` | `admissible`, égalité admise |
| **C** | **exactement à T−10** ⇒ admissible | `C1` | `diff >= 0 && diff <= 30` |
| **D** | après T−10 ⇒ exclu du calcul verrouillé | `D1`–`D3` | `exclu` |
| **E** | admissible suivi de hors délai ⇒ **conservation de la référence admissible** | `E1`–`E2` | dernier admissible RETENU |
| **F** | acquisition temporellement indéterminée ⇒ aucune admissibilité artificielle | `F1`–`F5` | `indetermine` (sentinelle an 2000, epoch 0, horodatages incohérents) |
| **G** | calcul tardif ⇒ aucune fuite temporelle | `G1`–`G3` | verdict dépend de `instantReference`, pas de l'horloge |
| **H** | comportement historique de `scoreCritereR` et `estDansFenetre` **intact** | `H1`–`H5` | signatures et sémantique inchangées |
| **I** | acquisition PMU maintenue après verrouillage et après validation d'un pari | `I1`–`I3` | acquisition non interrompue |

**Distinction brute / effective mesurée (H4, B2)** : `IaPoidsAdaptatifs.defaut().mouvCote`
= **0.06** (table BRUTE, Σ = 1.26) ; `IaMemoryService.instance.poids.mouvCote`
après reset = **0.04363636363636364** (table EFFECTIVE, Σ = 1.0). L'instantané
ne capture **que** des poids effectifs : `poidsComplets['mouvCote']` vaut
`0.0436363…`, **jamais** `0.06`. Les calculs de contrôle utilisent donc bien
les poids **effectifs**, comme le contrat l'exige.
`[MESURÉ]` `test/services/l2_e3_externe_test.dart` → **`+43: All tests passed!`**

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

> **⚠️ RÉSERVE FERMÉE (ARB-48, §14.3 ci-dessous).** Le texte qui suivait
> décrivait cette réserve comme **ouverte**. Elle ne l'est plus : la
> contre-épreuve a été **exécutée** sur le **service de production**
> `Restaurateur.restaurer(...)` — voir §14.3, `[MESURÉ] +7`. Le paragraphe
> est conservé **tel qu'il était** pour que l'historique de la réserve reste
> lisible, et non réécrit après coup.

`[NON MESURÉ]` la **restauration d'une sauvegarde v5 réelle** contenant des
contenus `c56_*` **sans champ `format`** n'est pas prouvée sur le chemin de
restauration ; le code la refuse (`kMotifRefusV6VersionAbsente`, refus non
destructif) — c'est **déduit** du code. Voir registre §19.6 et §19.10–19.13.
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

---

# 14. ARB-48 — Clôture des trois points en suspens d'É2

**Autorisation.** Le §1 de la consigne du présent tour demandait de vérifier
trois points avant d'ouvrir É3, et autorisait explicitement à **ne pas
reconstituer** le chiffre « 223 ». Les trois points sont traités ci-dessous,
dans l'ordre, avec leurs mesures.

## 14.1 — Origine du chiffre « 223 » : estimation, pas mesure

`[MESURÉ]` Le nombre **223 ne figure dans aucun document antérieur** au
commit `e34e6b3`. Recherche effectuée sur tout l'historique :
`git log --all -p -- docs/ | grep "223"` ne renvoie que les deux
avertissements que j'ai moi-même rédigés **après** la découverte de l'écart
(`CHECKLIST` §13.7, `REGISTRE` §47.7). Aucun plan, aucune checklist, aucun
registre n'a jamais écrit « 223 » comme objectif.

`[DÉCLARÉ]` **Origine exacte** (confirmée par l'utilisateur, et cohérente avec
la structure du §11) : dans mon rapport précédant ARB-47, j'ai annoncé une
« future passe unique de **176 + 47 nouveaux tests** ». `176 + 47 = 223`.
**C'était une projection, pas un comptage.** Le chiffre a ensuite été repris
dans la consigne ARB-47 sous réserve du nombre réellement mesuré.

`[MESURÉ]` La décomposition du **176**, elle, est vérifiable et
**exacte** — chaque terme recompté par machine au présent tour :

| Terme du §11 | Fichier | Mesure `--reporter json` |
|---|---|---|
| 24 | `l2_e2_migration_v6_test.dart` | **24** |
| 28 | `test/audit/e4c_migration_v4_v5_test.dart` | **28** |
| 7 | `e4_d_conformite_schema_v5_test.dart` | **7** |
| 8 | `test/audit/l2_e2_downgrade_sqflite_test.dart` | **8** |
| 16 | `l2_e2_restauration_v5_test.dart` | **16** |
| 13 | `l2_e2_persistance_t0_test.dart` | **13** |
| 6 | `l2_e2_reproductibilite_champ_test.dart` | **6** |
| 74 | `instantane_t0` (21) + `adaptateur_identite` (27) + `identite_numerique` (26) | **74** |
| **176** | | **176** ✔ |

Les 47 « prévus » n'ont **pas** été produits sous cette forme. À leur place,
É2 a reçu, en cours de route, **53 tests É2 supplémentaires** mesurés
(146 − 93 déjà comptés dans le 176), dont les contre-épreuves `CE4.g–CE4.l`
rendues nécessaires par l'extension de couverture d'ARB-47 §4. **Le chiffre
146 n'est donc pas une perte : c'est un autre découpage que la projection.**

> **Décision.** Le « 223 » est **retiré du statut de référence**. Il n'est ni
> un objectif ni un seuil. La couverture d'É2 est établie par le rattachement
> exigence → preuve (§13.4, 18/18), pas par un compteur. Aucune recherche
> supplémentaire n'est consacrée à ce chiffre.

## 14.2 — Écart `24 → 21` sur `l2_e2_instantane_t0_test.dart` : QUALIFIÉ ET RÉSOLU

`[MESURÉ]` Comparaison des intitulés entre `306b8cf` (24 tests) et l'état
actuel (21 tests). Le commit de retrait est **`419a643`**, dont le message est
« *adaptateur d'identite T0, SHA-256 par crypto, **3e convention supprimée*** ».

**Les trois tests concernés** (le groupe `L2-2.6` comptait 6 entrées — 1
`group` + 5 `test` — et a été remplacé par 1 `group` + 2 `test`) :

| Test retiré en `419a643` | Contrat qu'il démontrait | Où il est couvert aujourd'hui |
|---|---|---|
| `L2-2.6.i` — cas nominal : identique à `cleCourseMouvements` | la convention d'identité du modèle égale celle du moteur | **C1** + **C2** (`adaptateur_identite_test.dart`) |
| `L2-2.6.j` — plusieurs réunions/courses, même convention | **DISTINCTIVITÉ** : deux courses différentes ⇒ deux clés différentes | **⚠️ NON COUVERT → RÉTABLI (C5, ci-dessous)** |
| `L2-2.6.k` — ancre inexploitable : clé vide, aucune invention | refus, jamais « R1 » par défaut | **B2** (`'C3','R2','R2C','r2c3',…`) + **D4** |
| `L2-2.6.l` — date absente ou mal formée | refus avec motif distinct | **D2** (`kRefusDateAbsente`) + **D3** (`kRefusDateFormatInvalide` / `kRefusDateNonCalendaire`) |
| `L2-2.6.m` — ancre avec espaces : trimée comme en production | trim périphérique `'  R5C12  '` | **A5** (date) + **B1** (`numerosDepuisAnchor('  R5C12  ')`) |

**Qualification : modification de contrat explicitement autorisée, à une
exception près.** La suppression de la 3ᵉ convention d'identité propre au
modèle est le **fait même** qu'ARB-46 a entériné (l'identité est déléguée à
l'adaptateur unique). Quatre des cinq contrats ont été **déplacés** vers
l'adaptateur et restent mesurés. Aucune preuve n'a été **perdue** sur ces
quatre.

**Une preuve manquait réellement : la distinctivité.** `C1–C4` ne comparent
que des identités qui doivent être **égales**, ou les deux clés d'une **même**
course (identité vs technique). Rien ne mesurait que deux courses
**différentes** produisent deux identités **différentes** — c'est-à-dire
qu'aucune projection ne peut faire collisionner deux courses réelles. C'est un
défaut d'intégrité potentiel pour la référence T₀, et c'est exactement pourquoi
cette preuve est **rétablie**.

`[MESURÉ]` **C5** ajouté à `l2_e2_adaptateur_identite_test.dart` : trois
courses distinctes (`R1C1`/`01012026`, `R5C12`/`31122026`, `R12C7`/`05062026`)
⇒ trois identités distinctes **et** trois clés techniques distinctes, avec
recalcul indépendant par `cleCourseIdentite()`, plus une contre-épreuve
montrant que changer **un seul** des trois numéros (réunion, course, date)
change l'identité. `+28: All tests passed!` (27 → **28**).

> **Conformité à la consigne.** `scoreNormaliseClampe` **n'a pas été
> réintroduit**. Le compteur du fichier passe de 21 à 22, et non à 24 : c'est
> la **garantie** qui a été rétablie, pas le nombre.

## 14.3 — Réserve ARB-46 : CONTRE-ÉPREUVE EXÉCUTÉE

`[MESURÉ]` Nouveau fichier `test/data/connaissances/l2_e2_restauration_v5_chemin_complet_test.dart`,
**`+7: All tests passed!`**, `dart analyze` : *No issues found!*

Il exerce le **service de production** `Restaurateur.restaurer(...)` — et non
le dépôt seul, qui était déjà couvert par le groupe C de
`l2_e2_restauration_v5_test.dart`. Le conteneur est un vrai conteneur de
sauvegarde `structure` (blocs `sqlite_complet` + `prefs_complet` +
`fichiers_permanents`), dont le bloc SQLite porte une **vraie base v5** avec
des contenus `c56_*` **sans champ `format`**.

| Test | Ce qui est prouvé `[MESURÉ]` |
|---|---|
| **R1** | le refus **atteint l'appelant** et **nomme la cause** (pas d'avalement) |
| **R2** | politique **non destructive** : la base locale est intacte |
| **R3** | **aucune version inventée** : le contenu relu est `'{"id":"pi_001","bruts":[]}'`, pas un contenu « réparé » |
| **R4** | ELO local exact `1448.322864781434` **préservé**, `integrity_check='ok'` |
| **R5** | le **fichier de sauvegarde est inchangé octet par octet** |
| **R6** | contrat `IssueIntegrite` sur **les cinq branches** — dont `refusAvantEcriture`, **découvert par mesure** alors que mes deux hypothèses initiales l'ignoraient |
| **R7** | **contre-épreuve** : même conteneur **+ `format`** ⇒ `reussie == true`, `elo_ratings` peuplé, `user_version >= 6` |
| **R8** | deux refus successifs **équivalents** (normalisation des chiffres) et **aucun `_bak` résiduel** |

**La politique de refus non destructif n'a pas été modifiée** : aucun fichier
de production n'a été touché pour ce test. **Réserve fermée avant la clôture
du LOT 2**, comme exigé.

## 14.4 — `CycleT0` : raccordement **NON APPLICATIF** — déclaré tel quel

`[MESURÉ]` `grep -rn "CycleT0" lib/` **hors** `lib/services/cycle_t0.dart` :
**aucune occurrence**. Aucun écran, aucun service, aucun `main.dart` ne
construit ni n'appelle `CycleT0`.

| Question | Réponse mesurée |
|---|---|
| Existe-t-il un cycle **exercé par les tests** ? | **OUI** — `l2_e2_cycle_applicatif_test.dart`, C1–C9, `+9` |
| Existe-t-il un cycle **déclenché par l'application** ? | **NON** — aucun appelant de production |
| Le raccordement applicatif est-il réalisé ? | **NON**, et il n'est **pas** revendiqué |

**Ce que cela signifie contractuellement.** `CycleT0` est une **unité de
service disponible et testée**, pas un mécanisme actif. Sa mise en service
relève d'une étape d'intégration qui n'est **pas** engagée. La présente
checklist **ne compte donc aucun item d'intégration applicative** au titre de
`CycleT0`. Le point est écrit noir sur blanc pour qu'aucune lecture ultérieure
ne puisse le présenter comme raccordé.

## 14.5 — Précision fonctionnelle PMU : le verrouillage à T−10 porte sur le **pronostic**, pas sur l'**acquisition**

**Règle inscrite aux documents contractuels** (consigne confirmée).

1. Le verrouillage à **T−10** porte sur le **pronostic IA + PMU**. Il ne porte
   **pas** sur l'**acquisition** des informations PMU.
2. L'**égalité à T−10** est **admise**.
3. La **validation ou l'enregistrement d'un pari n'interrompt jamais**
   l'acquisition des informations PMU.
4. Le pronostic IA + PMU **continue d'évoluer jusqu'à T−10**, **même si un pari
   est déjà enregistré**.
5. **Après T−10**, la réception PMU **continue** selon les mécanismes
   existants.
6. Les informations reçues **après T−10** **ne modifient jamais** le pronostic
   verrouillé.
7. **Aucun pari déjà enregistré n'est modifié automatiquement.**
8. Les données **post-verrouillage restent exploitables** pour analyses,
   statistiques et études ultérieures.
9. La récupération des **arrivées et résultats officiels reste intégralement
   opérationnelle**.

**Contre-épreuves à prévoir** (inscrites ici, à exécuter aux étapes
concernées du chantier 56 — **aucune n'est réalisée à ce tour**) :

| # | Contre-épreuve | Étape |
|---|---|---|
| PMU-1 | pari enregistré ⇒ l'acquisition PMU **continue** | É3 |
| PMU-2 | pronostic **évolue** après enregistrement d'un pari, avant T−10 | É3 |
| PMU-3 | donnée PMU reçue **après T−10** ⇒ pronostic verrouillé **inchangé** | É3/É5 |
| PMU-4 | donnée post-T−10 **conservée** et exploitable (non détruite) | É3 |
| PMU-5 | pari enregistré **non modifié** par une donnée tardive | É5 |
| PMU-6 | **arrivées/résultats** officiels toujours récupérés | É5 |
| PMU-7 | **égalité exacte T−10** : acquisition admise, verrou non franchi avant | É3 |

## 14.6 — Ce que ce tour **n'a pas** fait

- Aucune réouverture d'É2 sur un défaut non démontré : le seul défaut réel
  (`L2-2.6.j`) est corrigé, pas É2 rouvert.
- `scoreNormaliseClampe` **non réintroduit**.
- Aucun des 19 critères, formules, poids (Σ = 1,26), seuils, gradient, TOP3,
  ELO, calibration, mémoire IA, `_maxPronostics = 600`,
  `_maxPronosticsAge = 90`, purge, R21, B1-T12, `estExploitable`,
  `kPurgeE1CActivee = false` : **inchangés**. β = 1, λ = 0. Les 18
  coefficients externes restent **non démontrés et non activés**.
- Aucun push. Branche `main` unique. LOT 3 non engagé.

### 14.6.1 — Preuves É5, exigence par exigence (preuves EXÉCUTÉES)

| ID | Test(s) qui la démontrent | Ce qui est mesuré, pas seulement affirmé |
|---|---|---|
| **L2-5.1** | `T1a`, `T1b`, `Q1`, `Q2` | les poids viennent de l'instantané ; λ·E = 0 ; normalisation avec `min_s`/`max_s`/`range_s`/`ratio_norme` **figés** |
| **L2-5.2** | `Q5`, `Q7`, `T9b` (É2) | recensement statique : **un seul** écrivain de `ia_poids_v3` (`ia_memory_service.dart:3228`, dans `_save()`) ; le contrôle n'écrit rien, ni en rejeu ni en actualisation |
| **L2-5.3** | `T11` | garde-fou **falsifiable** : intact ⇒ ne déclenche pas ; altéré ⇒ déclenche. `ecartRejeuBruts < 1e-9` sur un rejeu issu du disque (`Q2`) |
| **L2-5.4** | `T5`, `T9`, `Q3`, `Q6`, `Q8` | rejeu = valeurs initiales ; actualisation = données factuelles admissibles, paramètres figés ; apprentissage indépendant |
| **L2-5.5** | `T1a`, `T1b`, `Q1`, `Q2` | paramètres effectifs égaux à ceux réellement consommés par la production (`equals` sur les 19 clés) |
| **L2-5.6** | `T2`, `Q3` | apprentissage déclenché par `enregistrerResultat`, point d'entrée de **production** |
| **L2-5.7** | `T3`, `Q3` | `[MESURÉ]` delta effectif « forme » = **8,54899403141643e-3** après 12 courses ; `poidsParDiscipline` créée par l'apprentissage lui-même |
| **L2-5.8** | `T4`, `Q4`, `Q6` | contre-épreuve **discriminante** : les poids COURANTS produisent un résultat **différent** de celui des FIGÉS |
| **L2-5.9** | `T5`, `Q3`, `Q6` | non-fuite : rejeu identique malgré apprentissage (`Q3`) et malgré mutation réelle du disque (`Q6`) |
| **L2-5.10** | `T6`, `Q4`, `Q6` | `poidsParDiscipline` mutée au niveau **exact** `[trot_attele]['forme']` ; 4 niveaux mesurés séparément (global / discipline / effectif / figé) |
| **L2-5.11** | `T7`, `Q2`, `Q4` | confiance reproduite à 1e-9 depuis la calibration **figée** |
| **L2-5.12** | `T8`, `Q2`, `Q4` | `libelleRang1` identique malgré modification de `ia_seuils_v1` |
| **L2-5.13** | `P1`–`P3`, `P2.1`, **ARB-51** `A`→`I`, `Q8` | gel en rejeu / actualisation bornée à T−10 et à la fenêtre de R ; admissibilité **déclarée séparément** |
| **L2-5.14** | `T10` | `_dernierDiagnosticDiscipline` non perturbé de façon observable |
| **L2-5.15** | `T11` | garde-fou falsifiable, dans les deux sens |

**Aucun `skip`, aucune assertion affaiblie, aucun attendu adapté.** Les sept
erreurs de harnais commises et corrigées pendant ce tour sont **conservées
dans le fichier de test** lui-même, avec leur mesure :

1. comparaison de `Set` par **identité** (`Set` n'override pas `==`) ⇒ `Infinity` fictif ;
2. mutateur `appliquerPoidsPourTest` **inventé** ⇒ inexistant ;
3. pollution du singleton entre tests (`setMockInitialValues` ne vide pas la RAM) ⇒ corrigée par `recharger()` + **préalable asserté** ;
4. mutation d'un champ **global** sans effet sur le poids **effectif** d'une discipline ⇒ mutation portée sur `poidsParDiscipline` ;
5. `num` affecté à `double` ;
6. `await` sur une méthode rendant `void` (`chargerMouvementsDepuisMapIsolate`) ;
7. horodatages sérialisés en **ISO8601** alors que le désérialiseur attend des **epoch millisecondes** ⇒ entrée silencieusement ignorée par le `try` du service, détectée par le préalable `scoreCritereR != null`.

### 14.6.2 — Les quatre raccordements applicatifs : état **NON RÉALISÉ**

Contrairement aux 15 exigences ci-dessus, ces quatre points **ne sont pas**
démontrés et ne sont comptés dans **aucun** statut validé. Ils restent à faire :

| Raccordement | État | Ce qui manque |
|---|---|---|
| `CycleT0` sur un vrai chemin de production | **À FAIRE** | `CycleT0` a été **exercé** (Q1–Q6), mais **aucun appelant de production** ne l'invoque encore. Un service isolé n'est pas un raccordement. |
| `calculerDisponibiliteT10` sur le mécanisme de qualification | **À FAIRE** | la fonction existe (`lecture_externe_t0.dart:145`) ; son branchement sur la qualification n'est pas fait |
| Acquisition PMU indépendante de la validation des paris | **À FAIRE** | doctrine §48.5 établie ; le découplage effectif n'est pas démontré |
| Verrouillage effectif IA + PMU à T−10 | **À FAIRE** | le verrou existe côté contrôle ; son application conjointe IA+PMU reste à brancher |

Les **six appelants historiques** ne sont pas modifiés. Aucun écran LOT 3
n'est touché.

### 14.6.3 — Contre-épreuves PMU (`PMU-1` → `PMU-7`) : **LES SEPT SONT EXÉCUTÉES**

> **⚠️ CETTE SECTION ÉTAIT PÉRIMÉE. ELLE EST CORRIGÉE ICI, SANS
> ARRONDISSEMENT.** Elle affirmait « AUCUNE EXÉCUTÉE ». La mesure dit le
> contraire : les sept contre-épreuves sont **exercées par des tests
> exécutés**, et elles le sont depuis le tour des raccordements.

| # | Contre-épreuve | Où elle est EXÉCUTÉE | Résultat mesuré |
|---|---|---|---|
| **PMU-1** | pari enregistré ⇒ l'acquisition PMU **continue** | `l2_e5_arb53_coordinateur_test.dart`, groupe **M** (« L'ACQUISITION CONTINUE APRÈS VALIDATION D'UN PARI », l. 1535) | `[MESURÉ]` vert |
| **PMU-2** | pronostic **évolue** après enregistrement d'un pari, avant T−10 | même fichier, groupe **O** (l. 1733) + test nommé `PMU-2` (l. 1797) | `[MESURÉ]` vert |
| **PMU-3** | donnée PMU reçue **après T−10** ⇒ pronostic verrouillé **inchangé** | même fichier, groupe **K** (l. 1376) + `l2_e5_cloture_restantes_test.dart` ③ **C1** (acquisition tardive, empreinte et contenu identiques octet pour octet) | `[MESURÉ]` vert |
| **PMU-4** | donnée post-T−10 **conservée** et exploitable (non détruite) | même fichier, groupe **L** (l. 1436) + test nommé `PMU-4` (l. 1844) + `l2_e5_cloture_restantes_test.dart` ③ **C1** (`tardif.conserve == true`, deux acquisitions relues) | `[MESURÉ]` vert |
| **PMU-5** | pari enregistré **non modifié** par une donnée tardive | même fichier, groupe **N** (l. 1612) | `[MESURÉ]` vert |
| **PMU-6** | **arrivées/résultats** officiels toujours récupérés | même fichier, test nommé `PMU-6` (l. 1877) | `[MESURÉ]` vert |
| **PMU-7** | **égalité exacte T−10** : acquisition admise, verrou non franchi avant | même fichier, test nommé `PMU-7` (l. 1901) + `l2_e5_cloture_restantes_test.dart` ③ **C2** (à T−10 exactement, l'égalité est ADMISE ; une minute après, `apresVerrou`) | `[MESURÉ]` vert |

Élément de clarification déjà acquis (§14.5), et il n'a pas changé : le
verrouillage porte sur le **pronostic**, jamais sur l'**acquisition**, et la
faculté de parier reste indépendante du verrouillage du pronostic. C'est
d'ailleurs ce que `l2_e5_cloture_restantes_test.dart` ③ **C3** mesure : après
le verrou, trois acquisitions successives d'auteurs distincts restent
conservées, et le verrou ne bouge pas.

---

## 15. ARB-50 — Isolation asynchrone inter-tests (R21) : démonstration, correction, validation

**Statut** : clos. Le décompte reste **27 / 52** — ARB-50 corrige un harnais,
il ne valide **aucune** exigence nouvelle. Détail complet : registre
`docs/REGISTRE_ARBITRAGES_CHANTIER56.md` §50.

### 15.1 — Ce qui est établi `[MESURÉ]`

| Élément | Résultat |
|---|---|
| **W.6** — hypothèse de l'état intermédiaire | **NON CONFIRMÉE** (aucun champ modifié, ni après 80 tours ni après `attendreTachesEnVol()`) ⇒ **test NON modifié**, instabilité consignée comme **non résolue et non causale** |
| **Attribution ARB-49 §49.11** (échec = W.6) | **INFIRMÉE** : suite A montre W.6 **VERT** (`16:21 +5475`) et l'échec sur `r21_section4…:246` |
| Objet compté par l'assertion fautive | `_sentAlertIds.length`, où `_sentAlertIds` est un **`Set<String>`** ⇒ `Actual: <2>` = **deux identifiants DISTINCTS**, jamais un doublon |
| Identifiants identifiés | `elo::ALPHA\|…::R1C1` (**origine A-1**, génération antérieure) et `elo::BETA\|…::R1C2` (**origine A-2**, génération courante) |
| Cause racine | `reinitialiserHistoriquePourTest()` **n'incrémente pas `_generationEtat`** (conforme à son contrat) ⇒ la garde « continuation obsolète » d'ARB-45 §2/§3 ne s'applique pas |
| Reproduction | **déterministe, sans charge CPU** (barrières `Completer`) — `Expected: <1> Actual: <2>` reproduit à volonté |
| **Défaut secondaire découvert** | la continuation de N **consommait** l'identifiant dans l'état neuf ⇒ **perte silencieuse d'une notification légitime** de N+1 (traité par CP-6) |

### 15.2 — Correction (harnais uniquement)

| Fichier | Modification |
|---|---|
| `test/audit/r21_section4_atomicite_dedup_test.dart` | `setUp` : **+1 ligne** `await AlertService.instance.recharger();` (chemin de **production** ARB-45 §2/§3). Second `setUp` vérifiant `nbSentIdsPourTest == 0` et `nbReservationsPourDiag == 0`. `tearDown` **ajouté** : libère les barrières puis neutralise. Helper `_canalEmission()` + registre. **Aucune assertion modifiée.** |
| `test/audit/arb50_contamination_r21_test.dart` | **créé** : CP-4 (6 étapes après correction), CP-5 (chaîne retenue brisée par le `tearDown`), CP-6 (presque-collision, aucune notification volée), CP-7 (témoin déduplication) |

**Aucune ligne de production touchée.** `_generationEtat`,
`reinitialiserHistoriquePourTest()`, `_addAlert`, `recharger()` : **inchangés**.
Aucun délai arbitraire, aucun retry, aucun skip, aucune assertion affaiblie.

### 15.3 — La contre-épreuve est DISCRIMINANTE (exécuté, pas argumenté)

| Expérience | Résultat `[MESURÉ]` |
|---|---|
| Contre-épreuve nominale (correction en place) | **`+4`** |
| **A** — `recharger()` retiré du `setUp` | **`+2 -2`** : CP-4 et CP-6 échouent avec `Actual: ['elo::ALPHA\|…::R1C1']` ⇒ **défaut reproduit** |
| **B** — libération des barrières retirée | **`+1 -3`** : trois `TimeoutException` ⇒ **le blocage qu'ARB-50 §3 interdit** |
| **A'** — idem sur le harnais r21 réel | **`+12`** ⇒ chemin nominal déjà propre |
| **B'** — idem sur le harnais r21 réel | **`+12`** ⇒ idem |

Les assertions **copiées** par erreur dans A et B ont été annulées (`md5sum`
identiques avant/après).

### 15.4 — Validation `[MESURÉ]`

Config : Flutter **3.35.4** / Dart **3.9.2**, **4 cœurs**, concurrence
**`-j 2` fixée**, SHA de départ **`fb9ac20`**.

| Périmètre | Résultat |
|---|---|
| `r21_section4_atomicite_dedup_test.dart` | **`+12`** |
| `arb50_contamination_r21_test.dart` | **`+4`** |
| ARB-45 (`r21_arb45_continuations_asynchrones_test.dart`) | **`+16`** |
| B1-T12 (16 fichiers, dont W7) | **`+411`** |
| Z63 (21 tests) | **`+21`** |
| W7 sous graine `77314429` | **`+11`** ⇒ **stabilisé, non rouvert** |
| É2 (13 fichiers) | **`+194`** |
| É3 | **`+43`** |
| **Suite intégrale A** (`flutter test -j 2`, ordre normal) | **`+5481 ~1: All tests passed`**, **`EXIT=0`**, 16 min 34 s — **zéro échec** |

**Cohérence arithmétique de la suite A** : `5476` (comptage ARB-49)
`+ 1` (l'échec R21, désormais vert) `+ 4` (CP-4 → CP-7) = **`5481`**. Le `~1`
reste le skip préexistant de `a26_coexistence_bareme_test.dart`.

### 15.5 — Ce qui n'est PAS revendiqué

- W.6 **n'est pas résolu** : instable en suite intégrale, cause non établie,
  **non modifié**.
- R21 **n'est pas déclaré seule cause** d'un futur échec : son défaut est
  démontré et corrigé, l'attribution de l'échec de la suite A précédente à W.6
  est infirmée, rien de plus.
- Le `tearDown` **n'est pas nécessaire au chemin nominal** (A' et B' le
  montrent) : il couvre le **chemin d'échec**, où l'isolation est précisément
  ce dont on a besoin.

### 15.6 — Les 4 raccordements non réalisés (rappel, toujours ouverts)

1. `CycleT0` au chemin de production — **NON APPLICATIF** (§14.4)
2. `calculerDisponibiliteT10` au mécanisme de conservation/exploitation
3. Acquisition PMU **indépendante** de la validation des paris (§14.5)
4. Verrouillage effectif du **pronostic** à T−10 (distinct de l'acquisition)

