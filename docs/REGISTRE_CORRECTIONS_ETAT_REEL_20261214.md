# REGISTRE DE SUIVI DES CORRECTIONS — ÉTAT RÉEL

**Dernière mise à jour** : 14 décembre 2026
**Commit courant** : `9a97ac7` (RM-05)
**Branche** : `main` (unique)
**Suite globale de référence** : `50cff50` — `EXIT=0`, `+6254 ~1`, **0 échec**,
journal 14 035 640 octets, 142 196 lignes, SHA-256
`6e718f9107e8f8acf9ebeb4c231654ec12eacb4437e3cbe396a83bff9e086cef`.

Légende : ✅ terminé et vérifié · 🔄 en cours · ⬜ préparé/autorisé non commencé
· ⛔ bloqué (raison indiquée)

---

## A. Corrections livrées et vérifiées

| # | Objet | Commit | Preuve |
|---|---|---|---|
| ✅ RM-02 | Filtre hippodromes : `CROISE LAROCHE`, `LE CROISE`, `CAEN` retirés de la liste noire (80 courses récupérées) | `d9a0c24` | 4/4 tests par chemin de production ; 2 échecs sur code ancien |
| ✅ PC-21 | Conservation des cotes T0 (`CoteT0` + `instantT0`) | — | CT-01…CT-09 : 9/9 |
| ✅ PC-19 (mesure) | Règle temporelle stricte Q2/Q2bis/Q3/Q4/Q6/Q7 | — | 34/34 tests |
| ✅ PC-11 (mesure) | Multiplicateurs neutres 1,0 ; scénarios 1,40/1,30/0,00 ; TOP3 corrigé | — | vérifié |
| ✅ **RM-05** | **Admissibilité temporelle des cotes PMU** | **`9a97ac7`** | **18/18 ciblés + 5/5 non-régression 56 + 408 non-régression étendue** |

---

## B. Travaux en cours

### 🔄 RM-05-suite — admissibilité sur T0 / actualisations / T−10

**État** : la chaîne est vérifiée, la frontière acquisition/relecture est établie.

Faits mesurés :

- `cotesT0` (`ia_pronostic_engine.dart:678`) conserve `p.cote`, donc la cote
  **admise** — pas de second chemin ;
- trois constructions de `ZtPartant` : acquisition (contrôlée), `fromJson`
  (relecture, non contrôlée **volontairement**), `bet_bottom_sheet` (cote vide) ;
- `_scoreCote` ne reçoit que `p.cote` ; `coteDecimale` ne lit que ce champ.

**Reste à faire** : aucune correction identifiée. Un contrôle rétroactif serait
une violation de §4. **Point à documenter comme décision, pas comme dette.**

---

## C. Corrections restantes — état réel

### ⬜ PC-19 — raccordement des 8 consommateurs restants

Autorisation complète obtenue. Mesuré : **1 seul consommateur** raccordé
(`StatistiquesComparativesPanel` → `IaTabStats` → `ia_performance_screen.dart:1012`) ;
les 8 autres lisent leurs propres sources. Service complet et prouvé (34/34).

**[MISE À JOUR 15/12/2026 — `d1e809b`] CETTE LIGNE ÉTAIT FAUSSE, MESURE À
L'APPUI.** Le raccordement est bien plus avancé que ce qui était écrit :

| Consommateur | Reçoit la cohorte `3 × 4` ? | Preuve |
|---|---|---|
| `simulation_screen.dart` | oui — panneau matrice monté | `_buildMatricePc19()` l. 674, `PanneauMatriceTroisModes` l. 1260 |
| `ia_tab_backtesting.dart` | oui — via `BacktestingResult.matriceTroisModes` | `backtesting_service.dart:608-648`, montage l. 3241 |
| `ia_tab_audit.dart` | oui | `PanneauMatriceAutonome()` l. 274 |
| `ia_tab_conseils.dart` | oui | l. 33 |
| `ia_tab_correlations.dart` | oui | l. 337 |
| `ia_tab_stats.dart` | oui | l. 97 |
| `roi_value_screen.dart` | oui (2 emplacements) | l. 543 et l. 891 |
| `panneau_inference_pc11.dart` | oui | `lireCohorteTroisModes` l. 68 |

