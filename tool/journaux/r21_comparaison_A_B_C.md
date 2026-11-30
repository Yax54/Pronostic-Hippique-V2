# R21 §3/§4/§11 — COMPARAISON A / B / C SUR LE CODE RÉEL

Ce document ne contient que des constats mesurés, chacun relié à sa preuve.
La colonne « statut » distingue explicitement **fait démontré**, **estimation**
et **hypothèse**. Aucune estimation n'est présentée comme une preuve.

---

## 0. Les trois contraintes qui bornent le problème

| # | Fait mesuré | Preuve |
|---|---|---|
| F1 | **Aucun moteur Dart ne tourne en arrière-plan** aujourd'hui. `HippiqueWorker` est une coroutine Kotlin ; le seul média Dart→Kotlin est la file `hippique_pending_notifs`, écrite **pendant** que l'app est ouverte. | `grep FlutterEngine\|DartExecutor\|callbackDispatcher` → uniquement `MainActivity.kt:20,122` ; `pubspec.yaml` sans `workmanager`/`flutter_background_service`/`android_alarm_manager` |
| F2 | **Kotlin ne lit aucune donnée de programme.** 6 clés lues en tout : `hippique_favorites_v1`, `hippique_pending_notifs`, `elo_ratings_v2`, `ia_prenom`, `ia_rapport_hebdo_v1`, `widget_ia_*`. Aucune `cache_reunions_*`. | `grep` exhaustif des `getString` de `HippiqueWorker.kt` |
| F3 | **Le cache programme ne contient que le jour courant.** Toute clé `cache_reunions_<date>` avec `date != dateActuelle` est supprimée. | `data_refresh_service.dart:543-546` (`if (dateKey.length == 8 && dateKey != dateActuelle) remove`) |
| F4 | **La déduplication vit dans une collection EN MÉMOIRE** (`_sentAlertIds`), sauvegardée de façon **différée**. | Test A-3 : l'identifiant est absent du stockage avant la boucle d'événements |
| F5 | **Deux mécanismes ELO produisent des identifiants incompatibles**, donc aucune déduplication croisée possible en l'état. | Test A-4 ; Kotlin `elo_progression_DATE_NOM` vs Dart `elo::NOM\|DISC::DATE::R1C1` |
| F6 | **Un moteur secondaire ne reçoit AUCUN plugin automatiquement.** Il faut appeler `GeneratedPluginRegistrant.registerWith(engine)`. | `FlutterEngine(Context)` n'appelle rien ; le registre contient `SqflitePlugin`, `SharedPreferencesPlugin`, `PathProviderPlugin` |
| F7 | **Le prototype C compile** avec les vraies API de Flutter 3.35.4, y compris l'enregistrement des plugins. | `K2JVMCompiler`, 0 erreur, avec `flutter.jar` + `android.jar` API 36 |
| F8 | **Le point d'entrée Dart du prototype est analytiquement valide.** | `flutter analyze lib/arriere_plan/` → `No issues found!` |

---

## 1. Solution A — Kotlin lit le cache Dart

**Principe.** `HippiqueWorker` lit `cache_reunions_YYYYMMDD` (écrit par Dart) et `surveillance_elo_v1`, applique les critères, émet.

### Ce qui est disponible dans le cache — mesuré dans `ZtCourse.toJson()` / `ZtReunion.toJson()`

| Donnée requise par §2 | Présente ? | Clé réelle |
|---|---|---|
| Identité complète de la course | **OUI** | `ZtReunion.code` (R1…), `ZtCourse.num`, `ZtCourse.dateStr`, `ZtReunion.date` |
| Liste des partants | **OUI** | `ZtCourse.partants[]` |
| Nom du cheval | **OUI** | `partants[].cheval` |
| Discipline | **OUI** | `ZtCourse.type` |
| Statut PMU / non-partants | **OUI** | `partants[].statut_pmu` |
| Heure de départ | **OUI** | `ZtCourse.heure` |
| Identité fournisseur du cheval | **NON** | `idFournisseur` **n'est pas** dans `ZtPartant.toJson()` |
| Actualité des données | **PARTIEL** | `cache_reunions_<date>_ts` (horodatage séparé) |

