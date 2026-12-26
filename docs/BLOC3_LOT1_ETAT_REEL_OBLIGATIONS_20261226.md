# BLOC 3 — LOT 1 : ÉTAT RÉEL ET EXHAUSTIF DES OBLIGATIONS RESTANTES

**Date d'exécution :** 26 décembre 2026
**Référence Git de départ :** `3d4f685d973cee7dea2df7e382048d5fafa379c7` (TREE `f80517e42d4583efc56d723d748dd40d94004f78`)
**Branche :** `main` — aucun push.
**Nature :** document de périmètre. **Aucune correction de production n'est apportée par ce LOT.**

---

## §0 — OBJET, MÉTHODE, ÉTIQUETTES

Ce document est le **livrable unique du LOT 1 du BLOC 3**. Il recense, qualifie et répartit
**toutes** les obligations du BLOC 3 dans les **10 LOTS** fixés par le mandat.

Étiquettes employées : `[MESURÉ]` (lu/exécuté dans le code courant) · `[DÉRIVÉ]` (déduit
mécaniquement d'une mesure) · `[DÉCLARÉ]` (affirmé par un document antérieur) ·
`[HYPOTHÈSE]` · `[NON MESURABLE]` · `[DÉMONTRÉ]` (établi par preuve exécutée).

**Règle R0.10 appliquée sans exception** : un statut se dérive de la **chronologie Git**, du
**code d'exécution courant** et des **tests existants** — jamais du seul registre d'audit.

**Sources dépouillées** (lecture seule) :

| Source | Lignes | Rôle |
|---|---|---|
| `docs/FEUILLE_DE_ROUTE_GENERALE.md` | 5 619 | §4 (D1–D13), §6.3 (registre BL3), §7 (R21), §8 (10 blocs techniques), §9 (11 points), §10 (chantiers), §13 (limites), §17, §24.11, §30.3 (chantier 64) |
| `audit/RAPPORT_BLOC3.md` | 3 847 | registre consolidé l. 3589-3660 — **daté au 25/11/2026 06h22, commit `2e96aae`** |
| `audit/SYNTHESE_TROIS_BLOCS.md` | 105 | 9 familles F1–F9, 6 P0 |
| `audit/RAPPORT_CONSOLIDE_BLOC1.md`, `RAPPORT_BLOC2.md`, `FEUILLE_DE_ROUTE.md` | 619 / 1 358 / 137 | protections acquises |
| `docs/CHECKLIST_LOT3_CHANTIER56.md`, `REGISTRE_ARBITRAGES_CHANTIER56.md`, `PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` | — | chantier 64, report du widget au BLOC 3 |
| `docs/REGISTRE_CORRECTIONS_ETAT_REEL_20261214.md` | — | corrections PC-08 → PC-19 |
| Code : 25 fichiers `lib/` + `android/` + `test/` | — | **vérification par grep/sed, jamais par citation** |

---

## §1 — CONSTATS DE DATATION (avant tout statut)

`[MESURÉ]` Le registre `audit/RAPPORT_BLOC3.md` décrit l'état au **25/11/2026 06h22** et a été
versionné le 25/11 à 19h15. Il est donc **périmé** sur au moins 5 lignes, dont deux
**découvertes par la vérification du code courant** dans ce LOT :

| Anomalie | Registre d'audit (§6.3) | **État mesuré du code au 26/12/2026** | Preuve |
|---|---|---|---|
| **BL3-A42** | « À RÉALISER » | **terminé : correction présente** | `lib/services/backup_service.dart` l.1330-1356 : `bool ecrite; switch(type){…}; if (ecrite) nbRestaurees++; else { refus?.add(key); … }` + seconde boucle l.1358-1412 `if (await prefs.setX(key, raw)) nbRestaurees++ else refus?.add(key)`. Test : `test/mandat2312_tg68_refus_restauration_json_test.dart` |
| **BL3-A26** | « TERMINÉ TECHNIQUEMENT » | confirmé terminé techniquement | `§17` + convergence 1 452/1 452 |
| **BL3-A30** | « À RÉALISER — `PmuProvider` charge un 2ᵉ programme » | **à re-qualifier** : 0 occurrence de `chargerProgramme`/`ZoneTurfService.` dans `lib/providers/pmu_provider.dart` | `grep` — `[MESURÉ]` |
| **BL3-A11 / A32 / A34** | « TERMINÉ TECHNIQUEMENT » | confirmé ; **reste la validation Android** | R21 `ae7d7eb`, `f787df1`, `66cef8c`, `aecbfca` |
| **BL3-A49** | « À RÉALISER — 3 `.bak` présents » | confirmé : les 3 fichiers existent encore | `ls android/app/build.gradle.kts.bak`, `AndroidManifest.xml.bak`, `RacePredictorWidget.kt.bak` |

`[DÉMONTRÉ]` Une anomalie n'est **jamais** déclarée ouverte parce qu'un ancien rapport l'indique,
ni fermée parce qu'un ancien rapport l'indique : le tableau ci-dessus l'illustre dans les deux sens.

---

## §2 — LES 10 LOTS ET LEUR PÉRIMÈTRE (définitif, aucun sous-lot)

| LOT | Intitulé | Périmètre |
|---|---|---|
| **1** | État réel et exhaustif des obligations du BLOC 3 | ce document |
| **2** | Identités, dates et acquisition des données | F1, F9, F6/F2 résiduels, statuts PMU, HTTP 420 |
| **3** | Profil, écrans et navigation | accueil, Profil (A07→A18), navigation, barème affiché |
| **4** | Notifications et Android natif | `AlertConfig`, canaux, préfixe, file native, manifeste |
| **5** | Sauvegardes, persistance et stabilité | intégrité, reset, A3, SQLite V5, journal de reprise, historique |
| **6** | Performances, sécurité et nettoyage technique | ProGuard/R8, `.bak`, erreurs silencieuses, caches |
| **7** | Affichage adaptatif global | chantier 57, volet « affichage » |
| **8** | Zoom tactile global | chantier 57, volet « zoom » |
| **9** | Widget Android et compatibilité universelle | chantier 64 (15 obligations) + A28 + une seule APK |
| **10** | Validation globale et clôture du BLOC 3 | audit total (#58), mesures Android réelles, clôture |

**Aucun LOT supplémentaire n'est créé. Aucun LOT n'est subdivisé.**

---

## §3 — REGISTRE UNIFIÉ DES OBLIGATIONS (90 obligations, comptage unique)

Chaque obligation possède **un identifiant unique**, **un statut unique** (parmi les 6 autorisés)
et **un LOT unique**. Aucune obligation n'est comptée deux fois.

Statuts : **TV** = TERMINÉ ET VALIDÉ · **VPR** = VALIDATION PHYSIQUE RESTANTE ·
**PR** = PARTIELLEMENT RÉALISÉ · **AR** = À RÉALISER ·
**NA** = NON APPLICABLE (justification obligatoire) · **DÉC** = EN ATTENTE D'UNE DÉCISION UTILISATEUR.

### 3.1 — Les 49 anomalies BL3 distinctes (A20 fusionné dans A19, non compté)

| ID | Intitulé court | État mesuré du code (26/12/2026) | Fichiers / consommateurs | Travail restant | Lot | Statut |
|---|---|---|---|---|---|---|
| A01 | Incohérences accueil (recommandation vs affichage) | divergence toujours possible | `races_screen.dart` | convergence affichage | 3 | AR |
| A02 | Barème d'accueil divergent du moteur | `_determinerConseil` délégué (A26) ; reste l'affichage accueil | accueil | convergence | 3 | AR |
| A03 | Compteur d'accueil non raccordé | non raccordé | accueil | raccordement donnée réelle | 3 | AR |
| A04 | État vide non distingué de l'erreur réseau | non distingué | accueil | distinction état vide / erreur | 3 | AR |
| **A05** | Clé de course sans date (F1, site 1-2-3) | `'R${tc.numReunion}C${tc.numCourse}'` l.1806/1808 `profile_profil_tab.dart` ; l.1483/1865 `mes_paris_screen.dart` | 3 sites `lib/` | ajouter la date **sans réécrire les clés persistées** | 2 | AR |
| A06 | Rafraîchissement accueil sans retour d'état | absent | accueil | retour d'état | 3 | AR |
| A07 | Paramètre Profil sans effet (F4) | non relié | `profile_*` | raccordement | 3 | AR |
| A08 | Paramètre Profil sans effet | non relié | `profile_*` | raccordement | 3 | AR |
| A09 | Paramètre Profil sans effet | non relié | `profile_*` | raccordement | 3 | AR |
| A10 | Paramètre Profil sans effet | non relié | `profile_*` | raccordement | 3 | AR |
| **A11** | Mode Sommeil : contrôle inerte | corrigé R21 (`ae7d7eb`, `f787df1`) — cache RAM + plage + cohérence Kotlin | `mode_sommeil.dart`, Kotlin | **validation Android réelle** | 3 | **VPR** |
| A12 | Paramètre Profil sans effet | non relié | `profile_*` | raccordement | 3 | AR |
| A13 | Paramètre Profil sans effet | non relié | `profile_*` | raccordement | 3 | AR |
| A14 | Paramètre Profil sans effet | non relié | `profile_*` | raccordement | 3 | AR |
| A15 | Paramètre Profil sans effet | non relié | `profile_*` | raccordement | 3 | AR |
| A16 | Paramètre Profil sans effet | non relié | `profile_*` | raccordement | 3 | AR |
| A17 | Paramètre Profil sans effet | non relié | `profile_*` | raccordement | 3 | AR |
| A18 | Paramètre Profil sans effet | non relié | `profile_*` | raccordement | 3 | AR |
| A19 | Deux instances de `ProgrammeScreen` | `const ProgrammeScreen()` `main.dart:1212` **et** `Navigator.push(... ProgrammeScreen())` `home_screen.dart:2691` | 2 sites | instance unique | 3 | AR |
| A21 | Panne réseau présentée comme « aucune course » | `_error` géré dans `programme_screen.dart:334` mais message vide/erreur confondus | `programme_screen.dart:399` | distinction panne / vide | 2 | AR |
| **A22** | Ancre produite ≠ attendue (critère R) | **corrigé** `643af65` — ancre `'R{nR}C{nC}'` | `zone_turf_service.dart:638`, `ia_pronostic_engine.dart:1075` | **aucun — ne pas retoucher** | 2 | **TV** |
| A23 | Terrain figé « Pelouse » | raccordé `1ec25ac` (`pisteReelle = _pisteDepuisJsonPmu(c)`) ; mesure 28/11 : **0/452** partants ≠ 50 | `zone_turf_service.dart:562,1737+` | exploitation effective suspendue à **P5** (reportée chantier 56) | 2 | PR |
| A24 | Catégorie vide : modulation Handicap inopérante | raccordé + modulation prouvée en test ; **prouvée sur corpus réel : non** | `zone_turf_service.dart:563,645,681` | validation sur corpus PMU réel (chantier 58) | 2 | PR |
| A25 | Pronostic ZT jamais alimenté : 3 affichages morts | 3 affichages sans source | écrans concernés | alimentation ou retrait | 3 | AR |
| **A26** | Sept barèmes concurrents | **terminé techniquement** (§17) : barème parallèle supprimé, décision transportée, **1 452/1 452** | `recommandation_pari_service.dart:195` | **validation Android** | 3 | **VPR** |
| **A27** | `BestBetEngine` jamais exécuté | **terminé par suppression** `7bccc29` (−1 681 l.) | 0 occurrence `lib/` | **aucun — ne pas réintroduire** | 6 | **TV** |
| A28 | `updateFromOpportunities` = stub qui journalise | `widget_service.dart:255-265` stub legacy | `widget_service.dart` | remplacement par la source commune (C64-09/12) | 9 | AR |
| **A29** | « Analyser » applique le verdict sans date (F1, site 4-5) | `alert_service.dart:3926,3968` `'R${tc.numReunion}C${tc.numCourse}'` | 2 sites | ajouter la date | 2 | AR |
| A30 | `PmuProvider` charge un 2ᵉ programme | **0** occurrence `chargerProgramme`/`ZoneTurfService.` dans `pmu_provider.dart` ⇒ **à re-qualifier par exécution** | `pmu_provider.dart` | re-mesure ciblée avant action | 2 | AR |
| **A31** | 17 champs d'`AlertConfig` ignorés en arrière-plan | **18** champs `final` dans `AlertConfig` (`alert_service.dart:326-420`) ; Worker ne lit que `scopeToutes`/`scopeFavoris`/`scopeSuivies` (`HippiqueWorker.kt:930-937`) ; seule la **traçabilité** 8 états a été ajoutée (`a536d78`) | Worker + `alert_service.dart` | faire lire les champs en arrière-plan | 4 | PR |
| **A32** | 6 canaux violent le préfixe `flutter.` | **corrigé** `66cef8c` (`PrefsFlutter.kt`), migration `15730fa`, 9/9 | Kotlin | **validation Android** | 4 | **VPR** |
| A33 | Vibration non désactivable, figée | preuves Kotlin produites ; `enableVibration(true/false)` en dur `HippiqueWorker.kt:1060-1116` | Kotlin | **bloqué par BT-0 (décision 28 canaux)** | 4 | PR |
| **A34** | Triples notifications Dart + Kotlin | **corrigé** `aecbfca`/`a084dc8` — propriétaire natif unique | file native | **validation Android** | 4 | **VPR** |
| A35 | Deep-link par sous-chaîne sans date (F1, site 6) | non daté | `MainActivity.kt:108/120` | datation — **dépend de A05** | 2 | AR |
| A36 | Gains tardifs sans worker natif | **0** occurrence `gainsTardifs` dans Kotlin | Kotlin + `chaine_financiere_officielle.dart:1659/1849` | worker natif (B1-T12 reste protégé) | 4 | AR |
| A37 | `_equidiaCache` sans purge ni `dispose()` | `pmu_provider.dart:115/139` | `pmu_provider.dart` | purge + `dispose()` | 2 | AR |
| A38 | Commentaire contredisant 4 `.ignore()` | `8ce5754` a tracé le dernier `catch` muet | `zone_turf_service.dart` | les 4 `.ignore()` restants | 6 | PR |
| A39 | Diagnostic `DateTime(2026,5,21)` en production | `ia_memory_service.dart:1264`, `quasi_gros_paris_service.dart:468/521/573`, `main.dart:319` | 5 sites | retrait de la sentinelle de diagnostic | 2 | AR |
| A40 | Import sans somme de contrôle ; `backupVer` jamais comparé | `backupVer` lu l.3149 **jamais comparé** ; **0** `checksum`/`sha256` | `backup_service.dart` | somme de contrôle + comparaison de version | 5 | PR |
| A41 | 3 groupes absents d'`ImportResult` | périmètre complété, `ImportResult` non modifié | `backup_service.dart` | compléter `ImportResult` | 5 | PR |
| **A42** | 5 booléens de setters ignorés | **corrigé dans le code courant** (l.1330-1356 + 1358-1412) + test `mandat2312_tg68_refus_restauration_json_test.dart` | `backup_service.dart` | **aucun** | 5 | **TV** |
| A43 | `reinitialiserComplet` sans appelant | **226** occurrences `test/`, **0** appelant `lib/screens/` ou `lib/widgets/` (`backup_service.dart:3907`) | `backup_service.dart` | décider l'exposition (dépend de A40/A41) | 5 | AR |
| A44 | `clearAllPredictions` hors barrière | `pmu_provider.dart:2519`, booléen ignoré | `pmu_provider.dart` | barrière + booléen traité | 5 | AR |
| A45 | 3 formats de date, conversion non centralisée | non centralisée | — | **dépend de A05/A29** | 2 | AR |
| A46 | Widget : seul horodatage sans `.toLocal()` | `widget_service.dart:397` `DateTime.fromMillisecondsSinceEpoch(ms)` | `widget_service.dart` | `.toLocal()` | 2 | AR |
| A47 | Sentinelle 2000 vs purge 90 j | `zt_models.dart:1859/1861` `DateTime(2000,1,1,h,m)` | `zt_models.dart` | supprimer la contradiction | 2 | AR |
| A48 | Aucune config R8/ProGuard | `build.gradle.kts:18` `compileSdk=36` ; **0** `minifyEnabled`/`proguard` | Gradle | config R8 **sans toucher `abiFilters`/`splits`** (une seule APK) | 6 | AR |
| A49 | 3 fichiers `.bak` versionnés | les 3 existent encore | `android/` | retrait du versionnement | 6 | AR |
| A50 | `USE_EXACT_ALARM` sans usage démontré | déclaré `AndroidManifest.xml:23-25` ; **0** `setExact`/`AlarmManager` en Kotlin | manifeste | usage réel ou retrait | 4 | AR |

**Sous-total 3.1 : 49 obligations** — TV **3** (A22, A27, A42) · VPR **4** (A11, A26, A32, A34) ·
PR **7** (A23, A24, A31, A33, A38, A40, A41) · AR **35** · NA **0** · DÉC **0**.

### 3.2 — Les 11 points hors blocs (§9 de la feuille de route)

| ID | Point | État mesuré | Travail restant | Lot | Statut |
|---|---|---|---|---|---|
| H-01 | `_mettreAJourCalibration` idempotence | appelé `ia_memory_service.dart:4078`, aucune instrumentation | instrumenter l'idempotence | 5 | AR |
| H-02 | Lecteurs `cote_mouvements_live_v1` | clé écrite `cote_tracker_service.dart:641`, sauvegardée, préservée ; **aucun lecteur Kotlin identifié** | identifier le consommateur | 2 | PR |
| H-03 | `verifierCotesChute` | **supprimée** (D2) ; 4 commentaires seulement | **aucun — ne jamais réintroduire** | 4 | **TV** |
| H-04 | D7 `_doRefresh` `if (_loading) return` | `data_refresh_service.dart:764` toujours présent ; **0** file d'attente | file d'attente | 2 | AR |
| H-05 | D16 deux `generationCache` | 1 unique dans `alert_service.dart:727` ; `_generationGainManuel` distinct `pmu_provider.dart:711` (8 usages) | compteur global | 5 | PR |
| H-06 | D14 A→B→A perdu | `ia_archive_service.dart:245/254` ; `kVersionSchema = 4` (V5 non intégré) | **bloqué par BT-6** | 5 | AR |
| H-07 | `utilisableAvantCourse` | **corrigé** `3f4c1e2` (antérieur à R21) | **aucun** | 5 | **TV** |
| H-08 | `_evictionsNonArchivees`/`_moisARepersister` mémoire seule | `ia_archive_service.dart:245/254/526/528`, aucune persistance | persister | 5 | AR |
| H-09 | D8 `take(200)` garde les plus anciens | `alert_service.dart:1126` inchangé | **décision utilisateur** | 4 | **DÉC** |
| H-10 | Purge 90 j jamais exécutée | `ia_memory_service.dart:183` `_maxPronosticsAge = 90`, `politiques_conservation.dart:173` | **décision utilisateur** (D8) | 5 | **DÉC** |
| H-11 | `_resetEnCours` bloqué à `true` | **corrigé** : `alert_service.dart:4541-4542` `} finally { _resetEnCours = false; }` | **aucun** | 4 | **TV** |

**Sous-total 3.2 : 11 obligations** — TV **3** (H-03, H-07, H-11) · PR **2** (H-02, H-05) ·
AR **4** (H-01, H-04, H-06, H-08) · DÉC **2** (H-09, H-10).

### 3.3 — Les 9 blocs techniques du §8 non déjà couverts par une anomalie ou un point

| ID | Bloc technique | État mesuré | Travail restant | Lot | Statut |
|---|---|---|---|---|---|
| **BT-0** | 28 canaux Android (BLOC 0) | preuves Kotlin produites (`CanauxQuatreConfigurations.kt` 450 l.) ; **aucune décision** | décision puis implémentation | 4 | **DÉC** |
| **BT-2** | D18 préservation des poids (BLOC 2) | journal `ia_poids_fautif_v1` opérationnel, `reload()` inventé retiré (`dbadada`) ; **réserve L-08** (règle « premier témoin conservé » supprimée sans validation) | **validation Android** + trancher L-08 | 10 | **VPR** |
| **BT-3** | Rechargements des 5 services (BLOC 3) | `6e58acd`, `f092ddd`, `f787df1`, `d2f3eba` ; **liste des 5 d'origine non reconstituable (L-02)** | couverture complète non démontrable | 5 | PR |
| **BT-4bis** | Statuts de réunion PMU (BLOC 4bis) | 11 courses non définitives / 316 ; statuts de **réunion jamais lus** (`PmuReunion.fromJson:75-89`) | lecture des statuts de réunion | 2 | PR |
| **BT-5** | A3 propriétaire unique des écritures (BLOC 5) | 44 opérations inventoriées, défaut transactionnel corrigé (`ec52120`), contexte Zone ; **propriétaire unique non implémenté** | architecture A3 (validée dans son principe) | 5 | AR |
| **BT-6** | Migration SQLite V5 (BLOC 6) | expérimenté 59/59, **non intégré** — `kVersionSchema = 4` | intégration complète | 5 | AR |
| **BT-7** | Journal de reprise d'apprentissage (BLOC 7) | non implémenté ; le journal `ia_poids_fautif_v1` est de **préservation**, pas de reprise | implémentation (schéma validé) | 5 | AR |
| **BT-8** | Mesures Android réelles (BLOC 8) | harnais JVM 73 assertions ; **aucun appareil** | tout ce qui exige l'appareil | 10 | **VPR** |
| **BT-9** | Acquisition PMU / HTTP 420 (BLOC 9) | serveur renvoie 420 ; **contournement interdit par D9** | **aucun travail code possible** | 2 | **NA** |

**Justification NA de BT-9 (obligatoire)** : le blocage est **externe** (restriction serveur PMU)
et la seule voie technique — le contournement — est **explicitement interdite par la décision
utilisateur D9**. Aucune correction de code ne peut clore cette obligation ; elle se clôt par un
changement externe ou une décision utilisateur sur une autre voie légitime.

**Sous-total 3.3 : 9 obligations** — VPR **2** (BT-2, BT-8) · PR **2** (BT-3, BT-4bis) ·
AR **3** (BT-5, BT-6, BT-7) · DÉC **1** (BT-0) · NA **1** (BT-9).

### 3.4 — Chantier 64 — widget Android natif (15 obligations, §30.3)

Chantier **inscrit** au §30.3 ; **dépend de #58 et #57** ; validation Android **obligatoire**.
Infrastructure mesurée : provider `.RacePredictorWidget` exporté (`AndroidManifest.xml:66-77`),
`race_predictor_widget_info.xml` (minWidth 180dp, minHeight 110dp, minResize 140/90dp,
targetCell 2×2, `updatePeriodMillis` 1800000, resizeMode horizontal|vertical),
`race_predictor_widget.xml`, `strings.xml:4`, `RacePredictorWidget.kt` (162 l., prefs
`RacePredictorWidgetData`, `updateWidgetData`), canal
`com.racepredictor.predict/widget` (`widget_service.dart:35`, `MainActivity.kt:129`).

| ID | Obligation (§30.3) | État mesuré | Lot | Statut |
|---|---|---|---|---|
| C64-01 | Diagnostiquer la cause réelle de l'échec d'ajout | **non établie** ; défaut constaté sur appareil par l'utilisateur | 9 | AR |
| C64-02 | Réparer l'initialisation (`AppWidgetProvider`) | receiver déclaré, mais échec d'ajout non expliqué | 9 | AR |
| C64-03 | Réparer l'affichage (`RemoteViews`) | layout présent, rendu non prouvé | 9 | AR |
| C64-04 | Réparer interactions et ouverture de l'application | aucune action au clic (constat utilisateur) | 9 | AR |
| C64-05 | Actualisation automatique (période, déclencheurs, arrière-plan) | `updatePeriodMillis` déclaré ; chaîne non démontrée | 9 | AR |
| C64-06 | Communications Flutter/Android (`MethodChannel`, intégrité) | canal + `invokeMethod('updateWidget', data)` opérationnels (`widget_service.dart:281`) | 9 | PR |
| C64-07 | Persistance et intégrité des données transmises | 15 clés `widget_*` dans `RacePredictorWidgetData` | 9 | PR |
| C64-08 | Gestion des redémarrages appareil/application | absent | 9 | AR |
| C64-09 | Intégration des **deux** pronostics (IA initiale **et** IA + PMU) | `updateFromOpportunities` = stub (A28) ; top1/2/3 par `composite` seul (`widget_service.dart:143-193`) | 9 | AR |
| C64-10 | Intégration des auras jaunes et rouges | absent | 9 | AR |
| C64-11 | Respect du verrouillage T−10 | absent | 9 | AR |
| C64-12 | Réutilisation de `projection_pronostics_pmu.dart` — **aucune seconde projection** | source **existante**, **non utilisée** par le widget | 9 | AR |
| C64-13 | Adaptation aux dimensions disponibles et redimensionnement | `minResize` + `resizeMode` déclarés | 9 | PR |
| C64-14 | Compatibilité smartphones et tablettes Android, **toutes marques** | non vérifiée ; une seule APK exigée | 9 | AR |
| C64-15 | Vérifications sur appareils réels | impossible sans appareil | 9 | **VPR** |

**Sous-total 3.4 : 15 obligations** — PR **3** (06, 07, 13) · AR **11** · VPR **1** (15).

### 3.5 — Chantier 57, chantier 58, étude §24.11, clôture

| ID | Obligation | État mesuré du code (26/12/2026) | Lot | Statut |
|---|---|---|---|---|
| **C57-01** | Affichage adaptatif global (portrait/paysage, une APK) | `OrientationBuilder` : **0** occurrence `lib/` ; `LayoutBuilder`/`textScaler` : **7** occurrences (`ia_calendrier_tab.dart:731,1149`, `ia_speech_widget.dart:64`, `main.dart:1603`) ; `SystemChrome`/`setPreferredOrientations` : **0** ; `AndroidManifest.xml:43` déclare déjà `configChanges` orientation/screenSize/smallestScreenSize/fontScale/screenLayout/density/uiMode | 7 | AR |
| **C57-02** | Zoom tactile global (pincer, déplacer, retour simple) | `InteractiveViewer` : **0** occurrence ; `Transform.scale` isolé `home_screen.dart:3236` ; `Matrix4` `photo_crop_screen.dart:120` | 8 | AR |
| **ET-01** | Optimisation des sauvegardes JSON (§24.11) | 4 formats à comparer ; mesures déjà consignées : blob `ia_pronostics_v2_gz` 196 086 o pour 600 pronostics, JSON décompressé 689 790 o, gzip 147 062 o ⇒ ratio **4,69:1**, surcoût base64 **×1,333**, sérialisation compacte **−8,2 % à −11,0 %** | 5 | PR |
| **C58** | Audit TOTAL de l'application (chantier 58) | non engagé | 10 | AR |
| **L10-01** | Validation globale et clôture du BLOC 3 | non engagée | 10 | AR |
| **L1-01** | Établir l'état réel et exhaustif du BLOC 3 (ce document) | **livré par ce LOT 1** | 1 | **TV** |

**Principe impératif rappelé pour ET-01** (§24.11) : « **si le gain est négligeable, CONSERVER LE
SYSTÈME EXISTANT** » ; **aucune réduction de l'historique DANS L'APPLICATION n'est autorisée**.

---

## §4 — LES 9 FAMILLES TRANSVERSALES F1–F9 (rattachement, sans comptage)

Les familles sont des **causes**, pas des obligations : les compter une seconde fois créerait un
double comptage. Elles servent de clé de lecture.

| Famille | Défaut | Anomalies rattachées | LOTS |
|---|---|---|---|
| **F1** | Clé de course sans date (7 sites) | A05 (3 sites), A29 (2 sites), A35 (1), A37 (1) | **2** (+ 6 pour A37) |
| **F2** | Critère IA neutralisé | A22 (**TV**), A23 (**PR**), A24 (**PR**) | 2 |
| **F3** | 7 barèmes concurrents | A26 (**VPR**), A27 (**TV**, supprimé) | 3 · 6 |
| **F4** | Paramètre UI sans effet (12 constats) | A07→A18 — A11 **VPR**, 11 restants **AR** | 3 |
| **F5** | Préfixe `flutter.` ignoré (6 canaux) | A32 (**VPR**) | 4 |
| **F6** | Double moteur de notification | A31 (**PR**), A34 (**VPR**) | 4 |
| **F7** | Validation d'entrée absente | A40 (**PR**), A41 (**PR**), A42 (**TV**) | 5 |
| **F8** | Fonction sans appelant | A28 (**AR**), A43 (**AR**) | 9 · 5 |
| **F9** | Conversion temporelle non centralisée | A45, A46, A47 (**AR**) | 2 |

---

## §5 — CHANTIERS 43 → 55 : TABLE DE CORRESPONDANCE (sans comptage propre)

Les chantiers 43→55 sont des **regroupements** d'obligations déjà comptées au §3. Aucun n'est
compté séparément, pour éviter tout double comptage.

| Chantier | Contenu | Obligations | LOTS |
|---|---|---|---|
| 43 | Datation (F1) | A05, A29, A35, A37 | 2 |
| 44 | Paramètres Profil sans effet | A07→A18 | 3 |
| 45 | Intégrité sauvegarde | A40, A41, A42, A44 | 5 |
| 46 | A31 (17 champs `AlertConfig`) | A31 | 4 |
| 47 | A21, A36, A38, A39, A48, A49, A50 | A21 (**2**) · A36, A50 (**4**) · A38, A48, A49 (**6**) · A39 (**2**) | 2 · 4 · 6 |
| 48 | Rechargements des 5 services | BT-3 | 5 |
| 49 | Statuts de réunion PMU | BT-4bis | 2 |
| 50 | BLOC 5 — A3 propriétaire unique | BT-5 | 5 |
| 51 | BLOC 7 — journal de reprise | BT-7 | 5 |
| 52 | §9 pts 1, 4, 8 | H-01 (**5**), H-04 (**2**), H-08 (**5**) | 5 · 2 |
| 53 | §9 pts 2, 5 | H-02 (**2**), H-05 (**5**) | 2 · 5 |
| 54 | BLOC 9 — HTTP 420 | BT-9 (**NA**) | 2 |
| 55 | M7-a non-déterminisme | **non compté dans l'inventaire** (statut « NON DOCUMENTÉ » depuis l'origine : aucune obligation validée documentée) — porté comme **décision D-F** (§10) | 2 |
| 57 | Affichage adaptatif + zoom | C57-01 (**7**), C57-02 (**8**) | 7 · 8 |
| 64 | Widget Android natif (15 obligations) | C64-01→15 | 9 |
| 58 | Audit TOTAL | C58 | 10 |

> **Chantiers 59, 60, 61** (tests 10 jours, agent IA indépendant, compte utilisateur et
> synchronisation) : **hors périmètre du BLOC 3** — ils dépendent de #58 et ne sont **pas**
> recensés comme obligations du BLOC 3. Le mandat interdit explicitement de les commencer.
> **Chantiers 34→42** : décisions utilisateur de BLOC 2 et chantiers BLOC 1/BLOC 2, **hors BLOC 3**.

---

## §6 — COMPTEURS EXACTS

### 6.1 — Par statut (90 obligations)

| Statut | Nombre | Part |
|---|---|---|
| **TERMINÉ ET VALIDÉ** | **7** | 7,8 % |
| **VALIDATION PHYSIQUE RESTANTE** | **7** | 7,8 % |
| **PARTIELLEMENT RÉALISÉ** | **15** | 16,7 % |
| **À RÉALISER** | **57** | 63,3 % |
| **EN ATTENTE D'UNE DÉCISION UTILISATEUR** | **3** | 3,3 % |
| **NON APPLICABLE** | **1** | 1,1 % |
| **TOTAL** | **90** | 100 % |

### 6.2 — Par LOT

| LOT | Intitulé | TV | VPR | PR | AR | DÉC | NA | **Total** |
|---|---|---|---|---|---|---|---|---|
| **1** | État réel des obligations | 1 | 0 | 0 | 0 | 0 | 0 | **1** |
| **2** | Identités, dates, acquisition | 1 | 0 | 4 | 11 | 0 | 1 | **17** |
| **3** | Profil, écrans, navigation | 0 | 2 | 0 | 18 | 0 | 0 | **20** |
| **4** | Notifications, Android natif | 2 | 2 | 2 | 2 | 2 | 0 | **10** |
| **5** | Sauvegardes, persistance | 2 | 0 | 5 | 8 | 1 | 0 | **16** |
| **6** | Perf., sécurité, nettoyage | 1 | 0 | 1 | 2 | 0 | 0 | **4** |
| **7** | Affichage adaptatif global | 0 | 0 | 0 | 1 | 0 | 0 | **1** |
| **8** | Zoom tactile global | 0 | 0 | 0 | 1 | 0 | 0 | **1** |
| **9** | Widget Android, compatibilité | 0 | 1 | 3 | 12 | 0 | 0 | **16** |
| **10** | Validation globale, clôture | 0 | 2 | 0 | 2 | 0 | 0 | **4** |
| **TOTAL** | | **7** | **7** | **15** | **57** | **3** | **1** | **90** |

**Vérification arithmétique** `[DÉRIVÉ]` :
- Par statut : 7 + 7 + 15 + 57 + 3 + 1 = **90** ✓
- Par LOT : 1 + 17 + 20 + 10 + 16 + 4 + 1 + 1 + 16 + 4 = **90** ✓
- Colonnes : TV 1+1+2+2+1 = 7 ✓ · VPR 2+2+1+2 = 7 ✓ · PR 4+2+5+1+3 = 15 ✓ ·
  AR 11+18+2+8+2+1+1+12+2 = 57 ✓ · DÉC 2+1 = 3 ✓ · NA 1 ✓

### 6.3 — Par provenance

| Provenance | Total | TV | VPR | PR | AR | DÉC | NA |
|---|---|---|---|---|---|---|---|
| 49 anomalies BL3 | 49 | 3 | 4 | 7 | 35 | 0 | 0 |
| 11 points hors blocs | 11 | 3 | 0 | 2 | 4 | 2 | 0 |
| 9 blocs techniques | 9 | 0 | 2 | 2 | 3 | 1 | 1 |
| 15 obligations chantier 64 | 15 | 0 | 1 | 3 | 11 | 0 | 0 |
| Chantier 57 (2) + §24.11 (1) + #58 (1) + clôture (1) + LOT 1 (1) | 6 | 1 | 0 | 1 | 4 | 0 | 0 |
| **TOTAL** | **90** | **7** | **7** | **15** | **57** | **3** | **1** |

---

## §7 — TRAVAUX PRÉCISÉMENT RESTANTS, PAR LOT

**LOT 2 (17 obligations — 11 AR, 4 PR, 1 TV, 1 NA)** — datation et acquisition.
1. Ajouter la **date** aux 7 sites de clé de course F1 **sans réécrire les clés persistées** :
   `profile_profil_tab.dart:1806/1808`, `mes_paris_screen.dart:1483/1865`,
   `alert_service.dart:3926/3968` (A05, A29), deep-link `MainActivity.kt:108/120` (A35).
2. Re-mesurer A30 par exécution avant toute action (2ᵉ programme introuvable par grep).
3. Centraliser la conversion temporelle (A45, A46 `.toLocal()` `widget_service.dart:397`, A47).
4. Retirer les 5 sentinelles `DateTime(2026,5,21)` de production (A39).
5. Distinguer panne réseau et « aucune course » (A21), `programme_screen.dart:399`.
6. Purger et `dispose()` `_equidiaCache` (A37, `pmu_provider.dart:115/139`).
7. File d'attente de rafraîchissement D7 (`data_refresh_service.dart:764`, H-04).
8. Lire les statuts de **réunion** PMU (BT-4bis, `PmuReunion.fromJson:75-89`).
9. Identifier le lecteur de `cote_mouvements_live_v1` (H-02).
10. **A23/A24** : lever la réserve P5 et valider sur **corpus PMU réel** (chantier 58).
11. **A22** : ne **rien** toucher (TV).

**LOT 3 (20 obligations — 18 AR, 2 VPR)** — Profil, écrans, navigation.
1. Raccorder les **11** paramètres Profil encore sans effet (A07→A18 — A11 déjà fait).
2. Supprimer la seconde instance de `ProgrammeScreen` (A19 : `main.dart:1212` + `home_screen.dart:2691`).
3. Converger les affichages d'accueil (A01, A02), raccorder le compteur (A03), distinguer état
   vide / erreur (A04), retour d'état du rafraîchissement (A06).
4. Alimenter ou retirer les **3 affichages morts** de pronostic ZT (A25).
5. **A11 et A26** : validation **Android** uniquement.

**LOT 4 (10 obligations — 2 AR, 2 PR, 2 VPR, 2 TV, 2 DÉC)** — Notifications et Android natif.
1. Faire lire en arrière-plan les **18** champs d'`AlertConfig` (A31) — `HippiqueWorker.kt:930-937`.
2. Worker natif des **gains tardifs** (A36) — `gainsTardifs` : 0 occurrence Kotlin.
3. `USE_EXACT_ALARM` : usage réel ou retrait (A50).
4. **A33** + **BT-0** : attendre la **décision utilisateur** sur les canaux (28) et la vibration.
5. **H-09** : attendre la décision sur `take(200)` (`alert_service.dart:1126`).
6. **A32, A34** : validation Android uniquement. **H-03, H-11 : clos, ne pas rouvrir.**

**LOT 5 (16 obligations — 8 AR, 5 PR, 2 TV, 1 DÉC)** — Sauvegardes, persistance, stabilité.
1. Somme de contrôle + comparaison de `backupVer` (A40), compléter `ImportResult` (A41).
2. Décider et réaliser l'exposition de `reinitialiserComplet` (A43 — 0 appelant en `lib/`).
3. `clearAllPredictions` sous barrière, booléen traité (A44).
4. **BT-5** propriétaire unique des écritures → **BT-6** intégration SQLite V5 →
   **BT-7** journal de reprise (chaîne ordonnée, H-06 en dépend).
5. Persister `_evictionsNonArchivees`/`_moisARepersister` (H-08).
6. Instrumenter l'idempotence de `_mettreAJourCalibration` (H-01).
7. Compteur global de génération (H-05) · couverture des **5 services** (BT-3, limite L-02).
8. **ET-01** : conclure l'étude des 4 formats JSON et appliquer le principe « gain négligeable ⇒
   conserver l'existant ».
9. **H-10** : attendre la décision d'exécuter la purge 90 j. **A42, H-07 : clos.**

**LOT 6 (4 obligations — 2 AR, 1 PR, 1 TV)** — Perf., sécurité, nettoyage.
1. Config R8/ProGuard (A48) **sans** `abiFilters`/`splits` : une seule APK.
2. Retirer du versionnement les 3 `.bak` (A49) — sans les supprimer du disque avant décision.
3. Traiter les 4 `.ignore()` restants (A38). **A27 : clos, ne pas réintroduire.**

**LOT 7 (1 obligation)** — Affichage adaptatif global : rendre l'application adaptative
portrait/paysage, une seule APK (0 `OrientationBuilder`, 0 `SystemChrome` aujourd'hui).

**LOT 8 (1 obligation)** — Zoom tactile global : pincer, déplacer, retour simple
(0 `InteractiveViewer` aujourd'hui).

**LOT 9 (16 obligations — 12 AR, 3 PR, 1 VPR)** — Widget Android et compatibilité universelle.
1. Les **15 obligations** du chantier 64 (§3.4), dans l'ordre 01→15.
2. Investiguer l'échec d'ajout (C64-01) **avant** toute correction.
3. Réutiliser `projection_pronostics_pmu.dart` (C64-12), **aucune seconde projection**.
4. Supprimer le stub `updateFromOpportunities` (A28, `widget_service.dart:255-265`).

**LOT 10 (4 obligations — 2 AR, 2 VPR)** — Validation globale et clôture.
1. **BT-2** (D18) et **BT-8** (mesures Android réelles) : validations **physiques**.
2. **C58** audit TOTAL de l'application.
3. **L10-01** validation globale et clôture du BLOC 3.

---

## §8 — DÉPENDANCES RÉELLES ENTRE LOTS

```
LOT 2 (datation A05/A29) ──► A35, A45
LOT 2 (A30 re-mesuré) ─────► A05/A29 (source unique du programme)
LOT 4 (BT-0 décision) ─────► A33, BLOC 4, LOT 9 (C64-11 T−10 exige une horloge fiable)
LOT 5 (BT-5) ──► BT-6 (SQLite V5) ──► H-06 (D14)
LOT 5 (BT-5) ──► BT-7 (journal de reprise)
LOT 5 (A40/A41) ──► A43 (quelle réinitialisation exposer ?)
LOT 7 (adaptatif) ──► LOT 9 (C64-13/14 : dimensions et redimensionnement du widget)
LOT 8 (zoom) ──► LOT 9 (zoom du contenu du widget si affiché)
LOT 3 ──► LOT 10 ; LOT 6 ──► LOT 10 (audit total survole tout)
LOT 2..9 ──► LOT 10 (C58 puis L10-01)
```

**Dépendances déclarées, non modifiables par ce LOT** : `#64 dépend de #58 et #57` (§30.3) ;
`A5/A29 dépendent de A30` ; `A45/A46 dépendent de A05/A29` ; `A40/A41/A42 dépendent de A43`
(§6.3). Le LOT 1 **signale** ces liens sans changer aucun périmètre.

---

## §9 — VALIDATIONS PHYSIQUES NÉCESSAIRES (7 obligations VPR)

| Obligation | Ce qui doit être vérifié sur appareil | Bloc |
|---|---|---|
| A11 | Mode Sommeil : plage horaire, cache RAM, cohérence Kotlin | LOT 3 |
| A26 | Recommandation affichée = recommandation enregistrée | LOT 3 |
| A32 | Préfixe `flutter.` : 3 fonctionnalités d'arrière-plan réellement actives | LOT 4 |
| A34 | File native de notifications : pas de doublon, pas de perte | LOT 4 |
| C64-15 | Widget : ajout, affichage, clic, actualisation, redémarrage | LOT 9 |
| BT-2 | D18 : aucun poids perdu si `ia_poids_v3` illisible | LOT 10 |
| BT-8 | Manifeste fusionné, Worker, WorkManager, notification, canal, SQLite (WAL, `busy_timeout`) | LOT 10 |

`[NON MESURABLE]` dans cet environnement : **aucun appareil Android** n'est disponible. Ces 7
validations sont **structurellement hors de portée** du sandbox (limite L-05).

---

## §10 — DÉCISIONS UTILISATEUR INDISPENSABLES (3 bloquantes + 3 de cadrage)

| # | Décision | Bloque | Lot |
|---|---|---|---|
| **D-A** | **28 canaux Android** (BLOC 0) : nombre, contenu, vibration | A33 + BLOC 4 + une partie du LOT 9 | 4 |
| **D-B** | **D8 `take(200)`** : garder les 200 plus **récents** ? | `alert_service.dart:1126` | 4 |
| **D-C** | **Exécuter la purge 90 j** (D8) | `ia_memory_service.dart:183` | 5 |
| D-D | **L-08** : règle « premier témoin conservé » supprimée par `c5c9bb2` — la rétablir ? | BT-2 | 10 |
| D-E | **L-04** : retirer `android/build/reports/problems/problems-report.html` (artefact versionné) | LOT 6 | 6 |
| D-F | **Chantier 55 / M7-a** : implémenter le correctif du non-déterminisme ? | LOT 2 | 2 |
| D-G | **P5** : surface ≠ état de terrain — décision métier reportée au chantier 56 | A23 | 2 |

**Décisions déjà acquises et non rouvertes** : D1 (protection intelligence) · D2 (suppression des
notifications de cotes ; ne jamais réintroduire `verifierCotesChute`) · D3 (acquisition des cotes
conservée) · D4 (historiques conservés) · D5 (gains officiels tardifs) · D6 (persistance
Accepter/Refuser) · D7 (règles PMU) · D8 (purge 90 j : pronostics **sans résultat officiel**
seulement ; conservation illimitée avec résultat) · D9 (aucun contournement HTTP 420) ·
D10 (`main` uniquement) · D11 (environnement figé) · D12 (aucune décision métier automatique) ·
D13 (doublon réparable préféré à perte irréparable).

---

## §11 — PROTECTIONS VÉRIFIÉES PAR CE LOT 1

`[MESURÉ]` Ce LOT 1 est **documentaire**. Contrôle d'intégrité après rédaction :

| Contrôle | Attendu | Mesuré |
|---|---|---|
| `git diff 3d4f685 -- lib/ test/ android/ pubspec.yaml pubspec.lock` | **vide** | **vide** |
| Fichiers supprimés | **0** | **0** |
| APK compilée | **non** | **non** |
| Push GitHub | **aucun** | **aucun** |
| Formules IA, poids, seuils, TOP3, ELO, `kPurgeE1CActivee`, `_maxPronostics`, `_maxPronosticsAge` | inchangés | inchangés |
| Coroutines protégées : `analyseJourneeComplete()`, `MouvementCote.scoreIA`, composite 19 critères, sept seuils D4, fenêtres temporelles, `lib/screens/paris_detail_screen.dart` | intacts | intacts |
| Acquis BLOCS 1 et 2 | intacts | intacts |

---

## §12 — CLÔTURE DU LOT 1

`[DÉCLARÉ]` **LOT 1 clos.** 90 obligations recensées, qualifiées, réparties dans les 10 LOTS,
comptées. Aucun sous-lot créé. Aucune correction de production. Aucun APK. Aucun push.

**Le LOT 2 peut commencer directement**, sur la base du §7 « LOT 2 » ci-dessus : **17 obligations**
(11 À RÉALISER, 4 PARTIELLEMENT RÉALISÉ, 1 TERMINÉ ET VALIDÉ, 1 NON APPLICABLE), priorité
absolue **A05/A29 (P0)** et **A21 (P0)**.

**Ne pas commencer le LOT 2 avant validation utilisateur.**
