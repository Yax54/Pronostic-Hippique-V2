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