⚠️ **Fait mesuré et important** : `ZtPartant.toJson()` (`zt_models.dart:272-293`) contient `elo_r`, `elo_nb`, `elo_v` mais **pas** `idFournisseur`. L'identité fournisseur n'est donc pas dans le cache. La correspondance se ferait sur `nom + discipline` — la même limite que le chemin Dart, pas une nouvelle.

### Avantages

- **Aucune dépendance nouvelle** (pas de plugin, pas de Gradle).
- Réutilise un système de planification **déjà en place** (`WorkManager`, `ExistingPeriodicWorkPolicy.KEEP`).
- Aucune acquisition supplémentaire : les données sont déjà écrites par Dart.
- Pas de second moteur ⇒ **pas de risque de connexion SQLite concurrente**.
- Couvre les cas « app fermée » / « processus arrêté » que **ni A ni C ne peuvent couvrir sans le Worker**.

### Inconvénients démontrés

1. **Ne couvre pas « programme du jour absent ».** F3 : le cache ne contient que le jour courant. À minuit, app fermée, le cache de la veille est encore là jusqu'au prochain `_nettoyerAnciensCache` — donc Kotlin lirait le programme **d'hier**. Il faut donc un test de cohérence de date côté Kotlin, sinon on notifie sur des courses passées.
2. **Duplication de logique en Kotlin.** Les trois seuils et la normalisation de nom/discipline devraient être recopiés en Kotlin, ou lus depuis `surveillance_elo_v1`. La seconde option est préférable (une seule règle, dans `surveillance_elo_criteres.dart`) mais **crée une dépendance au FORMAT JSON** de `surveillance_elo_v1` (`{v, chevaux:[{cle,nom,disc,rating,var,nb,idf,entree,maj}]}`).
3. **Deux écritures de l'identifiant de notification.** F5 : il faudrait **changer la forme de l'identifiant Kotlin** pour qu'elle coïncide avec celle de Dart, et faire lire à Kotlin `alert_sent_ids_v1` — et à Dart lire `hippique_notif_sent_v1`. Sans cela, le doublon persiste.
4. **Vulnérabilité au changement de sérialisation Dart.** §2 l'exige explicitement : toute évolution de `ZtCourse.toJson()` casserait silencieusement Kotlin. Cela demande un **test de contrat** (un JSON de référence figé) que le projet n'a pas aujourd'hui.

### Risques

| Risque | Statut |
|---|---|
| Perte de données | **Aucun** : lecture seule |
| Doublons | **Réel** tant que F5 n'est pas corrigé |
| Concurrence d'écriture | Faible : Kotlin n'écrit que son propre anti-doublon |
| SQLite | **Aucun** : pas de second moteur |
| Format cassé en silence | **Réel** (pas de test de contrat existant) |

---

## 2. Solution B — Plugin `workmanager`

**Principe.** Ajouter `workmanager` à `pubspec.yaml` ; le plugin crée lui-même un moteur headless et exécute un `callbackDispatcher` Dart.

### Compatibilité — à vérifier, non vérifiée ici

| Point | Statut |
|---|---|
| Compatible Flutter 3.35.4 / Dart 3.9.2 | **Hypothèse** — non testée dans ce sandbox ; l'ajout d'une dépendance n'a pas été tenté |
| Compatible Kotlin 2.0.21 / Gradle 8.12 / AGP actuel | **Hypothèse** |
| Compatible avec `HippiqueWorker` existant | **Problème réel** : le plugin enregistre **son propre** Worker. Deux Workers indépendants déclencheraient les mêmes traitements ⇒ exactement ce que §3 interdit |
| `SqflitePlugin` en double moteur | **Risque réel** (F6) : deux connexions SQLite |

### Avantages

