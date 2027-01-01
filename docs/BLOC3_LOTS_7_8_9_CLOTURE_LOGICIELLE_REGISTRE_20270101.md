# BLOC 3 — LOTS 7, 8 et 9 — registre de clôture logicielle

**Date :** 1ᵉʳ janvier 2027. **Nature :** ajout documentaire **additif**.
Aucun paragraphe antérieur n'est supprimé ni réécrit. Ce registre ne prononce
aucune clôture : la validation de Yax reste requise avant le LOT 5.

Libellés : `[MESURÉ]` résultat d'exécution obtenu dans cet environnement ;
`[DÉMONTRÉ]` conclusion établie par une contre-épreuve ou un différentiel ;
`[DÉCLARÉ]` engagement ou état non vérifiable ici ; `[NON MESURABLE ICI]`
contrôle impossible sans appareil ou sans accès réseau/Gradle.

---

## §1 — IDENTITÉ GIT DE LA LIVRAISON `[MESURÉ]`

| Élément | Valeur |
|---|---|
| Base distante (`origin/main` avant push) | `d7a55396e58e9c7bc15e2a7e91dd0612325401df` |
| Arbre de la base | `1fc17090c49d6cfd2a6101d216c2150fba6ad639` |
| **Commit fonctionnel** | **`0893f65d6344719b6f68cce9fedda534f2b64c41`** |
| **Arbre fonctionnel** | **`b8a715eea45893b30b47a7285a863e8afa31fc98`** |
| Parent du commit fonctionnel | `39eb6cf81f4ca8700bc6b0751f72ef531afee715` |
| Fichiers suivis (base / livraison) | 2 271 / **2 280** |
| Chemins changés depuis la base | **44** (40 issus des patchs + 4 tests du delta) |

### Arbres par étape `[MESURÉ]`

| Étape | Commit | Arbre | Fichiers | Contrôle |
|---|---|---|---|---|
| LOT 7 | `3f1352d7b147e4ab7516cf43b81afdb8c30ec3a8` | `cb36d81d14bb1517c0c68c5a93c763aa8a12ed94` | 2 273 | `controle_arbres.py 7 3f1352d` — 0 écart |
| LOT 8 | `8e0601f132ed9451ff00980452d7655eafb77565` | `561f3b9458ce52c7710da5e833992f1f0e0048cb` | 2 277 | `controle_arbres.py 8 8e0601f` — 0 écart |
| LOT 9 | `39eb6cf81f4ca8700bc6b0751f72ef531afee715` | `1554ae642fca3a348354e0f77e051096fe6f4eab` | 2 280 | `controle_arbres.py 9 39eb6cf` — 0 écart |
| Delta de clôture | `0893f65d6344719b6f68cce9fedda534f2b64c41` | `b8a715eea45893b30b47a7285a863e8afa31fc98` | 2 280 | `DELTA_ATTENDU.tsv` — identique ligne à ligne |

Chaque lot a été appliqué par `appliquer.sh N index` (`git apply --index
--whitespace=error-all`) après une contre-épreuve rouge, sans branche
secondaire, sans réinitialisation ni réécriture d'historique.

---

## §2 — LES 18 OBLIGATIONS `[MESURÉ]`

Référence : `SUIVI_18.tsv` du kit `GENSPARK_BLOC3_LOTS_7_8_9_d7a5539.zip`.

