# REGISTRE DE SUIVI DES CORRECTIONS — ÉTAT RÉEL

**Dernière mise à jour** : 15 décembre 2026
**Commit courant** : `9ddf741` (`main` == `origin/main`, vérifié)
**Branche** : `main` (unique)
**Suite globale de référence** : `50cff50` — `EXIT=0`, `+6254 ~1`, **0 échec**,
journal 14 035 640 octets, 142 196 lignes, SHA-256
`6e718f9107e8f8acf9ebeb4c231654ec12eacb4437e3cbe396a83bff9e086cef`.

Légende : ✅ terminé et vérifié · 🔄 en cours · ⬜ préparé/autorisé non commencé
· ⛔ bloqué (raison indiquée)

---

## A bis. SÉCURISATION — ÉTAT AU 15/12/2026, `9ddf741`

### A bis.1 Ce qui est sauvegardé SUR GITHUB

`Yax54/Pronostic-Hippique-V2`, branche `main`, HEAD `9ddf7410b3be3a590b67806b8663b78cfae348cf`.
`git rev-parse HEAD` == `git rev-parse origin/main` : **égalité vérifiée**.

| Élément | Sur GitHub ? |
|---|---|
| Code source (**1 662 fichiers suivis**) | **oui** |
| Historique complet (**47 commits** depuis `20f0797`) | **oui** |
| Documentation et rapports du dépôt (`docs/`) | **oui** |
| Formules et variantes mathématiques (`lib/services/recherche/`) | **oui** |
| Modules du Laboratoire (`lib/services/laboratoire/`) | **oui** |
| Témoins et gardes (`test/`) | **oui** |
| Journaux de preuve V6/ARB-A11 entrés au dépôt (`c1af0f8`) | **oui** |

### A bis.2 Ce qui n'est PAS sur GitHub — et n'a pas à y être

| Élément | Volume | Nature |
|---|---|---|
| `/home/user/recherche_math/corpus/brut` | 5 520 fichiers, 346 Mo | corpus brut PMU, **irremplaçable** (collecte datée) |
| `/home/user/recherche_math/corpus/admissible` | 5 301 fichiers, 343 Mo | corpus préparé |
| `/home/user/recherche_math/corpus/rapports` | 2 614 fichiers, 18 Mo | rapports PMU |
| `/home/user/recherche_math/corpus/temoin_avant_course` | 58 fichiers, 7,7 Mo | **seule preuve avant-course disponible** |
| `/home/user/recherche_math/corpus/extraits` | 4 fichiers, 53 Mo | extraits |
| `/home/user/recherche_math/resultats` | 22 journaux | résultats expérimentaux |
| `/home/user/recherche_math/scripts` | 23 scripts | scripts Fable 5.2 |
| `/home/user/expertise_globale_20261212` | 13 fichiers | rapports d'expertise et errata |
| `/home/user/archive_chatgpt` | 5 298 fichiers, 255 Mo | recherches Fable 5.2 |

### A bis.3 Ce qui dispose d'une VRAIE sauvegarde indépendante

**Une seule chose, et elle est créée ce jour** : `RECUP_PRIVEE_hors_GitHub_9ddf741.tar.gz`
(404 Mo, 17 523 entrées) contenant `recherche_math`, `expertise_globale_20261212`,
`archive_chatgpt`, `sauvegarde_integrale_20261213`.

SHA-256 : `40bab1e9d7c31b72e51caa1a62f6c2ed0f6f485cc57922670268a1206ad2da60`

⚠️ **EFFET DE BORD À CONNAÎTRE** : cette archive est, à cet instant, un fichier
**unique** sur le même disque que son contenu. Ce n'est donc PAS encore une
sauvegarde indépendante au sens strict — c'est un **paquet prêt au transfert**.
Elle ne le devient qu'une fois **téléchargée hors de cet environnement** par
l'utilisateur. Tant que ce transfert n'a pas eu lieu, la seule copie de
`recherche_math` reste celle du disque de travail.

### A bis.4 Vérifications d'intégrité exécutées ce jour

| Inventaire | Fichiers | Résultat |
|---|---|---|
| `INVENTAIRE_RECHERCHE_MATH.sha256` | 13 343 | `sha256sum -c` → **EXIT=0, aucun écart** |
| `INVENTAIRE_EXPERTISE.sha256` | 13 | **EXIT=0** |
| `INVENTAIRE_SCRIPTS_INTERVENTION.sha256` | 26 | **EXIT=0** |
| `INVENTAIRE_VERROU.sha256` | 3 | **EXIT=0** |
| `INVENTAIRE_BUNDLES.sha256` | 14 | **EXIT=0** |
| `INVENTAIRE_DEPOT.sha256` (sauvegarde du 13/12) | 1 538 | **dépassé** — le dépôt compte 1 662 fichiers |

### A bis.5 Actualisation (et non reprise) de l'inventaire du dépôt

`INVENTAIRE_DEPOT_ACTUEL_9ddf741.sha256` — **1 662 entrées**.
SHA-256 du fichier : `ab1ff7344bc19d6289f0973762c96848ab2b09b3603437b79c3ff4d8cc6aa1b8`

### A bis.6 Delta de `recherche_math` depuis l'inventaire du 13/12

**200 fichiers ajoutés, 0 disparu.** Ils portent précisément le travail Fable 5.2
non encore inventorié, et ils sont désormais couverts :

| Répertoire | Ajoutés | Contenu |
|---|---|---|
| `corpus/brut` | 184 | collecte du 12/12 |
| `resultats` | 8 | `70_admissibilite_cote` … `76_v6_au_dela_du_marche`, `collecte_periode2` |
| `scripts` | 7 | `70`→`76` (V6, ARB-A11, ablation cote, au-delà du marché) |
| `scripts/__pycache__` | 1 | artefact de compilation, exclu de l'archive |

`INVENTAIRE_RECHERCHE_MATH_DELTA_200.sha256` — **200 entrées, `EXIT=0`**.

⚠️ **Le delta n'est PAS un oubli de la sauvegarde du 13/12** : ces 200 fichiers
sont **postérieurs** à l'inventaire. C'est exactement la classe d'éléments que
la consigne demande de ne pas perdre — « recherches restant à exploiter
ultérieurement ». Ils sont donc inventoriés et inclus dans l'archive privée.

### A bis.7 Aucun secret dans le paquet

Contrôle par `find` et `grep` sur le contenu archivé : **aucun** `.jks`,
`.keystore`, `key.properties`, `*adminsdk*`, `google-services.json`, `.p12`,
`.pem`, `.key`, **aucune** clé privée PEM, **aucun** mot de passe en clair.
La clé Android de signature **n'est ni copiée, ni publiée, ni déplacée**.

## A. Corrections livrées et vérifiées

| # | Objet | Commit | Preuve |
|---|---|---|---|
| ✅ RM-02 | Filtre hippodromes : `CROISE LAROCHE`, `LE CROISE`, `CAEN` retirés de la liste noire (80 courses récupérées) | `d9a0c24` | 4/4 tests par chemin de production ; 2 échecs sur code ancien |
| ✅ PC-21 | Conservation des cotes T0 (`CoteT0` + `instantT0`) | `b744175` | CT-01…CT-09 : 9/9 |
| ✅ PC-21 (raccordement) | Lecteur de cohorte alimenté par `c56_pronostic_initial.contenu['cotes_t0']` ; espérance `p_victoire × multiplicateur − 1` | voir §PC-21 ci-dessous | Cbis-1…6 + PC21-R1…R3 |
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

### ✅ PC-19 — CLOS le 15/12/2026 — pourquoi le huitième ne reçoit RIEN

La fiche annonçait « 8 consommateurs », mais le huitième n'existe pas comme
consommateur possible, et ce n'est pas une commodité :

1. **Les 8 consommateurs du plan initial** étaient les huit **onglets de
   `IaPerformanceScreen`** : `stats`, `audit`, `conseils`, `correlations`,
   `backtesting`, `criteres_morts`, `discipline`, `methodologie`. Sept reçoivent
   la matrice. Le huitième du plan initial était `verification_gains` — qui
   **n'est pas un huitième onglet de ce groupe** : il appartient à l'écran de
   vérification des paris Placé (É10).
