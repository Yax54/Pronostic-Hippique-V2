# REPRISE INTÉGRALE APRÈS L'EXPERTISE FABLE 5.2
## Sauvegarde vérifiée, correction RM-02, inventaire des obligations restantes

Date : 13 décembre 2026.
Branche : `main` exclusivement. Aucun push n'a été effectué par cette intervention.
Ce document ne remplace ni `SUIVI_REPRISE_CHANTIER56.md`, ni `REGISTRE_ARBITRAGES_CHANTIER56.md`,
ni `RECHERCHE_MATHEMATIQUE_CHANTIER56.md` : il les complète et renvoie à eux.

---

## 1. Sauvegarde intégrale — ce qui a été fait, ce qui est prouvé

### 1.1 État de départ vérifié `[MESURÉ]`

| Élément | Valeur constatée |
|---|---|
| Branche | `main` |
| HEAD local | `20f0797` (avant travaux de cette reprise) |
| `origin/main` | `24bb118` |
| Commits locaux non publiés | **15** (`git rev-list --count origin/main..HEAD` = 15) |
| Arbre de travail | propre (`git status --porcelain` vide) |
| `git stash list` | vide |
| `git fsck` | aucun objet corrompu ; 5 commits non référencés (dangling), sans perte |
| Worktrees attachés | `/home/user/jalon` (`0168d3f`, HEAD détaché) et `/tmp/wt_base` (`3c8372a`, HEAD détaché) |
| Espace disque | `/dev/root` 37 Go, 33 Go utilisés, **3,5 Go libres (91 %)** |

**Contrôle des deux worktrees :** `git merge-base --is-ancestor` confirme que `0168d3f` **et**
`3c8372a` sont tous deux des **ancêtres de `main`**. Aucun travail propre à ces worktrees n'est
donc hors de `main` ; le bundle `--all` les capture de toute façon (voir §1.3). `[DÉMONTRÉ]`

### 1.2 Inventaire exhaustif et empreintes `[MESURÉ]`

Répertoire de travail : `/home/user/sauvegarde_integrale_20261213/`.
Script : `/home/user/scripts_intervention/inventaire_sauvegarde_20261213.sh` (lecture seule).

| Inventaire | Fichiers | Fichier d'empreintes |
|---|---|---|
| Dépôt (fichiers **suivis**) | **1 538** | `INVENTAIRE_DEPOT.sha256` |
| `/home/user/recherche_math/` (tout) | **13 343** | `INVENTAIRE_RECHERCHE_MATH.sha256` |
| `/home/user/expertise_globale_20261212/` | **13** | `INVENTAIRE_EXPERTISE.sha256` |
| `/home/user/scripts_intervention/` | **26** | `INVENTAIRE_SCRIPTS_INTERVENTION.sha256` |
| `/home/user/.verrou_intervention_corrective_20261212/` | inclus | `INVENTAIRE_VERROU.sha256` |
| Bundles de `points_restauration/` | **14** | `INVENTAIRE_BUNDLES.sha256` |

Détail du corpus (`recherche_math/corpus/`, **754 Mo**) :

| Sous-dossier | Fichiers mesurés |
|---|---|
| `brut/` | 5 336 |
| `admissible/` | 5 301 |
| `rapports/` | 2 614 |
| `temoin_avant_course/` | 58 |
| `extraits/` | 4 |

Arborescence complète : `ARBORESCENCE_RECHERCHE_MATH.txt` (591 674 octets).
État Git complet au moment de la sauvegarde : `GIT_ETAT.txt`.

### 1.3 Archives produites `[MESURÉ]`