| Réf. | Lot | État logiciel |
|---|---|---|
| C57-01 | 7 | Affichage adaptatif — 9 témoins `test/bloc3_lot7_formats_test.dart` ; barre de navigation défilable à largeur mesurée par `TextPainter` + `textScaler` (hauteur 78) ; `cadreAdaptatif` / `BandeauLisible` / `LigneFluide` / `CorpsAdaptatif` / `GrilleStatistiques` |
| C57-02 | 8 | Zoom tactile global — `lib/widgets/adaptation/zoom_global.dart` (192 l.) ; 6 témoins dans 3 fichiers (`fenetres`, `gestes`, `overlay`) |
| C64-01 | 9 | Séparateur interdit `<View>` retiré de `race_predictor_widget.xml` — écart XML mesuré avant, `écarts []` après |
| C64-02 | 9 | `RacePredictorWidget`, action système et métadonnée conservés ; `widget_name` ajouté ; rendu sans données |
| C64-03 | 9 | `LinearLayout` + `TextView`, publication texte/taille/visibilité/description |
| C64-04 | 9 | `PendingIntent` explicite/immuable/distinct ; `recevoirWidget` / `livrerWidget` / `_ouvrirWidget` |
| C64-05 | 9 | Alimentation en fin de `_doRefresh`, après T₀, B et clôture ; écoute détachée |
| C64-06 | 9 | Canal `com.racepredictor.predict/widget` conservé ; accusé booléen exigé |
| C64-07 | 9 | `WidgetSnapshot.lire` / `relire` / `stockage` / `expire` / `nonConfirme` |
| C64-08 | 9 | `BootReceiver` conservé ; vue neutre sur ancienne version illisible |
| C64-09 | 9 | Jusqu'à cinq partants des deux sélections |
| C64-10 | 9 | Numéro, rang et `aura.name` transportés ; couleurs jaunes/rouges et description orale |
| C64-11 | 9 | `projection.verrouille` transmis ; « T−10 à vérifier » |
| C64-12 | 9 | Dépôt, cache et découpage de la source commune respectés |
| C64-13 | 9 | `onAppWidgetOptionsChanged` relit les dimensions ; « Agrandir » si trop petit |
| C64-14 | 9 | APK universelle unique ; redimensionnement déclaré |
| C64-15 | 9 | **Procès-verbal par matériel — `[NON MESURABLE ICI]`** |
| A28 | 9 | Ancien point d'entrée public accepte les réunions datées complètes |

`[DÉCLARÉ]` Les 17 obligations hors C64-15 sont satisfaites **au plan logiciel**
(statique, compilation Kotlin, codec JVM, témoins Dart). Elles ne valent pas
validation matérielle.

---

## §3 — CONTRE-ÉPREUVES ET TÉMOINS `[MESURÉ]`

| Lot | Contre-épreuve rouge (code de production avant patch) | Après patch |
|---|---|---|
| 7 | `+1 -8: Some tests failed`, EXIT=1 — débordements `RenderFlex` qualifiés | `+23: All tests passed!` |
| 8 | `+0 -2: Some tests failed`, EXIT=1 — Offset / clé `zoom-retour` | `+59: All tests passed!` |
| 9 | `+0 -6: Some tests failed`, EXIT=1 + écart XML `['View']` | `+43: All tests passed!` |

`[DÉMONTRÉ]` Non-vacuité : les témoins échouent **avant** et réussissent **après**
sur le même code de test, sans assertion neutralisée ni skip ajouté.

---

## §4 — CONTRAT V3 DART → KOTLIN `[MESURÉ]`

`test/bloc3_lot9_*` écrit `charge_dart.json` sous `TRACE_WIDGET`. Le vrai décodeur
Kotlin (`VerifierWidget.kt` + `WidgetSnapshot.kt`) a été compilé hors ligne avec
le compilateur embarqué de Gradle (`kotlin-compiler-embeddable-2.0.21.jar`,
JVM 11), puis exécuté contre le corpus du SHA fonctionnel :

- corpus `dart_v3.json`, SHA-256 `14230c7faa40ff866f95f16d94f4033693eb4f93b1e890f82374a77275480f5c` ;
- sortie : `JVM_EXIT=0` — « OK Dart → Kotlin, ordre IA et PMU, auras, verrou,
  relecture, altération, péremption, T−10 et vide » + « OK 16 charges invalides
  refusées » ;
- JAR `org.json:20240303`, SHA-256 `3cf6cd6892e32e2b4c1c39e0f52f5248a2f5b37646fdfbb79a66b46b618414ed`.

---

## §5 — GROUPE DES 84 SUITES CIBLÉES `[MESURÉ]`

Sur le SHA fonctionnel `0893f65`, `flutter test --no-pub --machine` restreint à
`outils/cibles.txt` :

**EXIT=0 — 84 suites / 863 `testDone` / 726 visibles réussis / 53 internes /
84 chargements / 0 échec / 0 erreur / 0 ignoré.**

