# R21 — CONTRAT DE DONNÉES FLUTTER ↔ KOTLIN

**Nature du document :** référence technique. Il ne crée aucune couche
logicielle, aucun service, aucun dépôt, aucun système de stockage.
**Aucune ligne de code de production n'est produite par ce document.**

**Base factuelle :** tout ce qui suit est relevé dans le code du dépôt, à la
révision `4072f22`, ou dans la source du paquet lorsqu'il est cité. Aucune
valeur n'est estimée. Lorsqu'un fait n'a pas pu être mesuré, il est écrit
« NON MESURÉ ».

> **⚠️ RÉVISION MAJEURE — R21 §7.** Ce document décrivait une architecture qui
> n'existe plus : la file `hippique_pending_notifs` y était présentée comme
> ayant **deux écrivains** (Dart et `HippiqueWorker`), avec pour seule
> mitigation une « RELECTURE AVANT RÉÉCRITURE » côté Worker. Cette mitigation
> **a été supprimée du code** et remplacée par un **propriétaire natif unique**
> (commit `aecbfca`). Le §4 ci-dessous est intégralement réécrit en
> conséquence. Toute lecture du présent document antérieure à cette révision
> décrit une architecture remplacée et ne doit plus servir de référence.

---

## 0. Les quatre espaces de stockage — à ne jamais confondre

Toutes les erreurs de la famille « le Worker returning SUCCESS sans effet »
viennent d'une confusion entre ces espaces. Ils sont **physiquement distincts**.

| # | Espace | Fichier / base | Producteur principal | Lecteur principal |
|---|--------|----------------|----------------------|-------------------|
| E1 | `SharedPreferences` Dart | `FlutterSharedPreferences` | `SharedPreferences.getInstance()` (Dart) ; **pour la seule clé de file : `FileNotifsNative` (Kotlin)** | Dart ; Kotlin via `getSharedPreferences("FlutterSharedPreferences", …)` |
| E2 | `SharedPreferences` natif widget | `RacePredictorWidgetData` | `MainActivity.updateWidget` (MethodChannel) | `RacePredictorWidget.kt` |
| E3 | `SharedPreferences` natif Worker | `hippique_notif_sent_v1` (nom = clé) | `HippiqueWorker` | `HippiqueWorker` uniquement |
| E4 | SQLite | base `sqflite` | services Dart | services Dart (aucun accès Kotlin direct) |

**Règle découlant de E1/E2 :** une donnée écrite dans E1 n'est **jamais** lue
par le widget natif, et inversement. C'est l'origine du défaut D3 (§4 du
rapport) : `mettreAJourWidgetBadgeIA` écrivait dans E1 des clés que seul E2
aurait pu rendre visibles — et encore, aucune des deux ne les lit.

**Exception unique et délibérée à l'intérieur d'E1 :** la clé physique
`flutter.hippique_pending_notifs` est écrite par **`FileNotifsNative`**, et non
par le plugin Dart. C'est le seul cas où Kotlin est **écrivain** dans E1. Il est
verrouillé par un propriétaire unique (voir §7), précisément parce que deux
écrivains non coordonnés sur la même clé est le défaut que ce chantier corrige.

---

## 1. Règles de nommage — mesurées dans la source, pas supposées

### 1.1 Préfixe `flutter.`

`shared_preferences-2.5.3/lib/src/shared_preferences_legacy.dart:173` :
`final String prefixedKey = '$_prefix$key';` avec `_prefix = 'flutter.'`.
**Toute clé LOGIQUE écrite depuis Dart devient `flutter.<clé logique>` dans le
fichier.** Kotlin, qui lit le fichier brut, doit donc interroger la clé
**physique**.

Conséquence mesurée : une chaîne Kotlin `"flutter.alerte_sommeil_v1"` désigne
la clé logique `alerte_sommeil_v1`. Une chaîne Kotlin `"alerte_sommeil_v1"`
désignerait une clé que Dart **n'écrit jamais**.

### 1.2 Préfixe de liste — LA correction du §4/§5

`shared_preferences_android-2.4.23` est le plugin **réellement enregistré**
(`android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java:49`).

- `lib/src/strings.dart` :
  - `listPrefix = 'VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu'`
  - `jsonListPrefix = listPrefix + '!'`
- `lib/src/shared_preferences_android.dart:54-57` :
  `api.setEncodedStringList(key, '$jsonListPrefix${jsonEncode(value)}')`

Donc une valeur écrite par `setStringList` est :

```
VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu!
["entrée 1","entrée 2", …]
└────────────── 44 caractères ──────────────┘└── JSON ──┘
```

Le **`!` final** est indispensable : `listPrefix` seul désigne l'ancien format
sérialisé par la plateforme (Java `ObjectOutputStream` + Base64), qui n'est
**pas** du JSON et ne peut pas être lu par `JSONArray`. Une lecture qui ne
retire que `listPrefix` laisse le `!` en tête du JSON et échoue.

Preuve croisée : l'anomalie Logcat du 30/11 affiche le `!`
(`…listQu! of type java.lang.String cannot be converted to JSONArray`).

### 1.3 Autres préfixes de type (même source)

