# R21 §4 — Audit des chemins d'acquisition et du fonctionnement en arrière-plan

Document de mesure. Aucune conclusion n'est avancée sans être appuyée par un
extrait de code réel, cité avec son fichier et sa ligne. Les hypothèses sont
explicitement étiquetées « HYPOTHÈSE », jamais présentées comme preuve.

---

## 1. Branchements Dart : état réel

Deux hooks existent et sont mesurés dans `lib/services/data_refresh_service.dart` :

| Hook | Ligne | Contexte | Condition |
|---|---|---|---|
| `_doRefresh` → `CoordinationSurveillanceElo.instance.detecterDansProgramme(...)` | 975–977 | après `_initialiserEtatPartants`, avant le bloc « Conseil IA » | `if (!_estObsolete(generationAuDemarrage))` |
| `_mettreAJourEloApresArrivee` → `CoordinationSurveillanceElo.instance.actualiserDepuisElo()` | 1716 | branche `etat == EtatPersistanceElo.persistee` | aucune (dans la branche de succès) |

Le premier hook est **inconditionnel vis-à-vis de `aChangeReel`** : c'est
volontaire et justifié par la déduplication de `AlertService._sentAlertIds`.
Le second ne s'exécute que lorsqu'un ELO a réellement été persisté.

---

## 2. Ce que le hook reçoit réellement

`detecterDansProgramme(List<ZtReunion> reunions)` reçoit
`reunions.isNotEmpty ? reunions : _reunions` (`data_refresh_service.dart:975-979`).

Conséquence mesurée : **la détection ne dépend pas d'une acquisition réseau
réussie à cet instant.** Si `chargerProgramme` rend `[]` pour cause de panne,
`_doRefresh` sort plus tôt (`if (!issue.estReussite) { ... return; }`, l.830-840)
et le hook n'est **pas** atteint — mais dans ce cas `_reunions` conserve la
dernière connaissance valide, et le cycle suivant la réutilise.

Le programme utilisé par la détection est donc toujours le programme **déjà en
mémoire**, jamais un programme re-téléchargé pour les besoins de la
surveillance. Aucune acquisition réseau supplémentaire n'est créée : conforme
à §2.

---

## 3. Chemins d'acquisition du programme journalier — inventaire mesuré

`ZoneTurfService.chargerProgramme` est appelé depuis :

| Fichier | Ligne | Contexte |
|---|---|---|
| `lib/services/data_refresh_service.dart` | 786 | `_doRefresh` (minuterie 15 min + `refresh()` manuel) |
| `lib/services/data_refresh_service.dart` | 1861 | rafraîchissement ciblé d'une date |
| `lib/screens/races_screen.dart` | 67, 70 | listes de courses |
| `lib/screens/home_screen.dart` | 122 | bouton / init de l'accueil via `DataRefreshService.refresh()` |
| `lib/screens/best_bet_screen.dart` | 265 | lecture de cache (`forceRefresh: false`) |
| `lib/screens/conseils_screen.dart` | 187 | lecture de cache (`forceRefresh: false`) |
| `lib/screens/mes_paris_screen.dart` | 270 | lecture |
| `lib/screens/paris_detail_screen.dart` | 96 | lecture |

**Point capital** : le hook de détection n'est présent que dans `_doRefresh`.
Les appels d'écran (`best_bet`, `conseils`, `mes_paris`, `paris_detail`)
passent `forceRefresh: false` et **n'atteignent pas** le hook. Ce n'est
toutefois pas un défaut : `_doRefresh` est déclenché au démarrage
(`DataRefreshService.init()`, `main.dart:183`) et toutes les 15 minutes
(`_startAutoTimer`, l.414-419 → `Timer.periodic(_refreshInterval, ... _doRefresh(force: true))`).
La détection est donc portée par le cycle, pas par l'ouverture d'un écran.

---

## 4. Dépendance à l'ouverture manuelle de l'application — MESURE DÉCISIVE

### 4.1 Ce qui est prouvé

- La détection est déclenchée à `init()` de `DataRefreshService`, appelé par
  `main.dart:183` au démarrage de l'application. Elle ne requiert aucune
  navigation vers un écran de courses.
- Elle est ensuite relancée périodiquement par `Timer.periodic`, tant que
  l'isolate Dart est vivant.

### 4.2 Ce qui est prouvé NÉGATIF (et qui contredit une attente de §4)

**Il n'existe aucun moteur Dart en arrière-plan.**

Mesure : `grep -rn "FlutterEngine|DartExecutor|FlutterCallbackInformation|callbackDispatcher|CallbackHandle" android/app/src/main/kotlin/`
ne rend **aucun résultat** hors `MainActivity.kt:20` et `:122-123`, qui ne
concernent que l'engine de l'activité visible.

Mesure complémentaire : `pubspec.yaml` ne déclare **aucun** plugin
`workmanager`, `flutter_background_service` ou `android_alarm_manager`.

Conséquence : `HippiqueWorker.doWork()` est une coroutine Kotlin exécutée par
WorkManager après la fermeture de l'application. **Elle n'exécute aucune ligne
de Dart.** Le seul moyen pour elle de faire parler Dart est le mécanisme de
file persistée : Dart écrit `hippique_pending_notifs` pendant que l'app est
ouverte, et Kotlin l'écoule ensuite (`envoyerNotificationsPendingFlutter()`,
`HippiqueWorker.kt:316-387`).