`[DÉCLARÉ]` **Ce résultat n'est pas le résultat global** et ne le remplace pas.

---

## §6 — SUITE GLOBALE MACHINE UNIQUE SUR `0893f65` `[MESURÉ]`

Commande unique `outils/verification_finale.sh` ; journal 13 616 455 o, SHA-256
`3679ab826afe9c6db3cbf5826348ba28b346e064b4f1d9a0933953bbc018a745` ;
fenêtre 17:27:41Z → 17:43:52Z (976 s).

| Mesure | Valeur |
|---|---|
| EXIT | **0** |
| `done.success` | **true** |
| Suites annoncées / vues | **713 / 713** |
| `testDone` | **9 757** |
| **Visibles réussis** | **8 782** |
| Internes (`hidden`) | **259** |
| Chargements (`loading …`) | **713** |
| Ignorés | **3** |
| Échecs / erreurs | **0 / 0** |
| Sorties hors JSON | 245 (stderr vide) |

### Réconciliation des identités `[MESURÉ]`

Comparaison en multiset `(intitulé, résultat, ignoré)` hors `loading `, contre
`globale_ebdd6ce.jsonl` (LOT 6, 8 758 visibles) :

- **+24 nouveaux**, **0 disparu**, 0 test renommé hors les 4 fichiers du delta ;
- 8 758 + 24 = **8 782** ;
- les 24 ajouts sont exactement les six nouveaux fichiers de témoins :
  `bloc3_lot7_formats_test.dart` 9, `bloc3_lot8_fenetres_test.dart` 1,
  `bloc3_lot8_gestes_test.dart` 2, `bloc3_lot8_overlay_test.dart` 3,
  `bloc3_lot9_chaine_test.dart` 6, `bloc3_lot9_navigation_test.dart` 3 ;
- les 3 ignorés conservent leurs intitulés exacts : `A26-COEX-2.1 — …`,
  `TG85-n59/60 — …`, `TG85-n63/64 — …`. **Aucun skip n'a été ajouté ni retiré.**

`[DÉRIVÉ]` 9 757 = 8 782 visibles + 3 ignorés + 259 internes + 713 chargements.

### Analyse et Android statique `[MESURÉ]`

- `flutter analyze` : **87 `info`, 0 erreur, 0 avertissement** ; « 87 diagnostics
  info, emplacements et multiplicités identiques » à la ligne de base du kit.
- `controle_android.py` : **8/8 OK**, dont « XML du widget limité aux deux classes
  de cette vue, écarts [] », « références de vues existantes », « deux lignes »,
  « redimensionnement », « cadence de relecture », « clic adressé », « fichier
  dédié + validation », « réception boot ».

---

## §7 — LE DELTA DE CLÔTURE DU 1ᵉʳ JANVIER 2027 `[MESURÉ]`

**Option 1 retenue par Yax.** Le correctif de l'auteur porte **exclusivement sur
quatre tests historiques**, sans aucune correction métier de production.
Patch `CLOTURE_L789.patch`, SHA-256
`03902b1c4f6ca1c983cce88a110dd3c220741ea71882686a29f6bb30abe0f0c6` ;
`DELTA_ATTENDU.tsv` reproduit **à l'identique**.

| Fichier de test | Emplacement | Objet |
|---|---|---|
| `test/v46_f_nav_bar_test.dart` | bloc F-T14, l. 286 | ancêtre défilant réel, glissement réel, vérification que le défilement ne sélectionne rien, puis tap réel → index 10 |
| `test/a6_mes_paris_ecran_reel_test.dart` | classe d'ancrage l. 425 ; sites l. 472–481, 541, 628 | ancre `title: const BandeauLisible(child: Row(children: [` ; interdiction de tout débordement du site titre ; les 5 tolérances historiques hors A6 sont conservées |
| `test/data/connaissances/e4_b4_amorcage_test.dart` | l. 469, comparaison l. 500 | texte attendu du refus A36 avec `builder: cadreAdaptatif … SafeArea … SingleChildScrollView` |
| `test/e10_l3_05_source_unique_projections_test.dart` | l. 120, contrôle l. 151–183 | autorise exactement les 3 expressions `SourceProjections.instance.actualisations` dans `lib/main.dart` ; toute 4ᵉ occurrence échoue |

