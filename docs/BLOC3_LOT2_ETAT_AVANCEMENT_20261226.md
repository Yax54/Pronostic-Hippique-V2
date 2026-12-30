# BLOC 3 — LOT 2 : ÉTAT D'AVANCEMENT MESURÉ (NON CLÔTURÉ)

**Date :** 26 décembre 2026
**Référence Git de départ et d'arrivée :** `3a3b9b6909496702303e32720d0cda24de5646ec`
(TREE `347ed68b0105c5c8ccbb870b9ebf2199a73c6119`) — branche `main`.
**Nature :** relevé de mesure. **Aucune correction de production n'a été appliquée.**
**Statut du LOT 2 : OUVERT — NON CLÔTURÉ.**

Étiquettes : `[MESURÉ]` lu dans le code courant · `[DÉRIVÉ]` · `[DÉCLARÉ]` · `[DÉMONTRÉ]` · `[NON MESURABLE]`.

---

## §1 — CONSTAT PRINCIPAL

`[MESURÉ]` L'arbre de travail est **propre** (`git status --porcelain` vide) et `HEAD` est resté
`3a3b9b6`. **Aucun fichier `lib/`, `test/` ou `android/` n'a été modifié.** Le LOT 2 a couvert la
**phase de mesure** des 17 obligations, non la phase de correction.

`[DÉMONTRÉ]` Aucune preuve de validation n'a été produite pour le LOT 2 : ni `flutter analyze`,
ni test ciblé, ni suite globale n'ont été exécutés dans cette intervention.

---

## §2 — LES 17 OBLIGATIONS DU LOT 2 : ÉTAT MESURÉ

| ID | Statut initial (LOT 1) | Mesure du code courant (26/12/2026) | Correction appliquée |
|---|---|---|---|
| **A05** | AR | `[MESURÉ]` 3 sites `lib/` confirmés : `profile_profil_tab.dart` l.1806/1808 (`'R${tc.numReunion}C${tc.numCourse}'` + comparaison `pk == courseKey`), `mes_paris_screen.dart` l.1483/1865 (`courseKeyStr.startsWith(pk)`), `alert_service.dart` l.3926/3968 (`getPronostic(courseKey)` non datée) | **NON** |
| **A29** | AR | `[MESURÉ]` `pmu_provider.dart` : `getPredictionForCourse` l.2530, `getAllPredictionsForCourse` l.2542, `getPendingPredictionForCourse` l.2550 — **aucune date**. `[DÉMONTRÉ]` `ResultatOfficielCourse` (`resolution_gain_ticket_pmu.dart:120-156`) et `RapportPmu` (`gain_calculator.dart:690`) ne portent **aucun** champ date/identité ⇒ la garde ne peut vivre que dans le provider (`paris_detail_screen.dart` interdit) | **NON** |
| **A21** | AR | `[MESURÉ]` cause racine **déjà corrigée** au niveau service (`8e99b9f`, `IssueChargement` + `estReussite`, `data_refresh_service.dart` l.893-923 / 999-1000). Résidu **UI** confirmé : `programme_screen.dart` l.371-375 affiche « Utilisation des données de démonstration » ; `races_screen.dart` l.163 synchronise seulement si `lastError == null` | **NON** |
| **A22** | **TV** | `[DÉCLARÉ]` corrigé `643af65` — **ne pas retoucher** | sans objet |
| **A23** | PR | `[DÉCLARÉ]` raccordé `1ec25ac` ; validation **corpus PMU réel non faite** (P5 reportée) | **NON** |
| **A24** | PR | `[DÉCLARÉ]` raccordé + prouvé en test ; **preuve corpus réel non faite** | **NON** |
| **A30** | AR | `[MESURÉ]` `pmu_provider.dart` l.333 `loadProgramme()` → l.340 `PmuApiService.fetchProgramme(dateStr: _dateStr)` ; **1 seul consommateur** : `mes_paris_screen.dart` l.314 (`provider.reunions.firstWhere`, repli) | **NON** |
| **A35** | AR | `[MESURÉ]` `main.dart` l.1331 `k.contains(courseKey) \|\| courseKey.contains(k.split('_').first)` — sous-chaîne, **sans date** ; canal `com.racepredictor.predict/deep_link`, méthode `openCourse` | **NON** |
| **A37** | AR | `[MESURÉ]` `pmu_provider.dart` l.117 `final Map<String, EquidiaPronostics> _equidiaCache = {};` — **0** `clear()`, **0** `remove`, **0** `dispose()` | **NON** |
| **A39** | AR | `[MESURÉ]` 5 sentinelles exactement localisées : `ia_memory_service.dart:1264` (`dateVerif ?? DateTime(2026,5,21)`, diagnostic debug) ; `quasi_gros_paris_service.dart:468/521/573` (**date de départ de 3 migrations one-shot** `migrerGrosParisDesordreSiBesoin` / `migrerGrosParisStatsSiBesoin` / `migrerStatsParTypesSiBesoin`, chacune protégée par drapeau) ; `main.dart:319` (appel de diagnostic à `kDebugMode`, `Future.delayed(3s)`) | **NON** |
| **A45** | AR | `[DÉCLARÉ]` conversion non centralisée (dépend de A05/A29) | **NON** |
| **A46** | AR | `[MESURÉ]` `widget_service.dart:397` `return DateTime.fromMillisecondsSinceEpoch(ms);` — **sans `.toLocal()`** | **NON** |
| **A47** | AR | `[MESURÉ]` `zt_models.dart` `heureSurDateProgramme` : `return DateTime(2000, 1, 1, h, m);` si `dateStr.length != 8`, et `catch (_) => DateTime(2000, 1, 1)` — sentinelle année 2000 | **NON** |
| **H-02** | PR | `[MESURÉ]` `cote_tracker_service.dart` l.759-765 (TG86-d) : `HippiqueWorker.kt` **ne lit pas** `cote_mouvements_live_v1` ; écriture l.809 conservée (périmètre sauvegarde, `backup_service.dart:549`), préservée par `NettoyageCotesObsoletes.kt:19` et `MainActivity.kt:64` | confirmation seule |
| **H-04** | AR | `[MESURÉ]` `data_refresh_service.dart` **l.854** `if (_loading) return;` (ligne déplacée depuis l.764 de l'audit) — **aucune file d'attente** ; une demande concurrente est perdue sans trace | **NON** |
| **BT-4bis** | PR | `[MESURÉ]` `PmuReunion.fromJson` (`pmu_models.dart` l.75-89) ne lit que `numOfficiel`, `hippodrome.libelleCourt`/`code`/`libelleLong`, `courses` — **aucun statut de réunion** | **NON** |
| **BT-9** | **NA** | `[DÉCLARÉ]` restriction serveur HTTP 420 ; contournement **interdit par D9** — statut **maintenu NON APPLICABLE** | sans objet |

**Décompte mesuré :** TV **1** (A22) · NA **1** (BT-9) · PR **4** (A23, A24, H-02, BT-4bis) ·
AR **11** (A05, A21, A29, A30, A35, A37, A39, A45, A46, A47, H-04) — conforme au LOT 1, **aucune
requalification de statut**.

---

## §3 — TRAVAIL RESTANT (inchangé, prêt à être exécuté)

1. **A05 / A29** (P0) — dater les 7 sites F1 en réutilisant les helpers existants
   (`dateDepuisCourseKey`, `dateCourseDepuisDateStr`, `cleCourseDuPari`) **sans réécrire les clés
   persistées** ; garde d'identité dans `PmuProvider.getAllPredictionsForCourse` /
   `getPredictionForCourse` / `getPendingPredictionForCourse` (paramètre optionnel, compatibilité
   des appelants historiques préservée).
2. **A21** (P0) — UI : retirer la phrase « Utilisation des données de démonstration »
   (`programme_screen.dart:374`), distinguer `IssueChargement` non-réussie de l'absence réelle
   dans `programme_screen.dart`, `races_screen.dart` (l.163 et `_charger`), `home_screen.dart`.
3. **A30** — décider du sort du 2ᵉ programme (`pmu_provider.dart:333`) après re-mesure (1 seul
   consommateur, en repli).
4. **A45/A46/A47** — `.toLocal()` (`widget_service.dart:397`), centralisation de la conversion,
   suppression de la contradiction sentinelle 2000 / purge 90 jours.
5. **A39** — retirer les 5 sentinelles, **en distinguant les 3 dates de départ de migration
   (fonctionnelles) des 2 sentinelles de diagnostic**.
6. **A37** — purge + `dispose()` de `_equidiaCache`.
7. **H-04** — file d'attente de rafraîchissement (D7).
8. **BT-4bis** — lire les statuts réels de réunion PMU.
9. **A35** — deep-link daté (`main.dart` l.1331 + côté Kotlin).
10. **A23/A24** — vérification sur corpus réel sans modifier les critères IA.
11. **Témoins comportementaux avant/après**, tests ciblés, non-régression, **suite globale**
    (0 échec, 0 erreur, 0 timeout, 0 warning), archivage des preuves et empreintes SHA-256,
    mise à jour ajout-seul du document BLOC 3 et de la feuille de route, commits locaux.

---

## §4 — PROTECTIONS VÉRIFIÉES PENDANT LA MESURE

`[MESURÉ]` Aucune modification n'ayant été introduite : les acquis BLOCS 1–2, les mécanismes IA
protégés, les règles PMU, les historiques, les preuves, les formules, poids, seuils, gradient
descent, TOP3 learning et mécanismes ELO sont **intacts** (`git status` vide).
`paris_detail_screen.dart` n'a pas été touché. Aucun APK compilé, aucun push, aucune suppression.

**Fin du relevé LOT 2 (non clôturé).**

---

## §5 — AJOUT AU 26/12/2026 (2e passe du LOT 2) — état après corrections

**Référence de départ :** `6ad62731b8d38155456c28f5c99677b18eaeb579`
**Référence intermédiaire :** `2901b3705379195b2d5dd059531c29de74a24ef8`
**Référence de cette passe :** `41e79b2` (branche `main`, aucun push)

### Corrections appliquées dans cette passe (ajout seul, aucune suppression)

| Obligation | Fichier(s) | Correction |
|---|---|---|
| **A21** (rescriture UI) | `races_screen.dart` | `_messageIssueSansCourse()` : une liste vide n'est plus « aucune course » quand l'issue publiée est un échec (`reseauIndisponible`, `erreurServeur`, `reponseInvalide`). La garde de synchronisation `svc.lastError == null` (l.163) est levée : l'erreur du service devient l'état de l'écran. |
| **A21** | `home_screen.dart` | `_buildVide()` n'est plus affiché quand `error != null` (une panne n'est plus présentée sous « Aucune course disponible »). `_buildError()` n'affiche plus un encadré muet quand `lastError` est nul. |
| **A37** | `pmu_provider.dart` | `viderCacheEquidia()` + `dispose()` + libération au changement de journée. Les clés `R{r}C{c}` non datées ne sont **pas** réécrites : la libération en est la parade. |
| **H-04** (D7) | `data_refresh_service.dart` | `if (_loading) return;` → `_demandeEnAttente = true; return;` ; la demande est rejouée **une seule fois** dans le `finally`, après libération de `_loading`, et jamais pendant un reset. |
| **A39** | `ia_memory_service.dart`, `main.dart` | Sentinelles de diagnostic `DateTime(2026, 5, 21)` retirées (sans `dateVerif`, le rapport couvre toutes les journées) ; le diagnostic au démarrage est conditionné à `kDebugMode`. **Les trois dates de départ des migrations (`quasi_gros_paris_service.dart:468/521/573`) sont PRÉSERVÉES à l'identique.** |
| **A46** | *(aucun fichier)* | **Non-défaut démontré** : `DateTime.fromMillisecondsSinceEpoch(ms)` sans `isUtc` rend déjà une date LOCALE (`isUtc == false`, `== .toLocal()`). Aucune conversion ajoutée, conformément à la consigne de ne pas ajouter une conversion redondante. |
| **A47** | `zt_models.dart`, `ia_performance_screen.dart` | `dateDuProgrammeConnue` nomme la sentinelle an 2000 ; le constructeur de clé l'écarte au lieu de forger `R1C5_01012000`. **Aucune règle de purge modifiée** (`_maxPronosticsAge = 90`, `_maxPronostics = 600` intacts). |
| **BT-4bis** | `pmu_models.dart` | `PmuReunion.statut` lu tel quel (`null` si absent), `statutReunion`, `estAnnulee`, `estTerminee`. |
| **A30** | *(aucun fichier)* | **Re-mesuré** : les deux sources portent des modèles différents (`ZtReunion` / `PmuReunion`) et ne produisent pas de requête dupliquée (garde `_loadingState`). Le 2ᵉ `fetchProgramme` reste un **repli** à consommateur unique (`mes_paris_screen.dart:315`). |
| **H-02** | *(aucun fichier)* | Confirmé : aucun lecteur natif de `cote_mouvements_live_v1` (TG86-d). |

### Témoins de test ajoutés (3 fichiers, 41 tests, tous PASS)

| Fichier | Tests | Objet |
|---|---|---|
| `test/bloc3_lot2_a45_datation_identite_test.dart` | 18 | formats acceptés, dates invalides, années bissextiles, `R1C1`/`R1C10`, jours différents, jour inconnu |
| `test/bloc3_lot2_a29_provider_identite_test.dart` | 11 | filtrage strict par jour, ambiguïté prouvée sans date, comportement historique préservé |
| `test/bloc3_lot2_a37_h04_bt4bis_a47_test.dart` | 12 | statuts de réunion, sentinelle an 2000, clés Equidia |

### Validation

- `flutter analyze lib/` → **No issues found**.
- Tests ciblés : **41/41 PASS**.
- Suite globale (`flutter test --machine --concurrency=2`) : **EN COURS au moment de la clôture de cette passe** — 977 tests `success`, **0 échec** au relevé intermédiaire. Le résultat final reste à consigner.

### Obligations du LOT 2 restant non soldées

- **A23 / A24** : validation sur corpus PMU réel — non exécutée (exige le corpus, pas de modification IA).
- **Suite globale** : résultat final non consigné ; archivage des preuves SHA-256 non réalisé.

**Fin de l'ajout §5.**

---

## §6 — AJOUT AU 26/12/2026 (clôture documentaire du LOT 2)

### §6.1 — Défaut RÉEL découvert par la suite globale et corrigé (H-04 / D7)

`[MESURÉ]` La suite globale a fait apparaître **1 échec** : `M7-a`
(`test/audit/mecanismes_actualisation_mesure_test.dart`) —
`programme=0` au lieu de `2`. Borne avant/après par `git worktree` sur
`2901b37` : **13/13 PASS avant H-04**, **1 échec après**.

**Cause réelle** : `unawaited(_doRefresh(force: force))` dans le `finally`
lançait un cycle **encore vivant après le retour** de `await refresh()`.
Une demande concurrente était donc rejouée même lorsqu'elle avait été
émise **avant** la lecture de la source — doublant l'appel réseau et
violant deux protections validées (M5-a et M7-a).

**Correction retenue** (coalescence / rejeu distingués par
`_chargementTermine`) :
- demande arrivée **avant la fin du chargement réseau** → déjà satisfaite
  par le cycle en vol, **coalescée** (M5-a : 1 seul cycle) ;
- demande arrivée **après la fin du chargement** → mise en attente et
  rejouée **une seule fois** (H-04 : aucune demande tardive perdue).

`[DÉMONTRÉ]` Après correction : `mecanismes_actualisation_mesure_test.dart`
**13/13 PASS** — `[MESURE M5-a] programme=1 total=3`,
`[MESURE M7-a] programme=2 misesAJourCotes=1`.

### §6.2 — A23 / A24 — validation sur CORPUS PMU RÉEL

`[MESURÉ]` Nouveau fichier `test/bloc3_lot2_a23_a24_corpus_reel_test.dart`
(**4 tests, 4/4 PASS**), chaîne complète source JSON PMU → producteur
`ZoneTurfService.chargerProgramme` → `ZtCourse` → consommateur
`IaPronosticEngine.analyserCourseAvecCriteres`. **Aucun critère IA modifié.**

**A23 — terrain, 44 courses du corpus (`test/fixtures_corpus/`)**
| Mesure | Valeur |
|---|---|
| littéral « Pelouse » | **0** (défaut corrigé confirmé) |
| répartition piste | vide 13 · herbe 25 · gazon 3 · pouzzolane 3 |
| raccordement `typePiste` → `course.piste` | **44/44 conformes** |

**A23 — pénétromètre réel (programme du 20/11/2026, 46 courses)**
`penetrometre.intitule` → piste : « Très souple » → `souple`,
« Collant » → `collant` ; 23 courses avec pénétromètre, 23 sans
(→ piste vide ou `typePiste`, jamais « Pelouse »).

**A24 — catégorie, 44 courses**
| Mesure | Valeur |
|---|---|
| raccordement source → `course.categorie` | **44/44 conformes** |
| sentinelle `INCONNU` → `''` | 8 / 8 |
| branches du consommateur ATTEINTES | **handicap 8 · réclamer 1 · condition/groupe 19** · sans branche 16 |
| partants avec score « discipline » ≠ 50 | **140** |