Soit **7 consommateurs sur 8** recevant déjà la source unique, et non 1.
`[MESURÉ]` par `grep -rn "PanneauMatriceAutonome\|CohorteTroisModes" lib`.

Les quatre onglets qui ne la montent pas (`ia_tab_criteres_morts`,
`ia_tab_discipline`, `ia_tab_methodologie`, `ia_tab_verification_gains`) ne sont
pas des outils statistiques : le premier mesure des critères, le deuxième une
discipline, le troisième documente les poids, le quatrième liste des paris
Placé. Y monter la matrice ne servirait aucune de leurs questions — la consigne
demande une exploitation « dans tous les outils **pertinents** », pas dans tous
les écrans.

**Preuve que les 3 modes ET les 4 références sont effectivement exploités** :
`panneau_matrice_trois_modes.dart` itère `ModePronostic.values` (l. 81, 122-137)
× `ReferenceTemporelle.values` (l. 111, 137) et rend **12 cases**, chacune avec
sa valeur ou son MOTIF (`kMotifModeNonApplicable`, `kMotifResultatRequis`,
« pas de donnée ≠ 0 payé » l. 150-171). Ce n'est pas une agrégation partielle :
c'est la matrice complète.

**Reste résiduel PC-19 : aucun raccordement identifié.** Clôture proposée sous
réserve de la validation globale finale.

### ⬜ PC-11 — Laboratoire IA

Manquent : protocole §13, **intervalles de confiance**, mesure du
**surapprentissage**, comparaisons multiples, évaluations hors périodes de
sélection, comparaison ancien apprentissage vs V6. Aucune occurrence de
« intervalle » / « bootstrap » / « surapprentissage » dans le code.

**[MISE À JOUR 15/12/2026 — commits `cff9fdd` + `8ccbc3e`] CETTE LIGNE ÉTAIT
PÉRIMÉE.** Inventaire mesuré de ce qui existe réellement :

| Obligation PC-11 | Fichier | Raccordée à l'écran ? |
|---|---|---|
| Intervalles de confiance (bootstrap, graine fixe 20261214, 2 000 rééchantillonnages) | `outils_statistiques_pc11.dart:80-193` | **oui** — `panneau_inference_pc11.dart` §① |
| Comparaisons appariées (mêmes courses) | `:195-296` | **oui** — §② |
| Contrôle de surapprentissage | `:303-411` | **non avant `8ccbc3e`**, **oui depuis** — §③ |
| Comparaisons multiples / Bonferroni (α corrigé, unité vérifiée) | `:433-524` | **oui** — §④ |
| Multiplicateurs neutres 1,00 ; scénarios 1,40 / 1,30 / 0,00 | `:544-551` | préservés, affichés §pied |
| Trois modes × quatre références | `matrice_trois_modes_quatre_references.dart` | oui (voir PC-19) |
| V6 expérimental (maximum de vraisemblance) | `panneau_v6_experimental.dart` (211 l., `cff9fdd`) | **oui** — `simulation_screen.dart:693` |

**Le seul raccordement réellement manquant était le ③**, et sa cause n'était
pas un calcul absent mais un DÉCOUPAGE absent : `controlerSurapprentissage`
exige deux séries distinctes et n'était jamais appelé. Créé
`decoupage_selection_pc11.dart` (pur, déterministe) :

- la rupture est la **médiane des JOURNÉES distinctes**, pas des lignes — une
  journée très fournie ne peut pas déplacer la frontière ;
- la sélection ne contient **que** des dates strictement antérieures : aucune
  observation du jour de rupture n'y entre (pas de fuite) ;
- un découpage impossible est **refusé avec son motif** (`une_seule_date`,
  `effectif_insuffisant`, `date_illisible`, `aucune_observation`) — aucun
  découpage de secours n'est tenté ;