2. **`ia_tab_verification_gains` n'est pas un outil statistique.** Il LISTE des
   tickets et confronte un verdict Placé au gain officiel. Sa question est « ce
   ticket a-t-il été payé ? », pas « quelle est la performance comparée de trois
   modes sur quatre références ? ». Y monter la matrice n'y répondrait pas.
3. **Le monter aurait un coût mesurable et aucun bénéfice** : `PanneauMatriceAutonome`
   ouvre le dépôt SQLite et construit une cohorte de 200 courses **à chaque
   montage** (`lireCohorteTroisModes`). Le monter dans un onglet qui ne lit pas
   ses chiffres ajouterait ce coût pour zéro information.
4. **Ce n'est pas un renoncement mais une décision** : la consigne exige
   l'exploitation « dans tous les outils **pertinents** ». Les quatre onglets non
   équipés (`criteres_morts`, `discipline`, `methodologie`,
   `verification_gains`) sont hors du périmètre de la question PC-19, et le
   rester est **vérifiable** : aucun de leurs indicateurs n'est calculable depuis
   une matrice `3 × 4`.

**Aucune obligation résiduelle. PC-19 est clos** : les trois modes et les quatre
références sont effectivement exploités, les preuves existent (`34/34` pour la
règle temporelle, 12 cases exposées, 7 consommateurs alimentés). Aucun
développement, aucun test nouveau.

### ✅ PC-11 — Laboratoire IA : état MESURÉ, puis CLOS (voir plus bas)

