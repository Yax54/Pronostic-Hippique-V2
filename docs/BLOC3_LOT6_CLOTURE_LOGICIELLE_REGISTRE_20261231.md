# BLOC 3 — LOT 6 : CLÔTURE LOGICIELLE ET REGISTRE DES OBLIGATIONS

**Date :** 31 décembre 2026
**Référence Git du SHA testé :** `ce6bc955776fa2bd2bdf36e952a4dde77dd6ea11`
(TREE `43ed1a2161a33764bfc50b6bdc6c80fa90f67fc3`) — branche `main`.
**Base :** `5ccc28ce0f8b82516bb17574caf07a69ef81d0ec`.
**Nature :** clôture **LOGICIELLE** du LOT 6. Les validations physiques Android restent dues.
**Statut du LOT 6 : CLÔTURÉ LOGICIELLEMENT — REGISTRE PHYSIQUE OUVERT.**

Étiquettes : `[MESURÉ]` lu dans le code ou un journal de cette machine · `[DÉRIVÉ]` calculé
depuis des mesures · `[DÉCLARÉ]` · `[DÉMONTRÉ]` établi par une contre-épreuve ·
`[NON MESURABLE ICI]` `adb`/Gradle résolu indisponibles dans cet environnement.

> **Cette clôture n'est PAS une certification Android.** Aucune validation sur appareil
> n'a été produite. Les lignes « validation physique » du registre restent **DUES**.

---

## §1 — SUITE GLOBALE UNIQUE SUR LE SHA FIGÉ `ce6bc95` [MESURÉ]

`flutter test -r json`, lancé **détaché**, **une seule fois**, sur l'arbre propre.

| Mesure | Valeur |
|---|---|
| **EXIT** | **0** |
| **done.success** | **true** |
| suites (`allSuites`) | **707** |
| `testDone` | **9 694** |
| réussites visibles | 8 727 |
| réussites internes (hors `loading `) | 257 |
| événements virtuels de chargement | 707 |
| **tests ignorés** | **3** |
| **échecs** | **0** |
| **erreurs** | **0** |
| durée | 951 s |
| journal | 13 423 146 octets |
| **SHA-256 du journal** | `3a95a064f8c840ddc0e0df28a895280064d9caa4deb40e0bb6adb273c0876766` |