**Conclusion : la surveillance ELO en Dart NE fonctionne PAS après fermeture de
l'application.** Elle fonctionne :
- à l'ouverture de l'application (init) ;
- toutes les 15 minutes **tant que l'application reste ouverte** (y compris en
  arrière-plan immédiat, tant que l'isolate survit) ;
- après redémarrage, dès la première ouverture.

Elle ne fonctionne **pas** application tuée. Ce n'est pas une hypothèse, c'est
la conséquence directe des trois mesures ci-dessus.

---

## 5. Conséquence sur la demande de suppression Kotlin (§4)

§4 pose une condition explicite :

> « **Une fois le remplacement Dart démontré**, supprimer les anciens chemins
> Kotlin devenus inutiles, notamment `alerterProgressionEloCheval` et les
> appels à `recupererInfoCourse` exclusivement liés à cette ancienne
> notification. »

**La condition n'est pas remplie.** Le remplacement Dart est démontré
application ouverte, et **non démontré application fermée** (§4.2). Supprimer
`alerterProgressionEloCheval` aujourd'hui supprimerait la **seule** couverture
ELO existante application fermée, sur la base de mon affirmation — c'est-à-dire
sur une hypothèse. Je ne le fais pas.

### 5.1 Défaut mesuré de l'ancien chemin Kotlin (à corriger, pas à supprimer à l'aveugle)

`alerterProgressionEloCheval` (`HippiqueWorker.kt:535-626`) :

1. Lit `flutter.elo_ratings_v2` — clé correcte (déjà corrigée dans une session
   précédente ; `EloService` écrit bien `elo_ratings_v2`).
2. Applique les trois mêmes seuils (variation > 60, nb >= 5, rating > 1600) —
   cohérent avec `surveillance_elo_criteres.dart`.
3. **Émet pour un seul cheval** (`val top = chevauxForts.first()`,
   `chevauxForts.sortByDescending`), alors que le chemin Dart émet pour
   **chaque** cheval surveillé présent au programme. Comportement différent.
4. **Ne vérifie pas que le cheval est partant** d'une course du jour. Il
   cherche le nom dans `hippique_favorites_v1` pour trouver un `nomCourse`, et
   si absent, la notification ne mentionne aucune course. Le chemin Dart exige
   une participation réelle et non commencée.
5. Anti-doublon **incompatible** avec le Dart :
   clé Kotlin `elo_progression_${today}_${nom.take(10)}` écrite dans
   `hippique_notif_sent_v1` ; clé Dart
   `elo::NOM|DISC::$dateStr::R1C1` écrite dans `alert_sent_ids_v1`.
   **Aucun des deux mécanismes ne lit la clé de l'autre.**

**Conséquence mesurée : un même cheval peut produire DEUX notifications ELO le
même jour** — une par le chemin Dart (application ouverte), une par le chemin
Kotlin (cycle WorkManager). C'est précisément la « coexistence définitive de
deux mécanismes susceptibles de produire des notifications ELO en double » que
§4 interdit.

### 5.2 Option présentée, non appliquée (décision utilisateur requise)

**Option A — Unifier vers Dart, accepter la perte de couverture app fermée.**
Supprimer `alerterProgressionEloCheval` et l'appel `recupererInfoCourse` de
`alerterFavorisNonParIes`. Conséquence : plus aucune notification ELO
application fermée. Conforme à « aucun doublon », non conforme à la promesse
implicite de surveillance continue.

**Option B — Conserver Kotlin comme filet, supprimer le doublon par un
anti-doublon croisé.** Kotlin lit `flutter.alert_history_v1` (écrit par
`setStringList`, donc lisible comme JSON) et n'émet pas si un enregistrement
`progressionElo` du même cheval existe pour la date du jour. Conséquence :
couverture conservée, doublon supprimé. Coût : code Kotlin + recompilation
vérifiée.

**Option C — Ne rien changer, documenter le doublon.** Non acceptable au regard
de §4.

Je recommande **B**, mais la décision engage le comportement fonctionnel des
notifications : elle vous revient. Aucune des trois n'est appliquée ici.

---

## 6. Autres points vérifiés dans cette session

- `_addAlert` rend bien `bool` et `signalerProgressionElo` propage ce retour
  (`alert_service.dart:1300-1320`). Anomalie du faux `true` corrigée.
- Le mode Sommeil est appliqué **avant** l'émission
  (`_sendNativeNotification`, `alert_service.dart:1426-1452`) :
  `progressionElo` n'appartient pas à `typesLiesAuDepart`
  (`mode_sommeil.dart`), donc l'issue est `conserverPourLaSortie` →
  `_enfilerNotifPersistee` → la notification est retrouvée par le Worker à la
  sortie de plage. Aucune modification de règle.
- Aucun filtre de favoris / courses suivies ne subsiste dans
  `signalerProgressionElo` (§3 respecté), remplacé par un contrôle d'intégrité
  `numReunion <= 0 || numCourse <= 0`.

---

## 7. Limites techniques réelles

1. L'identité des chevaux dans `elo_ratings_v2` est `NOM_NORMALISÉ|DISCIPLINE`.
   Il n'existe aucun identifiant plus fort. Deux homonymes de même discipline
   sont indistinguables — limite du modèle de données existant, non introduite
   par cette fonctionnalité.
2. La détection est bornée par le programme **déjà chargé**. Un cheval surveillé
   dont la course n'est pas dans le programme en mémoire ne sera pas détecté.
3. Absence de moteur Dart en arrière-plan (§4.2) : limite d'architecture
   préexistante, non créée par ce chantier.