**État INITIAL déclaré (périmé, conservé pour l'historique des corrections) :**
manquaient protocole §13, **intervalles de confiance**, mesure du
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

### ✅ PC-11 — CLOS le 15/12/2026, avec une réserve nommée

**Ce que `cff9fdd` permet effectivement, mesuré et non déclaré :**

| Fonction de variante | Consommateur réel | Exploitable ? |
|---|---|---|
| `probabilitesVictoire` (β = 0,0620) | `diagnostic_probabilites_ia.dart` (ARB-A11, lecture seule) | **oui** |
| `probabilitesPaiementPlace` | 3 appelants | **oui** |
| `effectifMinimalComparaison` (V6) | `panneau_v6_experimental.dart` — **ajouté par `cff9fdd`** | **oui**, réglable par l'utilisateur |
| `noteEloCentree` | documenté dans `zt_models.dart` (V-E1) | oui, via la formule ELO |
| `estimerCoefficientsParVraisemblance` (V6) | **aucun** | **non** |
| `poidsPositifsNormalises` | **aucun** | **non** |
| `positionsMusiqueVariante` | **témoins seulement** | **non** |
| `verdictPlaceAvecEffectifInconnu` | **témoins seulement** | **non** |

**⚠️ RÉSERVE NOMMÉE, ET ELLE EST IMPORTANTE.** Les quatre dernières lignes ne
sont pas un oubli : leur absence de consommateur est **imposée par la garde
VM-18**, qui n'autorise que **deux** fichiers — `diagnostic_probabilites_ia.dart`
et `panneau_v6_experimental.dart`. Raccorder `estimerCoefficientsParVraisemblance`
ou `poidsPositifsNormalises` exigerait soit d'étendre encore la liste fermée,
soit de créer un consommateur qui n'existe pas dans le Laboratoire.

**La conséquence doit être dite sans détour** : `cff9fdd` rend le Laboratoire
capable de **dimensionner** une comparaison V6 (combien de courses faudrait-il
pour que l'écart observé soit démontrable). Il ne rend PAS le Laboratoire
capable d'**exécuter** V6 sur le corpus, faute de consommateur autorisé.

**PC-11 est donc clos au sens où l'entend la consigne** — les obligations
résiduelles identifiées sont traitées (intervalles, appariement, Bonferroni,
surapprentissage `8ccbc3e`) — mais **la clôture ne vaut pas validation de V6**.
L'exécution complète de V6 reste du ressort de la prochaine intervention avec
Fable 5.2, et elle nécessitera une décision explicite sur l'étendue de VM-18.

### ✅ §5 — DÉFAUT `enVente` CORRIGÉ (horodatage authentique + inconnu ≠ fermé)

**Défaut constaté par la vérification indépendante du ZIP `36b8a67`** (lignes
743-760 de `zone_turf_service.dart`) : `DateTime.now()` pris **au parsing**
comme instant d'observation, et liste vide construite quand `paris` est absent
ou quand aucun `enVente == true` n'existe.

**§5.1 — HORODATAGE.** `final int instantAcquisition =
DateTime.now().millisecondsSinceEpoch;` est capturé **une seule fois, juste
après le contrôle `statusCode != 200`**, donc à la **réception de la réponse
HTTP**, puis propagé au parsing. Ce n'est plus l'instant de parsing. Aucun
horodatage n'est fabriqué : si la provenance n'est pas réseau, rien n'est
capturé et l'état reste inconnu.

**§5.2 — INCONNU ≠ FERMÉ, ET PARTIEL ≠ FERMÉ.** Deux niveaux :

1. **Niveau parseur** — `_decoderEnVente` rend un **couple** :
   `$1` = types explicitement ouverts (`enVente == true`) ;
   `$2` = types **présents dans l'offre dont `enVente` est absent ou mal typé**.
   Les deux valent `null` ensemble si aucune observation admissible n'a eu lieu
   (départ inconnu, acquisition postérieure au départ, `paris` non publié ou
   vide, aucun `enVente` booléen lisible). `parisEnVenteDepuisParisJson` reste
   le contrat prouvé des témoins ① à ⑦ et délègue à `_decoderEnVente`.
2. **Niveau modèle** — nouveau champ `ZtCourse.parisNonRenseignes`
   (`List<String>?`), sérialisé en `paris_non_renseignes`. `pariEnVente(code)`
   rend désormais **`null`** pour un type de `parisNonRenseignes`, au lieu de
   `false`. Les trois états sont donc distinguables **deux à deux** :
   ouvert (`true`), **lu** fermé (`false`), non renseigné (`null`).
   `copyWith(clearParisEnVente: true)` efface l'observation **entière** — les
   deux champs viennent de la même lecture, en effacer un seul fabriquerait une
   observation composite que personne n'a faite.

**Conséquence vérifiée sur le consommateur** : un type dont le champ est absent
produit désormais `ouvertureNonConfirmee` (recommandation **conservée** et
réserve **dite**), et non plus `venteFermee` (recommandation supprimée sur une
information absente).

`[MESURÉ]` `test/arb573_envente_parseur_test.dart` → **9/9** (dont ⑧ bis
« parseur → modèle → éligibilité ») ;
`arb573_envente_parseur + arb573_alimentation_envente +
arb573_eligibilite_offre` → **29/29** ;
`v31_b5c_rdr01_cache_reunions + z63_fraicheur_cache + v31b_vrai_chemin +
v3_backup_nonregression + v5_backup_restore` → **51/51** ;
`dart analyze lib` → `No issues found!` ; `dart analyze lib test` → **0 erreur,
3 warnings** (les faux positifs prouvés sur `_FauxPari`).

**Aucun changement** de cascade, de score, de poids, de seuil, d'apprentissage,
ni de mécanisme de substitution entre paris.

### ✅ PC-10 — CLOS : ROI/gain net vérifiés, et un témoin PÉRIMÉ corrigé

**Obligation ouverte déclarée** : « jamais validé par une suite complète
EXIT=0 dans le vrai dépôt ». Cette obligation est **structurelle** : elle ne
peut être soldée que par la validation globale finale (étape 9 de l'ordre
impératif), qui est précisément planifiée. Elle n'est donc pas close ici par
une suite partielle, et il serait faux de le prétendre.

**Ce qui EST vérifié ici** `[MESURÉ]` : le comportement métier de PC-10.

| Suite | Résultat |
|---|---|
| `test/e10_pc10_roi_officiel_test.dart` | **10/10** |
| `e10_pc10_roi_onglets + arb_a6bis + l3_e9_d1_d4` | **36/36** |

**Un témoin ÉCHOUAIT, et l'analyse a établi que l'attendu était PÉRIMÉ — pas
le code.** `RO-06` exigeait :
`estBonConseil(p, 'Simple Placé') == true` pour un 3ᵉ sur **7 déclarés**, avec
le commentaire « ÉCART MESURÉ : la mémoire IA compte ce pari comme réussi ».

Chronologie mesurée :
- `9006b74` (13/12/2026) écrit `RO-06` : à cette date, `_estBonConseilParType`
  appliquait bien `rang <= 3` en dur — le défaut existait réellement ;
- `8b0e2c7` (14/12/2026) **active ARB-57, option C**, explicitement validée
  dans le registre des arbitrages : la règle devient le **verdict
  réglementaire**, la branche `rang ≤ 3` ne subsistant qu'en **repli** quand
  l'effectif est indéterminé ;
- sur 7 déclarés, l'effectif **n'est pas** indéterminé (borne inférieure
  `nbPartantsAnalyses` ≥ 7) ⇒ verdict **tranché** ⇒ le pari n'est plus crédité.

`RO-06` décrivait donc le défaut **après** sa correction. Le témoin est
**réécrit**, et il est **plus exigeant** : il vérifie les trois états à la fois —
① le PMU ne paie pas (`SortPariSimule.perdu`, `-1,00 €`), ② la mémoire IA ne
crédite plus (`isFalse`), ③ le taux affiché n'est plus 100 % pour un ROI de
−100 % (`gagnants == 0`, `tauxReussite == 0 %`). L'ancien témoin vérifiait
seulement que la mémoire se trompait.

**Aucun code de production n'a été modifié** pour faire passer ce témoin :
`ia_memory_service.dart`, `verdict_place_reglementaire.dart` et le harnais de
test sont intacts. Vérifié : mes commits `7996cae` et `b287809` ne touchent
aucun de ces fichiers.

### ✅ PC-13 — CLOS : formule S, décodeur unique, valeurs indisponibles

**État mesuré, non déclaré.** Les trois suites de `1662c1c` ont été
**exécutées** ce jour :

`[MESURÉ]`
| Suite | Résultat |
|---|---|
| `test/services/e10_formule_s_equivalence_test.dart` (FS-01…07, NA-16) | vert |
| `test/services/e10_pc13_decodeur_unique_test.dart` (DU-01…04) | vert |
| `test/services/l3_e9_brique4_references_test.dart` (Q1…Q8) | vert |
| **Total** | **29 réussis, 0 échec, EXIT=0** |

- **FS-01** : `B` est le brut de production, exact, et survit au stockage.
- **FS-02/FS-03** : avec les faits de T₀, `C(t₀)` recalculé redonne **`B`**,
  y compris **après apprentissage** (poids figés).
- **FS-04a→04e** : un ELO modifié après T₀ n'entre **plus** dans `C(t) − B` ;
  un ELO conservé **altéré** est écarté **en bloc** et **déclaré** ; l'ELO
  conservé est bien celui que `B` a réellement utilisé.
- **FS-04b** : témoin **historique** — sans ELO conservé, **rien n'est
  reconstitué** et le résultat **le déclare**. Aucune reconstitution
  rétroactive n'est inventée.
- **NA-16 / FS-05 / FS-07** : `S = B + (C − B)` en virgule flottante ; écart
  `|S − C|` **mesuré** et borné par la tolérance de rejeu, borne établie sur
  **100 000 tirages** d'arithmétique pure.
- **NA-16 / FS-06** : le classement par `S` **est** celui par `C`.
- **E10-03 (repli `0.0`)** : `_nombre`, `class _Decoder`, `_JsonLite` et
  `double.tryParse(brut) ?? 0.0` **n'existent plus** `[MESURÉ]`
  (`grep` : aucune occurrence). `lireClassementDepuisContenu` rend
  `LectureClassement.illisible(motif)` — le motif est **nommé**, plus de
  classement partiel ni de rang replié sur zéro.
- **Q1→Q8** : les **quatre références comparatives séparées** sont
  préservées (`pmuT0` sous contrainte `acquis_le <= instant_t0`, `pmuT10`
  sous `disponible_avant_t10 = 1`, chaque référence rendue **avec sa propre
  disponibilité**) ; `null` (indéterminé) n'est **jamais** traité comme
  disponible ; **aucune substitution**, **aucune reconstruction** ; service
  en **lecture seule** (n'écrit rien).

Aucun mécanisme protégé touché : poids, seuils, apprentissage, β = 1, λ = 0
intacts.

### ✅ PC-12 — CLOS : documentation officielle consolidée

**Obligation réelle** (pas inventée) : `docs/SUIVI_REPRISE_CHANTIER56.md`
§ ordre de reprise, **étape 8** — « Documentation officielle (FS-04, NA-16,
NA-08, PC-21, PC-09, E10-06/07, NA-19) ». Chaque point est **consolidé
ci-dessous** avec son commit, son témoin **existant** et son état **mesuré**.

`[MESURÉ]` Les huit commits cités existent dans l'historique :

| Point | Commit | Date | Témoin existant | État |
|---|---|---|---|---|
| **FS-04** — ELO de T₀ conservé hors empreinte | `fca9374` | 12/12 | `e10_formule_s_equivalence_test.dart` (FS-04a→e, FS-04b historique) | **vert** |
| **NA-16** — départage des ex æquo, rejeu reproductible, aucun seuil | `0f6cada` | 12/12 | `e10_residuels_scellement_exaequo_test.dart` (EX-02→04) | **vert** |
| **NA-08** — trace durable des contrôles | `2137262` | 12/12 | `e10_na08_trace_controles_test.dart` (TC-01…12) | **vert** |
| **PC-21** — cotes authentiquement consommées à T₀ | `b744175` | 12/12 | `e10_pc21_cotes_consommees_test.dart` (CT-01…09) | **vert** |
| **PC-09 / E10-06 / E10-07** — W, P, C | `cc25735` | 12/12 | `e10_pc09_e1006_e1007_test.dart` | **vert** (voir section dédiée) |
| **NA-19** — probabilités implicites du marché | `65e721a` + `1820b49` | 12→13/12 | `e10_na19_probabilite_pari_test.dart`, `e10_na19_outsiders_mise_test.dart` | **vert** |

**Exécution groupée des cinq suites de l'étape 8** `[MESURÉ]` :
`+48 -1` au **premier** passage, puis `+49 / 0 échec` après correction du
témoin périmé ci-dessous.

**⚠️ Témoin PÉRIMÉ trouvé et corrigé — `PP-09`.** `PP-09` affirmait
« les montants du calculateur sont **inchangés** » en exigeant le Tiercé
`30 / 500 / 150 / 5 000` pour 2 € : c'étaient **exactement** les fourchettes
**arbitraires sans source** que PC-08 avait mandat de **supprimer**. Échec
mesuré : `Expected: <30.0> / Actual: <23.2>` — `23,20 = 11,60 × 2 €`, soit le
**p10 mesuré** de la bande Tiercé Désordre. Le témoin décrivait donc comme
durable un état que la consigne PC-08 a explicitement remplacé.
`PP-09` a été **réécrit plus exigeant**, pas abaissé : il vérifie désormais
(1) les trois quantiles mesurés des deux libellés, (2) `gainNet` complet,
(3) l'**indépendance aux cotes** (résultat identique avec `cotes3` vide,
preuve que le facteur cote n'agit plus), (4) la **linéarité de la mise**.
`9/9` vert. **Aucun code de production touché.**

**Incohérence documentaire corrigée.** `docs/SUIVI_E10_RENFORCEE_CHANTIER56.md`
portait encore `E10-03`, `E10-06` et `E10-07` en `À VÉRIFIER` et la phrase
« E10-03 à E10-07 restent à instruire », alors que `1662c1c` (E10-03) et
`cc25735` (E10-06/07) les ont instruits. Les statuts et la phrase de synthèse
sont alignés sur l'état mesuré — **statuts seuls**, aucune exigence retirée.

### ✅ PC-09 / E10-06 / E10-07 — CLOS : contrôles W, P, C raccordés

**Obligation ouverte déclarée** : « raccordements complémentaires non faits ».
**Vérification ciblée, sans refaire le travail** : le raccordement existe
depuis `cc25735` et il est **effectivement affiché**, pas seulement défini.

| Contrôle | Fonction | Affiché ? |
|---|---|---|
| Intervalle de Wilson 95 % (proportions seulement, avec effectif) | `intervalle_wilson.dart` → `StatistiquesComparatives.bornesWilson95` | **oui, 5 sites** dans `statistiques_comparatives_panel.dart` (l. 1482, 1532, 1538, 1667, 1674) |
| `W` — réussite du 1ᵉʳ cheval / profondeurs améliorées / défavorables | `statistiques_comparatives.dart` | oui, avec `IC 95 %` et effectif sur la même ligne |
| `P` — concordance L0/L1 lue et comptée | idem | oui, `nbBenefiques` / `nbEvalues` |
| `C` — quatre états d'une profondeur NOMMÉS (mesurée, non évaluable, indisponible, cohorte vide) | `EtatMesureProfondeur` | oui, motif affiché par cas |

⚠️ **Aucune proportion n'est affichée sans son effectif** : `bornesWilson95`
rend `—` quand la proportion n'existe pas (effectif nul). Un intervalle n'est
jamais calculé sur zéro observation.

`[MESURÉ]`
| Suite | Résultat |
|---|---|
| `test/services/e10_pc09_e1006_e1007_test.dart` | **12/12** |
| `test/services/l3_e9_d1_d4_panneau_raccordement_test.dart` (AFF-01, AFF-02) | **20/20** |

AFF-01 : cohorte vide ⇒ aucune mesure affichée. AFF-02 : contrôle sans
évolution **prouvé** sur sources L0/L1 contradictoires. Aucune règle de
priorité n'a été changée.

### ✅ PC-08 — CLOS : fourchettes ARBITRAIRES remplacées par des bandes MESURÉES

**Les trois obligations ouvertes de PC-08** étaient : fourchettes
Tiercé/Quarté/Quinté sans source, « facteur cote » sans source, outils d'audit
des gains. Traitement de chacune :

**1. Fourchettes → bandes empiriques MESURÉES.** `[MESURÉ]`
Source : `recherche_math/corpus/rapports/` — **2 614 fichiers** de
`rapports-definitifs` officiels, **72 courses** du **01/10/2026 au 31/10/2026**
(72 journées distinctes), dividendes **pour 1 € de mise**. Quantiles p10 /
médiane / p90, par **type de pari ET par libellé de rapport** (ordre et
désordre sont des jeux distincts, de deux ordres de grandeur différents) :

| Rapport | n | courses | p10 | médiane | p90 |
|---|---|---|---|---|---|
| Tiercé Désordre | 72 | 72 | 11,60 € | 62,15 € | 352,28 € |
| Tiercé Ordre | 72 | 72 | 73,80 € | 395,30 € | 2 044,75 € |
| Quarté+ Désordre | 73 | 72 | 33,84 € | 172,50 € | 1 292,04 € |
| Quarté+ Ordre | 58 | 57 | 397,61 € | 1 885,65 € | 6 276,87 € |
| Quinté+ Désordre | 73 | 72 | 31,96 € | 237,60 € | 5 169,32 € |
| Quinté+ Ordre | 57 | 55 | 2 644,40 € | 15 940,60 € | 89 424,64 € |
| Quinté+ Bonus 4/5 | 364 | 72 | 2,80 € | 7,40 € | 39,20 € |

⚠️ **Biais structurel déclaré** : les rapports « Ordre » ont un effectif plus
faible (58 et 57 contre 72-73) parce qu'un ordre **sans gagnant ne publie pas
de rapport**. La bande « Ordre » est donc structurellement **biaisée vers le
haut**, et cela est écrit dans le code.

⚠️ **Ce que ces bandes NE SONT PAS** (inscrit dans `gain_calculator.dart` et
affiché à l'écran) : ni une prévision du gain de la prochaine course, ni un
intervalle de confiance. Ce sont des **quantiles historiques observés**. 72
courses sont une première base empirique, **pas** une validation scientifique :
les déciles extrêmes reposent sur ~7 observations.

**2. « Facteur cote » SUPPRIMÉ, avec sa mesure.** `[MESURÉ]`
L'ancien code multipliait toutes les bornes par `(coteMoy / 10).clamp(0.5, 5.0)`
— linéaire, borné arbitrairement, sans source. Mesure sur **71 courses**
appariables aux cotes réelles : corrélation
`ln(cote moyenne des 3 premiers)` ↔ `ln(dividende Tiercé désordre)` =
**+0,362**, soit **R² = 0,131** — le facteur n'explique que **13 %** de la
variance, avec une élasticité estimée ≈ **3,1**, très loin du coefficient 1/10
linéaire employé. Le facteur n'était donc pas seulement sans source : il était
**mal spécifié**. Il est **supprimé, non remplacé** : un R² de 13 % ne permet
pas une estimation individuelle fiable, et une régression quantile documentée
est **consignée pour Fable 5.2** plutôt que improvisée ici.

**3. Outils d'audit des gains.** L'onglet `IaTabVerificationGains`
(`audit_screen.dart:174`) recense déjà les tickets Placé incohérents et l'écart
mémoire IA ↔ places payées, en **lecture seule**. Il n'utilise **pas** les
bandes empiriques — ce qui est correct : auditer un gain **officiel** ne doit
jamais passer par une estimation. Vérifié par témoin.

**Preuves** `[MESURÉ]`
| Suite | Résultat |
|---|---|
| `test/pc08_bandes_empiriques_test.dart` (7 témoins) | **7/7** |
| `b0_gain + b3_moteur + b4_1_resolution + gp_affichage` | **223/223** |
| `dart analyze lib` | `No issues found!` |

**Un témoin a d'abord été FAUX, et la correction est documentée** : la première
version du témoin ⑦ interdisait toute occurrence de `gain_calculator` dans les
moteurs officiels. Elle échouait — à raison. Mesure :
`resolution_gain_ticket_pmu.dart:52` et `chaine_financiere_officielle.dart:50`
importent ce fichier en **`show RapportPmu`**, c'est-à-dire le **modèle** de
dividende officiel, pas les estimations. Interdire cet import aurait obligé à
déplacer `RapportPmu`, donc à **toucher la chaîne officielle** — ce que PC-08
interdit. L'invariant réel, désormais vérifié sur le code **sans commentaires**,
est : aucun moteur officiel n'**appelle** `tierce`/`quarte`/`quinte`/
`miseConseilleeKelly` ni ne lit les constantes de bandes.

**Aucune modification** du moteur B-3, des mises réelles, des scores, des poids,
des seuils, de l'apprentissage, ni de la formule S.

### ⚠️ AVERTISSEMENT MÉTHODOLOGIQUE — le découpage du Laboratoire N'EST PAS une confirmation indépendante
Le découpage chronologique ajouté le 15/12/2026 (`decoupage_selection_pc11.dart`)
est **honnête dans son mécanisme** : rupture par médiane des journées distinctes,
sélection strictement antérieure, refus motivé quand il ne peut pas conclure.

**Il ne produit pourtant AUCUNE confirmation scientifique indépendante, et il
ne doit jamais être présenté comme telle.** Raison, et elle est dirimante :

> **Les données utilisées pour le contrôle de surapprentissage sont les MÊMES
> que celles qui ont servi à SÉLECTIONNER les variantes.** Le corpus a déjà été
> consommé par Fable 5.2 pour choisir les formules, les pondérations et les
> variantes. Un découpage chronologique de ce corpus mesure donc la stabilité
> des choix dans le temps — il ne les valide pas. Pour valider, il faudrait des
> données **postérieures au gel des variantes** et jamais consultées.

Conséquences pratiques, à respecter à l'affichage comme dans les rapports :
- le contrôle affiché dit « ce corpus ne permet pas de démontrer un
  surapprentissage », ou « il en démontre un » ; il ne dit **jamais** « la
  variante est validée » ;
- un `surapprentissageEtabli == false` **ne prouve pas** l'absence de
  surapprentissage — c'est écrit dans le code (`outils_statistiques_pc11.dart:337`)
  et cela doit rester écrit dans tout rapport ;
- la confirmation réelle exige un **essai prospectif**, qui n'existe pas encore.

Cette limite est consignée ici pour qu'elle ne soit pas perdue : elle est la
première chose à rappeler lors de la prochaine intervention avec Fable 5.2.

**Protections vérifiées intactes après ces raccordements** : trois modes
préservés (`ModePronostic`), quatre références préservées
(`ReferenceTemporelle`), neutralité **1,00** (`kMultiplicateurNeutrePc11`),
scénarios **1,40 / 1,30 / 0,00** (`kScenariosHistoriquesPc11`) — aucune de ces
constantes n'a été modifiée. `β = 1` et `λ = 0` intacts.

### ⬜ Plan mathématique A→F

| Étape | Contenu | État |
|---|---|---|
| A | Fiabilisation données/verdicts : cotes inadmissibles ✅ (RM-05), places payées, non-partants, résultats indéterminés, rangs inexistants, données manquantes, paris indisponibles | 🔄 A partiel |
| B | Amélioration des 19 critères (V-M3, ELO centré, divergence, vitesse/discipline, record, poids porté, mouvement de cote, moyennes pondérées, normalisation, saturation, redondances) | ⬜ |
| C | ARB-A11 probabilités calibrées (softmax **β = 0,0620**, distinct du **β = 1** du chantier 56) préparé en isolation | ⬜ |
| D | V6 par maximum de vraisemblance — **ne pas conclure à sa supériorité sur la seule log-loss** | 🔎 instruit le 15/12 (fiche D1 de `docs/DOSSIER_DECISION_INTEGRATION_MATHEMATIQUE_20261215.md`) — **non activé, décision de l'utilisateur attendue** |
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
| ARB-A11 | Softmax **β = 0,0620** — préparé, non branché. **Ne jamais confondre avec β = 1 du chantier 56.** | 🔎 instruit le 15/12 (fiches D2, D3) : β = 0,0620 ne vaut que pour les poids par défaut ; 0,0871 avec les poids V6 — **non activé** |
| ARB-RM4 | Sept seuils : variable de décision probabiliste, seuil = cible (fiche D4) | 🔎 instruit le 15/12 — **non activé, décision attendue** |
| ARB-A6 / A6 bis | — | ⬜ |
| ARB-A7 / A8 | — | ⬜ |
| ARB-A4 / A5 | A5 : libellé et description corrigés, formule inchangée — **conservé en patch, non appliqué sur main** (`outils/arb_a5_patch_20261215/`) ; A4 : `divergence` non redondante (fiche D5, §2) | 🔄 A5 prêt, non appliqué · 🔎 A4 instruit |
| ARB-RM1 / RM2 / RM3 | RM1 : formule conservée, inversion et règle par discipline rejetées (fiche D5) ; variantes à programmer dans le Laboratoire | 🔎 RM1 instruit le 15/12 · ⬜ RM2, RM3 |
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

---

## PC-15 — BLOC 2 : état réel des 22 anomalies (mise à jour 16/12/2026)

**Méthode** : table de correspondance fournie par la vérification indépendante
(ChatGPT) sur le ZIP `36b8a67`, emplacements dans `audit/RAPPORT_BLOC2.md`
§11.1 (l. 1078-1099). **Le rapport historique n'est PAS l'état actuel** : les 22
anomalies initiales ne sont pas 22 anomalies ouvertes.

### Déjà corrigées (référence confirmée)

| Anomalie | Référence |
|---|---|
| BL2-A01 | `simulation_screen.dart` : boutons ± bornés `clamp(0.50, 2.00)` |
| BL2-A02 | `0e0d33d` |
| BL2-A03 | `0e0d33d` — simulation neutre (`simulation_service.dart`) |
| BL2-A09 | `289d82b` |
| BL2-A10 | table supprimée dans `ia_performance_screen.dart` |
| BL2-A12 | `1a4e808`, `4fdf3ec` (PC-10) |
| BL2-A19 | `1a4e808` |
| BL2-A16 | 3 fichiers **absents** du ZIP (supprimés) |

### Corrigées pendant PC-15

| Anomalie | Correction | Commit |
|---|---|---|
| **BL2-A14** | 3 moyennes **non pondérées** des taux journaliers (`taux7j`, `taux7jPrecedent`, `meilleureDiscipline`, `typePariStable`) → taux **globaux** sur dénominateurs authentiques (Σ favoriGagnant / Σ nbAvecResultat ; Σ nbFavoriGagnant / Σ nbPronostiques) | `f3beb1d` |
| **BL2-A06** | `SimulationService.simuler` lisait `svc.pronostics` (fenêtre vive) → `historiqueCompletAvecResultat` (archives) | `f3beb1d` |
| **BL2-A05** | `labo_ia_etat_v1` ajoutée à `_keysLaboIA` (backup + restauration + reset via `_toutesLesCles`) | `f3beb1d` |
| **BL2-A07** | tableau `_critersInactifs` à motifs **codés en dur et faux** supprimé → `SimulationService.diagnosticCriteresNonRetenus()` : cause **MESURÉE** (effectif insuffisant / non alimenté / constant / dispersion faible) | `f3beb1d` |
| **BL2-A08** | deux `_scoreConfiance` divergents (malus 7j/30j de −15 d'un seul côté) → **une** fonction pure `scoreConfianceSimulation()`, documentée comme **heuristique** | `4d806f9` |
| **BL2-A20** | `_reset()` passait par `_mults.clear()` → passe par `SimulationParams.reset()` | `4d806f9` |
| **BL2-A04** | aucune limite méthodologique affichée → widget **non repliable** `_AvertissementMethodologiquePc11` inséré avant `_blocSurapprentissage` (poids déjà appris ⇒ mesures **rétrospectives** ; découpage chronologique postérieur à la sélection ⇒ **pas** une confirmation indépendante ; « surapprentissage NON établi » ≠ absence de surapprentissage) | `6fba107` |
| **BL2-A11** | `if (val == 50.0)` assimilait le score 50 à un repli → renommage `nbFallback` → **`nbNeutre50`** (en-tête « Neutre 50 »), légende : provenance **indéterminée** (repli **OU** score authentique de 50, ex. ELO V-E1). Clé JSON `'nbFallback'` **conservée** pour relire les anciens caches | `6fba107` |
| **BL2-A18** | `isCacheValid()` ne comparait qu'un **compteur** → `empreinteCohorte()` (lignes `courseKey|arriveeReelle|{clés triées: score à 6 décimales}`, triées, puis `empreinte64Brut`) ; cache d'ancien format (`empreinteCohorte` absent) traité comme **périmé** ; les **4** consommateurs (audit, critères morts, corrélations, discipline) calculent et transmettent l'empreinte en lecture **et** en écriture | `6fba107` |
| **BL2-A13** | 4 taux **fabriqués** (33 / 38 / 71 / 84 %) supprimés des cartes de conseil (titres « … — Principe de base », textes sans chiffre) ; carte « Cheval sans données (score IA 50) » → « Score IA neutre (50) » ; `ia_tab_methodologie.dart` : `const defauts = IaPoidsAdaptatifs.defauts` (copie locale supprimée) | `4660c13` |
| **BL2-A17** | divergence `>` (audit) vs `>=` (discipline) sur les **mêmes** seuils → une seule règle, `ia_widgets_communs.dart` : `kSeuilDiagnosticTresUtile = 8.0`, `kSeuilDiagnosticUtile = 4.0`, `kSeuilDiagnosticLegerSignal = 1.5`, `kSeuilDiagnosticNeutre = -1.5`, `iaDiagnosticUtiliteCritere()` + `iaCouleurDiagnosticUtiliteCritere()`, **5 paliers et libellés inchangés**, convention `>=`. Différence **légitime préservée et documentée** : l'audit diagnostique **tous** les critères (y compris morts), la discipline restreint aux critères **vivants** (≥ 30 valeurs, σ ≥ 2.0) car il enchaîne sur des corrélations de Pearson | `1e9aa43` |
| **BL2-A15** | `roiJour: 0`/`roiHier: 0` (aucune source de ROI dans ce contexte : `RapportJournalier` n'en porte **aucun** champ) → **`double?` nullable**, valeur `null`, getters `aRoiJour`/`aRoiHier` : **zéro réel ≠ donnée indisponible**. `widgetPremiumLePlusStable: ''` → alimenté par les 5 `calculerStreakPremium` déjà calculés : retenu seulement si max **≥ 2 j** (`PremiumStreak.actif`) **et unique**, sinon `''` (indisponible, pas « aucun »). `typePariLePlusInstable` : **`null` assumé et documenté** (0 consommateur, aucun indicateur inventé) | `ff3e9f7` |
| **BL2-A21** | chemin réel `initState` → `_declencherBulleMatinale` → `_afficherBulleMatinale` → `messageBulle` → `IaBubbleOverlayState.afficher` (overlay monté à la racine, `main.dart`), **mais** : (a) `nomUtilisateur` n'était **jamais transmis** → `messageMatin` retombait toujours sur `prenom = 'toi'` → transmis depuis `svc.prenom` ; (b) fenêtre du matin limitée à `heure < 10`, puis 10 h→14 h **exigeait** `courseDuJour != null` → plage muette de 4 h → fenêtre portée à `heure < 14` (borne déjà présente dans le code), branche « course qui se profile » en dernier recours | `20d5f0b` |
| **BL2-A22** | `DateTime.now().subtract(Duration(days: 7\|30))` = fenêtre **glissante à l'heure près** (résultat variable selon l'heure de consultation) → **`dateDansPeriodeStable`** de `lib/utils/date_utils.dart` (comparaison au **jour**, bornes **incluses**). Périodes : `aujourdhui` (temps réel), `7j` (6 précédents + aujourd'hui), `30j` (29 + aujourd'hui), `perso` (**inclusive**, bornes normalisées `debutJour`/`finJour`), `complet`. **Persistance** des 5 clés de préférence (précédent `ia_stats_filtre_*`), déclarées en backup | `1d6d904` |

### ⚠️ RECTIFICATIF DE DÉCOMPTE (PC-15)

Le décompte « 21 anomalies closes » annoncé lors de l'intervention précédente était
**inexact** : la liste énumérait **18 identifiants** et non 21. Décompte réel après
`1d6d904` :

| État | Nombre | Identifiants |
|---|---|---|
| Closes avec justification | **21** | A01, A02, A03, A04, A05, A06, A07, A08, A09, A10, A11, A12, A13, A14, A15, A17, A18, A19, A20, A21, A22 |
| **Restante** | **1** | **A16** (justification par preuves ; les 3 fichiers sont déjà supprimés) |

### Prochain identifiant (reprise immédiate)

**BL2-A16** — justification par preuves que les fonctionnalités **utiles** des trois
écrans supprimés ont été conservées ou remplacées. Empreintes déjà mesurées :

- `lib/screens/stats_screen.dart` (273 l.) supprimé par **`bde24a1`** (BLOC 1 – A18,
  7 fichiers morts, 4 633 l.) ; `lib/widgets/ia/ia_tab_algo_conseils.dart` (505 l.)
  supprimé par le **même** commit ; `lib/screens/comparaison_screen.dart` (1 197 l.)
  supprimé par **`6cab04b`** (BLOC 1 – A06/A15/A18, 5 639 l.).
- `stats_screen.dart` contenait : `StatsScreen` (Statistiques PMU) avec cartes
  « Mes Performances », « Programme du Jour », « Course Prestige », « Réunions par
  Hippodrome », « Types de Courses » + `_BigStat`, `_StatusCard`, `_PrestigeCard`,
  `_HippoBar`, `_DiscGrid`. **À vérifier** : ces 5 blocs sont couverts par les écrans
  actuels (`ia_performance_screen.dart`, calendrier IA, `roi_value_screen.dart`,
  `races_screen.dart`) — produire la **table de correspondance fonction par
  fonction**, sans recréer les fichiers.
- Décision utilisateur tracée : `docs/FEUILLE_DE_ROUTE_GENERALE.md` l. 407
  (« EN ATTENTE DE DÉCISION UTILISATEUR ») et chantier 37 l. 1011 — la suppression
  est la décision retenue par l'utilisateur (les fichiers ne doivent **pas** être
  recréés).

### Validations ciblées — état mesuré (mise à jour 2ᵉ passe)

| Anomalie | Preuve fonctionnelle | Résultat |
|---|---|---|
| A04 | témoin `le widget d'avertissement porte bien les 3 limites` (source compilée) | ✅ **RÉUSSI** |
| A11 | témoin « Neutre 50 » + « PROVENANCE EST » + absence de « Fallback » | ✅ **RÉUSSI** |
| A13 | témoin 19 clés + Σ = **1,26** via `IaPoidsAdaptatifs.defauts` | ✅ **RÉUSSI** |
| A17 | témoins 4 bornes (8,0 / 4,0 / 1,5 / −1,5) + 5 paliers + couleurs | ✅ **RÉUSSI** |
| A18 | témoins : contenu modifié à effectif constant ⇒ **INVALIDE** ; ancien cache ⇒ invalide ; empreinte absente ⇒ invalide | ✅ **RÉUSSI** |
| A15 | témoins `null` ⇒ `aRoiJour` faux ; `0.0` ⇒ vrai ; « instable » = `null` documenté | ✅ **RÉUSSI** |
| A21 | `flutter test test/v47_g_bulle_matinale_test.dart` → **+20** | ✅ **RÉUSSI** |
| A22 | témoins bornes 7j = [09/03 ; 15/03], 30j = [14/02 ; 15/03], perso **inclusion**, perso **incomplète ⇒ ensemble vide** | ✅ **RÉUSSI** |
| A16 | justification par preuves (voir section dédiée) | ✅ **SOLDÉE** |

**Suite de référence** : `flutter test test/pc15_temoins_anomalies_bloc2_test.dart`
→ **+31: All tests passed!** `[MESURÉ]`, commit `501e2ad`.

**⚠️ UN TÉMOIN A ÉTÉ FAUX (et corrigé, pas contourné)** : ma première assertion
`iaDiagnosticUtiliteCritere(-1.499) == 'Trompeur ?'` était **fausse** — la borne
« Neutre » est STRICTEMENT supérieure à −1,5, donc −1,499 est « Neutre » et c'est
exactement −1,5 qui bascule. C'est le **test** qui était erroné, pas le code
(le comportement est identique à l'original). Assertion corrigée dans le sens de
la règle réelle, jamais l'inverse.

**⚠️ CORRECTION SUPPLÉMENTAIRE A22 (2ᵉ passe)** : la 1ʳᵉ passe laissait `perso`
**incomplète** sans appliquer aucune restriction → statistiques sur **tout
l'historique** sous l'étiquette « Personnalisé ». Corrigé : sélection incomplète
⇒ **ensemble vide** + bandeau explicite dans l'écran
(« Sélection de période incomplète : aucune donnée n'est comptée »). Fonction
pure extraite `RoiValueService.roiPeriodeRetient(f, date, {maintenant})` pour
être testable sans état (`501e2ad`).

### BL2-A16 — JUSTIFICATION PAR PREUVES (soldée)

Les trois fichiers supprimés et leur commit de suppression :
`stats_screen.dart` (273 l.) et `ia_tab_algo_conseils.dart` (505 l.) →
**`bde24a1`** ; `comparaison_screen.dart` (1 197 l.) → **`6cab04b`**.
Mesure préalable : **0 import** dans tout le dépôt (`[MESURÉ]`, `audit/RAPPORT_BLOC2.md`
l. 1149-1151) — fichiers morts, jamais atteints par aucun écran.

**① `stats_screen.dart`** — lisait `PmuProvider.allCourses` et affichait 5 blocs.
`[MESURÉ]` : les libellés « Mes Performances », « Programme du Jour »,
« Course Prestige », « Réunions par Hippodrome », « Types de Courses » **n'existent
plus nulle part** dans `lib/`. Correspondance fonctionnelle :

| Bloc supprimé | Source de données | Destination actuelle |
|---|---|---|
| Mes Performances (`totalPredictions`, `correctPredictions`, `successRate`) | `PmuProvider` | `profile_profil_tab.dart` l. 1015 / 1045 et `profile_stats_tab.dart` l. 56 |
| Programme du Jour (total courses + chevaux) | `allCourses` | `programme_screen.dart` l. 238-241 (`$totalCourses courses`, `$totalChevaux chevaux`) |
| Réunions par hippodrome (comptage) | `reunions` | `programme_screen.dart` l. 309 (compteur par réunion) + `ia_performance_screen.dart` l. 3229 « Précision IA par hippodrome » |
| Types de courses / disciplines | `c.discipline` | `ia_perf_secondary_widgets.dart` l. 1054 « Précision IA par hippodrome × discipline » |
| Course Prestige (`topCourse` par `montantPrix`) | `montantPrix` | `PmuProvider.topCourses` (l. 138-142, tri par `montantPrix`, `take(5)`) + `course_detail_screen.dart` l. 306 « Dotation » |

⚠️ **LIMITE DÉCLARÉE** : `PmuProvider.topCourses` n'a **aucun appelant dans un
écran** (`[MESURÉ]` : 0 occurrence dans `lib/screens` et `lib/widgets`). Le tri
« course la plus dotée » existe donc comme **capacité** du provider mais n'est
plus **affiché** nulle part. C'est la seule fonction des trois fichiers qui n'a
pas de destination visible — elle ne porte pas de donnée d'IA et n'est pas
requise par une obligation ; elle est **consignée comme non affichée**, non
recréée (aucun écran obsolète recréé, conformément à la consigne).

**② `ia_tab_algo_conseils.dart`** — fichier `// ignore_for_file: unused_element`,
**0 import**. Son en-tête (`[MESURÉ]`, l. 9-17 du fichier supprimé) documentait
déjà : les NOMS n'étaient atteignables que par des **homonymes** vivants
ailleurs ; la méthode **legacy à 10 critères A→J** a été **remplacée** par
`IaTabMethodologie` à **19 critères A→S** (`ia_tab_methodologie.dart`), et le
`buildTabConseils` homonyme vit dans `ia_tab_conseils.dart`. Les pourcentages
arbitraires (33/38/71/84 %) qu'il contenait sont **la source même de BL2-A13**,
traitée au commit `4660c13`.

**③ `comparaison_screen.dart`** — comparaison **IA vs Equidia** par course
(`_ComparaisonData`, `_VerdictBadge`, `_SourceColumn`), 0 import. La fonction
« comparer la sélection IA à une sélection externe » est **préservée** dans
`best_bet_screen.dart` : `_buildComparaisonPMU(ComparaisonCourseIA, …)` (l. 2208,
titre « IA vs PMU ») et `_buildComparaisonPMU(comparaison, color)` (l. 2065),
alimentée par `ComparaisonCourseIA`. Les sources externes Equidia demeurent dans
`depot_pronostics_externes.dart` / `pmu_provider.dart`.

**CONCLUSION A16 — SOLDÉE** : aucune fonctionnalité **utile** des trois fichiers
n'est perdue sans destination, à l'exception du seul affichage « course la plus
dotée » (`topCourses`), **explicitement consigné comme non affiché** et non
recréé. Aucun écran obsolète recréé. Aucune nouvelle expertise.

### CLÔTURE DE PC-15 — les 22 anomalies

| # | Anomalie | Correction | Commit | Validation |
|---|---|---|---|---|
| 1 | BL2-A01 | ± bornés `clamp(0.50, 2.00)` | antériorité | ✅ |
| 2 | BL2-A02 | corrigée | `0e0d33d` | ✅ |
| 3 | BL2-A03 | simulation neutre | `0e0d33d` | ✅ |
| 4 | **BL2-A04** | avertissement méthodologique non repliable | `6fba107` | ✅ témoin |
| 5 | BL2-A05 | `labo_ia_etat_v1` sauvegardée | `f3beb1d` | ✅ |
| 6 | BL2-A06 | `historiqueCompletAvecResultat` | `f3beb1d` | ✅ |
| 7 | BL2-A07 | `diagnosticCriteresNonRetenus()` mesuré | `f3beb1d` | ✅ |
| 8 | BL2-A08 | `scoreConfianceSimulation()` unique | `4d806f9` | ✅ |
| 9 | BL2-A09 | corrigée | `289d82b` | ✅ |
| 10 | BL2-A10 | table supprimée | antériorité | ✅ |
| 11 | **BL2-A11** | `nbNeutre50`, provenance indéterminée | `6fba107` | ✅ témoin |
| 12 | BL2-A12 | corrigée | `1a4e808`, `4fdf3ec` | ✅ |
| 13 | **BL2-A13** | taux fabriqués retirés + référentiel canonique | `4660c13` | ✅ témoin |
| 14 | BL2-A14 | 4 taux globaux sur dénominateurs authentiques | `f3beb1d` | ✅ |
| 15 | **BL2-A15** | ROI `null` ≠ 0,0 ; widget stable alimenté | `ff3e9f7` | ✅ témoin |
| 16 | **BL2-A16** | justification par preuves (3 fichiers) | `501e2ad` | ✅ soldée |
| 17 | **BL2-A17** | règle commune, 5 paliers, `>=` | `1e9aa43` | ✅ témoin |
| 18 | **BL2-A18** | cache par empreinte de cohorte | `6fba107` | ✅ témoin |
| 19 | BL2-A19 | corrigée | `1a4e808` | ✅ |
| 20 | BL2-A20 | `SimulationParams.reset()` | `4d806f9` | ✅ |
| 21 | **BL2-A21** | prénom transmis, fenêtre < 14 h | `20d5f0b` | ✅ +20 |
| 22 | **BL2-A22** | périodes via `dateDansPeriodeStable`, perso inclusive, perso incomplète ⇒ vide, préférences persistées | `1d6d904`, `501e2ad` | ✅ témoin |

**PC-15 : 22/22 anomalies closes. `[MESURÉ]`** — `dart analyze lib test` : **0 erreur**,
3 warnings `_FauxPari` (faux positifs justifiés), 65 issues inchangées ;
`flutter test test/pc15_temoins_anomalies_bloc2_test.dart` → **+31** ;
`test/v47_g_bulle_matinale_test.dart` → **+20** ;
`test/e10_pc10_roi_onglets_test.dart` + `e10_pc10_effectifs_test.dart` +
`e10_pc10_roi_officiel_test.dart` → **+17**.

### Prochain identifiant — PC-16

Reprise : `501e2ad`. Source : `/home/user/expertise_globale_20261212/`
(⚠️ `ERRATA_ET_COMPLEMENTS_b0b92f6c.md` — 21 807 o, **aucune occurrence de
« BL2-A06 »**). Chantiers PC-16 (performances, traitements redondants,
stockage) puis PC-21 (unification du chemin `IaPronostic`, preuves CT-01 à CT-09).

---

## PC-16 / OPT-1 — traitements redondants dans le panneau comparatif (MISE À JOUR)

**Objet du défaut.** `mesurerPourCourse`, `qualifierAjustementPourCourse` et
`qualifierAjustementsCourse` (`statistiques_comparatives.dart`) relisaient
`lireEtatB(cleIdentite)` et `lireDernierEtatS(cleIdentite)` à **chaque** appel,
profondeur par profondeur, alors que l'appelant venait de lire ces deux états.

**Correction livrée** — commit `e56f69a`.
Trois paramètres **optionnels** `bDejaLu` / `sDejaLu` sur les trois méthodes :

```dart
final EtatPronostic? b = bDejaLu ?? await lireEtatB(cleIdentite);
final EtatPronostic? s = sDejaLu ?? await lireDernierEtatS(cleIdentite);
```

Le corps des méthodes est **inchangé** : sans paramètre, elles se comportent
exactement comme avant. Le panneau (`statistiques_comparatives_panel.dart`)
passe désormais `bDejaLu: b, sDejaLu: s`, avec `b` et `s` lus **une seule fois**
depuis le retour de `lireQuatreReferences`.

**Preuve d'identité des états `[DÉMONTRÉ]`.**
`lireQuatreReferences` (`statistiques_comparatives.dart:1007-1017`) appelle
**exactement** `lireEtatB` (l. 1012) et `lireDernierEtatS` (l. 1014). Les états
réutilisés sont donc, par construction, ceux que les méthodes auraient relus :
le résultat est identique.

**Validation ciblée.**
- `dart analyze` sur les 2 fichiers → `No issues found!` `[MESURÉ]`
- `flutter test test/services/l3_e9_d1_d4_panneau_raccordement_test.dart`
  → **`+20: All tests passed!` EXIT=0** `[MESURÉ]`, **sans qu'une ligne du test
  ait été modifiée** — l'attendu n'a pas été abaissé.
- Historique de l'échec précédent : 3 erreurs de compilation
  (`mesurerAvecEtats` / `qualifierAjustementsAvecEtats` inexistants). Elles
  avaient été éliminées en rétablissant les **noms d'origine** + paramètres
  optionnels (et non en créant de nouvelles méthodes).

**Ce qui reste OUVERT (É11).**
- La réduction « ~22 → 2 requêtes SQL par course » est une **estimation
  `[DÉRIVÉ]`** issue du rapport Fable 5.2 (l. 780). Elle **n'est pas
  mesurée** : `[NON MESURABLE]` ici, faute de chronométrage. La mesure de durée
  est reportée en **É11**.
- **À vérifier en É11** : le cas où `lireEtatB` / `lireDernierEtatS` rendent
  `null` (état absent) ne doit **pas** provoquer de nouvelle lecture redondante.
  Les paramètres optionnels sont `EtatPronostic?` : un `null` réellement lu est
  indistinguable de « non fourni » — c'est un point à instrumenter, pas un
  choix arbitraire.

---

## PC-21 — CLÔTURE (raccordement du lecteur de cohorte)

**Deux décisions d'architecture appliquées.**

1. **Source canonique unique.** Les cotes de T₀ sont lues dans
   `c56_pronostic_initial.contenu['cotes_t0']`. **Aucun second stockage** n'a
   été créé dans `IaPronostic` ; aucun instantané ni aucune empreinte n'a été
   modifié ; aucune duplication.
2. **T0 raccordé, T−10 NON raccordé artificiellement.** Le diagnostic porte sur
   T₀. T−10 reste une référence distincte, accessible par les actualisations
   authentiques pour les consommateurs qui en ont besoin.

**Incohérence mathématique corrigée.**
L'ancien calcul `p_paiement × cote − 1` mélangeait la probabilité de
**paiement** (Simple Placé, Harville) et la cote Simple **Gagnant** : produit
dénué de sens. La seule combinaison homogène est

```
espérance de rendement net = p_victoire × multiplicateur_brut − 1
```

Convention du multiplicateur `[DÉMONTRÉ]` : `gain_calculator.dart:195` —
`final retour = mise * coteGagnant;` ⇒ la cote est un **multiplicateur brut
incluant la mise** ; type admis `kTypePariCoteAdmise = 'E_SIMPLE_GAGNANT'`
(`admissibilite_cote_pmu.dart:117`).

⚠️ C'est une **espérance de rendement**, pas une probabilité de bénéfice net,
et **pas un ROI officiel** ni une preuve de rentabilité. La terminologie
(« Probabilité de BÉNÉFICE NET » → « Espérance de RENDEMENT NET ») a été
corrigée dans le panneau du Laboratoire.

**`paiementSoftmax` n'entre plus dans ce calcul.** Il reste publié comme
grandeur ③ d'ARB-A11 avec sa réserve mesurée (80,7 % prévus / 64,3 % payés).
Aucun rapport Placé fictif n'est créé.

**Motifs d'exclusion — cinq causes DISTINCTES, jamais confondues, jamais 0.**

| Constante | Libellé affiché |
|---|---|
| `kMotifBeneficeCoteNonConservee` | aucune cote conservée pour la course |
| `kMotifBeneficeCoteAbsente` | cote absente pour ce numéro |
| `kMotifBeneficeCoteIllisible` | cote conservée illisible |
| `kMotifBeneficeCoteNonAdmissible` | cote non admissible (multiplicateur < 1) |
| `kMotifBeneficeProbabiliteAbsente` | probabilité de victoire absente |

Une cote absente / illisible / inadmissible est **exclue** du calcul concerné,
**jamais transformée en zéro**, et **l'exclusion ne supprime aucune autre mesure
sportive valide** (la distribution de victoire et la course subsistent).

**Agrégat — UNITÉ DE COMPTAGE : LE CHEVAL** (une observation = un partant d'une
course). Champs ajoutés à `DiagnosticCohorte` :
`nbEsperancesExploitables`, `nbEsperancesNonExploitables`,
`motifsEsperanceExclusion` (par libellé stable, jamais un total muet).
L'agrégation parcourt **toutes** les courses lues, y compris celles exclues de
la log-loss : l'indisponibilité d'une cote se mesure même sans arrivée.

**Raccordement effectif — `[DÉMONTRÉ]`.**
`lecture_cohorte_probabilites.dart` :

```sql
SELECT p.id, p.cle_identite, p.nombre_partants, p.arrivee_groupes, p.contenu
FROM c56_pronostic_initial p ...
```

`p.contenu` est lu **dans la même requête** : **aucune requête SQLite
supplémentaire par course**. Le décodage est délégué à
`InstantaneT0.lireCotesT0` (public depuis PC-21, règle « tout ou rien » de
CT-08) via le helper local `_cotesT0DuContenu`.

**Témoins** (tous `[MESURÉ]`).

| Témoin | Objet | Résultat |
|---|---|---|
| C2 (réécrit) | `b.valeur == p_victoire·cote − 1` + contre-épreuve ≠ `p_paiement·cote − 1` | vert |
| Cbis-1…Cbis-6 | motifs distincts, cote < 1 refusée, agrégat en chevaux, log-loss indépendante | **6/6** |
| PC21-R1 | cote écrite à T₀ → lue par `lireCohorteProbabilites` → espérance non nulle (`cote 7,5` relue, `cote 150` relue, n° non cotés au motif `absente`) | **vert** |
| PC21-R2 | contre-épreuve : `cotes_t0` retiré du `contenu` ⇒ motif GLOBAL `non_conservee`, 8 non exploitables, **aucune** valeur de repli | **vert** |
| PC21-R3 | garde statique : le lecteur ne contient ni `cotesPmuParNumero` ni `coteFavoriPmu` (les DIVIDENDES officiels d'après-course ne sont jamais une source de cote avant-course) | **vert** |

Résultats d'exécution :

```
flutter test test/arb_a11_raccordement_diagnostique_test.dart   → +28 : All tests passed!
flutter test test/services/e10_pc21_cotes_consommees_test.dart  → +9  : All tests passed!
flutter test test/services/arb_a11_pc21_raccordement_effectif_test.dart → +3 : All tests passed!
flutter test l3_e9_d1_d4_panneau + ARB-A11 + raccordement       → +51 : All tests passed!
dart analyze lib/                                               → No issues found!
```

**Un seul site de construction de `DiagnosticCohorte`** a été vérifié
(`grep "DiagnosticCohorte(" lib/ test/` → 2 occurrences, dont la déclaration) :
l'ajout des trois champs requis ne casse aucun appelant.

⚠️ **Note d'honnêteté sur PC21-R1.** La course de ce témoin n'a **pas encore
couru** : `nbCoursesMesurables` vaut **0** par construction (motif d'exclusion
`arrivee_absente_ou_illisible`), et ce zéro ne dit rien de la performance du
modèle. Ce que PC21-R1 démontre est strictement : la cote écrite à T₀ atteint
le calcul, et son absence n'est **pas** un motif d'exclusion de la log-loss
(`exclusions.containsKey(kMotifBeneficeCoteAbsente) == false`).

**PC-21 est CLOS sur le plan du raccordement.**