| Préfixe | Signification | Risque pour un lecteur Kotlin |
|---|---|---|
| `…listQu` | liste encodée par la plateforme (ancien format) | non JSON |
| `…listQu!` | liste encodée en JSON par Dart | **JSON après retrait du préfixe** |
| `VGhpcyBpcyB0aGUgcHJlZml4IGZvciBEb3VibGUu` | valeur `double` | `getString` rend le préfixe + nombre |
| `VGhpcyBpcyB0aGUgcHJlZml4IGZvciBCaWdJbnRlZ2Vy` | `BigInteger` | idem |

---

## 2. TABLEAU DE RÉFÉRENCE — données échangées entre Dart et Kotlin

Colonnes : **clé logique / clé physique / espace / format réel / producteur /
lecteurs / sauvegarde / reset / concurrence / état**.

### 2.1 Données lues par `HippiqueWorker`

| Clé logique | Clé physique | Espace | Format réel | Producteur (fichier:ligne) | Lecteurs | Backup | Reset | Concurrence | État |
|---|---|---|---|---|---|---|---|---|---|
| `hippique_favorites_v1` | `flutter.hippique_favorites_v1` | E1 | `setString` + `jsonEncode` d'une **liste d'objets** | `alert_service.dart:856, 1747, 1803, 1818` | Kotlin : `HippiqueWorker` (5 sites) ; Dart : `AlertService` | oui (`_keysAlertes`) | oui | Dart écrit en dernier ; Kotlin ne fait que lire | **conforme** |
| `alert_config_v2` | `flutter.alert_config_v2` | E1 | `setString` + objet JSON | `alert_service.dart:975` | Kotlin : `lireScopeConfig()` ; Dart | oui | oui | lecture seule côté Kotlin | **conforme** |
| `tracked_courses_v1` | `flutter.tracked_courses_v1` | E1 | **`setStringList`** → préfixe `…listQu!` + JSON | `alert_service.dart:979` | Kotlin : `coursePasseFiltre` (corrigé) ; Dart | oui | oui | lecture seule côté Kotlin | **corrigé §4/§5** |
| `elo_ratings_v2` | `flutter.elo_ratings_v2` | E1 | `setString` + objet JSON `{clé: {nom,rating,nb,var}}` | `elo_service.dart` (`_prefsKey`, `setString` l.1729) | Kotlin : `alerterProgressionEloCheval` ; Dart ; `entree_arriere_plan.dart` (prototype) | oui (`_keysELO`) | oui | Kotlin ne fait que lire → **aucun risque d'écriture** | **conforme** |
| `ia_prenom` | `flutter.ia_prenom` | E1 | `setString` (chaîne nue) | `ia_personality_service.dart:256` | Kotlin : résumé du soir, rapport hebdo, widget (supprimé) | oui (`_keysConfigIA`) | oui | lecture seule | **conforme** |
| `ia_derniere_analyse_v1` | `flutter.ia_derniere_analyse_v1` | E1 | `setString`, format **`ddMMyyyy`** | `ia_memory_service.dart:5799` | Kotlin : `rappelerAnalyseJournee`, `envoyerResumeSoir` | oui (`_keysIA`) | oui | lecture seule | **conforme** (formats de date identiques : `SimpleDateFormat("ddMMyyyy", Locale.FRANCE)` côté Kotlin) |
| `ia_rapport_hebdo_v1` | `flutter.ia_rapport_hebdo_v1` | E1 | `setString` + objet JSON | `ia_memory_service.dart:5831` | Kotlin : `envoyerRapportHebdomadaire` | **non — recalculable** (décision documentée, `_keysIA`) | oui (`_toutesLesCles`) | lecture seule | **conforme** |
| `alerte_sommeil_v1` | `flutter.alerte_sommeil_v1` | E1 | `setString` + objet JSON | `alert_settings_widgets.dart:1163` (`_kCle`) | Kotlin : `lirePlageSommeil` ; Dart : `alert_service.dart:712, 1557` | oui | oui | lecture seule | **conforme** |
| `hippique_pending_notifs` | `flutter.hippique_pending_notifs` | E1 | `setString` + **tableau JSON de chaînes** (chaque chaîne est un objet JSON) | **`FileNotifsNative` (natif) UNIQUEMENT — voir §7** | Kotlin : `FileNotifsNative`, `HippiqueWorker` (lire/retirerLot) ; Dart : `FileNotifsDart` via canal | **non — file volatile, volontairement** | oui (par `effacer()`) | **propriétaire natif unique, verrou commun** | **corrigé §7** — clé et format inchangés |
| `widget_ia_badges` | `flutter.widget_ia_badges` | E1 (avant) | `setString` | **aucun producteur** | **aucun lecteur** | — | — | — | **supprimé du Worker (§6)** |
| `widget_ia_niveau` | `flutter.widget_ia_niveau` | E1 (avant) | `setString` | **aucun producteur** | **aucun lecteur** | — | — | — | **supprimé du Worker (§6)** |
| `widget_ia_name` | `flutter.widget_ia_name` | E1 (avant) | `setString` | **aucun producteur** | **aucun lecteur** | — | — | — | **supprimé du Worker (§6)** |

### 2.2 Données propres au Worker

| Clé | Espace | Format | Producteur | Lecteur | Backup | Reset | Remarque |
|---|---|---|---|---|---|---|---|
| `hippique_notif_sent_v1` | E3 | `getBoolean` par clé de déduplication | `HippiqueWorker` | `HippiqueWorker` | **non** | **non** (absent de `_toutesLesCles`) | Conséquence : après un reset complet, les clés de déduplication du Worker survivent. Risque réel mais **non bloquant** : au pire, une notification du jour n'est pas réémise. **À traiter en §11**, pas ici. |