- `dateDepuisCleIdentite` lit la date dans **tout** segment de la clé
  (`R1C1_15032026`, `R2C3_01012026_1735000`, `R1C1_15032026_ia`) et refuse les
  dates calendaires inexistantes (31/02, 29/02 non bissextile).

`[MESURÉ]` `test/pc11_decoupage_selection_test.dart` → **5/5** ;
`pc11_inference_raccordee + pc19_matrice + arb573 + c3_garde` → **+62, 0 échec**.

**Confirmations scientifiques restant hors de portée** (à conserver pour Fable
5.2, elles exigent des données ou une expertise supérieure) : supériorité
éventuelle de V6 sur l'ancien apprentissage, et révision des seuils de
l'étape E. **Aucune activation de V6 ni de nouveau seuil n'est faite ici.**

### ⬜ Plan mathématique A→F

| Étape | Contenu | État |
|---|---|---|
| A | Fiabilisation données/verdicts : cotes inadmissibles ✅ (RM-05), places payées, non-partants, résultats indéterminés, rangs inexistants, données manquantes, paris indisponibles | 🔄 A partiel |
| B | Amélioration des 19 critères (V-M3, ELO centré, divergence, vitesse/discipline, record, poids porté, mouvement de cote, moyennes pondérées, normalisation, saturation, redondances) | ⬜ |
| C | ARB-A11 probabilités calibrées (softmax **β = 0,0620**, distinct du **β = 1** du chantier 56) préparé en isolation | ⬜ |
| D | V6 par maximum de vraisemblance — **ne pas conclure à sa supériorité sur la seule log-loss** | ⬜ |
| E | Révision des seuils (objectifs atteignables, pas de compensation artificielle) | ⬜ |
| F | Préservation des connaissances : date de rupture, sauvegarde, version identifiable du modèle, procédure de retour, **un seul moteur d'apprentissage en production** | ⬜ |

### ⬜ ARB-57.1 (option C) — verdict Placé réglementaire prospectif

Indéterminé si données insuffisantes, **sans toucher aux équations de poids/seuils**.

### ⬜ ARB-57.2 — régularisation manuelle ticket par ticket

Preuve officielle, ancien/nouveau verdict et gain, confirmation explicite,
journalisation, restauration possible, B1-T12 préservé, **aucune régularisation
automatique globale**.

### ⬜ ARB-57.3 — Couplé en petit champ sur la véritable offre PMU

Extension **additive** de `ZtCourse` / `zt_models.dart` autorisée
(compatibilité constructeurs, données historiques, sérialisation, sauvegardes,
consommateurs ; information inconnue non interprétée arbitrairement ; **ne
concerne pas les formules historiques**).

### ⬜ Fiches PC restantes