| Archive | Contenu | Taille | SHA-256 |
|---|---|---|---|
| `A0_bundle_20f0797_20261213.bundle` | historique Git complet (`--all`, worktrees inclus) | 14 221 948 o (≈ 13,6 Mo) | `e136f376004c227a884814085ec1596898da643301e3f043aaca45425421e6b5` |
| `A1b_depot_complet_strict_20f0797_20261213.tar.gz` | dépôt **complet et corrigé** (voir §1.4) | 100 Mo | voir `EMPREINTES_ARCHIVES.sha256` |
| `A2_recherche_math_20261213.tar.gz` | corpus brut + préparé + rapports + extraits + scripts + journaux | 74 572 374 o | `61e820be0b2cc6d72d07b3b2873b57e169c6e5e7741a75be7d0d82370d0b1b3a` |
| `A3_documents_expertise_20261213.tar.gz` | expertise, errata, scripts d'intervention, verrou, inventaires, état Git | 845 267 o | `f61bbc1ae8f2d63c8eeba5548407ea55b2abd4af926658e591885a6dc01d8e6e` |
| `A1_depot_git_20f0797_20261213.tar.gz` | **première tentative, incomplète** — conservée comme preuve (voir §1.4) | 87 Mo | `db064330c6ea8f977fbdd682173694fc3b2feb9327f82e20a0315005bfd2d75e` |

Note de dimensionnement : le corpus de 754 Mo se compresse en 74,5 Mo (facteur ≈ 10,1) `[MESURÉ]`.

### 1.4 Défaut de sauvegarde détecté et corrigé `[DÉMONTRÉ]`

La première archive `A1` excluait `flutter_app/build` **en entier**. Or `git ls-files` montre
qu'**un fichier suivi** vit sous ce chemin :

```
android/build/reports/problems/problems-report.html    (1 fichier suivi sur 1 538)
```

La vérification `sha256sum -c INVENTAIRE_DEPOT.sha256` sur la restauration de `A1` a donc rendu :

```
sha256sum: android/build/reports/problems/problems-report.html: No such file or directory
android/build/reports/problems/problems-report.html: FAILED open or read
WARNING: 1 listed file could not be read
```

**C'est exactement le type d'écart qu'une sauvegarde non vérifiée laisse passer.** Correction :
`A1b` exclut des sous-arbres précis (`build/web`, `build/app`, `build/unit_test_assets`,
`.dart_tool`, `android/.gradle`, `android/app/build`) au lieu du dossier `build` entier.
`A1` est conservée : aucune preuve n'est supprimée.

### 1.5 Restauration de contrôle — deux environnements indépendants `[DÉMONTRÉ]`

Deux restaurations distinctes, hors du dépôt de production, par deux voies différentes :

**(a) Restauration par archives** — `/home/user/restauration_controle_A1b_20261213/`

| Contrôle | Résultat |
|---|---|
| Extraction `A1b` | `EXIT=0` |
| HEAD restauré | `20f0797520586eeb10098c242a93cb4018050ee9` — **identique** |
| **1 538 fichiers suivis** | `sha256sum -c` → **1 538 OK, 0 FAILED** |
| `git fsck` (erreurs/corruption/manquant) | **0** |
| Commits `origin/main..HEAD` | **15** — identique |
| Taille `.git` restaurée | 76 Mo |
| `recherche_math` restauré | **13 343 fichiers** — identique à l'inventaire |

**(b) Restauration par le bundle seul** — `/home/user/restauration_depuis_bundle_20261213/depot_bundle`

| Contrôle | Résultat |
|---|---|
| `git clone` depuis `A0_bundle` | `EXIT=0` |
| HEAD | `20f0797…` — **identique** |
| Fichiers suivis | **1 538** |
| `sha256sum -c` sur les 1 538 | **OK** (aucun écart) |

`git bundle verify` rend : « The bundle records a complete history. »

**(c) Empreintes** — `A2` : `sha256sum -c INVENTAIRE_RECHERCHE_MATH.sha256 --quiet` → **aucun écart**
(`RM_CHECK_EXIT=0`). `A3` : idem pour l'expertise (`EXP_CHECK_EXIT=0`).

### 1.6 Copie hors bac à sable — limitation déclarée, sans embellissement

**Aucun moyen de transfert externe n'est disponible dans cet environnement.** Mesuré :

