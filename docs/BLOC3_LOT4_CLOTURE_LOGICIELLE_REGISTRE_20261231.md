# BLOC 3 — LOT 4 : CLÔTURE LOGICIELLE ET REGISTRE DES OBLIGATIONS

**Date :** 31 décembre 2026
**Référence Git du SHA testé :** `2df177b11aa158690512eb76b7e6404d5de2af3e`
(TREE `7c9da9699fa4cee8fdb7d137f5101bb445db5c1a`) — branche `main`.
**Nature :** clôture **LOGICIELLE** du LOT 4. Les validations physiques Android restent dues.
**Statut du LOT 4 : CLÔTURÉ LOGICIELLEMENT — REGISTRE PHYSIQUE OUVERT.**
**Architecture antérieure ayant servi de base :** `230e157` (témoins de démarrage) et
`95de70e` (mesures A50/H-03/H-11/BT-0/H-09), `ecdf930` (correctif A36),
`d806165` (A36 ③④), `0b791fa` (A36 ②f), `1979813` (A34), `547a5c1` (A32), `f07b42b` (A31).

Étiquettes : `[MESURÉ]` lu dans le code ou un journal de cette machine · `[DÉRIVÉ]` calculé
depuis des mesures · `[DÉCLARÉ]` · `[DÉMONTRÉ]` établi par une contre-épreuve ·
`[NON MESURABLE ICI]` `adb` indisponible dans cet environnement.

> **Cette clôture n'est PAS une certification Android.** Aucune validation sur appareil
> n'a été produite. Les lignes « validation physique » du registre restent **DUES**.

---

## §1 — SUITE GLOBALE UNIQUE SUR LE SHA FIGÉ `2df177b` [MESURÉ]

`flutter test --machine`, lancé **détaché**, une seule fois, sur l'arbre propre.

| Mesure | Valeur |
|---|---|
| **EXIT** | **0** |
| **done.success** | **true** |
| suites (`allSuites`) | **701** |
| `testDone` | **9 653** |
| réussites visibles | 8 702 |
| réussites internes (hors `loading `) | 247 |
| événements virtuels de chargement | 701 |
| **tests ignorés** | **3** |
| **échecs** | **0** |
| **erreurs** | **0** |
| journal | 13 277 854 octets |
| **SHA-256 du journal** | `200d3a1b8394aacadfc003a46ae1c3eb13a3f1723bd1bed682310e3cc8fc2ec0` |