`[MESURÉ]` Les quatre suites, avant delta : `+40 -10: Some tests failed.`
(`rouge_global_4suites_HEAD.log`, même code sur `39eb6cf`). Sur la base
`d7a5539` : `+50: All tests passed!`. Après delta : **`+50: All tests passed!`,
EXIT=0** (`4_suites.log`).

`[MESURÉ]` **Code d'exécution inchangé par le delta** :
`git diff --exit-code 39eb6cf 0893f65 -- lib android pubspec.yaml pubspec.lock` → EXIT=0.
24/24 protections (dont `pubspec.yaml`, `pubspec.lock`, `ia_pronostic_engine.dart`,
`moteur_gain_pmu.dart`, `gains_tardifs_regles.dart`) exactes.

---

## §8 — FICHIERS GELÉS `[MESURÉ]`

0 diff sur `d7a5539..0893f65` pour : `lib/services/ia_pronostic_engine.dart`,
`lib/services/moteur_gain_pmu.dart`, `lib/services/gains_tardifs_regles.dart`,
`pubspec.yaml`, `pubspec.lock`. `git diff --check` EXIT=0.
`sha256sum --check preuves/protections.log` : **24/24 OK**.

`[DÉCLARÉ]` Aucune modification des formules, poids, seuils, apprentissage,
calibration, ELO, protections T0/T−10, D4, décisions utilisateur, règles
financières, historique/purge ni sauvegardes.

---

## §9 — PREUVES CONSERVÉES

Deux campagnes **séparées, non additionnées** :

1. `PREUVES_BLOC3_L789/` — LOT 7/8/9 : contrôles d'arbres, contre-épreuves rouges,
   journaux d'application, `globale/` (**EXIT=1, 10 échecs** conservé),
   `ECART_CLOTURE.txt`, `rouge_global_4suites_HEAD.log`, `base_4suites.log`.
2. `PREUVES_BLOC3_L789_CLOTURE_DELTA/` — reprise : `kit_delta_integrite.log`,
   `delta.txt` (4 M), `protections.log` (24/24), `4_suites.log`,
   `cibles.jsonl` + `cibles_bilan.log`, `jvm.log`,
   `globale_0893f65d6344719b6f68cce9fedda534f2b64c41/`.

`[DÉCLARÉ]` Le rouge n'est jamais présenté comme du vert et n'est pas effacé.
**Le LOT 9 n'est pas déclaré définitivement clos par ce registre.**

---

## §10 — RÉSERVES ET DÉFAUTS RESTANTS

`[NON MESURABLE ICI]` — **inchangées, distinctes** : A10, A11, A26, A32, A34,
A36 (7 scénarios), BT-0, **A48-1** (configuration Gradle effectivement résolue),
**A48-2** (distribution et validation physique de l'APK), **C64-15** (procès-verbal
par matériel et lanceur), plus les parcours matériels `PARCOURS.tsv` / `SUIVI_18.tsv`.

`[MESURÉ]` `./gradlew --offline :app:tasks` → BUILD FAILED : le plugin
`org.gradle.kotlin.kotlin-dsl:5.1.2` n'est pas résoluble hors ligne. Aucun APK,
aucun build web n'ont été produits à ce jalon.

`[DÉCLARÉ]` **Défaut restant, non élargi** : sur données de test Ahem, l'écran
`Mes paris` chargé conserve deux débordements **préexistants** (en-tête et
ligne mise/type), antérieurs au LOT 7 et non créés par lui. Ils sont classés et
inscrits dans les parcours de réception.

---

## §11 — ORDRE ET PRUDENCE

`[DÉCLARÉ]` L'ordre demeure **7 → 8 → 9 → 5 → 10**. Aucun LOT 5, aucun LOT 10,
aucune APK ne sont engagés. Les services 5060, 5061 et 5062 restent intacts.
**Arrêt après remise à Yax : le LOT 6 et les LOTS 7 à 9 ne sont pas déclarés
clos avant sa validation expresse.**