- `which rclone aws gsutil azcopy` → **aucun** de ces outils ;
- aucune variable d'environnement de stockage objet (`AWS_*`, `S3_*`, `GCS_*`, `AZURE_*`,
  `RCLONE`, `DROPBOX`) ;
- **aucun serveur HTTP public n'a été créé** pour exposer les sauvegardes, conformément à la consigne.

**Conséquence, énoncée sans détour : toutes les archives ci-dessus sont sur le MÊME disque
(`/dev/root`) que les données qu'elles sauvegardent. Ce ne sont PAS des sauvegardes externes.**
Elles protègent contre une erreur de manipulation, une corruption de fichier ou une régression de
code ; elles **ne protègent pas** contre la perte du disque ou la fin de vie du bac à sable.

**Procédure de récupération privée** (à exécuter par l'utilisateur, hors de ma portée) :

1. Récupérer les quatre fichiers de `/home/user/sauvegarde_integrale_20261213/` :
   `A0…bundle`, `A1b…tar.gz`, `A2…tar.gz`, `A3…tar.gz`, plus `EMPREINTES_ARCHIVES.sha256`.
2. Vérifier l'intégrité après transfert : `sha256sum -c EMPREINTES_ARCHIVES.sha256`.
3. Restaurer le dépôt par l'une **ou** l'autre voie :
   `git clone A0_bundle_20f0797_20261213.bundle depot` **ou** `tar -xzf A1b_…tar.gz`.
4. Restaurer le corpus : `tar -xzf A2_recherche_math_20261213.tar.gz -C <cible>`.
5. Contrôler : `sha256sum -c INVENTAIRE_DEPOT.sha256` et
   `sha256sum -c INVENTAIRE_RECHERCHE_MATH.sha256` (fournis dans `A3`).
6. **Ne jamais** publier `A2` (corpus massif) ni `A3` (contient le verrou et l'inventaire des
   interventions) sur le dépôt GitHub : ce sont des données de recherche, pas du code.

Les archives ne contiennent **aucun secret** : ni `key.properties`, ni `.jks`, ni jeton GitHub
(voir §1.7). Elles peuvent donc être transférées par un canal chiffré ordinaire.

### 1.7 Clé de signature Android et identifiants — état constaté, aucun secret affiché

| Élément | État | Preuve |
|---|---|---|
| `android/release-key.jks` | présent, **2 794 o**, droits `-rw-------` (600) | `ls -l` |
| `android/key.properties` | présent, droits 600, 4 clés (`storePassword`, `keyPassword`, `keyAlias`, `storeFile`) | valeurs **masquées** à l'affichage |
| Clé ignorée par Git | **oui** | `android/.gitignore:11:**/*.jks` et `android/.gitignore:9:key.properties` |
| Clé dans l'historique | **non** | `git ls-files` ne liste que `android/key.properties.template` |
| Contenu du template | **espaces réservés uniquement** (`VOTRE_ALIAS`, mots de passe `VOTRE_*`) | aucune valeur réelle |
| Identifiants Git | `.git-credentials` droits `-rw-------` (600), `credential.helper = store` | remote : `https://github.com/Yax54/Pronostic-Hippique-V2.git` sans identifiant dans l'URL |
| Secrets suivis dans le dépôt | **aucun** | `git ls-files` filtré sur `key.properties|.jks|.keystore|firebase-admin|google-services.json` → rien |

**Ce qui manque, et qui ne dépend pas de moi** : une archive **chiffrée** de la clé. Le script
`/home/user/scripts_intervention/sauvegarde_cle_signature.sh` existe et a été éprouvé sur des clés
jetables, mais il exige une **clé publique** de l'utilisateur (OpenPGP ou RSA PEM). Tant qu'elle
n'est pas fournie, **la clé de signature n'existe qu'en clair, sur ce disque**. C'est la vulnérabilité
la plus sérieuse de l'ensemble, car perdre cette clé interdit définitivement toute mise à jour de
l'application sur le Play Store (`[DÉRIVÉ]` : la signature Android est immuable pour un même
`applicationId`).