- Réutilise **réellement** les services Dart : `DataRefreshService`, `AlertService`, `EloService`, la surveillance, les acquisitions, `ZoneTurfService`.
- Une **seule** logique métier (celle de Dart), donc pas de duplication des seuils.
- Résout F2 (Kotlin sans programme) : Kotlin n'a plus besoin du programme, Dart l'a.

### Inconvénients démontrés ou certains

1. **Les singletons Dart ne sont PAS partagés** (contrainte connue et certaine du modèle Dart : un isolate a son propre tas). Donc `DataRefreshService.instance`, `AlertService.instance` et `EloService.instance` repartent **vides** dans le moteur d'arrière-plan. `AlertService._sentAlertIds` serait **vide** ⇒ F4 rend la déduplication inopérante **entre** les deux moteurs, même avec le stockage : les deux peuvent lire « absent » avant que l'un ait écrit.
2. **Coexistence avec `HippiqueWorker`** : à traiter explicitement, sinon deux planifications.
3. **Migration architecturale lourde** : toutes les fonctionnalités actuellement assurées par Kotlin (favoris, 30 min, 10 min, rapport hebdo, résumé soir, widget) devraient être portées en Dart ou laissées en Kotlin ⇒ **deux systèmes** pendant la transition, ce que §3 interdit à terme.

### Risques

| Risque | Statut |
|---|---|
| Doublons d'acquisition | **Élevé** si les deux planifications coexistent |
| Doublons de notification | **Réel** (F4 + isolate séparé) |
| Concurrence SQLite | **Réel** (F6) |
| Perte de données | **Réel** si deux moteurs écrivent les mêmes clés sans coordination |
| Maintenabilité | Dégradée pendant la coexistence |

---

## 3. Solution C — Worker existant déclenche un moteur Dart

**Principe.** `HippiqueWorker` (déjà planifié) crée un `FlutterEngine` sans activité, exécute un point d'entrée dédié, récupère un rapport, détruit le moteur.

### Ce qui est PROUVÉ ici

- **F7** : le code compile contre les vraies API de Flutter 3.35.4.
- **F8** : le point d'entrée Dart est analytiquement valide.
- **F6** : le besoin d'enregistrer les plugins est identifié **et traité** dans le prototype (`GeneratedPluginRegistrant.registerWith(engine)`).
- **F1/F2** : c'est la seule solution qui donne à Dart **les données de programme** et à Kotlin **la planification**, sans nouvelle planification.

### Ce qui N'EST PAS prouvé

- Que le moteur démarre réellement sur l'appareil (protocole **P1**).
- Que la coexistence avec le moteur de l'app ouverte est saine (protocole **P2**).
- Que deux connexions SQLite ne se bloquent pas (protocole **P4**).
- La survie dans Doze / restrictions / arrêt forcé (protocole **P3**).

### Avantages

- **Un seul système de planification** : `WorkManager` + `HippiqueWorker`, déjà en place.
- **Aucune dépendance nouvelle** : pas de plugin, pas de Gradle supplémentaire.
- **Une seule logique métier** : les services Dart, non dupliqués.
- **Aucun téléchargement supplémentaire** : le moteur réutilise `ZoneTurfService` et son cache.
- Permit de **supprimer** progressivement les réimplémentations Kotlin (`alerterProgressionEloCheval`, `recupererInfoCourse`), ce que §4 de la consigne précédente demandait.

### Inconvénients démontrés ou certains

1. **Même problème d'isolate que B** : les singletons ne sont pas partagés. F4 ⇒ déduplication entre moteurs **non garantie**.
2. **Deux connexions SQLite** (F6) ⇒ A3 devient un **prérequis**, pas un chantier parallèle.
3. **Cycle de vie délicat** : un moteur non détruit retient un isolate, sa mémoire et la lib nactive. Le prototype impose `liberer()` dans un `finally`, mais **seul un test appareil** vérifiera l'absence de fuite.
4. **Temps de démarrage** d'un moteur Flutter (estimation : centaines de ms à quelques s) dans une fenêtre WorkManager de 10 min — **estimation, non mesurée**.

### Risques

