# R21 §2 — CONTRAT DE DONNÉES FLUTTER ↔ KOTLIN

**Nature du document :** référence technique. Il ne crée aucune couche
logicielle, aucun service, aucun dépôt, aucun système de stockage.
**Aucune ligne de code de production n'est produite par ce document.**

**Base factuelle :** tout ce qui suit est relevé dans le code du dépôt, à la
révision `66cef8c`, ou dans la source du paquet lorsqu'il est cité. Aucune
valeur n'est estimée. Lorsqu'un fait n'a pas pu être mesuré, il est écrit
« NON MESURÉ ».

---

## 0. Les quatre espaces de stockage — à ne jamais confondre

Toutes les erreurs de la famille « le Worker returning SUCCESS sans effet »
viennent d'une confusion entre ces espaces. Ils sont **physiquement distincts**.

| # | Espace | Fichier / base | Producteur principal | Lecteur principal |
|---|--------|----------------|----------------------|-------------------|
| E1 | `SharedPreferences` Dart | `FlutterSharedPreferences` | `SharedPreferences.getInstance()` (Dart) | Dart ; Kotlin via `getSharedPreferences("FlutterSharedPreferences", …)` |
| E2 | `SharedPreferences` natif widget | `RacePredictorWidgetData` | `MainActivity.updateWidget` (MethodChannel) | `RacePredictorWidget.kt` |
| E3 | `SharedPreferences` natif Worker | `hippique_notif_sent_v1` (nom = clé) | `HippiqueWorker` | `HippiqueWorker` uniquement |
| E4 | SQLite | base `sqflite` | services Dart | services Dart (aucun accès Kotlin direct) |

**Règle découlant de E1/E2 :** une donnée écrite dans E1 n'est **jamais** lue
par le widget natif, et inversement. C'est l'origine du défaut D3 (§4 du
rapport) : `mettreAJourWidgetBadgeIA` écrivait dans E1 des clés que seul E2
aurait pu rendre visibles — et encore, aucune des deux ne les lit.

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
| `hippique_pending_notifs` | `flutter.hippique_pending_notifs` | E1 | `setString` + **tableau JSON de chaînes** (chaque chaîne est un objet JSON) | `alert_service.dart:1537, 1629` (via `kCleLogiqueFileNotifs`) | Kotlin : `envoyerNotificationsPendingFlutter` (corrigé) | **non — file volatile, volontairement** | oui | Kotlin réécrit la file après émission | **corrigé §4/§5** (clé) / **format inchangé** |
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

**Anomalie mesurée (à traiter, non corrigée à ce stade) :** `_keysWidget` de
`backup_service.dart` liste ces 23 clés et les sauvegarde depuis **E1**, alors
qu'elles ne sont écrites que dans **E2**. Elles sont donc sauvegardées comme
**absentes** et restaurées dans E1, où rien ne les lit. Le widget lui-même est
de toute façon régénéré au prochain rafraîchissement. Impact réel : **nul sur
l'affichage**, mais la liste `_keysWidget` est un contresens documentaire.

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
| C1 | Dart et Kotlin écrivent `hippique_pending_notifs` | E1 | **réel** | Le Worker retire les entrées émises ; Dart ajoute. `SharedPreferences` garantit l'atomicité **par fichier**, pas par lecture-modification-écriture. Une entrée ajoutée par Dart entre la lecture et la réécriture du Worker est **perdue**. |
| C2 | `MainActivity.updateWidget` écrit E2 pendant que `WidgetService` envoie une mise à jour | E2 | faible | Même processus, même thread principal pour le handler du canal. |
| C3 | Deux isolates Dart écrivent la même clé E1 | E1 | **réel** | `SharedPreferences` n'a pas de verrou inter-isolate. |
| C4 | Deux isolates Dart ouvrent SQLite | E4 | **réel** | `SqflitePlugin.databaseMap` est `static` **par processus** ; `singleInstance=true` réutilise la connexion. Le partage de structure **ne donne pas** l'atomicité des transactions métier. C'est A3. |
| C5 | Le Worker lit une clé pendant que Dart la réécrit | E1 | faible | `SharedPreferences` recharge le fichier à chaque `getSharedPreferences` ; au pire une valeur d'une génération précédente est lue. Aucune corruption. |

**C1 est le seul risque nouveau introduit par la correction §4/§5** : avant la
correction, le Worker ne lisait jamais la file, donc ne pouvait pas la réécrire.
Ce risque est **borné** (perte d'au plus une notification, jamais de
corruption) et **préférable** à l'état antérieur (file jamais vidée → jusqu'à
10 notifications périmées pouvaient sortir en rafale à la sortie du mode
Sommeil). Il devra être couvert par A3 (§9) et non par une nouvelle règle.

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

---

## 6. Limites explicites de ce document

- **NON MESURÉ sur appareil** : le format physique exact des valeurs présentes
  sur une installation réelle. Le format est déduit de la source du plugin
  enregistré, ce qui est une preuve de code, pas une observation de fichier.
- **NON MESURÉ** : le comportement de `WorkManager` sur les appareils à
  restrictions constructeur (voir §8 du rapport).
- Les clés d'E3 et d'E4 ne sont recensées qu'à titre de périmètre ; leur
  contrat détaillé appartient à A3 (E4) et au chantier notifications (E3).