PC-08 (fourchettes Tiercé/Quarté/Quinté, « facteur cote » sans source, outils
d'audit des gains), PC-09, PC-13, PC-15 (22 anomalies BLOC 2), PC-16, PC-12
(documentation), contrôles résiduels PC-21, contrôles PC-10, cohérence
verdicts/gains/remboursements/mises.

### ⬜ É10 / É11 / É12

É10 renforcée (LOTS 1/2/3), É11 (performances/stockage/ressources),
É12 (clôture technique).

### ⛔ Sauvegarde chiffrée de la clé Android

**Bloqué** : aucune clé publique OpenPGP/RSA fournie. Procédure de génération
locale de paire de clés à préparer pour l'utilisateur — **ne pas** générer de
clé privée sur le serveur, **ne pas** remplacer la clé existante. La clé Android
reste préservée (2 794 o, droits 600, ignorée par Git, absente de l'historique).

---

## D. Anomalies découvertes pendant RM-05, inscrites au registre

| # | Anomalie | Traitement |
|---|---|---|
| RM-05-a1 | `_scoreCote` rend 50,0 (neutre) pour une cote **postérieure au départ** comme pour une cote **absente** : les deux ne sont pas distinguables dans le score | **Inscrite.** Ne bloque pas RM-05 : le contrat de neutralité est historique et protégé. À traiter en étape A du plan (fiabilisation des données/verdicts). |
| RM-05-a2 | 6 fichiers de tests construisaient des rapports PMU sans `typePari` / `typeRapport` / `dateRapport` — infidèles au format publié (100 % des cas mesurés) | **Corrigée** : fixtures complétées, valeurs de cote et assertions inchangées. |
| RM-05-a3 | `dernierRapportDirect` **absent à 100 % du corpus admissible** parce que `02_admissibilite_et_preparation.py` l'a retiré (transformation T1, jugée postérieure au départ) | **Inscrite.** Le rejeu de corpus ne peut donc pas tester la préférence directe. Le corpus témoin (58 fichiers avant-course) est la seule preuve disponible, et il est utilisé. |

---

## E. Décisions et arbitrages en attente

| # | Objet | État |
|---|---|---|
| ARB-A11 | Softmax **β = 0,0620** — préparé, non branché. **Ne jamais confondre avec β = 1 du chantier 56.** | ⬜ |
| ARB-RM4 | — | ⬜ |
| ARB-A6 / A6 bis | — | ⬜ |
| ARB-A7 / A8 | — | ⬜ |
| ARB-A4 / A5 | — | ⬜ |
| ARB-RM1 / RM2 / RM3 | — | ⬜ |
| ARB-A13 | — | ⬜ |

Les 13 fiches (9 éléments chacune) sont rédigées dans
`docs/ARBITRAGES_MATHEMATIQUES_PRESENTATION_INTEGRALE_20261213.md` (58 467 car.).

---

## F. Protections — état vérifié après RM-05

| Protection | État |
|---|---|
| 19 formules / critères | intactes |
| Poids IA, descente de gradient, apprentissage | intacts |
| Seuils, TOP3 Learning, ELO historique, calibration | intacts |
| Normalisation de production | intacte |
| VerdictGain, verdicts B0/B1, règles B1-T12 | intacts |
| Mise par composante du Gagnant+Placé, « Gain gagné » | intacts |
| `reduce(MAX)` dans `mes_paris_screen.dart` / `paris_detail_screen.dart` | intact |
| Périodes IA Stats, `analyseJourneeComplete()` | intactes |
| Cotes : **préférence directe de l'AFFICHAGE** | **intacte** (test RM05-10) |
| β = 1 (chantier 56), λ = 0, Σ poids bruts = 1,26 | intacts |
| `_maxPronostics = 600`, `_maxPronosticsAge = 90` | intacts |
| 18 coefficients externes désactivés, `kPurgeE1CActivee = false` | intacts |
| Règles métier PMU | intactes |
| Aucun second moteur, aucun double apprentissage, aucun recalcul rétroactif | respecté |

---

## G. Reste à faire pour la validation finale

1. Tests ciblés de chaque correction au fur et à mesure — **pas** de suite
   globale après chaque correction.
2. **Une seule** suite globale complète au jalon final.
3. Analyse statique (`flutter analyze`) sur l'ensemble.
4. Vérification des fichiers protégés (diff limité aux zones autorisées).
5. Documentation à jour (ce registre + fiches RM).
6. Sauvegarde vérifiée (`sha256sum -c`).
7. Sécurité des identifiants (aucun secret suivi ni affiché).
8. **Push sur `main`** au jalon seulement.
9. Rapport de clôture à 7 rubriques.

## H. Interdits maintenus

- ❌ BLOC 3 non commencé.
- ❌ Aucune branche secondaire, aucun force-push, aucune réécriture d'historique.
- ❌ Aucune suppression de sauvegarde, journal, bundle ou preuve.
- ❌ Aucun ZIP.
- ❌ Aucun push intermédiaire systématique.
- ❌ Aucun `dart format` sur les fichiers du projet.
- ❌ Aucune modification d'un attendu de test pour le faire passer.