Clés de déduplication mesurées dans E3 :

| Fonction | Forme de la clé |
|---|---|
| `alerterFavorisNonParIes` | `favori_<ddMMyyyy>_R<numR>C<numC>` |
| `alerterDepartProchain` | `depart_<ddMMyyyy>_R<numR>C<numC>` |
| `alerter30MinAvantDepart` | `rappel30_<ddMMyyyy>_<nomCourse.take(10)>` |
| `rappelerAnalyseJournee` | `rappel_analyse_<ddMMyyyy>` |
| `envoyerResumeSoir` | `resume_soir_<ddMMyyyy>` |
| `envoyerRapportHebdomadaire` | `rapport_hebdo_<yyyyMMdd>` |
| `alerterProgressionEloCheval` | `elo_progression_<ddMMyyyy>_<nom.take(10)>` |

⚠️ **`rapport_hebdo_` utilise `yyyyMMdd`** alors que toutes les autres
utilisent `ddMMyyyy`. Ce n'est pas un défaut (la clé n'est comparée qu'à
elle-même), mais c'est une incohérence à ne pas propager.

### 2.3 Données du widget — circuit complet (E2)

| Clé | Espace | Format | Producteur | Lecteur unique | Backup | Reset |
|---|---|---|---|---|---|---|
| `widget_course_name`, `widget_horse_name`, `widget_horse_num`, `widget_confiance`, `widget_gain`, `widget_hippodrome`, `widget_heure`, `widget_nb_courses`, `widget_updated_at`, `widget_score_ia`, `widget_type_pari`, `widget_tendance`, `widget_elo`, `widget_course2_name`, `widget_horse2_name`, `widget_heure2`, `widget_confiance2`, `widget_course3_name`, `widget_horse3_name`, `widget_heure3`, `widget_confiance3`, `widget_nb_criteres`, `widget_forme` | E2 | `putString` (valeurs déjà formatées en texte par Dart) | `MainActivity.updateWidget` via MethodChannel, appelé par `WidgetService._notifyNativeWidget` | `RacePredictorWidget.updateWidget` | Liste `_keysWidget` — **mais dans E1, où elles n'existent pas** (voir anomalie ci-dessous) | oui |

**Anomalie mesurée et QUALIFIÉE (R21 §4/§5 — décision motivée) :**

`_keysWidget` de `backup_service.dart` liste 23 clés et les lit via
`SharedPreferences.getInstance()`, donc dans **E1**, alors qu'elles ne sont
écrites que dans **E2**. Prouvé par lecture du code : la seule écriture de ces
clés est `MainActivity.updateWidget` → `editor.putString(...)` sur
`RacePredictorWidgetData` (`MainActivity.kt`). Aucun producteur Dart n'écrit
`widget_*` dans E1 : `WidgetService._writeToPrefs` est un **no-op explicite**.

Conséquences, vérifiées une par une :

| Question | Réponse mesurée |
|---|---|
| Sont-elles nécessaires à la sauvegarde ? | **Non.** Aucune donnée utilisateur : ce sont des valeurs FORMATÉES (texte déjà arrondi, `'78%'`, `'--'`) calculées et écrites à chaque `updateFromReunions`. |
| Sont-elles reconstructibles ? | **Oui, intégralement.** Aucune n'est saisie par l'utilisateur. Le widget est régénéré par `DataRefreshService._doRefresh` → `WidgetService.updateFromReunions`, déclenché à `init()` et toutes les 15 min. |
| Sont-elles encore utilisées ? | **Oui, mais uniquement en E2.** `RacePredictorWidget.updateWidget` les lit dans `RacePredictorWidgetData`. Rien ne les lit en E1. |
| Comportement à la restauration d'un ancien backup ? | Elles sont réécrites dans E1, où **rien ne les lit**. Effet observable : **aucun**. Le widget affichera les valeurs fraîches au prochain rafraîchissement. |
| Comportement à une réinitialisation ? | Effacées dans E1 (sans objet) et **NON** effacées dans E2 — E2 n'est pas dans `_toutesLesCles`. Le widget garde donc son dernier affichage jusqu'au prochain `updateFromReunions`. |

**DÉCISION : conserver `_keysWidget` TEL QUEL, avec la qualification ci-dessus.**

Motif, en trois points :

1. **Retirer ces clés de la liste ne corrigerait aucun comportement observable.**
   Aucune donnée utile n'est perdue, aucune n'est faussement restaurée dans un
   espace lu. On remplacerait une incohérence documentaire par une autre
   (une liste vide de 23 entrées ne dit rien).
2. **Le retrait exigerait de modifier un test existant**
   (`test/a4_lot2_restauration_reset_test.dart:320-321,1265,1355`) qui VÉRIFIE
   explicitement la présence de `widget_course_name` dans le périmètre de
   sauvegarde. Modifier un test validé pour accompagner un changement sans
   effet observable affaiblirait la preuve, pour aucun gain.
3. **Le contrat documentaire est l'outil approprié** : il rend l'incohérence
   explicite pour les chantiers sauvegarde/restauration/réinitialisation, sans
   toucher au comportement.