| Risque | Statut |
|---|---|
| Fuite de mémoire si `destroy()` oublié | **Réel**, maîtrisable par `finally` |
| Blocage SQLite `SQLITE_BUSY` | **Réel** (F6), non mesuré |
| Doublons entre moteurs | **Réel** (F4), non résolu par C seul |
| Perte de données | **Réel** si deux moteurs écrivent sans coordination |
| Démarrage impossible (natif) | **Possible**, mesuré par P1 |

---

## 4. LE POINT QUE LES TROIS SOLUTIONS PARTAGENT, ET QUI LES DÉPASSE

Aucune des trois ne résout **F4 + F5** :

- **F5** : deux identifiants incompatibles ⇒ aucune déduplication croisée possible. **Correction nécessaire quelle que soit la solution** : unifier la forme de l'identifiant (`elo::NOM|DISC::DATE::R1C1`) **des deux côtés**.
- **F4** : la déduplication vit en mémoire et est persistée de façon différée ⇒ deux producteurs peuvent lire « absent ».

**Conséquence honnête** : « une seule notification par cheval et par course » ne peut pas être **garanti** par une simple clé partagée. Elle peut être rendue **très improbable** en réduisant à **un seul** le nombre de producteurs.

---

## 5. Recommandation argumentée

### Recommandation : **C, avec un producteur unique — et non A, non B telle quelle.**

**Pourquoi C plutôt que A.**
A ne couvre pas « programme du jour absent » (F3) et **duplique les règles** en Kotlin, ce qui contredit directement la protection §14 (une règle ELO recopiée est une règle qui peut diverger). A laisse aussi Kotlin sans données quand Dart n'a pas tourné depuis 24 h.

**Pourquoi C plutôt que B.**
B impose une **dépendance nouvelle** (`workmanager`), une **coexistence de deux planifications** avec `HippiqueWorker`, et une migration des 6 fonctionnalités Kotlin existantes. C réutilise la planification **déjà validée** et ne dépend de rien de nouveau. B est **plus simple à écrire**, C est **plus cohérent à maintenir** — et §11 demande de ne pas privilégier la facilité immédiate.

**Pourquoi « avec un producteur unique ».**
Parce que F4 et F5 rendent le double producteur non sécurisable. La cible doit être : **Dart est le seul à décider et à émettre ; Kotlin ne fait que déclencher et transporter.** Concrètement, `alerterProgressionEloCheval` disparaît, et la file `hippique_pending_notifs` (déjà en place, déjà lue par Kotlin) est le média. C'est la seule architecture où la déduplication n'a **qu'un** propriétaire.

### Ce que cela implique, et qu'il faut valider

1. **A3 devient un prérequis** pour C : deux moteurs ⇒ deux connexions SQLite. Tant que P4 n'est pas vert, C ne peut pas être intégré.
2. **La forme de l'identifiant doit être unifiée** (F5) — modification de code, sans toucher aux règles métier.
3. **`_sentAlertIds` doit être persisté de façon synchrone avant l'émission** si l'on veut réduire la fenêtre de course (F4). C'est une modification de mécanisme, **pas** de règle.
4. **Aucune intégration avant P1, P2, P4 verts.**

### Alternative si P4 échoue (SQLite incompatible avec deux moteurs)

Alors **A devient la seule option sûre** pour l'arrière-plan, puisqu'elle n'ouvre aucune connexion SQLite. Il faudrait accepter la duplication des seuils en Kotlin — mais en la **testant par contrat** contre `surveillance_elo_criteres.dart` (un test Kotlin qui vérifie les trois seuils lus depuis la même constante exportée). C'est dégradé, mais honnêtement borné.

---

## 6. Ce que je ne recommande pas

- **B tel quel** : introduit une seconde planification sans supprimer la première.
- **A seul** : laisse Kotlin sans programme à minuit et recopie les règles.
- **C sans producteur unique** : déplace le problème de doublon sans le résoudre.
- **Toute solution intégrée avant P1/P2/P4** : ce serait présenter une hypothèse comme une preuve.