---

## 2. Correction appliquée : RM-02 (Caen et Croisé-Laroche)

### 2.1 Anomalie `[MESURÉ]`

`ZoneTurfService._estHippodromeFrancais` écarte les hippodromes étrangers par deux listes noires :
`foreignCountries` (fragment de pays dans le libellé long) et `foreignTracks` (nom d'hippodrome).
Trois entrées de `foreignTracks` étaient **fausses** : `'CROISE LAROCHE'`, `'LE CROISE'` et `'CAEN'`.

### 2.2 Preuve apportée sur la donnée source PMU, non sur une déclaration `[MESURÉ]`

Le champ `hippodrome.pays` est **`null`** dans les programmes : le pays est porté par la **réunion**.
C'est précisément pourquoi la liste noire existait. En lisant le bon champ :

| Hippodrome | Réunions | `pays.code` | Courses |
|---|---|---|---|
| `HIPPODROME DU CROISE LAROCHE` | **7** | **`FRA`** (FRANCE) | 54 |
| `HIPPODROME DE CAEN` | **3** | **`FRA`** (FRANCE) | 26 |

Total : **80 courses réellement programmées et jamais chargées**. Ce chiffre recoupe exactement
celui du §14 de `RECHERCHE_MATHEMATIQUE_CHANTIER56.md` (80 courses sur 2 614, soit 3,1 %).

### 2.3 Correction

Retrait des trois entrées de `foreignTracks` (`lib/services/zone_turf_service.dart`).
**Aucun autre mécanisme touché** : ni poids, ni seuils, ni apprentissage, ni calibration, ni ELO,
ni normalisation, ni les 19 critères. Le `pays.code` reste ignoré comme avant — il n'y a **pas** de
refonte du filtre, seulement le retrait de trois entrées fausses.

### 2.4 Preuve de non-régression, contre-éprouvée `[DÉMONTRÉ]`

`test/non_regression_rm02_hippodromes_test.dart` — 4 tests qui exercent le filtre par son
**véritable chemin de production** (`ZoneTurfService.chargerProgramme` via `http.runWithClient`,
le même mécanisme que `test/support/corpus_pmu_replay.dart`), et non par un appel direct à une
fonction privée.

| Code testé | Résultat |
|---|---|
| Code **ANCIEN** (liste noire intacte) | **2 échecs** : Croisé-Laroche et Caen écartés à tort |
| Code **CORRIGÉ** | **4/4 réussis** |
| Hippodrome étranger (`SANTA ANITA PARK USA`) | écarté dans les deux cas → aucune régression du filtrage |
| Hippodrome français ordinaire (`VINCENNES`) | retenu dans les deux cas |

Script d'intervention par ancres comptées : `outils/rm02_caen_croise_20261213.py`
(« AUCUNE ÉCRITURE » si une ancre n'est pas trouvée exactement une fois).
Commit : `d9a0c24`. Analyse statique du périmètre : **No issues found**.

### 2.5 Ce que cette correction change, et ce qu'elle ne change pas

- **Change** : 80 courses du corpus de recherche seront désormais chargées si elles se présentent
  à nouveau. Les statistiques passées de l'application ne sont **pas** recalculées.
- **Ne change pas** : aucun pronostic déjà enregistré, aucun poids, aucun seuil, aucune connaissance.
- **Effet mesuré sur les mesures de recherche** : nul. Le corpus admissible de 2 534 courses a été
  constitué avec le filtre en place ; les courses de Caen et du Croisé-Laroche en étaient absentes.
  Les conclusions du document de recherche ne portent donc pas sur elles. Étendre le corpus à ces
  80 courses demanderait une nouvelle extraction (23 min) : **non fait**, car cela ne figure pas
  dans les travaux autorisés et changerait la composition de l'échantillon déjà analysé.

---

## 3. PC-21 — vérification de la conservation authentique des cotes

Question posée : les cotes utilisées sont-elles conservées avec leur horodatage, ou seulement
reconstituées ? `[MESURÉ]`

**Deux mécanismes coexistent, et il faut les distinguer :**

1. **`InstantaneT0` / `CoteT0`** (`lib/services/instantane_t0.dart`) — **conserve la cote par
   cheval, texte exact, au moment du calcul**, accompagnée de `instantT0` (`DateTime`, l'instant
   d'acquisition). `CoteT0` porte `numero` + `texte`, et `CoteT0.lire` refuse une valeur non
   textuelle. `[DÉMONTRÉ]` par les tests CT-01…CT-09 (`test/services/e10_pc21_cotes_consommees_test.dart`),
   exécutés lors de cette reprise : **9/9 réussis**. Ces tests couvrent : conservation exacte,
   empreinte inchangée, détection d'une cote altérée, actualisation sans écrasement des cotes de T₀,
   redémarrage, sauvegarde/restauration, rejeu reproductible, et **CT-09 : aucune cote manquante
   n'est reconstituée**.
2. **`IaPronostic`** (`lib/services/ia_memory_models.dart`) — ne conserve **que**
   `coteFavoriPmu` (une seule valeur, la cote du favori PMU) et `cotesPmuParNumero`, qui est le
   **dividende définitif du gagnant** relevé **après** la course dans `E_SIMPLE_GAGNANT`, pas une
   cote d'avant-course. `[DÉMONTRÉ]` par le commentaire de rectification de `roi_value_models.dart`
   (« 349 blocs sur 349 des captures n'ont qu'une ligne »).

**Ce qui reste indisponible, et qui est déclaré comme tel** : l'heure à laquelle la **source** a
publié la cote. `instantane_t0.dart` l'écrit noir sur blanc : « L'heure à laquelle la source l'a
publiée n'est pas portée par le partant ; elle n'est donc PAS conservée, et elle n'est pas
inventée. » Aucune valeur n'est fabriquée.

**Conséquence pour la recherche (§8 de votre consigne)** : le mouvement de cote et la mesure de β
du chantier 56 restent **non mesurables** sur les données actuelles, non par négligence mais faute
de couples réels `(C(t₀), C(t))` horodatés. La condition de levée est écrite au §18 du document de
recherche : conserver les deux scores et la cote aux deux instants (PC-21 en production), puis
estimer par logit conditionnel.

---

## 4. PC-19 — état réel du raccordement des outils

### 4.1 Ce qui est fait et démontré `[DÉMONTRÉ]`

- `lib/services/statistiques_comparatives.dart` (2 425 lignes) implémente :
  `lireQuatreReferences` (les **quatre références** : IA initiale T₀, PMU seule T₀, IA+PMU T−10,
  PMU seule T−10), `lireReferencePmu`, `amplitudeVariations`, `mouvements`, `qualifierAjustementPourCourse`,
  `mesurerParProfondeur`, `simulerPari`, `construireIndexIdentites`, `identitePmuPour`.
- La règle temporelle stricte est é prouvée : `pmuT0` **n'est jamais** servie par une acquisition
  postérieure à T₀ (Q2) ; une acquisition antérieure est admise (Q2bis) ; `pmuT10` exige
  `disponible_avant_t10 = 1`, et `0` comme `null` sont refusés (Q3) ; une référence absente rend
  `null` et **n'est jamais remplacée par une plus récente** (Q4).
- Raccordement jusqu'à l'écran : `StatistiquesComparativesPanel` → `IaTabStats` →
  `ia_performance_screen.dart:1012`. Trois maillons, vérifiés par lecture du code.
- **34/34 tests réussis** (`l3_e9_brique4_references_test.dart` + `l3_e9_d1_d4_panneau_raccordement_test.dart`)
  lors de cette reprise.
- L'arbitrage `C = S` (λ = 0) est **distinct** des quatre références : `iaPmuT10` est lu par
  `lireDernierEtatS`, pas par `lireReferencePmu`. La confusion redoutée n'existe pas dans le code.

### 4.2 Ce qui n'est pas fait `[MESURÉ]`

**Un seul consommateur** utilise ce service. Les autres consommateurs exigés par votre §6 —
Laboratoire IA, backtesting, simulations, audit, contrôles de l'apprentissage, ROI/rentabilité,
outsiders et synergie — **lisent encore leurs propres sources**, sans passer par les quatre
références. C'est un écart réel entre l'exigence (« raccordement intégral ») et l'état du code.

Raccorder ces consommateurs n'est pas une correction d'anomalie : c'est un **changement
d'architecture** qui toucherait le Laboratoire (PC-11), le backtesting et l'analyse des outsiders.
Cela modifierait des chiffres affichés à l'utilisateur. Je ne l'entreprends pas sans votre accord,
conformément à votre §5 (« poursuivez les corrections indépendantes ») et à votre §6 qui demande
une démonstration par les chemins de production — démonstration qui n'aurait de sens qu'après
l'arbitrage des onze points du §16.

---

## 5. Inventaire unique des obligations restantes — 7 catégories

Chaque obligation est rangée dans **une seule** catégorie, la plus défavorable qui soit exacte.

### Catégorie 1 — Corrigé et démontré

| Réf. | Objet | Preuve |
|---|---|---|
| RM-02 | Caen et Croisé-Laroche ne sont plus écartés (80 courses) | `d9a0c24` ; 4 tests contre-éprouvés (2 échecs sur l'ancien code) |
| PC-21 | Cotes consommées conservées avec `instantT0` | CT-01…CT-09, **9/9** |
| PC-13 / E10-03 / NA-17 | Formule S (FS-01…07) | commit `1662c1c`, groupe ciblé EXIT=0 |
| FS-04 | ELO de T₀ conservé hors empreinte | `fca9374`, 11 tests |
| NA-08 | Trace durable des contrôles | `2137262`, TC-01…12 |
| PC-09 / E10-06 / E10-07 | Contrôles W, P, C | `cc25735`, AFF-01/02 |
| GF1 | Régression corrigée | `99bc7df`, détecteur contre-éprouvé |
| NA-16 / entraîneur figé / `meta-v1` | Résiduels | `0f6cada`, 77 fichiers, EXIT=0 |
| NA-19 | Probabilités du marché, Harville, outsiders, barème de mise | `65e721a`, 80 fichiers, EXIT=0 |
| Places payées (2 de 4 à 7, 3 à partir de 8) | Simple Placé et Placé du G+ | `0f7a288`, PL-01…07, VP-01…05 |
| Alertes de résultat | Simple Placé décidé par `E_SIMPLE_PLACE` | `111a3f4`, AS-01…04 |
| PC-10 (BL2-A12, BL2-A19) | ROI chiffré sur Simple Gagnant uniquement, requalifié | `1a4e808`, RW-01…03 |
| NA-19 (widgets) | Feuille de pari, débordement du badge | `1820b49`, BS-01…05 |
| Mise présélectionnée | Supprimée par arbitrage rendu | `a75181a`, BS-06 |
| PC-10 second temps | ROI aux rapports officiels, effectifs corrigés | `4fdf3ec`, EF-01…04, RO-01…09 |
| Mémoire IA / places payées | Écart mesuré, règle protégée intacte | `9006b74`, MP-01…07 |
| Tickets Placé historiques | Recensement en lecture seule, onglet d'audit | `8877d54`, RT-01…09 |
| Recherche mathématique (PC-04, 05, 06, 07, 14, 20, NA-20, sections A–F) | 2 534 courses, mesures complètes | `484735c`, `b3b1d3c`, `2c5ff07`, `51164e3` |
| Variantes Dart isolées | Fonctions pures non branchées | VM-01…18, `+18` |
| PC-19 / É9 brique 4 | Les quatre références, règle temporelle stricte | 34/34 tests |

### Catégorie 2 — Corrigé mais validation incomplète

| Réf. | Objet | Ce qui manque |
|---|---|---|
| PC-10 | ROI et gain net | Jamais validé par une **suite complète EXIT=0 dans le vrai dépôt**. Les seules suites complètes jouées l'ont été sur une copie figée de `b744175` (`+6122 ~1 −7`) |
| Tous les lots ci-dessus | — | Aucun n'a été soumis à la suite globale postérieure à son commit |
| PC-21 | Cotes conservées | Le chemin `IaPronostic` (mémoire de travail) ne conserve **pas** de cote par cheval à T₀ : seuls les instantanés `c56_*` le font. Non unifié |
| PC-09 | Contrôles statistiques | Raccordements complémentaires non faits (votre §9) |
| NA-19 | Fourchettes Tiercé/Quarté/Quinté et « facteur cote » de `gain_calculator.dart` | **Aucune source retrouvée** ; valeurs conservées et requalifiées, jamais justifiées |

### Catégorie 3 — Partiellement corrigé

| Réf. | Objet | État exact |
|---|---|---|
| PC-08 | Probabilités et calculs financiers | Fait : probabilités du marché, Harville, barème de mise. **Non fait** : fourchettes de gains Tiercé/Quarté/Quinté, « facteur cote » sans source, outils d'audit des gains |
| PC-19 | Raccordement des outils | Fait : service complet + panneau + onglet. **Non fait** : les 8 autres consommateurs (Laboratoire, backtesting, simulations, audit, contrôles d'apprentissage, performances, ROI, outsiders/synergie) |
| PC-11 | Laboratoire IA | Partiel : les moyens existent (simulations, intervalles, profondeurs). **Non vérifié** : multiplicateurs neutres à 1,00, moyennes pondérées, séparation apprentissage/expérimentation, conservation des paramètres réels, scénarios 1,40 / 1,30 / 0,00 |
| PC-15 | 22 anomalies du BLOC 2 | Réexamen non fait ; `audit/RAPPORT_BLOC2.md` (1 358 lignes) non repris point par point |
| PC-16 | Performances | Non traité |
| É10 renforcée | LOTS 1, 2, 3 | LOTS 1 et 2 largement traités ; raccordements du LOT 3 non tous vérifiés |
| Consommateurs de la règle « placé » | `alert_service.dart`, étoile du calendrier, stats par label | Repli conservé ; appartenance au périmètre « placé » non tranchée |

### Catégorie 4 — Variante isolée expérimentée (rien d'activé)

| Variante | Mesure établie | Bloquée par |
|---|---|---|
| `softmax(β·C)` à la place du score affiché | calibration ECE 36,33 → 0,73 pt | **ARB-A11** |
| Musique V-M3 (suffixes d'obstacle, `0` = 10ᵉ) | log-loss −0,0107 [−0,0194 ; −0,0009] ; obstacle −0,0537 | **ARB-A7** |
| Poids ré-estimés par vraisemblance (V6) | log-loss −0,087 ; concordance +0,027 | **ARB-A6** |
| `E` à cinq champs externes contre λ = 0 | log-loss −0,0250 [−0,0428 ; −0,0068] | **ARB-RM3** |
| `poidsRel` neutralisé ou inversé (galop) | log-loss −0,0020 / −0,0038 | **ARB-RM1** |
| ELO centré sur 1 500 | concordance du critère 0,520 → 0,585 | **ARB-A8** |
| Verdict Placé réglementaire R1 | 0 erreur sur 2 534 contre 30 | **ARB-57** |
| Divergence `ln(p_modèle/p_marché)` (V-D1) | **écartée** : pire que l'existant | clos |
| V-G1 discipline par réduction relative | **écartée** : doublon du critère record | clos |
| V3/V4 dénominateurs corrigés seuls | **écartées** : dégradent (−2,24 pts) | clos |
| V2 large exclusion des absents | **écartée** : retire de vrais perdants | clos |
| Correction d'unité de NA-04 | **écartée** : il n'y a pas d'erreur d'unité | clos |

### Catégorie 5 — En attente d'arbitrage

Onze points du §16 (`ARB-A11`, `ARB-RM4`, `ARB-A6`, `ARB-A6 bis`, `ARB-57`, `ARB-A7`, `ARB-A8`,
`ARB-A4`, `ARB-A5`, `ARB-RM1`, `ARB-RM2`, `ARB-RM3`, `ARB-A13`) plus `ARB-57` détaillé au §6
ci-dessous. Tous touchent un mécanisme protégé. **Aucun n'est appliqué.**

### Catégorie 6 — Non réalisé

| Réf. | Objet |
|---|---|
| É10 | Fin de la vérification des LOTS 1/2/3 et de tous leurs raccordements |
| É11 | Performances, stockage, temps de traitement, consommation, sauvegardes |
| É12 | Validation et clôture technique |
| PC-12 | Documentation officielle consolidée |
| PC-16 | Performances |
| PC-15 | Réexamen des 22 anomalies du BLOC 2 |
| PC-19 | Les 8 consommateurs restants |
| PC-11 | Vérification du protocole et des trois scénarios |
| BLOC 3 | **Interdit sans validation** : affichage adaptatif, zoom tactile global, compatibilité smartphones/tablettes, une seule APK |
| Agent IA indépendant | Après le BLOC 3 |
| Suite globale EXIT=0 | **Jamais obtenue dans le vrai dépôt** |

### Catégorie 7 — Non mesurable avec les données disponibles

| Objet | Ce qui manque |
|---|---|
| β de la formule du chantier 56 | Couples réels `(C(t₀), C(t))` horodatés. Protocole écrit au §18 |
| Critère R (mouvement de cote) en conditions réelles | Idem ; NA-23 |
| Heure de publication des cotes par la source | Non portée par le partant ; `null` assumé, jamais inventé |
| Calibration de `softmax` sur ≤ 6 partants | 125 courses : trop peu |
| ELO à incertitude | Non mesuré |
| Critères jockey, hippodrome, terrain à petits effectifs | Lissage bayésien non mesuré |
| Probabilités d'ordre (Couplé, Tiercé, Quarté+, Quinté+) | Non traitées |
| Poids réellement appris sur l'appareil de l'utilisateur | Les mesures utilisent les poids par défaut |
| Part de paris réellement chiffrables sur l'appareil | Aucune mesure sur données utilisateur |
| Confirmation indépendante des variantes | L'échantillon d'épreuve a servi à sélectionner : ce n'est pas un échantillon neuf |

---

## 6. Ce qui exige un téléphone réel

| Obligation | Pourquoi |
|---|---|
| É11 — consommation réelle (CPU, mémoire, batterie) | Non simulable : dépend du matériel |
| É11 — temps de traitement sur données de l'utilisateur | Le corpus ne rejoue pas les performances d'un appareil |
| Poids réellement appris sur l'appareil | L'état d'un téléphone n'est pas reconstituable |
| Part de paris chiffrables sur données réelles | Dépend de l'historique de l'utilisateur |
| BLOC 3 — affichage adaptatif, zoom tactile, tablettes | Exige des tailles d'écran et des densités réelles |
| Vérification de la clé de signature sur un build installé | Exige une installation réelle |

---

## 7. Protections respectées par cette reprise

Aucune modification apportée : descente de gradient, poids d'apprentissage, seuils IA, TOP3 Learning,
formules historiques protégées, ELO, calibration et normalisation de production, connaissances
acquises, `reduce(MAX)`, VerdictGain, verdicts B0/B1, règles B1-T12, mise par composante du
Gagnant+Placé, intitulé « Gain gagné », périodes des stats IA, `analyseJourneeComplete()`, cotes,
β = 1, λ = 0, R = 30 min, Σ poids bruts = 1,26, `_maxPronostics = 600`, `_maxPronosticsAge = 90`,
18 coefficients externes désactivés, `kPurgeE1CActivee = false`, règles métier PMU.

Vérifié par `git diff --stat` : seul `lib/services/zone_turf_service.dart` a été modifié.
Aucun recalcul rétroactif. Aucun ticket historique réécrit. Aucun attendu modifié pour faire
passer un test.