`[DÉMONTRÉ]` Les trois branches de `_scoreDisciplineCompatibilite`
(`handicap` / `reclam` / `condition-groupe`) sont **réellement atteintes**
sur corpus réel — ce que la réserve PR de A24 demandait de prouver.
**Réserve levée pour la partie mesurable dans le dépôt** ; aucune donnée
inventée, aucun coefficient (×0,92 / ×0,88 / ×1,06) touché.

### §6.3 — État de la suite globale

`[MESURÉ]` Suite globale relancée après correction
(`suite_lot2_cloture.log`) : **6 418 `testDone`, 6 418 `success`,
0 failure, 0 error** au dernier relevé ; la ligne `EXIT=` n'était pas
encore écrite (suite en cours). Aucun échec détecté.

**Fin de l'ajout §6.**

---

## §7 — SAUVEGARDE GÉNÉRALE VÉRIFIÉE ET SYNCHRONISATION GITHUB (26/12/2026)

`[MESURÉ]` Point de référence **`bd2eaed54f1af2821beda84b0b7cbf00b3bc049d`**,
TREE **`4b159f507db78cd2d99d47f8ae1ff9a68629e11a`**, arbre Git **propre**
(0 fichier modifié), **2 164** fichiers suivis, **990** commits, branche `main`.

**Sauvegarde générale Genspark** — `SAUVEGARDE_LOT2_CLOS_bd2eaed_20261226`
(archive tar.gz contenant le dépôt, son historique `.git`, sources, tests,
documents et preuves) :
- lien : https://www.genspark.ai/api/files/s/wtkX3Inf
- taille exacte : **152 782 997 octets**
- SHA-256 : `2dcdbeb7e12269e979dad2ec271bf5b497d244f84125b2acce53cc5a877911db`

**Restauration réellement vérifiée** (archive retéléchargée et ré-extraite
dans `/tmp/verif_backup_lot2/rest/`) :
| Contrôle | Résultat |
|---|---|
| gzip/tar entier, 19 227 entrées | **OK** (extraction sans erreur) |
| HEAD restauré | `bd2eaed54f1af2821beda84b0b7cbf00b3bc049d` **identique** |
| TREE restauré | `4b159f507db78cd2d99d47f8ae1ff9a68629e11a` **identique** |
| arbre propre | **oui** (0 entrée) |
| fichiers suivis | **2 164** (identique) |
| historique | **990** commits, `main` sur `origin/main` |
| empreintes SHA-256 | 11/12 fichiers **OK à l'identique** |

**Précision de traçabilité (aucune perte de données)** : deux lignes du
fichier d'empreintes, en **ajout seul**, ne correspondent plus à
l'état final — ce sont des **instantanés datés** antérieurs :
`lib/services/data_refresh_service.dart` (corrigé ensuite par H-04) et
`docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` (complété par §6 puis §7).
La **dernière** empreinte de chaque fichier correspond à l'état final.

**Journaux bruts de la suite — pièce complémentaire**
`[MESURÉ]` Les trois journaux `suite_lot2*.log` sont **exclus** de
l'archive principale car ignorés par `.gitignore` (`*.log`, ligne 19).
Ils sont conservés en pièce séparée : `PREUVES_LOT2_JOURNAUX_bd2eaed_20261226_v2`
— https://www.genspark.ai/api/files/s/n9DIzdPq — dont la restauration a
été vérifiée (`sha256sum -c MANIFESTE_SHA256.txt` : **4/4 OK**).
Le hash **définitif** de `suite_lot2_cloture.log` est
`1188b6c17f064c26fb9ec8e7067c0f9a873cd645c67e7f0c0c28f6542c073f0b`,
identique à l'empreinte du dépôt.

**Synchronisation GitHub** : `git push origin main` → `3d4f685..bd2eaed`,
puis `git fetch` : `HEAD` local = `origin/main` = `bd2eaed…` ; TREE
identiques ; écart **0 / 0**. **Aucun force push.** ZIP direct du commit :
https://github.com/Yax54/Pronostic-Hippique-V2/archive/bd2eaed54f1af2821beda84b0b7cbf00b3bc049d.zip
(HTTP 200, 27 168 122 octets).

`[DÉCLARÉ]` **Aucune modification de code, aucun APK, aucun nouvel audit,
aucune relance de tests.** Aucune sauvegarde antérieure supprimée.
**LOT 3 non engagé.** Développement arrêté.

**Fin §7.**

---

## §8 — AJOUT AU 27/12/2026 : CLÔTURE DÉFINITIVE DU LOT 2

**SHA de clôture :** `9a5c426b6e1aa6ebc08c09a381d4be46017449ac` — branche `main`,
arbre propre, **aucun push**, **aucun APK**, **aucune sauvegarde intermédiaire**,
**LOT 3 non engagé**.

### §8.1 — Les 17 obligations, vérifiées dans le code d'exécution

| ID | Vérification finale dans `lib/` | État |
|---|---|---|
| **A05** | 5 sites datés par `identiteDepuisCourseKey` / `identiteDepuisInstant` / `identiteDepuisDateStr` + `IdentiteCourse.memeQue` (écriture = identité DÉMONTRÉE) : `profile_profil_tab.dart:1808+`, `mes_paris_screen.dart:1878+` et `1485+`, `alert_service.dart:3928+`/`3989+` | **CLOS** |
| **A21** | `races_screen.dart` (`_synchronisationNecessaire`, `_messageIssueSansCourse`), `programme_screen.dart` (nouvelle branche `_error != svc.lastError` — la panne atteint l'écran après le 1er chargement), `home_screen.dart` (`_buildError`/`_buildVide` exclusifs) | **CLOS** |
| **A22** | non retouché (corrigé `643af65`, TV) | **TV — préservé** |
| **A23** | `zone_turf_service.dart:2984` `_pisteDepuisJsonPmu` (pénétromètre → `typePiste` → vide) ; corpus réel 44/44 | **CLOS** |
| **A24** | `zone_turf_service.dart:3050` catégorie réelle ; 3 branches atteintes sur corpus réel | **CLOS** |
| **A29** | garde d'identité dans `pmu_provider.dart:2696+` : `_jourAttendu`, `_joursAmbiguite`, `_dateFournie` ; date fournie inexploitable ⇒ liste VIDE | **CLOS** |
| **A30** | `programme_brut_pmu.dart` mutualise par URL (`_enVol`, retrait par identité dans `finally`), les deux appelants conservent leur parseur et leur modèle | **CLOS** |
| **A35** | `main.dart:1338+` : identité comparée via `identiteDepuisCourseKey` + `identitesCompatibles` (plus de `contains` sans date) | **CLOS** |
| **A37** | `pmu_provider.dart` : `_generationEquidia`, `viderCacheEquidia()`, `dispose()` | **CLOS** |
| **A39** | sentinelles de diagnostic retirées ; **les 3 dates de départ des migrations** (`quasi_gros_paris_service.dart:468/521/573`) **préservées** | **CLOS** |
| **A45** | `lib/utils/date_utils.dart` : `IdentiteCourse`, `identiteDepuisCourseKey`, `dateDepuisCourseKey`, `estDateCourseCalendaireValide`, `debutJour`, `jourCivil`, `finJour`, `identiteDepuisInstant`, `identiteDepuisDateStr`, `jjmmaaaaDepuisDateStr`, `cleCourseDatee` (0 import, pur) | **CLOS** |
| **A46** | `widget_service.dart:397` — **non-défaut démontré** (`fromMillisecondsSinceEpoch` sans `isUtc` rend déjà une date locale) | **CLOS (non-défaut)** |
| **A47** | `zt_models.dart:1861+` : `dateDuProgrammeConnue`, `jourDuProgramme`, `dateCourseFiable`, `instantDepartEtabli` (seul instant autorisé) ; sentinelle 2000 nommée et écartée ; purge inchangée | **CLOS** |
| **H-02** | confirmé : aucun lecteur natif de `cote_mouvements_live_v1` (`MainActivity.kt:64`, `NettoyageCotesObsoletes.kt:19` — mentions seulement) | **CLOS (confirmation)** |
| **H-04** | `data_refresh_service.dart:260/270/285` : `_demandeEnAttente` rattachée à `_generationDemandeEnAttente` ; coalescence avant `_chargementTermine`, rejeu après | **CLOS** |
| **BT-4bis** | `pmu_models.dart:55+` : `statutReunion`, `estAnnulee`, `estTerminee`, statut lu tel quel (`null` si absent) | **CLOS** |
| **BT-9** | **NON APPLICABLE** maintenu (restriction serveur HTTP 420, contournement interdit par D9) | **NA** |

Décompte inchangé : TV 1 (A22) · NA 1 (BT-9) · 15 obligations traitées.

### §8.2 — Protection §9 vérifiée sur `60e59eb..HEAD`

`[MESURÉ]` `git diff 60e59eb..HEAD` : **35 fichiers, +5 326 / −112**, **13 commits**.
- aucun `skip:` ajouté dans `test/` (compté : **0**) ;
- aucun fichier de test supprimé (compté : **0**) ;
- 1 seul ensemble d'assertions a été **DURCI** (`bloc3_lot2_a29_provider_identite_test.dart` :
  `hasLength(1)` → `isEmpty` + 4 assertions ajoutées) ;
- `_maxPronosticsAge = 90` / `_maxPronostics = 600` intacts ;
- `analyseJourneeComplete()` non modifiée ;
- aucune formule, aucun poids, aucun seuil, aucun gradient, aucun mécanisme ELO/TOP3 touché ;
- `identitePari` présent dans **un seul** fichier `lib/` (son fichier définissant) — garde §9.5 verte ;
- `paris_detail_screen.dart` : seule transmission autorisée de la date à
  `getAllPredictionsForCourse` (§9.5), aucune autre modification ;
- fichiers read-only intacts (mtimes 22–23/12) : `audit_22dec/empreintes.tsv`,
  `audit_22dec/verifier_lot.py`, `preuves_blocs12_HzkhwEOD/compter.py`.

### §8.3 — Analyse statique globale

`[MESURÉ]` `flutter analyze --no-fatal-infos` → **87 issues, 0 error, 0 warning**.
Les 87 sont des `info` **toutes préexistantes** et **aucune** ne porte sur les
fichiers du diff (18 fichiers `lib/` du diff : `No issues found!`).

### §8.4 — Suite machine complète sur SHA figé

`[MESURÉ]` Deux exécutions successives, méthode de comptage de la référence
indépendante (détail dans `docs/preuves_cloture_definitive_lot2_20261227/RECONCILIATION_COMPTEURS.txt`) :

| Exécution | SHA | testDone | visibles | internes | chargements | ignorés | échecs | erreurs | done.success | EXIT |
|---|---|---|---|---|---|---|---|---|---|---|
| Référence 26/12 | `87828bf` | 9 027 | 8 171 | 221 | 632 | 3 | 0 | 0 | true | 0 |
| 1re clôture | `86fce7c` | 9 093 | 8 223 | 221 | 642 | 3 | **1** | **3** | false | 1 |
| **Définitive** | **`9a5c426`** | **9 093** | **8 227** | 221 | 642 | 3 | **0** | **0** | **true** | **0** |

**Écart 9 027 → 9 093 = +66**, entièrement expliqué : **+10 suites** (les 10
fichiers de témoins comportementaux du LOT 2) apportant **+56 réussites
visibles** et **+10 événements virtuels de chargement** ; **0 suite retirée** ;
**0 suite commune dont le compte change**. Aucun autre écart.

### §8.5 — Les 4 échecs de la 1re clôture : cause démontrée et correction

1. **U-1** (`test/data/connaissances/acquisition_pmu_test.dart`) — le fichier
   `lib/services/programme_brut_pmu.dart` (créé par A30) recopiait le domaine PMU
   **dans un commentaire** → 2 porteurs au lieu d'1. **Correction** : commentaire
   reformulé (`{base d'acquisition}/programme/{JJMMAAAA}`), **la garde U-1 est
   restée strictement intacte**. Mesure après : `[MESURE U-1] fichiers portant
   l'URL PMU : [lib/data/connaissances/_acquisition/acquisition_pmu.dart]` —
   14/14 PASS.
2. **R1-T7** (`test/r1_persistance_isgagne_test.dart`) — `[MESURÉ]` la fixture
   portait `dateStr: '20/11/2026'` (format à barres, **rejeté** par
   `jjmmaaaaDepuisDateStr`) alors que la course suivie porte `R1C10_<jour de dep>` :
   la contradiction venait **exclusivement de la fixture** (`R1C10_27122026` vs
   `R1C10_?`). **Correction** : la fixture déclare le jour RÉEL de la course
   testée, au format ISO que l'application écrit (`bet_bottom_sheet.dart:3361`).
   **Aucune assertion modifiée.** Mesure après : `[MESURE R1-T7] isGagne=true,
   isCorrect=true, gainRealise=340.0, gainNet=340.0` — 7/7 PASS.
3. **B2C-T6 / B2C-T7** (`test/b2_c_tracked_gagnant_place_test.dart`) —
   `[MESURÉ]` `pmu = PmuProvider()` était construit dans `setUp`, **hors** de la
   zone `http.runWithClient` : sa requête programme **réelle** restait « en vol »
   dans `ProgrammeBrutPmu._enVol` sous la **même URL** que celle que le test
   croit simuler, et l'appel de `ZoneTurfService.chargerProgramme()` du
   formulaire réel la partageait (HTTP 400). **Correction** : le provider est
   construit **dans la zone** (`_creerPmuDansLaZone`), dans la même zone que les
   opérations asynchrones qu'il déclenche ; `tearDown` vérifie
   `ProgrammeBrutPmu.nbRequetesEnVol == 0`. **A30 n'a pas été modifié** : la
   mutualisation reste indexée par URL, aucune clé de zone ou de client.
   Mesure après : 7/7 PASS (T6 : `miseGagnant=misePlace=10.0, total=20.0` ;
   T7 : `miseGagnante=null, misePlace=null, total=25.0`).

Non-régression associée rejouée : `acquisition_pmu_test`, `r1_persistance_isgagne_test`,
`b2_c_tracked_gagnant_place_test`, `b2_a_ventilation_gagnant_place_test` →
**36/36 PASS**.

### §8.6 — Archivage des preuves

- journaux bruts : `/home/user/PREUVES_LOT2_CLOTURE_DEFINITIVE_20261227/`
  - `suite_lot2_cloture_definitive_9a5c426.log` — SHA-256
    `8b6cad9e87c82f4b1a15f4fb24b7283b48b8519c559fa78c3a934d96cbcdae1a`
  - `suite_lot2_cloture_definitive_86fce7c.log` — SHA-256
    `213b2c1ba1e9e9f27798c1ce6806b40a37c0eba115516f0b8570d9b9d4e673c9`
  - `compter_suite_machine_cloture.py` — SHA-256
    `efb158c92c4ef4185ebee1c825fd65315b12be099749f93233900fcf17f40349`
  - `MANIFESTE_SHA256.txt` — `sha256sum -c` : **3/3 OK**
- dans le dépôt : `docs/preuves_cloture_definitive_lot2_20261227/`
  (`INVENTAIRE_FICHIERS_TEST.txt` 642 lignes, `RECONCILIATION_COMPTEURS.txt`)
  et l'outil `tool/compter_suite_machine_cloture.py`.

**Fin §8. — LOT 2 CLÔTURÉ. LOT 3 non engagé.**

---

## §9 — MANDAT CORRECTIF A05 / A29 / A47 (reprise) — CLÔTURE

### §9.1 Ce qui a été corrigé