Somme des quatre catégories = 9 694 = `testDone` (le contrôle de l'outil conclut « OUI »).

### Réconciliation intégrale

| | Référence LOT 4 (`2df177b`) | **`ce6bc95` (vert)** | écart |
|---|---|---|---|
| suites | 701 | **707** | **+6** |
| `testDone` | 9 653 | **9 694** | **+41** |
| visibles | 8 702 | **8 727** | +25 |
| internes (hidden) | 247 | **257** | +10 |
| chargements | 701 | **707** | +6 |
| ignorés | 3 | **3** | 0 |
| échecs / erreurs | 0 / 0 | **0 / 0** | 0 / 0 |

`[MESURÉ]` **L'écart est intégralement expliqué par les 6 nouveaux fichiers de test
A38** (comptage par suite dans le journal) :

| suite | `testDone` |
|---|---|
| `test/bloc3_lot6_a38_migrations_demarrage_test.dart` | 21 |
| `test/bloc3_lot6_a38_depart_reel_test.dart` | 4 |
| `test/bloc3_lot6_a38_depart_reel_r3_test.dart` | 4 |
| `test/bloc3_lot6_a38_depart_reel_r45_test.dart` | 4 |
| `test/bloc3_lot6_a38_depart_reel_r5b_test.dart` | 4 |
| `test/bloc3_lot6_a38_depart_reel_r6_test.dart` | 4 |
| **TOTAL** | **41** |

`21 + 4×5 = 41 = 9 694 − 9 653` et `6 = 707 − 701`. `[DÉMONTRÉ]` **aucune suite perdue**
(diff des ensembles de chemins : +6, −0). `[MESURÉ]` **aucun ignoré nouveau** (3 → 3).

`test/support/harnais_demarrage_reel_a38.dart` est un **fichier de support** : il ne déclare
aucun test et n'apparaît donc pas parmi les 707 suites — c'est conforme.

---

## §2 — A38 : LE DÉMARRAGE RÉEL PROUVÉ PAR ISOLATS [DÉMONTRÉ]

Quatre causes de harnais mesurées, aucune supposée :

1. `_effetsDemarrageEffectues` / `_effetsDemarrageEnCours` sont des variables de **niveau
   module** dans `lib/main.dart` : tous les `testWidgets` d'un même fichier partagent un
   seul isolat, donc un second `app.main()` sort immédiatement. Résolu par **isolation en
   fichiers séparés** (5 fichiers + 1 support).
2. Une `Completer` créée **hors** `tester.runAsync()` ne réveille pas un `await` enregistré
   **dans** la zone. Toute porte est donc **ouverte DANS** la zone.
3. `arbreContient<PronosticHippiqueApp>()` reste vrai après un premier `main()` : la
   condition d'attente d'un 2ᵉ démarrage est donc **explicite** (`condition:`).
4. Un compteur global d'écritures est trop large : la mesure se fait **par clé et par
   contenu**.

Les scénarios de **concurrence**, **reprise après échec** et **absence de double
application** conservent leurs appels successifs ou concurrents **dans le même isolat**.

**Témoins :** 20 (F1–F6, `migrations_demarrage`) + 5 comportementaux
(R.1/R.2, R.3, R.4/R.5, R.5b, R.6) = **25 tests visibles**.
`[MESURÉ]` Groupe ciblé 19 fichiers → **`+141: All tests passed!`, EXIT=0**.
`[MESURÉ]` Les 6 fichiers A38 ensemble → **`+25`**, chacun isolément EXIT=0.

---

## §3 — E10 : CAUSE MESURÉE PUIS CORRIGÉE [MESURÉ]

`'!timersPending'` (binding.dart:1617) n'était PAS un minuteur de production : c'est le
**chien de garde de verrou** que `sqflite_common` arme (10 s) pendant toute lecture SQLite.
Pile mesurée : `SqfliteDatabaseMixin.txnSynchronized` → `DepotSqlite.requeteBruteParametree`
→ `PersistanceT0.relire` → `ProjectionPronosticsService.projeter` →
`SourceProjections.obtenir` → `PontDoublePronostic.charger` →
`_LigneDoubleCompacteState.initState`.

Correction : deux **observateurs de diagnostic purement additifs** dans
`lib/services/source_projections.dart` (`lecturesTerminees`, `aDesLecturesEnVol`) et une
**attente bornée** sur la terminaison effective dans le harnais, sur les **deux temps**
(`pump` simulé + tours réels), suivie d'un drainage du temps simulé **placé après la
preuve**. **Aucune assertion Q.1–Q.8 modifiée, aucun code de production neutralisé.**
`[MESURÉ]` E10 → `+1: All tests passed!`, stable ×2.

---

## §4 — A48 : `proguard-rules.pro` — DEUX RÉSERVES DISTINCTES

### 4.1 Ce qui est mesuré

`android/app/proguard-rules.pro` créé : 107 lignes, 6 661 octets, SHA-256
`7bc87856eaff772cdcee621b30546e02ecd8c5fed873d92d1672dbc845f49224`.
`[MESURÉ]` Aucune règle globale neutralisant l'optimisation : `-dontoptimize`,
`-dontobfuscate`, `-dontshrink` = 0 occurrence ; `-keep class *` = 0 ; `-keep class **` = 0 ;
`-dontwarn` = 0. Les 18 `-keep` sont **nommées et justifiées**, les 6 classes du manifeste y
figurent. `[MESURÉ]` **Aucun `abiFilters`, aucun `splits`** dans `android/` ⇒ une seule APK
universelle, sans restriction d'architecture.

`[DÉRIVÉ par lecture du plugin Flutter]` `FlutterPlugin.kt:268-281` +
`FlutterPluginUtils.kt:34/132-138` + propriété `shrink` **absente** de
`android/gradle.properties` ⇒ `shouldShrinkResources = true` ⇒
`release.isMinifyEnabled = true` (R8 actif) et
`proguardFiles = [proguard-android-optimize.txt, flutter_proguard_rules.pro, proguard-rules.pro]`.

### 4.2 RÉSERVE A48-1 — « Configuration Gradle résolue non mesurée » → `[NON MESURABLE ICI]`

La **configuration Gradle réellement résolue** (évaluation effective par le build) **n'a PAS
été obtenue** dans cet environnement. Trois tentatives, toutes consignées :

| # | commande | issue |
|---|---|---|
| 1 | `./gradlew --offline --init-script /tmp/a48_print.gradle :app:help` | `EXIT=1` — plugin `org.gradle.kotlin.kotlin-dsl:5.1.2` **irrésoluble** hors ligne (cache `~/.gradle/caches` vidé) |
| 2 | même commande sans `--offline` (détachée) | arrêtée à 97 % de disque occupé (1,1 G libres) ; init-script atteignait l'`included build` (`root=gradle`) |
| 3 | init-script corrigé (garde `rootDir.contains('/flutter_app/android')`) | arrêtée à 420 s, disque à **960 M libres (98 %)** ; **aucune** ligne de mesure imprimée |

Cause commune : chaque re-résolution consomme ≈ 1,8 G d'écriture dans `~/.gradle/caches`
alors que le volume ne dispose que de **2,9 G libres au total**. Relancer mettait **en danger
le dépôt et les preuves**. ⇒ **Aucune déclaration de vérifié n'est faite ici.**

### 4.3 RÉSERVE A48-2 — « Validation physique de l'APK encore due » → `[NON MESURABLE ICI]`

La **validation physique** (construction d'une APK release, exécution sur appareil,
vérification que R8 n'a rien retiré d'utile) **reste DUE**. Aucun APK n'a été produit
(interdiction maintenue). Elle suppose un environnement disposant de l'espace disque et
d'un appareil — absents ici.

**Ces deux réserves sont DISTINCTES et ne se recouvrent pas** : A48-1 porte sur la
*lecture de la configuration résolue*, A48-2 sur la *validation sur appareil*.

---

## §5 — REGISTRE DES RÉSERVES PHYSIQUES ANDROID (inchangé, maintenu)

| Réf | Objet | Statut |
|---|---|---|
| A10 | validation physique | **DUE** — `[NON MESURABLE ICI]` |
| A11 | validation physique | **DUE** — `[NON MESURABLE ICI]` |
| A26 | validation physique | **DUE** — `[NON MESURABLE ICI]` |
| A32 | validation physique | **DUE** — `[NON MESURABLE ICI]` |
| A34 | validation physique | **DUE** — `[NON MESURABLE ICI]` |
| A36 | validation physique (7 scénarios) | **DUE** — `[NON MESURABLE ICI]` |
| BT-0 | validation physique | **DUE** — `[NON MESURABLE ICI]` |
| A48-1 | configuration Gradle résolue non mesurée | **`[NON MESURABLE ICI]`** |
| A48-2 | validation physique de l'APK | **DUE** — `[NON MESURABLE ICI]` |

**Le registre des réserves des LOTS 3 et 4 est inchangé.**

---

## §6 — ÉTAT STATIQUE ET GEL

`[MESURÉ]` `flutter analyze` : **87 issues, 0 erreur, 0 warning** (baseline respectée).
`[MESURÉ]` Fichiers gelés (`lib/services/ia_pronostic_engine.dart`,
`moteur_gain_pmu.dart`, `gains_tardifs_regles.dart`, `pubspec.yaml`, `pubspec.lock`) :
**0 diff**. `[MESURÉ]` `git diff --check` : **EXIT=0**.

Fichiers du LOT 6 (commit fonctionnel `ce6bc95`) : 22 fichiers, +3 164 / −395.

---

## §7 — CE QUI N'A PAS ÉTÉ FAIT

- **Aucun APK**, aucune construction Android.
- **Aucun LOT 7, 8 ou 9 engagé.**
- **Aucun nouvel audit général**, aucune réouverture d'une correction acquise.
- **Aucune intervention sur le serveur 5060** ni sur les liens du LOT 4.
- **Aucune modification** du moteur IA, des formules, poids, seuils, apprentissage,
  règles financières.
- **Aucune assertion affaiblie**, aucun skip ajouté, aucun délai fixe pris pour preuve.

---

## §8 — ERRATUM ET CORRECTIF A38 (contrôle indépendant) — commit `a6b2d3f`

### 8.1 Erratum A48 — affirmation inexacte sur « les 6 classes du manifeste »

**L'affirmation du §4.1 ci-dessus est INEXACTE et est rectifiée ici.**

`[MESURÉ]` Dans le manifeste source (`android/app/src/main/AndroidManifest.xml`), les
composants applicatifs **explicitement déclarés** sont **trois** :

- `MainActivity`
- `RacePredictorWidget`
- `BootReceiver`

Les autres classes citées (`HippiqueWorker`, `GainsTardifsArrierePlan`,
`NettoyageCotesObsoletes`) ne sont **pas** des composants déclarés au manifeste :
ce sont des classes internes / internes du `Worker`. Elles figurent bien dans
`proguard-rules.pro`, mais l'affirmation « les 6 classes du manifeste y figurent »
était donc fausse dans sa qualification.

`[DÉCLARÉ]` La présence des règles `-keep` **n'est pas une certification R8** : elle
établit seulement que des règles nommées existent. Aucune validation de
l'exécution après shrinking n'a été obtenue dans cet environnement.
**La réserve A48-1 reste donc DUE** (configuration Gradle résolue non mesurée), et
**A48-2 reste DUE** (validation physique de l'APK). Ces deux réserves sont
distinctes et le restent.

### 8.2 Correctif A38 — trois défauts du contrat, corrigés sur preuve d'exécution

Le contrôle indépendant (base `3c750f2`, 12 contre-épreuves) a démontré trois
défauts du contrat A38 sur les quatre migrations. Chacun a été corrigé **sur les
fichiers de production nommés**, sans affaiblir aucun témoin.

**D1 — source illisible ≠ historique vide.** `QuasiGrosParisService.charger()`
compte désormais les entrées illisibles ; la garde `_derniereErreurLecture != null`
est placée **immédiatement après `await charger()` et AVANT `if (_signaux.isEmpty)`**
dans les trois `migrer*`, et dans `_executerRecalculHistorique()` avant toute
lecture dépendante, mutation RAM ou écriture (`issue = echec` + `detailIssue`,
jamais `rienAMigrer`). `IaMemoryService` expose une issue de lecture **spécifique
à l'historique des pronostics** (`IssueLectureHistoriqueIA`), consommée avant
l'alimentation du dépôt et avant le marqueur ; le blob original est préservé.

**D2 — drapeau refusé en RAM mais absent du disque.** Après un refus
(`setBool` → `false`), le cache du greffon est **réaligné sur le magasin** par
`reload()` (`_resynchroniserCacheDrapeau` / `_drapeauxNonConfirmes`), et la
lecture des marqueurs passe par une **lecture durable** (`_drapeauDejaPose`).
Aucun `resetStatic()` en production, aucune clé recréée à `false`, aucun marqueur
réellement persisté effacé. `charger()` relit le magasin après une lecture en
échec, sans boucle automatique.

**D3 — dépôt cible corrompu écrasé.** `PronosticResultatsRepository` expose
`IssueLectureRepository { vide, valide, partielle, echec }` ; la garde est posée
**AVANT la première mutation de `_items`** dans `ajouterOuRemplacerAvecIssue`,
avec une issue explicite de **non-écriture** (`refuseeDepotIllisible`). Le contrôle
de lecture du dépôt (`causeDepotInexploitable()`) est effectué **avant** le
recalcul partagé QGP et **avant** l'alimentation par la suite IA classique. La
valeur brute originale est préservée ; après réparation réelle, une nouvelle
lecture saine et un rejeu idempotent fonctionnent.

### 8.3 Preuves d'exécution du correctif

`[MESURÉ]` 12 contre-épreuves du contrôle : **+0 −12, EXIT=1** avant correction
(`01_rouge_12_contre_epreuves.log`), **+12, EXIT=0** après correction
(`05_12_contre_epreuves_vertes.log`). Les témoins n'ont pas été modifiés.

`[MESURÉ]` Fichier A38 complet : **+39, EXIT=0** — les 31 témoins antérieurs
**plus 8 témoins G nouveaux** :

| Témoin | Ce qu'il mesure |
|---|---|
| G1 ×3 (`desordre`/`stats`/`types`) | reprise après **réparation réelle** de la source illisible, même isolat, sans reset du cache ; zéro doublon |
| G2 | reprise après **réparation réelle** du dépôt illisible ; blob original préservé ; aucun doublon d'identité |
| G3 | historique **partiellement corrompu** : lecture signalée incomplète, blob intact, aucun drapeau, entrée valide conservée |
| G4 | distinction explicite **vraie absence** (`vide`) vs **lecture échouée** (`echec`) |
| G5 | suite IA : reprise dans le **même isolat** après refus, sans réinitialisation artificielle du cache, zéro doublon |
| G6 | dépôt cible : verrou posé **avant** toute mutation de la RAM, issue explicite de non-écriture |

`[MESURÉ]` Protections ciblées rejouées : **19 fichiers → +157, EXIT=0** ;
E10 + TG69 + TG79 → **+3, EXIT=0** ; restauration/reset et services →
**+45, EXIT=0**.

`[MESURÉ]` `flutter analyze` global : **87 issues, 0 erreur, 0 warning**, et les
87 diagnostics sont **individuellement identiques** à la baseline. Fichiers gelés :
**0 diff**. `git diff --check` : **EXIT=0**.

### 8.4 Ce que ce correctif ne clôt PAS

`[DÉCLARÉ]` Les réserves physiques restent **DUES** et `[NON MESURABLE ICI]` :
A10, A11, A26, A32, A34, A36 (7 scénarios), BT-0, **A48-1**, **A48-2**. Aucun APK,
aucun LOT 7/8/9. La sauvegarde générale Genspark, dont le contenu n'avait pu être
vérifié par le contrôle (403), est **remise** dans la présente livraison.