Somme des quatre catégories = 9 653 = `testDone` (le contrôle de l'outil conclut « OUI »).

### Réconciliation intégrale

| | Référence LOT 3 | `230e157` (rouge) | **`2df177b` (vert)** | écart vs `230e157` | écart vs LOT 3 |
|---|---|---|---|---|---|
| suites | 691 | 700 | **701** | +1 | **+10** |
| `testDone` | 9 508 | 9 647 | **9 653** | **+6** | **+145** |
| visibles | 8 575 | 8 697 | **8 702** | +5 | +127 |
| internes (hidden) | 242 | 247 | **247** | 0 | +5 |
| chargements | 691 | 700 | **701** | +1 | +10 |
| ignorés | 3 | 3 | **3** | 0 | 0 |
| échecs / erreurs | 0 / 0 | 1 / 1 | **0 / 0** | −1 / −1 | 0 / 0 |

`[DÉMONTRÉ]` **Aucune suite disparue** : le diff des ensembles de chemins de suites entre
`230e157` et `2df177b` ne donne qu'**une** suite en plus,
`test/bloc3_lot4_a36_admission_main_test.dart`, et **zéro** suite en moins.
`[MESURÉ]` Cette suite unique apporte **6 `testDone`** : 5 visibles + 1 chargement, 0 ignoré.
`9 647 + 6 = 9 653` et `700 + 1 = 701`. L'écart est **entièrement expliqué** par le patch
des témoins, qui ne touche que 3 fichiers `test/` (2 modifiés + 1 nouveau).
`[DÉMONTRÉ]` **Aucun nouvel ignoré** (3 → 3) et aucune assertion métier affaiblie : le patch
ne modifie ni `lib/`, ni `android/`, ni `pubspec*`.

### Journal rouge conservé (ne pas effacer)

`230e157` est **resté rouge** (EXIT=1, 1 échec + 1 erreur) et ce journal est archivé.
Il a révélé deux témoins devenus invalides, corrigés par le patch fourni (§2).
`[DÉCLARÉ]` Aucun simple « relancer pour obtenir du vert » : la cause a été établie, documentée,
puis corrigée par un patch écrit indépendamment.

---

## §2 — LE PATCH DES TÉMOINS (`01_TEMOINS_ADMISSION_A36.patch`) [MESURÉ]

Source : `CORRECTIF_TEMOINS_A36_LOT4_230e157.zip`, 27 652 octets,
SHA-256 `007691425c4073ad2d0ff776f05ab3e52b1bd252a890e9f52771d37ef98804b4`.
`sha256sum -c SHA256SUMS.txt` : **13 fichiers OK**.

| Fichier | Intervention | Empreinte après patch |
|---|---|---|
| `test/data/connaissances/e4_b4_amorcage_test.dart` | E1 : l'assertion trop large sur le premier `runApp(` est remplacée par la vérification stricte du bloc initial (admission native, refus autonome, `return`, unique rendu pré-amorçage) ; les sept assertions d'ordre des consommateurs sont conservées | `f90a7768…c57bc6` |
| `test/e10_l1_22_depart_main_test.dart` | Q : double strict du canal `permissions` pour `attendreMoteurGains` seulement, réponse `true`, exactement une demande observée avant tout consommateur ; aucune assertion historique modifiée ; double retiré en fin de test | `c3af4b41…0a704ec` |
| `test/bloc3_lot4_a36_admission_main_test.dart` | **Nouveau** : 5 témoins négatifs exécutant le vrai `app.main()` | `57e6822f…ce3fb2` |

`lib/main.dart` : empreinte **inchangée** avant/après le patch
`d4ae3bc414c371efc5fd5a209ed651a6cfe5d01df83f7c7a6aff2b5805c1f4d0` `[MESURÉ]`.

### Arbitrage retenu (fourni par le propriétaire)

Le verrou A36 de `main()` reste **avant** `AmorcageRestauration.instance.executer()`.
**Il n'a pas été déplacé après un consommateur.** `MissingPluginException` n'est **pas**
tolérée en production. Aucun contournement de test n'a été introduit dans `lib/`. Le `runApp`
de refus n'a pas été déplacé dans un helper pour tromper un garde de structure.
`[DÉCLARÉ]` Le refus explicite, l'absence de réponse d'autorisation, la réponse nulle ou une
erreur du canal ne permettent jamais un démarrage normal.

### Rejeu des trois fichiers (commande de la consigne)

```
flutter test --no-pub test/data/connaissances/e4_b4_amorcage_test.dart \
  test/e10_l1_22_depart_main_test.dart \
  test/bloc3_lot4_a36_admission_main_test.dart --reporter expanded
```

`[MESURÉ]` → **`00:04 +31: All tests passed!`**, EXIT=0. 31 verts = 25 (E4) + 1 (E10) + 5 (nouveau).

### Analyse statique [MESURÉ]

`flutter analyze` sur le dépôt entier : **87 issues, 87 info, 0 warning, 0 error**.
`[DÉMONTRÉ]` `diff` entre la liste des 87 diagnostics et celle de `230e157` : **vide** —
aucun nouveau diagnostic dans les tests modifiés.

---

## §3 — REGISTRE EXHAUSTIF DES OBLIGATIONS DU LOT 4

### 3.1 Obligations ACQUISES au plan logiciel

| ID | Acquisition logicielle | Preuve | Validation physique |
|---|---|---|---|
| **A31** | Producteurs natifs `HippiqueWorker` filtrés par scope ; `AlertConfigNative` lit `alert_config_v2` ; parité Dart⇄Kotlin | `f07b42b` + `bloc3_lot4_a31_*` (5 suites, 57 tests) | **DUE** |
| **A32** | Préfixe de stockage unifié ; les six clés échangées | `547a5c1`, `bloc3_lot4_a32_prefixe_stockage_test.dart` (13), G14 JVM 155 assertions | **DUE** |
| **A34** | Propriétaire unique de la file : `return emissionConfirmee \|\| entreeEnFilee != null;` (`alert_service.dart:2883`) ; `_reservations` en mémoire seule | `1979813`, `bloc3_lot4_a34_proprietaire_file_test.dart` (13) | **DUE** |
| **A36** | Chaîne financière non réentrante (`ServiceGainsTardifs.executerCycle`) ; verrou OS `FileChannel.tryLock` (`ProprietaireMoteurGains`) ; barrière de vidange native (`BarriereStockageMoteur`, `JniStockageMoteur`, `MoteurProtegeGains`) ; garde `premierPlanConnu` **remplacée** par la présence effective des moteurs UI ; `cible` de notification jamais devinée (`NotifCodec.kt`) | `ecdf930` (correctif), `230e157` (correctif final), harnais 3 + 29 + 19 = **51 assertions, 0 échec**, compilation Kotlin/Java réelle BUILD SUCCESSFUL, 18 assertions V2 + contre-épreuve 7 échecs | **DUE** |
| **A50** | `USE_EXACT_ALARM` **conservée** — son inutilité n'est pas démontrée (WorkManager 2.9.0 appelle `setExact`) | manifeste fusionné debug, `P-1` du mesurage | **Mesure seule** |
| **H-03** | `verifierCotesChute` : **0 occurrence de code** ; la clé `alert_cote_chute_notifies_v1` n'a plus de producteur Dart et ne survit que dans un nettoyeur Kotlin qui la supprime | 6 tests de balayage, `mandat3112_*` | — |
| **H-11** | `_resetEnCours` libérée dans `finally` — mesuré après **réussite**, **échec** (`StateError`) et **reprise** sur le chemin réel `BackupService.reinitialiserComplet()` | 4 tests H11-1…H11-4 | — |
| **BT-0 / A33** | 6 identifiants de canaux, 5 créations dans le Worker + 1 dans `MainActivity`, `IMPORTANCE_HIGH` sur `depart` et le canal principal, 1 canal vibrant, motifs inchangés, 12 catégories routées + filet | 7 tests BT0-1…BT0-7 | **Mesure seule** — aucun canal ni vibration modifié |
| **H-09** | 201 identifiants : RAM 201 / disque 200 (`take(200)`) / historique 50 ; au rechargement RAM = 201 par réconciliation d'historique (RAM et disque divergent d'une unité) ; le 201ᵉ est refusé tant que l'historique le porte, réémissible sinon | 6 tests H09-1…H09-6 | **Mesure seule** — plafond et ordre non modifiés |