**1. A47 / PC-02 (`lib/models/zt_models.dart`)** — `instantDepartEtabli` priorise
désormais `departEpochMs` (l'instant officiel publié par le PMU). Le repli
« jour du programme + `HH:mm` lisible » ne s'applique qu'en l'absence
d'horodatage. Nouveau getter `jourProgrammeJjmmaaaa`.

**2. A47-D3 réécrit** (`test/bloc3_lot2_a47_decision_depart_test.dart`) sur le
contrat PC-02 : programme 27/12/2026, départ officiel 28/12/2026 00h15 avec
`departEpochMs` réel. L'ancien montage ne fournissait pas `departEpochMs` et
validait la reconstruction fautive (24 h d'erreur) : le test était vert pour la
mauvaise raison.

**3. §3 — identité = jour du programme, décision temporelle = instant officiel.**
`jourProgramme` propagé (`TrackedCourse`, `_CourseSuivi`, `withResultat`,
`withDividende`, `ajouterSuivi`, `TrackedCourseCopy`) et câblé aux producteurs
(`bet_bottom_sheet` : `_courseKey`, `iaMemKey`, `UserPrediction.dateStr` ;
`_AjouterCourseSheet` ; chemins Zone-Turf et repli PMU).

**4. §4 — aucun repli ne présente une date incertaine comme une identité
démontrée (2ᵉ passe).** `git show 32d6737` démontre que `TrackedCourse.key` était
construite sur `heureDepart` : pour une course partie après minuit elle porte
J+1. `dateDepuisCourseKey(key)` ne démontre donc JAMAIS le jour du programme.
Supprimés : `_identiteDuTicket` ne lit plus que `jourProgramme` ;
`getAllPredictionsForCourse` n'est plus appelé sans jour démontré (`dateStr:
null` retomberait sur le chemin permissif, `pmu_provider.dart:2796`) ;
`jourCourse` du verdict et clé mémoire IA sans repli ; `_chargerRapportsPmu`
corrigé sur le jour du programme.

**5. Témoins permanents** —
`test/bloc3_lot2_a47_pc02_jour_programme_temoins_test.dart` : 15 scénarios
(T1 à T15). Le client HTTP simulé lit la date dans l'URL et ne répond QUE pour
la journée autorisée (404 sinon) : une requête vers la mauvaise journée est
détectée et fait échouer le témoin.

**6. Fixtures complétées** (7 fichiers de test) — aucun attendu, aucune
assertion, aucun seuil, aucune formule modifiés : les montages portaient un
`TrackedCourse` sans `jourProgramme`, état qui ne correspond plus à un ticket
produit par l'application.

### §9.2 Mesures

| Mesure | Valeur |
|---|---|
| `flutter analyze --no-fatal-infos` | 88 issues, **0 error, 0 warning** |
| Témoins PC-02 | **15 / 15 PASS** |
| Non-régressions ciblées (6 fichiers) | **89 / 89 PASS** |
| Suite machine complète | **643 suites, 9 109 testDone, 0 échec, 0 erreur, 3 skipped** |
| `done.success` | **true** |
| `EXIT` | **0** |
| Différentiel depuis `32d6737` | 17 files changed, 1521 insertions(+), 59 deletions(-) |

Réconciliation : 9 109 testDone = 8 242 réussites visibles + 221 internes
(hors chargement) + 643 événements virtuels de chargement + 3 ignorés.

### §9.3 Protections respectées

Aucune formule, aucun seuil, aucun poids, aucun critère IA, aucun mécanisme des
BLOCS 1 et 2 modifié. Aucune donnée historique réécrite (verrou 28 clés /
26 clés intact). Aucun test supprimé, aucun `skip` ajouté, aucune assertion
affaiblie. Aucune APK, aucun push, aucun engagement du LOT 3.

**Fin §9.**

---

## §10 — 3ᵉ PASSE : TÉMOIN COMPORTEMENTAL DES 12 ÉTAPES, FUSEAU HORAIRE, DIAGNOSTIC `info`

**Date** : 2026-12-27 · **Base** : `bb8120e1b1c7911ba3aa89380e7db33c2e2b9563`
**Commit de cette passe** : `3ed029fead4b610b87bb609b5def7da5a9b45ed2` (TREE `d149afc756498c5ea926252e4a6c64c52de1da1b`)

### 10.1 — Témoin comportemental complet des 12 étapes (nouveau fichier)

`test/bloc3_lot2_a47_chaine_12_etapes_test.dart` — **4 témoins, 4/4 PASS**.

Le client HTTP est **DISCRIMINANT** : il lit la date dans l'URL et ne sert
`rapports-definitifs` / `participants` / `programme` **que** pour la journée du
programme ; toute autre journée reçoit **404**. Un journaux de toutes les URL
est tenu et asserté.

| Témoin | Ce qui est démontré |
|---|---|
| **T12-1** | ① acquisition réelle (`ZoneTurfService.chargerProgramme`, 3 requêtes toutes sur le jour du programme) ② `dateStr="26122026"` + `departEpochMs=1798416900000` ③ modèles ④–⑤ identité ⑥ ticket ⑦ suivi ⑪ mémoire IA ⑫ relecture après rechargement |
| **T12-1b** | écran réel (`MesPariScreen`) : rapports demandés sur le **jour du programme** ; verdict `attribue` **et gain** persistés sur le **bon** ticket ; **rien** sur le ticket du jour civil du départ |
| **T12-2** | fuseau horaire : l'**instant officiel est invariant** (epoch identique sous `UTC` / `Pacific/Auckland` / `America/Los_Angeles` / `Europe/Paris`) et l'**identité est invariante** |
| **T12-3** | **contre-épreuve** : une requête vers la mauvaise journée reçoit 404 et **ne produit aucune écriture** (`etatGain=null`) |

Mesures extraites (verbatim) :

```
[MESURE ETAPE1]  reunions=1 datesDemandees=[26122026, 26122026, 26122026]
[MESURE ETAPE2]  dateStr="26122026" heure="00:15" departEpochMs=1798416900000
                 jourDuProgramme=2026-12-26 00:00:00.000 instantDepartEtabli=2026-12-28 00:15:00.000
[MESURE ETAPE3]  jourProg=2026-12-26 00:00:00.000 instant=2026-12-28 00:15:00.000 cleIdentite=26122026
[MESURE ETAPE6]  ticket.key=R1C3_26122026 ticket.jourProgramme=26122026
[MESURE ETAPE8b] dates rapports demandées=[26122026]
[MESURE ETAPE9d] rapports=1 totalRetour=75.0
[MESURE ETAPE11] suivi.etatGain=attribue suivi.jourProgramme=26122026 suivi.cles=38
[MESURE ETAPE12] relu.key=R1C3_26122026 relu.jourProgramme=26122026
                 relu.heureDepart=2026-12-28 00:15:00.000
[MESURE T12-3]   demandées=[26122026] etatGain=null
```

### 10.2 — Deux assertions corrigées, deux faits de production établis

1. **Le gain persisté d'un ticket structuré n'est PAS `montantOfficielPmu`.**
   Mesure : `[MESURE ETAPE9b] bon=attribue officiel=null`. La voie sécurisée
   `appliquerVerdictGainPredictionSecurise` porte le drapeau
   `enregistrerMontantOfficiel` à **`false`** par défaut (contrat B1-T12,
   `pmu_provider.dart:2122`). Le montant du verdict vit dans
   **`rapportsAttribues[].montantRetour`** et nulle part ailleurs
   (`affichage_gain_structure.dart` reconstruit le total par
   `resoudreTotalDepuisRapports`). Le témoin asserte donc le **fait** :
   `totalRetour = 75.0` = `10 € × 7,50 € pour 1 €` (rapport officiel
   `E_SIMPLE_GAGNANT` combinaison `9`). **Aucune assertion affaiblie** : la
   première visait un champ que la production n'écrit pas.

2. **`isCorrect` n'est jamais écrit par le chemin verdict.** Contrat explicite
   de `enregistrerVerdictGainSuivi` (`enregistreur_verdict_gain_suivi.dart` :
   « ne touche JAMAIS `isGagne`, ni `dividendePmuReel`, ni `messageResultat` »).
   L'étape ⑪ porte donc sur ce qui **est** écrit : `etatGain=attribue` sur le
   ticket suivi, `jourProgramme` conservé, et la **clé de mémoire IA** dérivée
   du jour du **programme** (`R1C3_26122026`), jamais du jour civil de
   l'instant (`28122026`) → **aucune contamination de la mémoire IA**.

### 10.3 — Fuseau horaire : ce qui est invariant, ce qui ne l'est pas

```
[MESURE T12-2] UTC               → TZ= 0:15  jourCivil=28  epoch=1798416900000  identite=R1C3_26122026
[MESURE T12-2] Pacific/Auckland  → TZ=13:15  jourCivil=28  epoch=1798416900000  identite=R1C3_26122026
[MESURE T12-2] America/Los_Angeles→ TZ=16:15 jourCivil=27  epoch=1798416900000  identite=R1C3_26122026
[MESURE T12-2] Europe/Paris      → TZ= 1:15  jourCivil=28  epoch=1798416900000  identite=R1C3_26122026
```

- **Invariant** : l'**epoch** (l'instant officiel est absolu), l'**identité**
  (`R1C3_26122026`), le **jour du programme**.
- **Non invariant** : le **jour civil** de l'instant (27 sous
  `America/Los_Angeles`) — ce qui **démontre** qu'il ne peut pas servir
  d'identité. Le témoin enregistre cette mesure sans l'ériger en invariant :
  c'est la contre-épreuve du §3 du mandat.

### 10.4 — Diagnostic `info` supplémentaire (87 → 88) : identifié, corrigé

- Cause : `unnecessary_import` (§2ᵉ passe) puis **2 `unused_shown_name`**
  introduits par le nouveau fichier (`Platform`, `ZtPartant`).
- Correction : import redondant retiré, noms inutilisés retirés des listes
  `show`.
- **Résultat mesuré** : `flutter analyze --no-fatal-infos` → **87 issues,
  0 error, 0 warning** — soit exactement le niveau d'avant le mandat.
  **Aucune anomalie introduite.**

### 10.5 — Validation globale définitive (SHA gelé `3ed029f`)

| Compteur | Valeur |
|---|---|
| suites annoncées / vues | **644 / 644** |
| testDone bruts | **9 114** |
| réussites visibles | **8 246** |
| internes hors chargement | **221** |
| événements de chargement | **644** |
| skipped | **3** |
| **échecs** | **0** |
| **erreurs** | **0** |
| `done.success` | **true** |
| ligne EXIT | **EXIT=0** |
| somme des 4 catégories | 9 114 == testDone → **OUI** |

**Delta vs clôture précédente** (`39aa9133`) : +1 suite, +5 testDone,
+4 visibles, +1 chargement, 0 interne, 0 skipped, 0 échec.
Interprétation : la suite nouvelle (`chaine_12_etapes`) et ses 4 témoins —
**aucun autre mouvement**.
Inventaire : **644** fichiers `*_test.dart` == 644 suites annoncées.

Preuves et manifeste SHA-256 hors dépôt :
`/home/user/PREUVES_LOT2_MANDAT_A47/final3/`
(`suite_machine.jsonl` `e0451533dfb8f118018bb602d5699ddd5720e7d2fe4e67e1c7492a277a04d913`,
`suite_machine.err` `418a5c17f33c70e99b0cc0a07fce69191489cfedc94164bfa903785777c5bd4b`,
`INVENTAIRE_FICHIERS_TEST.txt` `1f9014003848deab93d6dc7e0d24c48825a921b6d0ffa735acd316da05e055fe`,
`RECONCILIATION_COMPTEURS.txt` `48e6f9d09334a674190f25d537ffb769a5b7abc5d095de142fcb2de1cd9aad93`).

### 10.6 — Différentiel depuis `32d6737`

`git diff --shortstat 32d6737 HEAD` → **20 files changed, 2370 insertions(+),
59 deletions(-)**. Aucun fichier de production modifié dans cette passe
(tests + documentation uniquement). Aucune donnée historique réécrite
(verrou 28 clés / 26 clés intact), aucun test supprimé, aucun `skip` ajouté,
aucune assertion affaiblie, aucune APK, aucun push, **LOT 3 non engagé**.

**Fin §10. — MANDAT CORRECTIF A05/A29/A47 CLOS.**

---

## §11 — 4ᵉ PASSE (27/12/2026) : ORDONNANCEMENT, ENCHAÎNEMENT DES CORRECTIONS ET CLÔTURE DÉFINITIVE

Ajout seul. Aucun texte antérieur n'est modifié, déplacé ni supprimé.

### 11.1 — Correctif d'ordonnancement (arrivée officielle / rapports)

**[DÉMONTRÉ / MESURÉ]** Défaut mesuré au témoin T-DJ-2 (commit `79885bb`) :
l'acquisition portait sur le bon jour et les 5 rapports ET l'arrivée officielle
étaient reçus, et pourtant le verdict n'était jamais écrit
(`etatGain=null`). Cause : les deux acquisitions partent en parallèle de
`initState` et arrivent dans un **ordre réseau quelconque**. Les rapports
arrivaient en premier ; `_majGainReelDansProfil` lisait alors
`_arriveeGroupesOfficiels` (donc `course.arriveeGroupes`), encore `null`, et
SORTAIT au garde `if (groupes == null) return;`. Quand l'arrivée écrivait
enfin les groupes, plus rien ne relançait le calcul.

Correctif (`lib/screens/mes_paris_screen.dart`, commit `2add5aa`) — **aucun
délai arbitraire, aucune formule nouvelle, aucun mécanisme concurrent** :

| Élément | Rôle |
|---|---|
| `_rapportsRecus` | conserve les rapports reçus jusqu'à disponibilité de l'arrivée officielle (donnée de session, jamais persistée) |
| `_tenterVerdictOfficiel()` | **point d'entrée UNIQUE**, appelé par les DEUX arrivées (`_chargerRapportsPmu` et `_verifierResultatAuto`, chemin principal ET chemin DQ) |
| `_evaluationVerdictEnVol` | une seule évaluation à la fois (aucun calcul concurrent) |
| `_verdictEncoreApplicable()` | idempotence : mêmes gardes que `_majGainReelDansProfil`, aucune règle nouvelle |
| `_ticketActuel` | lit l'état VIVANT du service (`alertSvc.trackedCourses[storageKey]`), plus l'instantané périmé `widget.course` |

Si une seule des deux moitiés est disponible, le point d'entrée ne fait RIEN
(la donnée est conservée, l'autre arrivée rappellera). Dès que les deux sont
là, le calcul EXISTANT est déclenché, dans n'importe quel ordre d'arrivée.

### 11.2 — Témoins des DEUX ordres de réception (T-DJ-2b / T-DJ-2c)

**[DÉMONTRÉ]** `test/bloc3_lot2_a47_temoin_deux_journees_test.dart` — l'ordre
d'arrivée est **imposé par `Completer`** (aucun `Future.delayed`, aucune
pré-alimentation de `arriveeGroupes` : témoin `arriveeGroupes == null` posé
avant montage du contrôleur).

```
[MESURE T-DJ-2]  datesRapportsDemandees=[26122026]
[MESURE T-DJ-2a] suiviProg.etatGain=attribue jourProgramme=26122026 gainRealise=null
[MESURE T-DJ-2b] ordre=RAPPORTS d abord dates=[26122026] etatGain=attribue
                 totalRetour=360.0 ecrituresTickets=2 ecrituresAvecVerdict=1
[MESURE T-DJ-2c] ordre=ARRIVEE d abord  dates=[26122026] etatGain=attribue
                 totalRetour=360.0 ecrituresTickets=2 ecrituresAvecVerdict=1
```

`ecrituresAvecVerdict = 1` dans les DEUX ordres (compteur
`InMemorySharedPreferencesStore` sous-classé, comptage réel des `setValue`
sur `flutter.tracked_courses_v1`) : le gain est persisté **une seule fois**
sur le bon ticket, puis relu correctement. `totalRetour = 360,0 € = 20 × 18,00`.

5/5 tests verts dans cette suite : T-DJ-1, T-DJ-2, T-DJ-3, T-DJ-2b, T-DJ-2c.

### 11.3 — Les sept réactions de la suite globale (`2add5aa` → `736c57f`)

**[MESURÉ]** La première suite globale sur `2add5aa` a rendu `EXIT=1` :
**6 échecs + 1 erreur**, tous provoqués par la correction acquise — **aucune
régression de production**. Deux causes, toutes deux dans des **fichiers de
TEST** (aucune ligne de `lib/` touchée par le correctif) :

1. **Fixtures sans identité** (`a6_fiabilite_arrivees_pmu_test.dart :: _suivi`,
   `a0_05_p2_profil_restauration_fonctionnel_test.dart :: _suiviGagne` et
   `suiviPerdu`). Depuis la 3ᵉ passe, toute écriture exige le **jour du
   programme** démontré : `jourProgramme == null` ⇒ aucune acquisition, aucune
   écriture. Le comportement est **voulu** ; c'est le fixture qui ne portait
   pas l'identité de la course qu'il simule. Les fixtures portent désormais
   `jourProgramme` (jour civil du départ — aucun scénario n'est une course
   d'après-minuit).

2. **Ancres structurelles déplacées, intention conservée**
   (`a0_03_gardes_structurelles_test.dart :: T3b`,
   `b1_t12_lot2c_ecriture_securisee_test.dart :: H4`). L'appel est devenu
   `await _majGainReelDansProfil(_rapportsRecus);` (rapports conservés) et le
   déclenchement passe par le point d'entrée unique
   `_tenterVerdictOfficiel()`. Les gardes vérifient la **même** propriété :
   rapports posés AVANT l'écriture financière ; méthode `async` ET appelée
   avec `await`. **Aucune assertion supprimée, aucune affaiblie.**

### 11.4 — Suite globale complète sur SHA figé `736c57fa285cbdacff7153e148b766f591284fc6`

**[MESURÉ]**

| Compteur | Valeur |
|---|---|
| fichiers `*_test.dart` sous `test/` | **645** |
| suites annoncées / vues / distinctes | **645 / 645 / 645** |
| testDone bruts | **9 122** |
| réussites visibles | **8 253** |
| internes hors chargement | **221** |
| événements virtuels de chargement | **645** |
| skipped | **3** |
| **échecs** | **0** |
| **erreurs** | **0** |
| distribution `resultat` | `{'success': 9122}` |
| `done.success` | **true** |
| ligne EXIT | **EXIT=0** |
| somme des 4 catégories == testDone | **OUI (9 122)** |
| durée | 22:12:48 → 22:27:52 (15 min 04 s) |

Delta vs clôture précédente (`3ed029f`) : **+1 suite, +8 testDone, +7 visibles,
+1 chargement, 0 interne, 0 skipped, 0 échec, 0 erreur** — soit
**exactement** la seule suite nouvelle, `bloc3_lot2_a47_temoin_deux_journees_test.dart`
(7 tests visibles + 1 événement de chargement). Aucune suite disparue.
Multiensemble des noms de test comparé entre `2add5aa` et `736c57f` :
9 122 == 9 122, **aucun nom apparu ni disparu** (les 4 fichiers de test
touchés n'ont ajouté ni retiré aucun test).

**Analyse statique** : `flutter analyze --no-fatal-infos` → **87 issues,
0 erreur, 0 warning** — niveau identique à la référence.

### 11.5 — Preuves archivées et vérifiées (hors dépôt)

`/home/user/PREUVES_CLOTURE_DEFINITIVE_736c57f/` — `sha256sum -c` : **10/10 OK**.

| Fichier | SHA-256 |
|---|---|
| `suite_machine.jsonl` | `03d061f90ffd18be8a15e05741db85b96e9c5a5e64c422af62e410c4db14ec5d` |
| `suite_machine.err` | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` (vide) |
| `suite.globale.log` | `b4c70bf3a32b1b9c6de976642bc1b877b84a10e328fdcea1fbf06575c79f2823` |
| `RECONCILIATION_COMPTEURS.txt` | `c877a48ee79bbbdca7456faf4eda604e875f9e1bfda86af287d487454243ecb3` |
| `INVENTAIRE_FICHIERS_TEST.txt` | `168ef1e00e8b77b71cec5518a77704667867d04248d52bc62caf749cb60da1ec` |
| `INVENTAIRE_SUITES_ANNONCEES.txt` | `1b43c2d20a63b1bb1c289dc9f63097f1337f67aebea398c29cc9bef3de897525` |
| `suite_SHA-2add5aa_ECHEC.jsonl` | `4fc32265e0584afabfc0e1e43806cf7dd734deec16e625fca834396aeba59b7c` |
| `suite_SHA-2add5aa_ECHEC.log` | `be83a9935d05e5605b2b7377364a285b9fe9b846b44eec6335494a4baf4eb9f2` |
| `SHA_FIGE.txt` | `6920ac66e0a88047ea4a7f1128216551a9b4dba113b0f058bb51ac565e5a5074` |
| `lancer_suite.sh` | `d41d64344b92858503ebfa625d4d597f6bc8c48977db870e801d48c23bc10e65` |
| `MANIFESTE_SHA256.txt` | contient les 10 lignes ci-dessus |

La suite en échec sur `2add5aa` est archivée à côté (**conservez, ne supprimez
jamais**) : elle documente la mesure avant correctif.

### 11.6 — Chaîne des commits de la passe

| Commit | Contenu |
|---|---|
| `79885bb` | `dateStrProgramme` propagé (14 fichiers) — identité = jour du programme ; `_dateToStr(heureDepart)` retiré ; sans jour ⇒ `return null` |
| `2add5aa` | ordonnancement arrivée/rapports + témoins T-DJ-2b / T-DJ-2c |
| `736c57f` | réactions de la suite globale (4 fichiers de TEST, 0 ligne de `lib/`) |

**Aucune correction acquise n'a été rouverte. Aucun nouvel audit, aucun
sous-lot, aucune APK, aucun push.**

**Fin §11. — MANDAT CORRECTIF A05/A29/A47 DÉFINITIVEMENT CLOS (clôture 2).**


---

## §12 — MANDAT CORRECTIF A48 (28/12/2026) : AUTORITÉ DE CONCORDANCE DE L'IDENTITÉ MÉMOIRE IA

### §12.1 — Défaut mesuré avant correction

`alert_service.dart` (l. 5456, écriture du résultat officiel) exploitait
`tc.iaMemKey` COMME PREUVE D'IDENTITÉ, sans contrôle, avant l'écriture ;
même défaut aux deux sites de lecture (l. 3998 et 4048),
`mes_paris_screen.dart` et `paris_detail_screen.dart`. En outre
`bet_bottom_sheet.dart` FABRIQUAIT une identité — `(99, numCourse + 1000)`
— et une clé `'${overrideKey}_ia'` dès que `overrideKey` était fourni.

Mesure conservée : `/home/user/audit_a48/avant_correction.log`
(SHA-256 `c6c50eca92737c8f87e1cd35f41809c973a2219b9a713e2be9319ec5c95139a2`) :
5 passed / 3 failed, `EXIT=1`, avec
`[MESURE T-A48-2] cleProg=R1C1_27122026 resultatsReels=false`,
`[MESURE T-A48-3] prog.resultatsReels=false etranger.resultatsReels=true`,
`[MESURE T-A48-6] prog=false/null | autre=true/[7,4,2,9,1]`.

### §12.2 — Correction (commit `04bcc9e`)

* `lib/utils/date_utils.dart` : autorité centralisée `verifierCleMemoireIa`
  (jour officiel du PROGRAMME + numéro de réunion + numéro de course),
  `StatutCleMemoireIa` / `CleMemoireIa`. Clé historique retenue TELLE QUELLE
  si elle concorde (suffixes légitimes `_ia`, horodatages préservés),
  écartée si contradictoire, clé canonique sinon, AUCUNE clé si l'identité
  est indéterminée. Aucune migration, aucune suppression, aucune réécriture
  rétroactive.
* Cinq sites raccordés : 2 lectures + 1 écriture dans `alert_service.dart`,
  `mes_paris_screen.dart`, `paris_detail_screen.dart`. Les replis
  `?? course.key` / `?? tc.key` sont SUPPRIMÉS (ils réintroduisaient la clé
  que l'autorité venait de refuser).
* `bet_bottom_sheet.dart` : identité = identité officielle du programme,
  `iaMemKey` issue de l'autorité, `overrideKey` reste STRICTEMENT la clé de
  stockage unique du ticket.

### §12.3 — Sept témoins + autorité + producteur

| Fichier | Tests |
|---|---|
| `test/bloc3_lot2_a48_identite_memoire_ia_test.dart` | 8 (T-A48-ISO + T-A48-1..7) |
| `test/bloc3_lot2_a48_autorite_concordance_test.dart` | 15 |
| `test/bloc3_lot2_a48_producteur_bet_sheet_test.dart` | 3 (P-A48-1..3) |

`EXIT=0`, 26/26 — journal `/home/user/audit_a48/apres_correction.log`
(SHA-256 `9fd1f1fe3a46219056cbf48bcc054933544256dfaca1193d3f9f5fb1bd7c092b`).
Mesures après correction :
`[MESURE T-A48-3] prog.resultatsReels=true etranger.resultatsReels=false`,
`[MESURE T-A48-6] prog=true/[7,4,2,9,1] | autre=false/null`,
`[MESURE P-A48-1b] numReunion=1 numCourse=3 jourProgramme=28122026
iaMemKey=R1C3_28122026 storageKey=CLE_STOCKAGE_UNIQUE_A48_<µs>`,
`[MESURE P-A48-3b]` deux tickets de la même course → clés de stockage
DISTINCTES, même `iaMemKey` `R1C3_28122026`, pronostic présent.

Fixtures historiques : `/home/user/audit_a48/impact_fixtures.log`
(SHA-256 `cb4235697dfbc8d182b531e5fa981d93738e609bd1d8485b5a83bec0f2006713`)
— 272 tests, `EXIT=0`.

### §12.4 — Analyse statique

`flutter analyze --no-fatal-infos` → **87 issues, 0 erreur, 0 warning**,
niveau identique à la référence.

### §12.5 — Suite globale : état honnête (NON CLÔTURÉE)

* Passe 1 sur `04bcc9e` : **8 277 testDone, 3 skipped, 2 échecs**, `EXIT=1`
  — les SEULS échecs sont `TG83-a` et `TG83-b`
  (`test/mandat2312_tg83_resume_hebdo_refus_test.dart`).
* Ces deux échecs ont été **reproduits à l'identique sur le commit de base
  `8a74e69`** (worktree isolé) : c'est un **défaut de fixture daté**,
  antérieur à A48 — le lundi visé était figé au 21/12/2026 alors que
  `calculerRapportHebdo()` borne la semaine avec `DateTime.now()` et le
  lundi 28/12/2026 la semaine a basculé.
* Correctif (commit `33c14c6`) : seul le fixture de date devient relatif
  (lundi de la semaine en cours, 9 h). Aucune assertion modifiée.
  `flutter test test/mandat2312_tg83_resume_hebdo_refus_test.dart` → 2/2
  verts (`[TG83-a] bullesEmises=0 | erreur=marqueur d'envoi REFUSÉ …`,
  `[TG83-b] bullesApres1=1 | bullesApres3=1 | marqueur=20261228`).
* Passe 2 sur `33c14c6` (`/home/user/audit_a48/suite_globale_finale.log`,
  SHA-256 `88892d5b7a70c82226be240b38cc82df4eb5b3ff19c76e1cef185288f7b547fa`) :
  6 650 tests verts, 1 skipped, 2 échecs **interrompus** — l'exécution a
  dépassé 22 minutes et n'a pas rendu de `EXIT=` ; la passe n'est donc
  **PAS un `EXIT=0`**. Un échec observé dans cette passe
  (`l2_e5_extractions_reference_test.dart`, H0) est un test qui lit le dépôt
  par `git show <commit>` : la mesure est à rejouer.

**Conclusion §12 : la correction A48 est livrée, commitée et prouvée par
26 témoins ; la suite globale complète avec `EXIT=0` reste À EXÉCUTER.**
Aucun test obligatoire n'est hors du dépôt (les 3 fichiers A48 sont dans
`test/`). LOT 3 non engagé.

---

## §12bis — AJOUT DU 28/12/2026 : LE DERNIER BLOCAGE DE VALIDATION EST LEVÉ

### §12bis.1 — Le blocage mesuré : un harnais de test, pas une correction A48

Après `33c14c6`, la suite globale butait sur **un seul fichier** :
`test/e10_simple_place_voie_alertes_test.dart` — 2 échecs puis 4
« did not complete ». Le phénomène a été **reproduit à l'identique sur
`8a74e69`** (worktree isolé : 3 échecs sur 4 exécutions) ⇒ **il n'est pas
imputable à A48**.

Cause mesurée, en deux temps :

1. Ce fichier n'appelle que `test()` (aucun `testWidgets`, donc aucune
   initialisation implicite du binding) et n'appelle jamais
   `TestWidgetsFlutterBinding.ensureInitialized()`. Chaque scénario
   imprimait donc `FileNotifsDart[migrer] échec : Binding has not yet been
   initialized`, puis `AlertService[§6] écriture de file refusée (echec) —
   l'entrée n'est PAS persistée` : la chaîne de la file de notifications
   échouait à **chaque** écriture.
2. Le canal natif `file_notifs` n'a aucun propriétaire dans l'environnement
   de test. Sur les scénarios à verdict **négatif** (AS-06, AS-07 :
   `attendreEcriture: false`), le worker de test mourait pendant l'attente
   de 5 s → « AS-06 … did not complete [E] », puis AS-07, AS-08 et
   `tearDownAll` en cascade.

### §12bis.2 — Correctif de HARNAIS (mécanismes déterministes du dépôt)

Commit **`529b03c`** — `test/e10_simple_place_voie_alertes_test.dart`
uniquement (**41 lignes ajoutées, 0 supprimée, 0 ligne de `lib/`**) :

* `TestWidgetsFlutterBinding.ensureInitialized();` en tête de `main()`
  (idempotent ; même exigence que
  `test/support/double_canal_file_notifs.dart:295`) ;
* dans `_reset` :
  `installerDoubleCanalFileNotifs(null);` puis
  `AlertService.instance.reinitialiserChaineFilePourTest();`
  — exactement le remède déjà appliqué pour la même cause dans
  `test/l0_correctifs_test.dart:129-130` (double « apathique » : ce fichier
  ne mesure pas la file, il exige seulement qu'elle ne bloque ni n'échoue).

**Aucun délai augmenté, aucune assertion retirée ni affaiblie.**

### §12bis.3 — Démonstration de stabilité (isolation, 3 exécutions)

| Exécution | Résultat | `EXIT` |
|---|---|---|
| `apres2_as_run1.log` | `00:14 +9: All tests passed!` | 0 |
| `apres2_as_run2.log` | `00:14 +9: All tests passed!` | 0 |
| `apres2_as_run3.log` | `00:14 +9: All tests passed!` | 0 |

Co-exécution avec les suites `AlertService`
(`a0_06_p3_alert_service_fonctionnel`, `mandat2312_tg74_alert_refus`,
`v24_b5c_reset_alertes`, `l0_correctifs` + les 3 fichiers A48) :
**81 tests, All tests passed!, `EXIT=0`**.

### §12bis.4 — Suite globale sur SHA figé `529b03c` : **EXIT=0**

Journal machine : `/home/user/audit_a48/a48_harness/suite_machine.jsonl`
(12 300 275 o), `suite_machine.err` **vide** (0 o), comptage par
`tool/compter_suite_machine_cloture.py` :
`RECONCILIATION_COMPTEURS.txt`.

```
suites annoncées (allSuites)   : 648
suites vues (événements suite) : 648
testDone bruts                 : 9151
  réussites visibles           : 8279
  réussites internes (hors load): 221
  événements virtuels chargement: 648
  tests ignorés (skipped)       : 3
  ÉCHECS                        : 0
  ERREURS                       : 0
répartition par resultat       : {'success': 9151}
done.success                   : True
ligne EXIT                     : EXIT=0
```

Contrôle indépendant (relecture du JSONL) : `testDone = 9151`,
**`non-success = 0`**, et les 3 suites A48 sont bien présentes dans la
suite (`bloc3_lot2_a48_identite_memoire_ia_test.dart`,
`bloc3_lot2_a48_autorite_concordance_test.dart`,
`bloc3_lot2_a48_producteur_bet_sheet_test.dart`).

### §12bis.5 — Réconciliation exacte des compteurs (référence → A48)

| Grandeur | Référence `736c57f` | A48 `529b03c` | Écart | Justification |
|---|---|---|---|---|
| suites | 645 | 648 | **+3** | 3 nouveaux fichiers de test A48 |
| `testDone` | 9 122 | 9 151 | **+29** | 26 tests visibles + 3 chargements |
| visibles | 8 253 | 8 279 | **+26** | 15 autorité + 8 comportementaux + 3 producteur |
| internes | 221 | 221 | 0 | aucun test interne apparu/disparu |
| chargements | 645 | 648 | +3 | 1 par nouveau fichier |
| skipped | 3 | 3 | 0 | aucun test ignoré ajouté/retiré |
| échecs / erreurs | 0 / 0 | 0 / 0 | 0 | — |

Détail : `RECONCILIATION_645_648.txt` (même dossier).

### §12bis.6 — Analyse statique

`flutter analyze --no-fatal-infos` → **87 issues, 0 erreur, 0 warning** —
niveau identique à la référence.

### §12bis.7 — Chaîne des commits de la passe A48

| Commit | Contenu |
|---|---|
| `04bcc9e` | A48 : autorité `verifierCleMemoireIa`, 5 sites, producteur `bet_bottom_sheet`, 3 fichiers de témoins (26 tests) |
| `33c14c6` | TG83 : fixture de date rendu relatif (aucune assertion) |
| `9bf5374` | documentation §12 / §40 (ajout seul) |
| `529b03c` | harnais `e10_simple_place_voie_alertes_test` : liaison de test + double du canal natif |

**Conclusion §12bis : mandat A48 validé — suite globale complète sur SHA
figé, 0 échec, 0 erreur, 0 timeout, `done.success=True`, `EXIT=0`.
Aucun test obligatoire hors du dépôt. Aucune donnée historique supprimée,
aucune migration. LOT 3 non engagé.**

---

## §12ter — A48-R : SUPPRESSION DE L'EXCEPTION NON AUTORISÉE

**Mandat** : « A48 — SUPPRESSION DE L'EXCEPTION NON AUTORISÉE », reprise depuis
`5b48c16`. Aucun arbitrage métier de ma propre initiative.

### §12ter.1 — Reconnaissance

J'ai introduit **de ma propre initiative** une exception métier
(`jourNonDemonstreEnLecture`) dans une règle d'identité expressément imposée,
et j'ai laissé subsister un **second rapprochement sans contrôle de la journée**
(`_retrouverCourseZt()`). Les deux défauts sont corrigés dans `1c23666`.

### §12ter.2 — Défaut n°1 : `jourNonDemonstreEnLecture` (SUPPRIMÉE)

`lib/utils/date_utils.dart` — l'exception

```
!ecriture && jourOfficiel == null && numerosConcordent
```

est **supprimée**. Le test de rétention de la clé historique est réduit à :
`numerosConcordent && jourConcorde`, c'est-à-dire **jour du programme +
réunion + course**, démontrés des deux côtés, **en lecture comme en
écriture**. `ecriture` n'atténue plus rien. Le commentaire de documentation qui
justifiait l'exception est réécrit (règle unique, aucune asymétrie).

Sans jour démontré : `cle == null`, statut `indeterminee` — **aucune supposition
de jour, aucune lecture, aucune écriture**.

### §12ter.3 — Défaut n°2 : `_retrouverCourseZt()` (SÉCURISÉE)

`lib/screens/mes_paris_screen.dart` : la fonction comparait
`reunion.code == 'R${numReunion}'` et `numCourse` **sans le jour**.

La règle est désormais portée par une **fonction pure unique**, dans le module
d'identité (sans import) :

```dart
bool identiteCourseDemontree({
  required int numReunionTicket, required int numCourseTicket,
  required String? jourProgrammeTicket,
  required String? codeReunionCourse,
  required int numCourseCourse, required String? jourProgrammeCourse,
});
```

Trois critères, tous **démontrés** : réunion, course, jour du programme
(normalisé et validé calendairement par `jjmmaaaaDepuisDateStr` — une date
inexistante rend `null`, donc aucun rapprochement). **Aucun repli.**

Sites qui l'appellent :
- `_retrouverCourseZt()` (chemin de la fiche T0 de réussite) ;
- `_buildPronosticPMU()` — **même défaut, non signalé dans le mandat** : la
  comparaison y était identique (réunion + course seules). Traité de la même
  façon, par la même règle.

### §12ter.4 — État indéterminé et conservation des données

Aucune migration, aucune suppression, aucune réécriture rétroactive. La clé
historique écartée est **rendue** dans `cleHistoriqueEcartee` pour être
constatée : elle reste sur disque. Une identité non démontrée rend `null` —
l'écran n'affiche rien plutôt que d'afficher une grandeur d'une autre journée.

### §12ter.5 — Témoins : rectification et renforcement

Le témoin qui validait l'exception est **inversé, pas supprimé** : « en LECTURE,
le jour inconnu n'autorise AUCUNE exception ⇒ état indéterminé, clé écartée ».

Cas exigés par le mandat (tous ajoutés) :
| Cas | Témoin |
|---|---|
| deux courses mêmes numéros, deux journées | autorité (×2 sites) + écran |
| date inconnue | autorité, lecture ET écriture |
| date contradictoire (J+1, date inexistante) | autorité, lecture ET écriture |
| identité concordante | autorité, lecture ET écriture |

Plus : **anti-récidive** — 10 combinaisons où lecture et écriture doivent
rendre une décision **strictement identique** (témoin de symétrie).

Nouveau fichier : `test/bloc3_lot2_a48r_ecran_rapprochement_test.dart` —
3 témoins sur le VÉRITABLE écran (`MesPariScreen`, onglet Suivi), cache local
séminé, réseau simulé répondant « programme vide » (comportement de production
« cache conservé ») :
- `T-A48-R-ECRAN-1` : course de mêmes numéros d'une **autre journée** ⇒ le bloc
  « PMU : » **n'est pas rendu** (le témoin de départ constate que les numéros
  concordaient : c'est bien la journée qui décide) ;
- `T-A48-R-ECRAN-2` : identité concordante ⇒ le bloc **est rendu** (témoin
  positif : le rappel n'est pas supprimé) ;
- `T-A48-R-ECRAN-3` : jour du ticket inconnu ⇒ rien affiché, ticket et course
  **intacts**.

### §12ter.6 — Règle anti-récidive (inscrite dans le code)

1. **Aucune règle d'identité ne peut être assouplie, fût-ce « seulement en
   lecture », sans mandat écrit explicite.** Toute asymétrie lecture/écriture
   est un défaut par défaut, jamais une optimisation.
2. La règle de concordance vit à **un seul endroit** (`date_utils.dart`) ; elle
   est **pure** et **testée par symétrie** : un assouplissement d'un seul côté
   fait échouer un témoin au lieu de passer inaperçu.

### §12ter.7 — Régression mesurée et corrigée pendant la passe

`test/e10_g41_paris_detail_capture_persistee_test.dart` (P.1–P.3) : la fixture
du ticket ne portait pas `jourProgramme` ; elle ne tenait que par l'exception
supprimée. **Correction de fixture uniquement** — la fixture porte le jour du
programme de sa course (`_ddmmyyyy(dep)`), contrat d'identité que la production
exige déjà. **Aucune assertion modifiée, aucun affaiblissement.** Isolé : 2/2.

### §12ter.8 — Validation globale (SHA figé `1c23666`)

| Compteur | 529b03c | 1c23666 | Δ |
|---|---|---|---|
| suites | 648 | 649 | +1 |
| testDone | 9 151 | 9 166 | +15 |
| réussites visibles | 8 279 | 8 292 | +13 |
| internes | 221 | 222 | +1 |
| chargements | 648 | 649 | +1 |
| skipped | 3 | 3 | 0 |
| échecs / erreurs | 0 / 0 | 0 / 0 | 0 |
| done.success | True | True | — |
| EXIT | 0 | 0 | — |

Contrôle JSONL indépendant : suites uniques 649, testDone 9 166, **non-success 0**,
done.success True, **0 événement d'erreur**. Le `TimeoutException` présent dans
le JSONL est une ligne `print` d'un témoin qui éprouve le diagnostic de timeout
interne (15 s) : texte journalisé, test `success`.

Détail fermé des +15 : 1 témoin rectifié (renommé, solde 0) + 5 cas « quatre
cas du mandat » + 5 cas de rapprochement + 3 témoins d'écran + 1 chargement +
1 `tearDownAll` = 16 événements, dont 1 en remplacement ⇒ +15.
`RECONCILIATION_9151_9166.txt`.

**Aucun test supprimé** : la comparaison fichier par fichier ne montre que ces
16 lignes.

### §12ter.9 — Analyse statique

`flutter analyze --no-fatal-infos` → **87 issues, 0 erreur, 0 warning** —
niveau identique à la référence.

**Conclusion §12ter : mandat « A48 — SUPPRESSION DE L'EXCEPTION NON AUTORISÉE »
validé — l'exception n'existe plus, la concordance exige les trois critères en
lecture ET en écriture, aucun replit ne contourne la vérification, données
historiques intégralement conservées. Suite globale complète sur SHA figé,
0 échec, 0 erreur, 0 timeout, `done.success=True`, `EXIT=0`. Aucune formule,
aucun poids, aucun seuil, aucun critère, aucun TOP3, aucun ELO, aucune règle
financière ou de conservation modifié. LOT 3 non engagé.**

---

## §12quater — MANDAT IDENTITE (§4.1 → §6) : clôture sur SHA `c433648`

**SHA validé : `c433648321b61bb45fa1dc37de98b8a2130471b4`**
**TREE : `8d3e57e8320c0fb12837e1815be6f7efdf6f1b80`**
Référence de départ du lot : `a19be80108078aa8c98444fcbba60fee714cb3a1`.

### §12quater.1 — LE DÉFAUT CORRIGÉ (une seule racine, trois symptômes)

L'**identité d'une course** était dérivée de l'**instant de départ**
(`heureDepart`), au lieu du **jour officiel du programme**. Pour une course du
programme du 27/12 partie le 28/12 à 00h15, toutes les clés devenaient
`…_28122026` — le lendemain — et ne retrouvaient plus ni le programme, ni
l'arrivée officielle, ni le pronostic, ni le ticket.

Correctifs **additifs** (aucune formule, aucun poids, aucun seuil touché) :

| Site | Correction |
|---|---|
| `ZtCourse.formaterDistanceAffichage` / `distanceAffichee` | affichage de distance normalisé (plus de `2100mm`) |
| `ZoneTurfService.chargerStatutsPartants(dateStrProgramme:)` | l'URL porte le **jour du programme** ; jour non établi ⇒ **aucune** requête |
| `decisionsEnAttenteDeCourse(jourProgramme:)` | le jour vient de l'autorité, jamais de `heureDepart` |
| `DataRefreshService.reAnalyserCourse(codeReunionSource:)` | garde d'identité **avant** tout calcul et toute écriture mémoire ; rend `bool` |
| `AlertService.resoudreCibleDeepLink` / `CibleDeepLink` | résolution d'un deep-link par identité démontrée, plus par `contains` |
| `AlertService.disqPourCourseIdentite` | lecture des DQ par clé **datée** du jour du programme |
| `AlertService` bloc `estMise` | filtre « Dernière chance » par identité, plus par (n° course, hippodrome) |
| `AppAlert.jourProgramme` | l'alerte porte son jour d'identité |
| `mes_paris_screen` / `paris_detail_screen` | recherche de course par `identiteCourseDemontree`, plus par ressemblance de libellé |
| `main.dart` (deep-link) | la notification cible une **identité**, plus un `contains` |

### §12quater.2 — Suite globale machine (métrique canonique)

Journaux : `PREUVES_LOT2_CLOTURE_DEFINITIVE_c433648_20261229/suite_c433648.jsonl`
(12 507 118 octets), `stderr.log` = 0 octet, `duree.log` = `real 15m37.399s`,
`exit.txt` = `EXIT=0`, `FINI` présent.

| Compteur | Valeur mesurée |
|---|---:|
| suites | **662** |
| `testDone` | **9 263** |
| réussites visibles **hors ignorés** | **8 368** |
| événements internes (`hidden=true`) | **230** |
| chargements (`loading …`) | **662** |
| ignorés historiques | **3** |
| échecs / erreurs / timeouts réels | **0 / 0 / 0** |
| `done.success` | **true** |

> **Distinction des 8 371 / 8 368** : le compteur « réussites visibles » inclut
> les 3 tests `skipped` (ils portent `result: success` avec `skipped: true`).
> 8 371 − 3 = **8 368 visibles hors ignorés**. Les deux chiffres sont justes ;
> le compteur canonique retenu ici est **8 368**.

Vérification indépendante (`tool/compter_suite_machine_cloture.py` **et**
relecture JSONL propre) : identique, somme des 4 catégories = 9 263,
`done.success=True`, 0 `error`.

### §12quater.3 — Réconciliation du différentiel de témoins

| | `a19be80` → `c433648` |
|---|---:|
| suites | **+13** (649 → 662) |
| testDone | **+97** (9 166 → 9 263) |
| visibles | **+76** (8 292 → 8 368) |
| internes | **+8** (222 → 230) |
| chargements | **+13** |
| ignorés | **+0** (3 → 3) |

Origine mesurée du **+76** : **13 nouveaux fichiers** de test = **74 visibles**
(+ 8 internes + 13 chargements = 95 `testDone`) **plus +2 visibles** dans le
fichier **préexistant** `test/bloc3_lot2_a48r_ecran_rapprochement_test.dart`
(3 → 5). 74 + 2 = **76**. Aucun compteur n'a été modifié.

### §12quater.4 — Contre-épreuves comportementales (base `a19be80` → corrigé `c433648`)

Méthode : le harnais n'utilise que des interfaces **présentes sur la base** ;
l'observable et l'assertion sont identiques ; seule l'expression du jour ou un
paramètre **exigé par la signature corrigée** diffère.

| Famille | `a19be80` | `c433648` | Verdict |
|---|---|---:|---|
| CE distances CE-1…CE-7 | +2 −5 | +7 verts | **anomalie reproduite** (`2100mm`) |
| A50 (vue d'erreur du ticket) | +2 −6 | verts | **anomalie reproduite** |
| A48-W (tap sur alerte) | +2 −1 | vert | **anomalie reproduite** |
| A48-X (écran détail) | +4 −1 | vert | **anomalie reproduite** |
| A48-Y (accueil, prochaines courses) | +0 −3 | vert | **anomalie reproduite** |
| A48-Z (filtre `estMise`) | +1 −3 | vert | **anomalie reproduite** |
| **A48-U** (URL statuts = jour programme) | **+0 −2** | **+2 verts** | **anomalie reproduite** — `Expected ['28122026'] / Actual ['29122026']` |
| **A48-V** (décision de gain filtée par jour) | **+0 −1** | **+1 vert** | **anomalie reproduite** — `Actual ['jour28']` au lieu de `['jour27']` |
| **A49-B** (refus sur clé non datée) | **+0 −1** | **+1 vert** | **anomalie reproduite** — `[IaMem] Nouveau pronostic créé (post-DQ): R1C1` |
| **A48-T** (réinjection RAM) | +1 vert sur 3 routes | vert | **protection nouvelle** — aucune anomalie comportementale reproduite |
| **A48-S** (deep-link) | symbole inexistant | vert | **extension d'API** — le comportement antérieur était un rapprochement par `contains` : **la fonction de résolution n'existait pas** |
| **A49-A** (`AppAlert.jourProgramme`) | getter inexistant | vert | **extension d'API** |
| **CE-5** | — | — | **durcissement défensif** (et non anomalie reproduite) |
| CE-7, témoins positifs A50-1a | verts | verts | **témoins positifs de conservation** |

⚠️ **Limite déclarée** : un échec de **compilation** sur la base n'est jamais
compté comme contre-épreuve. A48-S et A49-A sont des **extensions d'API** : le
comportement fonctionnel antérieur (rapprochement par ressemblance) est couvert
par A48-W/A48-X/A48-Y et par A48-V.

### §12quater.5 — Contrôle différentiel `a19be80` → `c433648`

`git diff --stat` : **41 fichiers, +7 723 / −341**, **26 commits**.

- **16 fichiers `lib/`** modifiés, **aucun fichier protégé** ;
- **0** changement de `pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`,
  `android/`, `web/` ;
- **0 test supprimé**, **0 nouveau skip** ;
- `lib/services/ia_pronostic_engine.dart`, `lib/utils/date_utils.dart`,
  `lib/services/gains_tardifs_en_attente.dart`, `lib/services/elo_service.dart`,
  `lib/models/pmu_models.dart`, `lib/services/ia_memory_service.dart`,
  `lib/screens/ia_performance_screen.dart`, `lib/data/**` : **différentiel nul**.

### §12quater.6 — Protections §8 (vérifiées **à l'intérieur** des 16 fichiers modifiés)

| Mécanisme protégé | Constat |
|---|---|
| 19 critères, poids, seuils | `ia_pronostic_engine.dart` **non modifié** ; aucun littéral de poids/seuil apparu dans le diff `lib/` (recherche mesurée) |
| gradient descent / apprentissage | `ia_memory_service.dart` **non modifié** |
| TOP3, ELO | inchangés — aucune ligne |
| `analyseJourneeComplete()` | `ia_performance_screen.dart` **non modifié** |
| règles de conservation, `kPurgeE1CActivee`, `_maxPronostics`, `_maxPronosticsAge` | `purge_pronostics_sqlite.dart` / `ia_memory_service.dart` **non modifiés** |
| T0 / T−10 (fenêtres) | aucune comparaison temporelle ajoutée dans le diff `lib/` (recherche mesurée) |
| `verifierCleMemoireIa`, module `date_utils.dart` pur (0 import) | **non modifié**, 0 import |
| garde §9.5 (`identitePari`), garde U-1 (`acquisition_pmu.dart`) | aucun fichier concerné modifié |
| `_reservations` jamais vidée | `alert_service.dart` : seuls ajouts d'identité, aucune vidange |

**Conclusion §12quater : le LOT 2 sous mandat IDENTITE est clos sur
`c433648321b61bb45fa1dc37de98b8a2130471b4`. Suite globale 662 / 9 263 /
8 368 visibles / 230 internes / 662 chargements / 3 ignorés / 0 échec / 0 erreur,
`done.success=True`, `EXIT=0`. Analyse statique : 87 issues, 0 erreur, 0
avertissement. Aucune formule, aucun poids, aucun seuil, aucun critère, aucun
TOP3, aucun ELO, aucune règle financière ou de conservation modifié.
LOT 3 non engagé.**

## §12quinquies — LOT 2 / R1 (provenance des notifications) + R2 (annonce
##                 honnête du recalcul IA) : clôture sur SHA `77cdcf5`

**SHA validé : `77cdcf55515dcb7e511eaaeeaa996072f4ca1945`**
**TREE : `c9cf69cc4552b57fad82e97c6a8ddd6d0c8b9eb1`**
Référence de départ : `9f30e09cf69a397e3e483ded772f2499fe3199c1`.

### §12quinquies.1 — Périmètre (strictement les 5 fichiers autorisés)

| Fichier | Δ | Objet |
|---|---|---|
| `lib/services/alert_service.dart` | +424 / −107 | R1 `resoudreCibleDeepLink(payload, depuisNotification:)` ; R2 `ajouterAlertNonPartant(recalculReel:)`, diagnostics de chaîne d'émission |
| `lib/services/data_refresh_service.dart` | +97 | R2 : ordre détecter → recalculer → annoncer |
| `lib/main.dart` | +10 | R1.5 : le handler `openCourse` passe `depuisNotification: true` |
| `lib/widgets/paris/alert_widgets.dart` | +143 | R1.5 : `AlertTile.onTap` transmet la provenance réelle de l'alerte |
| `lib/widgets/paris/resultat_dialog.dart` | +2 | `signalerResultat(..., storageKeySuivi:, jourProgramme:)` |

**Aucun** changement de `pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`,
`android/`, `web/`. **Aucune** formule, aucun poids, aucun seuil, aucun critère,
aucun TOP3, aucun ELO, aucune règle de conservation modifié.
`lib/services/ia_pronostic_engine.dart`, `lib/models/zt_models.dart`,
`lib/services/ia_memory_service.dart`, `lib/services/zone_turf_service.dart`,
`lib/services/backup_service.dart` : **différentiel nul**.

### §12quinquies.2 — R1 : la provenance, pas la ressemblance

Le payload natif transporté par le canal
`com.racepredictor.predict/deep_link` (`MainActivity.kt` l.109 et l.121) est un
**identifiant d'alerte**, jamais une identité officielle de course. Le résolveur
`resoudreCibleDeepLink` le confronte désormais aux **données réelles** des
suivis : identifiant durable exact, sinon identité officielle démontrée
(jour + réunion + course). Avec `depuisNotification: true`, le repli « clé de
course canonique » est **interdit** : un payload nu ne fabrique plus de cible
par simple ressemblance.

Les trois défauts antérieurs — `identitesCompatibles` (jour inconnu ⇒ `true`),
repli `keys.any((k) => k.contains(courseKey))`, `_scrollToCourse` retombant sur
la première carte — sont **supprimés**.

Contrôle statique du handler `openCourse` (`lib/main.dart` l.1330-1373) :
pièce `controle_statique/CONTROLE_STATIQUE_HANDLER_opencourse.md` des preuves
hors dépôt. Lecture seule, **aucun harnais Android nouveau** : garde `mounted`,
seule branche traitée `tab == 'mes_paris'`, décision unique par
`resoudreCibleDeepLink`, scroll **conditionné** à `cible.storageKey`.

### §12quinquies.3 — R2 : annoncer le recalcul seulement s'il a eu lieu

Ordre imposé : **détecter → recalculer → annoncer**. Le libellé
« 🔄 Pronostic IA mis à jour » n'est émis qu'après un recalcul réel confirmé
(`reAnalyserCourse` ⇒ `true`, transmis par `recalculReel: true`). En cas de
refus (`false`), le message est « Recalcul IA non confirmé » et les numéros
concernés sont persistés tels quels.

### §12quinquies.4 — Témoins permanents (15)

| Bloc | Fichier | Témoins | Résultat |
|---|---|---|---|
| A51 | `test/bloc3_lot2_a51_provenance_notifications_test.dart` | 9 (A51-1 … A51-8bis) | 9/9 VERT |
| A52 | `test/bloc3_lot2_a52_annonce_recalcul_reel_test.dart` | 6 (A52-1, -2, -3, -4, -5a, -5b) | 6/6 VERT |

`flutter analyze` sur ces deux fichiers : `No issues found!`.

### §12quinquies.5 — Contre-épreuves comportementales (base `9f30e09`)

Assertions **identiques** avant et après ; worktree détaché sur `9f30e09`.

| Témoin | `9f30e09` | `77cdcf5` |
|---|---|---|
| A52-1 | ROUGE | VERT |
| A52-2 | ROUGE | VERT |
| A52-3 | VERT | VERT |
| A52-4 | ROUGE | VERT |
| A52-5a | VERT | VERT |
| A52-5b | VERT | VERT |

Journaux : `journaux/ROUGE_A52_<témoin>_9f30e09.log` (6 fichiers, hors dépôt).
Journal de suivi unique : `JOURNAL_SUIVI.md` (9 lignes d'incidents + mesures
négatives + matrice).

### §12quinquies.6 — Analyse statique

`flutter analyze` global : **87 diagnostics**, 0 erreur, 0 avertissement.
Réconciliation **individuelle** contre la référence `9f30e09` : ensembles de
diagnostics **identiques** (0 en moins, 0 en plus). Pièces :
`analyse/ANALYSE_9f30e09_PROPRE_87.txt`,
`analyse/ANALYSE_APRES_RETRAIT_SONDE_DQ.txt`.

### §12quinquies.7 — Suite globale machine (métrique canonique)

```
suites           664   (référence 662 → +2 fichiers de témoins)
testDone        9282   (référence 9 263 → +19)
visibles        8386   (9 282 − 896 hidden)
ignorés            3   (inchangé)
échecs             0
erreurs            0
done.success    true
EXIT               0
```

Réconciliation **individuelle** du différentiel (9 282 − 9 263 = **+19**) :

| Suite | avant | après | Δ |
|---|---|---|---|
| `bloc3_lot2_a51_provenance_notifications_test.dart` | 0 | 11 | +11 |
| `bloc3_lot2_a52_annonce_recalcul_reel_test.dart` | 0 | 8 | +8 |
| **toutes les 662 autres suites** | — | — | **0** |

Détail des 19 lignes : 15 témoins visibles + 2 `loading` + 2 `tearDownAll`
(les compteurs « loading » et « tearDownAll » sont `hidden=true` dans le
protocole `--machine`). **Aucun autre fichier n'a changé de nombre de tests.**

### §12quinquies.8 — Fait mesuré laissé à l'arbitrage (aucune correction)

**Question posée** : un cheval officiellement `DISQUALIFIE` peut-il encore
participer au recalcul IA ? **Réponse mesurée : OUI** `[DÉMONTRÉ]`.

Trois preuves indépendantes :
1. `data_refresh_service.dart:1640-1642` filtre sur `estHorsCourse` seulement ;
   `disqualifies` n'est lu qu'aux l.1669-1670 pour l'étiquette de log `'DQ: …'`.
2. `statutPmu` n'est **jamais assigné** dans `lib/` (seul lecteur :
   `surveillance_elo_coordination.dart:328`) ; le parseur ne construit
   `ZtPartant` qu'en `zone_turf_service.dart:2735` **sans** `statutPmu`, et il
   **saute** les `NON_PARTANT` (l.2021) ; `estHorsCourse` reste donc `false`.
3. `ia_pronostic_engine.dart:556-559` ne filtre aucun statut.

Sonde : `sondes/zz_sonde_dq_dans_recalcul_test.dart` (hors dépôt). Sortie :
`statuts=[PARTANT,PARTANT,PARTANT]`, `horsCourse=[false,false,false]`,
`scoresIA.keys=[1,2,3]`, `reAnalyserCourse(disqualifies:[2]) => true`,
`scoresIA.keys` après recalcul `= [1,2,3]`, partants réinjectés `= [1,2,3]`.

**Comportement préexistant**, hors des 5 fichiers autorisés, non introduit par
R1/R2. **Non corrigé** (aucun arbitrage, aucun nouvel audit). Portée exacte du
témoin A52-5b : « aucun partant actif ⇒ pas de recalcul » — et **non** « un
disqualifié est exclu ».

### §12quinquies.9 — Conclusion

Mandat LOT 2 / R1 + R2 clos sur `77cdcf55515dcb7e511eaaeeaa996072f4ca1945`.
15 témoins verts, contre-épreuves exécutées, analyse statique 87 identique,
suite globale 664 / 9 282 / 0 échec / `done.success=True` / `EXIT=0`.
**LOT 3 non engagé. Aucun APK.**

## §12sexies — LOT 2 / A53 : exclusion du cheval hors course dans le calcul IA

**SHA fonctionnel : `5a78d34a9fc3c09aa7e7fdf28faaaf0237b04b1c`**
**TREE : `f28b5eaa5013cf8e56835d0d25f01e66e4c33667`**
Départ : `e9a10f3cf...` → réparations `bb00918`, `185aa4b`, `6eda696`, `a154bc1`,
témoins `59c9411`, transport `5a78d34`.

### §12sexies.1 — Le défaut mesuré

Un cheval officiellement **hors course** (`DISQUALIFIE`, `NON_PARTANT`, `ARRETE`,
`TOMBE`, `DISTANCE`, `ABANDONNE`, `RETRAIT`) **participait encore au calcul IA**
`[DÉMONTRÉ]`. Mesuré par la sonde
`sondes/zz_sonde_dq_dans_recalcul_test.dart` (§12quinquies.8) :
`scoresIA.keys = [1, 2, 3]` avec un n°2 `DISQUALIFIE`.

Quatre chemins portaient la course **entière** au moteur :

| # | Chemin | Site |
|---|---|---|
| 1 | calcul initial de masse (isolate) | `data_refresh_service.dart` `_calculerPronosticsBatch` |
| 2 | actualisation d'un pronostic existant | `_signaturedReunions` + `reanalyserCourse` |
| 3 | repli synchrone | `_enregistrerPronosticsBatchFallback` |
| 4 | recréation | `ia_memory_service.dart` `recreerPronosticsManquants` |

### §12sexies.2 — Ce qui a été corrigé (4 paliers, aucun moteur touché)

- **Palier 1 (`185aa4b`)** — `_calculerPronosticsBatch` (isolate) filtre
  `course.partants.where((p) => !p.estHorsCourse)` et transmet `courseFiltre`
  au moteur, à la décision de pari et à la sérialisation (`courseJson`).
  Aucun partant actif ⇒ `continue` (aucun pronostic).
- **Palier 2 (`6eda696`)** — `_signaturedReunions` porte désormais le **statut
  officiel** (`'!${p.numero}:${p.statutPmu}'` pour les courses non terminées).
  Un passage `PARTANT → DISQUALIFIE` à effectif constant change donc la
  signature, la cascade n'est plus sautée, et le mécanisme **existant**
  d'invalidation (`reAnalyserCourse` → `invaliderEtRecalculer`) fait son
  travail. L'**anti-doublon est conservé** aux trois niveaux.
- **Palier 3 (`a154bc1`)** — le repli synchrone et la recréation filtrent de la
  même façon ; `ZtCourse.copyWith` **conserve** `nombreDeclaresPartants`
  (une copie de course ne perd plus l'effectif réglementaire). La recréation
  reste soumise au garde-fou temporel existant `_autoriserRecerationPasse` :
  **aucune** disqualification connue après la course n'est appliquée
  rétroactivement à une capture historique.
- **Complément (`5a78d34`)** — `ZtCourse.toJson()` / `fromJson()` transportent
  `nombreDeclaresPartants` sous la clé `nombre_declares_partants`.

### §12sexies.3 — Le transport de l'effectif réglementaire (complément)

`nombreDeclaresPartants` n'était sérialisé dans **aucun** sens. Tout
aller-retour JSON le perdait — cache local, sauvegarde/restauration, et surtout
**retour d'isolate** (`compute()`). La fiche enregistrée portait
`nbInscrits == null` et le verdict de places payées (ARB-57) retombait sur la
borne inférieure.

```
toJson()   : if (nombreDeclaresPartants != null)
               'nombre_declares_partants': nombreDeclaresPartants,
fromJson() : nombreDeclaresPartants: j['nombre_declares_partants'] as int?,
```

Le filtrage A53 rend ce défaut **décisif** : l'effectif analysé baisse (8 → 7)
alors que l'effectif officiel reste 8, et c'est **l'officiel** qui gouverne
« 2 places de 4 à 7 inscrits, 3 places dès 8 inscrits ».

| Donnée | Avant A53 | Après A53 sans transport | Après réparation |
|---|---|---|---|
| Inscrits officiels | 8 | 8 | 8 |
| Chevaux analysés | 8 | 7 | 7 |
| `nbInscrits` mémorisé | null | null | **8** |
| Verdict du troisième | Payé | Indéterminé | **Payé** |

**Portée** : on transporte une information officielle **déjà disponible**.
Aucune valeur modifiée, aucune valeur inventée ; clé absente (ancien JSON) ⇒
`null` ; effectif inconnu ⇒ la clé n'est pas écrite ; **aucune migration
historique** ; verdict réglementaire inchangé ; `invaliderEtRecalculer`
inchangé ; moteur, poids, seuils et formules intacts.

### §12sexies.4 — Témoins permanents (9, fichier unique)

`test/bloc3_lot2_a53_exclusion_disqualifie_test.dart`

| Témoin | Objet |
|---|---|
| A53-1 | calcul initial de masse, n°2 déjà DQ, 1er **et** 2e rafraîchissement |
| A53-2 | actualisation en mémoire quand le statut change ; `recharger()` ; 3e refresh sans recalcul redondant |
| A53-3 | repli synchrone (`executerFallbackPourMesure`) |
| A53-4 | recréation + refus d'une date passée |
| A53-5 | DQ successives n°2 puis n°3 : `[1,2,3]` → `[1,3]` → `[1]`, sans réintroduction |
| A53-6 | aucun partant actif ⇒ aucun pronostic, aucun succès annoncé, aucune bulle |
| A53-7 | mêmes numéros dans une autre course (R1C2) et une autre journée (J-2) : aucune contamination |
| A53-8 | **cas discriminant** : 8 inscrits officiels, 1 DQ, 7 analysés, chemin réel de l'isolate ⇒ `nbInscrits == 8`, `nbPartantsAnalyses == 7`, `verdictPlace(rang:3) == paye` ; contre-épreuve dans le même témoin : `nbInscrits == null` ⇒ `indetermine` |
| A53-9 | sérialisation : aller-retour conserve l'effectif ; ancien JSON sans la clé ⇒ `null` ; effectif inconnu ⇒ aucune clé |

### §12sexies.5 — Effectifs : ce que le filtrage conserve

`[MESURÉ]`

- **Effectif réglementaire conservé** : `nombreDeclaresPartants == 3` après
  exclusion (A53-1), `== 8` dans A53-8, inchangé aux deux paliers de A53-5.
- **Périmètre analysé** : `nbPartantsAnalyses` = chevaux **effectivement
  analysés** (2 dans A53-1/3/4, 7 dans A53-8, 1 au dernier palier de A53-5).
- **Contrat ARB-57 respecté** : `nbPartantsAnalyses` est la **borne inférieure
  figée à la création** ; `invaliderEtRecalculer` la **conserve**
  délibérément. A53-2 et A53-5 asservissent cette **conservation**, pendant que
  les **scores** portent l'exclusion. Aucune modification de
  `invaliderEtRecalculer`, du modèle, ni des règles de verdict placé.

### §12sexies.6 — Contre-épreuves comportementales

`[MESURÉ]` Un même témoin portable (`sondes/zz_ce_a53_portable_test.dart`),
qui **compile sur les trois états** et échoue sur ses **assertions** (aucune
erreur de compilation) :

| État | CE-A53-1 | CE-A53-2 | CE-A53-6 |
|---|---|---|---|
| `e9a10f3` (avant tout correctif DQ) | 🔴 `[1,2,3]` | 🔴 `[1,2,3]` | 🔴 pronostic créé |
| `bb00918` (correctif partiel : seul `reAnalyserCourse` filtrait) | 🔴 `[1,2,3]` | 🔴 `[1,2,3]` | 🔴 pronostic créé |
| `a154bc1` (courant) | 🟢 `[1,3]` | 🟢 `[1,3]` | 🟢 `null` |

Contre-épreuve du **transport**, worktree `/home/user/ce_59c9411` (état
`59c9411`, sans la réparation) : `A53-1 Expected: <3> Actual: <null>`,
`A53-8 Expected: <8> Actual: <null>`, `A53-9 Expected: <8> Actual: <null>`.
Journal : `journaux/ROUGE_AVANT_REPARATION_TRANSPORT_59c9411.log`.

**Distinction des deux états historiques** : `e9a10f3` est l'état **avant le
premier correctif DQ** (aucune exclusion, nulle part) ; `bb00918` est l'état
**après le correctif partiel** (seul `reAnalyserCourse` filtrait — le calcul
initial de masse, le repli et la recréation ne filtraient pas encore).

### §12sexies.7 — Analyse statique

`[MESURÉ]` `flutter analyze` global : **87 informations**, **0 erreur**,
**0 avertissement** ; réconciliation **individuelle identique** à la référence
`9f30e09` (`diff` des 87 lignes : identique). Aucun nouveau diagnostic.

### §12sexies.8 — Suite globale machine (métrique canonique)

| Mesure | Résultat |
|---|---|
| sujets | **665 suites** |
| `testDone` | **9 293** (dont 898 `hidden`, **3 ignorés** historiques) |
| échecs / erreurs | **0 / 0** |
| `done.success` | **true** |
| code de sortie | **0** |
| `done.time` | 958 804 ms |

Référence `77cdcf5` : 664 suites / 9 282 `testDone` / 3 ignorés.
Palier 4 `59c9411` : 665 suites / 9 291 `testDone` / 3 ignorés.
Différentiel : **+1 suite**, **+11 `testDone`**, ignorés inchangés
(`+9` du palier 4, `+2` pour A53-8 et A53-9). Aucune suite disparue.

**Incident de mesure consigné** : un premier run global a rendu `EXIT=1` sur un
**unique** échec, `test/services/l2_e5_arb55_restauration_test.dart`,
témoin S12 (`cloturesDeLaGeneration(generationApres)` = 2 au lieu de 1). Ce
témoin repose sur une **minuterie réelle** (`_prochaineFrontiere(minSecondes:
12)`) et n'atteint **ni** `toJson` **ni** `fromJson` de `ZtCourse` : il ne
construit aucun pronostic. Caractérisation mesurée, sans rien modifier : le
fichier relancé seul est vert 12/12 quatre fois de suite ; vert dans les suites
`77cdcf5` et `59c9411` ; le run global suivant est entièrement vert. Aucune
assertion affaiblie, aucun skip, aucun test modifié. Le run de référence
retenu est le run vert (`suite_5a78d34.jsonl`) ; le run instable est conservé
(`suite_5a78d34_RUN1_INSTABLE.jsonl`).

### §12sexies.9 — Conclusion

Correctif A53 clos sur `5a78d34a9fc3c09aa7e7fdf28faaaf0237b04b1c`.
9 témoins permanents verts, contre-épreuves comportementales exécutées sur
`e9a10f3`, `bb00918` et `59c9411`, analyse statique 87 identique, suite globale
665 / 9 293 / 0 échec / `done.success=True` / `EXIT=0`.
**Moteur IA, poids, seuils, formules et règles de conservation intacts.
LOT 3 non engagé. Aucun APK.**

---

## §12septies — A53 (ARBITRAGE) : CLASSEMENT IA ACTIF — filtrage en amont

### §12septies.1 — Le défaut mesuré par le contrôle indépendant

Le filtrage A53 (paliers 1 à 4, `5a78d34`) ne couvrait que les **chemins
persistés** : mémoire IA (`data_refresh_service`, `ia_memory_service`). Les
chemins qui **produisent le pronostic affiché** transmettaient encore la course
ENTIÈRE au moteur :

| Fichier | Ligne | Constat |
|---|---|---|
| `zone_turf_service.dart` | 2962 | `analyserCourse(courseTmp)` — tous les chevaux |
| `zone_turf_service.dart` | 3448 | `analyserCourse(course)` — tous les chevaux |
| `ia_pronostic_engine.dart` | 2393 | `genererPronostic` → `analyserCourse(course)` |
| `ia_pronostic_engine.dart` | 539 | `extraireScoresCriteres(course)` |
| `zt_models.dart` | 2132 | `partantsParRangIA` triait `partants` ENTIER |

Un cheval `DISQUALIFIE` recevait donc un **rang IA**, un **score exploitable**,
et — le point décisif — **entrait dans la normalisation min/max des autres
chevaux** : `_normaliserScores` prend le minimum et le maximum de TOUS les
chevaux reçus. L'exclure après le calcul n'aurait donc pas suffi.

Conséquence mesurée pour 8 inscrits dont 1 disqualifié : `nbInscrits` = 8 mais
le troisième cheval passait de « Payé » à « Indéterminé » (ARB-57.1).

### §12septies.2 — L'arbitrage

**Filtrage en amont, sur une copie de travail. `ia_pronostic_engine.dart` GELÉ.**
Aucune formule, aucun poids, aucun seuil, aucun des 19 critères, aucun
apprentissage, aucune règle financière n'est touché : **seules les données
transmises au moteur changent**.

Deux listes, et deux seulement :

| | `partants` | `partantsActifsIA` |
|---|---|---|
| Contenu | tous les chevaux publiés | hors course exclus |
| Statut | conservé (`DISQUALIFIE` affichable) | — |
| Rang IA | aucun pour le hors course | rangs 1…n |
| Usage | informations officielles | scores, classements, recommandations |

### §12septies.3 — Autorité unique dans `ZtCourse` (`lib/models/zt_models.dart`)

- `partantsActifsIA` — `partants.where((p) => !p.estHorsCourse).toList()`,
  prédicat **existant**, aucune seconde règle introduite ;
- `courseAnalyseIA` — copie de travail transmise au moteur
  (`identical(course.courseAnalyseIA, course)` quand aucun cheval n'est exclu) ;
- `partantsParRangIA` — ne trie plus que les actifs (le hors course n'est pas
  relégué en dernière position : il est **absent** du classement) ;
- `fusionnerOfficielsEtClassement({officiels, actifsClasses})` — reconstitue la
  liste officielle : les hors course reviennent avec leur statut, **sans** rang
  ni score IA (neutralisés : `scoreIA: 0.0, labelIA: '', rang: 0`).

`copyWith` conserve `nombreDeclaresPartants` (acquis A53-3/A53-4) : l'effectif
réglementaire survit à la copie de travail.

### §12septies.4 — Raccordements

| Fichier | Intervention |
|---|---|
| `zone_turf_service.dart` 2973 | `analyserCourse(courseTmp.courseAnalyseIA)` + capture T₀ sur la même copie |
| `zone_turf_service.dart` 3469 | `analyserCourse(course.courseAnalyseIA)` + capture et coordinateur sur la même copie |
| `course_detail_screen.dart` 75 | `genererPronostic(course.courseAnalyseIA, …)` |
| `paris_detail_screen.dart` 162 | idem |
| `bet_bottom_sheet.dart` 3293 | `extraireScoresCriteres(course.courseAnalyseIA)` |
| `score_brut_v6.dart` 181 | `extraireScoresCriteres(course.courseAnalyseIA)` (son champ était déjà filtré) |
| `recommandation_pari_service.dart` 495 | garde d'abstention portée sur `partantsActifsIA` |

La dernière ligne est une **garde**, pas une règle : sans elle, une course dont
TOUS les chevaux sont hors course faisait `.first` sur une liste vide dans les
branches `_simpleGagnant` / `_simplePlace` / `_gagnantPlace`. L'abstention
existante (« À surveiller », `nbNumeros: 0`) est réutilisée telle quelle.

### §12septies.5 — Validation (commit `c0ce9e9`)

Témoin `test/bloc3_lot2_a53_raccordement_affichage_test.dart` — **11 témoins**,
aucun témoin existant réécrit :

| Témoin | Ce qu'il prouve |
|---|---|
| A53-A1 | liste officielle complète (3) / classement actif (2) |
| A53-A2 | **modifier le DQ ne change AUCUN score actif** (scénario 4) |
| A53-A3 | tous actifs ⇒ `courseAnalyseIA` est la course elle-même |
| A53-A4 | `partantsParRangIA` exclut le DQ (rangs 1, 2) |
| A53-A5 | tous hors course ⇒ abstention, aucune exception (scénario 9) |
| A53-A6 | la recommandation ne propose jamais un DQ |
| A53-A7 | `extraireScoresCriteres` filtré : aucun critère du DQ |
| A53-A8 | effectif réglementaire 8 / analysés 7, traversée JSON |
| A53-A9 | non-régression `score_brut_v6` : tous actifs `[1,2,3]`, avec DQ `[1,3]` |
| A53-A10 | capture T₀ : champ `[1,3]`, normalisés `[1,3]`, aucun brut DQ |
| A53-A11 | actualisation après DQ : avant 3, après 2, officiels 3 |

Mesures : `MESURE-A53-A2 actifs=3 scoresIdentiques=true`,
`MESURE-A53-A10 champCapture=[1, 3] normalises=[1, 3]`,
`MESURE-A53-A5 actifs=0 classement=0 reco=À surveiller`.

Témoins A53 historiques : 9/9 verts. Total A53 : **20 témoins verts**.

### §12septies.6 — Contre-épreuve

Le témoin permanent ne compile pas sur `48ccdb4` (API `partantsActifsIA`
absentes) : **une erreur de compilation n'est pas une contre-épreuve**. Le
témoin portable `sondes/zz_ce_a53_affichage_portable_test.dart` n'emploie que
des API communes aux deux états :

| Témoin | `48ccdb4` | `c0ce9e9` |
|---|---|---|
| CE-A53-AFF-1 | **ROUGE** `Expected: ['1','3'] Actual: ['1','2','3']` | VERT |
| CE-A53-AFF-2 | **ROUGE** `Expected: false Actual: <true>` | VERT |

Journaux : `journaux/CONTRE_EPREUVE_48ccdb4_A53_AFFICHAGE.log`,
`journaux/APRES_6846d53_A53_AFFICHAGE.log`.

### §12septies.7 — Gel du moteur et protections

`git diff 48ccdb4..c0ce9e9 -- lib/services/ia_pronostic_engine.dart` → **vide**.
7 fichiers `lib/` modifiés, 144 insertions / 18 suppressions, tous dans le
périmètre des partants transmis. Aucun test supprimé, aucun skip, aucune
assertion affaiblie. Aucun APK. LOT 3 non engagé.

### §12septies.8 — Analyse statique

`flutter analyze` : **87 informations, 0 erreur, 0 avertissement** ;
réconciliation **individuelle 87/87 IDENTIQUE** à `9f30e09`.

---

## §12octies — LOT 2 · publication du recalcul : le produit du calcul au lieu de son entrée

**Mandat** : `Consigne_unique_BLOC3_LOTS_2_3_4_6.md` §2 (30 décembre 2026).
**Base** : `c689a3eba4315bc93a74e214a8519755c0ac18a7` (arbre `1a28d9d6`).
**SHA fonctionnel livré** : `8d1f133a4197be38f5ee48b9100ecbbb8ab67c6c`
(arbre `651dc83d0f7b308461579096d5b19ac882ef4e70`).
**Correctif** : deux patchs fournis par la consigne — `01_preuves.patch`
(arbre intermédiaire `508d028e1590e91d5bd4983bdff3b437faf8ba5b`),
`02_publication.patch` (arbre final `651dc83d`). Les deux arbres ont été
reproduits exactement par `git write-tree` avant tout commit.

### §12octies.1 — Le défaut : écrire l'entrée au lieu du produit

`reAnalyserCourse` (`lib/services/data_refresh_service.dart`) calculait
correctement les nouveaux scores puis publiait **la copie d'entrée** :

```dart
final (partantsClasses, scoresCriteres) =
    IaPronosticEngine.analyserCourseAvecCriteres(courseFiltre);   // produit
...
newCourses[idx] = courseFiltre;                                   // entrée réinjectée
```

`courseFiltre` ne porte que les chevaux actifs **avec leurs anciens
`scoreIA` / `rang`**. Trois conséquences mécaniques, toutes mesurées par
la contre-épreuve :

| Conséquence | Mécanisme |
|---|---|
| scores et rangs périmés à l'écran | la mémoire IA reçoit `partantsClasses`, la liste servie garde l'ancien objet |
| le DQ disparaît des officiels | la copie filtrée ne le contient plus → contredit l'arbitrage « deux listes » |
| classement en circulation à zéro actif | sortie anticipée sans neutraliser les rangs |

Ce n'était pas un défaut du moteur : l'entrée du moteur était bonne, c'était
la **publication** de sa sortie qui manquait.

### §12octies.2 — Ce que le correctif change

- **Un seul calcul des actifs** : `officielle` (statuts actualisés) puis
  `analyse = officielle.courseAnalyseIA` ; la liste, les rangs, la fiche et la
  confiance viennent désormais de `partantsClasses`.
- **Publication fusionnée** :
  `publiee = officielle.copyWith(partants: fusionnerOfficielsEtClassement(officiels: officielle.partants, actifsClasses: classes))`
  → le DQ reste dans la liste officielle avec son statut, sans rang IA.
- **Nouvelle référence** (`_reunions = List.of(_reunions)..[i] = …`) : le
  changement est observable à **effectif constant**.
- **Statuts officiels transportés** : `AlertService` transmet le motif PMU
  exact (une chute reste `TOMBE`, une DQ reste `DISQUALIFIE`) jusqu'à
  `reAnalyserCourse` (entrée optionnelle `statutsOfficiels`, rétro-compatible).
- **Caches protégés** : `ZoneTurfService.remplacerProgrammeSiCourant` n'échange
  que l'instantané encore courant ; l'écriture passe par `_ecrireProtegeCache`
  et ne crée aucune entrée ni ne prolonge le TTL.
- **Capture immuable** : `invaliderEtRecalculer` réécrit
  `captureProbabilites: idx >= 0 ? _pronostics[idx].captureProbabilites : null`.
- **Écrans** : `programme_screen` et `races_screen` comparent les références
  (`!identical`) et non les longueurs ; `course_detail_screen` suit la
  publication sur le triplet exact et se désabonne ; `paris_detail_screen`
  raccorde la fiche ouverte et alimente les favoris PMU depuis le champ actif.
  `_signalementHorsCourse()` passe dans un `SliverToBoxAdapter` (le
  débordement de 48 px mesuré disparaît).
- **À zéro actif** : classement vide, confiance nulle, officiels consultables,
  aucun succès annoncé, retour `false`.

### §12octies.3 — Calcul, publication, rendu : trois étages distincts

Les trois assertions sont séparées dans les témoins, comme la consigne
l'exige (« ne pas s'arrêter au succès d'une fonction de fusion, du calcul des
critères, d'une écriture de pronostic, ni même du seul en-tête ») :

| Étage | Preuve | Contre-épreuve base |
|---|---|---|
| calcul des 19 critères | R9 (capture T0 intacte), R8 (durée de validité non prolongée) | échec |
| publication dans la réunion | R1, R2, R3, R10 | échec |
| rendu / écran déjà ouvert | R5, R6, R7, R12, R13, R14, R15 | échec |
| contrôles positifs | **R4**, **R11** | **verts avant aussi** |

Les deux « étapes » signalées par le mandat sont consignées séparément : la
première correction du service laissait un **ticket déjà ouvert sur le TOP 3** ;
après raccordement de l'écran le TOP 2 était juste mais le **n° 2 figurait
encore dans les favoris PMU** — c'est le dernier maillon, couvert par R12 et R15.

### §12octies.4 — Contre-épreuve et résultats

| Mesure | Base `c689a3e` + `01_preuves` | Copie corrigée |
|---|---|---|
| `bloc3_lot2_a53_publication_recalcul_test.dart` | **EXIT=1, +2 -13** | **EXIT=0, +15** |
| 13 échecs comportementaux | oui (aucun échec de compilation) | — |
| contrôle positif R4 | vert | vert |
| contrôle positif R11 | vert | vert |

Worktree détaché `avant/temoin_c689a3e` hors de l'arbre principal, arbre
`508d028e` vérifié par `git write-tree` ; `flutter pub get --enforce-lockfile`
puis `git diff --exit-code -- lib pubspec.lock` → vide (le correctif ne touche
ni le code ni le verrou).

**Tests préexistants réalignés** (déclarés par le mandat §2.4) :
`bloc3_lot2_a48t_reanalyse_verite_test.dart` et
`bloc3_lot2_a49b_r04g_identite_refusee_test.dart` attendaient cinq chevaux au
total après exclusion du sixième ; la fixture porte six officiels dont le
sixième est déjà `NON_PARTANT`. Les deux fichiers vérifient désormais les six
officiels, le motif et la neutralisation du sixième, puis les cinq actifs
classés. Les refus sur identité invalide et les contrôles des autres courses
sont conservés. Aucune suppression, aucun skip, aucune assertion neutralisée.

### §12octies.5 — Validation

| Mesure | Résultat |
|---|---|
| Groupe ciblé (27 fichiers, `liste_ciblee.txt`) | **207 tests, 0 échec** |
| Témoins A53-R1…R15 | **15/15 verts** |
| `bloc3_lot2_a48t` / `a49b_r04g` | 7 + 7 testDone, tous verts |
| `flutter analyze --no-fatal-infos` | **87 informations, 0 avertissement, 0 erreur** |
| Réconciliation des 87 localisations | **87/87 identique** à `c689a3e` |
| Suite globale machine (`8d1f133`) | **667 suites / 9 322 testDone / 901 hidden / 3 ignorés / 0 échec / 0 erreur / `EXIT=0` / `done.success=true`** |

Différentiel vs `c689a3e` (666 / 9 305 / 899 hidden / 3 ignorés) : **+1 suite,
+17 testDone, +2 hidden**, ignorés inchangés, **0 suite disparue**. Une seule
suite change de compteur : `bloc3_lot2_a53_publication_recalcul_test.dart`
(0 → 17, dont 2 hidden = 15 visibles). Journal : 12 664 405 octets,
SHA-256 `babdb66bf798c1061841e6330c09b6300cb3f26c9d07a22540fc96c140f235f8`.

### §12octies.6 — Gel du moteur et interdictions

`git diff --cached --exit-code -- lib/services/ia_pronostic_engine.dart` →
**vide**. Aucune formule, aucun poids, aucun seuil, aucun des 19 critères,
aucun apprentissage, aucune règle financière, aucun montant officiel, aucune
rétention modifiés. Aucune réouverture des corrections acquises (calcul
initial, classement actif, capture T0, effectif réglementaire). Aucun audit
général. Aucun APK. LOT 3 non démarré.

**Limites** : les témoins valident les actions Flutter et le contenu remis au
canal de notification simulé ; ils ne valident pas la réception sur un appareil
Android. Aucune amélioration de la qualité prédictive n'est déduite de la
réussite des tests.


---

# §12nonies — BLOC 3 · LOT 3 : clôture (30 décembre 2026)

**SHA fonctionnel** `c046f6721a1b0189fd9eed74e52ff12832b1f461`
(ascendant direct `8ee9fe1` → `6bc2c08` → … → `8d1f133` clôture du LOT 2).
**Périmètre** : LOT 3 seul — les 20 obligations. **En caisson : aucun APK, LOT 4 non engagé.**

### §12nonies.0 — Base et méthode de ce lot

Le LOT 3 a été conduit **obligation par obligation**, chacune livrée avec :
un défaut **mesuré** (jamais supposé), un **témoin permanent** discriminant
(positif + négatif), une **contre-épreuve** quand la nature du correctif
l'autorisait, une **analyse statique** ramenée à 87 et un **commit local**
portant le jeton d'intervention. Aucune obligation n'a été déclarée close sur
une simple lecture de code ou une erreur de compilation.

### §12nonies.1 — Le différentiel des protections depuis la clôture du LOT 2

Base `8d1f133` (clôture LOT 2) → `c046f67`.

| Nature | Nombre | Détail |
|---|---|---|
| `lib/` modifiés | 25 | 2 créés (`version_application_service.dart`, `categorie_confiance.dart`) |
| `lib/services/ia_pronostic_engine.dart` | **0** | `git diff` **vide** — moteur **GELÉ**, vérifié avant chaque commit |
| `android/` | **1** | `MainActivity.kt` seul (A10, fiche « À propos ») |
| `pubspec.yaml` / `pubspec.lock` | **0** | aucune dépendance ajoutée |
| `test/` | 32 fichiers | 24 créés, 8 modifiés — **0 fichier supprimé** |
| Suites disparues | **0** | mesuré par différentiel de suites de la suite globale |

**Contrôle du gel des corrections acquises** : aucune de `A01…A17/A19` n'a été
rouverte. Les seules modifications des *harnais* historiques sont **additives** :
`e10_na19_bet_sheet_widget_test.dart` (paramètre optionnel `reunionOverride`,
défaut inchangé → BS-01..BS-06 non régressés), `e10_l3_05_source_unique_projections_test.dart`
(la garde statique X.2 reconnaît la publication ciblée de deux producteurs nommés),
`mandat2312_perimetre_des_cles_test.dart` (127 → **133** clés : A14 a
**légitimement** ajouté 6 préférences d'écran au périmètre — mise à jour de la
liste canonique **et** du compteur dans le même commit, comme le test le prescrit).

### §12nonies.2 — Analyse statique

```
flutter analyze --no-fatal-infos  ->  87 issues found.
0 erreur · 0 avertissement
```

Mesurée **après** le dernier correctif (`c046f67`) : 87, identique à la
référence du LOT 2. Un pic transitoire à 89 (§12nonies.3, cause : un import
erroné) a été corrigé dans le commit qui l'avait introduit.

### §12nonies.3 — Suite globale machine, SHA figé `c046f67`

```
suites            691   (référence 667 → +24 fichiers de témoins LOT 3)
testDone         9502   (référence 9 322 → +180)
visibles         8569   (9502 − 242 hidden − 691 loading)
hidden            242   (référence 901 → +? voir note)
ignorés (skip)      3   (IDENTIQUES à la référence, 3/3)
échecs              0
erreurs             0
done.success     true
EXIT                0
```

Note de décomposition : les compteurs « loading » (691, un par suite) et
« hidden » sont comptés séparément par le protocole `--machine` ; la somme
`visibles + hidden + loading = 9502` est vérifiée. `9 502 − 9 322 = 180`.

Réconciliation **individuelle** (+180), 26 suites changent de compteur,
**aucune suite ne disparaît** :

| Suite | avant | après | Δ |
|---|---|---|---|
| `bloc3_lot3_a01_journee_express_test.dart` | 0 | 7 | +7 |
| `bloc3_lot3_a02_conseil_accueil_test.dart` | 0 | 5 | +5 |
| `bloc3_lot3_a02_figeage_503_test.dart` | 0 | 2 | +2 |
| `bloc3_lot3_a03_medaille_meilleur_pari_test.dart` | 0 | 8 | +8 |
| `bloc3_lot3_a04_accueil_etats_test.dart` | 0 | 9 | +9 |
| `bloc3_lot3_a06_rafraichissement_confiance_test.dart` | 0 | 12 | +12 |
| `bloc3_lot3_a07_sons_vibrations_test.dart` | 0 | 12 | +12 |
| `bloc3_lot3_a08_a09_bankroll_et_filtre_test.dart` | 0 | 15 | +15 |
| `bloc3_lot3_a10_a_propos_test.dart` | 0 | 9 | +9 |
| `bloc3_lot3_a12_gmail_test.dart` | 0 | 9 | +9 |
| `bloc3_lot3_a13_reset_alertes_test.dart` | 0 | 11 | +11 |
| `bloc3_lot3_a14_t10_sauvegarde_restauration_test.dart` | 0 | 2 | +2 |
| `bloc3_lot3_a14_t1_t2_t7_t11_affichage_test.dart` | 0 | 6 | +6 |
| `bloc3_lot3_a15_statut_api_test.dart` | 0 | 11 | +11 |
| `bloc3_lot3_a16_discipline_favorite_test.dart` | 0 | 8 | +8 |
| `bloc3_lot3_a17_fusion_config_test.dart` | 0 | 6 | +6 |
| `bloc3_lot3_a18_concordance_chaine_test.dart` | 0 | 7 | +7 |
| `bloc3_lot3_a19_programme_unique_test.dart` | 0 | 8 | +8 |
| `bloc3_lot3_a25_pronostic_zt_test.dart` | 0 | 7 | +7 |
| `bloc3_lot3_a26_concordance_pari_test.dart` | 0 | 7 | +7 |
| `bloc3_lot3_guichet_top5_test.dart` | 0 | 2 | +2 |
| `bloc3_lot3_top5_cf_publication_test.dart` | 0 | 10 | +10 |
| `bloc3_lot3_top5_detail_course_test.dart` | 0 | 2 | +2 |
| `bloc3_lot3_top5_raccordement_test.dart` | 0 | 2 | +2 |
| `l2_3_detail_journee_l0_test.dart` | 11 | 12 | +1 |
| `l3_e8_projection_auras_test.dart` | 24 | 26 | +2 |
| **les 665 autres suites** | — | — | **0** |

Les **3 skips historiques** sont **exactement** ceux de la référence :
`a26_coexistence_bareme_test.dart` (`A26-COEX-2.1`, preuve historique) et
`mandat2312_tg85_refus_huit_sites_test.dart` (`TG85-n59/60`, `TG85-n63/64`).
**Aucun skip ajouté, 0/3 retiré.**

### §12nonies.4 — Un échec mesuré et traité (premier passage sur `8ee9fe1`)

Le **premier** passage de la suite globale, sur `8ee9fe1`, a rendu
`691 / 9 501 / 8 568 vis. / 242 hidden / 3 ignorés / 2 ÉCHECS / EXIT=1`.

*Échecs* : `v23_b5c_reset_user_prefs_test.V23-3` (attendu `['Tiercé']`, obtenu `[]`)
et `e4_b4_arb30_ecritures_concurrentes_test.E7` (attendu `{'Quinté+': 2}`, obtenu `{}`).

**Cause unique démontrée** (reproduite isolement, deux fois) :
`ia_user_prefs_service.dart`, boucle de comptage d'A16, lisait
`tc.storageKey` / `tc.key` en **duck-typing nu**. Sur un objet qui n'expose
ni l'un ni l'autre (les doublures `_FauxTracked` de V23-3 et `_FauxPari` de
E7), l'accès **lève** `NoSuchMethodError`, le `catch (_) {}` englobant l'avale
et **l'entrée entière est écartée**. Or A16 avait écrit : « une entrée SANS clé
identifiable est comptée (on ne cache pas un pari réel) ». Le code contredisait
son propre commentaire.

**Correctif** (aucun seuil, aucun poids, aucune règle métier) : la lecture
d'identité est **isolée** dans une fonction locale tolérante — un champ absent
vaut `null`, jamais une entrée perdue. Sans identité, l'entrée est comptée sans
dédoublonnage, exactement comme A16 l'avait écrit. Le dédoublonnage des
identités réelles est inchangé (T2/T3 d'A16 toujours verts).

**Témoin permanent ajouté** : `A16-T7` — « un ticket SANS champ identité lisible
reste COMPTÉ ». Mesure : `parType={Tiercé: 1, Quinté+: 2}`,
`hippo={AUTRE-HIPPODROME: 1, Vincennes: 2}`, `doublonsIgnores == 0`.
Avant correctif ce témoin rendait `parType={}`.

**Aucune assertion affaiblie, aucun test supprimé, aucun skip ajouté.**
Le journal du premier passage est conservé (`suite_lot3/suite_RUN1_ECHEC_8ee9fe1.jsonl`).

### §12nonies.5 — Les 20 obligations du LOT 3, bilan nominatif

| Obligation | Nature | Statut | Preuve (suite LOT 3) | Réserve |
|---|---|---|---|---|
| **A01** Journée express | correction validée | **CLOS** | `a01_journee_express_test` 7 | — |
| **A02** Conseil de l'accueil + figeage 503 | correction validée | **CLOS** | `a02_conseil_accueil_test` 5 + `a02_figeage_503_test` 2 | — |
| **A03** Médaille du Meilleur Pari = état typé | correction validée | **CLOS** | `a03_medaille_meilleur_pari_test` 8 | — |
| **A04** États de l'accueil (vide / panne) | correction validée | **CLOS** | `a04_accueil_etats_test` 9 | — |
| **A05** Clé de course sans date (3 sites) | contrôle de conservation | **NON ROUVERT** (hors périmètre de ce lot, déjà traité au LOT 2) | — | — |
| **A06** Retour d'état du rafraîchissement | correction validée | **CLOS** | `a06_rafraichissement_confiance_test` 12 | — |
| **A07** Sons et vibrations (libellés + refus) | correction validée | **CLOS** | `a07_sons_vibrations_test` 12 | — |
| **A08** Capital du profil — trois montants | correction validée | **CLOS** | `a08_a09_bankroll_et_filtre_test` 15 (dont 8) | — |
| **A09** Filtre de Progression | correction validée | **CLOS** | `a08_a09_bankroll_et_filtre_test` 15 (dont 7) | — |
| **A10** Fiche « À propos » + version installée | correction validée | **CLOS côté Flutter** | `a10_a_propos_test` 9 | **★ validation physique DUE** — branche Kotlin `PackageManager` : les tests Flutter ne remplacent pas l'appareil |
| **A11** Mode Sommeil | contrôle de conservation | **DÉJÀ CORRIGÉ (R21)** | — | **★ validation physique DUE** — cache RAM + plage + cohérence Kotlin |
| **A12** Gmail honnête (préférence locale) | correction validée | **CLOS** | `a12_gmail_test` 9 | — |
| **A13** Confirmation commune de la remise à zéro des alertes | correction validée | **CLOS** | `a13_reset_alertes_test` 11 | — |
| **A14** Persistance des six préférences d'écran | correction validée | **CLOS** | `a14_t1_t2_t7_t11_affichage_test` 6 + `a14_t10_sauvegarde_restauration_test` 2 | — |
| **A15** Statut API raccordé aux faits d'acquisition | correction validée | **CLOS** | `a15_statut_api_test` 11 | — |
| **A16** Discipline favorite + dédoublonnage | correction validée (R2 : lecture d'identité tolérante) | **CLOS** | `a16_discipline_favorite_test` 8 (7 + T7) | — |
| **A17** Configuration de fusion, aucun symbole ressuscité | contrôle de conservation | **CLOS** | `a17_fusion_config_test` 6 | — |
| **A18** Concordance du type de pari sur toute la chaîne | correction validée | **CLOS** | `a18_concordance_chaine_test` 7 | — |
| **A19** Programme unique (`ProgrammeScreen`) | correction validée | **CLOS** | `a19_programme_unique_test` 8 | — |
| **A25** Pronostic ZT — provenance mesurée | correction validée | **CLOS** | `a25_pronostic_zt_test` 7 | — |
| **A26** Sept barèmes concurrents → barème unique | contrôle de conservation | **CLOS côté Flutter** | `a26_concordance_pari_test` 7 + `a26_convergence_test` (existant) | **★ validation physique DUE** — les tests Flutter ne remplacent pas l'appareil |

**Chiffre du bilan** : **17 obligations** closes par correction ou contrôle
validé dans ce lot, **3 obligations à validation physique due** (A10, A11, A26)
— voir §12nonies.7.

### §12nonies.6 — Ce qui n'a PAS été touché

`lib/services/ia_pronostic_engine.dart` : **0 diff** sur toute la période du
LOT 3. Aucune formule, aucun poids, aucun seuil, aucun des 19 critères, aucun
apprentissage, aucune fenêtre dynamique de Fable, aucun acquis TOP5 / T0 / T−10,
aucun gradient, aucun TOP3 learning, aucun ELO, aucune règle PMU, aucune donnée
historique. Les règles financières et de rétention sont intactes.
Aucun ticket enregistré modifié. Le choix manuel du type de pari reste
souverain (mesuré par A18-T6 : le pari écrit porte le type choisi).

### §12nonies.7 — Validations PHYSIQUES encore dues (à ne pas masquer)

Les trois obligations suivantes sont **vertes en tests Flutter** mais leur
contrat réel engage un comportement **Android natif** que le banc de test ne
peut pas observer. **Les tests ne les remplacent pas.**

| | Ce qui reste à faire | Pourquoi les tests ne suffisent pas |
|---|---|---|
| **A10** | Installer l'APK sur un appareil et ouvrir la fiche « À propos » : la version affichée doit être celle **réellement installée** (`PackageManager`) | Flutter lit une version simulée ; la branche Kotlin `PackageManager` n'est jamais exécutée par le banc |
| **A11** | Activer le Mode Sommeil sur un appareil et vérifier la plage horaire + le cache RAM | Le contrôle vit dans le Worker Kotlin ; aucun test Dart ne l'exécute |
| **A26** | Ouvrir l'app et vérifier qu'un seul barème gouverne la recommandation, sur un appareil | Le barème parallèle est supprimé côté Dart (1 452/1 452 mesuré en test) mais la validation d'appareil reste due |

### §12nonies.8 — Encaissement et ports

- **Aucun APK** construit dans ce lot.
- **LOT 4 non engagé** : il attend la validation de la présente livraison.
- **Aucun nouvel audit général** — périmètre strictement limité aux 20 obligations.
- **Suite globale** : une seule suite machine par SHA, lancée détachée
  (`setsid -f`), jamais deux en parallèle.

**Conclusion §12nonies** : le LOT 3 est techniquement clos sur `c046f67` —
17 obligations validées, 3 validations physiques documentées comme dues,
analyse statique 87/0/0, suite globale unique 691/9 502/242/3/0 échec/EXIT=0/
`done.success=true`, moteur gelé, protections non régressées.


---

# §12nonies.bis — LOT 3 · A14 R2 : lecteurs tolérants (30 décembre 2026)

**Base** `206fb805abf9919b47dad2395043c39a5147de49` ·
**SHA fonctionnel** `2860643` (ascendant direct de `206fb80`).

### §12nonies.bis.1 — Défaut mesuré

Les six préférences d'écran ajoutées au périmètre par A14 étaient relues avec
`prefs.getDouble` / `getString` / `getInt`. Si une clé **déjà présente** porte
une valeur de **type incompatible** (écriture d'une version antérieure,
restauration, écriture tierce), la lecture **lève `_TypeError`** à l'ouverture
de l'écran : `BestBetScreen`, `ProfileScreen` (filtre de dates),
`ProfileProgressionTab` (mise, type de pari, nombre de jours).

### §12nonies.bis.2 — Contre-épreuve (témoins seuls, base NON corrigée)

`git apply --include='test/*'` puis `flutter test` du fichier A14 :
**+5 −6**, six `_TypeError`, un par nouveau témoin.
Journal : `$P/lot3/A14_R2_AVANT_ROUGE_6_TypeError.log`.

### §12nonies.bis.3 — Correctif (lecture seule, 3 lecteurs)

| Fichier | Méthode |
|---|---|
| `lib/screens/best_bet_screen.dart` | `_chargerCapitalSimulation` |
| `lib/screens/profile_screen.dart` | `_chargerFiltre` |
| `lib/widgets/profile/profile_progression_tab.dart` | `_chargerPreferences` |

Lecture via `prefs.get(...)` + **test de type** (`is double && isFinite`,
`is String`, `is int`). La valeur invalide n'est **ni effacée ni remplacée**
sur le disque : le lecteur retombe sur le **défaut déjà existant dans
l'écran**. **Aucune écriture ajoutée** (0 `setDouble`/`setInt`/`setString`/
`remove`), **aucune clé modifiée**, aucun seuil, aucun poids, aucune règle.

### §12nonies.bis.4 — Validation

| Mesure | Résultat |
|---|---|
| Fichier A14, protocole machine | **testDone 12, visibles 11, hidden 0, skip 0, fail 0** (5 anciens intacts + 6 nouveaux) |
| Gardes (5 fichiers) | **25 tests, « All tests passed! »** — périmètre des clés, restauration/reset, capital refusé, A14-T10, A16 |
| `flutter analyze --no-fatal-infos` | **87 issues found** (0 erreur, 0 avertissement) |
| `git diff --check` | propre |
| Suite globale machine (`2860643`) | **691 suites / 9 508 testDone / 8 575 visibles / 242 hidden / 3 ignorés / 0 échec / 0 erreur / `EXIT=0` / `done.success=true`** |
| Réconciliation vs `c046f67` | **+6 testDone, une seule suite** (`bloc3_lot3_a14_t1_t2_t7_t11_affichage_test` 6 → 12), 0 suite disparue, 3 skips identiques |

Journal : 12 964 336 o, SHA-256
`d9132aa902c1d98de3ce60d6d5994f576eec410d8a5c4d5b162f53495624789a`.

### §12nonies.bis.5 — Réserves inchangées

**A10, A11, A26** : validations **physiques** toujours dues. Le correctif ne
traite **aucune** nouvelle règle de persistance atomique ; il ne constitue ni
une validation appareil, ni une relance de la suite globale au-delà de celle
consignée ci-dessus. **Aucun APK. LOT 4 non engagé.**
