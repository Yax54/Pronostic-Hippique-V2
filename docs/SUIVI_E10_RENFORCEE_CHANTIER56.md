# É10 RENFORCÉE — TABLEAU DE SUIVI ÉVOLUTIF

**Chantier** : 56 — BLOC 1 — LOT 4
**Document référencé par** : `docs/FEUILLE_DE_ROUTE_GENERALE.md`, **§33**
(rectification du 11/12/2026 : cet en-tête citait « §32.13 », section qui
n'existe pas — §32 s'arrête à §32.12)
**Ouverture** : 11 décembre 2026
**Branche** : `main` (unique)
**Référence initiale** : HEAD `29fd35e281827781d7668dae8edde7bda9ba9ec1`,
TREE `b981a9f14171789f14f2a08fc8793e8b076a9631`, 622 commits, 1472 fichiers,
5955 tests réussis, 0 échec, 1 skip historique `A26-COEX-2.1`.

---

## AVERTISSEMENT MÉTHODOLOGIQUE — À LIRE AVANT TOUTE LIGNE DU TABLEAU

Ce document n'est **pas** une feuille de route. Il ne crée aucune priorité, ne
remplace aucun arbitrage et n'engage aucun chantier. Il consigne, pour chaque
exigence d'É10, **ce qui est réellement démontré** et **ce qui ne l'est pas**.

Trois règles gouvernent chaque ligne :

1. **La présence d'un composant ne démontre pas son fonctionnement.** Un
   service qui existe, un import, un commentaire affirmatif ou un test unitaire
   vert ne suffisent jamais à déclarer une exigence conforme.
2. **Une exigence n'est « CONFORME ET DÉMONTRÉ » que si une contre-épreuve
   exerce le parcours réel jusqu'au consommateur final** — et si cette
   contre-épreuve échoue quand le mécanisme est cassé. Cette seconde condition
   est celle qui manquait au commit `d0b5859` : 5937 tests verts et quatre
   défauts D1 à D4 non détectés.
3. **Aucun statut n'est attribué par défaut.** Le statut initial d'une ligne que
   personne n'a encore éprouvée est `À VÉRIFIER` — jamais `CONFORME`.