### 3.2 Arbitrages RÉSERVÉS au propriétaire (non tranchés ici)

| ID | Question laissée ouverte | État |
|---|---|---|
| **A50** | Retirer ou conserver `USE_EXACT_ALARM` : le retrait ferait échouer le chemin `AlarmManager.setExact` de WorkManager 2.9.0. **Décision réservée.** | Mesure faite, aucune modification |
| **BT-0** | Faut-il un canal vibrant supplémentaire, ou un motif unifié ? **Aucune décision prise.** | Mesure seule |
| **H-09** | Le plafond `take(200)` et la divergence RAM/disque d'une unité : faut-il corriger, et comment ? **Aucune décision prise.** | Mesure seule |

### 3.3 VALIDATIONS PHYSIQUES ENCORE DUES — registre OUVERT

`[NON MESURABLE ICI]` Aucune de ces lignes n'est réalisée. **Ne jamais les présenter comme
acquises.** `adb` est indisponible dans cet environnement.

**A36 — 7 scénarios Android d'origine (périmètre intégralement conservé) :**
1. application **jamais ouverte** depuis le reboot, Worker avec un vrai ticket → calcul par le vrai service, identité exacte, indépendance d'un second ticket et des deux journées ;
2. UI en vie → Worker refusé pour les gains, programme normal inchangé ;
3. **UI réellement détruite / PID inchangé** (contrôle non vacant) → « fermeture demandée », « stockage drainé et moteur détruit », puis un vrai Worker admis ;
4. ouverture de l'UI pendant la vidange, rotation, fermeture avec écriture engagée puis véritable reprise ;
5. **deux `FlutterEngine` créés mais un seul propriétaire du stockage** ; jamais de relecture/écriture du nouvel engine avant clôture native précédente ; refus des écritures tardives ;
6. arrêt brutal pendant écriture → reprise du fichier de verrou **sans suppression**, persistance du verdict et des marqueurs, **pas de réapplication financière** ;
7. refus natif puis reprise, restauration suspendue, résultats OFF sans modification du verdict, notification du **ticket exact** et non du voisin ; clic sur cette notification.

**Autres validations physiques :**

| ID | Objet | État |
|---|---|---|
| **A10** | Version installée lue par le canal natif | **DUE** |
| **A11** | Comportement en sommeil Android | **DUE** |
| **A26** | Paris saisis sur appareil | **DUE** |
| **A32** | Préfixe de stockage sur appareil | **DUE** |
| **A34** | Propriétaire unique de la file sur appareil | **DUE** |
| **BT-0** | Canaux et vibrations tels que réellement affichés par Android | **DUE** |

### 3.4 Limite explicite, à ne pas masquer

`[DÉCLARÉ]` **Aucune garantie de délai** si le greffon ne répond jamais. Un `destroy` en échec
conserve le verrou : c'est un **refus sûr**, et non une reprise garantie. La reprise normale
dans un même processus est rendue *possible* par la barrière de vidange ; sa preuve matérielle
reste à établir. On ne rend pas une admission dangereuse pour satisfaire un chronomètre.

`[DÉCLARÉ]` La preuve JVM porte sur le **Java de production** et sur le montage de ses
adaptateurs, avec des doubles **explicitement identifiés** ; ce n'est pas une exécution du SDK
Android réel. Les doubles vivent dans `tool/harnais_a36/doubles` et ne doivent **jamais** être
copiés dans `android/app/src/main`.

---

## §4 — DOCUMENTATION ADDITIVE ET PORTÉE DE CETTE CLÔTURE

- Ce document est **additif** : il ne modifie aucun document antérieur.
- Aucune règle métier, aucun barème, aucune formule IA, aucun canal, aucun plafond, aucun
  stockage n'est touché par cette clôture documentaire.
- `[MESURÉ]` Les arbres `lib/`, `test/`, `android/`, `pubspec.yaml`, `pubspec.lock` du commit
  documentaire sont **identiques** à ceux du SHA testé `2df177b` — le commit de documentation
  ne contient que des fichiers `docs/`.
- Aucun APK n'a été produit. Le LOT 6 **n'est pas ouvert**.

**Dernière ligne droite restante : la validation Android sur appareil, à regrouper en une
séance physique.** Elle seule pourra faire passer les six lignes du §3.3 de « DUE » à
« réalisée » ; aucune extrapolation n'est autorisée.