⚠️ **Ce qui reste à faire dans le chantier sauvegarde** (hors §5 du présent
tour, inscrit au suivi) : décider si `RacePredictorWidgetData` doit entrer dans
le périmètre de reset, pour que « réinitialiser » efface aussi l'affichage du
widget. C'est une **décision fonctionnelle**, pas une correction technique.

### 2.4 Données SQLite (E4)

Aucun composant Kotlin n'accède à SQLite : `HippiqueWorker` n'importe ni
`sqflite` ni `android.database.sqlite`. **Toute la persistance SQLite est
Dart.** La concurrence SQLite est donc **inter-isolate Dart**, pas
Dart↔Kotlin. C'est le périmètre d'A3 (§9).

---

## 3. Classification demandée

| Catégorie | Clés |
|---|---|
| **Persistantes, non reconstructibles** | `hippique_favorites_v1`, `tracked_courses_v1`, `alert_config_v2`, `alerte_sommeil_v1`, `ia_prenom` |
| **Persistantes, reconstructibles** | `elo_ratings_v2` (reconstructible depuis l'historique des courses, mais coûteux → sauvegardé), `ia_rapport_hebdo_v1` (reconstructible depuis `ia_rapports_v1` → **non sauvegardé, décision assumée**) |
| **Cache** | `cache_reunions_<ddmmyyyy>` + `_ts` (E1, hors backup, purge = jour courant uniquement) |
| **Temporaire / volatile** | `hippique_pending_notifs` (file, max 10 entrées, hors backup par décision) |
| **État interne d'un composant** | `hippique_notif_sent_v1` (E3, hors backup et hors reset) |
| **Sans objet** | `widget_ia_badges`, `widget_ia_niveau`, `widget_ia_name` (aucun producteur, aucun lecteur) |

---

## 4. Risques de concurrence identifiés par ce contrat

| # | Situation | Espace | Niveau de risque | Justification |
|---|---|---|---|---|
| C1a | Deux **producteurs Dart** enfilent simultanément | E1 | **RÉSOLU** (§3) | « lire → ajouter → réécrire » entrelacé perdait silencieusement une entrée. SÉRIALISÉ par `_chaineFile` (`alert_service.dart`), patron repris de `arrivee_officielle_service.dart:1046-1047`. Prouvé par 3 tests (T1a démontre la perte sans chaîne, T1b/T1c la conservation avec). |
| C1b | Le **Worker Kotlin réécrit** la file après l'avoir lue | E1 | **ÉLIMINÉ — architecture remplacée** | Voir §7. Le Worker **ne réécrit plus la file**. Il sélectionne hors verrou, puis ne demande le retrait que des SEULES entrées émises ou périmées via `FileNotifsNative.retirerLot`. Une entrée ajoutée entre-temps n'appartient pas à cet ensemble : elle est préservée **structurellement**, pas « probablement ». La « RELECTURE AVANT RÉÉCRITURE » de la version antérieure de ce document **a été supprimée du code** : elle réduisait la fenêtre sans l'annuler. |
| C1c | Le Worker **lit une entrée déjà émise par Dart mais pas encore retirée** | E1 | **requalifié — garanties réelles ci-dessous** | Voir §7.3. La version antérieure de ce document affirmait un remplacement sans empilement sur la seule foi du source, et **ne mesurait pas** l'identifiant réellement utilisé des deux côtés. Cette affirmation est retirée : les garanties effectives et les limites résiduelles sont désormais explicitées. |
| C2 | `MainActivity.updateWidget` écrit E2 pendant que `WidgetService` envoie une mise à jour | E2 | faible | Même processus, même thread principal pour le handler du canal. |
| C3 | Deux isolates Dart écrivent la même clé E1 | E1 | **réel** | `SharedPreferences` n'a pas de verrou inter-isolate. **Hors file de notifications** : `compute()` (`data_refresh_service.dart:1407`) ne peut appeler ni `SharedPreferences` ni canal de méthode (pas de `BinaryMessenger`). Cette fil est donc structurellement exclue pour la file, et ne concerne que les autres clés d'E1. |
| C4 | Deux isolates Dart ouvrent SQLite | E4 | **réel** | `SqflitePlugin.databaseMap` est `static` **par processus** ; `singleInstance=true` réutilise la connexion. Le partage de structure **ne donne pas** l'atomicité des transactions métier. C'est A3. |
| C5 | Le Worker lit une clé pendant que Dart la réécrit | E1 | faible | `SharedPreferences` recharge le fichier à chaque `getSharedPreferences` ; au pire une valeur d'une génération précédente est lue. Aucune corruption. |

**C1 est le seul risque nouveau introduit par la correction §4/§5** : avant la
correction, le Worker ne lisait jamais la file, donc ne pouvait pas la réécrire.

État **après le propriétaire natif unique** (révision `4072f22`) :

- **C1a — éliminé.** Sérialisation Dart par `_chaineFile`, prouvée.
- **C1b — éliminé par changement d'architecture.** Le Worker ne réécrit plus la
  file. Il n'existe plus qu'un seul chemin d'écriture, sous un verrou commun.
  La perte « bornée à une entrée » que la version antérieure de ce document
  décrivait comme possible **n'existe plus** : il n'y a plus de
  lecture→réécriture intégrale côté Worker.
- **C1c — requalifié** (§7.3), avec ses garanties réelles et ses limites.

---

## 7. PROPRIÉTAIRE NATIF UNIQUE DE LA FILE — architecture en vigueur

Cette section remplace intégralement la description antérieure. Elle décrit ce
que le code fait **effectivement** à la révision courante (post-§6).

### 7.1 Le composant et ses onze opérations

`android/app/src/main/kotlin/com/racepredictor/predict/FileNotifsNative.kt`
(objet Kotlin, sans état, accessible par tout composant du processus).

| Opération | Rôle | Écrit ? |
|---|---|---|
| `lire(context)` | Rend l'état **courant** lu sur le stockage natif. `motif` distingue `ok`, `absente`, `vide`, `illisible:<Type>`. | non |
| `ajouter(context, entree)` | Ajoute une entrée en fin de file, applique le plafond 10 en retirant la plus ancienne entrée **décodable** (jamais une illisible). | oui |
| `retirer(context, entree)` | Retire **une** occurrence de l'encodage exact. Idempotent : si absente, aucune écriture. | si présente |
| `retirerLot(context, set)` | Retire **uniquement** les entrées de l'ensemble fourni. C'est la correction de C1b. | si au moins une |
| `migrer(context)` | Fusionne la clé fautive `flutter.flutter.…` dans la clé courante, dédupliquée par `id@ts`, ancienne clé supprimée **seulement après relecture confirmant la fusion**. | oui |
| `remplacer(context, list)` | Remplacement intégral. **Aucun appelant en production** (§7.5). | oui |
| `effacer(context)` | Supprime **les deux** clés (courante et fautive) en **un seul** `commit()`. | oui |
| `nettoyerPerimees(context, maintenantMs)` | Retire les entrées périssables de plus de 2 h. | si au moins une |
| `etatPersisteSousVerrou(context)` | Encodage **exact** qu'aurait le disque, calculé par le propriétaire. **N'est pas une preuve de persistance** (§7.6.2). | non |
| `reparerApresRefus(context, entrees)` | Réécrit l'état réellement persisté ; lève l'incertitude **seulement si le stockage accepte**. (§7.6.2) | oui |
| `etatPersistance(context)` | Expose l'incertitude de persistance. `ok` **toujours `false`**. | non |

Toutes les opérations sont encadrées par `verrou.lock()` / `finally { verrou.unlock() }`.
Le verrou est un `ReentrantLock` **statique**, donc partagé par tout le
processus, et **réentrant**, donc une opération composée peut en appeler une
autre sans s'interbloquer.

**Aucune émission de notification, aucun accès réseau, aucun calcul IA n'a lieu
sous le verrou.** La section critique ne contient que des lectures et écritures
`SharedPreferences`.

### 7.2 Producteurs et consommateurs

| Chemin | Mécanisme | État |
|---|---|---|
| Dart → natif | `lib/services/file_notifs_native.dart`, canal `com.racepredictor.predict/file_notifs` | **unique** chemin Dart |
| Worker → natif | appels Kotlin directs à `FileNotifsNative` | **unique** chemin Kotlin |
| Handlers natifs | `MainActivity.kt`, avant le canal `permissions` : `lire`, `ajouter`, `retirer`, `retirerLot`, `migrer`, `remplacer`, `effacer`, `nettoyerPerimees`, `else -> result.notImplemented()` | exhaustif |

**Producteurs effectifs :**

| Producteur | Opérations utilisées |
|---|---|
| `AlertService._enfilerNotifPersistee` | `ajouter` |
| `AlertService._retirerEntreeFile` | `retirer` |
| `AlertService._migrerFileNotificationsSiBesoin` | `migrer` |
| `BackupService` (effacement) | `effacer` |
| `HippiqueWorker` | `lire`, `retirerLot` |

**Consommateurs effectifs :** `AlertService` (relectures), `HippiqueWorker`
(lecture avant émission), `BackupService` (effacement au reset).

### 7.3 C1c — garanties réelles et limites résiduelles

**Ce que le code garantit :**

1. **Sélection hors verrou, retrait sous verrou.** Le Worker lit la file, puis
   émet jusqu'à 10 notifications système. Il ne redemande ensuite que le
   retrait des entrées **réellement émises ou périmées**. Une entrée émise par
   Dart et retirée par Dart entre-temps n'apparaît pas dans l'ensemble : elle
   n'est pas retirée une seconde fois.
2. **Idempotence du retrait.** `retirer` et `retirerLot` ne réécrivent rien si
   aucune correspondance : une opération rejouée après interruption ne corrompt
   pas l'état.
3. **Déduplication persistée.** `_sentAlertIds` (côté Dart, persisté) empêche
   la **production** d'une même alerte. La déduplication n'est donc pas censée
   reposer sur l'identifiant de notification.
4. **Un refus de persistance n'est jamais annoncé comme un succès.** Depuis
   `be516e4`, l'identifiant de déduplication n'est consommé qu'après un verdict
   de persistance **positif**. Une notification dont l'enfilement échoue reste
   éligible (voir §7.6).

**LIMITES RÉSIDUELLES — à ne pas présenter comme résolues :**

1. **« Émission strictement unique » n'est PAS garanti par Android.**
   `NotificationManager.notify(id, …)` **remplace** la notification de même
   identifiant au lieu d'en empiler une seconde. C'est un remplacement, pas une
   unicité d'émission : deux émissions peuvent avoir lieu, et l'utilisateur n'en
   voit qu'une. **Aucune** garantie d'émission unique ne peut être donnée à
   partir de ce mécanisme, et ce document ne la donne pas.
2. **Le remplacement suppose l'égalité des identifiants.** Dart calcule
   `alert.id.hashCode.abs() % 100000` ; le Worker utilise `NotifCodec.Entree.id`,
   c'est-à-dire l'entier **sérialisé dans l'entrée** par
   `lib/services/notif_file_v2.dart`. **Les types diffèrent** (`String` côté
   Dart, `int` côté Worker) : l'égalité n'est donc **pas** établie par
   construction. Elle est **NON MESURÉE**. La version antérieure de ce document
   affirmait le contraire sans preuve ; cette affirmation est retirée.
3. **Interruption entre sélection et confirmation.** Si le Worker meurt après
   avoir émis mais avant `retirerLot`, l'entrée reste et sera réémise au cycle
   suivant. C'est **sans perte**, mais ce n'est pas sans répétition.
4. **Réapparition après effacement par l'utilisateur.** Si l'utilisateur efface
   une notification déjà émise mais dont l'entrée n'a pas encore été retirée,
   la réémission suivante la fait réapparaître. `_sentAlertIds` ne s'y oppose
   pas : il empêche une nouvelle **production**, pas la réémission d'une entrée
   **déjà en file**.
5. **Sons et vibrations.** Ils sont attachés au **canal**
   (`race_predictor_alerts`), pas à un appel individuel. Deux émissions
   successives sur le même canal **peuvent** donc chacune produire un son, y
   compris lorsqu'elles portent le même identifiant. **NON MESURÉ sur
   appareil.**
6. **Collisions d'identifiants.** `% 100000` laisse une collision possible entre
   deux alertes distinctes. Conséquence : la seconde **remplace** la première.
   Aucun code ne détecte cette situation.

### 7.4 Ce qui a été supprimé du code, et ne doit pas être réintroduit

| Chemin supprimé | Pourquoi |
|---|---|
| `AlertService._migrerFileSousChaine` (2 755 caractères) | Remplacé par `FileNotifsNative.migrer()`. Le code Dart ne doit plus lire-modifier-réécrire la file. |
| Réécriture intégrale de la file par `HippiqueWorker` | Remplacée par `retirerLot`. Le Worker ne détient plus de liste « restantes » calculée avant les émissions. |
| Commentaire « RELECTURE AVANT RÉÉCRITURE » dans le Worker (~2 298 caractères) | Décrivait une mitigation **supprimée**. Le laisser aurait documenté une protection inexistante. |
| Écriture Dart directe de la file (`prefs.setString` sur la clé de file) | Interdite : contournerait le verrou. Un test dédié (`r21_t7`, groupe G2) échoue si elle réapparaît. |
| Cache négatif permanent `_canalDisponible == false` | Un seul échec transitoire condamnait toutes les tentatives ultérieures du processus (corrigé `be516e4`). |

### 7.5 Opérations sans appelant en production

**`remplacer` — ZÉRO appelant mesuré.** Recherche exhaustive sur `lib/`,
`android/app/src/main/kotlin/` et `test/` : seuls existent sa définition Dart
(`file_notifs_native.dart:195`), son handler natif (`MainActivity.kt:283`) et
son implémentation Kotlin (`FileNotifsNative.kt:404`).

Elle est **conservée** parce que le handler natif doit rester exhaustif vis-à-vis
du client Dart, mais elle **ne doit pas devenir un chemin d'écriture**. Une
liste Dart périmée ne doit jamais pouvoir écraser l'état courant : tout
appelant futur devrait passer par les opérations élémentaires. Son comportement
est néanmoins **caractérisé par le harnais JVM** (groupe G10), pour qu'il soit
connu plutôt qu'inconnu.

### 7.6 Persistance et propagation des échecs

- **`commit()` est utilisé pour toutes les mutations.** Il écrit de façon
  synchrone et **rend un booléen**, propagé jusqu'à l'appelant.
- **`apply()` n'est jamais employé** pour cette file. Le harnais JVM l'asserte
  (`G1` : « le composant n'utilise JAMAIS apply() »).
- **Un refus n'est jamais masqué.** `ok=false` + `motif` explicite (`refus
  stockage`, `file illisible — ajout refusé`, `illisible:<Type>`, `erreur:<Type>`),
  et une trace `Log.w`.
- **LIMITE RÉSIDUELLE MESURÉE (harnais G2) :** après un refus de `commit()`,
  la carte **mémoire** de `SharedPreferences` est déjà modifiée alors que le
  disque ne l'est pas — c'est le comportement réel d'Android
  (`commitToMemory()` précède la sérialisation). Une relecture **dans le même
  processus** voit donc une entrée fantôme. Cette divergence est **inhérente à
  Android** : le composant ne peut pas la supprimer.
- **Après mort du processus, l'entrée non persistée est bien absente** (harnais
  G3, mesuré).

#### 7.6.1 Ce que l'écriture suivante fait réellement — et pourquoi cela ne suffit pas

Une ancienne rédaction affirmait que « l'écriture acceptée suivante réécrit la
carte entière et **répare** le disque », et qualifiait la divergence de
« transitoire et auto-cicatrisante ». **La consigne §6 refuse cette lecture** :
une réparation conditionnelle n'est pas une garantie. Le harnais **G12** mesure
le mécanisme réel :

> une réécriture globale non filtrée **persiste aussi l'entrée fantôme**.
> L'entrée reçue comme **refusée** finit donc, un peu plus tard, **sur le disque**.

Ce n'est pas une cicatrisation : c'est la propagation d'une écriture annoncée
en échec. L'affirmation précédente était fausse dans sa conclusion ; elle est
corrigée.

#### 7.6.2 Deux corrections FAUSSES, consignées, puis une correction réelle

**Fausse tentative n°1 — `verifierPersistance(attendu)`.** Elle relisait
`getString(CLE_PHYSIQUE_FILE)` et comparait au contenu attendu. Or `getString`
lit **précisément la carte mémoire polluée** par `commitToMemory()` : dans le
cas mesuré (commit refusé), ce contrôle aurait rendu `ok = true`, c'est-à-dire
une **confirmation mensongère**. Témoin négatif conservé (harnais **G11**) :
mémoire = 2 entrées, disque = 1, et la relecture « confirmerait ».

**Fausse tentative n°2 — `resynchroniserDepuisDisque()`.** Elle appelait
`SharedPreferences.reload()`. **Cette méthode n'existe pas.** Preuve mesurée en
compilant le source de production contre le vrai `android.jar` :

```
FileNotifsNative.kt:496:30: error: unresolved reference 'reload'.
```

L'interface publique `android.content.SharedPreferences` (API 24 → 36) ne
contient que : `getAll`, `getString`, `getStringSet`, `getInt`, `getLong`,
`getFloat`, `getBoolean`, `contains`, `edit`, `registerOnSharedPreferenceChangeListener`,
`unregisterOnSharedPreferenceChangeListener`. Aucun `reload`.

Le rechargement réel existe — `SharedPreferencesImpl.startReloadIfChangedUnexpectedly()`
— mais il est **package-private**, conditionné à `hasFileChangedUnexpectedly()`,
et **aucun `get…` ne le déclenche**. Il n'est pas utilisable depuis du code
applicatif, et il n'a pas été contourné par réflexion (interdit).

> **Faute d'outillage à l'origine de cette erreur, désormais bloquée :** la
> méthode avait été **inventée dans le stub** du harnais. Le code de production
> se compilait donc contre une API imaginaire et le test passait au vert. Le
> script `executer.sh` compile désormais le **même source** contre le
> **`android.jar` officiel** avant toute exécution (étape « 1 bis ») et
> **échoue** si une API inexistante est référencée.

**Correction effectivement retenue** — API publique uniquement :

| Élément | Rôle | Contrat |
|---|---|---|
| `ecritureIncertaine` (champ privé, état de processus) | mémorise qu'un `commit()` a été refusé ; **toute mutation est alors refusée** avec le motif `ecriture suspendue:persistance anterieure incertaine` | levé uniquement par un `commit()` **accepté** |
| `etatPersistance(context)` | expose cet état, sans écrire | `ok` **toujours `false`** : ne confirme rien |
| `reparerApresRefus(context, entrees)` | réécrit l'état **réellement persisté** ; l'incertitude n'est levée que si le stockage **accepte** | `ok = true` seulement si `commit()` rend `true` |
| `etatPersisteSousVerrou(context)` | encodage exact du propriétaire | `null` si file vide ; **pas** une preuve |

Conséquences vérifiées par le harnais :
- une mutation sous incertitude est **refusée** et n'écrit rien (G11) ;
- l'entrée fantôme **ne peut plus** être persistée par accident (G12) ;
- une réparation **refusée** conserve l'incertitude ; une réparation **acceptée**
  la lève et rétablit le service (G11) ;
- l'incertitude est un état **de processus** : elle disparaît à la mort du
  processus, le disque redevenant la seule référence (G3, `apresRedemarrage`).

**Garantie réellement apportée — sans excès :** plus aucune confirmation
mensongère, et propagation de l'état fantôme empêchée.

**Ce qui n'est PAS garanti :** aucune API publique ne permet de vérifier la
persistance *a posteriori*, ni de nettoyer la mémoire sans écrire. L'écriture
refusée n'est pas sur le disque ; seule une écriture **acceptée** peut rétablir
la cohérence, et elle peut elle aussi être refusée. Cette limite appartient à
`SharedPreferences` et n'est pas présentée comme résolue. Aucune migration vers
SQLite, aucun nouveau stockage.

### 7.7 Résultats de compilation et de test

| Preuve | Nature | Résultat |
|---|---|---|
| Compilation du code Kotlin de production de la file | `kotlinc` 2.0.21, stubs Android, depuis le source réel | **4 classes** : `FileNotifsNative`, `FileNotifsNative$Resultat`, `NotifCodec`, `NotifCodec$Entree` |
| Compilation Kotlin de **l'application entière** | `assembleRelease` | **NON MESURÉE dans cet environnement** : échec hors ligne sur `com.android.tools.build:gradle:8.11.1` non caché. Aucun chiffre n'est avancé. |
| Manifeste fusionné release | `build/app/intermediates/merged_manifest/release/…` | **aucun `android:process`** → processus unique |
| Harnais JVM sur le composant réel | `tool/harnais_jvm/executer.sh` | **111 assertions, 0 échec** (13 groupes, G0→G12) |
| Compilation contre le SDK Android RÉEL | étape « 1 bis » de `executer.sh`, `android.jar` officiel | **OK** — garde-fou ajouté après la faute `reload` : toute API inexistante fait échouer le harnais |
| Discriminance — `commit()` → `apply()` | injection dans le source de production | **8 échecs**, dont « refus du stockage → ok=false, obtenu `<true>` » |
| Discriminance — verrou neutralisé | injection `VerrouInoperant` | « AUCUNE entrée perdue », obtenu **5 sur 8** |
| Discriminance — verrou retiré | injection | `IllegalMonitorStateException` → verrou équilibré |
| Non-contournement Dart | `test/audit/r21_t7_…_test.dart` G2 | vert ; échoue si une écriture directe réapparaît |
| Aucune perte silencieuse | `test/audit/r21_t8_…_test.dart` | 4 tests verts |

**Variantes `debug` et `profile` — NON MESURÉES.** Leur fusion de manifeste
échoue **hors ligne** :
`No cached version of com.android.tools.build:gradle:8.11.1 available for offline mode`.
Cette limite est outillage, pas applicative ; elle n'est pas contournée par une
modification de dépendances. Seule la variante `release` est donc prouvée.

### 7.8 Risques résiduels de cette architecture

| Risque | Portée | État |
|---|---|---|
| Verrou par **processus** uniquement | Si l'application déclarait un `android:process`, le verrou ne couvrirait pas le second processus | **Exclu** : manifeste fusionné sans `android:process`, et consigne interdisant d'en créer. **NON MESURÉ** en variante debug/profile. |
| Divergence mémoire/disque après refus | Une relecture dans le même processus voit une entrée fantôme | **Mesuré** (§7.6), transitoire, réparé par l'écriture suivante. |
| Émission non strictement unique | Voir §7.3 limite 1 | **Assumé et documenté**, non résolu. |
| Égalité d'identifiant Dart/Kotlin non établie | Voir §7.3 limite 2 | **NON MESURÉ**. |
| Collisions d'identifiants (`% 100000`) | Une alerte en remplace une autre | **Connu**, non traité. |
| Absence de test sur appareil réel | Toutes les garanties ci-dessus sauf le harnais JVM | **NON MESURÉ** sur Android. |

---

## 5. Ce que ce contrat interdit désormais

1. **Ne jamais** lire avec `getString` une clé écrite par `setStringList`.
2. **Ne jamais** construire une chaîne Kotlin contenant `flutter.` **et**
   appliquer `removePrefix("flutter.")` : la clé nue n'existe pas dans E1.
3. **Ne jamais** écrire dans E1 une donnée destinée au widget (E2).
4. **Ne jamais** supposer qu'une écriture Kotlin dans E1 est lue par Dart sans
   avoir identifié la clé **logique** correspondante.
5. **Ne jamais** considérer un `catch (e: Exception) { /* continuer */ }`
   comme une tolérance acceptable sur un chemin de lecture : c'est la signature
   du défaut D1.
6. **Ne jamais écrire `flutter.hippique_pending_notifs` depuis Dart, ni depuis
   aucun autre composant que `FileNotifsNative`.** Toute mutation doit passer
   par `FileNotifsDart` (Dart) ou `FileNotifsNative` (Kotlin). Cette règle est
   **outillée** : `test/audit/r21_t7_proprietaire_natif_test.dart` (groupe G2)
   échoue si une écriture directe réapparaît dans `lib/`.
7. **Ne jamais réintroduire une « relecture avant réécriture »** comme
   substitut au propriétaire unique : elle réduit la fenêtre sans l'annuler.
8. **Ne jamais annoncer un succès de persistance sur la foi d'un `apply()`.**
   `commit()` rend un verdict ; `apply()` n'en rend aucun.
9. **Ne jamais affirmer une émission strictement unique** (§7.3) : Android
   remplace, il n'unicise pas.
10. **Ne jamais consommer un identifiant de déduplication avant d'avoir obtenu
    un verdict de persistance positif** : c'est la « perte silencieuse »
    corrigée en `be516e4`, couverte par `r21_t8`.

---

## 6. Limites explicites de ce document

- **NON MESURÉ sur appareil** : le format physique exact des valeurs présentes
  sur une installation réelle. Le format est déduit de la source du plugin
  enregistré, ce qui est une preuve de code, pas une observation de fichier.
- **NON MESURÉ** : le comportement de `WorkManager` sur les appareils à
  restrictions constructeur (voir §8 du rapport).
- **NON MESURÉ** : l'égalité effective des identifiants de notification entre
  Dart (`String.hashCode`) et Kotlin (`int` sérialisé) — voir §7.3 limite 2.
- **NON MESURÉ** : le comportement du son et de la vibration lors de deux
  émissions successives sur le même canal — voir §7.3 limite 5.
- **NON MESURÉ** : les variantes `debug` et `profile` (manifeste non fusionnable
  hors ligne, voir §7.7). Seule la variante `release` est prouvée.
- **MESURÉ, mais sur JVM et non sur Android** : toutes les garanties de
  persistance, de concurrence et de reprise du §7.7. Le composant Kotlin est
  **le code de production compilé tel quel**, mais `SharedPreferences` y est
  remplacé par un double de test dont la fidélité est elle-même assertée
  (harnais G0). Un succès de compilation **n'est pas** une preuve de
  comportement Android.
- Les clés d'E3 et d'E4 ne sont recensées qu'à titre de périmètre ; leur
  contrat détaillé appartient à A3 (E4) et au chantier notifications (E3).