**Étiquetage systématique** : `[MESURÉ]` (observé dans ce dépôt, avec journal),
`[DÉRIVÉ]` (conséquence logique d'un fait mesuré), `[DÉCLARÉ]` (affirmé par un
document antérieur, non revérifié), `[HYPOTHÈSE]` (non établi),
`[NON MESURABLE]` (hors de portée de l'environnement actuel).

---

## LES HUIT STATUTS

| Statut | Signification exacte |
|---|---|
| `CONFORME ET DÉMONTRÉ` | Une contre-épreuve exerce le parcours réel jusqu'au consommateur, et échoue si le mécanisme est cassé. Journal conservé. |
| `CONFORME PAR LECTURE DU CODE UNIQUEMENT` | Le code fait ce qu'il faut, mais aucune contre-épreuve ne l'a mis en défaut volontairement. Preuve insuffisante pour clore. |
| `À VÉRIFIER` | Rien n'a encore été mesuré. Statut par défaut de toute exigence non instruite. |
| `ANOMALIE DÉMONTRÉE` | Un écart au contrat est reproduit par une contre-épreuve qui échoue. |
| `CORRECTION EN COURS` | Une anomalie démontrée est en cours de correction. Une seule à la fois. |
| `CORRECTION VALIDÉE` | La correction est en place, la contre-épreuve initiale passe, et la non-régression est mesurée. |
| `VALIDATION ANDROID RÉELLE NÉCESSAIRE` | Le comportement dépend d'un dispositif Android absent de cet environnement. Non démontrable ici. |
| `NON MESURABLE DANS L'ENVIRONNEMENT ACTUEL` | L'exigence porte sur un dispositif inaccessible (réseau PMU réel, appareil physique, campagne de 10 jours). |

**Aucun statut ne peut être attribué à une exigence dont la ligne n'a pas été
renseignée.** Une ligne laissée vide vaut `À VÉRIFIER`.

---

## LES 19 CHAMPS OBLIGATOIRES

Chaque ligne du registre porte les 19 champs suivants, dans cet ordre :

| # | Champ | Contenu attendu |
|---|---|---|
| 1 | `Référence` | Identifiant unique et stable (E10-xx) |
| 2 | `Lot` | LOT 1 / LOT 2 / LOT 3 / NON-RÉGRESSION |
| 3 | `Étape historique` | Étape de la feuille de route d'origine (E1C, E5, E9, R16…) |
| 4 | `Exigence d'origine` | La phrase de l'exigence, citée |
| 5 | `Mécanisme de production` | Le code qui réalise l'exigence |
| 6 | `Producteurs de données` | Qui écrit la donnée consommée |
| 7 | `Consommateurs` | Qui lit le résultat, jusqu'au bout |
| 8 | `Fichiers et lignes` | Chemins et numéros de ligne |
| 9 | `Raccordements réels` | Le lien effectif producteur → consommateur |
| 10 | `État actuel` | Ce qui est vrai aujourd'hui, factuellement |
| 11 | `Preuves disponibles` | Journaux, tests, mesures existants |
| 12 | `Contre-épreuves existantes` | Tests qui éprouvent le parcours |
| 13 | `Insuffisances des preuves` | Ce que ces preuves ne démontrent **pas** |
| 14 | `Investigation restante` | Ce qu'il reste à mesurer |
| 15 | `Correction nécessaire` | Oui / Non / À déterminer |
| 16 | `Résultats des tests` | Mesures brutes, avec journal |
| 17 | `Limites résiduelles` | Ce qui restera non démontré, même après |
| 18 | `Statut de validation` | L'un des huit statuts |
| 19 | `Étiquettes` | MESURÉ / DÉRIVÉ / DÉCLARÉ / HYPOTHÈSE / NON MESURABLE |

---

## REGISTRE — LES SEPT POINTS INSCRITS

### E10-01 — Validation numérique de `identiteDepuisContenu()`

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-01** |
| 2 | Lot | LOT 1 (socle de persistance) — consommé par LOT 3 |
| 3 | Étape historique | E1-B / ARB-46 ; défaut relevé à l'inspection du ZIP R16 |
| 4 | Exigence d'origine | « Les valeurs numériques représentant des entiers exacts admissibles doivent rester acceptées. Les valeurs fractionnaires doivent être refusées et ne doivent jamais être tronquées ou arrondies pour produire une identité réelle. » |
| 5 | Mécanisme de production | `identiteDepuisContenu(String)` — convertit `reunion`/`course` d'un `contenu` conservé en `IdentiteCoursePmu` |
| 6 | Producteurs de données | `DepotPronosticsExternes` (`:140` `final int reunion`, `:364-366` écriture) ; `DepotSqlite` (`:1570` `'reunion': reunion`, `'course': course` — types `int`) |
| 7 | Consommateurs | **7 appels en production, dans 4 fichiers** `[MESURÉ]` (inventaire refait au grep, 11/12/2026) : ① `PurgePronosticsSqlite._identiteDepuisCandidat` → `purge_pronostics_sqlite.dart:1696` ; ② `ChaineFinanciereOfficielle.raccorderResultatOfficielCourse` → `:1075` ; ③ `ChaineFinanciereOfficielle._raccorderAvecTexte` → `:1236` ; ④ `ChaineFinanciereOfficielle.raccordementHistoriqueSurPreuves` → `:1946` ; ⑤ `ChaineFinanciereOfficielle.raccordementHistorique` → `:2105` ; ⑥ `ConservationComparativeT0._existeResultatOfficielPour` → `conservation_comparative_t0.dart:1185` ; ⑦ `StatistiquesComparatives.construireIndexIdentites` → `statistiques_comparatives.dart:1050`. **Correction d'une erreur du rapport antérieur**, qui annonçait 7 appels dans 5 fichiers et n'en énumérait que 4. |
| 8 | Fichiers et lignes | `lib/services/chaine_financiere_officielle.dart:785-902` (R16 : `:797-798`) ; corps de la fonction : l.785 à l.902 après E10-01-b |
| 9 | Raccordements réels | `SELECT contenu FROM pronostics` → `identiteDepuisContenu(contenu)` → `cleCourseIdentite` → `ResolutionIdentitePmu` → `arriveeOfficiellePourIdentite` → statistiques et simulations |
| 10 | État actuel | **CORRIGÉ — DEUX DÉFAUTS DISTINCTS, DEUX CORRECTIONS.** ① **E10-01 (commit `6acb4d3`)** : la troncature `.toInt()` est remplacée par un contrôle `isFinite` + intégralité. ② **E10-01-b (non commité au moment de la rédaction)** : ce premier contrôle **ne suffisait pas** — `[MESURÉ]` `(1e20).toInt()` **SATURE** à `9223372036854775807` au lieu de lever. Ajout d'une borne de capacité `-2^63 ≤ v < 2^63` sur `numReunion` et sur `numCourse`. **Statut courant : `CORRECTION VALIDÉE`** (les deux corrections, mesurées). |
| 11 | Preuves disponibles | Avant toute correction : `journaux/E10_INV1_AVANT_CORRECTION.log` (6558 o, SHA-256 `c92bb6a3…650988`) ; `journaux/E10_INV1_BOUT_EN_BOUT_AVANT.log` (2633 o, SHA-256 `7c8f954b…65341e`). Contre-épreuves de capacité avant E10-01-b : `journaux/E10_INV1B_AVANT_CORRECTION.log` (3193 o, SHA-256 `0ab1c358837e2ffb8ee633f804d72892dbcd14b80145d3589bacae83a114ecc6`). Après : `E10_INV1B_APRES_CORRECTION.log`, `E10_27_HISTORIQUES_APRES_INV1B.log`, `E10_BOUT_EN_BOUT_APRES_INV1B.log`. Mutation de contrôle : `MUTATION_E10_01_B.log` (**6** tests détectent l'ancien contrôle) et `MUTATION_E10_01_C.log` (**7** tests, avec ID-39). Final : `E10_40_CONTRE_EPREUVES_FINAL.log`, `E10_CONSOMMATEURS_FINAL.log`, `SUITE_E10_INV1B_20261211_185135.log` (13 020 087 o, SHA-256 `eba75f05a1253f92b1ba42c878ccbb4591285c31355629e25008fe5946e66ed3`). |
| 12 | Contre-épreuves existantes | `test/services/e10_inv1_identite_numerique_test.dart` (**23** tests, ID-1 à ID-23) ; `test/services/e10_inv1_bout_en_bout_test.dart` (**6** tests : ID-24 à ID-27, ID-37, ID-38) ; `test/services/e10_inv1b_capacite_numerique_test.dart` (**10** tests, ID-28 à ID-36 + ID-39). **39 tests permanents** `[MESURÉ]`. |
| 13 | Insuffisances des preuves | Les deux producteurs **déclarés** passent des `int` : le chemin fractionnaire n'est **pas atteint** par eux. La faille est une lacune de robustesse à la frontière de désérialisation (contenu corrompu, base éditée, futur producteur). **Aucun contenu fractionnaire réel n'a été observé en production.** S'y ajoute une **limite non corrigeable ici** : la perte de précision de `jsonDecode` elle-même (`7.0000000000000001` et `6.9999999999999999` rendent tous deux `7.0`), mesurée par ID-35/ID-36. |
| 14 | Investigation restante | Aucune sur le périmètre E10-01 : les cinq catégories exigées au §2 sont désormais mesurées séparément (non finie / fractionnaire / entière exactement représentable / finie hors capacité `int` / perte de précision au décodage). La possibilité qu'un producteur réel écrive un `double` reste `[HYPOTHÈSE]` non tranchée — hors périmètre. La perte de précision du décodeur est **soumise à décision utilisateur** (§4 de la consigne l'interdit sans arbitrage). |
| 15 | Correction nécessaire | **Oui — RÉALISÉE EN DEUX TEMPS** (E10-01 puis E10-01-b) ; aucune troisième correction nécessaire après mesures `[MESURÉ]`. |
| 16 | Résultats des tests | **Avant E10-01** : `+14 −9` dans `e10_inv1_identite_numerique_test.dart` (ID-3, ID-4, ID-5, ID-6, ID-10, ID-20, ID-21, ID-22, ID-23) et `+1 −3` dans `e10_inv1_bout_en_bout_test.dart` (ID-24, ID-25, ID-27), soit **`+15 −12`** sur les deux journaux ; `+27 −0` après E10-01. **Avant E10-01-b** : `+5 −4` (`E10_INV1B_AVANT_CORRECTION.log`) ; `+9 −0` après. **État final** : 39 contre-épreuves `+39 −0` ; consommateurs + CP-1 à CP-18 `+136 −0` ; **suite complète `18:11 +5993 ~1: All tests passed!`, `EXIT=0`, 1 100 s**. |
| 17 | Limites résiduelles | ① La correction ne borne **pas** `numReunion` au-delà de la capacité `int` : une réunion 10 000 reste « valide » au sens de `estValide` — borner serait une **nouvelle règle métier**, non autorisée (ID-11, ID-33). ② La borne `v < 2^63` rend `9223372036854775807.0` **indistinguable** de `2^63` (mesuré : les deux valent le même `double`) : sous forme **double** il est refusé, sous forme **entière** il est accepté (ID-32, ID-34, ID-39). Aucune valeur n'est inventée dans un cas comme dans l'autre. ③ La perte de précision du décodeur JSON n'est **pas** corrigée (ID-35, ID-36). |
| 18 | Statut de validation | **`CORRECTION VALIDÉE`** — statut **courant**, unique et non ambigu. Historique conservé ci-dessous (§« Historique des statuts de la ligne E10-01 »). |
| 19 | Étiquettes | `[MESURÉ]` reproduction du défaut et de sa conséquence ; `[DÉRIVÉ]` chaîne de conséquence ; `[DÉCLARÉ]` types `int` des producteurs (lus dans le code) |

**Détail de la démonstration (ID-24 / ID-25 / ID-27)** `[MESURÉ]` :

Une seule ligne insérée dans la table réelle `pronostics`, portant
`{"dateCourse":"2026-12-10","reunion":7.5,"course":14}`. Aucune ligne ne décrit
la réunion 7. Résultat en R16 :

- `identiteDepuisContenu` rend `IdentiteCoursePmu` de `courseKey`
  **`R7C14_10122026`** — l'identité exacte de la vraie course ;
- `cleCourseIdentite` rend **`ci_a2be01ff2eb2d0b5`** — la clé canonique de la
  vraie course ;
- `construireIndexIdentites` produit **une course candidate** `ci_a2be01ff2eb2d0b5`
  alors que la base ne contient aucune ligne décrivant la réunion 7 ;
- `arriveeOfficiellePourIdentite` rend l'arrivée officielle de la vraie course.

**Conséquence** `[DÉRIVÉ]` : une ligne qui ne désigne **aucune course réelle**
était indiscernable d'une vraie course pour les statistiques comparatives et les
simulations financières. La protection `ambigu` de `ResolutionIdentitePmu` était
**inopérante** : les deux identités étant égales, le `Set` les fusionnait sans
signaler d'ambiguïté ni de contradiction.

**Second défaut, distinct, mesuré** `[MESURÉ]` (ID-10) : `jsonDecode`
d'un contenu portant `1e400` rend `Infinity` (débordement, JSON valide), et
`(1e400).toInt()` **lève** `UnsupportedError`. Un contenu simplement conservé
**interrompait** donc le parcours appelant au lieu de rendre `null`.

**Troisième défaut, distinct, mesuré — E10-01-b** `[MESURÉ]` : les deux
contrôles `isFinite` + intégralité **ne démontraient pas** la capacité de `int`
à représenter la valeur. En Dart, `(1e20).toInt()` **ne lève pas** : il
**SATURE** à `9223372036854775807`. Huit contenus distincts (`1e19`, `1.5e19`,
`2e19`, `1e20`, `1e30`, `1e308`, `9223372036854775808`, `12345678901234567890`)
rendaient donc **la même** `courseKey` `R9223372036854775807C14_10122026` et la
même clé canonique `ci_7d2510698071a5ec` — exactement la collision que
l'exigence interdit. Corrigé par une borne de capacité `-2^63 ≤ v < 2^63`
appliquée aux **deux** champs.

### Historique des statuts de la ligne E10-01

`[MESURÉ]` Le §7 de la consigne exige qu'une exigence ait **un statut courant
non ambigu** sans perdre l'historique de ses statuts antérieurs. Voici cet
historique, dans l'ordre chronologique des mesures.

| Date | Statut | Motif de la transition | Référence |
|---|---|---|---|
| 10/12/2026 (R16) | `ANOMALIE DÉMONTRÉE` | Troncature `.toInt()` reproduite : un contenu `7.5` produit l'identité de la vraie course | `E10_INV1_BOUT_EN_BOUT_AVANT.log` |
| 11/12/2026 | `CORRECTION EN COURS` | Contrôle `isFinite` + intégralité en cours d'écriture | — |
| 11/12/2026 | `CORRECTION VALIDÉE` (provisoire) | `+27 −0` après E10-01 ; **insuffisant** : la capacité `int` n'était pas démontrée | `E10_INV1_APRES_CORRECTION.log` |
| 11/12/2026 | **`CORRECTION VALIDÉE`** (courant) | E10-01-b : saturation mesurée puis corrigée ; `+9 −0`, 27 historiques `+27 −0`, bout-en-bout `+6 −0`, mutation détectée par 6 puis 7 tests, **suite complète `+5993`** | `SUITE_E10_INV1B_20261211_185135.log` |

**Statut courant unique : `CORRECTION VALIDÉE`.** L'`ANOMALIE` de R16 n'est
**pas** effacée : elle est l'**état historique** de cette même ligne, et c'est
elle qui justifie la correction. Les deux catégories ne se contredisent pas —
elles se succèdent, et le tableau ci-dessus porte la succession.

> **Note de cohérence (§7)** : `E10-L1-09` (protections contre les collisions)
> portait `ANOMALIE DÉMONTRÉE en R16`. Ce libellé a été précisé ci-dessous de
> façon à **ne plus pouvoir être lu comme un état courant** : il est désormais
> libellé comme **état historique**, avec renvoi au statut courant d'E10-01.

---

### E10-R1 — RÉSERVE : précision du décodage JSON (à ne pas oublier à la clôture d'É10)

`[MESURÉ]` (ID-35, ID-36, `journaux/E10_02_39_CONTRE_EPREUVES_E10_01.log`).
Quatre faits à ne pas confondre :

| Fait | Statut |
|---|---|
| Conversions numériques effectuées **par** `identiteDepuisContenu()` (fractionnaire, non fini, hors capacité `int`) | **Protégées** — E10-01 et E10-01-b, `CORRECTION VALIDÉE` |
| Perte de précision **antérieure** à l'exécution de la fonction : `jsonDecode('7.0000000000000001')` et `jsonDecode('6.9999999999999999')` rendent tous deux `7.0` | **Non corrigée** — la fonction reçoit `7.0` et ne peut rien distinguer |
| Conséquence **démontrée** | Un contenu portant `7.0000000000000001` produit l'identité `R7C14` (ID-35). Seuil mesuré : `7.000000000000001` reste distinct et est refusé |
| Conséquence sur les **données réelles de production** | `[HYPOTHÈSE]` nulle tant que les producteurs écrivent des `int` (`DepotPronosticsExternes:140`, `DepotSqlite:1570`, lus dans le code) ; `[NON MESURABLE]` sur des données importées ou restaurées, non observées ici |

**Recommandation en vigueur** : ne pas réécrire la désérialisation. **Aucune
modification de ce mécanisme n'a été faite.** La pertinence de protections
supplémentaires est à examiner lors des contrôles des **frontières
d'acquisition, d'importation et de restauration** (E10-L1-15, E10-L1-21), puis
à soumettre à l'utilisateur. Cette réserve reste **ouverte**.

---

### E10-02 — RÉSERVE 2 : portée réelle de CP-18 et identités valides contradictoires

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-02** |
| 2 | Lot | LOT 3 (statistiques comparatives) — mécanismes du LOT 1 (identités, résultats officiels, purge, conservation) |
| 3 | Étape historique | R16 — CP-14 à CP-18 ; É1-B (raccordement) ; É1-C (purge) ; É7 (conservation) |
| 4 | Exigence d'origine | « Vérifier si CP-18 démontre effectivement le traitement de deux identités valides mais contradictoires. Ne pas confondre : une identité invalide, une identité non résolue, deux identités valides désignant des courses différentes. » — « Démontrer qu'une contradiction d'identité ne conduit pas à attribuer silencieusement le résultat officiel d'une autre course. » |
| 5 | Mécanisme de production | ① `construireIndexIdentites` (`statistiques_comparatives.dart:1021-1087`) : la clé `ci_` est **calculée depuis l'identité rangée sous cette clé** (`:1052`, `:1064`). ② `ResolutionIdentitePmu.resolution` (`:607-622`). ③ Rapprochement exact `identiteLigne != identite` (`chaine_financiere_officielle.dart:1083` et `:1243`). ④ `ResultatOfficielRepository.entreePourIdentite` (`resultat_officiel_repository.dart:669-674`) : lecture **par clé de stockage**. |
| 6 | Producteurs de données | Source ① `pronostics.contenu` (seul écrivain : `DepotPronosticsExternes.conserver:385`) ; source ② `ResultatOfficielRepository` (`enregistrer:698`, `restaurerDepuisBackup:937`, chargement `:581`) |
| 7 | Consommateurs | Panneau (`statistiques_comparatives_panel.dart:438-462`, `:672-680`, `:899-910`) ; `arriveeOfficiellePourIdentite` ; `simulerPari` (`:1780`) ; raccordement (`raccorderResultatOfficielCourse`, `raccorderResultatOfficielDejaObtenu`) ; purge (`purge_pronostics_sqlite.dart:1385-1470`, `:1526-1560`) ; conservation (`conservation_comparative_t0.dart:1162-1201`) |
| 8 | Fichiers et lignes | Ceux des champs 5 à 7 ; CP-18 : `test/services/l3_e9_d1_d4_panneau_raccordement_test.dart:1915-1943` |
| 9 | Raccordements réels | `[DÉRIVÉ, lecture]` Deux identités valides distinctes ne partagent une clé d'index que par collision du condensé (SHA-256 tronqué à 64 bits). Les branches `ambigu` et `contradictoire` ne sont atteintes par **aucun** chemin de production : `contradictoire` n'est posé que si `!id.estValide`, or les deux sources ne livrent que des identités valides (`construire`/`depuisCourseKey` rendent `null` sinon). La protection effective est **structurelle**. |
| 10 | État actuel | **CP-18 ne traite pas le cas.** `[MESURÉ, lecture]` ses 4 assertions portent sur une date inexistante, un contenu sans composantes, et une clé cherchée dans un index **vide**. Aucune identité valide n'y est construite ; son commentaire d'en-tête (« une contradiction n'écrase pas une résolution légitime ») **n'est pas éprouvé**. **Index, résolution, raccordement, purge et conservation : conformes** pour deux identités valides distinctes (IC-1 à IC-5, CE2.e). **Stockage L1 lu par clé : NON conforme** — voir E10-08. |
| 11 | Preuves disponibles | `journaux/E10_02_IC_FINAL.log` ; `E10_02_CONSOMMATEURS.log` ; `E10_02_CONSERVATION_CE2E.log` ; `SUITE_E10_02_20261211_221433.log` ; `journaux/preuves_e10_02/` (sondes, 7 mutations avec diff et journal) ; `tool/journaux/e10_02_ce_anomalies_test.dart.txt` et son journal |
| 12 | Contre-épreuves existantes | Réutilisées : CP-14, CP-15, CP-16, CP-17 ; `chantier56_e1` cas 11, 13, 19 ; `l2_e2_adaptateur_identite` D8, D9 ; ID-26. Ajoutées : `test/services/e10_02_identites_contradictoires_test.dart` (IC-1 à IC-5) ; `l3_e7_conservation_test.dart` CE2.e |
| 13 | Insuffisances des preuves | Avant cette intervention : **aucun** test ne citait `ambigu` ni `contradictoire` (`git grep` sur HEAD : 0) ; CP-15/CP-16 ne publient qu'**un** résultat (preuve de non-héritage, pas de non-échange) ; aucun test ne plaçait de pronostics voisins sur le second site de rapprochement (`:1243`). Mutations M1 et M7 : suite existante **verte**. |
| 14 | Investigation restante | Aucune sur l'index. **Décision utilisateur requise** pour E10-08 (voir ce point). Une collision réelle du condensé reste `[NON MESURABLE]` : 0 collision sur 60 000 identités n'est pas une preuve d'impossibilité. |
| 15 | Correction nécessaire | **Aucune** sur l'index, la résolution, le raccordement, la purge et la conservation. **Oui, non engagée**, sur le stockage L1 (E10-08) : elle exige de trancher entre deux sources. |
| 16 | Résultats des tests | IC-1 à IC-5 `+5 −0` ; consommateurs + CP-1 à CP-18 `+232 −0` ; 39 contre-épreuves E10-01 `+39 −0` ; suite complète `18:43 +6000 ~1: All tests passed!`, `EXIT=0`, 1 133 s. Anomalies (hors suite) : `+0 −10`, `EXIT=1` (*rectifié : `+0 −9` écrit à tort*). |
| 17 | Limites résiduelles | ⓪ **IC-5 (purge) et CE2.e (conservation) n'ont pas été éprouvées par mutation** : la purge et les règles de conservation sont des mécanismes protégés. Leur pouvoir de détection repose sur leur construction (un bras positif et un bras négatif), pas sur une mesure. ① IC-3 exerce la règle sur l'objet de production **hors** du chemin réel (elle y est inatteignable). ② M5 montre ce qu'elle empêcherait si une clé était partagée, mais par mutation, pas par donnée réelle. ③ Le panneau (widget) n'est pas rejoué avec plusieurs courses : la démonstration s'arrête aux services qu'il appelle. |
| 18 | Statut de validation | **`ANOMALIE DÉMONTRÉE`** — une combinaison de sources du périmètre (clé de stockage L1 / identité portée) attribue silencieusement le résultat d'une autre course. Non corrigée, décision soumise. Les autres combinaisons sont démontrées conformes. |
| 19 | Étiquettes | `[MESURÉ]` IC-1 à IC-5, CE2.e, mutations, AN-1 ; `[DÉRIVÉ]` inatteignabilité de `ambigu`/`contradictoire` (lecture) ; `[HYPOTHÈSE]` survenue de E10-08 en production |

**Ce que les contre-épreuves établissent** `[MESURÉ]` :

| Cas | Données | Résultat |
|---|---|---|
| Témoin positif (IC-1) | R7C14 du 10/12 sous 5 formes : contenu entier, contenu `7.0`/`14.0`, clé PMU, clé `ci_`, entrée officielle | Une seule course candidate, 1 identité, aucune ambiguïté, bonne arrivée |
| Deux réunions, même jour (IC-2) | R7C14 / R8C14 | Chacune résoluble seule ; ensemble, chacune reçoit **son** arrivée, **son** dividende, **son** `resultat_officiel` |
| Deux courses, même réunion (IC-2) | R7C14 / R7C15 | idem |
| Même R et C, deux dates (IC-2) | R7C14 du 10/12 / du 11/12 | idem |
| Valide + invalide, valide + absente, deux invalides (IC-4) | date 31/02, réunion 0, contenu sans composantes | Index vide sans la source valide ; avec elle, une seule course, **non** rendue « contradictoire » |
| Deux identités valides sous une même clé (IC-3) | objet `ResolutionIdentitePmu` | `ambigu`, identité `null`, dans les **deux** ordres |
| Purge (IC-5) | R1C1 annulée, R2C1 avec résultat, R1C2 sans rien | Seule R1C1 supprimée ; ni protection ni suppression par voisinage |
| Conservation (CE2.e) | résultats de 3 courses voisines, puis le sien | Voisines : pas de conservation illimitée ; le sien : illimitée |

**Mutations de contrôle** `[MESURÉ]` (toutes restaurées, empreintes identiques, 0 résidu).
M4 et M5 ont modifié temporairement `cleCourseIdentite` (`identifiants.dart`),
fonction d'identité canonique : fichier restauré à l'octet près (md5
`61b8ac651b04de3d9285c6adf991e444` avant et après). Diffs et journaux :
`journaux/preuves_e10_02/MUTATION_M*.{diff,log}`.

| Mutation | Suite existante | Avec les nouvelles contre-épreuves |
|---|---|---|
| M1 — refus `ambigu` retiré | **verte** (18 CP) | IC-3 échoue |
| M4 — réunion retirée de `cleCourseIdentite` | non rejouée | IC-2 échoue ; sonde : `ambigu`, aucune arrivée servie |
| M5 — M4 + M1 | non rejouée | IC-2, IC-3 échouent ; sonde : R8C14 reçoit l'arrivée de R7C14, **et l'inverse selon l'ordre de publication** |
| M6 — rapprochement `:1083` réduit au numéro de course | **verte** (`chantier56_e1`) | IC-2 échoue |
| M7 — idem sur `:1243` | **verte** (51 tests) | IC-2 échoue (après extension au second chemin) |
| M2, M3 — réunion retirée de la clé d'index seulement | 5 échecs | 3 à 4 échecs — mutations **peu probantes** : elles désaccordent la clé cherchée et la clé rangée, tout devient « introuvable » |

**Historique des statuts d'E10-02 et de E10-L1-09** :

| Date | Ligne | Statut | Motif |
|---|---|---|---|
| 11/12/2026 | E10-02 | `À VÉRIFIER` | Portée de CP-18 non relue |
| 11/12/2026 | E10-L1-09 | `CONFORME ET DÉMONTRÉ` | **Attribution non fondée** : les preuves citées (ID-28 à ID-39) éprouvent `identiteDepuisContenu`, pas `ResolutionIdentitePmu`, qu'aucun test n'exerçait alors |
| 11/12/2026 (E10-02) | E10-L1-09 | `CONFORME ET DÉMONTRÉ` | Fondé cette fois : IC-3, mutations M1 et M5 |
| 11/12/2026 (E10-02) | E10-02 | `ANOMALIE DÉMONTRÉE` | E10-08 ; le reste du périmètre est démontré conforme |

---

### E10-03 — RÉSERVE 3 : repli numérique artificiel `0.0`

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-03** |
| 2 | Lot | LOT 3 |
| 3 | Étape historique | E9 — statistiques comparatives |
| 4 | Exigence d'origine | « Une donnée indisponible ne doit jamais être représentée comme une mesure réelle égale à zéro. » |
| 5 | Mécanisme de production | `_Decoder._nombre()` (`statistiques_comparatives.dart`) — replie sur `0.0` |
| 6 | Producteurs de données | Contenu JSON des `c56_actualisation` / `c56_score_normalise` |
| 7 | Consommateurs | M1 / M2 / M3, simulations `simulerPari`, ROI |
| 8 | Fichiers et lignes | `lib/services/statistiques_comparatives.dart` — `_Decoder`, et l'affichage M1/M2/M3 du panneau (`:1527-1556`) |
| 9 | Raccordements réels | `_Decoder._nombre` → `EtatPronostic` → `MesureM1M2M3` |
| 10 | État actuel | `[DÉCLARÉ]` par l'inspection du ZIP. **Non reproduit** : on ignore si une valeur absente emprunte réellement ce repli, ou si elle est interceptée avant. |
| 11 | Preuves disponibles | Aucune mesure dédiée |
| 12 | Contre-épreuves existantes | Aucune identifiée sur ce point précis |
| 13 | Insuffisances des preuves | Le `_nombre()` a été changé de `double` à `num` en R16 (correctif D6), ce qui déplace le comportement ; il faut remesurer, pas extrapoler |
| 14 | Investigation restante | Construire un état dont une valeur est absente / non convertible, mesurer ce que `_nombre` rend et ce que M1/M2/M3 en font |
| 15 | Correction nécessaire | À déterminer |
| 16 | Résultats des tests | Non mesuré |
| 17 | Limites résiduelles | Si le repli est atteint, distinguer « mesure nulle » de « mesure indisponible » exige un changement de contrat (type nullable), donc un arbitrage utilisateur |
| 18 | Statut de validation | **`À VÉRIFIER`** |
| 19 | Étiquettes | `[DÉCLARÉ]` ; `[HYPOTHÈSE]` sur la conséquence |

---

### E10-04 — RÉSERVE 4 : comparaison PMU seul sans état S

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-04** |
| 2 | Lot | LOT 3 |
| 3 | Étape historique | E9 / ETUDE_REFERENCE_PMU_SEULE |
| 4 | Exigence d'origine | « Vérifier l'exclusion potentiellement prématurée des comparaisons PMU T₀/T−10 lorsqu'aucun état S n'est disponible. » |
| 5 | Mécanisme de production | `mesurerPourCourse` (`:1375`) : `if (b == null || s == null) return null;` |
| 6 | Producteurs de données | `lireEtatB:638`, `lireDernierEtatS:670` |
| 7 | Consommateurs | `profondeursExaminables` / `profondeursTotales`, panneau D3 |
| 8 | Fichiers et lignes | `lib/services/statistiques_comparatives.dart:1375` ; panneau `:1483-1487` |
| 9 | Raccordements réels | Absence de S ⇒ mesure `null` ⇒ course exclue des profondeurs |
| 10 | État actuel | `[MESURÉ]` en R16 par CP-16/CP-17 : la course sans état S renvoie `null`. **La question de savoir si cette exclusion est légitime** n'est pas tranchée. |
| 11 | Preuves disponibles | `journaux/CP14_18_2.log` |
| 12 | Contre-épreuves existantes | CP-16, CP-17 |
| 13 | Insuffisances des preuves | Ces CP démontrent **que** la course est exclue, pas **si** elle doit l'être. Les quatre références temporelles sont indépendantes par construction (IA T₀, PMU T₀, IA+PMU T−10, PMU T−10) : exiger S pour mesurer PMU seul est donc une décision, non une nécessité. |
| 14 | Investigation restante | Relire `ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md` ; établir si la cohorte PMU seule est définie indépendamment de S |
| 15 | Correction nécessaire | À déterminer — **ne pas modifier la définition des cohortes sans démonstration et validation** |
| 16 | Résultats des tests | Exclusion mesurée ; légitimité non tranchée |
| 17 | Limites résiduelles | Toucher aux cohortes affecte les dénominateurs D3 : risque de régression silencieuse |
| 18 | Statut de validation | **`À VÉRIFIER`** |
| 19 | Étiquettes | `[MESURÉ]` exclusion ; `[HYPOTHÈSE]` caractère prématuré |

---

### E10-05 — RÉSERVE 5 : dernier état S et verrouillage T−10

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-05** |
| 2 | Lot | LOT 2 / LOT 3 |
| 3 | Étape historique | E5 / E9 |
| 4 | Exigence d'origine | « Vérifier que le dernier état S sélectionné correspond réellement à la référence authentique verrouillée à T−10. » |
| 5 | Mécanisme de production | `lireDernierEtatS` (`:670`) — `ORDER BY a.instant_actualisation DESC LIMIT 1` |
| 6 | Producteurs de données | `PersistanceActualisationT0` (INSERT l.600 ; `sansEvolution` l.576 n'écrit **aucune** ligne) |
| 7 | Consommateurs | `mesurerPourCourse`, M1/M2/M3, simulations |
| 8 | Fichiers et lignes | `lib/services/statistiques_comparatives.dart:670` ; `persistance_actualisation_t0.dart:576,600` ; `lecture_externe_t0.dart` (`kFenetreVerrouillageT10`) |
| 9 | Raccordements réels | Actualisation → INSERT → `ORDER BY instant DESC LIMIT 1` |
| 10 | État actuel | `[DÉCLARÉ]` le tri par `instant_actualisation DESC` sélectionne le dernier état. **Rien ne garantit que le dernier état soit antérieur au verrou T−10** — c'est précisément la réserve. |
| 11 | Preuves disponibles | `l3_e9_brique7_verrouillage_normal_test.dart` (CN-1) — verrouillage **normal** uniquement |
| 12 | Contre-épreuves existantes | CN-1 ; CP-14 à CP-18 |
| 13 | Insuffisances des preuves | Aucun test n'examine un état **tardif** (postérieur à T−10), un changement d'horaire, une reprise après interruption, ni une restauration |
| 14 | Investigation restante | Éprouver : changement d'heure de départ, interruption puis reprise, état intermédiaire non verrouillé, état tardif |
| 15 | Correction nécessaire | À déterminer |
| 16 | Résultats des tests | Non mesuré sur les cas limites |
| 17 | Limites résiduelles | « Aucun recalcul rétroactif » doit être préservé : une correction ne peut pas réécrire un état déjà verrouillé |
| 18 | Statut de validation | **`À VÉRIFIER`** |
| 19 | Étiquettes | `[DÉCLARÉ]` ; `[HYPOTHÈSE]` sur l'existence d'états tardifs |

---

### E10-06 — RÉSERVE 6 : contradictions L0 / L1

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-06** |
| 2 | Lot | LOT 1 / LOT 3 |
| 3 | Étape historique | E1 / E9 |
| 4 | Exigence d'origine | « Vérifier le traitement de résultats officiels contradictoires entre les sources L0 et L1. » |
| 5 | Mécanisme de production | `arriveeOfficiellePourIdentite` (`:1153`) : L0 prioritaire, puis L1 |
| 6 | Producteurs de données | L0 = `ArriveeOfficielleService` (écrit `zone_turf_service.dart:908`) ; L1 = `ResultatOfficielRepository` (écrit `ChaineFinanciereOfficielle` l.398/1679) |
| 7 | Consommateurs | Statistiques comparatives, simulations, calcul de gains |
| 8 | Fichiers et lignes | `lib/services/statistiques_comparatives.dart:1153-1175` |
| 9 | Raccordements réels | `l0 != null && l0.isNotEmpty → return l0` — **L1 n'est jamais consulté si L0 répond** |
| 10 | État actuel | `[MESURÉ PAR LECTURE]` : L0 gagne toujours. Si L0 et L1 divergent, **la divergence n'est ni signalée, ni conservée**. |
| 11 | Preuves disponibles | CP-14 (L1 avec arrivée seule) |
| 12 | Contre-épreuves existantes | Aucune ne construit une **divergence** L0/L1 |
| 13 | Insuffisances des preuves | La priorité L0 est un ordre, pas un arbitrage de contradiction. `conflitDefinitif` existe dans `ResultatOfficielRepository` mais ne couvre que L1 contre L1. |
| 14 | Investigation restante | Construire une arrivée L0 divergente de L1 pour la même course, mesurer laquelle est exploitée et si la divergence est tracée |
| 15 | Correction nécessaire | **Non dans cette intervention** — « ne pas inventer une nouvelle règle de priorité sans autorisation » |
| 16 | Résultats des tests | Non mesuré |
| 17 | Limites résiduelles | Toute règle de priorité nouvelle est une décision métier |
| 18 | Statut de validation | **`À VÉRIFIER`** |
| 19 | Étiquettes | `[MESURÉ]` (lecture) ; `[HYPOTHÈSE]` sur la fréquence réelle d'une divergence |

---

### E10-07 — RÉSERVE 7 : profondeurs entièrement non mesurables

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-07** |
| 2 | Lot | LOT 3 |
| 3 | Étape historique | R16 — correctif D3 |
| 4 | Exigence d'origine | « Distinguer impérativement : une mesure réellement égale à zéro, une mesure indisponible, une cohorte vide, une profondeur non évaluable. » |
| 5 | Mécanisme de production | `profondeursExaminables` vs `profondeursTotales` ; affichage `x / y (sur z interrogeable(s))` |
| 6 | Producteurs de données | `mesurerPourCourse` pour chaque course candidate |
| 7 | Consommateurs | Panneau `statistiques_comparatives_panel.dart:1483-1487` |
| 8 | Fichiers et lignes | `lib/widgets/ia/statistiques_comparatives_panel.dart:1483-1487` |
| 9 | Raccordements réels | `0 / 0 (sur 3 interrogeable(s))` distingue « zéro mesuré » de « rien d'interrogeable » |
| 10 | État actuel | `[MESURÉ]` R16 : D3 corrigé, l'affichage distingue les deux cas. **Quatre états restent confondus** : zéro réel, indisponible, cohorte vide, non évaluable. |
| 11 | Preuves disponibles | Mutation D3 (`journaux/MUT_D3.log`) : l'affichage échoue sur `'0 / 0  (sur 1 interrogeable(s))'` |
| 12 | Contre-épreuves existantes | CP-13 (assertions de valeur sur l'affichage) |
| 13 | Insuffisances des preuves | CP-13 démontre que D3 est détecté. Il ne démontre pas que les **quatre** états sont distingués. |
| 14 | Investigation restante | Construire les quatre situations et vérifier que l'affichage les sépare |
| 15 | Correction nécessaire | À déterminer |
| 16 | Résultats des tests | Non mesuré sur les quatre états |
| 17 | Limites résiduelles | Distinguer quatre états exige probablement un contrat plus riche que `int` |
| 18 | Statut de validation | **`À VÉRIFIER`** |
| 19 | Étiquettes | `[MESURÉ]` pour D3 ; `[HYPOTHÈSE]` pour les quatre états |

---

## ANOMALIES DÉCOUVERTES PENDANT E10-02 — INSCRITES, NON CORRIGÉES

`[MESURÉ]` Six défauts **distincts**, chacun reproduit par une contre-épreuve qui
échoue sur HEAD `ffa3a5b`. **Aucun n'est corrigé** : une seule correction par
intervention, et la première exige une décision. Aucun n'a été observé sur des
données réelles ; les conditions de survenue sont indiquées au champ 17.

### E10-08 — Stockage L1 : clé de stockage et identité portée désignent deux courses

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-08** |
| 2 | Lot | LOT 1 / LOT 3 |
| 3 | Étape historique | É1-B, B1 (persistance officielle) |
| 4 | Exigence d'origine | « Une contradiction d'identité ne doit pas conduire à attribuer silencieusement le résultat officiel d'une autre course. » |
| 5 | Mécanisme de production | `entreePourIdentite` rend `_shards[mois][courseKey]` **sans vérifier** que l'entrée porte cette identité (`resultat_officiel_repository.dart:669-674`). `fromJson` reconstruit l'identité depuis les **champs**, la clé n'étant qu'un repli (`:311-322`) |
| 6 | Producteurs de données | `restaurerDepuisBackup` (`:937`) et le chargement du stockage (`:581`) reprennent les clés du shard telles quelles |
| 7 | Consommateurs | `arriveeOfficiellePourIdentite`, `simulerPari`, `raccorderResultatOfficielCourse` (`:1004`), purge (`:1397`, `:1532`) |
| 8 | Fichiers et lignes | `resultat_officiel_repository.dart:306-387`, `:612-634`, `:669-674`, `:937-1011` |
| 9 | Raccordements réels | Une entrée rangée sous `R1C1_10122026` et portant `numReunion 7, numCourse 14` est **listée** comme R7C14 et **servie** comme R1C1 |
| 10 | État actuel | `[MESURÉ]` Restauration acceptée (`succes=true, illisibles=0, conflits=0`). R1C1 reçoit l'arrivée de R7C14 ; `pronostics.resultat_officiel` du pronostic R1C1 vaut `3-1-7`, **écrit en base** ; R7C14 n'a plus de résultat ; une écriture légitime pour R1C1 est refusée (`conflitDefinitif`). Même constat après simple chargement, `derniereErreur = null` |
| 11 | Preuves disponibles | `tool/journaux/e10_02_ce_anomalies_avant_correction.log` (`+0 −10`, `EXIT=1` — *rectifié : cette cellule portait `+0 −9`, voir « RECTIFICATIONS POSTÉRIEURES AU COMMIT 723e95d »*) ; `journaux/preuves_e10_02/SONDE_E10_02_MESURES.log` (S4, S5) |
| 12 | Contre-épreuves existantes | `tool/journaux/e10_02_ce_anomalies_test.dart.txt` — contre-épreuve conservée **hors** de `test/` (elle échoue sur le code actuel) : AN-1.a à AN-1.d |
| 13 | Insuffisances des preuves | Aucun test existant ne construit un shard dont la clé diffère de l'identité portée |
| 14 | Investigation restante | Décision utilisateur : laquelle des deux sources fait foi, ou refus des deux |
| 15 | Correction nécessaire | **Oui — NON ENGAGÉE.** Trois voies, chacune une décision : (a) faire foi aux champs et réindexer l'entrée ; (b) écarter toute entrée incohérente ; (c) ne jamais servir une entrée sous une identité qu'elle ne porte pas, sans la déplacer ni la supprimer |
| 16 | Résultats des tests | AN-1.a, AN-1.b, AN-1.c, AN-1.d : 4 échecs |
| 17 | Limites résiduelles | `[DÉRIVÉ]` L'écrivain de production (`enregistrer`, `toJson`) range toujours une entrée sous sa propre clé : le défaut exige une sauvegarde ou un stockage **altéré, édité ou produit par un tiers**. `[HYPOTHÈSE]` survenue réelle non observée |
| 18 | Statut de validation | **`ANOMALIE DÉMONTRÉE`** |
| 19 | Étiquettes | `[MESURÉ]` attribution et écriture en base ; `[DÉRIVÉ]` condition de survenue ; `[HYPOTHÈSE]` occurrence réelle |

---

### E10-09 — Stockage L1 : `fromJson` tronque et sature `numReunion` / `numCourse`

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-09** |
| 2 | Lot | LOT 1 |
| 3 | Étape historique | B1 ; même défaut qu'E10-01, autre site |
| 4 | Exigence d'origine | « Les valeurs fractionnaires doivent être refusées et ne doivent jamais être tronquées ou arrondies pour produire une identité réelle. » |
| 5 | Mécanisme de production | `(j['numReunion'] as num?)?.toInt()` (`resultat_officiel_repository.dart:313-314`) |
| 6 | Producteurs de données | Restauration et chargement du stockage L1 |
| 7 | Consommateurs | Tous les lecteurs de L1 ; `construireIndexIdentites` source ② |
| 8 | Fichiers et lignes | `resultat_officiel_repository.dart:313-314` |
| 9 | Raccordements réels | Une entrée `numReunion: 7.5` devient l'entrée officielle de R7C14 ; `1e20` devient `R9223372036854775807` |
| 10 | État actuel | `[MESURÉ]` identités conservées après restauration : `[R7C14_10122026, R9223372036854775807C15_10122026]` |
| 11 | Preuves disponibles | `tool/journaux/e10_02_ce_anomalies_avant_correction.log` (`+0 −10`, `EXIT=1` — *rectifié : cette cellule portait `+0 −9`, voir « RECTIFICATIONS POSTÉRIEURES AU COMMIT 723e95d »*) ; sonde S7 |
| 12 | Contre-épreuves existantes | `tool/journaux/e10_02_ce_anomalies_test.dart.txt` — contre-épreuve conservée **hors** de `test/` (elle échoue sur le code actuel) : AN-2 |
| 13 | Insuffisances des preuves | Les 39 contre-épreuves d'E10-01 n'exercent que `identiteDepuisContenu` |
| 14 | Investigation restante | Aucune : cause identifiée |
| 15 | Correction nécessaire | **Oui — NON ENGAGÉE** (une seule correction par intervention) |
| 16 | Résultats des tests | AN-2 : 1 échec |
| 17 | Limites résiduelles | `[DÉRIVÉ]` `toJson` écrit des `int` : même condition de survenue qu'E10-08 |
| 18 | Statut de validation | **`ANOMALIE DÉMONTRÉE`** |
| 19 | Étiquettes | `[MESURÉ]` ; `[DÉRIVÉ]` survenue |

---

### E10-10 — Stockage L1 : entrée rangée dans le shard d'un autre mois

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-10** |
| 2 | Lot | LOT 1 |
| 3 | Étape historique | B1 |
| 4 | Exigence d'origine | Cohérence entre l'index des identités et la lecture du résultat |
| 5 | Mécanisme de production | `entreePourIdentite` cherche dans `_shards[identite.mois]` ; `toutesLesEntrees` parcourt tous les shards |
| 6 | Producteurs de données | Restauration, chargement |
| 7 | Consommateurs | `construireIndexIdentites` source ②, `arriveeOfficiellePourIdentite` |
| 8 | Fichiers et lignes | `resultat_officiel_repository.dart:529-532`, `:669-674` |
| 9 | Raccordements réels | L'entrée est listée, donc indexée `resolueParEntree`, mais illisible par identité |
| 10 | État actuel | `[MESURÉ]` index : `resolueParEntree` ; arrivée : `null`. **Dégradation**, pas d'attribution erronée |
| 11 | Preuves disponibles | `tool/journaux/e10_02_ce_anomalies_avant_correction.log` (`+0 −10`, `EXIT=1` — *rectifié : cette cellule portait `+0 −9`, voir « RECTIFICATIONS POSTÉRIEURES AU COMMIT 723e95d »*) ; sonde S6 |
| 12 | Contre-épreuves existantes | `tool/journaux/e10_02_ce_anomalies_test.dart.txt` — contre-épreuve conservée **hors** de `test/` (elle échoue sur le code actuel) : AN-3 |
| 13 | Insuffisances des preuves | — |
| 14 | Investigation restante | Aucune |
| 15 | Correction nécessaire | **Oui — NON ENGAGÉE** ; à traiter avec E10-08 |
| 16 | Résultats des tests | AN-3 : 1 échec |
| 17 | Limites résiduelles | Même condition de survenue qu'E10-08 |
| 18 | Statut de validation | **`ANOMALIE DÉMONTRÉE`** |
| 19 | Étiquettes | `[MESURÉ]` |

---

### E10-11 — `DepotPronosticsExternes.pourCourse` filtre par `.toInt()`

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-11** |
| 2 | Lot | LOT 1 / LOT 2 |
| 3 | Étape historique | É1 ; même défaut qu'E10-01, autre site |
| 4 | Exigence d'origine | Idem E10-09 |
| 5 | Mécanisme de production | `(b['reunion'] as num?)?.toInt() != reunion` (`depot_pronostics_externes.dart:433-434`) |
| 6 | Producteurs de données | `pronostics.contenu` |
| 7 | Consommateurs | `raccordement_t10.dart:265` et `:439` (qualification externe à T−10) |
| 8 | Fichiers et lignes | `depot_pronostics_externes.dart:433-434` |
| 9 | Raccordements réels | Un contenu de réunion `7.5` est servi comme pronostic externe de R7C14 |
| 10 | État actuel | `[MESURÉ]` `pourCourse(R7C14)` rend 1 ligne dont `reunion = 7.5` |
| 11 | Preuves disponibles | `tool/journaux/e10_02_ce_anomalies_avant_correction.log` (`+0 −10`, `EXIT=1` — *rectifié : cette cellule portait `+0 −9`, voir « RECTIFICATIONS POSTÉRIEURES AU COMMIT 723e95d »*) |
| 12 | Contre-épreuves existantes | `tool/journaux/e10_02_ce_anomalies_test.dart.txt` — contre-épreuve conservée **hors** de `test/` (elle échoue sur le code actuel) : AN-4 |
| 13 | Insuffisances des preuves | — |
| 14 | Investigation restante | Mesurer l'effet sur la qualification T−10 (non fait) |
| 15 | Correction nécessaire | **Oui — NON ENGAGÉE** |
| 16 | Résultats des tests | AN-4 : 1 échec |
| 17 | Limites résiduelles | `[DÉRIVÉ]` le seul écrivain écrit des `int` (`:140`, `:364-366`) |
| 18 | Statut de validation | **`ANOMALIE DÉMONTRÉE`** |
| 19 | Étiquettes | `[MESURÉ]` ; conséquence aval `[NON MESURÉ]` |

---

### E10-12 — Purge : colonne `date_course` et `dateCourse` du contenu désignent deux jours

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-12** |
| 2 | Lot | LOT 1 |
| 3 | Étape historique | É1-C |
| 4 | Exigence d'origine | « Aucune suppression sans preuve. » |
| 5 | Mécanisme de production | La décision lit l'âge et le statut d'annulation par la **colonne** (`purge_pronostics_sqlite.dart:1377`, `:1415`) et les résultats S2 / L0 par l'identité du **contenu** (`:1397`, `:1434`) |
| 6 | Producteurs de données | `pronostics` |
| 7 | Consommateurs | Purge É1-C |
| 8 | Fichiers et lignes | `purge_pronostics_sqlite.dart:1371-1470`, `:1526-1560` |
| 9 | Raccordements réels | La preuve d'annulation de (J1, R1, C1) est appliquée à un pronostic dont le contenu désigne (J2, R1, C1) |
| 10 | État actuel | `[MESURÉ]` témoin cohérent : conservé (`absenceDePreuve`) ; cas contradictoire : **supprimé** (`preuveAbsencePubliee`) |
| 11 | Preuves disponibles | `tool/journaux/e10_02_ce_anomalies_avant_correction.log` (`+0 −10`, `EXIT=1` — *rectifié : cette cellule portait `+0 −9`, voir « RECTIFICATIONS POSTÉRIEURES AU COMMIT 723e95d »*) |
| 12 | Contre-épreuves existantes | `tool/journaux/e10_02_ce_anomalies_test.dart.txt` — contre-épreuve conservée **hors** de `test/` (elle échoue sur le code actuel) : AN-5 |
| 13 | Insuffisances des preuves | Aucun test ne désaccorde la colonne et le contenu |
| 14 | Investigation restante | Aucune |
| 15 | Correction nécessaire | **Oui — NON ENGAGÉE** |
| 16 | Résultats des tests | AN-5 : 1 échec |
| 17 | Limites résiduelles | `[MESURÉ]` `kPurgeE1CActivee = false` : la purge n'est pas exécutée (`main.dart:195`). `[DÉRIVÉ]` le seul écrivain pose la colonne et le contenu depuis la même valeur (`:366`, `:388`). Défaut **doublement latent** |
| 18 | Statut de validation | **`ANOMALIE DÉMONTRÉE`** |
| 19 | Étiquettes | `[MESURÉ]` ; `[DÉRIVÉ]` latence |

---

### E10-13 — Stockage L1 : un shard mensuel illisible est écrasé par l'écriture suivante

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-13** |
| 2 | Lot | LOT 1 |
| 3 | Étape historique | B1 ; É1-C (P5) |
| 4 | Exigence d'origine | « Tous les pronostics possédant un résultat officiel doivent être conservés sans limite de durée. » — « Ce repository ne purge RIEN. » |
| 5 | Mécanisme de production | `_decoderShard` rend `null` si **une** entrée fait lever `fromJson` (`:612-634`) ; le mois reste absent de la mémoire ; `_persisterShard` réécrit ensuite le mois depuis la mémoire (`:884-895`) |
| 6 | Producteurs de données | Stockage local |
| 7 | Consommateurs | Tout lecteur de L1 |
| 8 | Fichiers et lignes | `resultat_officiel_repository.dart:581-610`, `:612-634`, `:865-895` |
| 9 | Raccordements réels | Une entrée illisible rend tout le mois invisible, puis l'écriture d'une autre course du mois remplace le contenu stocké |
| 10 | État actuel | `[MESURÉ]` shard de 291 o contenant R2C2 (saine) et R3C3 (`numReunion: 1e400`) : après chargement `derniereErreur = 'shard … indécodable'`, 0 entrée ; après écriture de R5C5 : 227 o, **R2C2 absente du stockage**. Même résultat avec `numReunion: "3"` |
| 11 | Preuves disponibles | `tool/journaux/e10_02_ce_anomalies_avant_correction.log` (`+0 −10`, `EXIT=1` — *rectifié : cette cellule portait `+0 −9`, voir « RECTIFICATIONS POSTÉRIEURES AU COMMIT 723e95d »*) ; `journaux/preuves_e10_02/SONDE_E10_02_S9_shard_illisible.log` |
| 12 | Contre-épreuves existantes | `tool/journaux/e10_02_ce_anomalies_test.dart.txt` — contre-épreuve conservée **hors** de `test/` (elle échoue sur le code actuel) : AN-6 |
| 13 | Insuffisances des preuves | P5 (`e1c_purge_sources_reelles`) établit le signal `derniereErreur`, pas le sort du stockage à l'écriture suivante |
| 14 | Investigation restante | Vérifier le même schéma sur L0 (`ArriveeOfficielleService`) — **non fait** |
| 15 | Correction nécessaire | **Oui — NON ENGAGÉE** |
| 16 | Résultats des tests | AN-6 : **2 tests, 2 échecs**. Les deux portent la référence AN-6 et mesurent le **même fait** (291 o → 227 o, R2C2 absente) ; le second est redondant. *Rectifié : cette cellule portait « 1 échec »* |
| 17 | Limites résiduelles | `[DÉRIVÉ]` l'écrivain de production ne produit pas d'entrée illisible ; un stockage altéré ou tronqué y suffit. `[HYPOTHÈSE]` survenue réelle non observée |
| 18 | Statut de validation | **`ANOMALIE DÉMONTRÉE`** |
| 19 | Étiquettes | `[MESURÉ]` perte ; `[HYPOTHÈSE]` occurrence |

---

## VALIDATION DE LA PREMIÈRE INTERVENTION

### Contre-épreuves ciblées

| Élément | Valeur | Étiquette |
|---|---|---|
| Contre-épreuves du contrat pur | 23 tests (ID-1 à ID-23) | `[MESURÉ]` |
| Contre-épreuves de bout en bout | 4 tests (ID-24 à ID-27) | `[MESURÉ]` |
| Résultat **avant** correction | **`+15 −12`** sur 27 tests (`+14 −9` contrat, `+1 −3` bout en bout), `EXIT=1` — *rectifié le 11/12/2026 : cette cellule portait `+14 −12`, soit 26 tests, erreur d'addition ; les journaux n'ont pas été modifiés* | `[MESURÉ]` |
| Résultat **après** correction | **`+27 −0`**, `EXIT=0` | `[MESURÉ]` |
| Journal avant (contrat) | 6 558 o, SHA-256 `c92bb6a317497076049366913e9ee9c85c3e03323f9af60715c3160a61650988` | `[MESURÉ]` |
| Journal avant (bout en bout) | 2 633 o, SHA-256 `7c8f954be086ee65f9b5dece2fc1d319a2df4ac3c6918048e3f77e1a8065341e` | `[MESURÉ]` |
| Journal après correction | 4 831 o, SHA-256 `c17d599cc2a71fca27dc857fa60a9afeba543094b615904e71273aba72149bef` | `[MESURÉ]` |
| Tests consommateurs (13 fichiers) | **`+276 −0`**, `EXIT=0`, 39 s | `[MESURÉ]` |
| Journal consommateurs | 139 950 o, SHA-256 `03b314a9f7e854825b599e9ae1f44587f2559b49082213468c017387249b7825` | `[MESURÉ]` |

**Détail des 12 échecs avant correction** — chacun reproduit une facette du
défaut, aucun n'est un artefact de rédaction :

| Test | Ce qui échouait | Nature |
|---|---|---|
| ID-3 | `7.5` → `IdentiteCoursePmu(R7C14_10122026)` | troncature |
| ID-4 | `14.5` → `IdentiteCoursePmu(R7C14_10122026)` | troncature |
| ID-5 | `7.8` + `14.5` → `R7C14_10122026` | double troncature |
| ID-6 | `7.000000001` → `R7C14_10122026` | aucun seuil de tolérance |
| ID-10 | **`UnsupportedError` levée** sur `1e400` | exception |
| ID-20 | clé canonique usurpée `ci_a2be01ff2eb2d0b5` | conséquence |
| ID-21 | `courseKey` usurpée `R7C14_10122026` | conséquence |
| ID-22 | deux contenus distincts → identités **égales** (`true`) | `ambigu` inopérant |
| ID-23 | `14.5` → `R7C14_10122026` (symétrie) | troncature |
| ID-24 | contenu fantôme → identité de la vraie course | bout en bout |
| ID-25 | contenu fantôme (course) → identité de la vraie course | bout en bout |
| ID-27 | index non vide : une course candidate `ci_a2be01ff2eb2d0b5` | bout en bout |

**Tests verts avant ET après** — ils bornent la démonstration, ils ne prouvent
rien du défaut : ID-1, ID-2 (entiers exacts acceptés), ID-7, ID-8, ID-9 (hors
domaine), ID-11 (pas de bornage inventé), ID-12 à ID-19 (types et dates),
ID-26 (témoin négatif : R8C1 ne reçoit rien).

### Suite complète de non-régression

| Élément | Valeur | Étiquette |
|---|---|---|
| Commande | `flutter test --reporter=expanded --concurrency=2` | `[MESURÉ]` |
| Résultat | **`18:18 +5982 ~1: All tests passed!`** | `[MESURÉ]` |
| Code de sortie | **`EXIT=0`** | `[MESURÉ]` |
| Durée | **1 107 s** (18 min 18 s) | `[MESURÉ]` |
| Réussis | **5 982** | `[MESURÉ]` |
| Échecs | **0** | `[MESURÉ]` |
| Skip | **1** — `A26-COEX-2.1` (skip historique, inchangé) | `[MESURÉ]` |
| Journal | `/home/user/journaux/SUITE_E10_INV1_20261211_173346.log` | `[MESURÉ]` |
| Taille | 13 002 959 o | `[MESURÉ]` |
| SHA-256 | `377281366012bfcf295ee4aa7a57cfe0a005cc63f8f6adc3382b8871fea0342f` | `[MESURÉ]` |

**Décompte — justification exacte de l'écart avec la référence R16** :

| | R16 (référence) | Après É10-01 | Écart |
|---|---|---|---|
| Réussis | 5 955 | **5 982** | **+27** |
| Skip | 1 | 1 | 0 |
| Échecs | 0 | 0 | 0 |

`+27` = **23** contre-épreuves de contrat (`e10_inv1_identite_numerique_test.dart`)
**+ 4** contre-épreuves de bout en bout (`e10_inv1_bout_en_bout_test.dart`).
Aucun test existant n'a été supprimé, aucune assertion affaiblie, **aucun
nouveau skip**. Le nombre total de tests déclarés passe donc de 5 956 à 5 983,
et le nombre de tests exécutés avec succès de 5 955 à 5 982.

### Analyses statiques

| Élément | Valeur | Étiquette |
|---|---|---|
| `flutter analyze lib/` | **`No issues found!`** (8,2 s) | `[MESURÉ]` |
| `flutter analyze` global | **100 diagnostics** (22,9 s) | `[MESURÉ]` |
| Référence R16 | 100 diagnostics | `[MESURÉ]` |
| **Nouveaux diagnostics** | **0** | `[MESURÉ]` |

Les 100 diagnostics sont au même nombre qu'en R16. La correction n'en introduit
aucun.

> **Rectification du 11/12/2026 (après le commit `723e95d`).** La phrase
> ci-dessus portait « tous `info`, catégorie `avoid_print` sur `tool/` ».
> **C'était faux.** `[MESURÉ]` sur le relevé de l'intervention E10-02 :
> **90 `info` et 10 `warning`** ; 56 `avoid_print` seulement ; répartition
> 44 `test/audit`, 28 `tool/` (les 28 sont des `avoid_print`), 20
> `test/services`, 5 `test/`, 3 `test/data`, 0 `lib/`. Les 10 `warning` sont
> 6 `unused_import`, 3 `unused_element_parameter`, 1
> `unnecessary_non_null_assertion`, tous hors de `lib/`.
> `[DÉRIVÉ]` « 0 nouveau » repose sur deux faits mesurés : le total est égal
> à la référence R16 (100), et **aucun des 23 fichiers porteurs d'un
> diagnostic n'a été modifié depuis R16** (`git diff 29fd35e HEAD` vide pour
> chacun) ; aucun des fichiers modifiés depuis R16 ne porte de diagnostic.
> Ce n'est pas une comparaison ligne à ligne avec un relevé R16 conservé :
> ce relevé n'existe pas dans les journaux.

---

## VALIDATION DE L'INTERVENTION E10-02

| Élément | Valeur | Étiquette |
|---|---|---|
| Code de production modifié | **aucun** — `git diff --stat -- lib/` vide | `[MESURÉ]` |
| Contre-épreuves E10-01 / E10-01-b | **39** (23 + 6 + 10), `+39 −0`, `EXIT=0`. Le rapport précédent écrivait « 40 » : erreur ; le journal `E10_40_CONTRE_EPREUVES_FINAL.log` garde son nom et affiche `+39` | `[MESURÉ]` |
| IC-1 à IC-5 | `+5 −0`, `EXIT=0` — `E10_02_IC_FINAL.log`, 1 220 o, SHA-256 `a2ca82c7cd8f60cbcadeae031a195d43924418c9354bc73513151c10370d2e73` | `[MESURÉ]` |
| Consommateurs (11 fichiers) + CP-1 à CP-18 | `+232 −0`, `EXIT=0`, 18 CP sur 18 — `E10_02_CONSOMMATEURS.log`, 88 694 o, SHA-256 `4f7cf678a3c9a9c2c608f0dc7fdd08cbee7768482220bcfe1a9cb111adb50286` | `[MESURÉ]` |
| Suite complète | **`18:43 +6000 ~1: All tests passed!`**, `EXIT=0`, 1 133 s — `SUITE_E10_02_20261211_221433.log`, 13 018 789 o, SHA-256 `f5888276fc67fd2fc6777a26ad60af5c797f3eae7545db12cf8e74d7ecc6772f` | `[MESURÉ]` |
| Décompte | 5 993 + **1** (ID-39) + **5** (IC-1 à IC-5) + **1** (CE2.e) = **6 000**. 1 skip : `A26-COEX-2.1` | `[MESURÉ]` total ; `[DÉRIVÉ]` ventilation |
| Inclusion d'ID-39 | Le journal de suite ne porte pas le nom de chaque test : 374 fichiers de test y sont nommés sur 424, et le compteur avance 1 728 fois sans que le nom affiché change (cause non établie). ID-39 n'y est donc **pas lisible par son nom**, pas plus que les 33 autres tests de ses deux fichiers. Preuve directe : invocation sans chemin filtrée sur ID-39 — 424 suites chargées, 1 test exécuté, `success` (`E10_02_ID39_DECOUVERTE_SANS_CHEMIN.json.log`) | `[MESURÉ]` découverte et succès ; `[DÉRIVÉ]` appartenance aux 6 000 |
| `flutter analyze lib/` | `No issues found!` | `[MESURÉ]` |
| `flutter analyze` global | 100 diagnostics (90 info, 10 warning ; 0 dans `lib/`, 0 dans les fichiers de cette intervention) | `[MESURÉ]` |
| Passages de suite interrompus | Deux lancements arrêtés avant leur terme, 0 `[E]` au moment de l'arrêt, **aucun des deux ne porte `All tests passed`**. (1) `SUITE_E10_02_20261211_214527_INTERROMPUE_SANS_CODE_DE_SORTIE.log` : arrêt à `+4411`, **aucun marqueur `EXIT=`**. (2) `SUITE_E10_02_20261211_220941_INTERROMPUE_EXIT0_NON_SIGNIFICATIF.log` : arrêt à `+1355`, le journal **porte `EXIT=0`, `DUREE_SEC=155`** — code rendu par `flutter test` interrompu par signal (trace `LocalSignals._handleSignal` juste avant), **non significatif**. *Rectifié : cette cellule affirmait « sans code de sortie » pour les deux et un suffixe unique ; c'était faux pour le second.* **Ils ne prouvent rien** | `[MESURÉ]` |

## RECTIFICATIONS POSTÉRIEURES AU COMMIT 723e95d

Contrôle en lecture seule du commit `723e95d`, fait après coup. **Il a montré
que ce document et les artefacts commités ne disaient pas la même chose.**
L'historique n'est pas réécrit : les rectifications sont portées par un commit
ultérieur, et chaque cellule corrigée garde la trace de sa valeur antérieure.

### R-1 — Contre-épreuves d'anomalies : dix tests commités, « neuf » écrit

| Élément | Valeur | Étiquette |
|---|---|---|
| Source commitée | `tool/journaux/e10_02_ce_anomalies_test.dart.txt` : 19 727 o, 365 lignes, **10** `test(`, SHA-256 `fe399bbdda3b08f3…` | `[MESURÉ]` |
| Journal commité | `tool/journaux/e10_02_ce_anomalies_avant_correction.log` : 8 334 o, **`+0 −10: Some tests failed.`**, `EXIT=1`, SHA-256 `ecb25e448fbea16f…` | `[MESURÉ]` |
| Ce que ce document affirmait | `+0 −9` (sept occurrences) et « neuf contre-épreuves » | `[MESURÉ]` |
| Nature de l'écart | Les lignes 1 à 322 de la source commitée, suivies de `}`, redonnent **à l'octet** la version à neuf tests (17 273 o, SHA-256 `2dc098057f3e053d…`). L'écart est donc **un seul bloc ajouté** : un second test référencé AN-6 (lignes 323 à 364, commentaire d'en-tête compris) | `[MESURÉ]` |
| Portée du test ajouté | Même shard de 291 o, même résultat (227 o après écriture de R5C5, R2C2 absente). **Il ne démontre aucun fait nouveau** : dix tests, neuf faits distincts | `[MESURÉ]` |
| Reproductibilité | Source commitée rejouée telle quelle le 11/12/2026 à 23:06 : `+0 −10`, `EXIT=1` ; journal **identique au journal commité** hors horodatage et nom du dossier temporaire ; les 16 lignes `MES\|` sont identiques. Journal du rejeu : `tool/journaux/e10_02_ce_anomalies_rejeu_source_commitee.log` | `[MESURÉ]` |
| Journal de la version à neuf tests | Conservé hors dépôt : `journaux/preuves_e10_02/CE_E10_02_ANOMALIES_AVANT_CORRECTION.log`, 7 334 o, `+0 −9`, SHA-256 `30e084a727e350ee…` | `[MESURÉ]` |
| Décision | **Les artefacts commités sont conservés tels quels** (aucun journal supprimé ni réécrit). Ce sont les chiffres de ce document qui sont alignés sur eux | `[DÉCLARÉ]` |
| Effet sur les statuts | **Aucun.** Les six anomalies E10-08 à E10-13 restent démontrées par les mêmes mesures ; le bilan 64 / 6 / 13 / 0 / 4 est inchangé | `[DÉRIVÉ]` |

### R-2 — Passages de suite interrompus

`[MESURÉ]` La cellule « Passages de suite interrompus » affirmait que les deux
journaux étaient « sans code de sortie ». C'est exact pour le premier
(`214527`, aucun marqueur `EXIT=`). C'est **faux pour le second** (`220941`) :
le script d'exécution y a écrit `EXIT=0` et `DUREE_SEC=155` quand
`flutter test` a été interrompu par signal. Ce `EXIT=0` **n'atteste aucune
réussite** : le journal s'arrête à `+1355` et ne contient pas
`All tests passed`. La cellule est rectifiée ci-dessus.

`[DÉRIVÉ]` Conséquence de méthode : **un `EXIT=0` isolé ne vaut pas preuve**.
Une suite n'est tenue pour réussie que si son journal porte à la fois la ligne
`All tests passed!` et le code de sortie. Le journal de référence
`SUITE_E10_02_20261211_221433.log` porte les deux.

### R-3 — Origine de ces écarts : un second émetteur de commandes, non identifié

| Fait | Étiquette |
|---|---|
| La source a reçu son dixième test à 22:54:26, a été rejouée (journal `_v2`, 22:54:44) puis copiée dans `tool/journaux/` à 22:54:44. Les documents ont été écrits ensuite (22:57:42 et 22:58:07) avec le chiffre de la version précédente. Commit à 22:58:54 | `[MESURÉ]` dates des fichiers ; `[DÉRIVÉ]` enchaînement |
| Le journal `220941` a été renommé à 22:46:09 en `…_EXIT0_NON_SIGNIFICATIF` | `[MESURÉ]` |
| Un journal `journaux/E10_02_CIBLEES_FINAL_FICHIERS_GELES.log` existe (22:49:53 à 22:51:15, `+271`, `EXIT=0`). **Il n'est cité comme preuve nulle part** et n'est pas retenu | `[MESURÉ]` |
| Indices sur l'origine : ces opérations utilisent le répertoire de travail de l'intervention (`/tmp/e10_02/`), ses conventions de nommage et le même fichier temporaire `test/services/_ce_e10_02_anomalies_test.dart` ; une copie du journal `_v2` s'y trouve (`/tmp/e10_02/ce_anomalies_v2.log`, 22:47:15) | `[MESURÉ]` |
| **Fait relevé après le commit `9019115`** : le 11/12/2026, entre 23:11 environ et 23:15, un processus `timeout -k 5 300 /bin/bash -l -c cd /home/user/flutter_app && touch -d "2026-12-11 23:05:00" /tmp/ref_obs_2305; obs() { find … -newer … }` était actif, lancé par **le même lanceur** (PID parent 391, même forme `timeout -k 5 <durée> /bin/bash -l -c`) que les commandes de la présente intervention. **Cette commande ne figure pas parmi celles émises par cette intervention.** Sa partie lisible (260 premiers caractères) est une observation en lecture seule ; la suite n'a pas pu être lue. Le fichier `/tmp/ref_obs_2305` (0 o) en est la trace | `[MESURÉ]` |
| Il existe donc **au moins un second émetteur de commandes** sur cette machine, passant par le même lanceur. Les opérations de 22:46 à 23:01 non reportées (renommage, journaux `_v2` et `CIBLEES`, dixième test, relevés `/tmp/e10_02_inst1.txt` et `inst2.txt`) lui sont **vraisemblablement** imputables. Son identité (session parallèle, reprise d'une session antérieure) **n'est pas établie** | `[DÉRIVÉ]` pour l'existence ; `[HYPOTHÈSE]` pour l'imputation |
| Entre 23:04 et 23:16, le reflog ne porte que les trois commits de la présente rectification (23:12:09, 23:14:04, 23:14:20) ; avant chaque commit, l'index a été comparé au disque fichier par fichier (empreintes identiques) ; après, HEAD a été comparé au disque | `[MESURÉ]` |
| **Risque non levé** : tant que ce second émetteur n'est pas identifié et arrêté, un fichier peut être modifié entre un contrôle et un commit. Le contrôle d'empreintes index/disque borne ce risque à l'instant du commit ; il ne l'élimine pas pour les fichiers hors dépôt (`/home/user/journaux/`) | `[DÉRIVÉ]` |
| Le journal `journaux/preuves_e10_02/CE_E10_02_ANOMALIES_PASSAGE_INITIAL_2119.log` (créé à 23:00:22, `+0 −8`, sans AN-6) est la copie à l'octet de `/tmp/e10_02/ce_anomalies.log` du premier passage (21:19:00). Il n'est pas retenu comme preuve | `[MESURÉ]` |
| Aux relevés de 23:04:30 et 23:05:53 : aucun processus `flutter`, `dart` ou `sleep` actif ; aucun fichier du dépôt ni de `journaux/` modifié depuis 23:01:38 ; trois relevés (23:00:22, 23:01:38, 23:05:53) donnent le même HEAD, un arbre propre et les mêmes empreintes. *Cette ligne ne vaut que pour ces instants : voir le fait relevé ensuite, ci-dessous* | `[MESURÉ]` |
| Fichiers de `test/` commités : empreintes identiques à celles relevées avant la suite complète à 6 000 tests. `lib/` : inchangé | `[MESURÉ]` |

**Limite déclarée.** Les fichiers `tool/journaux/e10_02_ce_anomalies_*`
n'étaient pas suivis par git avant le commit : `git status` ne pouvait pas
signaler que leur contenu avait changé entre leur première écriture et
`git add`. Le contrôle d'empreintes fait avant le commit portait sur `test/` et
`lib/`, **pas sur ces deux fichiers**. C'est ce défaut de contrôle qui a laissé
passer l'écart R-1.

---

## PÉRIMÈTRE RESTANT D'É10 RENFORCÉE

**Aucune exigence des LOTS 1, 2 et 3 n'est déclarée conforme à ce stade sur la
seule base des rapports antérieurs.** L'inventaire exhaustif correspondant aux
§4.1 à §4.4 de la consigne est établi **ci-dessous**, section
« INVENTAIRE EXHAUSTIF DU PÉRIMÈTRE D'É10 RENFORCÉE » (§A à §D), où chaque
exigence reçoit sa ligne et son statut réel. Ce document est référencé par
`docs/FEUILLE_DE_ROUTE_GENERALE.md` **§33**, qui en est l'acte d'engagement.

**Points inscrits au registre** (les sept d'origine, six anomalies, une réserve) :

| Référence | Objet | Statut |
|---|---|---|
| E10-01 | Validation numérique `identiteDepuisContenu` | `CORRECTION VALIDÉE` |
| E10-02 | Identités valides contradictoires, portée de CP-18 | `ANOMALIE DÉMONTRÉE` (E10-08) — index, résolution, raccordement, purge, conservation démontrés conformes |
| E10-03 | Repli `0.0` du décodeur | `CORRIGÉ ET MESURÉ` — `1662c1c` : `_Decoder`, `_JsonLite` et `?? 0.0` **supprimés** ; `LectureClassement.illisible(motif)` (motif nommé). Témoins DU-01…04 verts |
| E10-04 | Comparaison PMU seul sans état S | `À VÉRIFIER` |
| E10-05 | Dernier état S vs verrou T−10 | `À VÉRIFIER` |
| E10-06 | Contradictions L0 / L1 | `CONFORME ET MESURÉ` — `cc25735` ; `estBonConseil` prouvé sur sources contradictoires (AFF-02, 20/20) |
| E10-07 | Profondeurs non mesurables | `CONFORME ET MESURÉ` — `cc25735` ; les **quatre états** d'une profondeur sont NOMMÉS (`EtatMesureProfondeur`) et affichés ; `bornesWilson95` rend `—` sur effectif nul (AFF-01) |
| E10-08 | L1 : clé de stockage ≠ identité portée | `ANOMALIE DÉMONTRÉE` — décision requise |
| E10-09 | L1 : troncature et saturation dans `fromJson` | `ANOMALIE DÉMONTRÉE` |
| E10-10 | L1 : entrée dans le shard d'un autre mois | `ANOMALIE DÉMONTRÉE` |
| E10-11 | `pourCourse` filtre par `.toInt()` | `ANOMALIE DÉMONTRÉE` |
| E10-12 | Purge : colonne et contenu désaccordés | `ANOMALIE DÉMONTRÉE` (purge désactivée) |
| E10-13 | L1 : shard illisible écrasé | `ANOMALIE DÉMONTRÉE` |
| E10-R1 | Précision du décodage JSON | Réserve **ouverte** |

**É10 renforcée n'est pas terminée.** `E10-03`, `E10-06` et `E10-07` sont
instruits et **mesurés** (statuts ci-dessus, alignés sur le registre du
15/12/2026). Restent à instruire **une à une** : `E10-04` et `E10-05`.
`E10-08` à `E10-13` ne sont **ni** corrigées **ni** closes.

---

## INVENTAIRE EXHAUSTIF DU PÉRIMÈTRE D'É10 RENFORCÉE

`[DÉCLARÉ]` Cet inventaire recense les exigences à instruire, **lot par lot**.
Il ne déclare **aucune** conformité. Chaque ligne porte son statut réel au
11/12/2026 — et ce statut est `À VÉRIFIER` partout où aucune contre-épreuve
n'exerce le parcours jusqu'au consommateur final.

**Le nombre de lignes n'est pas un indicateur d'avancement.** Une exigence
`À VÉRIFIER` ne devient ni `CONFORME PAR LECTURE` ni `CONFORME ET DÉMONTRÉ` par
le simple fait qu'un test portant un nom voisin existe.

### §A — LOT 1 : socle de persistance et intégrité

| Réf. | Exigence | Preuve candidata | Statut |
|---|---|---|---|
| E10-L1-01 | Socle SQLite opérationnel (ouverture réelle, pas de repli) | `PontElo.ouvrir`, harnais CP | `À VÉRIFIER` |
| E10-L1-02 | Migrations **additives** uniquement | `schema_sqlite.dart` | `À VÉRIFIER` |
| E10-L1-03 | Intégrité des données (`PRAGMA integrity_check`) | `DepotSqlite.integrite()` | `CONFORME PAR LECTURE DU CODE UNIQUEMENT` |
| E10-L1-04 | Contraintes et relations entre tables | `schema_sqlite.dart` (UNIQUE, NOT NULL) | `À VÉRIFIER` |
| E10-L1-05 | Identités techniques historiques (`co_`) | `cleCourse:177` | `CONFORME PAR LECTURE DU CODE UNIQUEMENT` |
| E10-L1-06 | Identités canoniques (`ci_`) | `cleCourseIdentite:212` | `CONFORME PAR LECTURE DU CODE UNIQUEMENT` |
| E10-L1-07 | Identités PMU (`R..C.._ddmmyyyy`) | `IdentiteCoursePmu.courseKey:115` | `CONFORME ET DÉMONTRÉ` (ID-1, ID-17) |
| E10-L1-08 | Mécanismes de rapprochement | `construireIndexIdentites`, rapprochement exact `:1083` / `:1243` | `CONFORME ET DÉMONTRÉ` (IC-1, IC-2, IC-4 ; mutations M4, M6, M7 — E10-02 ; état antérieur : `À VÉRIFIER`) |
| E10-L1-09 | Protections contre les collisions | `ResolutionIdentitePmu` | `CONFORME ET DÉMONTRÉ` (IC-3 ; mutations M1, M5 — E10-02. Protection **inatteignable** en production, la garantie effective étant structurelle. Historique : `ANOMALIE DÉMONTRÉE` en R16 ; statut du 11/12 attribué sur des preuves qui ne couvraient pas ce mécanisme — voir E10-02) |
| E10-L1-10 | Conservation des pronostics | `pronostics.resultat_officiel` | `À VÉRIFIER` |
| E10-L1-11 | Conservation des observations permanentes | — | `À VÉRIFIER` |
| E10-L1-12 | Conservation **illimitée** des résultats officiels | `ResultatOfficielRepository` | `ANOMALIE DÉMONTRÉE` (E10-13 ; état antérieur : `À VÉRIFIER`) |
| E10-L1-13 | Protections de purge | `kPurgeE1CActivee = false` | `ANOMALIE DÉMONTRÉE` (E10-12, latente : purge désactivée. Non-contamination entre courses voisines démontrée par IC-5 ; état antérieur : `À VÉRIFIER`) |
| E10-L1-14 | Mécanismes de sauvegarde | — | `À VÉRIFIER` |
| E10-L1-15 | Restaurations | `e4_b4_arb40_*` | `À VÉRIFIER` (**cf. E10-08, E10-09, E10-10** : la restauration L1 admet des entrées incohérentes ; **cf. E10-R1**) |
| E10-L1-16 | Réinitialisations | `l2_e5_arb55_reset_test.dart` | `À VÉRIFIER` |
| E10-L1-17 | Interruptions et reprises | `l2_e5_arb55_restauration_test.dart` | `À VÉRIFIER` |
| E10-L1-18 | Concurrence des écritures | `_executeur` / zones transactionnelles | `CONFORME PAR LECTURE DU CODE UNIQUEMENT` |
| E10-L1-19 | Protection des connaissances historiques | **19 critères** | `À VÉRIFIER` |
| E10-L1-20 | Capture authentique de T₀ | `RaccordementCycleT0` | `CONFORME ET DÉMONTRÉ` (harnais CP) |
| E10-L1-21 | Acquisition et lecture des données externes admissibles | `lecture_externe_t0.dart` | `À VÉRIFIER` |
| E10-L1-22 | Raccordements réels avec la production | — | `À VÉRIFIER` |

### §B — LOT 2 : analyse de contrôle et actualisation IA + PMU

| Réf. | Exigence | Preuve candidata | Statut |
|---|---|---|---|
| E10-L2-01 | Première analyse authentique à T₀ | `IaPronosticEngine.analyserCourse` | `CONFORME ET DÉMONTRÉ` (harnais CP) |
| E10-L2-02 | Gel du score initial B | `c56_pronostic_initial` | `À VÉRIFIER` |
| E10-L2-03 | Gel **effectif** des paramètres IA | `IaMemoryService` | `À VÉRIFIER` |
| E10-L2-04 | Admissibilité temporelle des données externes | `lecture_externe_t0.dart` | `À VÉRIFIER` |
| E10-L2-05 | Analyse de contrôle `C(t)` | `PersistanceActualisationT0` | `À VÉRIFIER` |
| E10-L2-06 | Calcul du score actualisé `S(t)` | `S = B + [C−C₀] + λE` | `À VÉRIFIER` |
| E10-L2-07 | Réutilisation du moteur historique | — | `À VÉRIFIER` |
| E10-L2-08 | **Absence de deuxième moteur IA** | — | `CONFORME PAR LECTURE DU CODE UNIQUEMENT` |
| E10-L2-09 | **Absence de double apprentissage** | — | `À VÉRIFIER` |
| E10-L2-10 | **Absence de 2ᵉ `IaPronostic` historique** | — | `À VÉRIFIER` |
| E10-L2-11 | Déclencheurs d'actualisation | `DeclencheurT10` | `À VÉRIFIER` |
| E10-L2-12 | Fenêtre `R = 30 min` | `kFenetreVerrouillageT10` | `CONFORME PAR LECTURE DU CODE UNIQUEMENT` |
| E10-L2-13 | Replanification | — | `À VÉRIFIER` |
| E10-L2-14 | Changements d'heure de départ | — | `À VÉRIFIER` (**cf. E10-05**) |
| E10-L2-15 | Verrouillage T−10 | `l3_e9_brique7_verrouillage_normal_test.dart` | `À VÉRIFIER` (**cf. E10-05**) |
| E10-L2-16 | Interruptions et reprises | — | `À VÉRIFIER` |
| E10-L2-17 | Protections de génération | `l3_e9_brique4_panneau_test.dart` (P5/P6) | `À VÉRIFIER` |
| E10-L2-18 | Resets et restaurations | — | `À VÉRIFIER` |
| E10-L2-19 | Mesures M1, M2, M3 | `MesureM1M2M3` | `CONFORME ET DÉMONTRÉ` (CP-14) |
| E10-L2-20 | Cohérence mathématique `λ=0 ⇒ M2=0, M3=M1` | CP-14 | `CONFORME ET DÉMONTRÉ` |
| E10-L2-21 | **Absence de recalcul rétroactif** | — | `À VÉRIFIER` |
| E10-L2-22 | **Absence de fuite de données tardives** | — | `À VÉRIFIER` |

### §C — LOT 3 : historisation, projections, affichage, statistiques

| Réf. | Exigence | Preuve candidata | Statut |
|---|---|---|---|
| E10-L3-01 | Historisation des états | `c56_actualisation` | `À VÉRIFIER` |
| E10-L3-02 | Archivage | `pronostics.archive` | `À VÉRIFIER` |
| E10-L3-03 | Conservation nominative | `l3_e8_conservation_nominative_test.dart` | `À VÉRIFIER` |
| E10-L3-04 | Intégrité des identités de course | E10-01, E10-09, E10-11 | `ANOMALIE DÉMONTRÉE` (E10-09 et E10-11 : la troncature subsiste sur deux autres sites. Historique : `CORRECTION VALIDÉE`, qui reste acquise pour `identiteDepuisContenu`) |
| E10-L3-05 | Source **commune** des projections | — | `À VÉRIFIER` |
| E10-L3-06 | Consommateurs réels de cette source | — | `À VÉRIFIER` |
| E10-L3-07 | Double pronostic | — | `À VÉRIFIER` |
| E10-L3-08 | Auras jaunes et rouges | — | `À VÉRIFIER` |
| E10-L3-09 | Fenêtres explicatives | — | `À VÉRIFIER` |
| E10-L3-10 | Consultations avec et sans aura | — | `À VÉRIFIER` |
| E10-L3-11 | Écrans et panneaux concernés | `statistiques_comparatives_panel.dart` | `À VÉRIFIER` |
| E10-L3-12 | Les **quatre références temporelles** | — | `À VÉRIFIER` (**cf. E10-04**) |
| E10-L3-13 | Cohortes appariées | — | `À VÉRIFIER` (**cf. E10-04**) |
| E10-L3-14 | Classements initiaux et actualisés | `lireEtatB`, `lireDernierEtatS` | `CONFORME ET DÉMONTRÉ` (CP-14) |
| E10-L3-15 | Résultats officiels | L0 / L1 | `ANOMALIE DÉMONTRÉE` (E10-08, ouverte) ; **E10-06 instruit** : `CONFORME ET MESURÉ` (`cc25735`, AFF-02) |
| E10-L3-16 | Rapports PMU | `RapportPmu` | `À VÉRIFIER` |
| E10-L3-17 | Simulations financières | `simulerPari` | `CONFORME ET DÉMONTRÉ` (CP-1, CP-13) |
| E10-L3-18 | Gains, pertes, remboursements | `VerdictGain` | `À VÉRIFIER` |
| E10-L3-19 | Calculs de ROI | — | `À VÉRIFIER` |
| E10-L3-20 | Mesures M1/M2/M3 affichées | panneau `:1527-1556` | `CONFORME ET DÉMONTRÉ` (CP-13, mutation D2) |
| E10-L3-21 | **Effectifs réellement mesurables** | `profondeursExaminables` | `À VÉRIFIER` (**cf. E10-07**) |
| E10-L3-22 | Catégories d'ajustements | `qualifierAjustementsCourse` | `CONFORME ET DÉMONTRÉ` (mutation D4) |
| E10-L3-23 | **Données non évaluables** | `Non évaluable` | `À VÉRIFIER` (**cf. E10-07**) |
| E10-L3-24 | Clôtures temporelles | — | `À VÉRIFIER` |
| E10-L3-25 | Raccordements L0/L1 | `arriveeOfficiellePourIdentite:1153` | `À VÉRIFIER` (**cf. E10-06, E10-08**) |
| E10-L3-26 | Corrections D1 à D6 | CP-13 + 4 mutations | `CONFORME ET DÉMONTRÉ` (mutations D1-D4) |
| E10-L3-27 | Contre-épreuves CP-1 à CP-18 | `l3_e9_d1_d4_panneau_raccordement_test.dart` | `CONFORME ET DÉMONTRÉ` (18/18 vertes. **Portée de CP-18 qualifiée par E10-02** : identité invalide ou absente seulement ; les identités valides contradictoires sont couvertes par IC-1 à IC-5) |
| E10-L3-28 | Repli numérique `0.0` | `_Decoder._nombre` | `À VÉRIFIER` (**cf. E10-03**) |

**Note sur D5 et D6** : D5 (clé `co_` transmise aux services PMU) et D6
(`_Decoder._nombre` rendait toujours `double`) ont été corrigés en R16. D5 est
vérifié par le type `cleCoursePmu` du `_CourseCandidate` ; D6 par ID-2 (un `7.0`
reste accepté comme entier exact). **Leur couverture complète n'est pas
revendiquée ici** : E10-03 instruit le repli `0.0` du même décodeur.

### §D — Non-régression historique

| Réf. | Exigence | Statut |
|---|---|---|
| E10-NR-01 | Les **19 critères** historiques | `À VÉRIFIER` — `AUDIT_FONCTIONNEL_19_CRITERES.md` à réexécuter |
| E10-NR-02 | Scores historiques | `À VÉRIFIER` |
| E10-NR-03 | Poids bruts (Σ = 1,26) | `À VÉRIFIER` |
| E10-NR-04 | Poids normalisés (Σ = 1) | `À VÉRIFIER` |
| E10-NR-05 | Formules historiques | `À VÉRIFIER` |
| E10-NR-06 | Descente de gradient | `À VÉRIFIER` — `test/audit/apprentissage_*` |
| E10-NR-07 | Apprentissage | `À VÉRIFIER` |
| E10-NR-08 | Seuils IA | `À VÉRIFIER` |
| E10-NR-09 | Compteurs | `À VÉRIFIER` |
| E10-NR-10 | TOP3 learning | `À VÉRIFIER` |
| E10-NR-11 | ELO | `À VÉRIFIER` — `v2_d3_elo_isolate_test.dart` |
| E10-NR-12 | Calibration | `À VÉRIFIER` |
| E10-NR-13 | Recommandations | `À VÉRIFIER` |
| E10-NR-14 | Règles financières PMU | `À VÉRIFIER` |
| E10-NR-15 | Mécanismes historiques protégés (§9) | `À VÉRIFIER` |

**Aucune de ces exigences n'a été instruite dans cette intervention.** Elles
restent toutes `À VÉRIFIER`. Le fait que la suite complète soit verte
(`+5982 ~1`) **ne les démontre pas** : c'est exactement la leçon de `d0b5859`,
où 5 937 tests verts coexistaient avec quatre défauts de raccordement.

### Bilan de l'inventaire

`[MESURÉ]` Décompte obtenu par **comptage programmatique** des 87 lignes du
registre ci-dessus (extraction des références `E10-L1|L2|L3|NR-nn` et de leur
cellule de statut). **La somme des statuts égale le nombre de lignes** — ce
contrôle est explicite, un tableau de bilan antérieur ne totalisait pas.

| Lot | Lignes | `À VÉRIFIER` | `CONFORME PAR LECTURE` | `CONFORME ET DÉMONTRÉ` | `CORRECTION VALIDÉE` | `ANOMALIE DÉMONTRÉE` |
|---|---|---|---|---|---|---|
| LOT 1 | 22 | 12 | 4 | 4 | 0 | 2 |
| LOT 2 | 22 | 17 | 2 | 3 | 0 | 0 |
| LOT 3 | 28 | 20 | 0 | 6 | 0 | 2 |
| NON-RÉGRESSION | 15 | 15 | 0 | 0 | 0 | 0 |
| **Total** | **87** | **64** | **6** | **13** | **0** | **4** |

**Contrôle de cohérence** `[MESURÉ]` : 64 + 6 + 13 + 0 + 4 = **87**. Chaque ligne porte
**un seul** statut courant, pris en tête de sa cellule ; les états antérieurs y
sont rappelés entre parenthèses.

**Mouvements du 11/12/2026 (E10-02)** `[MESURÉ]` :

| n° | Ligne | Avant | Après |
|---|---|---|---|
| 1 | E10-L1-08 | `À VÉRIFIER` | `CONFORME ET DÉMONTRÉ` |
| 2 | E10-L1-12 | `À VÉRIFIER` | `ANOMALIE DÉMONTRÉE` |
| 3 | E10-L1-13 | `À VÉRIFIER` | `ANOMALIE DÉMONTRÉE` |
| 4 | E10-L3-04 | `CORRECTION VALIDÉE` | `ANOMALIE DÉMONTRÉE` |
| 5 | E10-L3-15 | `À VÉRIFIER` | `ANOMALIE DÉMONTRÉE` |

*(La première colonne est un numéro d'ordre : seules les lignes de l'inventaire
§A à §D commencent par une référence `E10-Lx-nn` / `E10-NR-nn`, ce qui permet de
recompter les statuts par simple motif.)*

Bilan précédent : 68 / 6 / 12 / 1 / 0. E10-L1-09 conserve son statut, désormais
fondé sur des preuves qui portent sur son mécanisme.

**Le nombre de 87 n'est pas un plafond.** Toute exigence historique manquante
découverte ultérieurement doit être ajoutée avec sa source. *Rectification : le
rapport du 11/12/2026 affirmait que ce document l'énonçait déjà ; ce n'était pas
le cas.* Aucune ligne n'a été ajoutée dans cette intervention : les six
anomalies se rattachent à des exigences déjà inscrites.

`[DÉRIVÉ]` **64 exigences sur 87 restent à vérifier**, 6 ne sont conformes que
par lecture du code, 13 sont démontrées, **4 portent une anomalie démontrée et
non corrigée**. Une suite verte à 6 000 tests coexiste avec ces quatre lignes :
aucune des dix contre-épreuves d'anomalie (neuf faits distincts, AN-6 éprouvé
deux fois) n'appartenait à la suite. *Rectifié : « neuf » écrit à tort.*

**Fin de l'inventaire.**
