# R21 §3/§4 — PROTOCOLE DE VÉRIFICATION SUR APPAREIL PHYSIQUE

Ce document liste **exactement** ce qui reste à démontrer et qui ne peut pas
l'être dans le sandbox. Il ne contient aucune conclusion : uniquement des
manipulations dont le résultat est observable et rapportable.

---

## Ce qui EST déjà démontré, et comment

| Preuve | Méthode réelle | Limite |
|---|---|---|
| Le prototype Kotlin de la solution C **compile** | `K2JVMCompiler` sur `MoteurDartArrierePlan.kt`, classpath `android.jar` (API 36) + `flutter.jar` (Flutter 3.35.4), **0 erreur** | Une compilation n'est pas une exécution |
| Les API existent dans Flutter 3.35.4 | `FlutterEngine(Context)`, `DartExecutor.DartEntrypoint(bundlePath, nom)`, `FlutterInjector.instance().flutterLoader()` résolvent et compilent | Ne prouve pas leur comportement à l'exécution |
| Le point d'entrée Dart est **analytiquement** valide | `flutter analyze lib/arriere_plan/` → `No issues found!` | Ne prouve pas son exécution |
| La garde `_sentAlertIds` est **synchrone** | Test A-1 : 2 tentatives concurrentes sur un même isolate → exactement 1 aboutit | Portée limitée à **un** isolate |
| Deux identifiants de formes différentes ne sont **pas** dédupliqués | Test A-4 : `elo::NOM\|DISC::DATE::R1C1` et `elo_progression_DATE_NOM` coexistent | — |
| La déduplication persistée est **différée** | Test A-3 : l'identifiant est absent du stockage avant la boucle d'événements | Fenêtre de course réelle |
| Kotlin ne lit **aucune** donnée de programme | `grep` exhaustif des `getString` de `HippiqueWorker.kt` : 6 clés, aucune n'est `cache_reunions_*` | — |
| Le cache Dart ne contient **que le jour courant** | `_nettoyerAnciensCache` supprime toute `dateKey != dateActuelle` | Pas de « 8 jours » |
| Aucun moteur Dart en arrière-plan aujourd'hui | `grep FlutterEngine\|callbackDispatcher` → uniquement `MainActivity` ; `pubspec.yaml` sans `workmanager` | — |

---

## Ce qui N'EST PAS démontré et exige un appareil

### P1 — Le moteur sans interface démarre réellement

**Manipulation.** Ajouter temporairement à `HippiqueWorker.doWork()` :

```kotlin
val engine = MoteurDartArrierePlan.executer(
    context,
    mapOf("declencheur" to "workmanager"),
) { rapport -> Log.i("PROTO", "RAPPORT=$rapport") }
// … puis, dans un finally :
MoteurDartArrierePlan.liberer(engine)
```

`adb logcat -s MoteurDartBG PROTO`.

**Résultat attendu si la solution C fonctionne.**
- `Rapport reçu depuis Dart : {etape=termine, isolate=<int>, argument_recu=workmanager, prefs_accessibles=true, elo_present=…, surveillance_presente=…}`
- `Moteur détruit`

**Résultat qui invaliderait la solution C.**
- `Création du moteur IMPOSSIBLE` (chargement natif)
- `delai depasse` de façon systématique
- `prefs_accessibles=false` → l'isolate secondaire ne peut pas lire les données, donc aucun service Dart ne pourrait fonctionner

### P2 — Coexistence avec l'application ouverte

**Manipulation.** Lancer le Worker (`adb shell cmd jobscheduler run …` ou attendre) **application ouverte**, puis `adb shell dumpsys activity processes | grep -i flutter`.

**Résultat attendu.** Deux processus/engines coexistent brièvement ; le moteur secondaire est détruit après le rapport.

**Point de vigilance à documenter.** Si `SharedPreferences` est écrit simultanément par les deux moteurs, la dernière écriture gagne (pas de comparaison-échange). C'est la limite A3 : **à ne pas présenter comme résolue**.

### P3 — Survie après fermeture, arrêt forcé, redémarrage

| Situation | Manipulation | Ce qu'on observe |
|---|---|---|
| Application retirée des récents | Balayer l'app, attendre 15 min | Le Worker tourne-t-il ? (`logcat -s HippiqueWorker`) |
| Processus arrêté par Android | `adb shell am kill com.racepredictor.predict` | Idem |
| **Forcer l'arrêt** (Paramètres) | Forcer l'arrêt | WorkManager **est désactivé** par Android jusqu'au prochain lancement — comportement Android documenté, à confirmer |
| Téléphone redémarré | Reboot | `BootReceiver` → `replanifierApresReboot` |
| Économie d'énergie | Activer le mode | WorkManager **diffère** : pas d'exécution à l'heure exacte |
| Restrictions de batterie | Restreindre l'app | Idem, potentiellement indéfini |
| Programme du jour absent | Vider le cache, app fermée | La détection **ne peut pas** avoir lieu (ni Dart ni Kotlin n'ont les partants) |

### P4 — Concurrence SQLite entre deux moteurs

**Manipulation.** Provoquer P1 **pendant** une écriture ELO depuis l'app ouverte. Observer `PontElo` / SQLite.

**Résultat attendu si le verrouillage est correct.** Aucune corruption, une écriture réussit, l'autre échoue proprement.

**Risque à documenter.** `sqflite` ouvre une connexion par isolate. Deux moteurs = deux connexions = verrou `SQLITE_BUSY` possible. **Non démontré**, à traiter dans A3 avant toute intégration.

---

## Ordre de vérification recommandé

1. **P2** (coexistence) — le moins risqué, décide si la solution C est viable.
2. **P1** (démarrage) — décide si le transport fonctionne.
3. **P4** (SQLite) — décide si A3 est un prérequis bloquant.
4. **P3** (situations Android) — décide de la couverture réelle.

Tant que P1 et P4 ne sont pas verts, **aucune intégration en production**.
