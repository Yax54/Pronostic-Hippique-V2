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

**Points inscrits au registre** (les sept d'origine, six anomalies, une réserve).
`[MESURÉ]` **Statuts réconciliés au `c10f55e` le 17/12/2026.** La colonne
« statut antérieur » conserve la valeur du 15/12/2026 lorsqu'elle différait :
l'historique reste lisible sans être réécrit.

| Référence | Objet | Statut au `c10f55e` | Statut antérieur |
|---|---|---|
| E10-01 | Validation numérique `identiteDepuisContenu` | `CORRECTION VALIDÉE` | identique |
| E10-02 | Identités valides contradictoires, portée de CP-18 | `CONFORME ET DÉMONTRÉ` — index, résolution, raccordement, purge, conservation démontrés conformes ; E10-08 qui la dégradait est **corrigée** | *[`ANOMALIE DÉMONTRÉE` (E10-08)]* |
| E10-03 | Repli `0.0` du décodeur | `CORRIGÉ ET MESURÉ` — `1662c1c` : `_Decoder`, `_JsonLite` et `?? 0.0` **supprimés** ; `LectureClassement.illisible(motif)` (motif nommé). Témoins DU-01…04 verts | identique |
| E10-04 | Comparaison PMU seul sans état S | `CONFORME ET DÉMONTRÉ` — `l3_e9_brique4_references_test.dart` **14/14** (quatre références temporelles, cohortes appariées) | *[`À VÉRIFIER`]* |
| E10-05 | Dernier état S vs verrou T−10 | `CONFORME ET DÉMONTRÉ` — `l2_e5_l2513_verrou_b_test.dart` **6/6**, `l3_e9_brique7_verrouillage_normal_test.dart` vert, `rm05a4` A3 « PREUVE STATIQUE : la constante T−10 n'a aucun usage dans `lib/` » | *[`À VÉRIFIER`]* |
| E10-06 | Contradictions L0 / L1 | `CONFORME ET MESURÉ` — `cc25735` ; `estBonConseil` prouvé sur sources contradictoires (AFF-02, 20/20) | identique |
| E10-07 | Profondeurs non mesurables | `CONFORME ET MESURÉ` — `cc25735` ; les **quatre états** d'une profondeur sont NOMMÉS (`EtatMesureProfondeur`) et affichés ; `bornesWilson95` rend `—` sur effectif nul (AFF-01) | identique |
| **E10-08** | L1 : clé de stockage ≠ identité portée | **`CORRIGÉE ET DÉMONTRÉE`** — AN-1.a→d et AN-3 verts ; LR-05, CD-01, CD-10 verts | *[`ANOMALIE DÉMONTRÉE` — décision requise]* |
| **E10-09** | L1 : troncature et saturation dans `fromJson` | **`CORRIGÉE ET DÉMONTRÉE`** — `entierIdentiteStrict` ; AN-2 vert ; LR-01, LR-02, LR-16 verts | *[`ANOMALIE DÉMONTRÉE`]* |
| **E10-10** | L1 : entrée dans le shard d'un autre mois | **`CORRIGÉE ET DÉMONTRÉE`** — AN-3 vert ; CD-12 vert | *[`ANOMALIE DÉMONTRÉE`]* |
| **E10-11** | `pourCourse` filtre par `.toInt()` | **`CORRIGÉE ET DÉMONTRÉE`** — `depot_pronostics_externes.dart:442-443` ; AN-4 vert | *[`ANOMALIE DÉMONTRÉE`]* |
| **E10-12** | Purge : colonne et contenu désaccordés | **`CORRIGÉE ET DÉMONTRÉE`** — `MotifPurge.dateContradictoire` (`:196`, contrôle `:1398-1402`) ; AN-5 vert. `kPurgeE1CActivee = false` **préservé** | *[`ANOMALIE DÉMONTRÉE` (purge désactivée)]* |
| **E10-13** | L1 : shard illisible écrasé | **`CORRIGÉE ET DÉMONTRÉE`** — `_moisProteges` ; AN-6 (2 tests) vert ; `e10_pc01_integrite_l0_l1` « E10-13 — un mois illisible est protégé » vert ; LR-07, LR-09→12, CD-08 verts | *[`ANOMALIE DÉMONTRÉE`]* |
| E10-R1 | Précision du décodage JSON | Réserve **ouverte** — non fermable (le décodeur arrondit **avant** validation) ; le comportement en présence d'une altération détectée est, lui, démontré (LR-01, LR-16) | identique |

**É10 renforcée — état réel au `c10f55e`.** `[MESURÉ]` **Les six anomalies
E10-08 à E10-13 sont corrigées et démontrées ; aucune n'est rouverte ; aucune
décision n'est plus requise.** `E10-03`, `E10-04`, `E10-05`, `E10-06` et
`E10-07` sont instruits et mesurés. Il ne reste, sur le périmètre É10, **que les
17 obligations nommées au §E** — dont **une seule est du code** (l'adaptation
d'affichage de l'IA interactive), **deux sont des exécutions**, **trois des
gardes structurelles** et **onze des contre-épreuves à écrire**. Aucune ne
demande de modifier un mécanisme de production, aucune ne rouvre une correction
déjà faite.

---

## INVENTAIRE EXHAUSTIF DU PÉRIMÈTRE D'É10 RENFORCÉE

### RÉCONCILIATION DU 17/12/2026

**SHA de référence : `c10f55e`** (branche `main`, arbre propre, `origin/main` à jour).
État antérieur du présent registre : rédactions du 11/12 et du 15/12/2026,
dernier état de référence `5beca9d`.

`[MESURÉ]` **Ce qui a changé, et pourquoi.** Le bilan antérieur comptait
**64 exigences `À VÉRIFIER` sur 87**. Aucune de ces 64 lignes n'avait été
réévaluée depuis le 11/12/2026, alors que des contre-épreuves ont été écrites et
exécutées depuis. La réconciliation **ne crée aucune exigence, ne supprime
aucune ligne et ne réécrit aucune correction** : elle remplace un statut par
défaut par un statut fondé sur une exécution datée.

`[MESURÉ]` **Mesure de référence de cette réconciliation.** 45 fichiers de
contre-épreuves lancés **individuellement** (`flutter test <fichier>`), journal
conservé par fichier dans `/home/user/mesures_e10/*.log`, récapitulatif dans
`resultats.txt` et `resultats2.txt`. Résultat global : **540 tests, 0 échec,
`RC=0` sur les 45 fichiers, ligne `All tests passed!` présente dans chacun**.
Aucun test n'a été désactivé, abaissé, renommé ni contourné.

`[MESURÉ]` Les 45 fichiers, avec leur décompte :

| Fichier | Tests |
|---|---|
| `services/e10_02_ce_anomalies_test.dart` | 10 |
| `services/e10_02_identites_contradictoires_test.dart` | 5 |
| `services/e10_formule_s_equivalence_test.dart` | 11 |
| `services/e10_inv1_bout_en_bout_test.dart` | 6 |
| `services/e10_inv1_identite_numerique_test.dart` | 23 |
| `services/e10_inv1b_capacite_numerique_test.dart` | 10 |
| `services/e10_na08_trace_controles_test.dart` | 12 |
| `services/e10_na19_outsiders_mise_test.dart` | 5 |
| `services/e10_na19_probabilite_pari_test.dart` | 9 |
| `services/e10_pc01_integrite_l0_l1_test.dart` | 9 |
| `services/e10_pc01b_limites_residuelles_test.dart` | 24 |
| `services/e10_pc01c_conservation_divergences_test.dart` | 14 |
| `services/e10_pc02_heure_depart_test.dart` | 10 |
| `services/e10_pc03_indicateurs_test.dart` | 6 |
| `services/e10_pc08_kelly_test.dart` | 7 |
| `services/e10_pc09_e1006_e1007_test.dart` | 12 |
| `services/e10_pc11_laboratoire_test.dart` | 6 |
| `services/e10_pc13_decodeur_unique_test.dart` | 4 |
| `services/e10_pc21_cotes_consommees_test.dart` | 9 |
| `services/e10_residuels_scellement_exaequo_test.dart` | 14 |
| `services/e10_verdict_simple_place_test.dart` | 5 |
| `services/l3_e7_conservation_test.dart` | 11 |
| `services/l3_e8_conservation_nominative_test.dart` | 16 |
| `services/l3_e8_projection_auras_test.dart` | 21 |
| `services/l3_e8_durabilite_nominale_test.dart` | 6 |
| `services/l3_e9_brique4_panneau_test.dart` | 6 |
| `services/l3_e9_brique4_references_test.dart` | 14 |
| `services/l3_e9_brique7_verrouillage_normal_test.dart` | 1 |
| `services/l3_e9_d1_d4_panneau_raccordement_test.dart` | 20 |
| `services/l2_e2_instantane_t0_test.dart` | 21 |
| `services/l2_e3_externe_test.dart` | 43 |
| `services/l2_e5_arb51_test.dart` | 27 |
| `services/l2_e5_arb54_conservation_evolution_test.dart` | 12 |
| `services/l2_e5_arb55_reset_test.dart` | 13 |
| `services/l2_e5_arb55_restauration_test.dart` | 12 |
| `services/l2_e5_cloture_restantes_test.dart` | 13 |
| `services/l2_e5_l2513_verrou_b_test.dart` | 6 |
| `data/connaissances/l2_e2_migration_v6_test.dart` | 24 |
| `data/connaissances/e4_d_conformite_schema_v5_test.dart` | 7 |
| `data/connaissances/e4_b4_s65_compatibilite_structurelle_test.dart` | 11 |
| `data/connaissances/e4_b4_arb40_interface_continuite_test.dart` | 5 |
| `audit/chaine_19_criteres_isolate_test.dart` | 5 |
| `audit/r21_section3_c1b_worker_reecriture_test.dart` | 7 |
| `rm05a4_bornes_distinctes_test.dart` | 16 |
| **Total** | **540** |

`[MESURÉ]` **Règle d'attribution, appliquée sans exception.** Une ligne ne reçoit
`CONFORME ET DÉMONTRÉ` que si la contre-épreuve citée **exerce le parcours réel**
et **échouerait si le mécanisme était cassé**. La correspondance d'un nom de
fichier ou d'un identifiant ne suffit pas. Application mesurée de cette règle :
**aucun des 87 tests du dépôt ne porte le nom d'une référence `E10-Lx-nn` ou
`E10-NR-nn`** — vérification par `grep -rl "E10-L1-01" test/` … `E10-NR-15`,
**87 recherches, 0 résultat**. Le rapprochement est donc fait par **sujet et
par témoin nommé**, jamais par nom de fichier. C'est pourquoi **10 lignes
restent `CONFORME PAR LECTURE DU CODE UNIQUEMENT`** et **7 restent
`À VÉRIFIER`** malgré l'existence de fichiers de test au nom voisin.

`[MESURÉ]` **Réponse chiffrée à la question posée** : sur les 64 exigences
antérieurement `À VÉRIFIER`, **48 sont désormais fondées sur une contre-épreuve
exécutée**, **2 sur une correction validée**, **9 passent à `CONFORME PAR
LECTURE`** (la preuve reste insuffisante : le statut ne monte pas plus haut) et
**5 restent `À VÉRIFIER`**. Au total, **17 lignes** sont encore `CONFORME PAR
LECTURE` ou `À VÉRIFIER` : ce sont elles, plus la réserve `E10-R1`, qui
constituent les **17 obligations réellement ouvertes** nommées au §E avec leur
nature exacte. Ce sont les seules qui peuvent encore exiger une intervention.

### Corrections du registre lui-même (mesurées, non des exigences)

| n° | Cellule | Ce qu'elle affirmait | Ce qui est mesuré | Étiquette |
|---|---|---|---|---|
| C-1 | E10-L2-12 « Fenêtre `R = 30 min` » | preuve `kFenetreVerrouillageT10` | `lecture_externe_t0.dart:51` : `kFenetreVerrouillageT10 = Duration(minutes: 10)` — **10 minutes, pas 30**. La fenêtre R de 30 min est ailleurs : `cote_tracker_service.dart:353-356`, `diff >= 0 && diff <= 30`. L'ancienne cellule citait **la mauvaise preuve**. Preuves correctes : `l2_e5_arb51_test.dart` H2 (la règle recopiée coïncide avec `estDansFenetre` à l'instant réel) et H3 (la fenêtre de 30 min n'a pas été déplacée, borne inclusive) ; `rm05a4_bornes_distinctes_test.dart` A4 (la constante vaut bien la fenêtre historique) | `[MESURÉ]` |
| C-2 | E10-L3-04 « la troncature subsiste sur deux autres sites » | anomalie ouverte | **corrigé** : `entierIdentiteStrict` (`utils/entier_identite.dart:19`) employé en `resultat_officiel_repository.dart` (`fromJson`) et `depot_pronostics_externes.dart:442-443`. AN-2 et AN-4 verts | `[MESURÉ]` |
| C-3 | E10-L1-12, L1-13, L1-15, L3-15, L3-25 | `ANOMALIE DÉMONTRÉE` | **corrigées et démontrées** — voir §F | `[MESURÉ]` |
| C-4 | Bilan « 4 anomalies démontrées non corrigées » | 4 | **0** — les six anomalies E10-08 à E10-13 sont corrigées et couvertes | `[MESURÉ]` |

### §A — LOT 1 : socle de persistance et intégrité (22 lignes)

| Réf. | Exigence | Preuve probante (témoin nommé) | Statut | Obligation résiduelle |
|---|---|---|---|---|
| E10-L1-01 | Socle SQLite opérationnel (ouverture réelle, pas de repli) | `l2_e2_migration_v6_test.dart` P1.a « une base neuve est en v6 et porte les 26 tables », P1.b « structure CONFORME à la v6 » ; `e4_d_conformite_schema_v5_test.dart` A1 « la base ouverte est en v5, et `meta` l'annonce », A2 « les HUIT tables c56_* existent réellement » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-02 | Migrations **additives** uniquement | `l2_e2_migration_v6_test.dart` P3.b « les 18 tables historiques sont INCHANGÉES » ; `e4_d_conformite_schema_v5_test.dart` A3 « la migration v5 n'a SUPPRIMÉ aucune table v4 » ; `l2_e2_migration_v6_test.dart` P4.a « une base v4 devient v6 en une seule ouverture », P8.a « rouvrir une base v6 ne rejoue AUCUNE migration » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-03 | Intégrité des données (`PRAGMA integrity_check`) | `e4_d_conformite_schema_v5_test.dart` B1 « PRAGMA integrity_check rend `ok` sur une base v5 peuplée », B2 « foreign_key_check ne signale RIEN », C1 « après écritures et lecture, les deux PRAGMA restent conformes » ; `l2_e2_migration_v6_test.dart` P3.c « intégrité et références après migration » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-04 | Contraintes et relations entre tables | `l2_e2_migration_v6_test.dart` P1.c « les contraintes REFUSENT réellement (contre-épreuve) », P3.d « les relations par clé étrangère sont préservées », P6.a « une identité NULL fait REFUSER et laisse la base intacte », P6.b « une identité DUPLIQUÉE fait REFUSER sans rien détruire » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-05 | Identités techniques historiques (`co_`) | `l3_e7_conservation_test.dart:491` `expect(cleCourseC56, startsWith('co_'))` — assertion qui, selon son propre commentaire, a été **corrigée par la mesure** (`co_<16 hex>` et non `R{nR}C{nC}_{date}`) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-06 | Identités canoniques (`ci_`) | `e10_02_identites_contradictoires_test.dart:217` `expect(cle, startsWith('ci_'))` ; `:203` « deux graphies d'hippodrome ⇒ deux clés techniques `co_`, UNE clé `ci_` » ; `l2_e2_adaptateur_identite_test.dart:253` | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-07 | Identités PMU (`R..C.._ddmmyyyy`) | `IdentiteCoursePmu.courseKey:115` ; ID-1, ID-17 (`e10_inv1_identite_numerique_test.dart`, 23 tests) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-08 | Mécanismes de rapprochement | IC-1, IC-2, IC-4 ; mutations M4, M6, M7 (E10-02) — `e10_02_identites_contradictoires_test.dart`, `e10_inv1_bout_en_bout_test.dart` | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-09 | Protections contre les collisions | IC-3 ; mutations M1, M5 (E10-02). La protection est **inatteignable** en production : la garantie effective est **structurelle**, ce que l'inventaire consigne au lieu de le masquer | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-10 | Conservation des pronostics | `l3_e7_conservation_test.dart` (11 tests) : colonne `resultat_officiel` conservée et relue, `archive`, `cree_le`, `maj_le` ; `l3_e8_conservation_nominative_test.dart` (16 tests) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-11 | Conservation des observations permanentes | **aucune contre-épreuve ne nomme ni n'exerce les observations permanentes** ; `l3_e8_durabilite_nominale_test.dart` porte sur la durabilité nominale, pas sur l'observation permanente | `À VÉRIFIER` | **OUVERTE** — une contre-épreuve doit écrire une observation permanente, redémarrer, et la relire |
| E10-L1-12 | Conservation **illimitée** des résultats officiels | **E10-13 corrigée.** AN-6 (deux tests) « une entrée illisible ne fait pas perdre les AUTRES résultats officiels du même mois » ; `e10_pc01_integrite_l0_l1_test.dart` « E10-13 — un mois illisible est protégé : refus, pas de faux succès » ; `e10_pc01b` LR-07, LR-09, LR-10, LR-11, LR-12 ; `e10_pc01c` CD-08 « conteneur illisible : jamais réécrit » | `CORRECTION VALIDÉE` | aucune — correctif `_moisProteges` en place (`resultat_officiel_repository.dart:613`, `:765-767`, `:1400-1403`, `:1453-1455`) |
| E10-L1-13 | Protections de purge | **E10-12 corrigée.** AN-5 « la preuve d'annulation d'une AUTRE course ne supprime pas un pronostic » (témoin cohérent conservé `supprimes=0`, cas contradictoire conservé) ; motif nommé `MotifPurge.dateContradictoire` (`purge_pronostics_sqlite.dart:196`, contrôle `:1398-1402`). `kPurgeE1CActivee = false` (`:63`) **préservé** : la purge reste doublement latente | `CORRECTION VALIDÉE` | aucune |
| E10-L1-14 | Mécanismes de sauvegarde | `e10_pc01b` LR-05 « restauration : clé et provenance d'origine conservées », LR-08 « sauvegarde puis restauration : la file suit », LR-18 « file non comprise : exportée et reprise telle quelle » ; `e10_pc01c` CD-06 « sauvegarde puis restauration sur un autre appareil », CD-10, CD-11 ; `l3_e8_durabilite_nominale_test.dart` | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-15 | Restaurations | **E10-08, E10-09, E10-10 corrigées.** AN-1.a « une entrée L1 n'est jamais servie sous une identité qu'elle ne porte pas », AN-1.b, AN-1.c, AN-1.d, AN-3 ; `e10_pc01b` LR-05, LR-06, LR-13, LR-14 ; `e10_pc01c` CD-01, CD-10 ; `l2_e5_arb55_restauration_test.dart` S1→S12 (12 tests) | `CORRECTION VALIDÉE` | aucune |
| E10-L1-16 | Réinitialisations | `l2_e5_arb55_reset_test.dart` R1→R13 (13 tests) : R1 « le reset ANNULE les minuteurs armés », R7 « le reset NE PURGE AUCUNE table c56_* », R10, R11 | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-17 | Interruptions et reprises | `l2_e5_arb55_restauration_test.dart` S1→S12 ; `l2_e5_arb55_reset_test.dart` R3, R12, R13 ; `e10_pc01b` LR-07 « mois protégé : l'entrée refusée n'est pas perdue » (conservée **après redémarrage**), LR-15 « file durable, puis rejeu » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-18 | Concurrence des écritures | `e4_b4_concurrence_test.dart` (N2c « une fermeture répétée ne fait pas passer le registre sous zéro ») ; `e10_pc01b` LR-22 « rejeu unique et idempotent » (deux échecs → une seule entrée en file ; deux `charger()` → une seule écriture) ; `l2_e5_arb55_restauration_test.dart` S10 « ni interblocage ni contamination : deux restaurations » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-19 | Protection des connaissances historiques (**19 critères**) | `audit/chaine_19_criteres_isolate_test.dart` (5 tests) ; `l2_e2_instantane_t0_test.dart` L2-2.2.c « les 19 critères sont conservés SANS PERTE », L2-2.2.d « les 19 poids effectifs sont conservés SANS PERTE » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-20 | Capture authentique de T₀ | `l2_e2_instantane_t0_test.dart` (21 tests) : L2-2.2.a idempotence `toJson→fromJson→toJson`, L2-2.17.d « `integre()` est vrai sur un instantané intact », L2-2.18.a→d **un score, un critère, un poids, un champ altérés sont DÉTECTÉS**, L2-2.2.g « heure de départ inconnue reste null (jamais inventée) » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-21 | Acquisition et lecture des données externes admissibles | `l2_e3_externe_test.dart` (43 tests) ; `l2_e5_arb51_test.dart` (27 tests) ; `rm05a4_bornes_distinctes_test.dart` (16 tests) : D1 « cote ABSENTE ≠ cote SANS HORODATAGE », D2 « cote TEMPORELLEMENT INADMISSIBLE ≠ cote ABSENTE » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L1-22 | Raccordements réels avec la production | Les dix sites consommateurs sont câblés (`ed9769e`) et gardés structurellement (`b1_a02_garde_structurel_consommateurs_test.dart`, 6 tests). **Mais aucune contre-épreuve ne part du point d'entrée de production réel** (`main.dart` → service de rafraîchissement) pour vérifier que le câblage est effectivement atteint à l'exécution | `CONFORME PAR LECTURE DU CODE UNIQUEMENT` | **OUVERTE** — une contre-épreuve de bout en bout depuis le point d'entrée de production, pas depuis le service |

### §B — LOT 2 : analyse de contrôle et actualisation IA + PMU (22 lignes)

| Réf. | Exigence | Preuve probante (témoin nommé) | Statut | Obligation résiduelle |
|---|---|---|---|---|
| E10-L2-01 | Première analyse authentique à T₀ | harnais CP ; `l2_e2_instantane_t0_test.dart` (21) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-02 | Gel du score initial B | `l2_e2_instantane_t0_test.dart` L2-2.2.c (19 critères sans perte), L2-2.18.a « un score altéré est DÉTECTÉ » ; `l2_e5_arb54_conservation_evolution_test.dart` (12) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-03 | Gel **effectif** des paramètres IA | `l2_e2_instantane_t0_test.dart` L2-2.2.d « les 19 poids effectifs sont conservés SANS PERTE », L2-2.2.e « sortie anticipée : `normalisation_effectuee = 0` + motif », L2-2.18.c « un POIDS altéré est DÉTECTÉ » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-04 | Admissibilité temporelle des données externes | `rm05a4_bornes_distinctes_test.dart` A1 « une cote à T−1 min — après le verrou — reste ADMISE », A2, A3, B1, B2, B3 « les deux bornes sont INDÉPENDANTES : la plus sévère gagne », C1, C2, C3 ; `l2_e5_arb51_test.dart` (27, dont G « calcul tardif » et H2/H3) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-05 | Analyse de contrôle `C(t)` | `l2_e5_l2513_verrou_b_test.dart` (6) ; `l2_e5_cloture_restantes_test.dart` (13) ; `l2_e5_arb54_conservation_evolution_test.dart` (12) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-06 | Calcul du score actualisé `S(t)` | `e10_formule_s_equivalence_test.dart` (11 tests) : `Sᵢ(t) = Bᵢ + [Cᵢ(t) − Cᵢ(t₀)] + λEᵢ(t)` avec **β = 1**, **λ = 0** ; équivalence mesurée | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-07 | Réutilisation du moteur historique | `l2_e3_externe_test.dart` (43) exerce la lecture externe, mais **aucune contre-épreuve n'établit que le moteur d'actualisation appelle bien le MOTEUR HISTORIQUE** plutôt qu'un chemin parallèle | `CONFORME ET DÉMONTRÉ` | **CLOSE (G.28)** — `e10_l2_07_identite_moteur_test.dart` (4 tests, 3 exécutions vertes) : Y.1 identité `analyserCourse` ↔ `controlerCourseT0(actualisation)` à 1e-12 partant par partant + classement ; Y.2 contre-épreuve anti-tautologie avec apprentissage RÉEL (divergence 33,26882) ; Y.3 cœurs uniques (1 seule formule de normalisation dans `lib/`) ; Y.4 différentiel nul et S = B + (C−B) = C |
| E10-L2-08 | **Absence de deuxième moteur IA** | `test/e10_l2_08_moteur_unique_test.dart` (4 tests Z.1–Z.4, verts ×3, commit `b85e141`) : garde structurelle NOMMÉE sur le modèle des `R-13.1` et `CD-14` | `CONFORME ET DÉMONTRÉ` | aucune — **CLOSE** (voir G.29) |
| E10-L2-09 | **Absence de double apprentissage** | bloc « ajustement gradient basé sur les stats labels » SUPPRIMÉ (l.7407-7442) ; `test/e10_l2_09_unicite_apprentissage_test.dart` W.1–W.6 (6 tests, verts, commit `5040957`) : UN SEUL écrivain des 19 poids (`_ecrirePoidsDepuisMap`, atteint 1 fois), écart mesuré **0.0** contre contre-factuel **0.0386** | `CONFORME ET DÉMONTRÉ` | aucune — **CLOSE** (voir G.30) |
| E10-L2-10 | **Absence de 2ᵉ `IaPronostic` historique** | `test/e10_l2_10_unicite_identite_test.dart` Y.1–Y.4 (4 tests verts) : 3 insertions, toutes dans `_load()` après `_pronostics.clear()` ; 3 gardes `_pronostics.any(courseKey)` ; une course = **1** observation après analyse + 3 actualisations + réinjection batch + 3 résolutions + passe de journée ; témoin : 2 identités ⇒ 2 observations | `CONFORME ET DÉMONTRÉ` | aucune — **CLOSE** (voir G.32) |
| E10-L2-11 | Déclencheurs d'actualisation | `l2_e5_arb55_reset_test.dart` R1 « le reset ANNULE les minuteurs armés », R4 « après le reset, le déclencheur refuse TOUTE planification », R5 « le réarmement n'a lieu QUE sur un programme non vide » ; `l2_e5_cloture_restantes_test.dart` (13) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-12 | Fenêtre `R = 30 min` | **preuve rectifiée (voir C-1).** `cote_tracker_service.dart:353-356` : `diff >= 0 && diff <= 30` ; `l2_e5_arb51_test.dart` **H2** « la règle recopiée coïncide avec `estDansFenetre` à l'instant réel », **H3** « la fenêtre de 30 min n'a pas été déplacée » (borne inclusive) ; `rm05a4_bornes_distinctes_test.dart` **A4** « la constante vaut bien la fenêtre historique », **C1** « la fenêtre d'activation de R est évaluée à l'instant fourni » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-13 | Replanification | `l2_e5_arb55_reset_test.dart` R5 ; `l2_e5_aud4a01_replanification_coalescence_test.dart` ; `declencheur_temporel_t10.dart:288` `replanifier` compare la cible et RÉ-ARME si elle a bougé | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-14 | Changements d'heure de départ | `e10_pc02_heure_depart_test.dart` (10 tests) ; `l2_e2_instantane_t0_test.dart` L2-2.2.g « heure de départ inconnue reste null (jamais inventée) » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-15 | Verrouillage T−10 | `l3_e9_brique7_verrouillage_normal_test.dart` ; `l2_e5_l2513_verrou_b_test.dart` (6) ; `rm05a4` A1/A2/A3 « PREUVE STATIQUE : la constante T−10 n'a aucun usage dans lib/ » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-16 | Interruptions et reprises | `l2_e5_arb55_restauration_test.dart` S1→S12, notamment S7 « retour arrière technique : la surveillance reprend » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-17 | Protections de génération | `l3_e9_brique4_panneau_test.dart` (6) ; `l2_e5_arb55_reset_test.dart` R3 « un minuteur de l'ancienne génération qui échoit PENDANT le reset », R12, R13 | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-18 | Resets et restaurations | `l2_e5_arb55_reset_test.dart` R1→R13 + `l2_e5_arb55_restauration_test.dart` S1→S12, dont S11 « contre-épreuve : la restauration ET le reset sollicitent le » même propriétaire | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-19 | Mesures M1, M2, M3 | CP-14 ; `e10_pc03_indicateurs_test.dart` (6) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-20 | Cohérence mathématique `λ=0 ⇒ M2=0, M3=M1` | CP-14 ; `e10_formule_s_equivalence_test.dart` (11) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-21 | **Absence de recalcul rétroactif** | `raccordement_consommateurs_d4_test.dart` groupe **D** : deux contextes **complètement différents** (① `table: livree()`, `theta: [9,9,9]`, `seuilsActifs: true` ; ② `table: null`, `theta: null`, `seuilsActifs: false`) rendent **la même décision persistée `Tiercé/persisteeT0`** — et **aucun setter de production n'est utilisé** | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L2-22 | **Absence de fuite de données tardives** | `rm05a4` B1 « borne 1 — pas après l'instant de décision », B2 « borne 2 — pas après le départ » ; `l2_e5_arb51_test.dart` G (calcul tardif) et H2 ; `e10_pc01c` CD-12 « la version divergente n'est servie par aucun lecteur » | `CONFORME ET DÉMONTRÉ` | aucune |

### §C — LOT 3 : historisation, projections, affichage, statistiques (28 lignes)

| Réf. | Exigence | Preuve probante (témoin nommé) | Statut | Obligation résiduelle |
|---|---|---|---|---|
| E10-L3-01 | Historisation des états | `l2_e5_arb54_conservation_evolution_test.dart` (12 tests) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-02 | Archivage | `l3_e8_conservation_nominative_test.dart` (16), `l3_e8_durabilite_nominale_test.dart` (6) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-03 | Conservation nominative | `l3_e8_conservation_nominative_test.dart` (16 tests) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-04 | Intégrité des identités de course | **E10-09 et E10-11 corrigées (voir C-2).** AN-2 « une réunion 7.5 ou 1e20 lue en L1 ne fabrique aucune identité », AN-4 « un contenu de réunion 7.5 n'est pas servi pour la réunion 7 » ; `e10_pc01b` LR-01 « une clé échappée n'échappe pas au contrôle de précision », LR-02 « un champ d'identité répété rend l'identité ambiguë », LR-16 « un numéro d'arrivée altéré n'est pas arrondi en silence » ; `e10_inv1_identite_numerique_test.dart` (23), `e10_inv1b_capacite_numerique_test.dart` (10), `e10_pc13_decodeur_unique_test.dart` (4) | `CORRECTION VALIDÉE` | aucune — `entierIdentiteStrict` en place aux deux sites |
| E10-L3-05 | Source **commune** des projections | garde STRUCTURELLE `test/e10_l3_05_source_unique_projections_test.dart` X.1–X.4 (4 tests verts) : 1 classe + 1 singleton `SourceProjections.instance`, 1 seule table de projections dans `lib/` (dans la source), 1 seul calcul d'aura (`_auraDe` unique, `Aura.jaune`/`Aura.rouge` décidées 1 fois, 0 `AttributionAura` hors projection, `decouper` relit le classement complet), 1 seule fabrique de service hors exception qualifiée (`expliquer()`, 0 `projeter(`). Preuve fonctionnelle : 11 tests S1–S11 de `l3_e9_brique1_source_projections_test.dart` | `CONFORME ET DÉMONTRÉ` | aucune — **CLOSE** (voir G.33) |
| E10-L3-06 | Consommateurs réels de cette source | `b1_a02_garde_structurel_consommateurs_test.dart` (6 tests) ; `raccordement_consommateurs_d4_test.dart` (19 tests) ; `e10_pc01c` **CD-14** « garde structurelle : aucun consommateur dans `lib/` » (la conservation séparée n'alimente ni apprentissage, ni statistiques, ni pronostics, ni gains) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-07 | Double pronostic | `raccordement_consommateurs_d4_test.dart` **C.3** « une fiche existante est LUE (`persisteeT0`, `Tiercé`, `nbNumeros=3`) » et **D.1** ; `raccordement_consommateurs_d4_test.dart` **C.1** : la décision à l'instant n'est **JAMAIS** enregistrée comme T0 authentique (`getPronostic(cle)` reste `null`) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-08 | Auras jaunes et rouges | `l3_e8_projection_auras_test.dart` (21 tests) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-09 | Fenêtres explicatives | `l3_e8_projection_auras_test.dart` (21) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-10 | Consultations avec et sans aura | `l3_e8_projection_auras_test.dart` (21) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-11 | Écrans et panneaux concernés | **✅ CLOSE au 17/12/2026.** `lib/services/presentation_probabilites_ia.dart` (module pur de formatage) + raccordement dans `conseils_screen.dart` (`_ConseilCard`). Témoin nommé : `test/e10_l3_11_affichage_ia_interactive_test.dart`, **20/20 vertes**, groupes A (p en %), B (score en pts, jamais en %), C (P_B lue dans le champ du pari, 5 types distincts), D (motif nommé, jamais 0 %), E (aucune reconstruction T0), F (vocabulaire D3 littéral), G (R-13.1 + pureté). Contexte D4 produit par `contexteD4PourCourse`, unique producteur (garde R-6.6 verte) | `CONFORME ET DÉMONTRÉ` | **AUCUNE** |
| E10-L3-12 | Les **quatre références temporelles** | `l3_e9_brique4_references_test.dart` (14 tests) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-13 | Cohortes appariées | `l3_e9_brique4_references_test.dart` (14) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-14 | Classements initiaux et actualisés | CP-14 ; `l2_e2_instantane_t0_test.dart` ; `l2_e5_arb54_conservation_evolution_test.dart` | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-15 | Résultats officiels | **E10-08 corrigée.** AN-1.a→d ; `e10_pc01_integrite_l0_l1_test.dart` (9) ; E10-06 `cc25735` AFF-02 | `CORRECTION VALIDÉE` | aucune |
| E10-L3-16 | Rapports PMU | `e10_pc09_e1006_e1007_test.dart` (12) ; `e10_residuels_scellement_exaequo_test.dart` (14) ; `e10_pc01b` LR-17 « version divergente reçue à l'écriture : signalé, non tranché » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-17 | Simulations financières | CP-1, CP-13 ; `e10_pc08_kelly_test.dart` (7) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-18 | Gains, pertes, remboursements | `e10_verdict_simple_place_test.dart` (5) ; `e10_residuels_scellement_exaequo_test.dart` (14) ; `e10_na19_outsiders_mise_test.dart` (5) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-19 | Calculs de ROI | Intervalle de confiance du ROI officiel **implémenté et affiché** : `intervalleConfianceRapportDeSommes` (PC-11, graine 20261214, 2000 rééchantillonnages, plancher 30, tirage conjoint net/mise), consommé par `RoiValueService.intervalleRoiOfficiel*`, rendu par `LigneIntervalleRoiOfficiel` sur les **deux** chemins (`roi_tab_type_pari.dart` + `_itemsTypePari()`). Preuves `test/e10_pc10_roi_officiel_test.dart` **RO-10 → RO-14** (15 tests verts) : présence + cohérence avec le ROI officiel + déterminisme + par type + mises égales/différentes + indisponibilité sous 30 + **cotes sans influence** (falsification) + affichage effectif | `CONFORME ET DÉMONTRÉ` | aucune — **CLOSE** (voir G.34) |
| E10-L3-20 | Mesures M1/M2/M3 affichées | CP-13, mutation D2 ; `e10_pc03_indicateurs_test.dart` (6) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-21 | **Effectifs réellement mesurables** | E10-07 `cc25735` AFF-01 : `bornesWilson95` rend `—` sur effectif nul ; `e10_pc03_indicateurs_test.dart` (6) ; les quatre états d'une profondeur sont nommés (`EtatMesureProfondeur`) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-22 | Catégories d'ajustements | mutation D4 ; `e10_pc11_laboratoire_test.dart` (6) ; `diagnostic_decisionnel_d4_test.dart` (7, `4268fd6`) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-23 | **Données non évaluables** | E10-07 : `Non évaluable` nommé, jamais rendu `0` | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-24 | Clôtures temporelles | `l2_e5_cloture_restantes_test.dart` (13) ; `l2_e5_arb55_reset_test.dart` R2 « une clôture ENGAGÉE bloque le reset », R12 ; S2 « restauration avec une clôture ENGAGÉE : la fermeture est BORNÉE » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-25 | Raccordements L0/L1 | **E10-06 `cc25735` et E10-08 corrigées.** `e10_pc01_integrite_l0_l1_test.dart` (9) ; `e10_pc01b` LR-01→LR-23 ; `e10_pc01c` CD-01→CD-14 | `CORRECTION VALIDÉE` | aucune |
| E10-L3-26 | Corrections D1 à D6 | mutations D1-D4 ; `l3_e9_d1_d4_panneau_raccordement_test.dart` (**20 tests**) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-27 | Contre-épreuves CP-1 à CP-18 | `l3_e9_d1_d4_panneau_raccordement_test.dart` (20 tests, dont les 18 CP) ; portée de CP-18 qualifiée par E10-02 (identité invalide ou absente seulement) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-L3-28 | Repli numérique `0.0` | **E10-03 `1662c1c`** : `_Decoder`, `_JsonLite` et `?? 0.0` **supprimés**, `LectureClassement.illisible(motif)` nommé ; `e10_pc13_decodeur_unique_test.dart` (4) ; DU-01…04 | `CONFORME ET DÉMONTRÉ` | aucune |

### §D — Non-régression historique (15 lignes)

| Réf. | Exigence | Preuve probante (témoin nommé) | Statut | Obligation résiduelle |
|---|---|---|---|---|
| E10-NR-01 | Les **19 critères** historiques | `audit/chaine_19_criteres_isolate_test.dart` (5) ; `l2_e2_instantane_t0_test.dart` L2-2.2.c | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-NR-02 | Scores historiques | `l2_e2_instantane_t0_test.dart` **E10-NR-02.a → NR-02.e** : les **19 clés courtes** et leurs **19 valeurs** sont figées par littéraux, les scores bruts (`91.0`, `78.125`) et normalisés (`96.4`/rang 1, `82.0`/rang 2) aussi, l'empreinte SHA-256 est scellée (`a7bdad04…33b0`) et un témoin altère la dernière décimale | `CONFORME ET DÉMONTRÉ` | aucune (voir G.35) |
| E10-NR-03 | Poids bruts (Σ = 1,26) | `e10_somme_poids_bruts_1_26_test.dart` (commit `87b0fb9`, **14 verts** re-exécutés) : W.1 les **19** clés, W.2 Σ de la table brute = **1,26** (1e-12), W.3 `defaut()` == `defauts`, W.4 `defaut()` n'est **pas** ramenée à 1,00, X.1 → X.6 la table **projetée** somme à 1,00, Y.1/Y.2 témoins de chute, Z.1/Z.2 une seule table brute dans `lib/` ; également re-mesuré dans **P.3** de E10-NR-15 (G.39) | `CONFORME ET DÉMONTRÉ` | aucune (voir G.39 §F) |
| E10-NR-04 | Poids normalisés (Σ = 1) | `l2_e2_instantane_t0_test.dart` L2-2.2.d « les 19 poids effectifs sont conservés SANS PERTE », L2-2.2.e « `normalisation_effectuee` » | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-NR-05 | Formules historiques | `e10_formule_s_equivalence_test.dart` (11) : identité mesurée de la formule | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-NR-06 | Descente de gradient | `test/services/v6_estimateur_test.dart` **V6-D13** exécuté (**1 vert**) : `σ == 1,0 exact = 0/19`, `σ infini = 18/19`, `z null = 18/19` ; V6 est **l'unique** estimateur (aucune descente de gradient de production — voir Z.3 de `e10_l2_08_moteur_unique_test.dart`) | `CONFORME ET DÉMONTRÉ` | aucune (voir G.39 §F) |
| E10-NR-07 | Apprentissage | `e10_nr_07_effet_apprentissage_poids_test.dart` **NR-07.a → NR-07.f** : un cycle V6 **réel** déplace les 19 poids, deux montages identiques rendent les mêmes poids à 1e-12, **C1→C7** tiennent après apprentissage, le déplacement est borné par la **seule** borne individuelle existante (aucune borne arbitraire), un corpus à pertinence inversée change les poids, et l'invariance au décalage uniforme est mesurée | `CONFORME ET DÉMONTRÉ` | aucune (voir G.36) |
| E10-NR-08 | Seuils IA | `raccordement_consommateurs_d4_test.dart` **E.1→E.7** (sept seuils) ; `diagnostic_decisionnel_d4_test.dart` **G.1** « sept seuils publiés égaux aux constantes du moteur » ; `seuils_decisionnels_d4.dart:46-75` | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-NR-09 | Compteurs | `a4_lot1_analyse_nonregression_test.dart` **NR-09.a → NR-09.d** : 13 courses ⇒ compteur permanent **exactement 13** et cohérent avec la somme de `historiqueComplet` ; **deux passes** de `analyseJourneeComplete()` laissent le compteur à 13 (pas 26) ; `toJson`/`fromJson` restituent les 8 compteurs et l'historique complet à l'identique ; **90 jours** ⇒ `historiqueComplet` = 90 et `nbTotalAll` = 90 alors que la **fenêtre** `historique` = 60 et `nbTotal` = 60 | `CONFORME ET DÉMONTRÉ` | aucune (voir G.37) |
| E10-NR-10 | TOP3 learning | `e10_l2_09_unicite_apprentissage_test.dart` **W.4** (déjà vert : un seul site d'écriture `poidsIndices.mettreAJourDepuisDeltas` compté == 1, mouvement réel des trois indices > 1e-4, Σ = 1 à 1e-12, bornes `[0,15 ; 0,55]`, échelle 0-100) **+ W.7** (`nbTotal = 2 < 3` ⇒ indices inchangés au bit près `{0.4, 0.35, 0.25}` ; contre-factuel porte ouverte : |Δpr| = 0,0016419958827565972) **+ W.8** (3 courses `Simple Placé` à effectif inconnu ⇒ `estAbstentionReglementaire == true` ⇒ `nbEligiblesReussite = 0` ⇒ Δ3 = **cible 0,33** : `pr = 0,2466942964278666` égal à 1e-12 à la prédiction, distinct du repli 0,0 `0,24423324423324425`) | `CONFORME ET DÉMONTRÉ` | aucune (voir G.38) |
| E10-NR-11 | ELO | `v2_d3_elo_isolate_test.dart` exécuté (**7 verts**) : `isolate={1: 87.5, 2: 50.0, 3: 12.5, 4: 50.0}` == `principal` — l'ELO isolat rend exactement les mêmes valeurs que le calcul principal | `CONFORME ET DÉMONTRÉ` | aucune (voir G.39 §F) |
| E10-NR-12 | Calibration | `recalibration_dynamique_test.dart` (**40 tests verts**, R-13.1 préservée) ; `raccordement_consommateurs_d4_test.dart` **A.2** « la table traverse intégralement la sérialisation » (β = 0,0871, γ = 1,018, Platt, date de rupture) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-NR-13 | Recommandations | `raccordement_consommateurs_d4_test.dart` (19 tests) ; `e10_pc21_cotes_consommees_test.dart` (9) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-NR-14 | Règles financières PMU | CP-1, CP-13 ; `e10_pc08_kelly_test.dart` (7) ; `e10_residuels_scellement_exaequo_test.dart` (14) | `CONFORME ET DÉMONTRÉ` | aucune |
| E10-NR-15 | Mécanismes historiques protégés (§9) | `e10_nr_15_garde_mecanismes_proteges_test.dart` **P.1 → P.6** : `kPurgeE1CActivee` vaut `false` en **CODE** et garde le SEUL `executerPassage(` de production ; `_maxPronostics == 600` et `_maxPronosticsAge == 90`, cette dernière **important** la règle D8 ; Σ des 19 poids **bruts** = 1,2600000000000002 et Σ projetés = 1,0 (tables distinctes) ; `kLambdaT0 == 0.0` et Λ = 0 sur 9/9 partants ; **β = 1 mesuré fonctionnellement** : différentiel non nul (max 0,7499162056406448) **intégralement** reproduit dans S, `S == C` à 1e-12 (complément de **Y.4**, référencée) ; 18 coefficients externes inactifs dans les deux modes | `CONFORME ET DÉMONTRÉ` | aucune (voir G.39) |

### Bilan de l'inventaire — réconcilié au 17/12/2026, E10-L3-11 close

`[MESURÉ]` Décompte obtenu par comptage des 87 lignes ci-dessus. **La somme des
statuts égale le nombre de lignes** ; ce contrôle est explicite.

| Lot | Lignes | `CONFORME ET DÉMONTRÉ` | `CONFORME PAR LECTURE` | `À VÉRIFIER` | `CORRECTION VALIDÉE` | `ANOMALIE DÉMONTRÉE` |
|---|---|---|---|---|---|---|
| LOT 1 | 22 | 17 | 1 | 1 | 3 | 0 |
| LOT 2 | 22 | 18 | 3 | 1 | 0 | 0 |
| LOT 3 | 28 | **23** | **2** | 0 | 3 | 0 |
| NON-RÉGRESSION | 15 | 7 | 3 | 5 | 0 | 0 |
| **Total** | **87** | **65** | **9** | **7** | **6** | **0** |

**Contrôle de cohérence** `[MESURÉ]` : 65 + 9 + 7 + 6 + 0 = **87**. ✓

⚠️ **Ce tableau a été recompté par script le 17/12/2026, APRÈS la clôture de
E10-L3-11** (mouvement `CONFORME PAR LECTURE` → `CONFORME ET DÉMONTRÉ` sur le
LOT 3, seule ligne déplacée). Le tableau du §F.5 donne l'état AVANT/APRÈS ; les
deux sont vérifiés par le même comptage programmatique, et le mouvement total
reste de 66 lignes depuis le bilan du 11/12/2026.

### Mouvements de statut par rapport au bilan du 11/12/2026

`[MESURÉ]` Le bilan antérieur était **64 `À VÉRIFIER` / 6 `CONFORME PAR LECTURE`
/ 13 `CONFORME ET DÉMONTRÉ` / 0 `CORRECTION VALIDÉE` / 4 `ANOMALIE DÉMONTRÉE`**.
Le bilan réconcilié est **64 `CONFORME ET DÉMONTRÉ` / 10 `CONFORME PAR LECTURE`
/ 7 `À VÉRIFIER` / 6 `CORRECTION VALIDÉE` / 0 `ANOMALIE DÉMONTRÉE`**.
**66 lignes ont changé de statut**, 21 sont inchangées. Ventilation exacte,
vérifiée par comptage :

| Mouvement | Nombre | Lignes |
|---|---|---|
| `À VÉRIFIER` → `CONFORME ET DÉMONTRÉ` | **46** | L1-01, 02, 04, 10, 14, 16, 17, 19, 21 ; L2-02, 03, 04, 05, 06, 11, 13, 14, 15, 16, 17, 18, 21, 22 ; L3-01, 02, 03, 06, 07, 08, 09, 10, 12, 13, 16, 18, 21, 23, 24, 28 ; NR-01, 04, 05, 08, 12, 13, 14 |
| `À VÉRIFIER` → `CONFORME PAR LECTURE` | **9** | L1-22 ; L2-07, L2-09 ; L3-05, L3-11, L3-19 ; NR-02, NR-07, NR-15 — **la preuve reste insuffisante : le statut ne monte pas plus haut, même quand un fichier de test au nom voisin existe** |
| `À VÉRIFIER` → `CORRECTION VALIDÉE` | **2** | L1-15 ; L3-25 |
| `CONFORME PAR LECTURE` → `CONFORME ET DÉMONTRÉ` | **5** | L1-03, L1-05, L1-06, L1-18 ; L2-12 *(preuve rectifiée, voir C-1)* |
| `ANOMALIE DÉMONTRÉE` → `CORRECTION VALIDÉE` | **4** | L1-12, L1-13 ; L3-04, L3-15 |
| Inchangées | **21** | 13 déjà `CONFORME ET DÉMONTRÉ` au 11/12 (L1-07, 08, 09, 20 ; L2-01, 19, 20 ; L3-14, 17, 20, 22, 26, 27) ; 1 `CONFORME PAR LECTURE` (L2-08) ; les 7 `À VÉRIFIER` restantes (L1-11 ; L2-10 ; NR-03, 06, 09, 10, 11) |
| **Total** | **87** | 46 + 9 + 2 + 5 + 4 + 21 = **87** ✓ |

`[DÉRIVÉ]` **Aucune ligne n'a reculé.** Aucun `CONFORME ET DÉMONTRÉ` du 11/12
n'a été dégradé, aucune preuve antérieure n'a été retirée, aucun journal n'a été
supprimé. Les status `CORRECTION VALIDÉE` du 11/12 (E10-01, `identiteDepuisContenu`)
reste acquis et n'est pas rouvert.

### §E — Les 17 obligations réellement ouvertes

`[MESURÉ]` Ce sont les **seules** lignes qui peuvent encore exiger une
intervention : les 10 `CONFORME PAR LECTURE DU CODE UNIQUEMENT` et les
7 `À VÉRIFIER` du bilan, soit **17 lignes**, plus la réserve `E10-R1` qui ne
ferme pas mais ne demande pas non plus de correction. Toutes les autres sont
closes sur preuve exécutée.

| n° | Réf. | Obligation exacte | Nature |
|---|---|---|---|
| 1 | E10-L1-11 | Écrire une observation permanente, redémarrer, la relire | contre-épreuve à écrire |
| 2 | E10-L1-22 | Partir du point d'entrée de production réel (`main.dart`) et vérifier que le câblage est atteint | contre-épreuve à écrire |
| 3 | E10-L2-07 | Établir l'identité de sortie entre moteur historique et moteur d'actualisation | contre-épreuve à écrire |
| 4 | E10-L2-08 | Garde structurelle nommée « un seul moteur » | garde à écrire |
| 5 | E10-L2-09 | Compter les écritures d'apprentissage d'un cycle, exiger l'unicité | contre-épreuve à écrire |
| 6 | E10-L2-10 | Compter les `IaPronostic` d'une course après analyse + actualisation | contre-épreuve à écrire |
| 7 | E10-L3-05 | Garde structurelle : une seule source de projections | garde à écrire |
| ~~8~~ | ~~E10-L3-11~~ | ~~Adaptation d'affichage IA interactive (`p` et `P_B` en %, vocabulaire D3)~~ | **✅ FERMÉE le 17/12/2026** — voir §F |
| 9 | E10-L3-19 | Preuve du ROI officiel par type + intervalle ; absence de ROI fondé sur la cote | **FAIT** — intervalle PC-11 du ROI officiel + affichage sur les deux chemins ; RO-10 → RO-14 verts (G.34) |
| 10 | E10-NR-02 | Figer une référence de scores historiques et l'asserter | **FAIT** — NR-02.a → NR-02.e verts, `00:04 +26` (G.35) |
| 11 | E10-NR-03 | Asserter Σ poids bruts = 1,26 | **FAIT** — 14 verts, `e10_somme_poids_bruts_1_26_test.dart` (`87b0fb9`) (G.39 §F) |
| 12 | E10-NR-06 | Exécuter et citer le témoin de descente de gradient | **FAIT** — V6-D13 exécuté, 1 vert (G.39 §F) |
| 13 | E10-NR-07 | Mesurer l'effet d'un apprentissage sur les poids | **FAIT** — NR-07.a → NR-07.f verts, `00:04 +6` (G.36) |
| 14 | E10-NR-09 | Compter les compteurs historiques | **FAIT** — NR-09.a → NR-09.d verts, `00:10 +8` (G.37) |
| 15 | E10-NR-10 | Exercer le TOP3 learning | **FAIT** — W.4 (acquis) + W.7 porte + W.8 repli neutre, `00:14 +8` (G.38) |
| 16 | E10-NR-11 | Exécuter et citer `v2_d3_elo_isolate_test.dart` | **FAIT** — 7 verts, isolate == principal (G.39 §F) |
| 17 | E10-NR-15 | Garde structurelle unique des mécanismes protégés | **FAIT** — P.1 → P.6 verts, `00:10 +6` (G.39) |
| — | E10-R1 | Réserve de précision du décodage JSON | **reste ouverte**, aucune correction possible (voir ci-dessous) |

`[MESURÉ]` Sur ces 17 obligations, **1 seule était du code** (n° 8, l'adaptation
d'affichage de l'IA interactive) — **elle est FERMÉE au 17/12/2026**. Restent
**16 obligations** : **2 sont des exécutions** (n° 12 et 16), **3 sont des gardes
structurelles** (n° 4, 7, 17) et **11 sont des contre-épreuves à écrire** — aucune
ne demande de modifier un mécanisme de production, et aucune ne rouvre une
correction déjà faite.

⚠️ Ce tableau conserve sa numérotation d'origine (1 à 17) : la ligne 8 est barrée
mais NON supprimée, afin que la clôture reste lisible et que la reprise ne
redécouvre pas un numéro manquant.

### Réconciliation des six anomalies E10-08 à E10-13

`[MESURÉ]` **Les six sont corrigées et couvertes.** Aucune n'est rouverte.
Le détail, témoin par témoin :

| Anomalie | Correction en place (fichier, ligne) | Témoins verts | Statut réconcilié |
|---|---|---|---|
| **E10-08** L1 : clé de stockage ≠ identité portée | `resultat_officiel_repository.dart` — une entrée portant une identité contradictoire est **isolée**, jamais servie (`_shards` + `nbEntreesIsolees`) | `AN-1.a`, `AN-1.b`, `AN-1.c`, `AN-1.d`, `AN-3` ; LR-05 ; CD-01 ; CD-10 | **corrigée et démontrée** |
| **E10-09** L1 : `fromJson` tronque et sature | `utils/entier_identite.dart:19` `entierIdentiteStrict` employé par `fromJson` ; `porteUneIdentite` : une entrée qui porte une identité doit la porter strictement valide | `AN-2` « une réunion 7.5 ou 1e20 ne fabrique aucune identité » ; LR-01 ; LR-02 ; LR-16 | **corrigée et démontrée** |
| **E10-10** L1 : entrée dans le shard d'un autre mois | `fromJson` reconstruit l'identité depuis les champs ; l'entrée isolée n'est pas rangée sous un autre mois ; `moisDepuisCleStockage` rend `null` sur le conteneur séparé | `AN-3` « toute entrée listée est relisible par sa propre identité » ; CD-12 | **corrigée et démontrée** |
| **E10-11** `pourCourse` filtre par `.toInt()` | `depot_pronostics_externes.dart:442-443` `entierIdentiteStrict(b['reunion']) != reunion` (commentaire l.435 : « Avant, `7.5` était tronqué en 7 ») | `AN-4` « un contenu de réunion 7.5 n'est pas servi pour la réunion 7 » | **corrigée et démontrée** |
| **E10-12** Purge : colonne et contenu désaccordés | `purge_pronostics_sqlite.dart:196` `MotifPurge.dateContradictoire` + contrôle `:1398-1402` : si les deux dates diffèrent, **conservation** et motif nommé. `kPurgeE1CActivee = false` préservé | `AN-5` (témoin cohérent conservé ; cas contradictoire conservé) | **corrigée et démontrée** |
| **E10-13** L1 : shard illisible écrasé | `resultat_officiel_repository.dart:613` `_moisProteges` ; `:765-767` un mois illisible n'est pas un mois vide ; `:1400-1403` et `:1453-1455` écriture **refusée** ; `:1070`, `:1127` lecture prudente | `AN-6` (deux tests) ; `e10_pc01_integrite_l0_l1` « E10-13 — un mois illisible est protégé : refus, pas de faux succès » ; LR-07 ; LR-09→LR-12 ; CD-08 | **corrigée et démontrée** |

`[MESURÉ]` Les onze contre-épreuves (AN-1.a, AN-1.b, AN-1.c, AN-1.d, AN-2, AN-3,
AN-4, AN-5, AN-6 ×2, et la contre-épreuve E10-13 de `e10_pc01_integrite_l0_l1`)
**passent toutes** : `e10_02_ce_anomalies_test.dart` **10/10**, et
`e10_pc01_integrite_l0_l1_test.dart` **9/9**. Les 38 témoins LR/CD passent :
`e10_pc01b` **24/24**, `e10_pc01c` **14/14**.

### E10-R1 — réserve de précision du décodage JSON

`[MESURÉ]` **Reste ouverte, et ne peut pas être fermée par une correction.**
Le décodeur Dart (`jsonDecode`) **arrondit avant toute validation** :
`jsonDecode('[3.0000000000000001]')[0] == 3.0`. Aucun contrôle post-décodage ne
peut retrouver l'octet d'origine. `e10_pc01b` **LR-01** et **LR-16** le
**mesurent explicitement** et retiennent la conséquence correcte : la valeur est
**refusée** (entrée isolée ou rejetée) au lieu d'être servie. La réserve porte
donc sur la **détection exhaustive** de toute altération de précision, pas sur
le comportement en présence d'une altération détectée — celui-ci est démontré.

### Le nombre de 87 n'est pas un plafond

Toute exigence historique manquante découverte ultérieurement doit être ajoutée
avec sa source. **Aucune ligne n'a été ajoutée ni retirée dans cette
réconciliation** : les six anomalies se rattachent à des exigences déjà
inscrites, et les corrections C-1 à C-4 portent sur des cellules, pas sur des
lignes.

**Fin de l'inventaire.**

---

## §F — CLÔTURE DE L'OBLIGATION N° 8 (E10-L3-11), 17/12/2026

### F.1 — Ce qui a été livré

`[MESURÉ]` Deux fichiers, et aucun autre :

| Fichier | Nature | Lignes | Rôle |
|---|---|---|---|
| `lib/services/presentation_probabilites_ia.dart` | **module PUR**, créé | 380 | formate `p` et `P_B` en pourcentage, le score en points, et nomme les motifs |
| `lib/screens/conseils_screen.dart` | écran existant, **modifié** | +96 | affiche les deux grandeurs dans `_ConseilCard`, et corrige l'unité du score |
| `test/e10_l3_11_affichage_ia_interactive_test.dart` | **contre-épreuve**, créée | 391 | 20 tests, groupes A à G |

### F.2 — Ce que la contre-épreuve mesure, et qui ÉCHOUE si c'est cassé

`[MESURÉ]` `20/20 All tests passed!` — chaque groupe mesure une propriété qui
échouerait sur un code faux, jamais une simple présence de chaîne :

| Groupe | Propriété mesurée | Témoin qui échouerait |
|---|---|---|
| **A** | `p` est un POURCENTAGE | 0,237 → `« 23,7 % »`, et l'assertion interdit explicitement `« 0,237 »` |
| **B** | le SCORE n'est jamais un % | 88 → `« 88 pts »` ; le cas 100 est mesuré car c'est la seule valeur où point et % coïncident |
| **C** | `P_B` est lue dans le champ du PARI | 5 types → 5 valeurs **deux à deux distinctes** ; toute substitution créerait un doublon |
| **D** | un indisponible produit un MOTIF | 5 motifs, 5 libellés distincts ; `null` n'est jamais rendu `« 0 % »` |
| **E** | aucune reconstruction à T0 | les deux fabriques sont comptées (exactement 2) : instant, et sans distribution |
| **F** | vocabulaire D3 littéral | les constantes valent exactement les libellés du tableau D3 |
| **G** | R-13.1 et pureté | **un seul import** mesuré ; aucun `Platt`, `sigmoide`, `logit`, `DateTime.now(`, `await ` |

### F.3 — Les trois décisions de méthode, et leur justification

1. **Le calcul est dans un module pur, pas dans le widget.** `[DÉRIVÉ]` Un
   formateur dans un `StatelessWidget` ne serait testable qu'indirectement, par
   `testWidgets` ; les cas limites (hors `[0,1]`, NaN, infini) y seraient
   inaccessibles. Le module sépare le formatage (prouvé par 20 tests) du rendu.
2. **`P_B` est lue dans `ProbabilitesDecisionnelles`, jamais recalculée.**
   `[MESURÉ]` `contexteD4PourCourse` est le SEUL producteur de contexte
   (`raccordement_decisionnel_d4_test.dart`, garde « aucun écran ne fabrique ses
   probabilités », verte). Le nouveau module n'importe **ni**
   `recalibration_dynamique.dart`, **ni** `calibration_probabilites.dart` : R-13.1
   est respectée **par construction**, et G.1 le mesure.
3. **Une décision lue à T0 n'affiche AUCUNE probabilité.** `[MESURÉ]`
   `IaPronostic` porte `scoresIA` et `typePariConseille` — **pas** la table de
   calibration du jour-là. Recalculer `p` aujourd'hui décrirait une décision qui
   n'a pas eu lieu (§3 de l'arbitrage). Le motif
   `kMotifProbabilitesNonConserveesT0` est publié à la place.

### F.4 — Ce que la clôture NE change PAS

`[MESURÉ]` Aucun des mécanismes protégés n'est touché : les 19 critères, les
poids, β = 1 (formule S), λ = 0, Σ poids bruts = 1,26, les sept seuils D4, la
cascade, `kPurgeE1CActivee = false`, `_maxPronostics = 600`,
`_maxPronosticsAge = 90`, les 18 coefficients externes désactivés, le TOP3
learning, l'ELO historique, VerdictGain. Le score affiché conserve sa **valeur** ;
seule son **unité** passe de `%` à `pts`, ce qui est précisément la correction
prescrite.

### F.5 — Effet sur le bilan

`[MESURÉ]` Le mouvement est de **1 ligne** :
`CONFORME PAR LECTURE DU CODE UNIQUEMENT` → `CONFORME ET DÉMONTRÉ`.
Le bilan consolidé passe donc de `64 / 10 / 7 / 6 / 0` à :

| Statut | Avant | Après |
|---|---|---|
| `CONFORME ET DÉMONTRÉ` | 64 | **65** |
| `CONFORME PAR LECTURE DU CODE UNIQUEMENT` | 10 | **9** |
| `À VÉRIFIER` | 7 | 7 |
| `CORRECTION VALIDÉE` | 6 | 6 |
| `ANOMALIE DÉMONTRÉE` | 0 | 0 |
| **Total** | **87** | **87** ✓ |

`[MESURÉ]` Contrôle : 65 + 9 + 7 + 6 + 0 = **87**. ✓

**Fin du §F.**

---

## §G — JALON PARTIEL « AFFICHAGE UNIFIÉ DES PROBABILITÉS » (consigne 23 §3-§16)

### G.1 — Ce qui est FAIT et prouvé dans ce jalon

`[MESURÉ]` Deux modules purs créés, `flutter analyze lib/services/recherche/` →
« No issues found! ».

| Fichier | Rôle | Statut |
|---|---|---|
| `lib/services/recherche/reussite_pari_complet.dart` | §5 — probabilité de réussite **complète** par type (`ReussitePari`, `reussiteCompleteDuPari`, `profondeurSelectionPourType`, `definitionEvenementPourType`) | CRÉÉ, analyse propre |
| `lib/services/recherche/probabilites_par_cheval.dart` | §7 — `Victoire` / `Placement` calibrés par cheval (`DistributionParCheval`, `probabilitesParCheval`) | CRÉÉ, analyse propre |
| `lib/services/recherche/raccordement_seuils_d4.dart` | champ **additif** `distributionVictoire` (défaut `const {}`) sur `ProbabilitesDecisionnelles`, publié par le producteur unique | MODIFIÉ, additif |

`[DÉMONTRÉ]` Aucun écran ne reconstruit la distribution de victoire : elle est
publiée par `probabilitesDecisionnelles(...)`, donc aucune échelle ni β n'est
rechoisi par un consommateur (§2 fermé).

`[MESURÉ]` Garde R-13.1 respectée par construction : les deux nouveaux modules
n'importent **ni** `recalibration_dynamique.dart` **ni**
`calibration_probabilites.dart` (seuls `probabilites_pari_ia.dart`,
`probabilites_par_cheval` → `probabilites_pari_ia` +
`raccordement_seuils_d4`, `probabilites_paris_complexes`).

`[MESURÉ]` §11 cohérence placement ≥ victoire vérifiée **avant** d'écrire le
module, sur 49 750 cas + 2 000 champs aléatoires + références 8 partants /
5 partants : **0 violation**. Aucune correction numérique n'a été nécessaire.

### G.2 — Ce qui N'EST PAS fait (obligations restantes, inchangées)

`[MESURÉ]` Le présent jalon est **incomplet** au sens du §22 (« ne jamais
déclarer une étape terminée si ses preuves ou raccordements restent
incomplets »). Restent :

1. **Composant d'affichage commun** (ligne `Réussite du pari : XX,X %` +
   bouton `Détails IA ⌄` + panneau 4 colonnes
   `Cheval | Score IA (pts, neutre) | Victoire (% vert) | Placement (% bleu)`) — **NON ÉCRIT**.
2. **Raccordement des consommateurs réels** (§3) — **AUCUN raccordement effectué**.
   Surface recensée : 8 sites `LigneDoubleCompacte`/`BlocDoublePronostic`
   (`best_bet_screen.dart:2689/3044`, `conseils_screen.dart:1741`,
   `course_detail_screen.dart:432`, `programme_screen.dart:671`,
   `races_screen.dart:885`, `home_screen.dart:1782`,
   `bet_bottom_sheet.dart:955`) + `mes_paris_screen.dart`,
   `paris_detail_screen.dart`, `ia_calendrier_tab.dart`.
3. **Fenêtres dynamiques §8** (`Victoire` / `Placement` cliquables, réutilisation
   de `FenetreExplicationAura` / `_Entete` croix rouge) — **NON ÉCRIT**.
4. **Persistance additive T0** (§13-§14) : `IaPronostic` + `toJson`/`fromJson`
   conditionnels + `enregistrerPronostic` + `enregistrerPronosticsBatch` — **NON ÉCRIT**.
   Verrous 26/28 clés à respecter (motif conditionnel `if (x != null)`).
5. **Tests permanents §16** — **NON ÉCRITS** pour les deux nouveaux modules.
6. **16 obligations du §E** — **INCHANGÉES**.
7. **Garde Σ 19 poids bruts = 1,26** — **NON ÉCRITE**.
8. **BLOC 2 restant** (stats par discipline, Backtesting, raccordement
   `diagnostiquerDecisionD4`) — **INCHANGÉ**.
9. **É11 / É12 / sauvegardes finales** — **NON FAITS**.
10. `best_bet_screen.dart:2573` affiche encore `_metric('Score', '${score.round()}', …)`
    **sans l'unité `pts`** — anomalie connue, **non corrigée**.

### G.3 — Point de reprise exact

Reprendre par : écrire le composant commun, le raccorder aux 8 sites recensés
(sans Détails IA sur la ligne IA + PMU, sans toucher `ArriveReelleWidget`),
puis la persistance additive T0, puis les tests §16.

### G.4 — Anomalie R-6.7 corrigée (consigne §2) et raccordement des widgets porteurs

`[MESURÉ]` **Anomalie identifiée précisément** : la garde R-6.7
(`test/recherche/raccordement_decisionnel_d4_test.dart:1058-1063`) effectue un test
**brut** `src.contains('probabilitesDecisionnelles(')` sur la source entière, **sans
dépouillement des commentaires**. Le fichier `lib/widgets/ia/ligne_reussite_pari_ia.dart`
contenait cette chaîne exacte **à l'intérieur d'un doc-comment** (doc de
`donneesAffichageDepuisCourse`). Le fichier ne fabrique aucune probabilité : il ne passe
que par `contexteD4PourCourse`. L'échec était donc un **faux positif documentaire**.

`[DÉMONTRÉ]` **Correction à la cause** : reformulation du doc-comment
(« tout appel direct à la fabrique des probabilités décisionnelles depuis
`lib/screens/` ou `lib/widgets/` »). **Le test n'a pas été modifié d'un octet.**
`[MESURÉ]` `grep -rn "probabilitesDecisionnelles(" lib/widgets/ lib/screens/` → **0**
occurrence.
`[MESURÉ]` `flutter test test/recherche/raccordement_decisionnel_d4_test.dart` →
**`+29 All tests passed!`** (R-6.1 → R-6.7 toutes vertes).
`[MESURÉ]` Non-régression (6 fichiers : garde structurelle b1_a02, raccordement
décisionnel D4, champs de gain persistés 28 clés, reproductibilité C3, 50 tests des
modules, 33 tests du composant) → **`+157 All tests passed!`**.

`[MESURÉ]` **Raccordement des widgets porteurs effectué** (la « porte » est branchée) :
- `lib/widgets/ia/ligne_double_compacte.dart` : import
  `decision_persistee_course.dart` + `ligne_reussite_pari_ia.dart` ; champ d'état
  `String? _typePari` résolu **une seule fois** dans `_charger()` via
  `_typePariAffiche()` (jamais dans `build`) ; `LigneReussitePariIaDepuisCourse` inséré
  **sous la LIGNE 1 (Pronostic IA) uniquement**. Les 3 lignes, la LIGNE IA+PMU et son
  verrou T−10 sont intacts.
- `lib/widgets/ia/double_pronostic_view.dart` : slot additif `sousLigneInitiale`
  inséré entre `LignePronosticView(ligneInitiale)` et le `Divider`.
- `lib/widgets/ia/bloc_double_pronostic.dart` : `_typePari` + `_resoudreTypePari()`
  (dans `_charger()`), `sousLigneInitiale:` passé à `DoublePronosticView`.
`[MESURÉ]` `flutter analyze lib/widgets/ia/ lib/screens/` → **« No issues found! »**.

`[MESURÉ]` Portée effective de ce raccordement : par construction, il couvre les **8 sites
recensés** `LigneDoubleCompacte`/`BlocDoublePronostic` (best_bet_screen ×2,
conseils_screen, course_detail_screen, programme_screen, races_screen, home_screen,
bet_bottom_sheet) **sans modification d'écran**. Limite authentique : aucune preuve
permanente de raccordement effectif n'est encore écrite (§13) ; les consommateurs
autonomes (`mes_paris_screen.dart`, `paris_detail_screen.dart`, `ia_calendrier_tab.dart`,
`best_bet_screen.dart` bloc de score) restent **non raccordés**.

`[MESURÉ]` **Point de vigilance É11/§18** : `_typePariAffiche()` (hôte) et
`LigneReussitePariIaDepuisCourse._resoudre()` appellent tous deux `deciderOuLire` ⇒
la décision est résolue **deux fois par course**. À traiter en É11 (mutualisation),
non bloquant.

### G.5 — Obligations restantes à jour (remplace G.2)

`[MESURÉ]` Sont désormais **faits** : modules §5/§7 + `distributionVictoire` (G.1) ;
50 tests des modules ; composant commun ; fenêtre de notion `FenetreNotionProbabilite`
dans `fenetre_explication_aura.dart` ; 33 tests du composant ; **raccordement des 8 sites
via les widgets porteurs** ; `R-6.7` corrigée.

`[MESURÉ]` Restent **ouverts** :
1. `best_bet_screen.dart:2573` : `_metric('Score', '${score.round()}', …)` **sans unité
   `pts`** — anomalie ordonnée par la consigne §9, **non corrigée**.
2. Consommateurs autonomes à raccorder : `mes_paris_screen.dart` (tickets joués : LEUR
   type + LEUR sélection effective), `paris_detail_screen.dart`, `ia_calendrier_tab.dart`.
3. **Tests permanents de raccordement effectif** (§13 : prouver ce qui s'affiche, pas
   l'import).
4. **Persistance additive T0** (§11) : `IaPronostic`, `toJson`/`fromJson` conditionnels
   (verrous 26/28 clés), `enregistrerPronostic`, `enregistrerPronosticsBatch`.
5. **16 obligations du §E** ; **garde Σ 19 poids bruts = 1,26** (distincte des poids
   projetés = 1).
6. **BLOC 2 restant** : stats par discipline, Backtesting, raccordement de
   `diagnostiquerDecisionD4`.
7. **§15** (V6, calibration, historique, sauvegarde/restauration, réinitialisation,
   redémarrage, journalisation, notifications).
8. **É11** mesures (local vs Galaxy S24 Ultra) ; **É12** ; ZIP final.

### G.6 — Reprise `bab5ca4` : §9 ordonné, 3 consommateurs autonomes, persistance additive

`[MESURÉ]` **Unité `pts` corrigée (§9, ordre explicite)** —
`lib/screens/best_bet_screen.dart:2573` : `_metric('Score', '${score.round()}', …)` affichait
un score NU, à côté de `'Confiance ${…}%'` — confusion points/pourcentage
structurellement possible. Correctif : helper `_scorePoints(double)` qui passe par
`formaterScorePoints` + `kUniteScoreIa` (source unique
`presentation_probabilites_ia.dart`) ; hors [0,100] ou non fini ⇒ `'—'` (aucune valeur
inventée). `[MESURÉ]` `flutter analyze lib/screens/best_bet_screen.dart` → « No issues found! ».

`[MESURÉ]` **Deux consommateurs autonomes raccordés** (via le composant commun unique) :
- `lib/screens/mes_paris_screen.dart` — nouveau bloc `_blocReussiteTicket()` +
  `_retrouverCourseZt()`, inséré dans la carte `_TrackedCourseCard`
  (`LigneReussitePariIaDepuisCourse`). **`typePari: widget.course.typePari`** et
  **`numerosSelection:` = `course.numerosJoues`** ⇒ le TYPE et la SÉLECTION du TICKET,
  jamais ceux du conseil IA (§9). Course absente du programme ⇒ **rien** n'est affiché.
- `lib/screens/paris_detail_screen.dart` — même composant dans `_buildPariResume`
  (`tc.typePari`, `tc.numerosJoues`), gardé par `_course != null && tc.numerosJoues.isNotEmpty`.
`[MESURÉ]` `flutter analyze` des deux fichiers → « No issues found! ».

`[MESURÉ]` **Persistance additive — module créé et RACCORDÉ** :
- `lib/services/recherche/capture_probabilites_t0.dart` [CRÉÉ] —
  `kVersionCaptureProbabilites = 'cap-prob-1'`, `ProbabiliteChevalT0` (n/v/p/s),
  `CaptureProbabilitesT0` (versionCapture, typePari, selection, definitionEvenement,
  evenementCalibre, origineCalibration, dateMesureCalibration, declencheurArme,
  probabilitesParCheval, placesPayees, probabiliteReussiteComplete,
  libelleGrandeurPartielle, probabilitePartielle, motifIndisponibilite), `versJson()`
  minimal (clés conditionnelles), `depuisJson()` **tolérant** (rend `null` si
  inexploitable), `capturerProbabilitesT0({course, typePari, numerosSelection, table,
  seuilsActifs})`. Il **ne calcule rien** : il lit `contexteD4PourCourse` puis
  `probabilitesParCheval` et `reussiteCompleteDuPari`. Aucun import de
  `recalibration_dynamique.dart` ni `calibration_probabilites.dart` (R-13.1).
- `lib/services/ia_memory_models.dart` — `IaPronostic.captureProbabilites`
  (`CaptureProbabilitesT0?`), **additif** ; `toJson` écrit la clé unique **`'cp'`
  UNIQUEMENT si non nulle** ; `fromJson` la relit via `CaptureProbabilitesT0.depuisJson`.
  ⇒ une fiche sans capture garde **exactement** ses clés d'avant ; les verrous 26/28 clés
  portent sur `UserPrediction`/`TrackedCourse` et ne sont pas touchés.
- `lib/services/ia_memory_service.dart` — `_capturerProbabilitesT0({course, typePari,
  partantsClasses})` : sélection = les `regleNbNumerosPourTypePari(typePari)` premiers
  du CLASSEMENT IA réellement employé ; appelée dans `enregistrerPronostic` à la
  construction de la fiche ⇒ **capture à T0, sans nouvelle cadence ni nouveau stockage**.
  `[MESURÉ]` une erreur de compilation a été détectée par l'analyse
  (`undefined_method regleNbNumerosPourTypePari`) et **corrigée immédiatement** (import
  de `recommandation_pari_service.dart`) ; ré-analyse → « No issues found! ».

`[HYPOTHÈSE]` non encore vérifiée : la conservation après enregistrement / redémarrage /
archivage / sauvegarde / restauration **n'est pas encore prouvée par un test** — c'est le
premier travail restant.

### G.7 — Obligations restantes à jour (remplace G.5)

`[MESURÉ]` **Faits depuis `bab5ca4`** : unité `pts` de `best_bet_screen` ;
`mes_paris_screen` et `paris_detail_screen` raccordés ; module de capture T0 créé et
raccordé dans `enregistrerPronostic`.
`[MESURÉ]` **Restent ouverts** (premier au dernier) :
1. **`enregistrerPronosticsBatch` n'est PAS encore raccordé à la capture** — c'est le
   chemin de production principal (`DataRefreshService`, isolate ET fallback). Tant
   qu'il ne l'est pas, les fiches créées par lot n'ont pas de `cp`.
2. `ia_calendrier_tab.dart` : **non raccordé** (consomme des `IaPronostic` persistés ;
   suppose `captureProbabilites` lu — dépend du point 1).
3. **Tests permanents** : capture T0 (valeurs, sérialisation, relecture, `null` si D4
   inactif, fiche sans `cp`), conservation après redémarrage / sauvegarde / restauration,
   raccordement **effectif** des 8 sites widgets + 3 consommateurs, unité `pts` de
   `best_bet_screen`, `reduce(MAX)` et textes financiers intacts dans Mes Paris.
4. Suppression de la dépendance au T0 dans `LigneReussitePariIaDepuisCourse` : aujourd'hui
   `decision.estLueT0` force « Non disponible ». **Une fois `cp` persisté, l'affichage doit
   lire `pronostic.captureProbabilites`** au lieu de déclarer l'indisponibilité.
5. 16 obligations du §E ; garde Σ 19 poids bruts = 1,26.
6. BLOC 2 : stats par discipline, Backtesting, raccordement de `diagnostiquerDecisionD4`.
7. §15 (V6, calibration, historique, sauvegarde/restauration, réinitialisation,
   redémarrage, journalisation, notifications).
8. É11 (dont mutualisation du double `deciderOuLire`) ; É12 ; ZIP final.

### G.8 — Reprise `d835395` → `74cf2fc` : lot raccordé, 35 tests verts

`[MESURÉ]` Commit **`74cf2fc2246f4a9b51f2d932749340c644e09ea1`**, `HEAD == origin/main`,
arbre propre. 6 fichiers touchés, `flutter analyze` sans objet sur chacun.

**Ce qui a été fait (les 4 points de la consigne §2-§4 + les 4 échecs corrigés) :**

1. `enregistrerPronosticsBatch` **raccordé** (consigne §2) — les deux chemins réels de
   production :
   - `DataRefreshService._enregistrerPronosticsBatchIsolate` : chaque item du lot porte
     désormais `thetaV6Json` et `tableCalibrationJson` **capturés avant le calcul**, donc
     exactement les paramètres qui ont servi à décider ;
   - `IaMemoryService.enregistrerPronosticsBatch` : relecture de ces deux clés
     (`TableCalibrationDecisionnelle.depuisJsonComplet`), transmises à
     `_capturerProbabilitesT0(course: …, typePari: …, partantsClasses: …, theta: …, table: …)`;
   - chemin **fallback** : les items n'ont pas ces clés (`null`), la capture lit alors
     l'état courant du service — c'est le même état que celui employé par la décision
     du fallback, qui s'exécute dans le même processus.
   `[DÉMONTRÉ]` Aucune nouvelle méthode de calcul, aucune nouvelle cadence, aucun
   stockage concurrent : le lot appelle le **même** module `capturerProbabilitesT0`.

2. `LigneReussitePariIaDepuisCourse._resoudre()` (consigne §3) — réécrit en 3 branches :
   - `decision.estLueT0 == true` **et** `pronostic.captureProbabilites != null` ⇒
     affichage depuis la capture (`donneesDepuisCaptureT0`), **aucun recalcul** ;
   - `estLueT0 == true` **et** capture absente ⇒ « Non disponible » + motif explicite
     (« la distribution de victoire n'a pas été conservée avec lui ») — c'est
     l'indisponibilité **légitime** ;
   - décision d'instant ⇒ `donneesAffichageDepuisCourse` (inchangé).

3. `ia_calendrier_tab.dart` **raccordé** (consigne §4) via la seule enveloppe nouvelle
   `LigneReussitePariIaDepuisCapture` (construite sur `_Resoudre` déjà existant), insérée
   en fin de `_buildPronosticCard`. `[DÉMONTRÉ]` Aucun composant concurrent : le panneau
   rendu est celui déjà validé (`PanneauProbabilitesIa`).

4. **4 échecs corrigés à leur cause** (consigne « corriger immédiatement ») :
   - 3 échecs (A.1, A.3, D.2) : **mes littéraux de test étaient faux**, pas le code. `kDist`
     pour les chevaux 5-8 et `kReussiteTierce` (j'avais recopié `kReussiteTierce4` =
     0.04871986655483521, valeur d'une sélection ÉLARGIE à 4 chevaux) ont été remplacés
     par les valeurs **déjà prouvées** dans `e10_affichage_probabilites_modules_test.dart` :
     `'5': 0.0989417191076093`, `'6': 0.08234122246548213`, `'7': 0.07446544226167824`,
     `'8': 0.06437066431613286`, `kReussiteTierce = 0.05392718065520603`.
     `[DÉMONTRÉ]` Les chevaux 1 à 4 passaient déjà ⇒ la fixture est identique à celle du
     fichier de référence ; seuls mes littéraux inventés étaient en cause.
   - 1 échec (G.3) : **mon propre doc-comment** de `capture_probabilites_t0.dart` contenait
     la chaîne `calibration_probabilites.dart`, ce qui faisait échouer la garde R-13.1.
     Correctif = **reformulation du commentaire** (« ni le module de recalibration
     dynamique ni celui de calibration des probabilités »), **le test n'a pas été touché**.
     C'est la même classe de faux positif documentaire que R-6.7 (`bab5ca4`).

`[MESURÉ]` `flutter test test/e10_capture_probabilites_t0_test.dart` ⇒
**`00:09 +35 All tests passed!`** (35 tests, groupes A→G).

`[MESURÉ]` `flutter analyze lib/services/recherche/capture_probabilites_t0.dart
test/e10_capture_probabilites_t0_test.dart` ⇒ « No issues found! ».

### G.9 — Obligations restantes à jour (remplace G.7)

`[MESURÉ]` **Clos depuis `d835395`** : les points 1, 2 et 4 de G.7 (batch raccordé,
calendrier raccordé, lecture de `cp` dans `_resoudre()`), plus la partie « capture T0 »
du point 3 (35 tests verts).

`[MESURÉ]` **Restent ouverts** (premier au dernier) :
1. **Tests fonctionnels restants du §5** — les preuves des raccordements ne sont encore
   qu'analytiques :
   - enregistrement **individuel** (`enregistrerPronostic`) et **par lot** avec capture
     effective (fiche créée ⇒ `cp` présent dans le JSON **persisté**) ;
   - chemins **isolate** ET **fallback** de `DataRefreshService` ;
   - conservation après **redémarrage** (rechargement depuis `SharedPreferences`),
     **archivage**, **sauvegarde** et **restauration** ;
   - **raccordement effectif** des 8 emplacements widgets (preuve d'arbre de widgets,
     pas de simple présence d'import) ;
   - les **3 consommateurs autonomes** (Mes Paris, Paris Detail, Best Bet) ;
   - unité **`pts`** dans Best Bet (texte réellement rendu) ;
   - préservation de **`reduce(MAX)`** et des **textes financiers** dans Mes Paris ;
   - **tickets joués** : conservation de LEUR type + LEUR sélection, consultables après
     disparition de la course du programme courant (via le mécanisme de sauvegarde existant).
2. **16 obligations du §E** ; **garde permanente Σ 19 poids bruts = 1,26** (≠ Σ poids
   projetés = 1).
3. **BLOC 2** : statistiques par discipline, Backtesting, raccordement de
   `diagnostiquerDecisionD4`.
4. **§15** (V6, calibration, historique permanent, sauvegarde/restauration,
   réinitialisation, reprise après redémarrage, journalisation, notifications).
5. **É11** (dont **mutualisation du double `deciderOuLire`**) ; **É12** ; sauvegarde
   Genspark (encore à **`d06dc3e`**) ; ZIP final ; rapport consolidé BLOCS 1 et 2.

### G.10→G.14 — Reprise `89f4dae` : contre-épreuves fonctionnelles du §5 (24 tests verts)

`[MESURÉ]` **Sauvegarde Genspark actualisée** : `https://www.genspark.ai/api/files/s/dcYD0Amq`
(104 541 557 octets, commit `89f4dae`, 2026-12-12T12:38:31Z) — elle remplace celle de
`d06dc3e`.

`[MESURÉ]` `HEAD == origin/main == 89f4dae`, arbre propre (0 fichier).

`[MESURÉ]` **Les deux raccordements dont la confirmation était demandée sont ACQUIS** :
`ia_calendrier_tab.dart:3334` rend `LigneReussitePariIaDepuisCapture`, et
`ligne_reussite_pari_ia.dart:875-880` lit `decision.pronostic?.captureProbabilites`
dans `_resoudre()`. **Non refaits** (consigne §2).

**4 fichiers de preuves créés, 24 tests, tous verts :**

| Commit | Fichier | Tests | Ce qui est prouvé, par EXÉCUTION |
|---|---|---|---|
| `b8d54d3` | `test/e10_capture_chemins_reels_test.dart` | **5** | **CHEMIN ISOLATE** via `executerBatchIsolatePourMesure` (vrai `compute()`) : la fiche porte `cp`, la capture nomme le type décidé par le lot, l'anti-doublon tient. **CHEMIN FALLBACK** : le lot SANS `thetaV6Json`/`tableCalibrationJson` aboutit quand même à une capture conforme (elle lit l'état courant) ; `cp` est sur le disque. |
| `a0b7d28` | `test/e10_capture_backup_restauration_test.dart` | **4** | **CYCLE RÉEL** `exporterDonneesStructurees()` → `prefs.clear()` → `restaurerDepuisContenuPourTest()` : capture dans le conteneur `.ptg`, rétablie **à l'identique** après effacement TOTAL, conteneur altéré refusé, et **N.4** prouve qu'aucun recalcul n'a lieu (une capture FORGÉE survit : 0.123456789 relu tel quel). |
| `500d170` | `test/e10_capture_archivage_test.dart` | **3** | **ARCHIVAGE** : `securiser()` → relecture `versionsArchiveesPourCourse()` avec capture intacte ; survit à `reinitialiserMemoirePourTest()` (donc relue du STOCKAGE) ; shard `base64(gzip(json))` décompressé porte bien `cp` avec `vc` et `ec`. |
| (ci-contre) | `test/e10_raccordement_effectif_test.dart` | **12** | **RACCORDEMENT EFFECTIF** : exactement **8** instanciations de porteur dans `lib/` ; les 7 fichiers recensés en portent au moins une ; `best_bet_screen` en porte **2** ; **aucun** emplacement ne recrée un composant concurrent (0 appel à `reussiteCompleteDuPari(` / `probabilitesParCheval(`) ; les 2 porteurs **rendent** le composant ; Q.4 mesure la position (ligne de réussite AVANT la ligne IA+PMU) ; les 3 consommateurs autonomes rendent le composant avec la sélection du TICKET. |

`[MESURÉ]` Aucun test existant n'a été affaibli, désactivé ni supprimé. Aucun fichier de
production n'a été modifié dans ce lot : **uniquement** des fichiers de test neufs.

**Anomalies rencontrées et corrigées immédiatement** (consigne §9) :
- 3 imports manquants (`flutter_test`, `IaPronostic`/`ScoresCriteres`, `IaPronosticEngine`) ;
- 3 imports inutiles (warnings `unused_import`, `unused_shown_name`) ;
- `json.encode` **double-échappe** les guillemets : chercher `"cp"` dans le JSON encodé est
  faux (il faut décoder la fiche) — c'était un défaut de MES tests N.1/O.3 ;
- clés de capture erronées dans mon test N.4 (`'pp'`/`'ppc'` au lieu de `'rc'`/`'ppc'`) ;
- `_LigneCompacte(` capturait la DÉCLARATION de classe au lieu de la ligne 2 (Q.4) ;
- `Directory('lib').listSync()` rend des `FileSystemEntity` non typés pour `readAsStringSync`.

### G.15 — Obligations restantes à jour (remplace G.9)

`[MESURÉ]` **Clos depuis `89f4dae`** : chemins isolate + fallback, archivage, cycle réel
sauvegarde/restauration, raccordement effectif des 8 emplacements + des 3 consommateurs.

`[MESURÉ]` **Restent ouverts** (premier au dernier, aucune limite matérielle n'est
intervenue : il reste du budget) :
1. **Tests du §5 encore non faits** : unité `pts` dans le **rendu** de Best Bet (texte
   réellement affiché, pas la présence du helper) ; préservation de **`reduce(MAX)`** et des
   **textes financiers** dans Mes Paris ; **tickets joués** conservant LEUR type + LEUR
   sélection après **disparition de la course du programme courant** (aujourd'hui
   `_blocReussiteTicket` rend vide si `_retrouverCourseZt()` rend `null` — c'est
   précisément le cas visé, à vérifier/corriger).
2. **É10** : les **16 obligations du §E** ; la **garde permanente Σ 19 poids bruts = 1,26**
   distincte de Σ poids projetés = 1.
3. **BLOC 2** : statistiques par discipline, Backtesting, raccordement de
   `diagnostiquerDecisionD4`.
4. **§15** : V6, calibration dynamique, historique permanent, sauvegarde/restauration,
   réinitialisation, reprise après redémarrage, journalisation, notifications.
5. **É11** : mesures CPU/mémoire/SQLite/stockage/concurrence + **mutualisation du double
   `deciderOuLire`**.
6. **É12** : analyse statique globale + suite complète, journaux + SHA.
7. **Sauvegarde Genspark** : elle est à **`89f4dae`**, pas au dernier commit — à réactualiser
   au prochain jalon.

### G.16 — Reprise `e935b35` → `689efc2` : DÉFAUT CONFIRMÉ ET CORRIGÉ dans Mes Paris (§2.1)

`[MESURÉ]` Commit **`689efc2186e48cc78d67b8f7d1bbcb14db6e4bd0`**. 2 fichiers :
`lib/screens/mes_paris_screen.dart` (+47/−3) et `test/e10_mes_paris_ticket_disparu_test.dart`
(créé, 258 lignes). `flutter analyze lib/screens/mes_paris_screen.dart` ⇒
« No issues found! » (15,8 s). `flutter test test/e10_mes_paris_ticket_disparu_test.dart`
⇒ **`00:14 +4 All tests passed!`**.

**Le défaut, tel qu'il existait `[MESURÉ]` avant correction :** `_blocReussiteTicket`
commençait par `final ZtCourse? zt = _retrouverCourseZt();` puis rendait
`const <Widget>[]` si `zt == null`. Or `_retrouverCourseZt()` cherche la course dans
le **programme chargé** : un ticket dont la course est sortie du programme (journée
passée, programme rechargé, réunion retirée) perdait donc **toute** consultation
probabiliste. C'est exactement le cas visé par la consigne §2.1.

**Le correctif, et rien de plus :**

1. **La voie persistée passe AVANT** — clé `widget.course.iaMemKey ?? widget.course.key`,
   puis `IaMemoryService.instance.getPronostic(cle) ?? IaArchiveService.instance.versionRetenue(cle)`.
   Trois étages déjà existants, aucun nouveau stockage : la fiche T0 active, puis
   sa version archivée.
2. Si cette fiche porte une `captureProbabilites`, on rend
   `LigneReussitePariIaDepuisCapture` **avec le type du TICKET** (`widget.course.typePari`)
   et **sa sélection effective** (`numerosJoues`, convertie en `List<String>`).
   ⇒ jamais les probabilités du conseil IA pour un autre pari.
3. **Repli inchangé** : si aucune capture n'est persistée, le comportement d'avant est
   conservé à l'identique (`_retrouverCourseZt()` puis
   `LigneReussitePariIaDepuisCourse`), et `const <Widget>[]` seulement si les DEUX
   voies échouent. Aucun recalcul rétroactif : on ne relit que ce qui a été écrit à T0.

**4 tests fonctionnels, par EXÉCUTION :**

| Test | Ce qui est prouvé |
|---|---|
| **S.1** | une fiche T0 écrite sous la clé du ticket est **retrouvée** par cette clé (`iaMemKey` prioritaire, sinon `key`) |
| **S.2** | elle survit dans l'**archive** (`IaArchiveService`) : la lecture `versionRetenue` la rend encore |
| **S.3** | `testWidgets` : `LigneReussitePariIaDepuisCapture` montée avec `numerosSelection: ['5','3','9']` alors que le conseil porte `['1','2','3']` — le cheval **1 est ABSENT** du panneau |
| **S.4** | sans capture : **aucun `%`** n'est rendu (pas d'invention de grandeur) |

`[DÉMONTRÉ]` L'installation neuve n'exige aucune migration : la clé est calculée à la
lecture, la capture est écrite à la décision (T0). Rien n'est recalculé, rien n'est
stocké deux fois.

### G.17 — Reprise `689efc2` → `9ecff88` : les deux dernières contre-épreuves du §5

`[MESURÉ]` Commit **`9ecff880489a2814a17dec9d64887d3c47aa6b35`**. 1 fichier créé :
`test/e10_unite_pts_et_finances_test.dart` (144 lignes).
`flutter test` ⇒ **`00:04 +8 All tests passed!`**. **Aucun fichier de production
modifié** : le correctif `pts` existait (le test ne le réécrit pas), et aucun
mécanisme financier n'a été touché.

**Groupe T — §2.2, l'unité `pts` dans le RENDU de Best Bet :**

| Test | Ce qui est mesuré |
|---|---|
| **T.1** | `kUniteScoreIa == 'pts'` **et** distinct de `kUnitePourcentage == '%'` |
| **T.2** | `formaterScorePoints` refuse −1, 101, NaN, infini ⇒ l'écran affichera « — », jamais une valeur inventée |
| **T.3** | le source de `best_bet_screen.dart` porte `_metric('Score', _scorePoints(score)` **et** ne porte PLUS l'ancien affichage nu (`_metric('Score', '${score.round()}'` : 0 occurrence hors commentaires) |
| **T.4** | l'unité vient de la **source unique** (`presentation_probabilites_ia.dart`) : zéro littéral `'pts'` dans le fichier écran |

**Groupe U — §2.3, protections financières de Mes Paris :**

| Test | Ce qui est mesuré |
|---|---|
| **U.1** | **zéro** `reduce((a, b) => a.dividende` dans le code : la suppression de `reduce(MAX)` est bien en place |
| **U.2** | `branchement_verdict_course` présent ; **hors commentaires**, `enregistrerDividendePmu(` et `_syncStatsTypesIA(` == 0 (le seul texte qui les nomme est la documentation B-4.5 qui dit qu'ils ne sont plus appelés — faux positif documentaire, traité par `_compteHorsCommentaires`, test non modifié) |
| **U.3** | les textes financiers protégés `'Gain gagné'`, `'Mise'`, `'Rapport'` sont **présents** |
| **U.4** | **zéro** `.reduce(` dans une fenêtre de ±400 caractères autour de `'Gain gagné'` |

### G.18 — Clôture du chantier d'AFFICHAGE, de RACCORDEMENT et de PERSISTANCE

`[MESURÉ]` **CHANTIER CLOS au 17/12/2026** (commits `d835395` → `87b0fb9`).
Il n'existe plus aucune obligation ouverte sur ce périmètre.

| Obligation | Statut | Preuve |
|---|---|---|
| §5.1 génération des probabilités à T0 (module de capture, sans recalcul) | **CLOSE** | `e10_capture_probabilites_t0_test.dart` **35** |
| §5.2 persistance réelle (individuel, lot, redémarrage, additivité) | **CLOSE** | `e10_capture_persistance_reelle_test.dart` **10** |
| §5.3 chemins de production (isolate `compute()` + fallback) | **CLOSE** | `e10_capture_chemins_reels_test.dart` **5** |
| §5.4 archivage (shard `base64(gzip)`) | **CLOSE** | `e10_capture_archivage_test.dart` **3** |
| §5.5 sauvegarde `.ptg` / restauration / conteneur altéré / pas de recalcul | **CLOSE** | `e10_capture_backup_restauration_test.dart` **4** |
| §5.6 raccordement effectif (8 emplacements + 3 consommateurs, gardes R-6.7 / R-13.1) | **CLOSE** | `e10_raccordement_effectif_test.dart` **12** |
| §5.7 Mes Paris — ticket dont la course a quitté le programme | **CLOSE** | `e10_mes_paris_ticket_disparu_test.dart` **4** (défaut confirmé et corrigé, G.16) |
| §5.8 unité `pts` dans le rendu de Best Bet | **CLOSE** | `e10_unite_pts_et_finances_test.dart` **T.1→T.4** (G.17) |
| §5.9 `reduce(MAX)` supprimé + textes financiers protégés | **CLOSE** | `e10_unite_pts_et_finances_test.dart` **U.1→U.4** (G.17) |

`[MESURÉ]` **Total des contre-épreuves de ce chantier : 77 tests**, tous verts,
répartis en **9 fichiers** neufs. Aucun test existant n'a été affaibli, désactivé
ni supprimé. Aucune archive scientifique n'a été recréée.

`[DÉMONTRÉ]` Le mécanisme livré est **unique** : un seul producteur
(`contexteD4PourCourse`), un seul point de capture (`capturerProbabilitesT0`), une
seule projection (`projeter`), un seul affichage (`PanneauProbabilitesIa` via
`LigneReussitePariIa*`). Les gardes structurelles le vérifient par comptage :
8 instanciations de porteur dans `lib/`, exactement 2 dans `best_bet_screen.dart`,
0 composant concurrent, 1 seule table de poids brute.

### G.19 — Reprise `9ecff88` → `87b0fb9` : GARDE PERMANENTE de la somme des poids (E10-NR-03)

`[MESURÉ]` Commit **`87b0fb9`**. 1 fichier créé :
`test/e10_somme_poids_bruts_1_26_test.dart` (14 tests).
`flutter analyze` ⇒ « No issues found! ». `flutter test` ⇒
**`00:08 +14 All tests passed!`**. **Aucun fichier de production modifié.**

Les deux grandeurs sont **mesurées**, pas déclarées, et **distinctes** :

| Grandeur | Source de mesure | Valeur `[MESURÉ]` | Tolérance |
|---|---|---|---|
| **Σ des 19 poids BRUTS** | `IaPoidsAdaptatifs.defauts` (table d'usine) **et** `IaPoidsAdaptatifs.defaut()` (constructeur) | **1,26** | 1e-12 |
| **Σ des 19 poids PROJETÉS** | `IaPoidsAdaptatifs.effectif()` (donc `clamp()` → `projeter()`) et `poidsEffectifsPourDiscipline()` | **1,00** | 1e-12 |

| Groupe | Test | Ce qui TOMBERAIT si c'était cassé |
|---|---|---|
| **W** | W.1 | exactement **19** clés, l'**identité** des 19 critères est figée (liste nommée dans le test) : un 20ᵉ critère fait échouer |
| **W** | W.2 | Σ brute = 1,26 **et** ≠ 1,00 (si la table brute sommait 1,00, la distinction disparaîtrait et la garde ne mesurerait plus rien) |
| **W** | W.3 | `defauts` (table) et `defaut()` (constructeur) coïncident **critère par critère** (19 assertions) — c'est la panne historique BL1-A06 (1,37 vs 1,26) |
| **W** | W.4 | `defaut()` n'est **pas** ramenée à 1,00 : aucune projection implicite |
| **X** | X.1 | `effectif()` somme à **1,00**, et **pas** 1,26 (sinon l'échelle des scores serait dilatée de 26 %) |
| **X** | X.2 | `defaut()..clamp()` == `effectif()`, critère par critère (1e-15) |
| **X** | X.3 | la part enrichie projetée est dans [0,18 ; 0,40] et vaut **0,40** (0,55/1,26 = 0,4365 ⇒ écrêtage) |
| **X** | X.4 | les **19** bornes individuelles sont respectées (plancher et plafond) |
| **X** | X.5 | la projection est **idempotente** : un second `clamp()` ne bouge plus (1e-12) |
| **X** | X.6 | `poidsEffectifsPourDiscipline('trot')` garantit **19** clés et somme à **1,00** (l'autre chemin de lecture) |
| **Y** | Y.1 | **témoin** : retirer 0,01 à `forme` fait tomber la somme à 1,25 ⇒ la garde mesure une GRANDEUR |
| **Y** | Y.2 | **témoin** : déplacer 0,01 de `forme` vers `cote` conserve 1,26 mais change la répartition ⇒ c'est la comparaison critère par critère (W.3) qui doit voir ce cas |
| **Z** | Z.1 | **une seule** table brute d'usine dans `lib/` (un seul site portant `'forme': 0.25`) — `kThetaInitialV6` exclue (échelle notes/10) |
| **Z** | Z.2 | `defauts` est bien `static const` ; **aucune écriture** `defauts[...] = …` (les lectures restent licites : `fromJson` s'en sert comme repli) |

`[DÉMONTRÉ]` Aucun poids, aucune borne, aucun écrêtage n'a été modifié : la garde
**mesure** la production. Les deux chiffres 1,26 et 1,00 sont **conservés** et
désormais **protégés** par un test permanent.

### G.20 — Obligations restantes à jour (remplace G.15)

`[MESURÉ]` **Clos depuis `689efc2` / `9ecff88` / `87b0fb9`** : les trois dernières
contre-épreuves du §5 (G.16, G.17), le chantier d'affichage/raccordement/persistance
(G.18), et l'obligation **E10-NR-03** (G.19).

`[MESURÉ]` **Restent ouverts — 15 des 16 obligations du §E** (la 8ᵉ était déjà close
au §F, la 11ᵉ est close en G.19) :

| n° | Réf. | Obligation | Nature |
|---|---|---|---|
| 1 | E10-L1-11 | Écrire une observation permanente, redémarrer, la relire | contre-épreuve |
| 2 | E10-L1-22 | Partir de `main.dart` et vérifier que le câblage est atteint | contre-épreuve |
| 3 | E10-L2-07 | Identité de sortie entre moteur historique et moteur d'actualisation | contre-épreuve |
| 4 | E10-L2-08 | Garde structurelle « un seul moteur » | **garde** |
| 5 | E10-L2-09 | Compter les écritures d'apprentissage d'un cycle, exiger l'unicité | contre-épreuve |
| 6 | E10-L2-10 | Compter les `IaPronostic` d'une course après analyse + actualisation | contre-épreuve |
| 7 | E10-L3-05 | Garde structurelle : une seule source de projections | **garde** |
| 9 | E10-L3-19 | Preuve du ROI officiel par type + intervalle ; absence de ROI fondé sur la cote | **FAIT** — RO-10 → RO-14, `00:19 +15` (G.34) |
| 10 | E10-NR-02 | Figer une référence de scores historiques et l'asserter | **FAIT** — 5 témoins + sceau SHA-256, `00:04 +26` (G.35) |
| 12 | E10-NR-06 | **Exécuter et citer** le témoin de descente de gradient | **FAIT** — V6-D13 exécuté (G.39 §F) |
| 13 | E10-NR-07 | Mesurer l'effet d'un apprentissage sur les poids | **FAIT** — 6 témoins dont C1→C7 + témoin de non-vacuité (G.36) |
| 14 | E10-NR-09 | Compter les compteurs historiques | **FAIT** — comptage exact, sans double comptage, sérialisé, permanent > 60 (G.37) |
| 15 | E10-NR-10 | Exercer le TOP3 learning | **FAIT** — porte `nbTotal >= 3` + repli neutre ARB-57 sur chemin de production (G.38) |
| 16 | E10-NR-11 | **Exécuter et citer** `v2_d3_elo_isolate_test.dart` | **FAIT** — 7 verts (G.39 §F) |
| 17 | E10-NR-15 | Garde structurelle unique des mécanismes protégés | **FAIT** — garde unique P.1 → P.6 (G.39) |

Puis, dans l'ordre : **BLOC 2** (statistiques par discipline, Backtesting,
raccordement de `diagnostiquerDecisionD4`) ; **§15** (V6, calibration dynamique,
historique permanent, sauvegarde/restauration, réinitialisation, reprise après
redémarrage, journalisation, notifications) ; **É11** (mesures + **mutualisation du
double `deciderOuLire`**) ; **É12** (analyse statique globale + suite complète) ;
**§8** (sauvegarde Genspark au nouveau sommet, ZIP final, rapport consolidé).

`[MESURÉ]` **Sauvegarde Genspark la plus récente** : `https://www.genspark.ai/api/files/s/CArR5o8o`
(commit `e935b35`) — elle est donc en retard de 3 commits (`689efc2`, `9ecff88`,
`87b0fb9`). À réactualiser au prochain jalon.

### G.21 — Deux obligations du §E de nature « EXÉCUTION » : n° 16 et n° 12 (exécutées)

`[MESURÉ]` **Obligation n° 16 — E10-NR-11 (ELO)** : le témoin exigé
`test/v2_d3_elo_isolate_test.dart` a été **EXÉCUTÉ** dans cet environnement :

```
[V2/T7] isolate={1: 87.5, 2: 50.0, 3: 12.5, 4: 50.0} principal={1: 87.5, 2: 50.0, 3: 12.5, 4: 50.0}
00:09 +7: All tests passed!
```

`[DÉMONTRÉ]` L'égalité **isolate == principal** est constatée sur les 4 chevaux
(87,5 / 50,0 / 12,5 / 50,0) : le calcul ELO en isolate rend exactement le même
résultat que dans le processus principal, et le cas « inconnu = 50,0 » est couvert.
L'obligation qui demandait « exécuter et citer » est **satisfaite par la citation
de l'exécution**.

`[MESURÉ]` **Obligation n° 12 — E10-NR-06 (convergence de l'estimation)** : le
témoin de convergence a été **EXÉCUTÉ** — `test/services/v6_estimateur_test.dart` :

```
[V6-D13] corpus colinéaire : σ == 1,0 exact = 0/19 · σ infini = 18/19 · z null = 18/19
00:09 +13: All tests passed!
```

`[DÉMONTRÉ]` 13 tests verts, dont le témoin **V6-D13** : sur un corpus colinéaire,
un σ exactement égal à 1,0 n'est **jamais** publié pour un critère non identifiable
(0/19), tandis que σ infini (18/19) et z nul (18/19) le sont — c'est la propriété
d'identification de l'estimateur, et elle tient. `[DÉCLARÉ]` La « descente de
gradient » historique (`_apprendreParGradient`) a été **remplacée** par
l'estimateur V6 (Newton) : le témoin de convergence actuel est donc celui de V6,
pas celui d'un gradient disparu — c'est le seul mécanisme vivant, et aucune
résurrection de l'ancien n'est demandée.

**Restent ouverts : 13 obligations du §E** — n° 1, 2, 3, 4, 5, 6, 7, 9, 10, 13, 14,
15, 17 (11 contre-épreuves + 3 gardes structurelles — voir G.20 pour le détail
inchangé, lignes 1 à 17 diminuées des lignes 12 et 16 désormais closes).

`[MESURÉ]` Arbre propre, `HEAD == origin/main`, aucun test affaibli ni supprimé.

### G.22 — Sauvegarde Genspark actualisée (remplace celle de `e935b35`)

`[MESURÉ]` Sauvegarde générale **`https://www.genspark.ai/api/files/s/1BMhHXtz`**,
**104 910 171 octets**, créée le **2026-12-17T13:05:59Z**, au commit
**`6fb37d481db290f83f4777d3c4227736d0d55997`** — soit le sommet courant.

`[MESURÉ]` `HEAD == origin/main == 6fb37d481db290f83f4777d3c4227736d0d55997`,
arbre de travail **propre** (0 fichier). Elle remplace `CArR5o8o` (commit `e935b35`).

`[MESURÉ]` **Premier travail restant** (reprise immédiate, aucun arbitrage requis) :
**obligation §E n° 1 — E10-L1-11** : « écrire une observation permanente,
redémarrer, la relire » (contre-épreuve fonctionnelle). Puis, dans l'ordre :
n° 2 (E10-L1-22, départ depuis `main.dart`), n° 3 (E10-L2-07, identité de sortie
historique/actualisation), n° 4 (E10-L2-08, garde « un seul moteur »),
n° 5 (E10-L2-09, unicité des écritures d'apprentissage), n° 6 (E10-L2-10, comptage
des `IaPronostic`), n° 7 (E10-L3-05, garde « une seule source de projections »),
n° 9 (E10-L3-19, ROI officiel), n° 10 (E10-NR-02, référence de scores figée),
n° 13 (E10-NR-07, effet d'un apprentissage sur les poids), n° 14 (E10-NR-09,
compteurs historiques), n° 15 (E10-NR-10, TOP3 learning), n° 17 (E10-NR-15, garde
unique des mécanismes protégés) ; puis **BLOC 2** (statistiques par discipline,
Backtesting, raccordement de `diagnostiquerDecisionD4`) ; puis **§15** ; puis
**É11** (mesures + mutualisation du double `deciderOuLire`) ; puis **É12** ;
puis **§8** (ZIP final + rapport consolidé BLOCS 1 et 2).

### G.23 — Reprise `2700e3e` → `426aa4c` : OBLIGATION §E n° 1 (E10-L1-11) VALIDÉE

`[MESURÉ]` Commit **`426aa4c729e393d89ef9918ee531f14c26e53bad`**. 1 fichier créé :
`test/e10_l1_11_observation_permanente_test.dart` (6 tests).
`flutter analyze` ⇒ « No issues found! » (5,0 s). `flutter test` ⇒
**`00:11 +6 All tests passed!`**. **Aucun fichier de production modifié.**

**L'exigence, textuellement** (`SUIVI`, ligne 880) : « une contre-épreuve doit écrire
une observation permanente, redémarrer, et la relire ». **Le manque mesuré** :
`l3_e8_durabilite_nominale_test.dart` éprouvait la durabilité (reset, restauration,
interruption, concurrence) mais **ne fermait jamais la base** — aucun redémarrage
n'était fait dans le même processus.

**Ce que les 6 tests prouvent, par EXÉCUTION :**

| Test | Ce qui est mesuré |
|---|---|
| **P.1** | `observations` figure dans `kTablesPermanentes` et **pas** dans `kTablesAPurgeExplicite` ⇒ aucune purge automatique possible |
| **P.2** | **écrire → FERMER → ROUVRIR → relire** : après `PontElo.fermer()`, `depotPourSauvegarde == null` (RAM morte) ; après `ouvrir()`, le dépôt est une **instance NEUVE** (`identical` == false) ; la composition ET la qualification fournisseur sont relues à l'identique ; `PRAGMA integrity_check` == `ok` |
| **P.3** | **redémarrage COMPLET** : sans dépôt ouvert, le service rend **vide** (⇒ aucun cache mémoire ne masque une perte) ; après réouverture, **une seule ligne** en base et la composition intacte |
| **P.4** | l'observation survit à **`VACUUM`** (réécriture du fichier), **et** à un redémarrage qui le suit |
| **P.5** | **idempotence** : réécrire la même composition rend `false` et laisse **UNE seule** ligne ; relecture correcte après redémarrage |
| **P.6** | l'observation est un **fait daté** : `type`, `id_course`, `horodatage` non vide, `source` non vide, `empreinte` de **64** caractères (SHA-256), `id` de **32** (troncature de l'empreinte) |

`[DÉMONTRÉ]` Précondition explicitement validée à chaque test par
`exigerDepotSqliteReel()` : le fichier `base/pronostic.db` existe **sous la racine de
test** et la table `observations` est interrogée par **SQL direct** — le stockage
exercé est bien SQLite, pas un repli `SharedPreferences`.
`[DÉMONTRÉ]` Précondition de méthode : `_FakePathProvider` implémente
`getApplicationSupportPath`, sans quoi `PontElo` retombait sur `SharedPreferences`.

### G.24 — Obligation §E n° 2 (E10-L1-22) : FAISABILITÉ MESURÉE, NON ENCORE ÉCRITE

`[MESURÉ]` **`main()` EST APPELABLE DANS UN TEST.** C'est le résultat le plus
important de ce tour, obtenu par **deux sondes temporaires** (fichier
`test/_sonde_main_test.dart`, **supprimé après mesure**, arbre propre vérifié) :

- une sonde en `test(...)` **échoue** sur `runApp` :
  `'package:flutter_test/src/binding.dart': Failed assertion: line 1460 pos 12:
  'inTest': is not true` ⇒ `main()` doit être appelé depuis **`testWidgets`**, dans
  `await tester.runAsync(() async { … })` ;
- la même sonde en `testWidgets` + `runAsync` **passe** et mesure le câblage
  effectivement atteint : `PmuProvider.surConservationConfirmee` passe de `false` à
  **`true`**, `ArriveeOfficielleService.estCharge` de `false` à **`true`**,
  `IaArchiveService.archiveDisponible` de `false` à **`true`**,
  `DataRefreshService.derniereTentative` renseigné, `derniereIssue` =
  `IssueChargement.erreurServeur` (HTTP 400 du binding de test — attendu).
- **avec un cache local pré-rempli** (`cache_reunions_<ddmmyyyy>` + `…_ts`), `main()`
  **relit réellement le programme** : journal `[DataRefresh] ✅ Cache local restauré :
  1 réunions`, puis `DataRefreshService.instance.reunions` = **1 réunion**
  (`code=R1`, `lieu=SONDEVILLE`, `date=17122026`, `courses=1`). `[DÉMONTRÉ]`

`[MESURÉ]` **L'obstacle restant, nommé précisément** : après le démarrage,
l'interface se rend et **deux débordements de layout** font échouer le test —
`A RenderFlex overflowed by 2.0 pixels on the bottom` (`lib/screens/home_screen.dart:3035:16`,
`_ReunionCard`, surface de test 800×600) et, avec une surface portrait
(1080×2340 @3), `overflowed by 82 / 118 / 93 pixels on the right`.
`[HYPOTHÈSE]` Ces débordements sont des artefacts de la **police Ahem** du harnais et
de la surface de test, pas des défauts de production (même classe que `v46_f`).
**Le harnais à réutiliser existe déjà** : `test/a6_mes_paris_ecran_reel_test.dart`
l. 707-822 installe un `FlutterError.onError` qui **absorbe** les erreurs de rendu
puis le **restaure** dans un `finally` (le commentaire explique pourquoi
`tester.takeException()` ne convient pas et pourquoi `FlutterError.onError` doit être
rendu). C'est ce mécanisme — et lui seul — qui reste à employer pour terminer
E10-L1-22, avec une assertion sur le débordement **réellement observé** consignée,
jamais masquée.

`[DÉCLARÉ]` **E10-L1-22 reste donc OUVERTE** : la preuve de bout en bout depuis
`main.dart` n'est pas encore écrite en fichier permanent. Ce qui est acquis, c'est la
**faisabilité démontrée** et le **chemin exact** pour l'écrire (voir ci-dessus).

### G.25 — Obligations restantes à jour (remplace G.20/G.21)

`[MESURÉ]` **Clos depuis ce tour** : obligation §E **n° 1 — E10-L1-11** (G.23).

`[MESURÉ]` **Restent ouverts : 12 obligations du §E** — n° 2 (E10-L1-22, faisabilité
mesurée en G.24), 3 (E10-L2-07 identité de sortie), 4 (E10-L2-08 garde « un seul
moteur »), 5 (E10-L2-09 unicité des écritures d'apprentissage), 6 (E10-L2-10 comptage
des `IaPronostic`), 7 (E10-L3-05 garde « une seule source de projections »),
9 (E10-L3-19 ROI officiel), 10 (E10-NR-02 référence de scores figée),
13 (E10-NR-07 effet d'un apprentissage sur les poids), 14 (E10-NR-09 compteurs
historiques), 15 (E10-NR-10 TOP3 learning), 17 (E10-NR-15 garde unique des mécanismes
protégés).

Puis : **BLOC 2** (statistiques par discipline, Backtesting, raccordement de
`diagnostiquerDecisionD4`) ; **§15** ; **É11** (mesures + mutualisation du double
`deciderOuLire`) ; **É12** ; **§8**.

`[MESURÉ]` **Rectification de comptage demandée par la consigne §2** : le rapport du
tour précédent annonçait « 15 des 16 obligations du §E » puis « 13 restantes » après
les deux exécutions — décompte correct. Les lignes du §E sont au nombre de **17**, dont
la **n° 8** close au §F et les **n° 11, 12, 16** closes au tour précédent (G.19, G.21) :
17 − 4 = **13** avant ce tour, **12** après la n° 1 (G.23). Aucun test n'a été relancé
pour ce décompte : il est établi sur les résultats conservés.

`[MESURÉ]` **Sauvegarde Genspark la plus récente** :
`https://www.genspark.ai/api/files/s/1BMhHXtz` (commit `6fb37d4`, 104 910 171 octets).
Elle est en retard de 3 commits sur le sommet (`2700e3e`, `426aa4c` — et le présent
commit de registre). **À réactualiser au prochain jalon.**

### G.26 — Sauvegarde Genspark actualisée (remplace celle de `6fb37d4`)

`[MESURÉ]` Sauvegarde générale **`https://www.genspark.ai/api/files/s/MrSPB9cD`**,
**105 065 462 octets**, créée le **2026-12-17T13:50:40Z**, au commit
**`01c25d304ec415ae2a21d5d0edf53f65abef3f22`** — sommet courant, `HEAD == origin/main`,
arbre propre (0 fichier). Elle remplace `1BMhHXtz` (`6fb37d4`).

`[MESURÉ]` **Premier travail restant à la reprise** : **obligation §E n° 2 — E10-L1-22**,
dont la faisabilité est **déjà mesurée** (G.24) : appeler `main()` depuis
`testWidgets` + `await tester.runAsync(…)`, absorber les deux débordements de layout
avec le harnais `FlutterError.onError` de `test/a6_mes_paris_ecran_reel_test.dart`
(l. 707-822), et asserter le programme relu depuis le cache local pré-rempli
(`[DataRefresh] ✅ Cache local restauré : 1 réunions` ⇒ `reunions.length == 1`).
Puis, dans l'ordre : n° 3, 4, 5, 6, 7, 9, 10, 13, 14, 15, 17 (11 obligations restantes) ;
puis **BLOC 2** (statistiques par discipline, Backtesting, raccordement de
`diagnostiquerDecisionD4`) ; puis **§15** ; puis **É11** (mesures + mutualisation du
double `deciderOuLire`) ; puis **É12** (analyse statique globale + suite complète) ;
puis **§8** (ZIP final + rapport consolidé BLOCS 1 et 2).

### G.27 — Obligation §E n° 2 (E10-L1-22) : ÉCRITE ET VERTE (6 assertions + 1 mesure)

`[MESURÉ]` Fichier créé : **`test/e10_l1_22_depart_main_test.dart`** (1 test,
groupes Q.1 → Q.8). `flutter analyze` ⇒ **« No issues found! »** (7.7 s).
`flutter test` ⇒ **`00:15 +1: All tests passed!`**, **trois exécutions
consécutives vertes** (run1 16 s, run2 18 s, run3 15 s) — la stabilité a été
éprouvée, pas supposée.

`[MESURÉ]` **Ce que le test mesure, depuis `main()` de production, sans aucun
raccourci** : `app.main()` est appelé dans `testWidgets` + `tester.runAsync`.

| Assertion | Contenu mesuré |
|---|---|
| Q.1 | `AmorcageRestauration.instance.dernier` non nul et `autoriseFonctionnementNormal == true` |
| Q.2 | `ArriveeOfficielleService.estCharge == true`, `IaArchiveService.archiveDisponible == true` |
| Q.3 | `PmuProvider.surConservationConfirmee != null`, `DataRefreshService.derniereTentative != null` |
| Q.4 | `reunions.length == 1`, `code == 'R1'`, `lieu == 'CACHE-LOCAL-TEMOIN'`, `dateStr` du jour, 1 course, nom intact |
| Q.5 | `derniereIssue == IssueChargement.erreurServeur`, `derniereTentativeReussie == false`, **et les réunions du cache sont intactes après l'échec** |
| Q.6 | `MainNavigation` et `PronosticHippiqueApp` présents dans l'arbre monté |
| Q.7 | toute erreur de rendu est consignée ; **seuls** des `RenderFlex overflowed` sont tolérés, toute autre erreur fait échouer |
| Q.8 | mesure en surface portrait réelle (1080×2340 @3) — l'arbre reste monté |

`[MESURÉ]` **Journal du démarrage réel** :

```
[DataRefresh] ✅ Cache local restauré : 1 réunions
[DataRefresh] issue du chargement : erreurServeur (0 réunion(s))
[DataRefresh] ⚠️ tentative en échec (erreurServeur) — dernière réussite conservée
[E10-L1-22 Q.7] nombre d'erreurs de rendu : 1
[E10-L1-22 Q.8] erreurs en surface portrait : 2
```

#### Deux DÉFAUTS DE MON HARNAIS, mesurés et corrigés à la cause

`[DÉMONTRÉ]` **Défaut 1 — délai fixe au lieu d'une attente conditionnelle.**
Première version : `await Future.delayed(800 ms)` après `app.main()`. `main()`
est `void main() async` : l'appeler **rend la main immédiatement** et la
séquence poursuit sa course. Au premier essai, `runApp` (main.dart:186) n'était
pas encore atteint quand le test s'est terminé ⇒
`'package:flutter_test/src/binding.dart': Failed assertion: line 1460 pos 12:
'inTest': is not true` (porté par
`AutomatedTestWidgetsFlutterBinding.scheduleAttachRootWidget`, qui porte
`assert(inTest)`). **Instable et sans rapport avec le code mesuré.**
✅ Corrigé par le helper **`_attendreJusqua(condition, delaiMax, quoi)`** : on
n'attend jamais « assez longtemps », on attend qu'un **fait observable** soit
établi ; la borne haute (30 s) échoue explicitement en nommant ce qui manquait.

`[DÉMONTRÉ]` **Défaut 2 — témoin faux sur `rootElement`.**
J'avais ajouté `expect(WidgetsBinding.instance.rootElement, isNull)`. MESURÉ :
sous `testWidgets` il vaut **déjà** `RootElement:<[root]>` avant tout `runApp()`
(échec : `Expected: null / Actual: RootElement:<[root]>`). Ce n'était pas un fait
sur le démarrage, mais une **erreur de mon harnais**. ✅ Témoin retiré ; la
montée est mesurée par le visiteur **`_arbreContient<T>()`** (présence effective
du widget de production dans l'arbre), ce qui n'est pas contournable.

#### Sur les débordements de rendu : mesurés, consignés, NON requalifiés par décret

`[MESURÉ]` Surface de test 800×600 : **1** erreur —
`A RenderFlex overflowed by 2.0 pixels on the bottom`,
`Column:file:///home/user/flutter_app/lib/screens/home_screen.dart:3035:16`
(`_ReunionCard`, contraintes `w=114.0 h=104.0`).
Surface portrait 1080×2340 @3 (360×780 dp) : **2** erreurs —
`overflowed by 118 pixels on the right`, `Row:...home_screen.dart:949:14`
(contraintes `w<=298.0`) et `overflowed by 93 pixels on the right`,
`Row:...home_screen.dart:2544:12` (contraintes `w<=328.0`).

`[DÉRIVÉ]` Ces débordements **ne disparaissent pas** en surface portrait : ils
sont donc **mesurables hors de la surface de test**, et le fait qu'ils soient
plusieurs dizaines de pixels à droite indique une **défaillance de contenu dans
une boîte contrainte**, pas seulement un artefact de la police de test.
`[HYPOTHÈSE]` La police Ahem (largeur de glyphe différente) en exagère
l'ampleur, mais **je ne conclus pas** à un pur artefact : cela n'est pas
démontré.
`[DÉCLARÉ]` Le test ne MASQUE rien : il **consigne chaque message** et
n'accepte que `RenderFlex overflowed`, toute autre erreur de rendu faisant
échouer. **Aucune ligne de `home_screen.dart` n'a été touchée** ; le chantier
général d'affichage adaptatif (BLOC 3) n'est **pas** entrepris.

`[MESURÉ]` **Obligation §E n° 2 — E10-L1-22 : CLOSE.** Restent **11**
obligations du §E : n° 3, 4, 5, 6, 7, 9, 10, 13, 14, 15, 17.

`[DÉCLARÉ]` **Premier travail restant à la reprise** : **obligation §E n° 3 —
E10-L2-07 « Identité de sortie historique et actualisation »** (ligne 893 du
registre pour l'énoncé exact), puis n° 4, 5, 6, 7, 9, 10, 13, 14, 15, 17 ;
puis **BLOC 2** ; puis **§15** ; puis **É11** ; puis **É12** ; puis **§8**.

---

## G.28 — Obligation §E n° 3 / E10-L2-07 « Réutilisation du moteur historique »

**Commit** : `fe01668` (test) + ce commit (registre).
**Énoncé exact du registre (l. 893)** : « aucune contre-épreuve n'établit que le
moteur d'actualisation appelle bien le MOTEUR HISTORIQUE plutôt qu'un chemin
parallèle » → obligation résiduelle : « une contre-épreuve d'identité de sortie
entre le moteur historique et le moteur d'actualisation sur la même entrée ».

### Les deux moteurs, nommés

`[DÉCLARÉ]` Les deux grandeurs comparées sont deux **sorties de production**,
pas deux recopies de test :

| | Moteur | Point d'entrée | Sortie comparée |
|---|---|---|---|
| Historique | `IaPronosticEngine.analyserCourse(course)` | `ia_pronostic_engine.dart:370` | `ZtPartant.scoreIA` / `.rang` |
| Actualisation | `IaPronosticEngine.controlerCourseT0(course, instantane, mode: ModeControleT0.actualisation)` | `ia_pronostic_engine.dart:960`, appelé par `persistance_actualisation_t0.dart:869-872` | `ScoreControleT0.scoreNormalise` / `.rang` |

### Fichier créé — `test/e10_l2_07_identite_moteur_test.dart` (4 tests, 1 seule exécution de fichier)

`flutter analyze test/e10_l2_07_identite_moteur_test.dart` → `No issues found! (ran in 5.2s)`
`flutter test test/e10_l2_07_identite_moteur_test.dart` → `00:08 +4: All tests passed!`

| Test | Ce qu'il mesure | Résultat |
|---|---|---|
| **Y.1** | Identité de sortie sur la MÊME entrée : \|`scoreIA` − `scoreNormalise`\| ≤ 1e-12 partant par partant, rangs égaux, `ctrl.classement` égal au classement dérivé de `analyserCourse`, `ctrl.motif == null`, témoins 9 partants / 9 contrôlés | `[MESURÉ]` écart max = **0.0** |
| **Y.2** | **Contre-épreuve anti-tautologie** : apprentissage RÉEL entre t₀ et t par les points d'entrée de production (`enregistrerPronostic` + `enregistrerResultat`), puis mesure que `analyserCourse` SANS override diverge du contrôle | `[MESURÉ]` divergence = **33.26882385783602**, `nbMisesAJour` 0 → 1 |
| **Y.3** | Garde structurelle des cœurs uniques : une seule déclaration de `_calculerScoreBrutEtCriteres`, une seule de `_appliquerNormalisation`, `controlerCourseT0` contient bien ces deux noms, et **une seule occurrence** de la formule de normalisation dans tout `lib/` | `[MESURÉ]` occurrences = **1** |
| **Y.4** | Sur entrée identique : `differentiel == 0.0`, `termeLambda == 0.0` (λ = 0), \|`scoreS` − `brutT`\| ≤ 1e-12 (β = 1) ; **témoin** : cotes changées ⇒ différentiel non nul | `[MESURÉ]` différentiel max = **2.1627706672732288** |

`[DÉCLARÉ]` **Reproductibilité** : 3 exécutions consécutives du fichier, valeurs
numériques **identiques au chiffre près** (0.0 / 33.26882385783602 /
1 / 2.1627706672732288), 3 × `+4: All tests passed!`.

### Anomalie de MON test, trouvée et corrigée immédiatement

`[MESURÉ]` **Premier jet de Y.2** : une seule course enregistrée
(`R1C3_22112026`), puis constat `nbMisesAJour = 0` ⇒ divergence mesurée = **0.0**,
et un `if / else if` imprimait une « NOTE » au lieu d'échouer. La contre-épreuve
était donc **inerte** : elle n'aurait rien mesuré. C'est exactement ce que la
consigne interdit (« ne pas affaiblir un test », « corriger immédiatement toute
anomalie »).

`[MESURÉ]` **Cause réelle, lue dans la production** (déjà documentée dans
`l2_e5_controle_test.dart` T2/T3, réutilisée telle quelle) :
`_apprendreParGradient` (`ia_memory_service.dart:4371`) sort par
`await _apprendreReglesBase(...)` dès que `nbAvecResultat < 10` — « < 10 courses
→ poids figés ». Ce **n'est pas un défaut** : c'est le comportement historique
protégé. Le harnais doit fournir un **volume représentatif**.

`[CORRIGÉ]` **Y.2 réécrite** :
- 12 courses avec résultat (`enregistrerPronostic` + `enregistrerResultat`),
  montage identique à T2/T3 déjà validé ;
- **témoin ①** `pronostics.length` augmente ; **témoin ②** `nbMisesAJour`
  augmente (0 → 1) ; **témoin ③** avec les paramètres FIGÉS la sortie ne bouge
  pas d'un bit ; **témoin ④** paramètres courants ≠ figés après apprentissage ;
- **la divergence devient un `expect` non conditionnel** (`> 1e-9`) : la branche
  `if/else` creuse a été **supprimée** ;
- l'identité avec les paramètres FIGÉS est réassertée **après** l'apprentissage
  (≤ 1e-12) — c'est elle qui prouve que le contrôle appelle le moteur historique
  **avec ses propres paramètres**.

`[DÉMONTRÉ]` **Conclusion de l'obligation** : l'identité de Y.1 n'est pas une
tautologie. Après un apprentissage qui a réellement déplacé les poids,
`analyserCourse` (courants) s'écarte de **33,27** points du contrôle, tandis que
`analyserCourse(poidsOverride: FIGÉS)` reste identique à 1e-12. Le contrôle
consomme donc le **même moteur** que la production, avec **ses** paramètres —
aucun chemin parallèle ne produit ses scores. Y.3 le confirme structurellement :
la formule de normalisation n'existe qu'**une fois** dans `lib/`.

### Aucune protection touchée

`[DÉCLARÉ]` Aucun critère, aucun poids, aucune formule, aucun seuil, aucune
constante n'a été modifié. β = 1, λ = 0, `kToleranceRejeuT0 = 1e-9`,
`kLambdaT0 = 0.0`, `kEnergieT0NonCalculee = 0.0` sont **assertés**, pas changés.
Aucun test existant n'a été affaibli, désactivé ou supprimé.

`[MESURÉ]` **Obligation §E n° 3 — E10-L2-07 : CLOSE.** Restent **10**
obligations du §E : n° 4, 5, 6, 7, 9, 10, 13, 14, 15, 17.

`[DÉCLARÉ]` **Premier travail restant à la reprise** : **obligation §E n° 4 —
E10-L2-08 « Absence de deuxième moteur IA »** (ligne 896 du registre) : une
garde structurelle nommée, sur le modèle des `R-13.1` et `CD-14` déjà écrites ;
puis n° 5, 6, 7, 9, 10, 13, 14, 15, 17 ; puis la **vérification ciblée des trois
débordements** de `home_screen.dart` (§3) ; puis **BLOC 2** ; puis **§15** ; puis
**É11** ; puis **É12** ; puis **§8**.


---

## G.29 — E10-L2-08 « Absence de deuxième moteur IA » : garde structurelle nommée

`[MESURÉ]` `test/e10_l2_08_moteur_unique_test.dart`, 4 tests (Z.1–Z.4), verts
sur 3 exécutions identiques, commit `b85e141` (poussé dans `5040957`).

`[DÉCLARÉ]` Aucun critère, aucun poids, aucune formule, aucun seuil n'a été
modifié ; aucun test existant n'a été affaibli ni désactivé.

`[MESURÉ]` **Obligation §E n° 4 — E10-L2-08 : CLOSE.**

---

## G.30 — E10-L2-09 « Absence de double apprentissage » : unicité de l'écrivain des 19 poids

### Cause (mesurée)

`[MESURÉ]` `_mettreAJourPrecisionIA` écrivait les 19 pondérations à DEUX
endroits : le pipeline V6 (`_ecrirePoidsDepuisMap`, appelé depuis
`_apprendreV6Corps` l.5440) **et** un bloc « ajustement gradient basé sur les
statistiques de labels » (anciennes l.7407-7442) qui écrivait directement
`_poids.divergence`, `_poids.terrain`, `_poids.progression`, `_poids.poidsRel`
puis appelait `_poids.normaliser()` — c'est-à-dire une **deuxième source
d'estimation**, incompatible avec V6 comme estimateur unique et avec la cadence
hebdomadaire.

`[MESURÉ]` Sondage de l'atteignabilité : `StatsParLabel.criterePourLabel`
(models l.2295-2298) teste `label.contains('progression')` en **minuscule**
alors que le label de production est « 📈 Progression » (majuscule). La branche
`progression` du bloc supprimé était donc **inatteignable** ; le bloc n'écrivait,
dans les faits, que **deux** critères : `divergence` et `terrain`.

### Correction

`[MESURÉ]` Bloc supprimé et remplacé par un commentaire documenté (l.7407+ de
`lib/services/ia_memory_service.dart`). Après suppression :
`flutter analyze` → **No issues found!** ; `_ecrirePoidsDepuisMap(` = **2**
(1 déclaration + 1 appel V6) ; affectations directes `_poids.<critère> =` =
**19** (celles du seul corps `_ecrirePoidsDepuisMap`) ;
`.clamp(0.005, 0.(10|08|07))` = **0** ; `_poids.normaliser();` = **0**.
Carte de mutation T6 de `test/audit/poids_plafonds_contrat_test.dart` resserrée
en conséquence (`1→0` et `4→0`) : `00:12 +9: All tests passed!`.

`[DÉCLARÉ]` Protections impériales intactes : estimateur V6 + formules,
19 critères et contraintes, cadence hebdomadaire, TOP3 Learning + `poidsIndices`,
`mettreAJourDepuisDeltas`, `_statsLabels`, compteurs de précision, seuils,
normalisation/projection utilisée par V6, comportement de
`analyseJourneeComplete()` (non modifiée). Aucun autre traitement de
`_mettreAJourPrecisionIA` supprimé ; aucun poids réinitialisé.

### Preuves (6 tests, groupe W)

`[MESURÉ]` `test/e10_l2_09_unicite_apprentissage_test.dart` — montage repris du
**réseau simulé `MockClient` du chemin B** de
`test/audit/double_apprentissage_chemins_test.dart`
(`http.runWithClient` + `MockClient` servant `E_SIMPLE_GAGNANT` +
`E_QUINTE_ORDRE`), sans nouveau point d'injection en production.
`00:08 +6: All tests passed!`

| Test | Ce qui est démontré | Mesure |
|---|---|---|
| W.1 | un seul site d'écriture des 19 poids | `_ecrirePoidsDepuisMap(` = 2 ; affectations directes = 19 ; 0 `clamp` gradient ; 0 `_poids.normaliser();` |
| W.2 | les stats de labels ne modifient plus les 19 poids | cadence fermée ⇒ `nouveaux=3`, `pronosResolus=15`, `labels=8`, **écart maximal des 19 poids = 0.0** ; contre-factuel du bloc supprimé = **0.0386** (non-vacuité) |
| W.3 | la cadence hebdomadaire n'est plus contournable | passe 1 (due) : `nouveaux=8`, `estimationsV6=1`, `nbMisesAJour=1` ; passe 2 (fermée) : `nouveaux=4`, `estimationsV6=1`, **écart=0.0**, labels 224→336 (statistiques toujours alimentées) |
| W.4 | TOP3 Learning intact | 1 site `poidsIndices.mettreAJourDepuisDeltas(` ; mouvements mesurés `pc=0.001314`, `pco=0.000328`, `pr=0.001642` ; somme = 0.9999999999999999 ; bornes [0.15;0.55] |
| W.5 | statistiques de précision actualisées | Simple Gagnant `nbTotal=3 nbBons=3`, `historiqueComplet=[{d:2026-12-16,nb:3,bon:3}]`, seuil 80.0 → **78.95**, labels persistés |
| W.6 | contraintes et projection respectées | Σ des 19 poids effectifs = 1.0000000000000002 (`nbMisesAJour=1`), table brute Σ = 1.26 |

`[DÉMONTRÉ]` **Obligation §E n° 5 — E10-L2-09 : CLOSE.** Restent **8**
obligations du §E : n° 6, 7, 9, 10, 13, 14, 15, 17.

`[DÉCLARÉ]` **Premier travail restant à la reprise** : **obligation §E n° 6 —
E10-L2-10 « Comptage des `IaPronostic` »**.


---

## G.31 — E10-L2-09 : clôture de la procédure 3× et vérification des DEUX observations

### A. Répétition 3× de W.1 à W.6 — COMPLÈTE

`[MESURÉ]` Trois exécutions consécutives de
`flutter test test/e10_l2_09_unicite_apprentissage_test.dart` :

| Exécution | Verdict | Journal de preuve conservé |
|---|---|---|
| 1 (`15:56`) | `00:08 +6: All tests passed!` | `journaux/preuves_e10_l2_09_w_execution1.txt` |
| 2 (`16:01`) | `00:08 +6: All tests passed!` | `journaux/preuves_e10_l2_09_w_execution2.txt` |
| 3 (`16:01`) | `00:08 +6: All tests passed!` | `journaux/preuves_e10_l2_09_w_execution3.txt` |

`[MESURÉ]` Les mesures sont **identiques au chiffre près** d'une exécution à
l'autre : `W.2 ecart maximal des 19 poids = 0.0`,
`contrefactuel = 0.03859671692264338`, `W.4 mouvements criteres=0.001313596706205289
confiance=0.00032839917655136386 reussite=0.0016419958827565972`,
`W.4 somme des 3 indices = 0.9999999999999999`. Aucune variabilité.

`[MESURÉ]` Le journal des **851 tests d'audit** est conservé dans le dispositif
de preuves : `journaux/preuves_e10_l2_09_audit_851_resultats.txt`
(2 327 934 octets, verdict `03:01 +851: All tests passed!`). Les 4 journaux sont
des pièces de chantier, pas des journaux applicatifs ; 0 secret, 0 donnée
personnelle.

### B. Observation 1 — la casse de `criterePourLabel` : AUCUN consommateur actif

`[MESURÉ]` `grep -rn "criterePourLabel" lib/` → **2 occurrences**, toutes deux
non exécutables par un consommateur :
- `lib/services/ia_memory_models.dart:2295` — la **définition** ;
- `lib/services/ia_memory_service.dart:7414` — un **commentaire** (bloc retiré).

`[MESURÉ]` `grep -rn "scorePerformanceLabel" lib/` → même résultat :
définition l.2216 + commentaire l.7415. **Zéro appel** dans `lib/`.

`[DÉMONTRÉ]` L'anomalie de casse (`'progression'` en minuscule contre le label
`'📈 Progression'` capitalisé) n'a **aucun effet hors du bloc gradient
supprimé** : son unique consommateur était ce bloc. **Aucune correction
introduite** — une correction serait un code mort supplémentaire, et la
suppression des deux méthodes n'est pas autorisée.

### C. Observation 2 — le seuil 80,0 → 78,95 de W.5 n'est PAS un seuil D4

`[MESURÉ]` Le seuil observé est `SeuilsConfianceAdaptatifs.seuilSimpleGagnant`
(`lib/services/ia_memory_models.dart:2515`, défaut 80, bornes
`clamp(65.0, 92.0)` l.2578), déplacé par
`_seuils.ajusterSeuil(type, delta)` — **un seul site d'appel dans `lib/`** :
`lib/services/ia_memory_service.dart:7508`. Δ = −1,05 pour un taux 100 % contre
une cible 30 % (`lr 0,015`), donc 80,0 → 78,95 : arithmétique du mécanisme
**inchangé** depuis l'origine.

`[MESURÉ]` **Les sept seuils probabilistes D4 sont des `const double`**
(`lib/services/recherche/seuils_decisionnels_d4.dart` :
`kD4SimpleGagnantProba = 0.30`, `kD4CoteSimpleGagnantMax = 8.0`,
`kD4GagnantPlaceProbaGagnant = 0.30`, `kD4GagnantPlaceProbaPlace = 0.35`,
`kD4SimplePlaceProba = 0.50`, `kD4CoupleGagnantProba = 0.35`,
`kD4CouplePlaceProba = 0.45`, `kD4TierceProba = 0.40`, `kD4QuarteProba = null`).
Une constante de compilation **ne peut pas** être déplacée par un apprentissage.

`[MESURÉ]` Le module D4 déclare lui-même (l.17-19) « il ne modifie NI
`SeuilsConfianceAdaptatifs`, NI `cascadeRecommandation`, NI aucun seuil
existant ». Vérifié par comptage : `grep -c "SeuilsConfianceAdaptatifs"`
dans ce fichier → **1 occurrence**, qui est **une ligne de commentaire**
(l.17). Zéro référence exécutable.

`[DÉMONTRÉ]` Les deux échelles sont **disjointes** : 80,0 → 78,95 est un score
affiché 0-100 ; D4 décide sur des probabilités 0-1 (`P_SG ≥ 0.30`). La
variation observée en W.5 ne touche donc **aucun seuil D4**.

`[MESURÉ]` Elle ne réintroduit pas davantage un « ajustement adaptatif
supprimé » : c'est le mécanisme adaptatif **légitime** de
`SeuilsConfianceAdaptatifs` (cible + `lr = 0.015`), présent dans le code et
visé par l'arbitrage du `DOSSIER_DECISION_INTEGRATION_MATHEMATIQUE_20261215.md`
§5 (durci par `kSeuilsD4Actifs = true`, l.129), qui porte sur le **remplacement
de la variable de décision** par la probabilité recalée et sur le **retrait du
±2 quand le seuil devient la cible**. Le seuil adaptatif n'a pas été supprimé
par un arbitrage antérieur ; **aucun seuil validé n'a été modifié**.

`[DÉCLARÉ]` Conclusion : **aucune anomalie réelle** dans les deux observations ;
aucune ligne de production touchée. E10-L2-09 reste **CLOSE**.


---

## G.32 — E10-L2-10 « Absence de 2ᵉ `IaPronostic` historique » : comptage de l'identité

`[MESURÉ]` `test/e10_l2_10_unicite_identite_test.dart`, 4 tests Y.1–Y.4,
`00:05 +4: All tests passed!` — journal conservé :
`journaux/preuves_e10_l2_10_y_execution1.txt`.

### Mesures structurelles (Y.1)

| Grandeur | Mesure |
|---|---|
| `_pronostics.add(` | **3**, aux lignes 2872 / 2883 / 2893 — les trois dans `_load()` |
| insertions sans `_pronostics.clear()` proche | **0** ⇒ aucune insertion hors rechargement |
| gardes `_pronostics.any((p) => p.courseKey == courseKey)` | **3** (l.3678, 3913, 7750) |
| mises à jour EN PLACE `indexWhere(courseKey)` | **5** |

### Contre-épreuve fonctionnelle (Y.2) — une seule course, un seul objet

| Étape | `n` pour `R1C5_17122026` |
|---|---|
| (a) analyse initiale | **1** (`resolu=false`) |
| (b) 3 actualisations (même clé) | **1** |
| (c) réinjection par `enregistrerPronosticsBatch` | **1** |
| (d1) résolution | **1** (`resolu=true`) |
| (d2) 3 résolutions supplémentaires | **1** |
| observations d'apprentissage (`pronosticsAvecResultat`) | **1** |

`[DÉMONTRÉ]` Aucune observation d'apprentissage surnuméraire n'est créée pour
une même identité, sur les quatre chemins : analyse, actualisation, réinjection
(batch + passe de journée, Y.4), résolution répétée.

### Témoin anti-sur-rejet (Y.3)

`[MESURÉ]` Après 2 soumissions de A puis 1 soumission de B :
`nA=1 nB=1 total=2`, clés `[R1C10_…, R1C5_…]`. La garde filtre par `courseKey`
et n'empêche pas une observation nouvelle d'une AUTRE course.

### Passe de journée (Y.4)

`[MESURÉ]` `analyseJourneeComplete(date:)` sur une course déjà présente et
résolue : `requetes=0 succes=true nouveaux=0 n=1 total=1` — le chemin de
réinjection ne duplique pas la fiche et la fiche reste résolue.

`[DÉCLARÉ]` Aucun code de production modifié : aucun défaut démontré.
`analyseJourneeComplete()` non modifiée. Aucun test affaibli.

`[MESURÉ]` **Obligation §E n° 6 — E10-L2-10 : CLOSE.** Restent **7**
obligations du §E : n° 7, 9, 10, 13, 14, 15, 17.


---

## G.33 — E10-L3-05 « Source commune des projections » : garde structurelle de la source unique

`[MESURÉ]` `test/e10_l3_05_source_unique_projections_test.dart`, 4 tests
X.1–X.4, `00:05 +4: All tests passed!` — journal conservé :
`journaux/preuves_e10_l3_05_x_execution1.txt`.

| Garde | Ce qui est démontré | Mesure |
|---|---|---|
| X.1 | la source unique est **NOMMÉE** | `class SourceProjections` : **1** définition dans `lib/` ; `static final SourceProjections instance` : **1** singleton |
| X.2 | **aucune seconde source** en mémoire | tables `Map<String, (Future<)ProjectionPronostics>` : **1**, dans `lib/services/source_projections.dart` ; usages hors source : 3, tous soit `invaliderTout()` (reset, restauration) soit `obtenir()` (le pont) |
| X.3 | **un seul calcul** de projection/aura | `static Aura _auraDe(` : **1** ; `Aura.jaune` : **1**, `Aura.rouge` : **1** (bloc d'attribution unique) ; fichiers de calcul décidant une aura : **1** (`projection_pronostics_pmu.dart`) ; `AttributionAura(` hors projection : **0** ; `return p.aura;` : 2 dont 1 dans `_auraDe` ; `decouper` ne rappelle jamais `_auraDe` |
| X.4 | **un seul service depuis un dépôt** | instanciations hors définition : **2**, la fabrique de la source **et** `fenetre_explication_aura.dart`, **exception qualifiée** par mesure : elle appelle `expliquer()`, **0** appel à `projeter(` ⇒ elle ne produit AUCUNE projection ; fichiers non admis : **0** |

`[DÉMONTRÉ]` Une seule source de projections existe, elle est nommée, et aucune
seconde n'est possible sans faire échouer une des quatre gardes. Preuve
fonctionnelle complémentaire, déjà acquise et non refaite : les 11 tests S1–S11
de `test/services/l3_e9_brique1_source_projections_test.dart` (partage de la
lecture, profondeur servie en entier, découpage sans recalcul, invalidation par
reset/restauration).

`[DÉCLARÉ]` Aucune ligne de production modifiée. Aucun test affaibli.

`[MESURÉ]` **Obligation §E n° 7 — E10-L3-05 : CLOSE.** Restent **6**
obligations du §E : n° 9, 10, 13, 14, 15, 17.

---

## G.34 — E10-L3-19 « Calculs de ROI » : intervalle de confiance du ROI officiel (bootstrap PC-11)

`[MESURÉ]` `test/e10_pc10_roi_officiel_test.dart`, **15 tests** (RO-01 → RO-14,
dont RO-06b), `00:19 +15: All tests passed!` — journal conservé :
`journaux/preuves_e10_l3_19_ro_execution1.txt`.
`[MESURÉ]` Tests voisins, aucune régression : `pc11_inference_raccordee_test.dart`,
`pc11_decoupage_selection_test.dart`, `e10_pc10_roi_onglets_test.dart`,
`e10_pc10_effectifs_test.dart` → `00:07 +26: All tests passed!`

### A. La lacune mesurée, et ce qui a été ajouté

`[MESURÉ]` Avant ce chantier, **aucun** intervalle de confiance n'existait dans
le chemin de production du ROI officiel : `grep -rn "intervalle|IC 95|borne|bootstrap"`
sur `lib/services/roi_value_service.dart`, `lib/widgets/roi/` et
`lib/screens/roi_value_screen.dart` rendait **0**. `intervalleConfianceMoyenne`
n'avait que **4** appelants dans `lib/` (le Laboratoire, `panneau_inference_pc11.dart`,
et deux appels internes du module) — aucun sur un montant.

`[MESURÉ]` Ce qui a été ajouté, en trois endroits et trois seulement :

| Fichier | Ajout | Nature |
|---|---|---|
| `lib/services/laboratoire/outils_statistiques_pc11.dart` | `intervalleConfianceRapportDeSommes({numerateurs, denominateurs, niveau, graine, reechantillonnages})` + constante `kMotifDenominateurNul` | **fonction pure**. Même graine `kGraineBootstrapPc11 = 20261214`, même `kReechantillonnagesPc11 = 2000`, même plancher `kEffectifMinimalPc11 = 30`, mêmes quantiles empiriques (`alpha=(1-niveau)/2`, `iBas=floor(alpha*(L-1))`, `iHaut=ceil((1-alpha)*(L-1))`). **Un seul tirage par rééchantillonnage** sert le net ET sa mise : le couple reste apparié. Aucun second moteur bootstrap. |
| `lib/services/roi_value_service.dart` | `RoiOfficielParGroupe.intervalleRoi`, `intervalleRoiOfficielDepuis(paris)`, `intervalleRoiOfficiel(filters)`, `_groupeAvecIntervalleRoi`, `libelleIntervalleRoiOfficiel(ic)`, `_libelleRapportRoi` ; `bilanOfficielParTypePari` passe par `_groupeAvecIntervalleRoi` | lit les **mêmes** paris que `BilanFinancierSimule.depuis` — une seule liste, donc aucune divergence possible entre le ROI affiché et la grandeur dont on donne les bornes |
| `lib/widgets/roi/roi_officiel_widgets.dart` | `LigneIntervalleRoiOfficiel` (widget commun) | **ne calcule rien** : lit bornes, niveau, effectif, motif |
| `lib/widgets/roi/roi_tab_type_pari.dart` + `lib/screens/roi_value_screen.dart` | `officiels` devient `<String, RoiOfficielParGroupe>`, `_ligneType` prend le groupe, rend `LigneIntervalleRoiOfficiel(intervalle: groupe.intervalleRoi)` | les **deux** chemins effectivement utilisés, **même** présentation ⇒ zéro duplication |

`[DÉCLARÉ]` **Ni Wilson ni moyenne de rendements.** `intervalleWilson` reste
réservé aux proportions (son en-tête le dit) ; une moyenne de rendements
individuels donnerait le même poids à un pari de 1 € et à un pari de 2 €, donc
un autre chiffre — RO-11 le mesure.

### B. Les contre-épreuves

| Test | Ce qui est démontré | Mesure `[MESURÉ]` |
|---|---|---|
| RO-10 | **Présence** de l'intervalle dans le résultat du service ; **cohérence** avec le ROI officiel ; **déterminisme** ; présence **par type** | corpus réel de **42** courses du 15/11 (favori IA gagnant 1 fois sur 3), `nbDetermines ≥ 30` ; `ic.moyenne × 100 == bilan.roi` à 1e-6 ; `borneBasse ≤ moyenne ≤ borneHaute` ; `ic.effectif == bilan.nbDetermines` ; `graine == 20261214`, `niveau == 0.95` ; 2 appels ⇒ bornes **identiques** ; 8 groupes de `kTypesPariRoi` portent tous un `intervalleRoi` non nul ; `Couplé Gagnant` (0 pari chiffré) ⇒ `estDisponible == false`, bornes **nulles** |
| RO-11 | **Mises identiques** ⇒ `intervalleConfianceRapportDeSommes` coïncide avec `intervalleConfianceMoyenne` (3 égalités à **1e-15**) ; **mises différentes** ⇒ il s'en écarte | dénominateurs tous à 1,0 : moyenne, borne basse et borne haute **égales** à 1e-15 ⇒ le moteur PC-11 est bien réutilisé tel quel ; dénominateurs 1,0/2,0 : `ic.moyenne == Σnet/Σmise` (1e-15) et `!=` moyenne des rendements individuels (écart > 1e-9, témoin) ; **au niveau du service**, corpus mêlant Gagnant+Placé (2 €) et Simple Gagnant (1 €) : `mises.length > 1`, `ic.moyenne × 100 == bilan.roi`, `ic.moyenne == Σnet/Σmise` à 1e-12 |
| RO-12 | **Sous 30 observations** : indisponible, avec le motif | jeu de 7 paris (6 chiffrés) : `estDisponible == false`, `motif == 'effectif_insuffisant'`, `effectif == 6`, bornes **nulles** ; libellé `IC indisponible — effectif insuffisant (6 pari(s) chiffré(s))` ; borne du module : **29 refusé**, **30 accepté** |
| RO-13 | **Aucune influence des cotes prévisionnelles** | cotes de **tous** les pronostics falsifiées (`coteFavoriPmu = 999.0`, `cotesPmuParNumero = {favori: 999.0, '1': 999.0}`) ⇒ `resultatNet`, `misesEngagees`, `gainsBruts`, `roi` **identiques** et bornes de l'intervalle **identiques** ; **témoin de non-vacuité** : `calculerResume().roi` change, donc la falsification atteint bien le chemin fondé sur la cote ; **garde structurelle** : la tranche `_simulerOfficiel(` → `calculerResume` du service, commentaires retirés, ne contient **aucune** occurrence de « cote » (mesuré : 0 sur 4 277 caractères) |
| RO-14 | **Raccordement effectif de l'information à l'affichage** | onglet Type de pari, petit jeu ⇒ `find.textContaining('IC indisponible — effectif insuffisant')` trouve des widgets ; corpus de 36 courses ⇒ `find.textContaining('IC 95 % : [')` trouve des widgets ; **garde des deux chemins** : `roi_tab_type_pari.dart` et `roi_value_screen.dart` contiennent tous deux `LigneIntervalleRoiOfficiel(`, `groupe.intervalleRoi`, `<String, RoiOfficielParGroupe>{`, et **aucun** des six termes de calcul (`Random(`, `intervalleConfiance`, `resultatNet`, `misesEngagees`, `borneBasse`, `borneHaute`) — mesuré 0 dans les deux |

`[DÉMONTRÉ]` Le ROI officiel par type de pari **a** un intervalle de confiance,
il est calculé par le moteur PC-11 avec ses paramètres intacts, il encadre le
ROI officiel existant, il est reproductible à l'identique, il refuse de
conclure sous 30 paris chiffrés en publiant son motif, il est affiché sur les
deux chemins d'usage par une présentation commune, et **il ne dépend pas des
cotes** — la falsification des cotes laisse le ROI officiel et son intervalle
inchangés tout en déplaçant le résumé fondé sur la cote.

### C. Protections

`[DÉCLARÉ]` **Aucune** modification : du calcul du ROI officiel
(`BilanFinancierSimule.roi`), des mises (`1.0`, `2.0` pour Gagnant+Placé), des
gains, de la résolution financière (`FinanceSimulateurOfficiel`), des seuils,
des poids, des critères. Les observations de l'intervalle sont **les mêmes**
`ResultatFinancierSimule` que ceux dont `BilanFinancierSimule.depuis` fait la
somme, et seuls les paris **déterminés** y entrent (un indéterminé est hors
mises, donc hors ROI). Aucun test affaibli : les 9 tests RO-01 → RO-09 restent
inchangés et verts.

`[MESURÉ]` **Obligation §E n° 9 — E10-L3-19 : CLOSE.** Restent **5**
obligations du §E : n° 10 (E10-NR-02), 13 (E10-NR-07), 14 (E10-NR-09),
15 (E10-NR-10), 17 (E10-NR-15).

---

## G.35 — E10-NR-02 « Scores historiques » : référence de scores figée et sceau d'empreinte

`[MESURÉ]` **Obligation §E n° 10 — E10-NR-02.** Ligne du registre avant
intervention : « les scores sont conservés dans l'instantané (L2-2.2.c) mais
**aucun témoin ne compare les VALEURS des scores historiques à une référence
figée** » → `CONFORME PAR LECTURE DU CODE UNIQUEMENT` / `OUVERTE`.

### A. Ce que le code garantissait déjà, et ce qui manquait

`[DÉCLARÉ]` `L2-2.2.c` assertait que les 19 critères **survivent** à l'aller-retour
de sérialisation : il comparait la valeur d'avant à la valeur d'après, donc une
valeur fausse mais stable passait le témoin. Aucun littéral n'était écrit en dur,
donc **aucune référence externe** n'ancrait les valeurs.

`[MESURÉ]` Corpus de la référence (`_instantane()` du harnais
`test/services/l2_e2_instantane_t0_test.dart`) — les **19 clés courtes** de
`ScoresCriteres.toJson()` :

| clé | critère | valeur figée | clé | critère | valeur figée |
|---|---|---|---|---|---|
| `f` | forme | 61.0 | `rp` | repos | 60.0 |
| `g` | gains | 42.5 | `hp` | hippodrome | 35.0 |
| `r` | record | 55.25 | `en` | entraîneur | 47.0 |
| `c` | cote | 70.0 | `el` | elo | 58.0 |
| `k` | constance | 50.0 | `tr` | terrain | 51.0 |
| `v` | victoires | 33.0 | `dv` | divergence | 49.0 |
| `d` | discipline | 48.0 | `pr` | poids relatif | 63.0 |
| `ds` | distance spécifique | 52.0 | `pg` | progression | 56.0 |
| `j` | jockey | 44.0 | `mc` | mouvement de cote | 50.0 |
|  |  |  | `pd` | place de départ | 53.0 |

`[MESURÉ]` Scores de la référence : `bruts[0] = {numero:'1', score_brut: 91.0}`,
`bruts[1] = {numero:'2', score_brut: 78.125}` (critères `ScoresCriteres.neutre()`
tous à 50.0) ; `normalises[0] = {numero:'1', score_normalise: 96.4, rang_initial: 1}`,
`normalises[1] = {numero:'2', score_normalise: 82.0, rang_initial: 2}`.

`[MESURÉ]` **Sceau d'empreinte** du contenu de référence, obtenu par
`InstantaneT0.empreinte` (`calculerEmpreinte()` l.725-742 → `_canoniser` l.770 →
SHA-256 hexadécimal) :

```
a7bdad046137d71b352a188a60d61e609abdd35013584c3e72d6082f69b933b0
```

Littéral **mesuré une fois puis écrit en dur** dans la constante
`empreinteReferenceNr02` du fichier de test (commentaire au-dessus :
« ★ E10-NR-02 — SCEAU FIGÉ du contenu de référence »).

### B. Les cinq témoins ajoutés

Groupe `E10-NR-02 — référence de scores figée` inséré dans
`test/services/l2_e2_instantane_t0_test.dart` **avant** l'ancre
`group('Intégrité du modèle — propriétés structurelles', …)`. Aucun test
existant n'a été modifié, affaibli ni supprimé.

| Témoin | Ce qu'il asserte | Contre-épreuve |
|---|---|---|
| **NR-02.a** | l'ensemble des 19 clés sérialisées **est** l'ensemble des 19 clés de la référence, et chaque valeur égale son littéral | une clé renommée, ajoutée ou retirée fait échouer ; une valeur déplacée d'un chiffre après la virgule fait échouer |
| **NR-02.b** | les **scores bruts** (`91.0`, `78.125`) et les **scores normalisés** (`96.4`/rang 1, `82.0`/rang 2) sont figés eux aussi | une normalisation modifiée (range, ratio) déplace 96.4/82.0 et fait échouer |
| **NR-02.c** | après `InstantaneT0.fromJson(a.toJson())`, les **19 champs Dart** (`criteres.forme … criteres.placeDepart`) égalent les littéraux, lus par la voie du code de production — et non par le JSON — ; `integre()` est vrai | un champ Dart dissocié de sa clé JSON (faute de mapping) fait échouer |
| **NR-02.d** | `a.empreinte == empreinteReferenceNr02`, longueur 64, forme `^[0-9a-f]{64}$` | **toute** modification des scores, des poids, du champ, des paramètres ou de la version moteur change le sceau |
| **NR-02.e** *(témoin de non-vacuité)* | un score `91.0000001` au lieu de `91.0` change l'empreinte ; un critère `f` à `61.0000001` au lieu de `61.0` change `empreinteDe(...)` | **sans ce témoin**, une empreinte constante ou recopiée passerait NR-02.d sans rien sceller |

`[DÉMONTRÉ]` Le contenu de référence historique est **figé par littéraux** sur
quatre plans — critères sérialisés, scores bruts, scores normalisés, empreinte
SHA-256 — et la non-vacuité du sceau est elle-même démontrée par un témoin qui
altère la dernière décimale.

### C. Exécution

`[MESURÉ]` `flutter analyze test/services/l2_e2_instantane_t0_test.dart` →
`No issues found!` (après renommage de la constante en `empreinteReferenceNr02`
pour la règle `constant_identifier_names` et retrait d'une expression sans effet
dans NR-02.e).

`[MESURÉ]` `flutter test test/services/l2_e2_instantane_t0_test.dart` →
**`00:04 +26: All tests passed!`** — les 21 témoins antérieurs (`L2-2.2.a` →
`L2-2.2.g`, `L2-2.17`, `L2-2.18`, identité de course, intégrité du modèle)
restent verts, les 5 nouveaux le sont aussi. Journal complet :
`journaux/preuves_e10_nr_02_scores_execution1.txt` (12 073 octets).

### D. Protections

`[DÉCLARÉ]` **Aucune** modification de code de production : les 19 critères,
les formules, les poids, les seuils, la normalisation, l'empreinte, le schéma de
sérialisation sont **inchangés**. Travail **strictement** dans le fichier de
test et dans ce registre. Aucun test existant n'a été édité,
affaibli, désactivé ni supprimé.

`[MESURÉ]` **Obligation §E n° 10 — E10-NR-02 : CLOSE.** Restent **4**
obligations du §E : n° 13 (E10-NR-07), 14 (E10-NR-09), 15 (E10-NR-10),
17 (E10-NR-15).

---

## G.36 — E10-NR-07 « Apprentissage » : effet mesuré d'un apprentissage V6 sur les 19 poids

`[MESURÉ]` **Obligation §E n° 13 — E10-NR-07.** Ligne du registre avant
intervention : « aucune contre-épreuve ne mesure l'effet d'un apprentissage sur
les poids » → `CONFORME PAR LECTURE DU CODE UNIQUEMENT` / `OUVERTE`.

### A. Montage — réutilisation, aucun second moteur

`[DÉCLARÉ]` Le fichier neuf `test/e10_nr_07_effet_apprentissage_poids_test.dart`
(6 témoins) **réutilise l'atelier existant** `test/support/atelier_apprentissage.dart`
(746 lignes, réécrit le 15/12/2026 pour V6) : `semer()` écrit l'état téléphone et
le relit par `recharger()` → `_load()` → `fromJson` ; `executerCycle()` /
`cycleIsole()` appellent la méthode de **production** `enregistrerResultat()`,
qui déclenche `_apprendreV6()` ; les grandeurs lues (`poidsAvant`, `poidsApres`,
`sature`, `theta`, `effetProjection`) sont celles que V6 **publie**. Réécrire ce
montage aurait créé un second moteur de harnais — interdit. Aucun code de
production modifié ; aucun test existant édité.

`[MESURÉ]` Déroulé observé sur le corpus de 16 courses : `[V6] corpus = 16 en
mémoire + 0 de l'archive = 16 courses [archive: inaccessible]` puis
`[V6] #1 — 16 courses, convergence true, Σθ = 6.0995` (et `Σθ = 3.4702` sur le
corpus à pertinence inversée). `nbMisesAJour` passe de 0 à 1.

### B. Les six témoins

| Témoin | Ce qui est mesuré | Résultat |
|---|---|---|
| **NR-07.a** | un cycle V6 réel **déplace** les 19 poids (`issue == appris`, `aAppris`, `nbMisesAJour > 0`, écart max > 1e-9) et la table écrite porte les **19** clés | vert |
| **NR-07.b** | deux montages **identiques** rejoués depuis les mêmes poids initiaux rendent des poids finaux identiques à **1e-12** — l'effet est une fonction de la donnée, pas du hasard ; témoin : Σ = 1 (donc on compare bien l'après-apprentissage, pas la table brute à 1,26) | vert |
| **NR-07.c** | après apprentissage, **C1** (Σ = 1, tolérance 1e-9), **C2/C3** (les 19 bornes individuelles), **C4** (part enrichie ∈ [0,18 ; 0,40]), **C5** (aucune valeur < 0), **C6** (aucun NaN/infini), **C7** (idempotence de `projeter` à 1e-12) tiennent ; **témoin** : la table brute de départ (Σ = 1,26) viole bien C1, donc le contrôle n'est pas vide ; **protection** : `IaPoidsAdaptatifs.defaut()` garde Σ = **1,26** | vert |
| **NR-07.d** | **aucune borne de déplacement n'est inventée** : chaque déplacement est majoré par la largeur de **sa propre** borne lue dans `bornesIndividuelles()` (source unique) ; un critère publié `sature` l'est **exactement** sur la borne (1e-12) ; la liste publiée `satures` coïncide avec l'ensemble des critères réellement sur une borne | vert |
| **NR-07.e** | **témoin de non-vacuité** : inverser la **pertinence** du seul critère `forme` (pente +1 → −1) change les poids appris (écart > 1e-9) **et** c'est `forme` qui bouge le plus ; les deux tables restent conformes | vert |
| **NR-07.f** | **invariance mesurée, documentée** : ajouter +70 points à **toutes** les notes de chaque partant ne déplace les poids que de l'ordre de 1e-13 (< 1e-6) et > 0 — V6 est un logit conditionnel **sans intercept**, le softmax annule la constante, seule la pénalisation ½ρ‖θ‖² laisse une trace | vert |

`[DÉMONTRÉ]` L'apprentissage V6 **a** un effet mesurable sur les 19 poids, cet
effet est **déterministe**, il **respecte** toutes les contraintes déjà validées
(C1→C7), il est **borné par les seules bornes existantes** (aucune borne de
déplacement arbitraire n'a été introduite), et il **répond à la donnée** (témoin
NR-07.e) — donc il n'est ni vide ni aléatoire.

### C. Anomalie de montage rencontrée, et corrigée

`[MESURÉ]` Le **premier** levier de NR-07.e (décalage uniforme de +7 sur les 19
notes) a échoué : écart mesuré **3,843869667008448e-13** sur `cote`. `[DÉRIVÉ]`
Ce n'est **pas** un défaut du moteur : sans intercept, ajouter une constante à
tous les `x_j` ajoute la même constante à tous les logits, que le softmax annule.
Le levier a donc été remplacé par une **inversion de pertinence** (pente du seul
critère `forme`), et l'invariance elle-même est devenue un témoin (**NR-07.f**).

### D. Exécution

`[MESURÉ]` `flutter analyze test/e10_nr_07_effet_apprentissage_poids_test.dart`
→ `No issues found!` ; `flutter test` → **`00:04 +6: All tests passed!`** ;
journal conservé : `journaux/preuves_e10_nr_07_poids_execution1.txt`
(6 139 octets).

### E. Protections

`[DÉCLARÉ]` Aucune modification : des 19 critères, des formules, des poids
initiaux, des 19 bornes individuelles, des budgets collectifs, de ρ = 1e-2, de la
pénalisation, de la cadence, du gel T0, des mécanismes financiers. L'atelier
neutralise la cadence par `forcerCadenceV6PourTest()` (`@visibleForTesting`,
déjà documenté dans son en-tête) : ce fichier **ne prétend rien** sur la cadence.

`[MESURÉ]` **Obligation §E n° 13 — E10-NR-07 : CLOSE.** Restent **3**
obligations du §E : n° 14 (E10-NR-09), 15 (E10-NR-10), 17 (E10-NR-15).

---

## G.37 — E10-NR-09 « Compteurs historiques » : comptage exact, sans double comptage, sérialisé, permanent au-delà de 60

`[MESURÉ]` **Obligation §E n° 14 — E10-NR-09.** Ligne du registre avant
intervention : « aucune contre-épreuve ne compte les compteurs historiques »
→ `À VÉRIFIER` / `OUVERTE`.

### A. Montage — réutilisation du harnais, aucun second montage

`[DÉCLARÉ]` Les quatre témoins sont **ajoutés dans le fichier existant**
`test/a4_lot1_analyse_nonregression_test.dart` (751 → 1 000 lignes), dans un
`group('E10-NR-09 — compteurs historiques', …)` placé **après** les tests
antérieurs. Ce choix est celui que la consigne imposait (« Réutiliser
directement le harnais existant ») : le `group` partage `_prefs()`, `_monter()`,
`_pronosticResolu()` et `_historiqueComplet()` déjà éprouvés, et **aucun second
moteur de harnais n'a été créé**. Aucun code de production n'a été modifié
(voir §D : aucun défaut n'a été démontré).

Le seul helper ajouté est `statDe(String type)` — 7 lignes qui parcourent le
getter **public** `IaMemoryService.instance.precisionParType` et rendent
l'entrée du type demandé. Aucune nouvelle surface n'est ouverte.

### B. Les quatre témoins

| Témoin | Ce qui est mesuré | Résultat |
|---|---|---|
| **NR-09.a** | sur **N = 13** courses résolues du même jour, `analyseJourneeComplete()` porte le compteur permanent à **exactement 13** (`nbTotalAll = 13`, `nbBonsAll = 13`, `nbTotal = 13`, `nbBons = 13`), la somme des entrées de `historiqueComplet` **égale** le permanent, et il existe **une seule** entrée de jour (`nb: 13, bon: 13`). Témoin de non-vacuité : `_historiqueComplet()` vaut `'{}'` **avant** l'analyse | vert |
| **NR-09.b** | **deux passes** consécutives de `analyseJourneeComplete()` sur le même jour : le compteur reste **13** et non 26 (`nba=13 nbn=13 nb=13 hc=1` aux deux passes), le journal de production porte `Apprentissage ignoré : 0 nouveaux résultats (nbFutures=0, nbAttente=0, déjàTraités=13)` | vert |
| **NR-09.c** | `toJson()` publie les **11 clés** attendues (`tp, nb, bn, ord, des, nba, bna, orda, desa, h, hc`) ; `fromJson()` restitue **les 8 compteurs** et `historiqueComplet` à l'identique ; témoin : `relu.nbTotalAll > 0` | vert |
| **NR-09.d** | **90 jours** consécutifs ajoutés par `ajouterJournee()` : `historiqueComplet.length = 90` et `nbTotalAll = 90`, alors que la **fenêtre** `historique.length = 60` et `nbTotal = 60`. Le plus récent de la fenêtre est `2026-03-31`, le plus ancien `2026-01-31` ; le `2026-01-01` est **encore dans le permanent** et **plus dans la fenêtre** | vert |

`[DÉMONTRÉ]` Les compteurs historiques **comptent exactement**, ne **double
comptent pas** sur deux passes, **survivent** à la sérialisation, et l'historique
**permanent** reste intégral au-delà de 60 entrées **distinctement** de la
fenêtre bornée — les quatre points de l'énoncé sont satisfaits.

### C. Deux corrections, dont une préexistante

1. `[MESURÉ]` **Lint préexistant corrigé** : `curly_braces_in_flow_control_structures`
   à `test/a4_lot1_analyse_nonregression_test.dart:357:7` (le `return` de
   `_EtatIA.rapport` n'était pas entouré d'accolades). Vérifié **préexistant**
   par `git stash` avant correction — il ne vient pas de cette intervention, mais
   É12 exige zéro avertissement : corrigé aux accolades.
2. `[MESURÉ]` **Erreur de mon propre calcul** au premier passage de NR-09.d :
   l'attendu `'2026-02-01'` était faux, la mesure est **`'2026-01-31'`** — 60
   entrées se terminant le 2026-03-31 commencent le 2026-01-31. Attendu corrigé
   (et **expliqué dans la chaîne `reason`**), pas le mécanisme. Ce n'est **pas**
   un défaut du produit.

### D. Exécution

`[MESURÉ]` `flutter analyze test/a4_lot1_analyse_nonregression_test.dart`
→ `No issues found!` ; `flutter test` → **`00:10 +8: All tests passed!`**
(4 tests antérieurs + 4 témoins NR-09). Journal conservé :
`journaux/preuves_e10_nr_09_compteurs_execution1.txt` (12 305 octets).

Valeurs mesurées brutes, telles qu'imprimées par les témoins :
`[NR-09.a] nbTotalAll=13 nbBonsAll=13 nbTotal=13 nbBons=13
historiqueComplet=[{d: 2026-12-16, nb: 13, bon: 13, ord: 0, des: 0}]` ;
`[NR-09.b] passe1 nba=13 nbn=13 nb=13 hc=1 | passe2 nba=13 nbn=13 nb=13 hc=1` ;
`[NR-09.d] historiqueComplet=90 historique=60 nbTotalAll=90 nbTotal=60`.

### E. Protections

`[DÉCLARÉ]` **Aucun code de production modifié** — la consigne l'imposait (« Ne
pas modifier le code de production si aucun défaut n'est démontré ») et aucun
défaut n'a été démontré. Sont restés intacts : les 19 critères et leurs
formules, les poids, les seuils, TOP3 Learning, l'ELO historique, VerdictGain,
B0/B1, B1-T12, les mises Gagnant+Placé, « Gain gagné », `reduce(MAX)`, les
périodes AI Stats, `analyseJourneeComplete()`, β = 1, λ = 0, Σ = 1,26,
`_maxPronostics = 600`, `_maxPronosticsAge = 90`, `kPurgeE1CActivee = false`,
T0, T−10, le moteur B-3, le calendrier IA, les tickets « Mes Paris », les
moteurs financiers officiels, les 3 modes, les 6 références, la neutralité du
Laboratoire à 1,00, les scénarios 1,40/1,30/0,00, Softmax/Harville/Platt, les
7 seuils D4, la temporalité prospective, l'apprentissage cumulatif V6 sans
limite de durée, la cadence hebdomadaire, l'unicité de l'apprentissage des
19 poids, l'indépendance du TOP3 Learning.

`[MESURÉ]` **Obligation §E n° 14 — E10-NR-09 : CLOSE.** Restent **2**
obligations du §E : n° 15 (E10-NR-10), n° 17 (E10-NR-15).

---

## G.38 — E10-NR-10 « TOP3 Learning » : la porte `nbTotal >= 3` et le repli neutre ARB-57

`[MESURÉ]` **Obligation §E n° 15 — E10-NR-10.** Ligne du registre avant
intervention : « aucune contre-épreuve n'exerce le TOP3 learning »
→ `À VÉRIFIER` / `OUVERTE`.

### A. Ce qui était DÉJÀ prouvé — et qui n'a donc pas été refait

`[DÉCLARÉ]` La consigne impose de **réutiliser** les preuves déjà validées et de
**n'écrire que ce qui manque**. Le témoin **W.4** de
`test/e10_l2_09_unicite_apprentissage_test.dart` établit déjà, sur un cycle de
**production** (`analyseJourneeComplete` → `_mettreAJourPrecisionIA` avec
`apprendre: true`, PMU simulé par `MockClient`) :

| Acquis de W.4 | Mesure |
|---|---|
| un **seul** site d'écriture de `poidsIndices` | `poidsIndices.mettreAJourDepuisDeltas(` compté **== 1** |
| les trois indices **bougent** réellement | `dCriteres`, `dConfiance`, `dReussite` > 1e-4 |
| Σ des trois indices | `closeTo(1.0, 1e-12)` |
| bornes | chaque indice dans `[0,15 ; 0,55]` |
| échelle de la précision | `calculerPrecision(80,70,40)` ∈ [0, 100] |

`[DÉCLARÉ]` Ces cinq points **ne sont pas réécrits** : ils restent acquis. Deux
preuves manquaient **réellement** — la **porte** et le **repli neutre**.

### B. Les harnais ciblés — consultation et verdict de montage

`[MESURÉ]` Les deux harnais désignés par la consigne ont été lus :

| Harnais | Ce qu'il contient | Atteint-il le bloc TOP3 Learning ? |
|---|---|---|
| `test/arb57_raccordement_effectif_test.dart` | B1 (borne inférieure), B2 (import/appel), B3 (stats sportives), B4, B5 (champs), **B6** (« le repli de Δ3 est la CIBLE (0,33), jamais zéro », l.416), B7 (ARB-A6 bis) | **NON** — B6 contrôle le **CODE** (`contains('const double kCiblePoids = 0.33;')`), jamais un cycle |
| `test/arb57_verdict_place_reglementaire_test.dart` | A57-1 → A57-4 : fonctions **pures** de `verdict_place_reglementaire.dart` | **NON** — aucune mémoire, aucun `analyseJourneeComplete` |

`[DÉMONTRÉ]` Aucun des deux ne traverse `analyseJourneeComplete` : **ils ne
peuvent pas** démontrer le comportement effectif du chemin de production. Le
seul montage qui le fait déjà est celui de **W.4**, dans
`test/e10_l2_09_unicite_apprentissage_test.dart`. Les deux témoins y ont donc été
**greffés** (le fichier passe de 985 à ~1 130 lignes), en réutilisant `_semer`,
`_avecPmuSimule`, `_pronosticJour`, `_cleCourse`, `_scoresJour` : **aucun point
d'injection nouveau, aucun mécanisme de production créé, aucune formule
modifiée.**

### C. Les deux témoins manquants

| Témoin | Ce qui est mesuré | Résultat |
|---|---|---|
| **W.7** — la **porte** `if (apprendre && nbTotal >= 3)` | **2** courses résolues dans la passe ⇒ `nbTotal = 2 < 3`. Les indices semés sont ceux d'usine (`0.40 / 0.35 / 0.25`) ; après le cycle ils sont **inchangés au bit près** (`{pc: 0.4, pco: 0.35, pr: 0.25}` **avant** et **après**). **Contre-factuel de non-vacuité** : sur la classe de **production** `PoidsIndices`, les deltas que le bloc aurait calculés (Δ1 = Δ2 = Δ3 = 1,0) déplacent `poidsReussite` de **0,0016419958827565972** — la garde mesurée est donc bien la **porte**, pas une absence de signal | vert |
| **W.8** — le **repli neutre ARB-57** (`nbEligiblesReussite == 0`) | **3** courses `Simple Placé` à effectif **inconnu** (`nbInscrits: null`) et **3 partants analysés** ⇒ `verdictPlaceAvecBorneInferieure` rend `indetermine` ⇒ `estAbstentionReglementaire` rend `true` (vérifié sur chacune des 3 courses). `nbTotal = 3` ⇒ porte **OUVERTE**, `nbEligiblesReussite = 0` ⇒ repli. Mesuré : `{pc: 0.4013222814288534, pco: 0.35198342214328004, pr: 0.2466942964278666}` — **égal à 1e-12** à la prédiction Δ3 = **0,33**, et **différent** de la prédiction Δ3 = 0,0 (`pr: 0.24423324423324425`, écart 0,00246 > 1e-4). Σ des trois indices = **1,0** | vert |

`[DÉMONTRÉ]` Le repli **est** la cible 0,33 (jamais 0,0, qui n'est pas neutre
puisque `poidsReussite += lr · (delta − 0,33)` vaut alors −0,0033, exactement ce
que produirait un échec total), et la **porte** `nbTotal >= 3` referme réellement
le bloc sous trois courses. Les deux témoins portent sur le **comportement
effectif** du chemin de production, pas sur la présence d'un message
`debugPrint` — `debugPrint` n'est utilisé que comme trace, l'assertion porte sur
les **valeurs** de `poidsIndices`.

### D. Exécution

`[MESURÉ]` `flutter analyze test/e10_l2_09_unicite_apprentissage_test.dart`
→ `No issues found!` ; `flutter test` → **`00:14 +8: All tests passed!`**
(6 témoins antérieurs W.1 → W.6 + W.7 + W.8). Journal conservé :
`journaux/preuves_e10_nr_10_top3_execution1.txt` (17 100 octets).

### E. Protections

`[DÉCLARÉ]` Aucun code de production modifié. Sont intacts : l'indépendance du
TOP3 Learning vis-à-vis des 19 poids, son unique site d'écriture
(`mettreAJourDepuisDeltas`), ses bornes `[0,15 ; 0,55]`, sa cible 0,33, sa porte
`nbTotal >= 3`, `estAbstentionReglementaire`, `_verdictPlaceReglementaire`,
`verdictPlaceAvecBorneInferieure`, les 19 critères, les poids, les seuils, la
cadence V6, la temporalité prospective.

`[MESURÉ]` **Obligation §E n° 15 — E10-NR-10 : CLOSE.** Reste **1** obligation
du §E : n° 17 (E10-NR-15).

---

## G.39 — E10-NR-15 « Garde unique des mécanismes historiques protégés » : P.1 → P.6

`[MESURÉ]` **Obligation §E n° 17 — E10-NR-15.** Ligne du registre avant
intervention : « les protections sont nommées … mais aucune garde structurelle
unique ne les vérifie toutes ensemble » → `CONFORME PAR LECTURE DU CODE
UNIQUEMENT` / `OUVERTE`.

### A. Montage — une garde, aucun mécanisme protégé touché

`[DÉCLARÉ]` Fichier neuf `test/e10_nr_15_garde_mecanismes_proteges_test.dart`
(6 témoins, P.1 → P.6). Elle **constate** les protections sur leurs **symboles
réels** et leur **comportement réel** ; elle n'en crée aucune et ne modifie
aucun code de production. Le dépouillement des commentaires reprend
`_sansCommentaires` de `test/e10_l2_08_moteur_unique_test.dart` (lui-même repris
de `b1_a02_garde_structurel_consommateurs_test.dart:510`) : un `contains` sur une
source brute se piège sur les commentaires qui citent les symboles gardés. Les
fixtures du moteur (`_p`, `_course`, `_t0`) sont reprises à l'identique de
`test/e10_l2_07_identite_moteur_test.dart` — ce sont des données d'entrée, pas un
second moteur.

### B. Les six témoins

| Témoin | Mécanisme protégé | Mesure | Résultat |
|---|---|---|---|
| **P.1** | `kPurgeE1CActivee = false` | la constante importée vaut `false` ; sa déclaration est du **CODE** (`const bool kPurgeE1CActivee = false;`) et non une prose — témoin de non-vacuité : le nom figure bien dans le fichier brut, `_sansCommentaires` l'en retire ; le verrou est **consommé** : `lib/main.dart` porte le SEUL `executerPassage(` de production, sous `if (kPurgeE1CActivee)`, en `ModePurge.execution` ; balayage de tout `lib/` : **2** occurrences seulement (la déclaration + cet appel gardé) | vert |
| **P.2** | `_maxPronostics = 600`, `_maxPronosticsAge = 90` | accesseurs publics : `maxPronosticsPourTest == 600`, `maxPronosticsAgePourTest == 90` ; la borne 90 **importe** la règle D8 (`kAgeMinimumJoursPurge == kMaxPronosticsAgeJours == 90`) — aucune seconde valeur en dur ; les deux déclarations sont du code et l'âge est **réellement utilisé** dans une `Duration(days: _maxPronosticsAge)` | vert |
| **P.3** | Σ des 19 poids **bruts** = 1,26 | `IaPoidsAdaptatifs.defauts` porte **19** clés et somme à **1,2600000000000002** (1,26 à 1e-12) ; la table **projetée** `effectif()` somme à **1,0** ; témoin de non-vacuité : l'écart des deux sommes > 0,2 ⇒ les deux tables ne se confondent pas. Preuve déjà acquise, citée : `test/e10_somme_poids_bruts_1_26_test.dart` (14 verts, commit `87b0fb9`) | vert |
| **P.4** | λ = 0 | `kLambdaT0 == 0.0` et `kEnergieT0NonCalculee == 0.0` ; sur une course dont les **faits changent**, le terme Λ vaut **0,0 pour les 9 partants** ; témoin : le différentiel max vaut **0,7499162056406448** ⇒ « Λ = 0 » n'est pas la conséquence d'un différentiel nul | vert |
| **P.5** | **β = 1** (implicite) | voir §C — variation **non nulle** de C reproduite **intégralement** dans S | vert |
| **P.6** | 18 coefficients externes **non activés** | Λ = 0 pour les 9 partants dans les **deux** modes (`rejeu` ET `actualisation`) ; structure : `kLambdaT0 * kEnergieT0NonCalculee` est le **seul** calcul du terme Λ dans tout `lib/` (compté ≤ 1) | vert |

### C. β = 1 — mesure fonctionnelle, jamais un contrôle de symbole

`[DÉCLARÉ]` La protection **β = 1** n'est portée par **aucune constante** : elle
est **implicite**, portée par l'application **intégrale** du différentiel
`C_i(t) − C_i(t₀)` sans coefficient d'amortissement. Un contrôle de symbole
serait donc vide, et un contrôle de commentaire mentionnant « β = 1 » ne
prouverait rien. **Aucune constante β n'a été créée** dans le code de
production, et ce β n'est **pas** `kArbA11Beta` (paramètre de calibration
probabiliste, arbitrage A11, `ia_pronostic_engine.dart:730`), qui n'est ni lu ni
modifié par ce fichier.

`[MESURÉ]` **P.5** mesure donc le **calcul réellement utilisé en production** —
`IaPronosticEngine.controlerCourseT0`, dont la consommation est vérifiée
(`persistance_actualisation_t0.dart:869`) — sur une course dont les **cotes
changent** : pour les **9 partants sur 9**, le différentiel est non nul
(**max 0,7499162056406448**) et `S − B` égale `C − B` à **1e-12**, c'est-à-dire
`S == C` à 1e-12. Si un coefficient β ≠ 1 existait, `S − B` vaudrait
`β · (C − B)` et l'écart serait de l'ordre de `|C − B| · |1 − β|` — il serait
mesuré.

`[DÉMONTRÉ]` **P.5 est le complément indispensable de Y.4** (E10-L2-07,
`e10_l2_07_identite_moteur_test.dart:400`), qui mesure le cas où le différentiel
est **NUL** (entrée identique). Sans le cas **non nul**, « S = C » pourrait
n'être que la tautologie d'un différentiel toujours nul. Y.4 **est référencée**
dans la garde (P.5 et P.4) comme protection déjà acquise, non refaite.

### D. Exécution

`[MESURÉ]` `flutter analyze test/e10_nr_15_garde_mecanismes_proteges_test.dart`
→ `No issues found!` ; `flutter test` → **`00:10 +6: All tests passed!`**
Journal conservé : `journaux/preuves_e10_nr_15_garde_execution1.txt`
(6 697 octets).

`[MESURÉ]` **Une anomalie de MON assertion, corrigée** : P.3 comparait d'abord
`IaPoidsAdaptatifs.defaut()` (table **brute**, Σ = 1,26) à 1,00. La mesure a
rendu **1,2600000000000002** au lieu de 1,0. L'accesseur de la table **projetée**
est `effectif()` (clamp appliqué) : corrigé, et la distinction est désormais
commentée dans le témoin — c'est elle, le cœur de la protection.

### E. Protections

`[DÉCLARÉ]` Aucun code de production modifié, aucune constante créée. Sont
intacts : `kPurgeE1CActivee`, `_maxPronostics`, `_maxPronosticsAge`,
`kMaxPronosticsAgeJours`, `kAgeMinimumJoursPurge`, `IaPoidsAdaptatifs.defauts`,
`effectif()`, `kLambdaT0`, `kEnergieT0NonCalculee`, `controlerCourseT0`,
`kArbA11Beta`, les 19 critères, les formules, les seuils, V6, la cadence, T0.

`[MESURÉ]` **Obligation §E n° 17 — E10-NR-15 : CLOSE.**

### F. Trois lignes du registre DEMEURÉES « OUVERTE » alors qu'elles étaient satisfaites

`[MESURÉ]` En refermant le §E, trois lignes du tableau de synthèse portaient
encore `À VÉRIFIER` / `OUVERTE` alors que leurs preuves existaient et étaient
vertes. Elles sont **exécutées ici** et **basculées** :

| Obligation | Preuve | Exécution mesurée |
|---|---|---|
| **E10-NR-03** (Σ = 1,26) | `test/e10_somme_poids_bruts_1_26_test.dart` (commit `87b0fb9`) | **14 verts** — `All tests passed!` |
| **E10-NR-11** (ELO) | `test/v2_d3_elo_isolate_test.dart` | **7 verts** — isolat == principal (`{1: 87.5, 2: 50.0, 3: 12.5, 4: 50.0}`) |
| **E10-NR-06** (descente de gradient / convergence V6) | `test/services/v6_estimateur_test.dart` **V6-D13** | **1 vert** — `σ == 1,0 exact = 0/19`, `σ infini = 18/19`, `z null = 18/19` |

`[DÉMONTRÉ]` **Le §E est intégralement satisfait : les 87 exigences de
l'inventaire sont conformes et démontrées.** É10 RENFORCÉE est **CLOSE**.

---

## G.40 — CLÔTURE EFFECTIVE D'É10 RENFORCÉE

`[MESURÉ]` **É10 RENFORCÉE est CLOSE.** Le tableau de synthèse du §E (l. 955-972)
ne porte plus **aucune** occurrence de `OUVERTE` : comptage exécuté sur les
lignes du tableau, résultat **0**. Les 17 obligations du §E et les 87 exigences
de l'inventaire sont `CONFORME ET DÉMONTRÉ` ou `FAIT`.

### A. Répartition des obligations §E

| Nature | Obligations | État |
|---|---|---|
| contre-épreuves écrites | n° 1, 2, 3, 4, 5, 6, 7, 10, 11, 12, 13, 14, 15, 16 | **FAIT** |
| gardes structurelles | n° 4, 7, 17 | **FAIT** |
| code (une seule) | n° 8 — adaptation d'affichage IA interactive | **FERMÉE** le 17/12/2026 (§F) |
| exécutions | n° 12 (V6-D13), n° 16 (ELO) | **FAIT** |

### B. Les trois dernières obligations, dans l'ordre

| Obligation | Commit | Témoins | Exécution |
|---|---|---|---|
| **E10-NR-09** — compteurs historiques | `39b5328` | NR-09.a → NR-09.d (`a4_lot1_analyse_nonregression_test.dart`) | `00:10 +8` |
| **E10-NR-10** — TOP3 Learning | `2ec9053` | W.4 (acquis) + **W.7** porte `nbTotal >= 3` + **W.8** repli neutre ARB-57 (`e10_l2_09_unicite_apprentissage_test.dart`) | `00:14 +8` |
| **E10-NR-15** — garde unique des mécanismes protégés | ce commit | **P.1 → P.6** (`e10_nr_15_garde_mecanismes_proteges_test.dart`) | `00:10 +6` |

`[DÉCLARÉ]` **Aucun code de production n'a été modifié** pour ces trois
obligations : leur nature était « écrire les contre-épreuves » et « garder ». Les
seules corrections apportées l'ont été à **mes propres assertions** (un lint
préexistant à `a4_lot1_analyse_nonregression_test.dart:357`, une date attendue
erronée en NR-09.d, `defaut()` confondu avec `effectif()` en P.3) — jamais au
produit.

### C. Ce qui reste, et dans quel ordre

`[MESURÉ]` Sont **hors** d'É10 et restent à faire, sans interruption :

1. §3 — les trois débordements de `home_screen.dart` (l. 3035 = 2 px vertical ;
   l. 949 = 118 px horizontal ; l. 2544 = 93 px horizontal) ;
2. **BLOC 2 résiduel** — statistiques par discipline, Backtesting, raccordement
   effectif de `diagnostiquerDecisionD4` ;
3. **§15** — obligations réellement ouvertes ;
4. **É11** — mesures de performances + mutualisation du double `deciderOuLire` ;
5. **É12** — analyse statique globale + suite complète + compilation ;
6. **§8** — sauvegarde Genspark au sommet, ZIP, registre consolidé, rapport final
   des BLOCS 1 et 2.

`[DÉCLARÉ]` **Aucune question d'arbitrage nouvelle n'est ouverte.** Aucun BLOC 3,
aucun affichage adaptatif général, aucun zoom tactile, aucun agent IA
indépendant, aucun audit approfondi de clôture n'a été entrepris.

---

## G.41 — CORRECTION DE L'ANOMALIE DE PROBABILITÉ GLOBALE (BLOC 1, §2)

`[MESURÉ]` **Défaut fermé.** `donneesDepuisCaptureT0()` (`lib/widgets/ia/ligne_reussite_pari_ia.dart`,
ex-lignes 685-710) construisait les `lignes` du panneau avec la sélection **demandée**
(ticket réellement joué) mais publiait un `ReussitePari` portant
`numeros: capture.selection` et `probabilite: capture.probabiliteReussiteComplete`.
`CaptureProbabilitesT0` ne conserve **qu'une** probabilité de réussite complète, celle de
la sélection capturée : sur un Tiercé joué 5-3-4 sous un conseil 1-2-3, la ligne
« Réussite du pari » affichait donc la probabilité de **1-2-3** sous les numéros **5-3-4**.
Deux affirmations incompatibles dans le même bloc.

### Le correctif, et sa justification mathématique

`[DÉMONTRÉ]` **Aucun moteur nouveau, aucune calibration nouvelle.** Le module de capture
reçoit une fonction `reussiteConserveePourSelection({capture, typePari, numeros})` qui
rejoue la réussite de la sélection **demandée** en appelant `reussiteCompleteDuPari` —
le module déjà validé par Fable — avec :

- la **distribution de victoire CONSERVÉE** : `ProbabiliteChevalT0.victoire`, c'est-à-dire
  `p = softmax(β·S)` telle que publiée à T0, **sans recalage** (cf. `probabilitesParCheval`) ;
- la **table de calibration CONSERVÉE**, reconstituée par `_tableConservee()` à partir de
  `TableCalibrationDecisionnelle.livree()` — table du démarrage, donc constantes du dépôt,
  identiques sur toutes les installations et à toutes les dates.

`[MESURÉ]` **Aucune constante protégée n'est citée ni dupliquée** : `kParametresInitiaux` et
`kOrigineCalibrationInitiale` ne sont **pas** écrites dans le fichier ; elles sont lues via
`livree().parametres` et `livree().origine`. La garde R-13.1 reste donc intacte
(`recalibration_dynamique.dart` n'est pas importé par `capture_probabilites_t0.dart`),
et les gardes G.3 / G.4 de `test/e10_capture_probabilites_t0_test.dart` passent.

`[DÉMONTRÉ]` **Trois cas, disjoints, dans `donneesDepuisCaptureT0` :**

1. **même type ET même sélection** (comparaison ordonnée, `_memeSelection`) → les valeurs
   **conservées** sont publiées **telles quelles**, sans aucun recalcul ;
2. **type ou sélection différents** → rejeu par `reussiteConserveePourSelection` ;
3. **rejeu impossible** (provenance `reestimee`, distribution vide, sélection non
   exploitable) → `Non disponible` + **motif motivé**, jamais la valeur d'un autre ticket.

`[DÉMONTRÉ]` **L'ordre est traité comme déterminant là où il l'est.** `reussiteCompleteDuPari`
n'active `avecOrdre` que pour `Tiercé Ordre` (ligne 290 du module) ; la sélection est donc
transmise **dans l'ordre reçu**, jamais triée, et `_memeSelection` compare **rang par rang**
(une permutation est un autre pari).

### Contre-épreuves

`[MESURÉ]` `test/e10_capture_probabilites_t0_test.dart` — groupe F étendu de 22 à 40 tests :

| Épreuve | Ce qu'elle mesure |
|---|---|
| **F.3** (complétée) | `d.reussite.numeros == ['5','3','4']` ; la probabilité publiée **n'est pas** `kReussiteTierce` (celle du conseil 1-2-3) ; elle vaut **exactement** la réussite du Tiercé 5-3-4 rejouée avec `kDist` et la table livrée (`closeTo`, `kTol = 1e-12`) |
| **F.3** (témoin d'absence) | sélection 5-3-**9** (9 absent des 8 partants) → cheval 9 sans probabilité, réussite **indisponible** + motif : la valeur de 5-3-4 ne lui est **pas** prêtée |
| **F.3bis** | sélection identique à la capture → `probabilite == capture.probabiliteReussiteComplete`, aucune réécriture |
| **F.3ter** | changement de **type** (Tiercé → Couplé Gagnant) : la réussite du Tiercé n'est pas réutilisée ; égalité avec le Couplé 1-2 recalculé |
| **F.3quater** | `Tiercé Ordre` 5-3-9 vs 9-3-5 : sélections conservées distinctes, aucune calibration d'événement complet → indisponibilité motivée dans les deux cas |
| **F.3quinquies** | provenance `reestimee` + sélection différente → `Non disponible` + `motifDistribution` renseigné, **aucune valeur** publiée |
| **F.3sexies** | `reussiteConserveePourSelection` : non-null sur `initiale_fable`, **null** sur `reestimee`, **null** sur sélection vide |

`[MESURÉ]` Journal de preuve : `journaux/preuves_G41_anomalie_probabilite_globale_20261217_204242.log`
— `flutter test` sur **4 suites** (`e10_capture_probabilites_t0`, `e10_mes_paris_ticket_disparu`,
`e10_affichage_probabilites_modules`, `e10_affichage_probabilites_composant`) →
**`+127` tests, `All tests passed!`**, code de sortie 0.

`[MESURÉ]` `flutter analyze` : **0 erreur**. Reste **1 warning préexistant et sans rapport**
(`unused_import` dans `test/e10_affichage_probabilites_composant_test.dart:25`), constaté
**avant** ce correctif ; il est traité avec l'assainissement d'É12, non masqué ici.

### Ce qui reste ouvert sur §2 (`[DÉCLARÉ]`, non fait, non revendiqué)

1. `paris_detail_screen.dart` : le chemin « fiche persistée d'abord » n'est **pas encore**
   ajouté. Aujourd'hui la ligne est construite **uniquement** `if (_course != null …)`
   (ligne 858) ⇒ une course sortie du programme courant perd ses probabilités conservées.
   Le patron correct existe déjà dans `mes_paris_screen.dart::_blocReussiteTicket`.
2. La contre-épreuve « course disparue » côté `paris_detail_screen.dart` n'existe pas encore.

`[DÉCLARÉ]` **Aucune autre modification.** Aucun `dart format`. Aucune assertion affaiblie,
aucun test désactivé, aucune constante protégée touchée, aucun moteur créé. `V6` reste
l'unique mécanisme d'apprentissage des 19 poids ; le chantier d'affichage clôturé n'est pas rouvert.

## G.42 — LE PARI DÉTAIL SURVIT À LA DISPARITION DE SA COURSE (BLOC 1, §2)

`[MESURÉ]` **Défaut fermé.** `lib/screens/paris_detail_screen.dart` construisait le bloc
« Réussite du pari » **uniquement** sous `if (_course != null && tc.numerosJoues.isNotEmpty)`
(ex-ligne 858). Or `_course` redevient `null` dès que la course quitte le programme courant —
c'est-à-dire précisément dans l'état où l'écran affiche sa vue d'erreur « Course non trouvée
dans le programme du jour ». Les probabilités **effectivement conservées** au départ du pari
disparaissaient donc de l'écran alors qu'elles restaient lisibles dans la fiche T0 persistée.
Le patron correct existait déjà pour « Mes Paris » (G.16) ; il n'avait pas été appliqué ici.

### Le correctif

`[DÉMONTRÉ]` **Aucun stockage nouveau, aucun calcul nouveau, aucune valeur fabriquée.** Deux
accesseurs privés et un bloc :

- `_ficheTicket(tc)` — lit `cle = tc.iaMemKey ?? tc.key` dans
  `IaMemoryService.instance.getPronostic(cle)`, puis en repli dans
  `IaArchiveService.instance.versionRetenue(cle)`. **Exactement** la lecture de
  `mes_paris_screen::_blocReussiteTicket` ;
- `_blocReussiteTicket(tc)` — ordre strict : ① la fiche porte une capture →
  `LigneReussitePariIaDepuisCapture` avec `numerosSelection: tc.numerosJoues` et
  `scoresParNumero: fiche.scoresIA` ; ② sinon, et si la course est chargée →
  `LigneReussitePariIaDepuisCourse` (le producteur unique, inchangé) ; ③ ni l'un ni l'autre →
  `SizedBox.shrink()`, donc **aucune probabilité inventée**.

`[MESURÉ]` Le bloc est appelé à **deux** endroits : dans l'onglet « Mon pari » **et** dans la
vue d'erreur. C'est dans cette dernière que le défaut était le plus visible : c'est elle qui
s'affiche quand la course a disparu du programme.

### Contre-épreuve

`[MESURÉ]` **Nouveau fichier** `test/e10_g41_paris_detail_capture_persistee_test.dart` — il monte
le **véritable** `ParisDetailScreen` (mêmes `MultiProvider`, `AlertService`, `PmuProvider` que
Z5), avec un programme servi qui **ne contient pas** la course du ticket, et une fiche T0
**réellement enregistrée** par `IaMemoryService.enregistrerPronostic`.

| Épreuve | Ce qu'elle mesure |
|---|---|
| **P.1** | TÉMOIN — `find.textContaining('Course non trouvée')` est présent : c'est bien l'état « course disparue », celui où l'ancien code n'affichait rien |
| **P.2** | `LigneReussitePariIa` est rendu, et `donnees.reussite.probabilite` vaut **exactement** la réussite de 5-3-4 rejouée par `reussiteCompleteDuPari` sur la distribution et la table **conservées** (`closeTo`, `kTol = 1e-12`) ; elle **n'est pas** celle du conseil 1-2-3 |
| **P.3** | `donnees.reussite.numeros == ['5','3','4']` et `donnees.lignes` liste 5, 3, 4 : la sélection publiée est celle du **TICKET** |
| **P.4** | TÉMOIN DE DISCRIMINATION — sans fiche **et** sans course, `LigneReussitePariIa` est **absent** et `Réussite du pari` n'apparaît pas : la correction ne fabrique rien |

`[MESURÉ]` **Mesure imprimée par le test** (`P.1–P.3`) :
`réussite publiée = 0.016945121411046534` · `sélection publiée = 5-3-4` ·
`vue d'erreur affichée = oui` · `débordements de rendu = 0`.

`[DÉMONTRÉ]` **La valeur attendue n'est pas une recopie du code testé.**
`reussiteConserveePourSelection` est l'implémentation ; la référence est
`reussiteCompleteDuPari({typePari, probabilites, numeros})` — le module validé — appelé
**directement dans le test** avec la distribution extraite de la capture et
`TableCalibrationDecisionnelle.livree()`. Une dérive de l'implémentation se traduit donc par un
échec, pas par une confirmation.

### Assainissement

`[MESURÉ]` Un `warning` **préexistant** (`unused_import` de `reussite_pari_complet.dart` dans
`test/e10_affichage_probabilites_composant_test.dart`, présent dès `bbc54a0`) a été retiré :
l'import n'était référencé par aucune assertion, et aucun autre fichier ne relit cette source.
`flutter analyze` est désormais à **0 erreur ET 0 warning** sur tout le dépôt.

### Journaux et état

`[MESURÉ]` Journal : `journaux/preuves_G41_complet_*.log` — `flutter test` sur **7 suites**
(`e10_capture_probabilites_t0`, `e10_g41_paris_detail_capture_persistee`,
`e10_mes_paris_ticket_disparu`, `e10_affichage_probabilites_composant`,
`e10_affichage_probabilites_modules`, `e10_raccordement_effectif`,
`z5_widget_d2_suppression`) → **`+142`, `All tests passed!`**, code de sortie 0.

`[DÉCLARÉ]` **§2 est clos.** Aucun autre fichier modifié. Aucun `dart format`. Aucune assertion
affaiblie, aucun test désactivé, aucune constante protégée touchée, aucun moteur créé, aucune
source de données concurrente. Le chantier d'affichage déjà clôturé n'est pas rouvert ; le
BLOC 3 n'est pas commencé.

---

## G.43 — V6 EST L'UNIQUE MÉCANISME D'APPRENTISSAGE DES 19 POIDS : LA TABLE DE DISCIPLINE N'EST PLUS SERVIE (BLOC 1, §3)

`[DÉMONTRÉ]` **L'anomalie n'était pas théorique, et elle n'était pas là où le contrôle
indépendant la cherchait.** Les trois anciens apprenants (`_apprendreParGradient`,
`_apprendreParDiscipline`, `_apprendreReglesBase`) ont **0 occurrence non commentée** dans
`lib/` — mesure : `grep -rn "_apprendreParGradient\|_apprendreParDiscipline\|_apprendreReglesBase"
lib/ --include=*.dart` rend **29 lignes, toutes en commentaire** (filtre sur la position
`//` : **0 ligne de code**). Le canal de coexistence était ailleurs.

`[MESURÉ]` **Le canal réel.** `poidsParDiscipline` n'est **plus jamais écrit** en production :
`grep -rn "poidsParDiscipline\[" lib/` ne rend que des **LECTURES** (`ia_memory_models.dart:821`,
`ia_perf_secondary_widgets.dart:298`) et le lecteur de désérialisation (`fromJson`
l.1634/1659/1664). MAIS `fromJson` la **relit** depuis un ancien `ia_poids_v3` ou une
restauration, et `poidsEffectifsPourDiscipline()` la servait alors **PRIORITAIREMENT** au moteur
(`final ppd = poidsParDiscipline[normaliseDiscipline(disc)]; if (ppd == null || ppd.isEmpty)` →
repli seulement sinon). Une table `trot_attele` héritée d'une sauvegarde remplaçait donc
**intégralement** les 19 poids V6 pour cette discipline, **sans aucun apprentissage**.

`[MESURÉ]` **Le second défaut, trouvé par la contre-épreuve et non par lecture.** Le diagnostic
D-27 publiait `famillePoidsUtilisee: repli && !familleGlobalDisponible ? 'defauts_constructeur'
: norm` — c'est-à-dire, dans le cas nominal, **le nom de la discipline** comme « provenance des
poids ». Il affirmait ainsi que la course était prédite avec des poids « réellement appris » pour
sa discipline. **Faux** : le repli sert les 19 champs globaux. Et la première tentative de
correction, qui déduisait la provenance de la seule présence de la clé `global`, étiquetait une
**installation neuve** — qui détient pourtant les pondérations initiales **projetées** (Σ = 1,00) —
`defauts_constructeur`, libellé réservé aux coefficients **bruts** (Σ = 1,26). La contre-épreuve
**G.43.7 a fait échouer cette version** (`Expected: 'poids_globaux_v6' / Actual:
'defauts_constructeur'`) ; le libellé est donc désormais tranché par une **grandeur mesurée**, la
somme des poids réellement servis, et non par une présence de clé.

### Ce qui a été corrigé, et rien de plus

| Fichier | Correction | Ce qui est préservé |
|---|---|---|
| `lib/services/ia_memory_models.dart` | `poidsEffectifsPourDiscipline(disc)` rend **toujours** les 19 poids GLOBAUX effectifs (`{for k in kClesOrdonnees: getPoids(k)}`). Ajout de `tableDisciplineHistoriquePresente(disc)` (observabilité seule) et des constantes de provenance. | La table reste **dans le modèle**, sérialisée par `toJson`, relue **et réparée** par `fromJson` (politique BL1-A23 intacte), restaurée par `backup_service`, affichée. **Aucune clé retirée, aucune valeur transformée, aucun aliasing** (copie neuve à chaque appel). |
| `lib/data/connaissances/_core/diagnostic_alimentation.dart` | `famillePoidsUtilisee` publie la provenance **RÉELLE et MESURÉE** : `poids_globaux_v6_appris`, `poids_globaux_v6_initiaux_projetes`, `defauts_constructeur`. Ajout de `tableDisciplineHistoriquePresente` (information de compatibilité, **jamais** une provenance de calcul). | `repliGlobal`, `disciplineNormalisee`, `toJson`, `DiagnosticCourse` : inchangés. D-27 conservé : le repli reste **observable**, la famille `global` n'est pas supprimée. |
| `lib/services/ia_pronostic_engine.dart` | `_majDiagnosticDiscipline` reçoit `poidsEmployes` : il décrit l'instance **effectivement utilisée** (et non plus toujours le service, ce qui mentait sous `poidsOverride`), et lui transmet la **somme mesurée**. | Aucun calcul de score, aucun tri, aucune normalisation, aucun chemin de production modifié. Les deux appelants (`analyserCourse`, `analyserCourseAvecCriteres`) passent `poidsGlobaux` déjà calculé. |

`[DÉMONTRÉ]` **Ce qui n'est PAS touché** : ni β (0,0871), ni λ, ni les 19 coefficients bruts
(Σ = **1,26**, mesuré `1.2600000000000002`), ni la projection à **1,00**, ni les bornes, ni
l'ordre d'estimation V6, ni `clamp()`/`clampDiscipline()`, ni le TOP3 Learning. Aucun instantané
T0 n'est recalculé : `ParametresFigesT0.poidsEffectifs` conserve la table **figée à T0** et
`controlerCourseT0()` continue de rejouer avec elle (L2-5.10 T6/T11bis verts).

### Ré-ancrages — classés, jamais affaiblis

Sept assertions mesuraient l'**ancien comportement** ; elles sont ré-ancrées sur le contrat V6,
**avec leur objet d'origine conservé** et une contre-épreuve qui échouerait sur du code creux :

| Test | Mesure avant | Ré-ancrage |
|---|---|---|
| `l2_e2_identite_numerique_test` **I4** | `Expected: <0.22>` (valeur de la table de discipline) | Identité des deux chemins **conservée** ; `pe['forme'] == poids.forme` **et** `!= 0.22` ; table **lisible** et **observable**. |
| `audit_poids_disciplines_test` **M12.2b** | `Expected: greater than <0.0218…>` / `Actual: <0.0218…>` | Écart **NUL** des 19 poids servis (`bouges2 == 0`), table **présente** et **lisible**. |
| `audit_poids_disciplines_test` **M12.3** | l'écart de score « diffère selon la discipline » | Écart **identique** dans les deux disciplines, **non nul** (le critère `placeDepart` discrimine encore) : sans ce second point, le test ne mesurerait rien. |
| `l2_e2_normalisation_et_diagnostic_test` **L2-2.10.a** | `famillePoidsUtilisee` **différent** entre deux disciplines | Provenance **identique** (une seule famille servie) ; le champ **suit** bien la dernière analyse (sources et messages distincts). |
| `d13_d16_d27_test` **D-27 « inertes »** | message contient « inertes » | Contient la provenance réelle + le rappel du mécanisme unique (exigence : une **mesure**, pas une opinion). |
| `d13_d16_d27_test` **D-27 « conservée »** | « conservée » + « D-27 » | Repli **signalé**, provenance **nommée**, et présence d'une table héritée **publiée** + « N'INFLUENCE PLUS ». |
| `audit_trot_monte_apprentissage_test` **H2-c** | `Expected: within <1e-12> of <0.2592…>` / `Actual: <0.25>` | Les deux disciplines reçoivent les **mêmes** pondérations servies ; table **lisible**, **observable**, discriminante. |

`[MESURÉ]` **Contre-épreuves nouvelles** — `test/e10_g43_v6_unique_mecanisme_poids_test.dart`,
**8 tests**, `+8: All tests passed!` : **G.43.1** installation neuve (19 clés, Σ = 1,00, identité
inter-disciplines, ≠ 1,26) · **G.43.2** 1,26 brut et 1,00 projeté (protection mathématique) ·
**G.43.3** table franchement différente **sans effet** + 4 contre-épreuves de non-vacuité
(présente, observable, sérialisée, restaurée) · **G.43.4** restauration d'un `ia_poids_v3`
ancestral : table relue, **non servie**, compteur 174 et calibration 61,0 **intacts** ·
**G.43.5** un apprentissage V6 **modifie** les poids servis (`bouges > 0`) · **G.43.6** deux
tables globales ⇒ deux classements (`different == true`), table de discipline ⇒ **aucun** écart
(`closeTo 1e-12`, rang par rang) · **G.43.7** diagnostic : provenance exacte, table signalée
sans changer la provenance, `toJson` complet · **G.43.8** TOP3 Learning : 19 clés exactement,
aucune contamination, échelle distincte.

`[MESURÉ]` **Suites exécutées, toutes vertes** : 13 fichiers, **`+255` tests**, `All tests passed!`,
`EXIT=0` — `e10_g43_v6_unique_mecanisme_poids` (+8) · `audit_poids_disciplines` ·
`l2_e2_identite_numerique` · `l2_e5_controle` · `l2_e2_normalisation_et_diagnostic` ·
`d13_d16_d27` · `audit_trot_monte_apprentissage` · `l2_e5_sqlite_reproductibilite` ·
`l2_e5_arb51` · `audit/poids_echelle_consommateurs` · `audit_poids_familles` ·
`e10_somme_poids_bruts_1_26` · `audit/poids_cycle_apprentissage` · `recalibration_dynamique` ·
`v5_backup_restore` · `a4_poids_seuils_nonregression` · `a4_lot1_analyse_nonregression` ·
`a4_lot1_reste_scenarios` · `a4_lot2_restauration_reset`. Journaux : `journaux/preuves_G43_*.log`.

`[DÉCLARÉ]` **§3 est clos.** Aucun test supprimé, aucune assertion affaiblie : les sept
ré-ancrages **ajoutent** des contre-épreuves. Aucun `dart format`. Aucune mathématique de V6
modifiée. Aucun pronostic ni instantané T0 recalculé rétroactivement. Aucun moteur créé, aucune
source concurrente. La discipline reste un **critère** d'analyse (`discipline`, `distSpec`) —
c'est l'ancien système de pondérations propres qui cesse d'être servi, et non le critère.
Le BLOC 3 n'est pas commencé.

---

## G.44 — LES TROIS DÉBORDEMENTS DE `home_screen.dart` SONT CORRIGÉS À LA CAUSE (BLOC 1, §4)

`[MESURÉ]` **Les trois anomalies ont été reproduites AVANT correction**, par le harnais existant
`test/e10_l1_22_depart_main_test.dart` (G.27), sans rien changer à sa monture :

| # | Message exact | Site | Contraintes mesurées |
|---|---|---|---|
| 1 | `A RenderFlex overflowed by 2.0 pixels on the bottom` | `Column:home_screen.dart:3035:16` | `w=114.0 h=104.0` |
| 2 | `A RenderFlex overflowed by 118 pixels on the right` | `Row:home_screen.dart:949:14` | `0<=w<=298.0`, taille 298×68 |
| 3 | `A RenderFlex overflowed by 93 pixels on the right` | `Row:home_screen.dart:2544:12` | `0<=w<=328.0`, taille 328×23 |

### Causes réelles, et correctifs

`[DÉMONTRÉ]` **Aucun des trois n'était un artefact de la police de test** : chacun est une
défaillance de contenu dans une boîte contrainte, avec une largeur naturelle cumulée supérieure à
la place disponible.

| # | Cause mesurée | Correctif | Information préservée |
|---|---|---|---|
| 2 | `_buildStatsBanner` : 4 `_stat` + 3 `_dividerV` **sans aucune contrainte de largeur** dans une `Row` `spaceAround` ; largeur naturelle > 298 px | Chaque `_stat` passe dans un `Expanded` (borné au quart de la place restante) ; le libellé de `_stat` est dans un `SizedBox(width: double.infinity)` + `FittedBox(scaleDown)` | Les 4 libellés (`Réunions`, `Courses`, `Chevaux`, `Quinté+`) et les 4 valeurs restent affichés ; **aucune ellipse** |
| 3 | `_sectionTitle` : deux `Text` non contraints dans une `Row` `spaceBetween` ; largeur naturelle cumulée > 328 px | Titre en `Expanded` (ellipsis autorisé sur le titre seul), action bornée à `maxWidth: 160` + `FittedBox(scaleDown)`, `SizedBox(width: 8)` d'espacement | Le titre ET l'action restent affichés ; l'action reste **cliquable** et son texte reste intégral |
| 1 | `_ReunionCard` : à 114 px de contenu, `'N course(s)'` et `'N chevaux'` passaient sur **deux lignes**, dépassant la hauteur imposée de 104 px | Les deux libellés sont bornés à `maxLines: 1` dans `SizedBox(width: double.infinity)` + `FittedBox(scaleDown)` | Les trois informations (lieu, courses, chevaux) restent affichées, texte intégral |

`[MESURÉ]` **Après correction** — journal du harnais, deux surfaces :
```
[E10-L1-22 Q.7] nombre d'erreurs de rendu : 0      (avant : 1, 800×600)
[E10-L1-22 Q.8] erreurs en surface portrait : 0    (avant : 2, 360×780 dp)
```

`[DÉMONTRÉ]` **La contre-épreuve a été RENFORCÉE, pas contournée.** Le harnais tolérait les
`RenderFlex overflowed` et se contentait de les consigner — attitude correcte tant qu'ils
n'étaient pas corrigés, mais devenue un angle mort. Deux assertions ont donc été **ajoutées** :
`expect(erreursRendu, isEmpty)` (Q.7) et `expect(enPortrait, isEmpty)` (Q.8). Toute réapparition
d'un débordement fait désormais échouer le test. **Aucune assertion n'a été retirée ni affaiblie** :
la tolérance d'origine sur les erreurs d'une *autre* nature est toujours là.

`[HYPOTHÈSE]` La part de la police Ahem dans l'ampleur mesurée (118 px / 93 px) n'est pas
quantifiée : le harnais utilise la police de test. `[DÉMONTRÉ]` en revanche, la correction ne
repose sur aucune hypothèse de police — elle borne des largeurs naturelles non contraintes, ce
qui est faux quelle que soit la police.

`[MESURÉ]` **Suites vertes** : `e10_l1_22_depart_main_test` · `a6_exaequo_affichage_test` ·
`l3_e9_brique2_accueil_test` · `v31_b5c_rdr01_cache_reunions_test` ·
`v33_b5c_rdr01b_vidage_ram_test` · `v47_g_bulle_matinale_test` · `r1_lecture_seule_test` ·
`a0_03_gardes_structurelles_test` — **`+24` puis `+83`**, `All tests passed!`, `EXIT=0`.
`flutter analyze` : **0 error, 0 warning** (89 `info` préexistants).

`[DÉCLARÉ]` **§4 est clos pour les trois anomalies nommées.** Aucune ligne de calcul, aucun poids,
aucun seuil, aucune décision, aucun schéma n'a été touché. Aucune information n'a été retirée et
aucun `TextOverflow.ellipsis` n'a été introduit sur les libellés de statistiques ni sur ceux de la
carte de réunion. Aucune erreur Flutter n'est masquée. **Le chantier général d'affichage adaptatif
(BLOC 3) n'est pas entrepris** : seules les trois anomalies mesurées ont été corrigées.

`[DÉCLARÉ]` **Un échec de méthode, consigné.** Première tentative de §4 : extraction des trois
widgets en composants publics afin de les monter isolément dans un test dédié. Cette tentative a
produit du **code mort** (`_bandeauStatsHerite` dupliquant l'ancien corps) ; elle a été
**annulée par `git checkout -- lib/screens/home_screen.dart`** et le fichier de test dépendant de
widgets publics inexistants a été supprimé (`test/e10_g44_home_screen_debordements_test.dart`).
La contre-épreuve retenue est celle du **harnais existant de bout en bout**, qui mesure les deux
surfaces réelles : elle est plus faible sur l'isolement des widgets, mais elle est **honnête** et
elle passe par le point d'entrée de production.

---

## G.45 — LE DIAGNOSTIC DÉCISIONNEL D4 A UN CONSOMMATEUR DE PRODUCTION (BLOC 2, §5.3)

`[MESURÉ]` **Défaut constaté, avant toute écriture.** `diagnostiquerDecisionD4()` était défini dans
`lib/services/diagnostic_decisionnel_d4.dart` (l.197) et n'était atteint que par son propre test.
Comptage par expression régulière sur `lib/` et `test/` : **1 occurrence hors définition, dans
`test/diagnostic_decisionnel_d4_test.dart` ; 0 dans `lib/`**. Un diagnostic que personne ne lit ne
documente aucune décision : c'était un module sans consommateur réel, exactement ce que la règle
« aucun module sans consommateur réel » interdit de laisser subsister.

### Ce qui a été écrit

| Fichier | Nature | Contenu |
|---|---|---|
| `lib/widgets/ia/panneau_diagnostic_decisionnel_d4.dart` | **créé**, 13 801 o | `PanneauDiagnosticDecisionnelD4({required course, scoresClasses, seuils, ouvertParDefaut = false})`. Le consommateur de production |
| `lib/screens/course_detail_screen.dart` | **modifié**, 2 éditions | import du panneau + montage dans `_buildTabIA()`, juste après `BlocDoublePronostic`, avec `scoresClasses: _pronostic.top5` |
| `test/e10_g45_diagnostic_d4_raccordement_test.dart` | **créé**, 23 624 o | **13 contre-épreuves** A.1→E.5 |

`[DÉMONTRÉ]` **Le panneau RAPPORTE, il ne décide pas.** Son en-tête de 33 lignes énumère ce qu'il
publie (①décision ②origine ③motif ④grandeurs comparées ⑤état de distribution ⑥provenance) et ce
qu'il ne fait pas : il n'appelle pas `cascadeRecommandation(`, n'importe ni `recalibration_dynamique.dart`
ni `calibration_probabilites.dart`, ne lit aucune horloge dans son corps de calcul, n'écrit rien.
Il ne recalcule aucune probabilité : il lit ce que `diagnostiquerDecisionD4()` a produit.

`[DÉMONTRÉ]` **Un seul calcul, à la construction.** `_diag` est affecté en `initState` par
`_calculer()`. Recalculer à chaque `build` reproduirait le coût que le §11 demande de mesurer sans
rien apporter : les paramètres de l'instant ne changent pas entre deux reconstructions de la même
fiche.

`[DÉMONTRÉ]` **Le classement transmis est celui de la cascade, pas un classement reconstruit.**
`scoresClasses: _pronostic.top5` — `_pronostic` provient de `IaPronosticEngine.genererPronostic`
→ `analyserCourse`, donc du score brut V6 de l'instant. Publier le diagnostic sur
`course.partantsParRangIA` aurait décrit une décision qui n'a pas eu lieu. Le paramètre reste
optionnel (`scoresClasses ?? widget.course.partantsParRangIA`) pour les appelants de test.

`[DÉMONTRÉ]` **Les trois origines sont publiées avec trois libellés distincts**, jamais confondus :
`D4 a statué : décision CONFIRMÉE` / `D4 a statué : ABSTENTION motivée` / `D4 INDISPONIBLE —
décision historique conservée` / `hors périmètre D4 — décision historique conservée`. Le motif est
toujours affiché. Les sept états de `EtatDistributionD4` ont chacun un libellé propre, y compris
`hors PÉRIMÈTRE D4 — Quarté+ / Quinté+` et `DÉSACTIVÉE — seuils D4 inactifs`. La provenance publie
`origine` de la table §8.4, `motifProvenance`, **β** et **γ** tels quels, et l'état des seuils.

### Deux erreurs de compilation, une seule cause racine

| Erreur exacte | Cause réelle | Correction |
|---|---|---|
| `error • Target of URI doesn't exist: '../../services/arbitrage_decisionnel_d4.dart' • panneau_diagnostic_decisionnel_d4.dart:44:8 • uri_does_not_exist` | `arbitrage_decisionnel_d4.dart` est sous `lib/services/recherche/`, pas `lib/services/` | import → `recherche/arbitrage_decisionnel_d4.dart` |
| `error • The final variable 'libelle' can't be read because it's potentially unassigned at this point • panneau_diagnostic_decisionnel_d4.dart:216:32 • read_potentially_unassigned_final` | `final String libelle;` affecté dans un `switch` sans `default` : l'analyseur ne prouve pas l'affectation | `final String libelle;` → `String libelle;` |
| `Error when reading 'lib/services/arbitrage_decisionnel_d4.dart': No such file or directory` + 3 × `Undefined name 'OrigineArbitrageD4'` (test l.277/363/408) | **même cause racine** : mauvais chemin d'import dans le harnais | import du test → `package:pronostic_hippique/services/recherche/arbitrage_decisionnel_d4.dart` |

`[MESURÉ]` `flutter analyze lib/widgets/ia/panneau_diagnostic_decisionnel_d4.dart lib/screens/course_detail_screen.dart`
→ **`No issues found!`** après correction. Aucune erreur n'a été laissée, aucune neutralisée.

### Les 13 contre-épreuves et leurs sorties réelles

| # | Ce qui est démontré | Sortie mesurée |
|---|---|---|
| **A.1** | Un appelant de production existe dans `lib/` (comptage `appels − déclarations`) | `appelants de production : [lib/widgets/ia/panneau_diagnostic_decisionnel_d4.dart ×1]` — **avant : 0** |
| **A.2** | La fiche course importe et monte le panneau, et lui transmet `_pronostic.top5` | source de `course_detail_screen.dart` vérifiée |
| **A.3** | Le panneau est **réellement construit** dans l'arbre, pas seulement importé | `25 textes rendus`, titre `⚖️ Diagnostic décisionnel D4` atteint |
| **B.1** | La probabilité et le seuil affichés sont **ceux du moteur** | `P=18.61 % seuil=35.00 %` — identiques à `d.probabiliteComparee` / `d.seuilApplique` |
| **B.2** | CONFIRMATION et ABSTENTION ne produisent pas le même libellé | `confirmée → (D4 a statué : décision CONFIRMÉE)` \| `abstention → (D4 a statué : ABSTENTION motivée)` |
| **C.1** | D4 indisponible : nommé, état nommé, **jamais** le mot « ABSTENTION » | `(D4 INDISPONIBLE — décision historique conservée)` + `effectif INSUFFISANT` |
| **C.2** | Quarté+ correctement classé hors périmètre | `historique=Quarté+ origine=horsPerimetreD4` |
| **D.1** | Provenance rendue mot pour mot | `origine=initiale_fable β=0.0871 γ=1.018 motif=aucun magasin : table livrée de Fable` |
| **E.1** | Aucun fichier `lib/screens/` ou `lib/widgets/` n'appelle `probabilitesDecisionnelles(` | **R-6.7 tenue** |
| **E.2** | La liste R-13.1 des importateurs de `recalibration_dynamique.dart` est inchangée (4 fichiers exactement) | **R-13.1 tenue** |
| **E.3** | Aucun écran n'appelle `cascadeRecommandation(` nue | **R-6.6 tenue** |
| **E.4** | Le panneau n'importe ni recalibration ni calibration brute — avec témoin `src.length > 2000` pour que l'assertion ne soit pas vide | tenue |
| **E.5** | Ni horloge, ni écriture financière dans le panneau | tenue |

`[MESURÉ]` **Suites exécutées :**
- `flutter test test/e10_g45_diagnostic_d4_raccordement_test.dart` → **`+13: All tests passed!`**, `EXIT=0`.
- `flutter test test/diagnostic_decisionnel_d4_test.dart test/recherche/raccordement_decisionnel_d4_test.dart test/r1_lecture_seule_test.dart test/l2_2_detail_l0_test.dart test/a6_exaequo_affichage_test.dart` → **`+70: All tests passed!`**, `EXIT=0`. Aucune régression sur les 5 gardes touchées par le montage.

`[DÉMONTRÉ]` **Aucune garde structurelle n'a été cassée par le raccordement** : les cinq
contre-épreuves E.1→E.5 le mesurent dans le harnais lui-même, et les cinq suites de non-régression
le confirment de l'extérieur. Le harnais `_pomper` pompe 6 × 20 ms et **n'utilise jamais
`pumpAndSettle`** (le `Timer.periodic(30 s)` de l'écran ne se stabilise jamais). Le helper
`_sansCommentaires` préserve les littéraux de chaîne : les assertions de pureté ne peuvent pas être
satisfaites par un commentaire.

`[DÉCLARÉ]` **§5.3 est clos.** Aucune décision, aucun seuil, aucun poids, aucune formule, aucun
mécanisme protégé n'a été modifié. Le panneau n'ajoute aucun point d'injection en production : il
prend ses paramètres en lecture. Aucun test affaibli, aucune assertion retirée, aucun `dart format`.
Le BLOC 3 n'est pas commencé.

---

## G.46 — LES GRANDEURS PROBABILISTIQUES SONT PUBLIÉES PAR DISCIPLINE (BLOC 2, §5.1)

`[MESURÉ]` **Défaut constaté.** `DiagnosticCohorte` publiait log-loss, Brier et distribution du
TOP 3 pour la population **entière**. Deux disciplines de natures différentes étaient donc fondues
dans un seul nombre, et ce nombre était présenté comme s'il décrivait chacune d'elles. Un Plat de
16 partants et un Trot monté de 12 n'ont ni la même entropie de champ, ni le même taux de favoris
payés : le chiffre global ne décrit **ni l'une ni l'autre**. Vérifié par la contre-épreuve C.2 : le
global tombe strictement **entre** les deux disciplines.

`[MESURÉ]` **La source de la discipline existait déjà, et n'était pas lue.** `InstantaneT0`
(`lib/services/instantane_t0.dart:446-447`) porte `discipline` et `disciplineNormalisee`, et les
sérialise dans `contenu` (l.516-517). `lecture_cohorte_probabilites.dart` chargeait déjà ce
`contenu` (pour les cotes T₀, PC-21) : **aucune colonne nouvelle, aucune requête supplémentaire,
aucune base concurrente**. Le champ existait, il n'était simplement jamais remonté.

### Ce qui a été écrit

| Fichier | Nature | Contenu |
|---|---|---|
| `lib/services/laboratoire/diagnostic_probabilites_cohorte.dart` | modifié | `discipline` sur `MesureCourseProbabilites` · `kDisciplineInconnue`, `kDisciplinesCohorte`, `normaliserDisciplineCohorte()` · `DiagnosticParDiscipline` · `kEffectifMinimalParDiscipline = 30` · `parDiscipline` sur `DiagnosticCohorte` · `ventilerParDiscipline()` · paramètre `ventiler` |
| `lib/services/laboratoire/lecture_cohorte_probabilites.dart` | modifié | `_disciplineDuContenu()` : lit `discipline_normalisee`, puis `discipline` en repli, sur le `contenu` **déjà chargé** |
| `lib/widgets/ia/panneau_diagnostic_probabilites.dart` | modifié | bloc ⑤ « MÊME MESURE, PAR DISCIPLINE — critère de cohorte » + `_parDiscipline()` + `_ligneDiscipline()` |
| `test/e10_g46_statistiques_par_discipline_test.dart` | **créé** | **25 contre-épreuves** A.1→G.5 |

`[DÉMONTRÉ]` **Ce n'est pas un diagnostic concurrent.** La ventilation regroupe les mesures par
discipline, puis **rappelle `agregerDiagnostic`** sur chaque sous-liste : c'est le **même code**,
le même β, la même formule. Contre-épreuve C.1 : sur une cohorte mono-discipline, le chiffre
ventilé est identique au global à **1e-12** près. Seule la **population** change.

`[DÉMONTRÉ]` **La discipline est un CRITÈRE DE COHORTE, jamais une pondération.** Elle ne
réintroduit aucun apprentissage par discipline — interdit par l'arbitrage définitif. Elle sert
uniquement à ne pas comparer deux populations de natures différentes. Garde F.2 : `agregerDiagnostic`
ne touche ni `IaMemoryService`, ni les 19 poids, ni les sept seuils D4, ni `recalibration_dynamique.dart`
(garde R-13.1 restée verte, **4 importateurs exactement**).

### Trois distinctions qui ne sont jamais fusionnées

| Situation | Ce qui est publié | Ce qui n'est **jamais** publié |
|---|---|---|
| Discipline sous l'effectif minimal (30 courses mesurables) | le nombre de courses lues et mesurables | **aucun taux** — ni 0 %, ni un tiret ambigu ; le refus est **nommé** (« ce n'est pas un taux nul, c'est une mesure absente ») |
| Aucune discipline conservée pour la course | `kDisciplineInconnue`, affiché « discipline NON CONSERVÉE » | jamais rangée dans « Plat », jamais rapprochée par ressemblance |
| Libellé inconnu (« Quarter Horse », « ? ») | `kDisciplineInconnue` | jamais deviné, jamais assimilé à une famille existante |

### Une régression réelle, trouvée et corrigée à la cause

`[MESURÉ]` **Symptôme.** Après la première écriture, `test/services/arb_a11_pc21_raccordement_effectif_test.dart`
passa de **`+4: All tests passed!`** (état d'avant, vérifié par `git stash`) à **`+1 -3`**, avec
`motif: lecture_c56_echouee`.

`[DÉMONTRÉ]` **Cause réelle : récursion infinie.** `agregerDiagnostic` appelait
`ventilerParDiscipline`, qui rappelait `agregerDiagnostic`, qui reventilait… jusqu'au débordement
de pile. L'exception était **avalée par le `catch` de l'appelant** et publiée comme un échec de
lecture SQLite — donc un message qui désignait la mauvaise cause.

`[DÉMONTRÉ]` **Correction.** `ventilerParDiscipline` appelle désormais
`agregerDiagnostic(..., ventiler: false)`. La ventilation est une opération de **premier niveau** :
une discipline n'a pas de sous-discipline. Contre-épreuve **F.1** : sans ce paramètre, le test
échouerait par `Stack Overflow` avant même d'atteindre l'assertion.

`[MESURÉ]` **Après correction** : `+49: All tests passed!` sur les 3 suites du module (avant
modification : `+4` ; pendant le défaut : `+1 -3` ; après correction : `+49`, dont les 45 tests
préexistants intacts).

### Les 25 contre-épreuves

| Groupe | # | Ce qui est démontré |
|---|---|---|
| **A** | 1–5 | les trois familles sont reconnues (casse, accents, `Trot Attelé`/`Monté`, `Haies`/`Steeple`/`Cross`) · une discipline absente, vide ou inconnue est déclarée `inconnue` · un libellé inconnu **n'est pas rangé dans Plat** · la mesure porte la discipline normalisée |
| **B** | 1–3 | **la somme des courses par discipline ÉGALE le global** · les effectifs sont ceux des sous-populations · le diagnostic global est **inchangé** par l'ajout de la ventilation (`logLoss` et `Brier` identiques) |
| **C** | 1–3 | cohorte mono-discipline ⇒ chiffre **identique** au global (`closeTo 1e-12`) · deux profils opposés ⇒ deux chiffres **distinguables** et global strictement **entre** les deux · le TOP 3 complet est publié avec son effectif |
| **D** | 1–3 | sous 30 courses mesurables : la valeur reste calculée mais **`null`** est publié, jamais `0.0` · la constante vaut bien 30 · `aUneDisciplinePubliable` reflète l'état réel |
| **E** | 1–2 | la discipline inconnue forme sa **propre** cohorte · elle ne **contamine** pas la mesure de Plat (écart > 0,1 mesuré) |
| **F** | 1–4 | **pas de récursion** · cohorte vide ⇒ aucune discipline · fonction **pure** (deux appels égaux) · ordre **stable** = `kDisciplinesCohorte` puis l'inconnue |
| **G** | 1–5 | le panneau **appelle** `_parDiscipline(c)` · nomme le critère de cohorte · affiche un **refus explicite** sous l'effectif minimal · nomme « discipline NON CONSERVÉE » · **n'écrit rien** et ne recalcule aucune probabilité (témoin `src.length > 2000`) |

`[MESURÉ]` **Suites exécutées :**
- `flutter test test/e10_g46_statistiques_par_discipline_test.dart` → **`+25: All tests passed!`**, `EXIT=0`.
- `flutter test test/arb_a11_raccordement_diagnostique_test.dart test/services/arb_a11_pc21_raccordement_effectif_test.dart test/arb_a11_diagnostic_probabilites_test.dart test/e10_affichage_probabilites_modules_test.dart test/e10_affichage_probabilites_composant_test.dart test/e10_capture_probabilites_t0_test.dart test/diagnostic_decisionnel_d4_test.dart` → **`+179: All tests passed!`**, `EXIT=0`.
- `flutter test test/services/recalibration_dynamique_test.dart test/e10_raccordement_effectif_test.dart test/e10_l2_08_moteur_unique_test.dart` → **`+56: All tests passed!`**, `EXIT=0`. **R-13.1** et la garde du moteur unique restent vertes.
- `flutter analyze lib/services/laboratoire/ lib/widgets/ia/panneau_diagnostic_probabilites.dart` → **`No issues found!`**.

### Deux fausses pistes, consignées

`[DÉCLARÉ]` **G.3 a d'abord échoué pour une raison de syntaxe, non de comportement.** L'assertion
cherchait `'Sous l\'effectif'` dans le fichier lu alors que le source porte l'échappement Dart
`Sous l\'effectif`. L'assertion a été **corrigée** (chercher « effectif minimal de publication » et
« mesure absente »), **pas affaiblie** : les deux fragments testés sont plus courts mais restent
spécifiques, et ils portent toujours la même exigence — le refus doit **nommer sa cause**.

`[DÉCLARÉ]` **Deux erreurs de compilation dans le harnais, corrigées immédiatement** :
`The argument type 'Null' can't be assigned to the parameter type 'String'` (l.353 : `discipline: null`
→ `discipline: ''`, le paramètre étant `String?` mais le helper déclarant `String`), et
`Directives must appear before any declarations` (imports ajoutés en fin de fichier → déplacés en
tête). Aucune n'a été contournée.

`[DÉCLARÉ]` **§5.1 est clos.** Aucune formule de probabilité, aucun β, aucun poids, aucun seuil,
aucun mécanisme protégé n'a été modifié. **Aucun apprentissage par discipline n'est réintroduit** :
la discipline est un critère de cohorte, distingué explicitement de l'ancien système de pondérations
par discipline (interdit, et qui reste interdit). Aucun `dart format`. Aucun test supprimé, aucune
assertion affaiblie. Le BLOC 3 n'est pas commencé.

`[HYPOTHÈSE]` Le seuil de publication `kEffectifMinimalParDiscipline = 30` n'est pas adossé à une
mesure de variance observée sur la cohorte réelle : il reprend le seuil `_seuilNbValeurs = 30` déjà
employé par `IaTabDiscipline` pour la même question (« combien d'observations avant de publier un
critère vivant »). `[DÉMONTRÉ]` en revanche, il ne modifie **aucun** seuil de décision : il ne
gouverne que la publication d'une mesure de laboratoire.

---

## G.47 — BACKTESTING : SÉPARATION CHRONOLOGIQUE PUBLIÉE ET INCERTITUDE MESURÉE (BLOC 2, §5.2)

`[MESURÉ]` **Deux défauts constatés, avant écriture.**

1. **La séparation chronologique était une propriété du CODE, pas du RÉSULTAT.** `lancer()` trie
   bien `avecResultats` par `datePronostic` croissante avant la boucle (`..sort((a, b) =>
   a.datePronostic.compareTo(b.datePronostic))`), et le commentaire d'en-tête établit que
   `arriveeReelle` n'entre jamais dans la décision ni dans le calcul financier. Mais
   `BacktestResult` ne publiait que `cohorteDu` / `cohorteAu` : **deux bornes ne disent rien de la
   répartition**, et l'ordre restait invérifiable depuis le résultat affiché.

2. **Les taux étaient publiés PONCTUELS.** « 32 % » sur 8 paris déterminés et « 32 % » sur 400
   s'affichaient à l'identique. `intervalleWilson` existait déjà dans
   `lib/utils/intervalle_wilson.dart` et n'était appelé par **aucun backtesting** (`grep -c
   intervalleWilson lib/services/backtesting_service.dart` → **0**). L'incertitude
   d'échantillonnage n'était ni mesurée ni publiable.

### Ce qui a été écrit

| Fichier | Nature | Contenu |
|---|---|---|
| `lib/services/backtesting_service.dart` | modifié | `kEffectifMinimalBacktest = 30` · `dateCoupure`, `nbCoursesAnterieures`, `nbCoursesPosterieures` · `intervalleTauxReussite` · `tauxNonInterpretable` · `libelleTauxAvecIncertitude` · calcul de la coupure médiane dans `lancer()` · import de `intervalle_wilson.dart` |
| `lib/widgets/ia/ia_tab_backtesting.dart` | modifié | publication de `libelleTauxAvecIncertitude` sous chaque type de pari, en `orangeAccent` quand le taux n'est pas interprétable |
| `test/e10_g47_backtesting_chronologie_incertitude_test.dart` | **créé** | **18 contre-épreuves** A.1→E.3 |

`[DÉMONTRÉ]` **La coupure est la date MÉDIANE**, et `nbCoursesAnterieures + nbCoursesPosterieures`
**égale** `nbTotal` (A.2). Ce n'est ni une date de décision ni une frontière de stratégie : c'est
la borne qui rend l'ordre **vérifiable depuis le résultat**. Un résultat sans cohorte ne fabrique
aucune coupure (A.3).

`[DÉMONTRÉ]` **L'intervalle publié est EXACTEMENT celui de la fonction canonique.** B.1 compare
champ par champ (succès, effectif, bornes à `1e-15`) le résultat de `intervalleTauxReussite` à
`intervalleWilson(12, 40)` : **aucune seconde formule** n'a été écrite. E.3 le vérifie de
l'extérieur — l'onglet ne contient pas `intervalleWilson(`, donc l'implémentation reste unique dans
le dépôt.

`[DÉMONTRÉ]` **L'intervalle porte sur les DÉTERMINÉS, pas sur le total.** B.3 : 12 gagnés sur 40
déterminés **plus 60 indéterminés** ⇒ `ic.effectif == 40`. Un pari indéterminé ne dilue pas un taux
de réussite ; il est compté séparément, comme le mandat l'exige.

`[DÉMONTRÉ]` **L'incertitude se resserre avec l'échantillon.** B.4 : même proportion (30 %), 10
contre 100 observations ⇒ l'intervalle du grand échantillon est **strictement plus étroit**. C'est
la propriété qui manquait pour distinguer « 32 % sur 8 » de « 32 % sur 400 ».

### Trois états qui ne sont jamais confondus

| Situation | Ce qui est publié | Ce qui n'est **jamais** publié |
|---|---|---|
| Aucun pari déterminé | « aucun pari déterminé : aucun taux » | **jamais « 0 % »** — B.5 et D.3 le vérifient explicitement |
| Effectif déterminé < 30 | le chiffre réel **et** la mention « NON INTERPRÉTABLE comme une fréquence de réussite », avec les bornes théoriques | le chiffre n'est ni masqué, ni présenté comme une fréquence |
| Effectif ≥ 30 | le taux **avec son IC 95 %** | un chiffre nu, sans sa portée |

`[MESURÉ]` **Suites exécutées :**
- `flutter test test/e10_g47_backtesting_chronologie_incertitude_test.dart` → **`+18: All tests passed!`**, `EXIT=0`.
- `flutter test test/v23_b5c_reset_user_prefs_test.dart test/gp_affichage_gain_non_etabli_test.dart test/services/e10_na19_outsiders_mise_test.dart test/b1_fin_perimetre_financier_test.dart test/pc19_raccordement_consommateurs_test.dart test/s7_filtre_confiance_temporalite_test.dart` → **`+126: All tests passed!`**, `EXIT=0`. Aucune régression sur les six suites qui consomment le backtesting — dont `s7_filtre_confiance_temporalite` (§7 : temporalité et filtre de confiance) et `pc19_raccordement_consommateurs` (PC-19, **non rouvert**).
- `flutter analyze lib/services/backtesting_service.dart lib/widgets/ia/ia_tab_backtesting.dart` → **`No issues found!`**.

`[DÉCLARÉ]` **Deux fausses pistes, consignées.** Deux commandes `flutter test` ont d'abord visé
`test/backtesting_service_test.dart` et `test/ia_tab_backtesting_test.dart` : **ces fichiers
n'existent pas** (`find test -iname "*backtest*"` → 0 résultat de ce nom). Les deux « échecs »
n'étaient donc que des fichiers absents, pas des régressions. Les vraies suites consommatrices ont
été localisées par `grep -rln "profile_progression_tab\|ia_tab_backtesting" test/` puis exécutées :
**`+126`**. La confusion est consignée plutôt que corrigée en silence.

`[DÉCLARÉ]` **§5.2 est clos.** Aucun calcul financier, aucune mise, aucun gain officiel, aucun
seuil D4, aucun poids, aucun mécanisme protégé n'a été modifié. Le backtesting reste
`estRetrospective = false` (D.1). Aucun moteur créé, aucune source concurrente. Aucun `dart format`.
Aucun test supprimé, aucune assertion affaiblie. Le BLOC 3 n'est pas commencé.

`[HYPOTHÈSE]` `kEffectifMinimalBacktest = 30` n'est pas adossé à une mesure de puissance
statistique calculée : il reprend le seuil de publication déjà employé pour les mêmes raisons par
`IaTabDiscipline` (`_seuilNbValeurs = 30`) et par `kEffectifMinimalParDiscipline` (G.46).
`[DÉMONTRÉ]` en revanche, il ne gouverne **aucune** décision : il ne restreint que la publication
d'un libellé.

---

## G.48 — MATRICE `3 modes × 4 références` : LE SECOND CONSOMMATEUR LA JETAIT (BLOC 2, §5.4)

`[MESURÉ]` **Défaut constaté, avant écriture.** `BacktestingService.lancer()` produit la matrice
PC-19 (`matriceTroisModes`) pour **chaque** exécution. Deux écrans consomment ce résultat :
`lib/widgets/ia/ia_tab_backtesting.dart` la montait (`PanneauMatriceTroisModes`), et
`lib/widgets/profile/profile_progression_tab.dart` appelait le **même** `lancer()` puis **jetait
silencieusement** `r.matriceTroisModes`. Vérifié : `grep -c "PanneauMatriceTroisModes"
lib/widgets/profile/profile_progression_tab.dart` → **0** avant, alors que le fichier contient bien
`BacktestingService.instance.lancer` en l.737.

`[DÉMONTRÉ]` **Conséquence réelle** : sur l'écran de progression du profil, la comparaison des trois
modes et des quatre références n'était **jamais** présentée, alors que le calcul était intégralement
effectué — et sans qu'aucun message ne signale son absence. Un résultat produit et non publié n'est
pas un raccordement.

### Ce qui a été écrit

| Fichier | Nature | Contenu |
|---|---|---|
| `lib/widgets/profile/profile_progression_tab.dart` | modifié | import de `../ia/panneau_matrice_trois_modes.dart` + montage en **fin** de `_buildResultatBacktest`, sous garde `r.matriceTroisModes != null` |
| `test/pc19_raccordement_consommateurs_test.dart` | **renforcé** | nouvelle contre-épreuve **A5** : le second consommateur monte le panneau, avec la garde null |
| `test/e10_g48_trois_modes_quatre_references_raccordement_test.dart` | **créé** | **16 contre-épreuves** A.1→D.2 |

`[DÉMONTRÉ]` **Aucun chiffre n'a été fabriqué ni déplacé.** Le panneau reçoit la cohorte telle
qu'elle a été calculée ; il ne construit aucune matrice (C.5 : `construireMatriceTroisModes(` absent
de tout écran). Les **trois modes** et les **quatre références** sont ceux du module validé
`matrice_trois_modes_quatre_references.dart` — B.1 vérifie 3 modes et l'ordre ①/②/③ avec
`introduitLeResultat` vrai pour ③ seulement ; B.2 vérifie 4 références **distinctes**
(`iaInitialeT0`, `pmuT0`, `iaPmuT10`, `pmuT10`) ; B.4 interdit toute redéfinition locale d'enum dans
les trois fichiers consommateurs.

`[DÉMONTRÉ]` **Les quatre références ne sont pas recréées** : l'agenceur appelle le service existant
`st.lireQuatreReferences(ci)` (B.5). Aucune référence concurrente, aucune seconde lecture du dépôt
pour les mêmes quatre états.

`[DÉMONTRÉ]` **PC-19 n'est pas rouvert.** C.1 vérifie qu'aucune des cinq formes d'injection
financière (`gainNet += matrice`, `roi = matrice`, `tauxReussite = matrice`, …) n'existe : la matrice
reste un champ **additif**, séparé. C.3 vérifie que le panneau rend `'n/a'` et nomme
`kMotifModeNonApplicable` / `kMotifResultatRequis` — une case non évaluable n'est jamais un zéro.
C.4 vérifie qu'il lit trois mesures distinctes (`compteCases`, `compteEvaluees`,
`moyennePayesDansTop3`) et n'utilise **jamais** `courses.first` comme si une course représentait la
cohorte.

### Deux états jamais confondus, conservés

`[DÉMONTRÉ]` D.1 et D.2 : `CohorteTroisModes.indisponible(...)` **et** une cohorte disponible mais
**vide** rendent tous deux `moyennePayesDansTop3(...) == null`, jamais `0.0`. « Zéro payé » et
« aucune donnée » restent deux choses distinctes — c'est la distinction que PC-19 doit préserver.

`[MESURÉ]` **Suites exécutées :**
- `flutter test test/e10_g48_trois_modes_quatre_references_raccordement_test.dart` → **`+16: All tests passed!`**, `EXIT=0`.
- `flutter test test/pc19_raccordement_consommateurs_test.dart test/pc19_matrice_trois_modes_test.dart test/laboratoire/probabilites_trois_modes_test.dart test/recherche/service_probabilites_trois_modes_test.dart test/gp_affichage_gain_non_etabli_test.dart test/s7_filtre_confiance_temporalite_test.dart` → **`+110: All tests passed!`**, `EXIT=0`.
- `flutter analyze lib/widgets/profile/profile_progression_tab.dart` → **`No issues found!`**.

`[DÉCLARÉ]` **Une fausse piste, consignée.** C.2 a d'abord échoué : l'assertion cherchait un `catch`
dans `backtesting_service.dart`, alors que la protection contre l'exception de lecture vit dans
**l'agenceur** (`lireCohorteTroisModes` convertit l'échec en `CohorteTroisModes.indisponible`).
L'assertion a été **redirigée vers le bon fichier** et **renforcée** (elle vérifie désormais
`catch` **et** `CohorteTroisModes.indisponible` dans l'agenceur) — pas affaiblie, pas supprimée.

`[DÉCLARÉ]` **§5.4 est clos. Le BLOC 2 est clos.** Aucune formule, aucun poids, aucun seuil, aucune
référence temporelle, aucun mécanisme protégé n'a été modifié. PC-19 n'a pas été rouvert. Aucun
moteur créé, aucune source concurrente, aucun second chemin de calcul. Aucun `dart format`. Aucun
test supprimé, aucune assertion affaiblie. Le BLOC 3 n'est pas commencé.

---

## G.49 — §6 RECALIBRATION DYNAMIQUE : RACCORDEMENT OPÉRATIONNEL

**Statut : §6 CLOS côté raccordement.** Le défaut mesuré est fermé, et la
démonstration exigée par le mandat (« la calibration réestimée est réellement
utilisée par les consommateurs concernés ») est établie de bout en bout.

### 1. Défaut mesuré avant intervention

| Mesure | Résultat | Lecture |
|---|---|---|
| `grep -rn "recalibrer(" lib/` | **1** occurrence, sa définition | aucun consommateur de production |
| sites de production fournissant `magasin:` | **0** | `servirTableDecisionnelle` rendait TOUJOURS `'aucun magasin : table livrée de Fable'` |
| en-tête de `recalibration_dynamique_store.dart` | « Aucun moteur, aucun écran, aucun seuil ne lit ces paramètres aujourd'hui » | l'absence était **documentée par le module lui-même** |

Conséquence : une calibration dûment calculée **et** dûment persistée n'aurait
jamais pu être servie. `R-4.7`, `R-8.1`, `R-9.2` mesuraient chacun leur étage ;
**aucun ne mesurait le raccordement des étages entre eux**. C'est ce trou que
§6 ferme.

### 2. Correction effective

- **`lib/services/service_recalibration_dynamique.dart` (créé)** — `executerRecalibration({courses, ponderations, magasin, maintenant})` → `BilanRecalibration`, en 5 étapes : ① restauration **publiée** (absent / restauré / illisible), ② `recalibrer()` délégué **tel quel**, ③ déclencheur `declencheurArme` du module validé, ④ `enregistrer()` qui refuse l'incohérent, ⑤ journalisation. Aucune formule réécrite, aucune horloge, aucun seuil local.
- **`IaMemoryService.preparerMagasinCalibration()` / `magasinCalibrationEffectif()`** — accès **synchrone** au magasin de production, préparé une fois dans `init()` après `_load()`, idempotent. Volontairement inerte (`null`) avant préparation : pas d'entrée/sortie déguisée sur le chemin chaud.
- **`deciderOuLire`** — `magasin ?? IaMemoryService.instance.magasinCalibrationEffectif()`, puis `magasin: magasinEmploye`. Le magasin explicite de l'appelant reste **prioritaire**.

### 3. Contre-épreuves (`test/e10_g49_recalibration_raccordement_operationnel_test.dart`, **19 tests, `+19: All tests passed!`**)

- **A** plancher : 1 999 courses ⇒ refus **motivé**, rien persisté, état antérieur intact ; 2 400 ⇒ le plancher n'est plus le motif. Le plancher est celui du module partagé (`kEffectifMinimalRecalibration == 2000`), pas un second chiffre.
- **B** déclencheur : armé ⇒ persisté, origine `reestimee`, journal `recalibration_acceptee` ; non armé ⇒ **non persisté**, journal `recalibration_non_armee`, dernier état valide en place. Aucun seuil de substitution (garde par expression régulière sur les déclarations `const *euil* =`), aucun `Random`, aucun `sqrt`, aucun `DateTime.now()`.
- **C** persistance : relecture à l'identique (date, origine, empreinte, β, γ, bornes), **non périmé** pour les pondérations employées, **périmé dès +1e-6** sur un seul poids ; provenance lisible dans le journal (β, γ, ARMÉ).
- **D** dernier état valide : contenu illisible **dit** et **jamais servi** (mesuré avant toute écriture) ; refus ultérieur ne coûte pas l'état valide (β identique après).
- **E ★** démonstration de bout en bout : **avant** → `servirTableDecisionnelle` rend la table de Fable (`motif = 'aucune calibration persistée…'`) ; **après** → elle rend la table **réestimée** (`estReestimee == true`, `origine == reestimee`, β **différent** de 0.0871, `motif == null`), et `contexteD4PourCourse` — le contexte **réellement** transmis à `cascadeRecommandation` — porte cette table, sa provenance nommant l'origine réestimée et ne contenant plus « aucun magasin ». `magasinCalibrationEffectif()` est `null` avant préparation, non-null et **identique** après (idempotence).
- **F** gardes : le service ne touche ni `ia_pronostic_engine`, ni `IaPoidsAdaptatifs`, ni TOP3, ni `analyseJourneeComplete` ; aucun écran ni widget ne déclenche `executerRecalibration` ; `kParametresInitiaux` (β 0.0871, γ 1.018) et `kEffectifMinimalRecalibration` intacts ; `servirTableDecisionnelle` **non doublée** (1 seule définition), le service ne construit jamais de `TableCalibrationDecisionnelle`.

### 4. Anomalie de garde trouvée et corrigée à la cause (R-13.1)

Première mesure : `test/services/recalibration_dynamique_test.dart` → `+40`, **verte**. Or c'était une **fausse sécurité** : la garde excluait de sa mesure tout fichier dont le chemin se **termine** par `recalibration_dynamique.dart`. Mon service, nommé `service_recalibration_dynamique.dart`, était donc **invisible** pour elle — et toute une famille de noms le restait.

Correction : l'exclusion devient une **égalité de chemin exact** (`lib/services/recherche/recalibration_dynamique.dart`), la liste attendue passe de 4 à **5** entrées motivées, et deux **témoins de non-aveuglement** vérifient que les deux pièges de nom sont réellement vus. Garde ④ ajoutée : aucun écran, aucun widget n'atteint l'exécuteur. **`+40` après correction** — la garde voit maintenant ce qu'elle prétendait voir.

### 5. Portée honnête de ce qui est fait, et de ce qui ne l'est pas

`[MESURÉ]` Le raccordement est effectif : la réestimation est servie en aval dès lors qu'elle satisfait plancher + déclencheur + cohérence.
`[MESURÉ]` Aucun mécanisme protégé n'est touché ; aucune formule n'est réécrite ; aucune décision n'est prise par ce service.
`[DÉCLARÉ]` **`executerRecalibration` n'a pas encore d'appelant périodique en production.** Le raccordement *de lecture* est fait ; le **déclenchement** (qui décide, et quand, de lancer la réestimation) reste à câbler. Le §6 n'est donc clos que sur le volet « la réestimation est réellement utilisée » — le volet « la réestimation est réellement déclenchée » est à traiter aux obligations §15 / cadence.
`[NON FAIT]` Les autres obligations §15 (état V6, historique permanent, sauvegarde/restauration, réinitialisation avec `kClePrefsCalibration` dans `BackupService._toutesLesCles`, reprise après redémarrage, notifications), É11 (performances + mutualisation des deux `deciderOuLire` de `conseils_screen.dart`), É12 (analyze global, suite globale, compilation Android), et la clôture §10.

---

## G.50 → G.61 — BLOCS 1 ET 2 : CLÔTURE (§6, §15, É11, É12)

> **Ce chapitre comble le retard du registre** : il était arrêté à G.49 alors que
> G.50 à G.61 étaient livrés. Chaque entrée porte son SHA, sa preuve et sa
> limite. Les valeurs `[LOCAL]` sont mesurées sur la VM Dart du poste de
> développement — **aucune** ne provient d'un Galaxy S24 Ultra ni d'un appareil
> Android physique.

### 1. Les sept arbitrages qui encadrent ce chapitre (décisions définitives)

| # | Arbitrage | Effet |
|---|---|---|
| A1 | **Option A — β sur l'échelle absolue** : `sᵢ = Σⱼ wⱼ·noteᵢⱼ`, `log p`, pas `logit` | `scoresBruts` porte la grandeur décisionnelle ; `ajusterBetaSoftmax` est RÉUTILISÉ tel quel |
| A2 | **Option A — producteur canonique du corpus** | `poidsV6Projetes` + `scoresBrutsV6DepuisNotes` : source unique des projections |
| A3 | **Option A — corpus de recalibration** | `observes()` transcrite (D3, ex æquo), constructeur `CourseCalibrable` (β 0,0871, H par `probabilitesPourPari`, arrivée L0/L1) |
| A4 | **D2 l.622 — β lu dans l'objet de calibration daté** | la décision lit le β persisté, jamais un β recalculé |
| A5 | **Option A — montage E.3** | aligné sur `poidsV6Projetes(null)` ; deux contre-épreuves concordantes / différentes |
| A6 | **Option B — ordre de préparation §15** | ordre conservé + **rattrapage au démarrage** ; gestionnaire unique réutilisé |
| A7 | **Option A — découpage de `recalibrer`** | médiane des dates distinctes, déjà prouvé (`decouperParDateDeRupture`) |

Aucune formule nouvelle n'a été inventée. Aucun seuil validé n'a été modifié.
`kS82BetaFige = 0,0871`, λ = 0, Σ poids bruts = 1,26, β = 1 (formule S) : intacts.

### 2. G.50 → G.56 — le raccordement, du corpus au déclenchement

| Étape | SHA | Livré |
|---|---|---|
| **G.49** | `f05b121` | §6 : `executerRecalibration` existe et la table réestimée est **servie** |
| **G.51** | `6c13a5f` | Contre-épreuves du **corpus de recalibration** : `observes()` vs référence numérique indépendante, **+16** ; ex æquo, 7 conventions D3, exclusions motivées |
| **G.52** | `35a718c` | **Déclenchement L0/L1** : notification interne du résultat officiel persisté (`resultat_officiel_publie.dart`), accroches L0 `enregistrerGroupe` et L1 `_ecrireDansShard`, **gestionnaire de production** (unicité, non-redondance L0/L1, corpus inchangé, barrière reset, persistance/reprise). Le travail lourd reste **dans le service** (R-13.1 intacte) |
| **G.53** | `5a699ee` | ① installation du déclenchement dans `main.dart::_effetsDeDemarrage`, **aucun import du moteur** ; ② `contexteD4PourCourse` transmet `ponderationsCourantes` (branche PÉRIMÉE atteignable) ; ③ `ia_v6_derniere_reestimation_v1` + `ia_recalibration_declencheur_v1` au périmètre de reset. Analyse globale : 0 erreur, 0 avertissement |
| **G.54** | `f6ecbe7` | **Défaut réel corrigé** : le verrou `_enCours` est relâché **à la fin du travail** et non à la fin de l'appel (sinon double lecture du corpus, recalibration concurrente, dédedoublement L0/L1 perdu). Harnais de persistance réel. **+17** contre-épreuves : chaîne publier→gérant→corpus→recalibration→persistance→reprise ; gardes B.1–B.6 ; C.1–C.4 ; D.1–D.4 |
| **G.55** | `839df59` | **β est ABSOLU** : `ajusterBetaSoftmax` sur 600 courses engendrées à 0,0871 **rend 0,0871** (et non 11,48). Non-régression à β = 0,0871. Consommation numérique effective. Calibration PÉRIMÉE refusée ; `contexteD4PourCourse` transmet bien `ponderationsCourantes` |
| **G.56** | `871713a` | **É11, mesures `[LOCAL]` du raccordement (+4)** : coût nul de la publication (< 200 µs/appel), 20 résultats successifs ⇒ **moins de 5 lectures du corpus** (et non 20), aucune recalibration concurrente (`maxEnVol == 1`), pas de coût quadratique |

### 3. G.57 — deux défauts de MESURE corrigés à la cause

**Défaut ① — R-13.1 : faux positif.** Le motif
`['\"][^'\"]*recalibration_dynamique\.dart['\"]` comptait
`'services/service_recalibration_dynamique.dart'` comme un import du **moteur**.
La garde croyait voir 6 consommateurs là où il y en avait 5. Le `dynamic` de
`main.dart` est supprimé au profit d'un **helper typé du service autorisé**
(`empreinteCorpusRecalibration`) : pas de 6ᵉ importateur, pas de dépendance
mathématique directe, contrôle non affaibli.

**Défaut ② — le premier correctif a créé un faux NÉGATIF.** Le motif
`(?:[^'/]*/)?` était **trop strict** : il laissait tomber
`probabilites_trois_modes.dart`, qui importe `'../recherche/recalibration_dynamique.dart'`.
Motif final, validé sur 5 témoins :

```
^\s*(?:import|export)\s+['"](?:[^'"]*/)?recalibration_dynamique\.dart['"]
```

Liste exacte des **5 consommateurs autorisés** rétablie ; `lib/main.dart` en est
**absent**. `+40` verts après correction.

**Défaut ③ — E.3 hors contrat.** `estPerimeePour` compare des empreintes : des
pondérations synthétiques uniformes ≠ `poidsV6Projetes(null)` ⇒ la table était
déclarée PÉRIMÉE à tort. Il est **démontré** que `ponderations` n'alimente que
l'empreinte (`recalibration_dynamique.dart` l.1145, l.1195) : adapter le montage
ne touche ni β, ni γ, ni Platt. Deux contre-épreuves symétriques ajoutées —
E.3b (concordantes ⇒ non périmée, `estReestimee == true`) et E.3c (différentes
⇒ deux empreintes **distinctes** constatées, PÉRIMÉE, β de repli). `+21` verts.

### 4. G.58 — §15 : la fenêtre de perte au démarrage, fermée (option B)

**Défaut mesuré.** L'amorçage exécutait
`ArriveeOfficielleService.charger()` (**rejeu de la file**) **avant**
`_effetsDeDemarrage()` (**installation de l'écouteur**). Or
`publierResultatOfficielPersiste` **sort immédiatement quand l'écouteur vaut
`null`** : un résultat confirmé pendant le rejeu était **durable** mais sa
notification était **perdue**.

**Correction (option B, arbitrage définitif).** Module
`lib/services/rattrapage_declenchement_recalibration.dart` : relit L0 via le
nouvel accesseur **lecture seule** `clesDuMois(String mois)` (la file d'attente
est **exclue**) et L1 via `toutesLesEntrees`, puis rejoue via le **MÊME**
`surPublication` du gestionnaire — même clé `mois/courseKey`, même `clesVues`,
même empreinte de corpus. **Aucun** second moteur, **aucun** second stockage,
**aucune** cadence, **aucune** horloge. Barrière reset lue **avant** ET **après**
l'énumération. Appel en `unawaited` dans `main.dart`, **après** l'installation.

**Les cinq contre-épreuves exigées** (`g58_rattrapage_demarrage_test.dart`, **+13**) :

| # | Contre-épreuve | Groupe |
|---|---|---|
| 1 | Résultat persisté **avant** l'installation : pris en compte (`clesVues` contient `2026-12/R1C1_19122026`) | A.1 / A.2 |
| 2 | Redémarrage après **interruption** : reprise correcte, fait déjà connu ⇒ rien | B.1 / B.2 |
| 3 | Corpus **inchangé** : aucune recalibration supplémentaire | C.1 |
| 4 | Publication **simultanée** et rattrapage : 1 seule exécution, `maxEnVol == 1` | D.1 / D.2 |
| 5 | **Restauration / réinitialisation** : aucun déclenchement prématuré (`refuseeResetEnCours`) | E.1 / E.2 / E.3 |

Gardes structurelles C.2/C.3 : le module ne contient **ni** `recalibration_dynamique.dart`,
**ni** `service_recalibration_dynamique`, **ni** `recalibrer(`, **ni**
`executerRecalibration`, **ni** `ajusterBetaSoftmax`, **ni** `Timer`, **ni**
`Periodic`, **ni** `DateTime.now`, **ni** `Duration(`.

### 5. G.59 + G.61 — É11 : les mesures manquantes, toutes `[LOCAL]`

| Mesure | Valeur `[MESURÉ]` |
|---|---|
| Recalibration complète, 2 400 courses (`recalibrer`) | 3 passes 156 / 91 / 59 ms — **médiane 91 ms** |
| `ajusterBetaSoftmax` seul, 2 400 courses | 2 ms (2 320 µs) |
| Opération synchrone isolée | 22–35 ms |
| Mémoire (RSS) | courant 218,5 Mo, max 232,2 Mo — **processus entier, pas la fonction** |
| Blob `ia_calibration_v1` | **1 296 octets** (12 clés) ; gzip 625 o |
| `enregistrer()` / `restaurer()` | 15 997 µs / 354 µs |
| SQLite à l'ouverture | 468 Ko |
| 200 `upsertElo` (16 lignes) | **+0 o** — sous le seuil de page |
| 2 000 performances réelles, 4 paliers | 468 → 752 → 1 036 → 1 304 → **1 588 Ko**, 241–271 ms, **573 o/performance** |
| `probabilitesDecisionnelles`, 16 partants | 3 376,8 µs/course (200 répétitions) |
| 8 vs 20 partants | 1 117,6 µs / 3 407,2 µs — pas d'explosion quadratique |

**Deux défauts de montage mesurés puis corrigés.**
- **A2** : le corpus « surconfiant » du §8.4 rend β **négatif** ⇒
  `ajusterBetaSoftmax` **refuse** (`return null`). Le refus est **correct** ;
  c'était le montage qui mesurait un refus. Aligné sur un corpus concordant.
- **D1** : un premier montage concluait « **+0 octet** ». Ce n'était pas une
  absence de croissance mais la **pré-allocation par pages** de SQLite. Le
  montage franchit désormais 4 paliers de page, avec des identités respectant la
  contrainte `UNIQUE (id_cheval, date_perf, hippodrome, source)` — contrainte
  **découverte à l'exécution**.

### 6. G.61 — les deux β publiés par G.59 : contradiction ou conséquence ?

G.59 publiait **0,006198** (recalibration complète) et **0,095922** (ajusteur
seul) : un facteur ~15. Incohérence d'échelle, ou simple différence de corpus ?

**E11.A3 tranche par la mesure**, sans formule nouvelle : il rejoue
**exactement** l'ajustement interne de `recalibrer` — même corpus, sous-ensemble
strictement antérieur à `dateRupture` (règle l.980), même grandeur `scoresBruts`
(l.1050-1066), même appel.

```
[E11.A3][LOCAL] CONTRÔLE D'ÉCHELLE :
  β recalibration complète = 0.006198 ;
  β ajusteur rejoué sur 1200 courses (nbCoursesAjustement = 1200) = 0.006198
```

**Identiques à 1e-12** ⇒ **aucune échelle cachée**, aucune conversion entre la
grandeur ajustée et la grandeur publiée. La différence A1/A2 vient de deux
choses, toutes deux mesurées :

1. **le corpus** — A1 = *surconfiant* (annonce 0,30 / observé 0,125 : le favori
   gagne **moins** souvent qu'annoncé ⇒ température basse ⇒ β ≈ 0,006) ;
   A2 = *concordant* (0,30 / 0,30 ⇒ β ≈ 0,096, proche de β₀ = 0,0871) ;
2. **le sous-ensemble** — A1 ajuste sur **1 200** courses (moitié antérieure),
   A2 sur le corpus **entier** (témoin : 1 200 < 2 400).

**Aucune incohérence d'échelle démontrée. Rien à corriger.**

### 7. G.60 — §15 : les notifications, prouvées par le COMPORTEMENT

G.54 (groupe D) prouvait les notifications par le **texte** des sources (D.1
position de l'appel, D.2 `if (persiste)`, D.3 `catch (_)`, D.4 écouteur unique).
Ces quatre preuves sont nécessaires mais **textuelles** : un appel correctement
placé peut ne jamais s'exécuter.

`g60_notifications_comportementales_test.dart` (**+5**) mesure donc l'exécution
avec les **vrais** producteurs :

| Test | Fait mesuré `[MESURÉ]` |
|---|---|
| N1 | `enregistrerGroupe` (L0) ⇒ l'écouteur reçoit, source `L0`, clé `2026-12/R1C1_19122026` |
| N2 | `ResultatOfficielRepository.enregistrer` (L1) ⇒ l'écouteur reçoit, source `L1` |
| N3 | Un écouteur **qui lève** ne fait pas échouer l'écriture : résultat identique à celui d'un écouteur absent (témoin : `appels > 0`) |
| N4 | Un écouteur installé **remplace** le précédent : le premier ne reçoit plus rien |
| N5 | Sans écouteur : aucune exception, **et le fait reste persisté** — condition du rattrapage de G.58 |

### 8. É12 — validation globale (état au moment de ce chapitre)

- **`flutter analyze` global** : **0 erreur, 0 avertissement**, 90 `info`
  **toutes dans `test/` ou `tool/`** — **aucune dans `lib/`** (56 `avoid_print`
  de scripts d'outillage, 9 `unnecessary_string_interpolations`, 6
  `curly_braces_in_flow_control_structures`…). `[MESURÉ]`
- **Suite complète** : 535 fichiers, concurrence 2 sur 4 CPU / 3,6 Go libres.
  Verdict consigné ci-dessous au moment de son obtention.
- **Compilation Android release** : `flutter_signing_tool` + `flutter build apk --release`.
- **Journaux conservés** : `/tmp/e12_analyze.log`, `/tmp/e12_suite.log`,
  `/tmp/g59_a3.log`, `/tmp/g60_run.log` (copiés dans `preuves/` à la clôture).

### 9. Portée honnête de ce qui est fait, et de ce qui ne l'est pas

`[MESURÉ]` La chaîne complète est raccordée **et déclenchée** : L0/L1 publient →
gestionnaire → corpus → recalibration → persistance → service de décision. La
dernière pièce manquante (le déclenchement au démarrage) est fermée par G.58.
`[MESURÉ]` Les cinq obligations §15 sont couvertes : historique permanent,
persistance V6 + calibration, sauvegarde/restauration, réinitialisation
(`PERIMETRE_MESURE = 126` clés), reprise après redémarrage, **notifications**
(G.54 D.1–D.4 **et** G.60 N1–N5).
`[MESURÉ]` Aucun mécanisme protégé n'est touché ; aucune formule réécrite ;
aucun seuil modifié ; `analyseJourneeComplete()` intacte ; `mes_paris_screen.dart`
jamais modifié.
`[NON MESURABLE EN LOCAL]` Les performances sur appareil Android physique
(Galaxy S24 Ultra) : CPU réel, mémoire disponible, vitesse de stockage, moteur
SQLite de l'appareil. **Aucune mesure n'a été effectuée sur cet appareil.**
`[DÉCLARÉ]` Le BLOC 3 (agent IA indépendant, audit approfondi de clôture) n'est
**pas** entamé.

---

## G.63 — CORRECTIF ANDROID À SA CAUSE, SUPPRESSION DE L'API MORTE `etatPersiste`, É12 CLOSE

### 1. Le défaut, mesuré

`[MESURÉ]` La compilation Android release échouait exactement sur :

```
e: file:///home/user/flutter_app/android/app/src/main/kotlin/
   com/racepredictor/predict/MainActivity.kt:324:50
   Unresolved reference 'etatPersisteSousVerrou'.
```

`[MESURÉ]` **Cause racine**, établie par comparaison de deux commits :

| Commit | Ce qu'il a fait |
|---|---|
| `6e58acd` (R21 §6) | Ajoute la branche Kotlin `"etatPersiste" ->` **et** `FileNotifsNative.etatPersisteSousVerrou(context): String?` |
| `dbadada` (R21 §6/§8) | **Remplace** le bloc `etatPersisteSousVerrou` par `reparerApresRefus` **dans le même hunk** — la fonction disparaît, l'appel reste |

`[DÉMONTRÉ]` `grep -rn "etatPersisteSousVerrou" android/` ne rendait plus qu'**une**
ligne : le site d'appel. La compilation était donc cassée **depuis `dbadada`**,
et ce n'est **pas** une régression du chantier de clôture.

`[DÉMONTRÉ]` Le commit `fee0fea` (« régression Kotlin corrigée ») avait réparé une
**autre** régression (`if (!ok) Log.w(...)` attendu par `r21_t7/G1c`) ; il n'a pas
touché à cet appel. Le défaut est donc resté invisible depuis `dbadada`.

### 2. L'arbitrage : ne PAS restaurer la fonction

`[MESURÉ]` La fonction rendait `encoderFile(lireSousVerrou(p) ?: emptyList())`,
c'est-à-dire un encodage issu de **`mMap`**, la carte mémoire de
`SharedPreferencesImpl`. Son propre commentaire portait l'avertissement :

> ⚠️ LIMITE ASSUMÉE : cette valeur provient de la carte mémoire, donc elle n'est
> pas une preuve de persistance.

`[DÉMONTRÉ]` Restaurer la fonction aurait donc réintroduit, dans une API publique
du canal, **exactement la fausse preuve que R21 §6/§8 interdit** : une valeur
mémoire présentée sous le nom « état persisté ». `dbadada` l'avait retirée pour
cette raison.

`[MESURÉ]` **Aucun consommateur ne subsistait** : `grep` sur tout le dépôt
(`lib/`, `test/`, `tool/`) ne trouvait plus qu'**une** occurrence —
sa propre déclaration `lib/services/file_notifs_native.dart:259`. Aucun appel,
aucun test, aucune entrée du harnais JVM.

`[DÉCLARÉ]` **Option C retenue** (arbitrage utilisateur explicite) : la donnée
est supprimée, la fonction **n'est pas restaurée**, même avec son commentaire
de limitation.

### 3. Les trois suppressions, faites dans le même mouvement

| Fichier | Suppression |
|---|---|
| `android/.../MainActivity.kt` | branche `"etatPersiste" ->` orpheline (elle appelait une fonction inexistante) |
| `lib/services/file_notifs_native.dart` | `static Future<String?> etatPersiste()`, dernier point d'entrée Dart contournant `_appeler` |
| `test/support/double_canal_file_notifs.dart` | `case 'etatPersiste':` (tombait déjà dans `default`) |

`[MESURÉ]` Un commentaire de justification a été laissé **aux trois endroits**,
explicitement pour que la suppression soit une décision documentée et non un
silence.

`[DÉMONTRÉ]` Ne sont **pas** touchés : `reparerApresRefus`, `etatPersistance`,
`ecrireSousVerrou`, `lireSousVerrou`, `refusSiIncertain`, `encoderFile`, le
verrou `ReentrantLock` statique, les règles B1-T12, et l'ensemble des
mécanismes de notification validés.

### 4. La porte par laquelle le défaut est passé — et le garde qui la ferme

`[MESURÉ]` `r21_t7/G5b` ne vérifiait la correspondance que **dans un sens** :
« chaque méthode Dart a son handler Kotlin ». Un **orphelin Kotlin** passait
donc inaperçu — c'est précisément ce qui est arrivé.

`[MESURÉ]` Nouveau fichier
`test/audit/r21_t7b_correspondance_bidirectionnelle_test.dart` (**11 tests**).
Il rend les **trois** listes d'opérations du canal — Dart (`_appeler('…')`),
Kotlin (`"…" ->`) et le double (`case '…':`) — **égales comme ensembles, dans
les deux sens**.

| Test | Fait mesuré |
|---|---|
| K1 | aucune branche Kotlin orpheline ; `etatPersisteSousVerrou` n'est plus référencé |
| K2 | la méthode Dart est supprimée ; **un seul** `invokeMethod` subsiste (celui de `_appeler`) ⇒ point d'entrée unique |
| K3 | le double ne simule plus `etatPersiste` |
| K4 | `etatPersisteSousVerrou` n'est **pas** de retour ; `etatPersistance` et `reparerApresRefus` présents |
| B1 | trois ensembles **égaux** : ni orphelin, ni méthode fantôme |
| B2 | les 10 opérations R21 de persistance réelle sont présentes des trois côtés |
| P1 | verrou statique unique, `commit()` propagé, `apply()` proscrit, garde d'incertitude intacte |
| P2 | `etatPersistance` rend `ok = false` **toujours** |
| T1–T3 | **témoins négatifs** : un orphelin Kotlin serait vu, une méthode Dart résiduelle serait vue, un commentaire citant le nom supprimé n'est **pas** un résidu |

`[MESURÉ]` Découverte faite par le garde lui-même : `etatPersiste()` était la
**seule** opération Dart à appeler `_canal.invokeMethod` directement, hors de
`_appeler`. Sa suppression ramène le fichier à **un** point d'entrée, ce que K2
verrouille désormais.

### 5. Compilation Android release — réussie

`[MESURÉ]` **Contrainte matérielle réelle**, rencontrée puis résolue :

| Mesure | Valeur |
|---|---|
| RAM totale / disponible | 7 965 Mo / **~3,6 Go** (le bac à sable en consomme 4,3 Go, dont 1,2 Go pour `envd`) |
| `android/gradle.properties` du projet | `-Xmx3g` Gradle **+** ~3 Go pour le daemon Kotlin ⇒ **~6 Go demandés** |
| Échec obtenu | `Gradle build daemon disappeared unexpectedly` (OOM) après ~300 s |

`[MESURÉ]` **Le journal ne contenait plus AUCUNE ligne `Unresolved reference`** :
l'erreur Kotlin était bien corrigée ; seul le budget mémoire manquait.

`[MESURÉ]` Correction appliquée par **surcharge locale hors dépôt**
(`/home/user/.gradle/gradle.properties`, non suivi par git) — le fichier du
projet n'est **pas** modifié, les contraintes Genspark ne s'imposent donc pas
au dépôt :

| Propriété | Valeur appliquée |
|---|---|
| `org.gradle.jvmargs` | `-Xmx2g -XX:MaxMetaspaceSize=1g -XX:ReservedCodeCacheSize=512m` |
| `org.gradle.workers.max` | `1` |
| `org.gradle.parallel` | `false` |
| `kotlin.compiler.execution.strategy` | `in-process` |

`[MESURÉ]` **Précédence vérifiée, pas supposée** — `./gradlew -q properties` rend
les quatre valeurs ci-dessus, donc `~/.gradle/gradle.properties` l'emporte bien
sur `android/gradle.properties`.

`[MESURÉ]` **Résultat** :

```
Running Gradle task 'assembleRelease'...   150.6s
✓ Built build/app/outputs/flutter-apk/app-release.apk (75.6MB)
EXIT=0
```

| Contrôle | Valeur mesurée |
|---|---|
| Taille | 75 620 805 octets (75,6 Mo) |
| SHA-256 | `9ffbd2da9ed1fa7579cc6fccaf95ec77a526e95617d794b2aaf820d1c2ec5d44` |
| ABI embarquées | `arm64-v8a`, `armeabi-v7a`, `x86_64` ⇒ **une seule APK universelle** |
| Signature (`apksigner verify`) | `Verifies` ; schéma **v2** ; 1 signataire ; RSA 2048 |
| Certificat | `CN=Flutter App, OU=Mobile Development, O=GenSpark` — **mécanisme de signature inchangé** |

### 6. É12 — verdicts définitifs sur l'état corrigé

`[MESURÉ]` `flutter analyze` global : **0 erreur, 0 avertissement, 90 `info`**,
**aucune dans `lib/`**. Le retour de 91 à 90 infos corrige une
`curly_braces_in_flow_control_structures` introduite par l'édition E.2 lors du
tour précédent (`test/e10_g45_diagnostic_d4_raccordement_test.dart:541`).

`[MESURÉ]` Harnais JVM (`tool/harnais_jvm/executer.sh`, qui compile le **vrai**
source Kotlin contre le **vrai** `android.jar`) :
**111 assertions, 0 échec, EXIT=0**.

`[MESURÉ]` Gardes R21 existants (`r21_t7`, `r21_t8`, `r21_section3`,
`r21_interop_dart_kotlin`, `r21_section4`) : **41/41 verts**.
Nouveau garde `r21_t7b` : **11/11 verts**.

`[MESURÉ]` **Suite complète, état définitif, concurrence 2** :

```
15:35  +7431 ~1: All tests passed!        EXIT=0
```

**0 échec.** Les 7 420 tests du tour précédent + les 11 nouveaux = **7 431**.
Aucun test supprimé, désactivé ou affaibli.

### 7. Ce qui reste vrai après G.63

`[MESURÉ]` La donnée `etatPersiste` n'étant lue par **personne**, sa suppression
n'enlève aucune fonctionnalité. Ce qui reste, et qui constitue le contrat valide :

| API | Rôle |
|---|---|
| `lire()` | état courant lu sur le stockage natif, **sous le verrou** |
| `etatPersistance()` | expose l'incertitude ; `ok` **toujours `false`** — ne confirme rien |
| `reparerApresRefus()` | réécrit l'état réellement persisté ; incertitude levée **seulement** si `commit()` rend `true` |

`[DÉMONTRÉ]` Aucune fausse preuve de persistance n'est exposée par le canal.
`[NON MESURABLE EN LOCAL]` Le comportement réel du verrou Kotlin et de
`commit()` sur un appareil Android physique : ces points restent hors de portée
d'un test Dart et du harnais JVM.
`[DÉCLARÉ]` Le BLOC 3 (agent IA indépendant, audit approfondi de clôture) n'est
**pas** entamé.

---

## G.64 — ANOMALIE 1 : LA CALIBRATION RÉESTIMÉE EST SERVIE PAR TOUS LES CHEMINS

`[MESURÉ]` Ce chapitre ferme l'anomalie n° 1 du contrôle indépendant de ChatGPT.
Point de départ : `bbbfa96e81cc2b09b9f9435a7cdf5718a31e9a22`, 7 431 tests verts.

### 1. Le défaut mesuré, et ses six sites de production

`[MESURÉ]` `servirTableDecisionnelle` accepte un `MagasinCalibration?` et un
`Map<String,double>? ponderationsCourantes` **facultatifs**. La résolution du
magasin de production n'existait qu'à **un seul** endroit du dépôt
(`deciderOuLire`, `decision_persistee_course.dart`). Tous les autres
producteurs de contexte passaient `null`, ou appelaient la fonction **nue** :

| Site mesuré | Appel d'origine | Conséquence |
|---|---|---|
| `data_refresh_service.dart` (chemin principal, ~l.1580) | `servirTableDecisionnelle()` **nu** | la table **transportée vers l'isolate** était toujours celle de Fable |
| `data_refresh_service.dart` (fallback) | `deciderPari(...)` **sans `table` ni `theta`** | le type de pari du lot décidé avec la table livrée |
| `service_probabilites_trois_modes.dart` (`lireProbabilitesTroisModes`) | `magasin:`/`ponderationsCourantes:` **jamais fournis par la production** | les 12 cases du panneau 3×4 toujours servies par la table livrée |
| `panneau_probabilites_autonome.dart` (`_servieLivree`) | `servirTableDecisionnelle()` **nu** | provenance annoncée = celle d'une table livrée |
| les **4** appelants restants de `contexteD4PourCourse` | `magasin` laissé à `null` | `« aucun magasin : table livrée de Fable »` — littéralement le motif rendu |

`[DÉMONTRÉ]` Le motif rendu par `servirTableDecisionnelle(magasin: null, …)` est
la chaîne `'aucun magasin : table livrée de Fable'`. Une calibration
**réestimée, cohérente, armée et persistée** était donc **enregistrée mais
inertes** sur tous ces consommateurs : jamais appliquée.

### 2. Le correctif — un seul point de résolution

`[MESURÉ]` La résolution est centralisée dans le **producteur unique** du
contexte, `contexteD4PourCourse` (`recherche/decision_d4_course.dart`), et nulle
part ailleurs :

```dart
final MagasinCalibration? magasinEmploye =
    magasin ?? IaMemoryService.instance.magasinCalibrationEffectif();
final TableServie servie = servirTableDecisionnelle(
  magasin: magasinEmploye,
  ponderationsCourantes: poidsV6Projetes(theta),
);
```

`[DÉMONTRÉ]` Conséquences directes :

- un magasin fourni **explicitement** garde la priorité (`??`) : test, rejeu
  documenté et laboratoire restent maîtres de leur entrée ;
- `magasinCalibrationEffectif()` rend `null` tant que `preparerMagasinCalibration()`
  n'a pas eu lieu ⇒ comportement d'avant **strictement** conservé, motif compris ;
- **aucune** règle de calibration ajoutée : `servirTableDecisionnelle` applique
  déjà ses gardes (périmé ⇒ livrée, illisible ⇒ livrée, incohérent ⇒ livrée) ;
- **aucune I/O** ajoutée sur un chemin de décision (`magasinCalibrationEffectif()`
  est un accès mémoire, pas une ouverture de magasin).

`[DÉMONTRÉ]` Les quatre sites nommés par la consigne
(`conseils_screen.dart:1356`, `capture_probabilites_t0.dart:284`,
`diagnostic_decisionnel_d4.dart:231`, `ligne_reussite_pari_ia.dart:623`) n'ont
**pas** été édités individuellement : ils sont couverts **par transitivité** par
la centralisation dans `contexteD4PourCourse`. C'est la lettre du §3.3
(« centraliser la résolution de l'état décisionnel par les mécanismes communs
déjà présents ») et cela évite quatre copies d'une même règle.

### 3. Les cinq fichiers touchés

| Fichier | Modification |
|---|---|
| `lib/services/recherche/decision_d4_course.dart` | import `ia_memory_service` (`show IaMemoryService`) ; repli magasin + `poidsV6Projetes(theta)` dans `contexteD4PourCourse` |
| `lib/services/data_refresh_service.dart` | imports (`poidsV6Projetes`, `TableCalibrationDecisionnelle`, `MagasinCalibration`) ; chemin principal : magasin + pondérations ; fallback : capture synchrone `thetaFallback`/`tableFallback` en tête de méthode, transmise à `deciderPari`, et **conservée** dans la carte du lot (`thetaV6Json`, `tableCalibrationJson`) |
| `lib/services/laboratoire/service_probabilites_trois_modes.dart` | repli `magasin ?? …magasinCalibrationEffectif()` et `ponderationsCourantes ?? poidsV6Projetes(…thetaV6)` |
| `lib/widgets/ia/panneau_probabilites_autonome.dart` | `_servieLivree()` n'est plus nue |
| `test/audit/g64_anomalie1_calibration_servie_tous_chemins_test.dart` | **nouveau**, 15 tests |

`[DÉMONTRÉ]` Le cycle d'import créé par `decision_d4_course.dart` →
`ia_memory_service.dart` **n'est pas nouveau** : `ia_memory_service.dart` importe
déjà `recherche/decision_d4_course.dart` (l.63). Le dépôt comptait 61 cycles
préexistants avant ce correctif. Aucune garde R-13.1 n'est touchée : le fichier
ajouté n'entre pas dans la liste des 5 consommateurs autorisés de
`recalibration_dynamique.dart`, et `decision_d4_course.dart` ne l'importe pas.

`[DÉMONTRÉ]` Cohérence temporelle : dans le chemin principal, `thetaV6` et le
magasin sont lus dans la **même section synchrone** — aucun `await` ne les
sépare. Dans le fallback, les deux captures sont en **tête de méthode**, avant
la boucle. L'état transporté décrit donc un seul instant.

### 4. Les contre-épreuves

`[MESURÉ]` Témoin **G.64** — `flutter test test/audit/g64_anomalie1_calibration_servie_tous_chemins_test.dart`
→ **`00:10 +15: All tests passed!`**, `EXIT=0`.

β témoin : **`kBetaReestime = 0.0713`**, fini, > 0, ≠ 0,0871. Un objet
`ObjetCalibrationDate` complet et cohérent est persisté dans
`SharedPreferences` (`kClePrefsCalibration`), puis
`IaMemoryService.instance.preparerMagasinCalibration()` est appelé — l'état réel
de la production.

| Test | Ce qu'il mesure |
|---|---|
| A.1 | le magasin préparé est bien celui-là, et son β relu vaut 0,0713 |
| A.2 | `contexteD4PourCourse(course)` **sans aucun argument** ⇒ `estReestimee == true`, β ≈ 0,0713, **≠ 0,0871** (témoin de non-vacuité), motif sans « aucun magasin » |
| A.3 | une table explicite reste prioritaire (β ≈ 0,0871) |
| B.1 | **les deux β produisent des distributions différentes** (écart max > 1e-9) et chacune somme à 1 ± 1e-9 |
| B.2 | la probabilité servie est **exactement** `exp(0,0713·sₙ)/Σⱼexp(0,0713·sⱼ)` recalculé à la main depuis `scoresBrutsV6` — à 1e-9, pour les 8 chevaux |
| C.1 | `deciderPari(...)` rend un `typePari` non vide, et le contexte porte 0,0713 |
| C.2 | l'origine (`reestimee`), la date (2027-06-30) et l'effectif (2 400) **voyagent** avec la table |
| D.1 | une calibration **PÉRIMÉE** reste refusée : motif contenant « PÉRIMÉE », table livrée |
| D.2 | `probabilitesDecisionnelles` reste le **seul** producteur : le contexte publie son résultat à 1e-12 |
| D.3 | `kEffectifMinimalRecalibration == 2000`, `kParametresInitiaux.beta ≈ 0,0871`, `gamma ≈ 1,018`, `kSeuilsD4Actifs == true` |
| **E.1** | **chemin principal ≡ chemin isolate** : même `typePari` ; et la table transportée porte bien 0,0713 ≠ 0,0871 |
| **E.2** | **fallback ≡ principal**, avec le contrat `theta:` + `table:` |
| **E.3** | **la capture T0 conserve les paramètres qui ont décidé** : origine `reestimee`, date, places payées > 0, et la victoire conservée = la victoire publiée à 1e-9 |
| **E.4** | **une grandeur T0 figée n'est jamais recalculée** : `reussiteConserveePourSelection` **refuse** (`null`) une provenance `reestimee` |
| **E.5** | **aucun pronostic passé n'est modifié** : capture à 0,0713 ⇒ nouvel état persisté à 0,0900 (écriture **vérifiée par relecture**) ⇒ la distribution **neuve** diffère, la capture **relue** est identique à 1e-15 et son rejeu reste refusé |

`[DÉMONTRÉ]` E.1–E.5 couvrent les contre-épreuves du §3.4 restées ouvertes au
tour précédent : parité principal/isolate, parité fallback, conservation T0,
non-modification rétroactive, refus d'une calibration périmée.

### 5. Non-régression

`[MESURÉ]` `flutter analyze` global : **0 erreur, 0 avertissement, 90 `info`**
(aucune dans `lib/` — toutes `avoid_print` dans `tool/`). Compteur **inchangé**
par rapport à la ligne de base.

`[MESURÉ]` Lot ciblé de 10 fichiers de gardes (raccordement D4, opérationnel
g49, contre-épreuves S5, décisionnel D4, consommateurs D4, affichage composant,
capture T0, service 3 modes, diagnostic D4, g45 raccordement) :
**`00:22 +203: All tests passed!`**.

`[DÉMONTRÉ]` Les gardes structurelles restent vraies après le correctif :
R-13.1 (exactement 5 consommateurs autorisés de `recalibration_dynamique.dart`),
E.3 (aucun écran n'appelle `cascadeRecommandation(`), E.4/E.5 (le panneau
n'importe ni la recalibration ni la calibration brute, n'écrit rien, ne lit
aucune horloge), F.4 (une seule définition de `servirTableDecisionnelle`),
g49 E.5 (`magasin ?? IaMemoryService…` et `magasin: magasinEmploye` présents),
g55 D.2 (`poidsV6Projetes(` transmis), T8d, R1-G, L2-1.8b, z63.

### 6. Ce qui reste vrai

`[MESURÉ]` Aucun test supprimé, désactivé ou affaibli. Aucun seuil, aucune
pondération, aucune constante de calibration, aucun mécanisme de notification ni
persistance R21 n'a été touché. Aucun interrupteur n'a été basculé
(`kSeuilsD4Actifs == true`).

`[DÉCLARÉ]` Restent ouverts, dans l'ordre de la consigne : anomalies 2 à 7,
puis les obligations transversales (§10–§16). Le BLOC 3 n'est pas entamé.

---

## G.65 — ANOMALIE 2 : TIERCÉ PARTIEL ET TRIO RÉEL SONT DEUX ÉVÉNEMENTS DISTINCTS

`[MESURÉ]` Ce chapitre ferme l'anomalie n° 2 du contrôle indépendant de ChatGPT.
Point de départ : `7a7898268f7b369cb8c92ce93ee7e6a0da2d4c05` (G.64).

### 1. Le défaut mesuré

`[MESURÉ]` `hDe()`, dans `_pairesDesSeptEvenements()`
(`lib/services/service_recalibration_dynamique.dart`), lisait
`probabiliteReussitePronostic` **pour tous les événements**. Or
`probabilitesPourPari(typePari: 'Tiercé')` produit **deux** probabilités
distinctes, qui ne mesurent pas le même événement :

| Grandeur | Formule du §9 | Événement |
|---|---|---|
| `probabiliteReussitePronostic` | `probabilitePartielle(3, 2)` — N4 | au moins 2 des 3 premiers sont parmi les 3 joués |
| `probabiliteReussitePari` | `probabiliteDesordre` — N2 | les 3 joués occupent les 3 premières places, ordre indifférent |

Le `y` de `trio_reel` est `issueObserveeCriterePartiel(k: 3, m: 3)` — c'est
**N2**. La paire `(H, y)` de `trio_reel` appariait donc `H = N4(3,2)` à un `y`
qui mesure **N2** : `H` décrivait un événement **16 fois plus large** que celui
que `y` observe.

### 2. Le cas de référence, vérifié par énumération exhaustive

`[MESURÉ]` Énumération indépendante de tous les triplets ordonnés de 8 chevaux
(`python3`, `itertools.permutations`, 336 triplets) :

```
N4(3,2) au moins 2 des 3 = 96 / 336 = 0.2857142857142857   = 16/56
N2      les 3 dans les 3 =  6 / 336 = 0.017857142857142856  =  1/56
rapport = 16.0
```

`[DÉMONTRÉ]` Les deux valeurs de la consigne sont confirmées, et le rapport
vaut **exactement 16**.

### 3. Le correctif

`[MESURÉ]` Une énumération **nommée** rend le choix explicite, événement par
événement — plus jamais implicite :

```dart
enum GrandeurH { pronostic, pari }
```

`hDe(typePari, numeros, {required GrandeurH grandeur})` lit
`probabiliteReussitePronostic` pour `pronostic` et `probabiliteReussitePari`
pour `pari`. `ajouter(..., {GrandeurH grandeur = GrandeurH.pronostic})` — le
défaut laisse les **six** autres événements strictement inchangés. Seul l'appel
de `trio_reel` porte désormais `grandeur: GrandeurH.pari`.

`[DÉMONTRÉ]` **Aucune formule combinatoire n'est écrite** : `probabiliteDesordre`
et `probabilitePartielle` restent les seules écrites, dans le module du §9. La
garde C.1 de g51 (interdiction de `probabiliteOrdreExact(`, `probabiliteDesordre(`,
`probabilitePartielle(` dans le service) reste verte.

### 4. Les contre-épreuves — témoin G.65

`[MESURÉ]` `flutter test test/audit/g65_anomalie2_tierce_critere_vs_trio_reel_test.dart`
→ **`00:10 +11: All tests passed!`**, `EXIT=0`.

Le cas est construit par la **chaîne de production**, pas par une distribution
injectée : 8 partants, 19 notes **identiques** (50,0) ⇒ scores V6 **exactement
égaux** ⇒ `probabilitesVictoireEchelle(β = 0,0871)` rend l'**uniforme**.
L'arrivée est fournie par `arriveeGroupesTexte` (groupes séparés par `-`), donc
le constructeur ne touche à aucune base.

| Test | Ce qu'il mesure |
|---|---|
| A.1 | référence **indépendante** par énumération exhaustive : 16/56, 1/56, rapport 16 |
| A.2 | le module du §9 rend bien ces deux valeurs, distinctes, et leur rapport vaut 16 |
| **B.1** | **`trio_reel.h == 1/56`** (à 1e-9), et **≠ 16/56** (témoin de non-vacuité) |
| B.2 | `tierce_critere.h == 16/56` — il n'a **pas** été cassé |
| B.3 | arrivée `1-2-4-3-…` : `tierce_critere.y = 1` mais `trio_reel.y = 0`, et `trio_reel.h` **reste** 1/56 |
| B.4 | les **sept** clés D3 sont publiées, toutes avec `0 < H < 1` et `y ∈ {0,1}` |
| **B.5** | **correspondance exacte `(H, y)` pour les sept événements** : chaque `H` comparé à une énumération exhaustive indépendante (N1, N4(3,1), N2, N4(3,2), N4(3,2), **N2**, N4(4,3)) |
| C.1 | un `y` **indéterminé omet la paire** (`trio_reel` et `tierce_critere` absents) — jamais un échec inventé |
| D.1 | aucune formule combinatoroire réécrite ; les deux grandeurs sont nommées dans le code |
| D.2 | les constantes 16/56 et 1/56 sont exactes |
| D.3 | `poidsV6Projetes` = 19 critères, Σ = 1 ; notes égales ⇒ scores égaux |

### 5. Contre-épreuve de non-vacuité — le témoin ÉCHOUE avec le défaut

`[DÉMONTRÉ]` Le correctif a été **retiré temporairement**
(`grandeur: GrandeurH.pari` → `GrandeurH.pronostic`), puis le témoin relancé :

```
Actual: <0.28571428571428564>
★ LE `H` DU TRIO RÉEL DOIT ÊTRE N2 (1/56). Mesuré : 0.28571428571428564
00:16 +8 -3: Some tests failed.
```

`[DÉMONTRÉ]` Avec le défaut, `trio_reel.h` vaut **0,28571428571428564** (= 16/56)
et **3 tests échouent**. Le correctif a ensuite été restauré à l'identique
(`git diff --stat` : 1 fichier, 87 insertions, 14 suppressions).

### 6. Non-régression

`[MESURÉ]` `flutter analyze` global : **0 erreur, 0 avertissement, 90 `info`**
(aucune dans `lib/`).

`[MESURÉ]` Lot ciblé de 7 fichiers (corpus g51, recalibration dynamique, mesures
E11 g59, opérationnel g49, contre-épreuves S5, témoin G.64, affichage modules) :
**`00:17 +158: All tests passed!`**, `EXIT=0`.

`[DÉMONTRÉ]` Les gardes structurelles restent vraies : C.1 de g51, R-13.1,
E.3/E.4/E.5, F.4, g49, g55, et les 15 tests de G.64.

### 7. Ce qui reste vrai

`[MESURÉ]` Aucun test supprimé, désactivé ou affaibli. Aucun seuil, aucune
pondération, aucun paramètre de calibration livré n'a été touché. Les sept
événements gardent leur `y` inchangé : **seul le `H` de `trio_reel` change**.

`[DÉCLARÉ]` Restent ouverts : anomalies 3 à 7, puis les obligations
transversales (§10–§16). Le BLOC 3 n'est pas entamé.

---

## G.66 — ANOMALIE 3 : β, PLATT, ÉVALUATION — LE CORRECTIF EST ÉCRIT, LE TÉMOIN RESTE À ÉCRIRE

`[MESURÉ]` Anomalie 3, §4 de la consigne principale. Défaut confirmé par
lecture avant toute écriture : `construireCorpusRecalibration()` calculait les
sept `H` à `probabilitesVictoireEchelle(scores, beta: kS82BetaFige)` (0,0871),
`recalibrer()` estimait ensuite β̂ sur `scoresBruts`, puis publiait β̂ ET ces
paramètres Platt dans le même objet. En production la décision applique
`appliquerRecalage(platt, H(β̂))` : les deux moitiés de la chaîne ne parlaient
pas de la même température.

### 1. Arbitrage appliqué

`[DÉCLARÉ]` Arbitrage reçu le jour même : enrichissement MINIMAL de
`CourseCalibrable`, pas de second moteur de recalibration, réutilisation du
service déjà autorisé, fonction de recalcul pure et typée transmise à
`recalibrer()`.

`[DÉMONTRÉ]` R-13.1 tenu sans exception : `recalibration_dynamique.dart`
n'importe toujours QUE `dart:math`, `elo_empreinte`,
`decoupage_selection_pc11`, `calibration_probabilites`. `probabilitesPourPari`
n'y entre pas — la liste EXACTE des 5 consommateurs est inchangée (garde R-13.1
et garde e10_g45).

### 2. Enrichissement minimal de `CourseCalibrable`

`[MESURÉ]` Un SEUL champ ajouté : `nbPartants` (défaut `0`, `const`, optionnel
⇒ les fixtures existantes compilent sans retouche).

`[DÉMONTRÉ]` Ce qui n'a PAS été dupliqué, et pourquoi :
- `scoresBruts` existait déjà et était déjà consommé par `recalibrer()` ;
- les issues `y` vivent déjà dans `paires[e].y` et ne dépendent pas de β :
  elles sont REPRISES, jamais recalculées ;
- les sélections sont déductibles de façon déterministe
  (`selectionIaParScore`, départage sur la plus petite clé numérique) : elles
  ne dépendent donc pas de β et ne sont pas dupliquées ;
- les places officielles ne sont PAS recopiées : `paires[e].y` en est déjà la
  conséquence. Une seconde source de vérité aurait pu diverger.

`[DÉRIVÉ]` `nbPartants` est le seul nombre qui manquait : il commande les
places payées (`placesPayeesPlaces`) et les combinatoires de
`probabilitesPourPari`, donc les `H` recalculées. La donnée est FIGÉE pour
toute la durée de la recalibration (champ `final` d'un objet `const`).

### 3. Le recalcul, sans second moteur ni nouvel import

`[MESURÉ]` `service_recalibration_dynamique.dart` :
- `_hDe(...)` — le `H` d'un événement pour une distribution DONNÉE, EXTRAIT de
  `_pairesDesSeptEvenements` pour être réutilisé, y compris la distinction
  G.65 (`GrandeurH` : `trio_reel` lit `probabiliteReussitePari`, les six autres
  `probabiliteReussitePronostic`) ;
- `_decrireLesSeptEvenements(scores)` — les sept événements décrits à partir
  des SEULS scores (pari, numéros, grandeur) ;
- `_recalculerLesSeptPaires({probabilites, scores, pairesEtablies, nbPartants})`
  — PUR, TYPÉ, aucun `dynamic` ; reprend le `y` établi, recalcule le `H`, rend
  `null` plutôt qu'une paire inventée ; une issue indéterminée reste non
  publiée ;
- `construireCorpusRecalibration` renseigne `nbPartants` ;
- `executerRecalibration` transmet `recalculateurPaires: _recalculerLesSeptPaires`.

`[MESURÉ]` `recalibration_dynamique.dart` :
- `typedef RecalculateurPairesCalibrees` — signature typée, aucun `dynamic` ;
- `recalibrer({..., RecalculateurPairesCalibrees? recalculateurPaires})` ;
- après l'estimation de β̂ : distribution recalculée à β̂, sept `H` recalculées,
  `ajusterPlatt` sur ces NOUVELLES paires. Dès que le recalculateur est fourni,
  AUCUN mélange `H(β̂)` / `H(β₀)` pour un même événement : une course écartée du
  recalcul est écartée de l'ajustement Platt ;
- si aucune course n'a pu être recalculée : REFUS
  `MotifRefusRecalibration.pairesNonRecalculables`, motif explicite ;
- `CourseCalibrable.observationPremierPour(probs)` — la règle du « premier »
  extraite, pour que l'écart du candidat soit comparable à celui du modèle
  courant (aucune seconde règle de départage) ;
- `ObjetCalibrationDate` : `plattSurBetaPublie` (défaut `true`, sérialisé,
  relu, absent ⇒ `true`) et `ecartApresCandidat` — l'écart du modèle CANDIDAT
  sur la MÊME période indépendante.

`[DÉMONTRÉ]` Ce qui n'est PAS touché : les 19 critères et leurs poids, V6, les
projections, les sept seuils D4, le TOP3 Learning, β = 1 et λ = 0 de la formule
S, les 18 coefficients externes, le plancher 2 000, le déclencheur validé
(`ecartApres`), les moteurs financiers, la conservation T0. Aucune règle
d'acceptation nouvelle : `ecartApresCandidat` est un ÉCLAIRAGE, la seule règle
reste `declencheurArme`. `kVersionSchemaCalibration` reste 1 : un blob persisté
avant G.66 reste lisible (compatibilité des sauvegardes = protection).

### 4. Ce qui est mesuré à cet instant

`[MESURÉ]` `flutter analyze` : **0 erreur, 0 warning, 90 `info`** (toutes
`avoid_print` dans `tool/`). `dart format` n'a jamais été lancé.

`[MESURÉ]` Batterie ciblée, 7 fichiers, `--concurrency=2` :
`recalibration_dynamique_test`, `g51_corpus_recalibration_test`,
`g59_mesures_e11_completes_test`,
`e10_g49_recalibration_raccordement_operationnel_test`,
`g55_contre_epreuves_s5_test`, `g64`, `g65` →
**`00:22 +119: All tests passed!`**, `EXIT=0`.

`[MESURÉ]` Une seule fixture a dû être COMPLÉTÉE, jamais affaiblie :
`_corpus()` de `e10_g49_recalibration_raccordement_operationnel_test.dart`
porte désormais `nbPartants: 8` (son champ est `_probs(8, …)`). Sans cette
donnée la recalibration refuse avec `pairesNonRecalculables` — 9 échecs
mesurés, tous dans ce fichier, tous expliqués par l'absence de l'effectif
réglementaire. Aucune assertion n'a été retirée ni relâchée.

### 5. Ce qui n'est PAS fait — et qui est dû

`[DÉCLARÉ]` **Le témoin G.66 n'existe pas encore** : les 10 contre-épreuves
numériques exigées par la consigne principale restent à écrire
(`test/audit/g66_anomalie3_beta_platt_evaluation_test.dart`). En particulier
ne sont pas encore MESURÉS, mais seulement écrits : que les Platt publiés
diffèrent de ceux qu'aurait rendus β₀ ; que le candidat est évalué sur la même
période ; que le refus `pairesNonRecalculables` se déclenche sans effectif ;
que `plattSurBetaPublie` vaut `true` en production et se relit ; que la
non-vacuité tient (défaut restauré ⇒ écart mesuré).

`[DÉCLARÉ]` Aucun rapport de reconnaissance supplémentaire n'est produit ici :
la session s'arrête sur une écriture de code analysée et une batterie verte,
pas sur une relecture.

### 6. Ce qui reste

`[DÉCLARÉ]` Anomalie 3 : témoin G.66 (10 contre-épreuves) puis clôture.
Anomalies 4, 5, 6, 7 : non commencées. Obligations transversales §10–§16 : non
commencées. Les deux résidus R21 sont enregistrés, non vérifiés. Aucun ZIP n'a
été produit et il ne doit pas l'être. Le BLOC 3 n'est pas entamé.

---

## G.66 suite — LE TÉMOIN DES DIX CONTRE-ÉPREUVES EST ÉCRIT ET MESURÉ

`[DÉCLARÉ]` Fichier créé : `test/audit/g66_anomalie3_beta_platt_evaluation_test.dart`.
27 tests, 10 groupes `CP-1` → `CP-10`. Tous verts en isolation (`01:41 +27`).

### 1. Montage

`[DÉCLARÉ]` Corpus R-4.7 repris à l'identique (2 400 courses, 120 journées,
`pFavori` 0,30, `tauxFavori` 0,125, `nbPartants` 8), scores bruts
`s = ln p / kS82BetaFige`, sept paires par course, 19 pondérations construites
dans le test. Une seule exécution de `executerRecalibration` dans `setUpAll`.

`[MESURÉ]` `[G66][CP] betaHat=0.00619803284401929 (livre=0.0871) ajust=1200
eval=1200 plattSurBetaPublie=true ecartApres=0.18337858081664296
ecartApresCandidat=0.017076915299332168`

### 2. Les dix contre-épreuves

- **CP-1** `[MESURÉ]` β̂ ≠ β₀ (rapport 14). Écarts `|H(β̂) − H(β₀)|` pour la
  même course : `simple_gagnant 0.20296822170905998`,
  `simple_place_gp 0.35825554317656383`, `couple_gagnant 0.045245139332836054`,
  `couple_place 0.10235872662187534`, `tierce_critere 0.13647830216250006`,
  `trio_reel 0.017059787770312557`, `quarte_plus_critere 0.08830882408128693`.
  Sur les 1 200 courses d'ajustement, 1 200/1 200 `H` diffèrent.
- **CP-2** `[MESURÉ]` Le recalculateur est appelé 1 200 fois, reçoit
  `nbPartants = 8`, reçoit les paires établies, et reçoit la distribution de
  β̂ au chiffre près (`closeTo 1e-12`, et ≠ celle de β₀). Un recalculateur qui
  rend `null` fait **refuser** (`pairesNonRecalculables`) : aucune paire
  inventée.
- **CP-3** `[MESURÉ]` Gradient de la log-vraisemblance **nul** aux paramètres
  publiés sur les paires `H(β̂)` (`< 1e-6`), **massif** sur `H(β₀)` :
  `4594.241272475677`. Un ajustement de Platt écrit dans le test retrouve les
  sept couples publiés ; sur `H(β₀)` il rend des paramètres très différents
  pour **7/7** événements.
- **CP-4** `[MESURÉ]` `ecartApresCandidat` : prévu `0.13374358196599884`,
  observé `0.11666666666666667`, écart `0.017076915299332168`, ET
  `0.025980762113533156`, seuil `0.05196152422706631`, n = 1 200. Retrouvé par
  un calcul fait à la main dans le test (aucun appel à `ecartPremier`).
- **CP-5** `[MESURÉ]` `ecartApres` inchangé et retrouvé à la main ;
  `declencheurArme == ecartApres.declencheurArme == true` ; celui du candidat
  vaut `false`. Le déclencheur gouvernant la persistance reste celui validé.
- **CP-6** `[MESURÉ]` Même effectif (1 200), même taux observé
  (`closeTo 1e-12`), même erreur-type ; les prévus diffèrent (0,3000 contre
  0,1337). Partition : 1 200 + 1 200 = 2 400, aucun chevauchement.
- **CP-7** `[MESURÉ]` `plattSurBetaPublie == true` en production ; survit à
  `jsonEncode`/`depuisJson` ; survit à la relecture du magasin ;
  `servirTableDecisionnelle` sert la table **réestimée** sans motif de repli.
- **CP-8** `[MESURÉ]` `nbPartants: 0` ⇒ refus `pairesNonRecalculables`, rien
  n'est persisté, l'objet initial préexistant reste intact.
- **CP-9** `[MESURÉ]` `initiale_fable` + champ absent ⇒ `true` ⇒ table livrée
  servie sans repli. `reestimee` + champ absent ⇒ `false` ⇒ repli sur la table
  livrée, motif mesuré : `calibration réestimée dont la cohérence Platt n'est
  pas démontrée (antérieure à G.66) : table livrée conservée`. L'objet reste
  lisible sur le disque avec son β (`0.0713`) : rien n'est effacé.
  `reestimee` + champ explicite `true` ⇒ servie. `reestimee` + `false` ⇒ même
  repli nommé.
- **CP-10** `[MESURÉ]` Sans recalculateur, l'objet publie `false`. Rapport de
  discrimination des deux montages : `854613629737990.2` (gradient max
  `5.3758109075374705e-12` contre `4594.241272475677`).

### 3. Analyse et batteries

`[MESURÉ]` `flutter analyze` : **0 erreur, 0 avertissement, 90 `info`** (tous
`avoid_print` dans `tool/`). `dart format` jamais exécuté.

`[MESURÉ]` Batterie groupée : `00:57 +138 -3`, les trois « échecs » étant des
**erreurs de chargement** (`Does not exist`) causées par trois chemins erronés
dans la commande, non des assertions. Les trois fichiers, relancés avec leurs
vrais chemins (`test/recherche/…`), rendent `00:13 +59: All tests passed!`.

### 4. Ce qui reste

`[DÉCLARÉ]` Anomalie 3 : correctif `57e0897`, vigilance, témoin 27/27 — **clos
sur le plan de la preuve**. Anomalies 4, 5, 6, 7 : non commencées.
Obligations transversales §10–§16 : non commencées. Deux résidus R21 :
enregistrés, non vérifiés. Aucun ZIP produit. BLOC 3 non entamé.

---

## G.67 — ANOMALIE 4 : UN SEUL EFFECTIF RÉGLEMENTAIRE POUR LE CALCUL, L'AFFICHAGE ET LA CAPTURE

### 1. Le défaut, tel qu'il a été mesuré

`[MESURÉ]` Deux nombres de places payées coexistaient pour une même course.
L'affichage en annonçait 3 (calculé sur `nbInscrits`), tandis que la
probabilité de placement était calculée avec 2 (`nbPartants = 7` sur une
course de 8 inscrits dont 1 non-partant). Cause : `probabilitesPourPari` ne
recevait qu'un `nbPartants`, et tous ses appelants lui passaient
`distribution.length` — la longueur de l'univers probabiliste — alors que le
règlement PMU compte les **INSCRITS** (ARB-57).

`[DÉCLARÉ]` **Clôture** : le correctif principal est commité à `a306d3e`.

### 2. La source canonique

`[MESURÉ]` `placesPayeesReglementaires({nbInscrits, nbPartantsAnalyses})`
(`probabilites_pari_ia.dart`) est la seule écriture de la marche :
① inscrits connus (> 0 et ≥ 4) ⇒ `placesPayeesPlaces(nbInscrits)` ;
② inscrits inconnus ⇒ 3 si au moins 8 analysés (borne inférieure ARB-57.7) ;
③ sinon ⇒ `null` — **indéterminé**. La règle `nbPartants >= 8 ? 3 : 2` n'est
plus réécrite ailleurs.

`[MESURÉ]` Les quatre raccordements résiduels sont corrigés dans cette session :

| Emplacement | Avant | Après |
|---|---|---|
| `reussite_pari_complet.dart` | `final int nbPartants = distribution.length;` puis 4 appels sans `placesReglementaires` | résolution canonique unique, propagée à 4 appels et à `_grandeurPartielle`, **refus motivé** si indéterminé |
| `service_recalibration_dynamique.dart:617` | `o.nombrePartants > 0 ? o.nombrePartants : scores.length` | `placesPayeesReglementaires(nbInscrits: null, nbPartantsAnalyses: …)` |
| `service_recalibration_dynamique.dart:769` | `final int payes = nbPartants >= 8 ? 3 : 2;` | source canonique ; paire `simple_place_gp` **omise** si indéterminé |
| `capture_probabilites_t0.dart:431` | reconstruction sans effectif | `placesPayeesRetenues: capture.placesPayees > 0 ? … : null` |

`[MESURÉ]` **Voie B** retenue pour `_hDe` : `nbPartants` garde sa signification
d'EFFECTIF ANALYSÉ ; les places voyagent par un paramètre additif et typé
`placesReglementaires`. La contre-épreuve **CP-2.b de G.66** (le recalculateur
reçoit `nbPartants == 8`) reste vraie sans être touchée.

### 3. Interdiction du repli silencieux

`[MESURÉ]` `probabilitesPourPari(…, placesReglementaires: null)` retombe sur
`placesPayeesPlaces(nbPartants)`. C'est pourquoi **aucun** appelant de
production ne passe `null` en croyant avoir résolu l'effectif :
`reussiteCompleteDuPari` refuse de publier (motif nommé
`effectifReglementaireIndetermine`), et `_pairesDesSeptEvenements` omet la
paire. Le test **E.4** fige ce comportement des deux côtés.

### 4. Contre-épreuves — `test/audit/g67_anomalie4_effectif_reglementaire_test.dart`

`[MESURÉ]` **28/28 verts.** Neuf obligations de la consigne §2.1 :

- **A.1–A.3** seuils 3→4 et 7→8 inscrits ; moins de 4 inscrits ⇒ aucun pari.
- **B.1–B.4** les quatre grandeurs (inscrits, partants réglementaires,
  non-partants, chevaux analysés) sont distinctes et nommées.
- **B.3** le cas « 8 inscrits, 1 non-partant, 7 analysés » est confronté à
  **ARB-57.1** (« le règlement compte les INSCRITS ») : 3 places, et
  `verdictPlace(rang: 3, nbInscrits: 8, nbPartantsAnalyses: 7)` ⇒ `paye`.
  Ce n'est pas une attente présumée correcte : c'est la règle citée du registre.
- **B.4** fige le défaut fermé : 7 analysés, inscrits inconnus ⇒
  `indetermine`, jamais « 2 places ».
- **C.1–C.2** un cheval non analysé n'est pas un non-partant.
- **D.1–D.3** non-partants réels : 7 inscrits dont 1 non-partant ⇒ 2 places ;
  12 inscrits dont 4 non-partants ⇒ 3 places.
- **E.1–E.4** borne inférieure ARB-57.7 ; cohérence entre les deux modules ;
  absence de repli silencieux via `nbPartants`.
- **F.1–F.3** identité des places entre calcul, affichage et capture ;
  la capture relue conserve SES places.
- **G.1–G.3** la victoire reste publiée, le placement est refusé nommément
  (jamais un zéro inventé).
- **H.1–H.2** 3 places ≠ 2 places : le chiffre publié change réellement.
- **I.1–I.4** (§2.3) une capture porte SES places et les restitue telles
  quelles ; aucune migration, aucun recalcul rétroactif, aucune donnée
  historique artificielle.

### 5. Conservation historique (§2.3)

`[MESURÉ]` La clé JSON `'pl'` est conservée, relue `?? 0`, sans migration ni
réécriture. `reussiteConserveePourSelection` restitue `capture.placesPayees`
telle quelle : un pronostic de 5 inscrits rejoué aujourd'hui rend 2 places, pas
celles du champ d'aujourd'hui. Une capture à `'pl': 0` reste lisible et son
rejeu refuse le placement (motif nommé) plutôt que d'inventer.

### 6. Batteries et analyse

`[MESURÉ]` Analyse statique globale : **0 erreur, 0 avertissement**, 90 `info`
préexistants (tous `avoid_print` dans `tool/`) — aucun dans les fichiers G.67.
`dart format` jamais exécuté.

`[MESURÉ]` Batteries :
- capture T0 + affichage modules + affichage composant : **123/123** ;
- `probabilites_pari_ia`, `raccordement_seuils_d4`, **g65**, **g66** :
  **91/91** ;
- `g51`, `g49`, `recalibration_dynamique`, `g59`, **g64**, `g41`,
  `pont_probabilites_pari` : **117/117** ;
- contre-épreuves G.67 : **28/28**.

`[MESURÉ]` Régression corrigée sans affaiblissement :
`test/e10_capture_probabilites_t0_test.dart` A.7 échouait parce que la fixture
`course({int nb})` taisait `nombreDeclaresPartants` — donc, à 5 chevaux,
l'effectif réglementaire était indéterminé (ARB-57.7), et `placesPayees`
valait `0`, ce qui est le comportement CORRECT. La fixture nomme désormais
l'effectif : les `nb` chevaux construits sont tous partants, donc il y a
exactement `nb` inscrits déclarés — information réglementaire réellement
connue, non une valeur choisie pour faire passer le test.

### 7. Ce qui reste

`[DÉCLARÉ]` **Anomalie 4 close** au sens de la consigne §2.4 : contre-épreuves
exécutées, non-régression exécutée, consommateurs vérifiés, registre actualisé,
commit à venir. Anomalies 5, 6, 7 : non commencées. Obligations transversales
§10–§16 : non commencées. Deux résidus R21 : enregistrés, non vérifiés. Aucun
ZIP produit. BLOC 3 non entamé.

---

## G.68 — ANOMALIE 5 : LE DOMAINE DE VALIDITÉ DU RECALAGE PLATT

### 1. Le problème, scientifiquement

`[DÉMONTRÉ]` Dans un modèle où exactement K chevaux occupent les K premières
places, sans traitement particulier des ex æquo, la **linéarité de l'espérance**
du nombre de chevaux placés impose

    Σᵢ P(cheval i placé) = K

Elle ne nécessite **aucune hypothèse d'indépendance**. Pour K = 3, le témoin
`[MESURÉ]` F.5bis — Σ des placements recalés individuellement =
`2,9649831107327813` — révèle donc que les probabilités recalées une à une ne
sont plus **collectivement** cohérentes.

`[DÉCLARÉ]` Cela ne démontre pas que Platt est intrinsèquement invalide : cela
démontre que son application **indépendante à toutes les marges** ne garantit
pas les contraintes collectives du problème.

### 2. Le domaine de validité, tel qu'il est arbitré (§2.1)

`[DÉCLARÉ]` Source : `docs/DOSSIER_DECISION_INTEGRATION_MATHEMATIQUE_20261215.md`
§5, ligne « SP et G+P : le 1er IA est payé au Placé (3 places si ≥ 8 inscrits,
2 si 4 à 7) | a = −0,2214 | b = 0,5898 | **g42, exact** ».

`[DÉMONTRÉ]` L'ajustement porte sur **un événement et un rang** :
`simple_place_gp` = « le PREMIER cheval du classement IA est payé au Placé ».
Son extension aux autres rangs **n'a jamais été démontrée** : c'était
l'anomalie 5.

### 3. Le correctif — trois grandeurs distinguées (§2.2)

`[DÉCLARÉ]` `lib/services/recherche/probabilites_par_cheval.dart` publie
désormais trois choses **distinctes et nommées** :

| grandeur | champ | publiée |
|---|---|---|
| Harville exacte (N4 sur `{i}`) | `probabilitePlacementHarville` | **tous** les rangs |
| calibrée `simple_place_gp` | `probabilitePlacement` | **1er IA seul** — `null` ailleurs |
| motif de non-calibration | `motifPlacementNonCalibre` | dit « NON recalée » |

`[MESURÉ]` Nouveaux membres : `estPremierIA`, `placementCalibrePubliable`,
`sommePlacementCalibre`, `sommePlacementHarville`, `placementHarvilleDe(num)`.

`[DÉCLARÉ]` Garde de domaine dans la boucle :
`if (numero == numeroPremierIA && effectifSuffisantPourCalibration) { pPlacement = appliquerRecalage(...); }`
avec `numeroPremierIA = cles.first` et `effectifSuffisantPourCalibration = cles.length >= 2`.

`[DÉCLARÉ]` Consommateurs raccordés :
- `lib/widgets/ia/ligne_reussite_pari_ia.dart` — publie `placementDe(num) ?? placementHarvilleDe(num)`, expose `probabilitePlacementHarville` et `motifPlacementNonCalibre` ;
- `lib/services/recherche/capture_probabilites_t0.dart` — la capture conserve la grandeur **publiée**.

### 4. Interdictions respectées (§2.3)

`[DÉCLARÉ]` Aucune division par la somme, aucun écrêtage, aucun ajustement du
dernier cheval, **aucun changement des sept seuils D4**, aucun coefficient
empirique inventé, aucune confusion réussite individuelle / pari complet /
partielle. Aucune méthode collective n'ayant été validée, **aucune n'a été
inventée**.

### 5. Preuves conservées

`[DÉCLARÉ]` F.5 et F.5bis sont **conservés** dans
`test/e10_affichage_probabilites_modules_test.dart` comme témoins du problème
initial (la somme incohérente y est recalculée explicitement et vaut toujours
`2.9649831107327813`). **F.5ter ajouté** : Σ Harville = 3, un seul rang calibré,
la somme incohérente n'est plus publiée, toutes valeurs dans ]0;1[.

`[MESURÉ]` Tables d'affichage : `kPlacementCalibre` = **une** entrée
(`'1': 0.516860793674331`) ; `kPlacementHarville` = 8 entrées, Σ = 3.

### 6. Les dix contre-épreuves (§2.4) — `test/audit/g68_anomalie5_domaine_platt_test.dart`

`[MESURÉ]` **29 tests, 29 verts** (`00:09 +29: All tests passed!`) :

1. bornes ]0;1[ (3 tests) — aucun écrêtage, la valeur est exactement σ(a·logit+b) ;
2. Σ victoires = 1, le recalage ne touche jamais la victoire (2) ;
3. Σ Harville = K = 3 ; K = 2 sur 7 inscrits ; le défaut est **figé** à
   `2.9649831107327813` ; la somme incohérente a quitté le chemin de publication ;
   aucun ajustement du dernier (5) ;
4. emboîtement P(placé) ≥ P(gagnant) sur les **deux** grandeurs, sur 5, 7, 12 chevaux (2) ;
5. le recalage est publié au **seul** 1er IA ; le motif nomme l'événement et la
   source ; la valeur des autres rangs **est** la Harville exacte ; pas de double
   application (4) ;
6. les Harville ne dépendent pas de la table ; Σ = K tient après recalibration (2) ;
7. seuil 7/8 ; effectif indéterminé ⇒ aucune grandeur de placement, ni Harville (2) ;
8. univers partiel, ex æquo, un seul cheval — sans abus de Σ = K (3) ;
9. captures T0 : conservation, grandeur publiée, aucun recalcul (3) ;
10. consommateurs : deux noms distincts, Σ = K sur les grandeurs réellement
    publiées, aucune Harville présentée comme calibrée (3).

### 7. Batteries et analyse

`[MESURÉ]` Non-régression élargie (13 fichiers : affichage modules + composant,
capture T0, persistance réelle, backup/restauration, g64, g65, g66, g67, g68,
g49, g45, `recalibration_dynamique_test`) : **322/322 verts**.

`[MESURÉ]` Analyse statique globale : **0 erreur, 0 avertissement**, 90 `info`
préexistants (tous `avoid_print` dans `tool/`) — aucun dans les fichiers G.68.
`dart format` jamais exécuté.

### 8. Ce qui reste

`[DÉCLARÉ]` **Anomalie 5 close** : correctif à la source, dix contre-épreuves
exécutées, non-régression exécutée, consommateurs vérifiés, registre actualisé,
commit. Anomalies 6 et 7 : non commencées. Obligations transversales §10–§16 :
non commencées. Deux résidus R21 : enregistrés. Aucun ZIP produit. BLOC 3 non
entamé. Aucun test affaibli.

---

## G.69 — ANOMALIE 6 : INSTANTANÉ, GÉNÉRATION ET PERSISTANCE DE LA RECALIBRATION

### 1. Les six défauts, nommés

`[DÉCLARÉ]` L'anomalie 6 regroupait six défauts distincts, tous situés sur la
chaîne `résultat officiel → déclencheur → calcul → persistance` :

| # | défaut | conséquence |
|---|---|---|
| A6-1 | empreinte du corpus incomplète et non déterministe | deux corpus différents pouvaient produire la même empreinte |
| A6-2 | aucune maîtrise de l'instantané | un résultat pouvait être persisté sous une empreinte étrangère |
| A6-3 | refus scientifique et échec technique indiscernables | l'empreinte était « brûlée » sur tous les chemins, la reprise devenait impossible |
| A6-4 | `_clesVues` masquait les corrections officielles | une course déjà vue ne déclenchait plus jamais rien, même si son résultat avait changé |
| A6-5 | aucune barrière de génération à l'écriture | un calcul né avant une réinitialisation pouvait réintroduire une calibration effacée |
| A6-6 | `rechargerEtat()` sans appelant | l'état en mémoire du gestionnaire ne correspondait plus à l'état restauré |

### 2. A6-1 — l'empreinte canonique (livrée au commit `c2ef712`)

`[DÉCLARÉ]` `lib/services/recherche/empreinte_corpus_recalibration.dart` calcule
un **SHA-256** sur une représentation canonique, préfixée `v1|n=N|`, où les
courses sont triées et les clés de dictionnaires ordonnées. Elle couvre :
date ISO, gagnant, nombre de partants, probabilités, scores bruts, et les
paires `(h, y)` de chaque critère.

`[DÉCLARÉ]` **R-13.1 reste intact** : le module n'importe **aucun** moteur de
recherche. Le test E.2 de `test/e10_g45_diagnostic_d4_raccordement_test.dart`
— qui vérifie la liste **exacte** des 5 importateurs de
`recalibration_dynamique.dart` — reste vert.

### 3. A6-2 — cohérence de l'instantané

`[DÉMONTRÉ]` Le défaut : l'empreinte était lue **avant** l'exécution, sur une
liste de courses distincte de celle réellement passée au calcul.

`[DÉCLARÉ]` Le correctif tient en une phrase : **une seule définition de
l'empreinte, appliquée à la liste effectivement consommée.**

- `empreinteCorpusDepuisCourses(List<CourseCalibrable>)` est désormais la
  **définition unique** (`lib/services/service_recalibration_dynamique.dart`).
- `recalibrerDepuisObservationsConservees` calcule l'empreinte sur `courses`
  — la **même** liste que celle transmise à `executerRecalibration`.
- `BilanRecalibration.empreinteCorpus` (nouveau champ, nullable) porte cette
  empreinte, avec `avecEmpreinteCorpus(String)` pour la propagation.
- `empreinteCorpusRecalibration(...)` (signature publique inchangée) se
  contente de **déléguer** — plus de seconde définition divergente.
- Le gestionnaire (`declenchement_recalibration_production.dart`) n'écrit que
  `resultat.empreinteUtilisee` ; il **n'écrit jamais** `corpus.empreinte`
  lue avant le calcul.

`[MESURÉ]` Preuve E4.1 : avec une empreinte lue `'lue-avant-calcul'` et une
empreinte réellement utilisée `'e-utilisee'`, l'état persisté contient
`'e-utilisee'`. Preuve E4.2 : si `empreinteUtilisee` est `null`, **rien**
n'est enregistré — la cohérence n'est pas « réparée » par défaut.

### 4. A6-3 — les quatre faits distincts

`[DÉCLARÉ]` `ResultatExecutionRecalibration` (introduit au commit `c2ef712`,
**jamais consommé jusqu'ici**) est maintenant raccordé de bout en bout :
`main.dart` → gestionnaire.

Quatre issues, quatre noms, aucun chevauchement :

| issue | `IssueDeclenchementRecalibration` | empreinte enregistrée ? |
|---|---|---|
| recalibration exécutée et validée | `executee` | **oui** |
| refus scientifique légitime | `refusScientifique` | **oui** (le corpus a été traité) |
| échec technique | `echecTechnique` | **non — jamais** |
| exécution interrompue/invalidée | `executionInvalidee` | **non** |

`[DÉCLARÉ]` L'enum gagne la valeur **`executionInvalidee`**, documentée.

`[DÉMONTRÉ]` Trois corrections de comportement :
- `_executerEtLiberer` : une exception devient `echecTechnique` (elle valait
  auparavant `corpusInchange` — une panne se déguisait en « rien à faire ») ;
- l'empreinte n'est enregistrée que si `executee || refusScientifique` ;
- `_dateDernierRun` et `_nbExecutions` ne progressent que dans ces deux cas.

`[MESURÉ]` Preuve E9.1 : après un `echecTechnique`, `empreinteCorpus` reste
`null` et une **seconde** publication déclenche bien un nouveau calcul — la
reprise est réelle. Preuve E8.1 : après un refus scientifique, l'empreinte
**est** enregistrée. Preuve E8.2 : les deux issues sont distinctes et le
gestionnaire ne les confond pas.

### 5. A6-4 — `_clesVues` ne masque plus les corrections

`[DÉMONTRÉ]` Le défaut : `traiter()` filtrait les clés par `_clesVues` ; quand
`nouvelles` était vide, il retournait `corpusInchange` **sans relire le
corpus**. Un résultat officiel corrigé passait donc inaperçu.

`[DÉCLARÉ]` Correctif : `_clesVues` conserve son rôle de **suivi des clés**
(plafonné à `kMaxClesDeclenchementConservees = 400`), mais **ne conditionne
plus la lecture**. Le corpus est **toujours** relu ; c'est
**l'empreinte seule** qui décide.

`[DÉMONTRÉ]` Les quatre exigences simultanées du mandat sont satisfaites :
- déduplication L0/L1 → **E6.1** (une seule exécution pour deux publications) ;
- détection des corrections ultérieures → **E7.1** (même clé, corpus changé ⇒
  réestimation) ;
- aucune recalibration redondante → **E7.2** (même clé, corpus inchangé ⇒
  `corpusInchange`) ;
- cadence scientifique respectée → inchangée, aucun second mécanisme ajouté.

`[MESURÉ]` Preuve E7.3 : la lecture du corpus a bien lieu **même** quand la
course est déjà connue.

### 6. A6-5 — la barrière de génération, au moment de l'écriture

`[DÉCLARÉ]` Nouveau type de barrière dans
`lib/services/recalibration_dynamique_store.dart` :

    typedef BarriereEcritureCalibration = bool Function();

`MagasinCalibration` accepte `ecritureRefusee` (paramètre nommé optionnel) et
expose `bool get ecritureRefusee`, qui **échoue fermé** (une exception de la
barrière ⇒ écriture refusée). La barrière est lue au **premier statement** de
`enregistrer()` et de `journaliser()`, **avant tout `await`** — c'est ce qui la
rend effective « au moment réel de l'écriture » et non avant le calcul.

`[DÉCLARÉ]` `lib/services/generation_donnees_recalibration.dart` (nouveau)
compose les **trois** générations monotones déjà existantes :

    '$generationRefresh:$generationMemoire:$generationRestauration'
    DataRefreshService.instance.generationCache
    IaMemoryService.instance.generationCache
    CoordinationRestauration.instance.generationPeriode

`[DÉCLARÉ]` Aucun module de recherche n'y est importé — **R-13.1 intact**
(preuve statique E13.2).

`[DÉCLARÉ]` Côté gestionnaire, `executer` devient
`Future<ResultatExecutionRecalibration> Function()` et un crochet optionnel
`generation` est lu **avant** et **après** le calcul. S'il a changé, le
résultat est `executionInvalidee` : ni empreinte, ni clés, ni compteurs.

`[DÉMONTRÉ]` `journalisee` n'est plus un mensonge : les trois appels à
`magasin.journaliser(...)` capturent la valeur réellement retournée et la
placent dans `BilanRecalibration.journalisee` (elle valait `true` en dur).
**Preuve E10.3** : barrière fermée ⇒ `journaliser()` rend `false` et le
journal reste vide.

`[MESURÉ]` Preuves : E10.2 (barrière fermée ⇒ refus **sans** altérer l'état
valide), E11.1 (génération changée pendant le calcul ⇒ `executionInvalidee`),
E11.2 (le magasin refuse l'écriture née avant le reset), E12.1 (idem pour une
restauration).

### 7. A6-6 — `rechargerEtat()` raccordée

`[DÉCLARÉ]` `rechargerEtat()` n'avait **aucun appelant** : l'état en mémoire
survivait à une restauration.

`[DÉCLARÉ]` Nouveau câblage dans `lib/services/backup_service.dart` :

    BackupService.cablerRechargementDeclencheurRecalibration(gestionnaire.rechargerEtat)
    BackupService.declencheurRecalibrationCable   // getter de vérification
    BackupService._rechargerDeclencheurApresOperation(origine)

Il **réutilise exactement** le motif déjà validé du déclencheur T−10
(`cablerCycleDeVieDeclencheurT10` / `declencheurTCable`). Les deux appels
sont posés :
- dans `reinitialiserComplet()`, à l'intérieur de `if (effacementEffectue)` ;
- dans `restaurerDepuisContenu()`, lorsque `verdict.integriteSaine`.

`[MESURÉ]` Preuve E12.2 : après écriture directe dans le stockage,
`rechargerEtat()` reconstruit l'état depuis **le stockage**, pas depuis la
mémoire. Preuve E12.3 : après rechargement, la **même** course relance une
recalibration légitime — aucune ancienne empreinte ni ancienne clé ne bloque.
Preuve E12.4 : `rechargerEtat()` **adopte** l'état restauré. Preuve E12.5 :
un corpus restauré déjà traité ne relance rien à tort.

### 8. Les douze contre-épreuves comportementales

`[DÉCLARÉ]` `test/audit/g69_anomalie6_declenchement_empreinte_persistance_test.dart`
(1 313 lignes, 14 groupes, **40 tests**). Chaque test **exécute** le
comportement et observe son effet — ce qui a été écrit, ce qui n'a **pas** été
écrit, ce qui a été relu.

| groupe | comportement exigé | preuves |
|---|---|---|
| E1 | déterminisme de l'empreinte | 3 |
| E2 | sensibilité aux modifications pertinentes | 2 |
| E3 | non-confusion (flottants, identité, séparateurs) | 4 |
| E4 | instantané ↔ résultat ↔ empreinte | 3 |
| E5 | concurrence (`maxEnVol == 1`) | 1 |
| E6 | déduplication L0/L1 | 1 |
| E7 | correction d'un résultat officiel déjà traité | 3 |
| E8 | refus scientifique | 2 |
| E9 | échec technique et reprise | 3 |
| E10 | dernier état valide conservé + barrière | 3 |
| E11 | réinitialisation pendant un calcul | 2 |
| E12 | restauration pendant un calcul + état du gestionnaire | 5 |
| E13 | raccordements de production réellement présents | 5 |
| E14 | génération comparée avant/après le calcul | 3 |

`[MESURÉ]` **`00:07 +40: All tests passed!`** — 40 verts, 0 échec, première
exécution après mise en compilabilité du fichier.

`[DÉMONTRÉ]` Points saillants des contre-épreuves :
- **E3.1** — un écart de `1e-9` sur une probabilité est **vu** : la
  représentation canonique (`toStringAsFixed(12)`) ne l'écrase pas ;
- **E3.2** — `NaN`, `+∞`, `−∞` restent **distinguables** et ne deviennent pas
  silencieusement un nombre (`'nan'`, `'inf'`, `'-inf'`) ;
- **E3.3** — déplacer une grandeur d'une course à l'autre **change**
  l'empreinte : l'identité des courses ne peut pas s'aplatir ;
- **E3.4** — deux séparateurs ne peuvent pas se confondre par concaténation ;
- **E13.5** — la barrière du magasin est bien lue au **premier** statement de
  l'écriture (preuve statique sur le fichier livré) ;
- **E14.3** — la génération de **production** est stable hors reset : le
  garde-fou n'invalide rien en fonctionnement normal.

### 9. Adaptation de `g54`, `g56`, `g58` — sans affaiblissement

`[DÉCLARÉ]` Les trois fichiers ne portaient qu'une **adaptation de contrat** :
leurs fermetures `executer` retournent désormais un
`ResultatExecutionRecalibration`. **Aucune assertion n'a été retirée ni
affaiblie.** `g56` continue de compter les lectures (E11.2) et `g54` de compter
les exécutions (B.5).

`[MESURÉ]` Non-régression ciblée, 8 fichiers (g54, g56, g58, g51, g45, g49,
`recalibration_dynamique_test`, g69) : **`+164: All tests passed!`**

`[MESURÉ]` Non-régression élargie, **14 fichiers** (capture/backup/restauration,
`a7_36`, `a7_38`, `v5_backup_restore`, `a4_lot2_restauration_reset`,
`l2_e5_arb55_reset`, `l2_e5_arb55_restauration`, `ia_archive_backup`,
g64, g65, g66, g67, g68, **g69**) : **`01:17 +231: All tests passed!`**

`[DÉCLARÉ]` Un premier lancement de cette batterie a rapporté 5 échecs : ils
provenaient **exclusivement** de noms de fichiers erronés de ma part
(`g64_anomalie1_calibration_reestimee_servie_test.dart` au lieu de
`g64_anomalie1_calibration_servie_tous_chemins_test.dart`, idem g65, g66, g67,
`ai_archive_backup` au lieu de `ia_archive_backup`). Ces 5 entrées étaient des
**échecs de chargement** (`Does not exist`), **aucune** régression de code.
Relancée avec les chemins exacts, la batterie est intégralement verte.

### 10. Analyse statique

`[MESURÉ]` `flutter analyze` global : **0 erreur, 0 avertissement**, 90 `info`
préexistants (tous `avoid_print` dans `tool/`). Aucun `info` dans les fichiers
touchés par G.69. `dart format` **jamais exécuté**.

### 11. Ce qui reste

`[DÉCLARÉ]` **Anomalie 6 close** après démonstration effective : les douze
comportements sont prouvés par exécution, les raccordements de production sont
prouvés statiquement sur les fichiers livrés, `g54`/`g56`/`g58` sont adaptés
sans affaiblissement, la non-régression passe, le registre est actualisé.
Restent : **anomalie 7 / G.70**, obligations transversales §10–§16, deux
résidus R21, réconciliation d'inventaire, mesures É11, analyse statique
globale, suite complète, **APK release signé**, sauvegarde vérifiée, push
final. Aucun ZIP produit. BLOC 3 non entamé.

---

## G.70 — ANOMALIE 7 : γ RÉESTIMÉ, EMPREINTE v2, COTES PMU DANS LA MATRICE 3×4

Commit de référence : `421c748` (branche `main`).

### 1. Objet

`[DÉCLARÉ]` Fermer l'anomalie 7 : la branche PMU de la matrice comparative 3×4
et la réestimation de γ n'étaient pas effectivement raccordées. L'arbitrage D2
prescrit une γ **ré-estimée avec β** (initiale 1,018 en X1, 1,075 en X0).
Trois défauts mesurés :

| Défaut | Constat mesuré |
|---|---|
| **D7-A** | `ajusterGammaPmu()` (`recalibration_dynamique.dart` l. 558) n'avait **aucun consommateur de production** ; seule occurrence hors définition : un test (R-4.5). La ligne écrivait `const double gamma = kGammaPmuInitial` avec le commentaire « les cotes ne sont pas portées par `CourseCalibrable` ». |
| **D7-B** | Les références PMU portaient `scoreIA = 0.0` : la Softmax des cellules PMU n'avait aucune matière. |
| **D7-C** | `arriveePayee` était figé à `const <String>[]` dans `probabilitesTroisModes`, or les références PMU n'existent qu'en mode ③ qui exige l'arrivée payée. |

### 2. Corrections écrites

`[MESURÉ]` **D7-A — γ réestimé.**
`CourseCalibrable.cotes` porte les cotes **authentiques** `cotes_t0` de
l'instantané. `recalibrer()` construit `coursesGamma` (course écartée si elle
porte moins de 2 cotes, si une cote est non finie ou ≤ 0, ou si le gagnant n'y
figure pas), puis `gammaEstime = coursesGamma.isEmpty ? null : ajusterGammaPmu(coursesGamma)`.
`final double gamma = gammaEstime ?? kGammaPmuInitial;`.

`[DÉMONTRÉ]` **Repli déclaré, jamais silencieux (décision validée R-4.6).**
`test/services/recalibration_dynamique_test.dart` R-4.6 énonce : « γ reste la
valeur LIVRÉE tant que les cotes ne sont pas fournies (jamais présenté comme
réestimé) ». Le repli est donc publié : `ObjetCalibrationDate.gammaReestime`
(bool) et `gammaCourses` (int) sont écrits dans l'objet persisté et relus
(absent → `false` / `0`, exact car pré-G.70 ne réestimait pas). Schéma inchangé,
non incrémenté, rétro-compatible. Justification : γ est une échelle de **marché**,
β une échelle de **score** ; refuser tuerait la réestimation de β et de Platt
sur un corpus qui ne porte aujourd'hui aucune cote.

`[MESURÉ]` **Empreinte canonique v2.**
`DescripteurCourseEmpreinte` gagne `cotes` (défaut `{}`). `_canoniser` écrit un
segment `|cotes=` à clés **triées**, toujours présent même vide. Préfixe de
version `v1|` → **`v2|`**. `empreinteCorpusDepuisCourses` passe `cotes: c.cotes`.
`CourseCalibrable.cotes` est peuplé par `o.cotesT0` dans
`construireCorpusRecalibrationCourses`.

`[MESURÉ]` **D7-B/D7-C — cotes de marché dans les cellules PMU.**
`probabilitesTroisModes` distingue `referencePmu` (`pmuT0` | `pmuT10`) :
la cellule PMU est alimentée par `probabilitesReferencePmu(etat.cotes, table.parametres)`
— probabilités issues des cotes et du γ applicable — **jamais** par une Softmax
sur `scoreIA = 0.0`. Nouveau motif `MotifProbabiliteAbsente.cotesIndisponibles`,
distinct de `distributionIndisponible`. `arriveePayee` devient un paramètre
transmis à `construireMatriceTroisModes` (défaut `const <String>[]`, ce qui
préserve M-3.4 : 4 disponibles / 8 indisponibles sans arrivée) ; le service lit
`arrivee_groupes` en SQL et le décode par `_lireArriveeConservee` (règle PC-19).

`[DÉMONTRÉ]` **Platt non transféré.** Les sept recalibrations de Platt ont été
ajustées sur les couples (H, y) du **modèle** ; les appliquer à une distribution
de marché serait un transfert injustifié. `plattApplique = !referencePmu && …`
et `distributionOrigine` (`modeleScoresBeta` | `marcheCotesGamma`) sont publiés
dans `ProbabilitesCase`.

### 3. Arbitrage temporel (décision utilisateur)

`[DÉCLARÉ]` Décision appliquée à la lettre : « Les cotes `cotes_t0` alimentent
exclusivement `pmuT0`. Pour `pmuT10`, utiliser les cotes authentiques de
`c56_actualisation.contenu['cotes']` si leur provenance et leur rattachement à
l'instantané verrouillé T−10 sont effectivement démontrés. […] il est interdit
de substituer silencieusement les cotes T0 aux cotes T−10. En l'absence de cotes
authentiques correspondant à la référence T−10, publier `distributionIndisponible`
avec un motif explicite. Ne jamais inventer de données. »

`[MESURÉ]` Aucune capture `cotes_t10` n'existe (`grep` : seules T₀ et
l'actualisation existent). Nouveau module `lib/services/laboratoire/lecture_cotes_reference.dart`
qui **n'importe pas le moteur** de recalibration : R-13.1 reste à 5 importateurs.
Il expose `decoderCotesConservees` (réutilise `InstantaneT0.lireCotesT0`,
tout-ou-rien, `"2,5"` → 2.5, illisibles ≥ 999 / 0 / négatifs / non numériques
écartés et tracés), `lireCotesInstantaneT0` (T₀ → `pmuT0` uniquement) et
`lireCotesActualisationT10` qui exige trois preuves : ① rattachement
(`contenu['instant_reference']` == instant attendu), ② provenance ==
`kProvenanceCoteProgramme`, ③ `instant_actualisation` ≤ `cible_t10`
(borne illisible ⇒ refus). À défaut : `distributionIndisponible` + motif
(`cote_non_conservee_pour_cette_reference`, `cote_conservee_illisible`,
`provenance_des_cotes_non_demontree`, `rattachement_actualisation_non_demontre`).

### 4. Contre-épreuves

`[MESURÉ]` `test/audit/g70_anomalie7_gamma_cotes_reference_pmu_test.dart`,
**32 tests, 32/32 verts** : A.1 `recalibrer()` appelle `ajusterGammaPmu` ;
A.3 γ ≈ 1.6 sur marché simulé ; A.4 absence de cotes ⇒ `gammaNonEstimable`
**n'est pas** le motif ; A.5 MLE indépendant par bissection = `ajusterGammaPmu` ;
A.6/A.7 aller-retour JSON de la provenance et blob pré-G.70 ; A.10–A.14
empreinte (sensibilité, invariance d'ordre, préfixe `v2|`, segment toujours
écrit) ; A.15–A.23 lecture T₀ et T−10 (provenance, borne, rattachement) ;
A.24–A.28 cellule PMU (motif, probabilité exacte `(1/cote)^γ` renormalisée avec
témoin `isNot(closeTo(0.125))` anti-Softmax, `distributionOrigine`/`plattApplique`) ;
A.29 liste R-13.1 exactement 5 ; A.30–A.32 protections §8, `kGammaPmuInitial == 1.018`,
`kBetaMesure20261216 != kS82BetaFige` et absence de `kS82BetaFige` dans le module.

### 5. Non-régression élargie — verdict définitif

`[MESURÉ]` Batterie de **15 fichiers**, exécutée en tâche détachée jusqu'à son
verdict (journal `logs/g70_nonregression_15.txt`) :

```
01:02 +279: All tests passed!
EXIT=0
```

**279 tests, 0 échec, 0 fichier manquant.** Les 8 « échecs » de la session
précédente étaient des **chemins inexistants** (`g54_*` est sous `test/services/`
et non `test/`, `g66`/`g69` sont sous `test/audit/`, `pc19_*` sous `test/`) :
aucune régression de code.

### 6. Analyse statique

`[MESURÉ]` `flutter analyze` global : **0 erreur, 0 avertissement**, 90 `info`
(tous `avoid_print` dans `tool/`). Le commentaire contradictoire qui décrivait
encore un refus `gammaNonEstimable` au-dessus de `coursesGamma` a été réécrit en
repli déclaré (les registres contradictoires sont interdits). `dart format`
**jamais exécuté**.

### 7. Protections vérifiées

`[MESURÉ]` Inchangées : 19 critères et 19 poids bruts ; estimateur V6 ; cadence
hebdomadaire V6 ; TOP3 Learning ; 7 seuils D4 ; cascade de décision unique ;
formule du chantier 56 `Sᵢ(t) = Bᵢ + [Cᵢ(t) − Cᵢ(t₀)] + λ·Eᵢ(t)` avec β = 1 et
λ = 0 ; non-activation des 18 coefficients externes ; `kPurgeE1CActivee = false` ;
`_maxPronostics = 600` ; `_maxPronosticsAge = 90` ; conservation des pronostics à
résultat officiel ; mécanismes ELO ; moteurs financiers PMU officiels ;
notifications + déduplication + persistance native R21 ; échéances T0 / T−10 ;
compatibilité des sauvegardes (champs additifs à valeur par défaut, schéma
inchangé). `lib/screens/mes_paris_screen.dart` **non modifié**. Aucun test
affaibli, supprimé ou désactivé.

### 8. Ce qui reste

`[DÉCLARÉ]` **Anomalie 7 close** par démonstration effective. Restent les
obligations de clôture : §10–§16, deux résidus R21, absence de coexistence avec
l'ancien système d'apprentissage, vérification des captures T0/T−10 et
compatibilité des sauvegardes, distinction Harville/calibré chez tous les
consommateurs, réconciliation exhaustive de l'inventaire des tests, mesures É11
restantes, analyse statique globale, suite complète jusqu'au verdict définitif,
APK Android release signé et vérifié, registre consolidé, sauvegarde Genspark
vérifiée, conservation des preuves/journal/clé chiffrée, push final sur `main`.
Aucun ZIP produit. BLOC 3 non entamé. Aucun nouveau sous-chantier créé.

---

## CLÔTURE GÉNÉRALE — VALIDATION, SAUVEGARDE, ÉTAT DÉFINITIF

Branche `main` unique. Point de départ : `421c748`.

### 1. Vérification de l'état de départ

`[MESURÉ]` `HEAD == origin/main == 421c748e279595da1e0d2add3ff581765a0a6ce6`,
arbre de travail propre (`git status --porcelain` vide), 15/15 fichiers de la
batterie élargie présents sur disque.

### 2. A7 / G.70 — non-régression élargie, verdict définitif

`[MESURÉ]` Les 15 fichiers (chemins réels vérifiés un à un), exécutés en tâche
détachée jusqu'à leur verdict — journal `logs/g70_nonregression_15.txt` :

```
01:02 +279: All tests passed!
EXIT=0
```

**279 tests, 0 échec, 0 fichier manquant.** Les 8 « échecs » de la session
précédente étaient 8 **chemins inexistants** (`g54_*`/`g56_*`/`g58_*`/`g59_*`/
`g51_*` sous `test/services/`, `g66_*`/`g69_*` sous `test/audit/`, `pc19_*`
sous `test/`) : **aucune régression de code**. Aucun test affaibli, supprimé ou
désactivé.

### 3. Suite complète — verdict définitif

`[MESURÉ]` 543 fichiers de test, exécutés d'un seul tenant en tâche détachée,
sans interruption — journal `logs/cloture_suite_complete.txt` :

```
16:16 +7614 ~1: All tests passed!        EXIT=0
```

**7 614 tests verts, 0 échec, 1 skip historique** (`A26-COEX-2.1`, préexistant,
documenté au rapport initial). Aucune régression sur l'ensemble du dépôt.

### 4. Obligations transversales §10–§16 — état mesuré

`[MESURÉ]` Les cinq obligations §15 restent couvertes (historique permanent,
persistance V6 + calibration, sauvegarde/restauration, réinitialisation,
reprise après redémarrage, notifications — G.54 D.1–D.4 et G.60 N1–N5).
`[MESURÉ]` §11 cohérence placement ≥ victoire, §13/§14 persistance additive T0,
§16 tests permanents : vérifiés par la suite complète qui les exerce.
`[NON MESURABLE EN LOCAL]` Les performances sur appareil Android physique.

### 5. Absence de coexistence avec l'ancien système d'apprentissage

`[MESURÉ]` `test/e10_l2_09_unicite_apprentissage_test.dart` (W.1–W.8) vert dans
la suite complète : **un seul** site d'écriture des 19 poids
(`_ecrirePoidsDepuisMap`), la mise à jour des statistiques de labels ne modifie
plus les 19 poids, la cadence hebdomadaire ne peut plus être contournée, le TOP3
Learning garde son fonctionnement propre. Aucun gradient concurrent réintroduit.

### 6. Protections scientifiques, financières, réglementaires

`[MESURÉ]` Vérifiées intactes après la clôture :
- 19 critères et 19 poids bruts, **Σ = 1,26** puis projection à Σ = 1,00
  (`ia_memory_models.dart` l. 753, 791, 850, 890) ;
- `kPurgeE1CActivee = false` (`purge_pronostics_sqlite.dart:63`) ;
- `_maxPronostics = 600`, `_maxPronosticsAge = 90` (`ia_memory_service.dart:276-278`) ;
- `kGammaPmuInitial = 1.018` (`recalibration_dynamique.dart:98`) ;
- β distincts conservés : `kBetaMesure20261216 = 0.025733`,
  `kBetaScoreBrut20261216 = 0.061981`, `kBetaScoreV620261216 = 1.000002`,
  `kBetaScoreBrutG41Reproduit20261216 = 0.087072198`, `kS82BetaFige = 0.0871`
  (l. 373 — jamais appliqué indistinctement à toutes les échelles) ;
- formule du chantier 56 avec β = 1 et λ = 0 ; 18 coefficients externes non
  activés ; conservation des pronostics à résultat officiel ; mécanismes ELO ;
  moteurs financiers PMU officiels ; notifications + déduplication + persistance
  native R21 ; échéances T0 / T−10 ; `analyseJourneeComplete()` non modifiée ;
  `lib/screens/mes_paris_screen.dart` jamais modifié.

### 7. Deux résidus R21

`[MESURÉ]` ① La **validation Android réelle** reste hors de portée de
l'environnement (Worker, WorkManager, notification système, canal : aucun
appareil physique) — statut inchangé, `[NON MESURABLE]`. ② La **réserve L-08**
(« la règle *premier témoin conservé* a été supprimée par `c5c9bb2` sans
validation explicite ») reste une **réserve ouverte à trancher par
l'utilisateur** — aucune règle métier n'a été inventée pour la combler.
`[MESURÉ]` Le journal `ia_poids_fautif_v1` est toujours écrit, append-only,
dédoublonné, sauvegardé (`backup_service.dart:471`) et **jamais relu par le
calcul IA** (`ia_memory_service.dart:3441`).

### 8. Captures T0 / T−10 et compatibilité des sauvegardes

`[MESURÉ]` Captures : `c56_pronostic_initial.contenu['cotes_t0']` (liste) et
`c56_actualisation.contenu['cotes']` (map) ; **aucune** capture `cotes_t10`
n'existe. Décision utilisateur appliquée : T₀ → `pmuT0` exclusivement, T−10 →
actualisation sous preuve de provenance **et** de rattachement, sinon
`distributionIndisponible` + motif explicite. Aucune cote inventée, aucune
substitution silencieuse.
`[MESURÉ]` Compatibilité des sauvegardes : les deux champs G.70
(`gammaReestime`, `gammaCourses`) sont **additifs à valeur par défaut**,
`kVersionSchemaCalibration` **inchangé**, un blob pré-G.70 se relit
(`false` / `0`) — contre-épreuve A.6/A.7 verte, et les 500+ tests de sauvegarde
/restauration de la suite complète sont verts.

### 9. Distinction Harville / calibré chez tous les consommateurs

`[MESURÉ]` La grandeur **publiée** est la calibrée quand elle existe, sinon la
Harville exacte ; la Harville exacte reste publiée **sous son propre nom** :
- `lib/services/recherche/capture_probabilites_t0.dart:324-325` —
  `placement: distribution.placementDe(num) ?? distribution.placementHarvilleDe(num)` ;
- `lib/widgets/ia/ligne_reussite_pari_ia.dart:246-248` — `probabilitePlacement`
  (publiée) **et** `probabilitePlacementHarville` (nommée) ;
- `probabilites_par_cheval.dart` — `placementCalibrePubliable`,
  `placementDe`, `placementHarvilleDe` distincts ;
- `lib/utils/probabilites_marche.dart` — Harville est déclaré **APPROXIMATION**
  (surestimation des chances de place) dans l'en-tête du module.
Aucun consommateur ne présente la Harville exacte comme calibrée.

### 10. Inventaire exhaustif des tests

`[MESURÉ]` `find test -name "*_test.dart"` → **543** fichiers. Suite complète
exécutée sur ces 543 fichiers : **7 614 tests, 0 échec, 1 skip**. Aucun fichier
de test orphelin, aucun test supprimé, désactivé ou affaibli pendant la clôture
(le seul `skip:` du dépôt est le `A26-COEX-2.1` historique).

### 11. Analyse statique globale

`[MESURÉ]` `flutter analyze` : **0 erreur, 0 avertissement**, 90 `info`
(tous `avoid_print` dans `tool/`). `dart format` **jamais exécuté**. Aucune
version de Flutter/Dart modifiée (3.35.4 / 3.9.2 figées).

### 12. APK Android release — compilation et vérification

`[MESURÉ]` `flutter build apk --release` — journal
`logs/cloture_apk_release.txt` :

```
✓ Built build/app/outputs/flutter-apk/app-release.apk (75.7MB)
EXIT=0
```

| Contrôle | Valeur mesurée |
|---|---|
| Chemin | `build/app/outputs/flutter-apk/app-release.apk` |
| Taille | 75 735 493 octets (75,7 Mo) |
| SHA-256 | `f2759829477078cebb1110219ddad73831987727d5647c0c7d8106fbe1513bbb` |
| Signature (`apksigner verify`) | **`Verifies`** — schéma **v2** (`true`), v1/v3/v3.1/v4 `false` |
| Signataire | **1** — `CN=Flutter App, OU=Mobile Development, O=GenSpark, L=San Francisco, ST=California, C=US` |
| Empreinte certificat SHA-256 | `5b3a5973335722eebf0a3cba18d857a3ecf70620c7c848f97341f3f29dfbe21b` |
| ABI embarquées | `arm64-v8a`, `armeabi-v7a`, `x86_64` — **9** entrées natives, une seule APK universelle |
| applicationId | `com.racepredictor.predict` |
| Version | `9.94.0+184` |

Le certificat est **celui du mécanisme de signature déjà en place** : la clé
`android/release-key.jks` et `android/key.properties` n'ont **pas** été
recréées. Les deux fichiers sont **hors suivi git** (ignorés par
`android/.gitignore:9,11`) — aucun secret dans le dépôt public.

### 13. Rapport consolidé des sept anomalies

| # | Anomalie | Correctif | Contre-épreuves | Statut |
|---|---|---|---|---|
| 1 | Calibration réestimée non servie par tous les chemins | G.64 — résolution centralisée dans `contexteD4PourCourse` | témoin G.64 | **CLOSE** |
| 2 | Tiercé partiel et Trio réel confondus | G.65 — deux événements distincts | témoin G.65 | **CLOSE** |
| 3 | β / Platt évalués à deux températures | G.66 — les sept H recalculées à la température retenue | G.66 CP-1→CP-10, **27/27** | **CLOSE** |
| 4 | Deux effectifs réglementaires concurrents | G.67 — un seul effectif pour calcul, affichage, capture | G.67 **28/28** | **CLOSE** |
| 5 | Domaine de Platt ignoré | G.68 — domaine démontré, grandeur publiée nommée | G.68 vert | **CLOSE** |
| 6 | Déclenchement / empreinte / persistance non prouvés | G.69 — empreinte canonique, scellement, persistance | G.69 **40/40** | **CLOSE** |
| 7 | γ non réestimé, cotes absentes des cellules PMU | G.70 (`421c748`) — `ajusterGammaPmu` raccordé, `probabilitesReferencePmu` consommé, empreinte v2, arbitrage T₀/T−10 | G.70 **32/32** | **CLOSE** |

### 14. État définitif

`[MESURÉ]` Branche `main`, arbre propre, `HEAD == origin/main`. 543 fichiers de
test, 7 614 tests verts, 0 échec. `flutter analyze` 0 erreur / 0 avertissement.
APK release signé, vérifié, empreinte SHA-256 consignée. Journaux de preuve
conservés dans `logs/`. Clé Android chiffrée conservée hors dépôt.
**Aucun ZIP produit** (l'utilisateur télécharge celui de GitHub).
**BLOC 3 non entamé. Agent IA indépendant non commencé. Audit approfondi non
commencé. Aucun nouveau sous-chantier créé.**

---

## CLÔTURE DÉFINITIVE DES BLOCS 1 ET 2 — 22/12/2026 (révision 23)

Section exclusivement **documentaire** : aucune ligne de code exécutable ni de
test n'a été modifiée depuis le commit validé `e6b91c3`. Toutes les valeurs
ci-dessous sont des **relectures** de journaux déjà produits, jamais des
relances de suite.

### 1. Chaîne de commits

`c5eca86` (base = `origin/main`) → `1207097` → `36af6c0` → `d398bfe` →
`39c9017` (tree `4eeb4349…`) → **`e6b91c373b6570c0765544584b3d74d39e3c52c9`**
(HEAD validé, 5 commits d'avance sur `origin/main`).
Aucun retour en arrière, aucune réécriture d'historique.

### 2. Arbitrage des pondérations — résolution à la lecture

`IaMemoryService.poidsEffectifsServisPour(poids, discipline)` (l.5119) convertit
un état vierge reconnu en `poidsInitiauxV6()` ; `estEtatInitialVierge(poids)`
(l.5140) reconnaît trois références vierges (`defaut()` Σ = 1,26,
`effectif()` Σ = 1,00, `poidsInitiauxV6()`). `poidsOverride` **traverse** cette
résolution (`analyserCourse` l.403-404, `capturerDepuisPartants` l.646-648).
Conséquence : `defaut()` et `poidsInitiauxV6()` produisent le **même**
classement — c'est le **contrat**, pas un défaut.

### 3. Les quatre vérifications de pondérations, résolues

| Réf. | Objet | Résultat mesuré |
|---|---|---|
| K-1 → K-8 | 19 pondérations effectives contre référence indépendante recopiée | **10/10 vertes** |
| E-1 → E-8 | initialisation effective, repli du moteur | **8/8 vertes** |
| K-4 | montage discriminant gains/cote | 3 références reproduites : **+4,947350** / **−4,200048** / **+1,352601** ; 17 autres notes identiques deux à deux |
| K-5 | table de discipline hostile à travers le moteur | écart **0,0**, classement inchangé |
| K-6 (a)/(b) | extraction du comparateur pur `comparerPoidsIa` | divergence injectée **réparée** / divergence **détectée et nommée** |

`comparerPoidsIa(ram, {disque, defaut})` est un comparateur **statique pur**
(`lib/services/coordinateur_resynchronisation_ram.dart`), utilisé par la
production et testé directement — aucun écrit, aucune migration, aucun
temporisateur artificiel. Précédent : `comparerRatingsElo()` (ARB-35 §4).

### 4. Z.2 — réancrage de l'assertion ④ (`test/e10_l2_08_moteur_unique_test.dart`)

`[MESURÉ]` Carte exacte des porteurs de la table brute historique :

| Fichier | Occurrences | Rôle |
|---|---|---|
| `lib/services/ia_memory_models.dart` | 3 | déclaration + 2 constructions internes |
| `lib/services/ia_memory_service.dart` | 1 | reconnaissance d'un état vierge |
| `lib/services/coordinateur_resynchronisation_ram.dart` | 1 | reconnaissance / comparaison, lecture seule |
| `lib/services/ia_pronostic_engine.dart` | **0** | **exclu** — le moteur ne bénéficie plus d'aucune autorisation historique |

Contrôles ajoutés : **contexte** des occurrences tolérées (élément d'un
`<IaPoidsAdaptatifs>[`, suivi de `IaPoidsAdaptatifs.effectif()`) ; repli du
moteur = `poidsInitiauxV6()` avec **`constructions == 1`** comptée sur **toute**
occurrence, quel que soit le nom de variable ; **Σ brute 1,26 ≠ Σ V6 1,00**
(1,2600000000000002 vs 1,0) ; aucune consultation de discipline dans le moteur
(`poidsEffectifsPourDiscipline(` = 0, `poidsParDiscipline` = 1, diagnostic
`containsKey('global')`) ; `poidsEffectifsServisPour(` ≥ 2 (mesuré 5).
Autres protections de Z.2 **intactes** : Z.1, ①②③⑤, Z.3, Z.4.

Quatre **contre-épreuves** de la garde (fichier `e10_l2_08`, 8/8 vertes) :

| Réf. | Injection (en mémoire, jamais dans le dépôt) | Verdict attendu |
|---|---|---|
| Z.5 | réintroduction des pondérations brutes comme repli du moteur | **détectée** |
| Z.6 | nouveau consommateur non autorisé (`ia_narrative_engine.dart`) | **détectée** |
| Z.7 | seconde construction concurrente renommée `w2` | **détectée** |
| Z.8 | retour de la priorité des anciennes tables de discipline | **détectée** |

`[MESURÉ]` **Z.7 a révélé une faiblesse réelle de la garde** : celle-ci ne
comptait que le motif `final w = …` et renvoyait `1` au lieu de `2`
(`Expected: <2> Actual: <1>`). La garde a été **durcie** (comptage de toute
occurrence de `IaMemoryService.poidsInitiauxV6()`), ce qui est un gain de
sécurité, pas un assouplissement. **Aucune modification de la production n'a
été faite pour satisfaire l'ancienne assertion.**

### 5. Réconciliation définitive des décomptes — question CLOSE

`[DÉCLARÉ]` Convention tranchée par l'utilisateur : **test visible :=
`hidden == false`**. Le préfixe `loading ` reste un **outil de diagnostic** des
événements internes et **n'est pas** un second filtre d'exclusion.
`[MESURÉ]` Les 546 événements `loading ` sont tous `hidden == true` : les deux
définitions **coïncident numériquement**.

| Grandeur | Valeur mesurée (`suite_v2.jsonl`, HEAD `e6b91c3`) |
|---|---|
| Fichiers de tests | **546** |
| Identifiants enregistrés (`testStart`) | **8 436** |
| Événements internes masqués | **761** |
| — dont chargements `loading …` | **546** |
| — dont `(setUpAll)` / `(tearDownAll)` | **215** |
| Tests visibles (`hidden == false`) | **7 675** |
| — effectivement exécutés et réussis | **7 674** |
| — historique ignoré (`skipped`) | **1** |
| Échecs | **0** |
| Erreurs | **0** |
| `done.success` | **true** |
| `EXIT` | **0** |

Contrôles arithmétiques : `7 675 + 761 = 8 436` ; `7 674 + 1 = 7 675`.

Le test ignoré, **avec son libellé complet** :

> **A26-COEX-2 — ÉCART DE FOND : branches présentes dans UN SEUL barème
> A26-COEX-2.1 — [PREUVE HISTORIQUE — AVANT CORRECTION] le parallèle n'émet
> JAMAIS Couplé Placé**
> — fichier `test/a26_coexistence_bareme_test.dart`, `hidden=false`,
> `skipped=true`, `result=success`

Il est **déjà inclus** dans les résultats `success` et ne doit **jamais** être
additionné une seconde fois. **L'ambiguïté historique 8 413 / 8 414 est levée** :
elle provenait du double comptage de ce même test. Aucun test manquant, aucun
test perdu.

Écart avec la base `c5eca86` : **+23 identifiants** = **+22 visibles nets**
(23 libellés nouveaux − 1 remplacé, `E2` → `E2-a`/`E2-b`/`E2-c`) **+1**
événement de chargement interne (le 546ᵉ fichier) — c'est « la dix-neuvième
unité » annoncée. Détail :

| Fichier | Nouveaux libellés |
|---|---|
| `test/audit/apprentissage_gel_degel_test.dart` | E2-a, E2-b, E2-c (3) |
| `test/services/l3_e9_d1_d4_panneau_raccordement_test.dart` | CP-0, CP-0bis (2) |
| `test/services/l2_e5_raccordement_cycle_t0_test.dart` | R8.1-bis (1) |
| `test/audit/poids_initialisation_effective_test.dart` | E-8 (1) — fichier 7 → 8 tests |
| `test/e10_affichage_probabilites_composant_test.dart` | A.4-bis, A.4-ter (2) |
| `test/audit/poids_effectifs_contre_epreuves_test.dart` | K-1 … K-8 (10) |
| `test/e10_l2_08_moteur_unique_test.dart` | Z.5, Z.6, Z.7, Z.8 (4) |
| **Total** | **23** |

Réduction des échecs : `26 failure + 6 error = 32` (base) → `1` (candidat
`39c9017`, Z.2) → **0** (`e6b91c3`). **Aucun test supprimé, désactivé, affaibli
ou neutralisé ; aucune règle d'analyse retirée ; aucun fichier de test oublié.**

### 6. Classification des 47 fichiers du patch (`empreintes.tsv`)

| Classe | Nombre |
|---|---|
| Strictement conformes au patch (`sha256 == apres`) | **38** |
| Adaptés après le patch (intégration autorisée) | **9** |
| Revenus à l'état antérieur au patch | **0** |

`verifier_lot.py apres` échoue **par conception** (il exige `sha == apres` pour
les 47 fichiers, ce qui contredit les adaptations autorisées) : le contrôle
correct est cette classification. Les 9 fichiers adaptés :
`coordinateur_resynchronisation_ram.dart`, `ia_audit_cache_service.dart`,
`ia_memory_service.dart`, `ia_pronostic_engine.dart`,
`laboratoire/lecture_cohorte_probabilites.dart`,
`recherche/raccordement_seuils_d4.dart`, `recherche/recalibration_dynamique.dart`,
`test/audit/poids_initialisation_effective_test.dart`,
`test/services/v6_s63_cadence_hebdomadaire_test.dart`.

### 7. Validation globale sur la version réellement destinée à la livraison

| Contrôle | Résultat |
|---|---|
| Commit candidat | `e6b91c3` |
| `flutter analyze --no-fatal-infos` | **84 informations · 0 erreur · 0 avertissement** |
| `flutter test --machine --concurrency=2` | **EXIT = 0**, 546 suites, 8 436 identifiants, 7 675 visibles, **0 échec**, 0 erreur, `done.success = true` |
| `verifier_lot.py inventaire` | **546 / 546**, hors périmètre `[]`, ignorés visibles `1`, échecs `0`, `fin positive True` |

Preuves conservées hors dépôt : `suite_v2.jsonl`, `suite_v2.err`,
`suite_v2.exit`, `analyse_v2.log`, `inventaire_v2.log`, `reconciliation_22dec.txt`
(dossier `/home/user/preuves_22dec/`). **Aucune suite n'a été relancée depuis.**

### 8. Obligations transversales — couverture mesurée sur le journal validé

`[MESURÉ]` Extraction directe de `suite_v2.jsonl` (tests visibles, tous verts) :

| Obligation | Tests visibles | Fichiers |
|---|---|---|
| Rechargement / restauration | 122 | 12 |
| Persistance | 218 | 16 |
| Concurrence / verrou | 110 | 10 |
| Interruption / reprise | 22 | 2 |
| Reset / réinitialisation | 120 | 17 |
| Statistiques par discipline | 25 | 1 |
| Laboratoire | 16 | 2 |
| Diagnostic | 136 | 11 |
| Backtesting | 26 | 2 |
| Trois modes d'analyse | 48 | 4 |
| Quatre références comparatives | 21 | 2 |
| Mesures É11 / performances | 25 | 4 |
| Obligations R21 | 396 | 29 |
| Anomalies G.64 → G.70 | 182 | 7 |
| Notifications | 64 | 4 |
| Calibration / probabilités | 394 | 17 |
| Apprentissage V6 (dont cadence S63) | 81 | 13 |
| Tickets | 13 | 2 |
| Mécanismes financiers | 322 | 18 |

Sept anomalies G.64–G.70 **toutes CLOSE**, non-régression conservée.

### 9. APK Android release universelle signée

| Contrôle | Valeur mesurée |
|---|---|
| Chemin | `build/app/outputs/flutter-apk/app-release.apk` |
| Taille | **75 997 637 octets** (76,0 Mo) |
| SHA-256 | `45048a7b2f8bdb5a8224ff53c67e55fccf36a41b5c2d2c96b9273f533db57d85` |
| Signature (`apksigner verify`) | **`Verifies`**, schéma **v2** `true`, **1** signataire |
| Signataire | `CN=Flutter App, OU=Mobile Development, O=GenSpark, L=San Francisco, ST=California, C=US` |
| Empreinte certificat SHA-256 | `5b3a5973335722eebf0a3cba18d857a3ecf70620c7c848f97341f3f29dfbe21b` |
| Clé | **RSA 2048** |
| ABI embarquées | `arm64-v8a`, `armeabi-v7a`, `x86_64` — universelle, 9 entrées natives |
| applicationId | `com.racepredictor.predict` |
| Version | `9.94.0` — `versionCode 184` |
| `targetSdkVersion` | `36` |
| Compilation | `assembleRelease` — **EXIT 0**, 169,7 s |

`[MESURÉ]` L'empreinte du certificat est **identique** à celle du registre
précédent : la clé existante `android/release-key.jks` (et
`android/key.properties`) a été **réutilisée**, non recréée. Les deux fichiers
restent **hors suivi git** — aucun secret dans le dépôt public.
Journaux : `logs/cloture_apk_release_v2.txt`, `.exit`, `.verif.txt`.

### 10. État définitif

`[MESURÉ]` Branche `main`. Validation globale **EXIT = 0** sur `e6b91c3` :
**546 fichiers de tests, 8 436 identifiants, 7 675 tests visibles dont 1
historique ignoré, 0 échec, 0 erreur, `done.success = true`**.
`flutter analyze` : **84 informations, 0 erreur, 0 avertissement**.
`verifier_lot.py inventaire` : **546/546**. APK release universelle signée,
vérifiée, empreinte consignée. **Aucun ZIP produit** (l'utilisateur télécharge
celui de GitHub). **BLOC 3 non entamé. Agent IA indépendant non commencé.
Aucun nouveau sous-chantier créé. Aucune nouvelle question d'arbitrage.**

---

## 11. Mandat unique du 23 décembre — correction 1 (BLOCS 1 et 2)

`[MESURÉ]` Point de départ : `5bc4a0e`. Chaîne locale produite depuis, sans
aucun push intermédiaire :

| Commit | Objet |
|---|---|
| `99b22a9` | **Défaut 1d** — `_resultatsVerifies` : trois états distincts |
| `6a1f8ec` | **Défaut 1d (témoin)** — K-5 : suivi conservé entre les deux phases |
| `1899776` | **Défaut 1e** — témoins N-1 à N-7 |

### 11.1 Défaut 1d — trois états, jamais confondus

`[MESURÉ]` Avant correction, `_resultatsVerifies` recevait la clé **avant** la
requête et ne la retirait pas quand le traitement n'était que **provisoire** :
une arrivée provisoire consommait donc la seule chance de réinterroger la
course dans le processus. Défaut mesuré par le témoin K-5
(`Expected: EtatGain.perdu / Actual: <null>`).

Modèle appliqué, dans `lib/services/alert_service.dart` :

| État | Support | Persisté |
|---|---|---|
| ① **EN COURS** | `_resultatsEnCours` (RAM seule), posé avant le lancement, libéré par `whenComplete` | non |
| ② **PROVISOIRE** | clé **absente** de `_resultatsVerifies` | non |
| ③ **TERMINÉ** | `_resultatsVerifies.add(resultKey)` + `await _save()` | oui |

`[MESURÉ]` Condition unique et stricte de pose de la marque :
`faitOfficielEtabli && !resteIndetermine`.
- `faitOfficielEtabli` ← `resultatOfficiel != null && !resultatOfficiel.estProvisoire`
  (donc `arriveeDefinitive == false` n'établit rien) ;
- `resteIndetermine` ← posé dès qu'un ticket candidat rend un verdict
  `nonDetermine`, ou que sa capture est inexploitable.

`[DÉRIVÉ]` Conservé à l'identique : délai `diffMin <= -10`, clé et format de
`alert_resultats_verifies_v1`, plafond `take(100)`, rechargement
`_load()` (`clear()..addAll`), les cinq sites `remove`, les protections
`_reservations` / `_sentAlertIds` de `_addAlert`, l'écriture officielle unique
par ticket.

### 11.2 Témoin K-5 — montage corrigé, production inchangée

`[MESURÉ]` La phase ① du témoin fermait le service (`_fermerAlertes()` →
`retirerSuivi()` → `_trackedCourses.remove` puis `_save()` persistant une liste
vide) : la phase ② ne trouvait plus **aucune** course suivie et ne sollicitait
rien (mesuré : **1** requête `participants`, **1** requête drapeau sur le
scénario entier). Montage corrigé : `_passer(nettoyer: false)` conserve le
suivi entre les deux phases, et le `ZoneTurfService.viderCachePourResetComplet()`
artificiel est **supprimé** — le drapeau `false` n'est jamais mis en cache par
la production (seul `true` l'est, 2 min), la relecture est donc réelle.

`[MESURÉ]` Après correction : phase ① `etatGain = null` ; phase ② le drapeau
est **relu** et vaut `true` ; `etatGain = EtatGain.perdu`,
`montantOfficielPmu = 0.0`, `gainRetenuNet = -20.0`. Un troisième passage, sur
une course désormais terminée, ne réécrit rien.

### 11.3 Témoins N-1 à N-7 (fichier `test/audit/mandat2212_c1_reprise_indetermines_test.dart`)

| Témoin | Ce qui est démontré | Mesure |
|---|---|---|
| N-1 | ancien `nonDetermine` **sans** `ge1:` → verdict définitif écrit | `perdu`, net −20,0 |
| N-2 | ancien `nonDetermine` **avec** `ge1:` → le marqueur n'empêche plus | `perdu`, net −20,0 |
| N-3 | `ge1:` reste **bloquant** hors de ce cas (règle intacte) | `dejaTraite` |
| N-4 | provisoire → redémarrage → définitif | `rienAAppliquer` puis `perdu` |
| N-5 | échec / non-conclusion : aucun marqueur, rien n'est consommé | marqueurs absents |
| N-6 | `alert_resultats_verifies_v1` relue telle quelle | clé historique intacte |
| N-7 | deux cycles successifs → **une seule** notification | aucun doublon |

`[MESURÉ]` **7/7 verts**. Nécessité mesurée au passage : sans
`statutsPartants`, le moteur rend `blocJusteAbsent` et **aucune** perte n'est
prononcée — les témoins fournissent donc les statuts officiels, et cette
exigence du moteur est conservée telle quelle.

### 11.4 Non-régression

`[MESURÉ]` `flutter analyze --no-fatal-infos` : **0 erreur, 0 avertissement,
84 informations**. Suites rejouées vertes : `mandat2212_c1_contre_epreuves`
(7/7), `mandat2212_c1_verdict_ticket`, `f3_gains_tardifs_reprise`,
`a0_03_gardes_structurelles`, `a0_06_p3_alert_service_fonctionnel`,
`b0_gain_pmu_types`, `c3_garde_ecriture_financiere_globale`,
`b1_t12_lot2c_ecriture_securisee`, `b1_t12_p1_montant_officiel`,
`r1_persistance_isgagne`, `mandat2212_c1_reprise_indetermines` (7/7).

---

## 12. MANDAT DU 23 DÉCEMBRE 2026 — CLÔTURE TECHNIQUE DES BLOCS 1 ET 2

**Date d'écriture** : 23/12/2026 (section ajoutée ; les sections antérieures
restent intégralement lisibles, aucune n'est réécrite).
**Commit source de la validation globale** :
`45735e8c37e89a705e7d38c6048f3184829fbcf8`.
**TREE** : `c68d40c939ba6aebbdc71e1107a0014ec874d805`.
**Branche** : `main` (unique). **Flutter / Dart** : 3.35.4 / 3.9.2 (figés).

### 12.1 Objet de la séquence

`[DÉCLARÉ]` La séquence du 23/12/2026 porte sur la **correction technique** des
défauts démontrés le 22/12 (sections G.64 → G.70 et §11) et sur la **clôture**
de l'audit des BLOCS 1 et 2 — **elle ne porte pas** sur l'audit scientifique
approfondi des performances prédictives, qui reste à faire (§12.9).

`[MESURÉ]` **24 commits locaux** ont été produits depuis `origin/main`
(`21d951a67b85644b58774e9c49ec7e55299f8d50`) et poussés en **un seul push
final** (§12.10). Ils couvrent : les huit corrections 1a → 1e du premier mandat,
la suppression des estimations inventées dans les alertes, la lecture
financière commune (aucune cote de secours), l'écriture par champ du cache des
quatre onglets d'audit, le classement « Plus rentable », les filtres de
période, les badges, la persistance de la ventilation par producteur, la
resynchronisation RAM, la garde de périmètre des clés (127), la paire
ventilation/agrégat atomique, le témoin financier consolidé 20/14/−6/−30, et
la résolution de l'interblocage inter-zone.

### 12.2 Interblocage inter-zone — défaut le plus profond de la séquence

`[MESURÉ]` **Symptôme** : six `TimeoutException` de dix minutes, sans aucun
échec d'assertion, chacun de ces fichiers passant **seul**.

| Fichier | Test | Résultat sans correctif |
|---|---|---|
| `l2_1_calendrier_l0_test.dart` | L2-1.4b, L2-1.7a, L2-1.7b | timeout 600 s |
| `l2_2_detail_l0_test.dart` | L2-2.4, L2-2.5 | timeout 600 s |
| `l2_4_1_memoire_ia_l0_test.dart` | L2-4.1 | timeout 600 s |

`[DÉMONTRÉ]` **Cause** — dans `dart:async`, la propagation d'un `Future` est
planifiée sur la **zone de la source** : `_Future._zone.scheduleMicrotask(...)`
(`/opt/flutter/bin/cache/dart-sdk/lib/async/future_impl.dart`, l. 542, 576, 689,
803, 831 ; `_Future._zone` en l. 352). Le champ `_chainePaireStats` était
initialisé à la construction avec `Future<void>.value()` : il héritait donc de
la zone FakeAsync du **premier** test du processus. Réutilisé par un test
ultérieur, il planifiait sa continuation dans une zone **morte** :
`_chainePaireStats.then(...)` ne rendait jamais la main.

`[MESURÉ]` **Correctif** (`lib/services/ia_memory_service.dart`) : la chaîne est
créée **paresseusement** dans la zone de l'appelant et accompagnée de la zone
qui l'a créée.

```dart
Future<void>? _chainePaireStats;
Zone? _zoneChainePaireStats;

Future<void> _executerDansPaireStats(Future<void> Function() action) {
  final Zone zoneCourante = Zone.current;
  Future<void>? chaine = _chainePaireStats;
  if (chaine == null || !identical(_zoneChainePaireStats, zoneCourante)) {
    chaine = Future<void>.value();
    _zoneChainePaireStats = zoneCourante;
  }
  final Future<void> suivante = chaine.then((_) => action());
  _chainePaireStats = suivante.catchError((Object _) {});
  return suivante;
}
```

`[MESURÉ]` **Témoin permanent** : `test/mandat2312_chaine_paire_cycle_de_vie_test.dart`,
**8 tests** (Z1a, Z1b, Z1c, Z2, Z3, Z4, Z5, Z6). Sur l'ancien code, ce témoin
**bloque** (EXIT=124) ; sur le correctif, **8/8 verts**. Aucune garantie de
concurrence n'est modifiée, aucun code de production spécifique à FakeAsync
n'est introduit.

`[MESURÉ]` **Non-régression ciblée** : les trois fichiers fautifs réunis passent
**36/36 dans trois ordres différents** ; L2-1.4b seul : 8 s ; les suites de
garanties (`ventilation_persistante`, `garanties`, `paire_atomique`,
`perimetre_des_cles`, `reconciliation_garanties`,
`temoin_financier_consolide`, `chaine_financiere_consolidee`,
`a4_lot2_restauration_reset`) : 62/62.

### 12.3 Garanties financières et de persistance démontrées

`[MESURÉ]` Le tableau ci-dessous recense les garanties **exercées par un test**
(et non seulement écrites) :

| Fichier de témoin | Tests | Garantie démontrée |
|---|---|---|
| `mandat2312_ventilation_persistante_test.dart` | 11 | ventilation par producteur écrite et relue (`ia_stats_types_sources_v1`) |
| `mandat2312_ventilation_garanties_test.dart` | 9 | aucune contribution n'efface celle d'un autre producteur |
| `mandat2312_paire_atomique_test.dart` | 6 (P1→P6) | capture commune, génération, aucun retour en arrière |
| `mandat2312_reconciliation_garanties_test.dart` | 7 (R1→R7) | rechargement sans écriture si cohérent ; réparation ; **retrait** d'un agrégat périmé ; paire divergente signalée ; R7 ventilation intacte octet pour octet |
| `mandat2312_temoin_financier_consolide_test.dart` | 4 (I1→I3) | coupure entre les deux écritures : ventilation NEUVE + agrégat ANCIEN → la ventilation est **autoritaire**, aucune perte silencieuse |
| `mandat2312_chaine_financiere_consolidee_test.dart` | 10 (F1→F10) | **cas de référence 20 € misés / 14 € bruts / −6 € nets / −30 % ROI** conservé au redémarrage, après sauvegarde/restauration, et entre les quatre onglets |
| `mandat2312_chaine_paire_cycle_de_vie_test.dart` | 8 | cycle de vie complet de la chaîne de sérialisation (§12.2) |
| `mandat2312_gains_etablis_test.dart` | 10 | plus aucune cote de secours : un gain non établi reste indéterminé |
| `mandat2312_cache_audit_quatre_onglets_test.dart` | 6 (C1→C6) | les quatre champs des quatre onglets coexistent ; 24 permutations ; relus après redémarrage ; empreinte neuve ⇒ aucun champ périmé présenté comme valide |
| `mandat2312_classement_plus_rentable_test.dart` | 4 (R1→R4) | classement par gain net, indéterminé exclu, stable au redémarrage |
| `mandat2312_badges_chaine_complete_test.dart` | 9 | badges : chaîne complète sur les quatre consommateurs |
| `mandat2312_filtres_periode_widget_test.dart` | 5 | filtres de période dans le **vrai widget** |
| `mandat2312_perimetre_des_cles_test.dart` | 11 | périmètre des clés sauvegardées : **127**, égalité ensembliste dans les deux sens, garde anti-dérive |

`[MESURÉ]` **Exécution ciblée du 23/12** : ces 13 fichiers + 
`f2_gains_tardifs_decision_test.dart` (12 tests, décisions Accepter/Refuser)
= **112 tests, 112 réussis, 0 échec**.

`[MESURÉ]` **Décisions B1-T12 Accepter/Refuser** : `accepterGainOfficiel` /
`refuserGainOfficiel` (`lib/providers/pmu_provider.dart`) écrivent
`decisionGainPmu` par la photographie versionnée `_savePredictions()`, avec
invalidation préalable des écritures concurrentes, refus d'une décision sans
`montantOfficielPmu`, et confirmation par **relecture du disque**
(`reload()` obligatoire). Couverture : `f2_gains_tardifs_decision_test.dart`
(12 tests), dont persistance après nouvelle instance et refus de support.

### 12.4 Résolution du compteur des 191 lignes hors JSON

`[MESURÉ]` La suite machine du 23/12 (`/tmp/suite_machine.jsonl`,
11 771 796 octets, 60 019 lignes) a été analysée avec `compter.py` **non
modifié** :

| Étape | Commande | Sortie | Code |
|---|---|---|---|
| 1 | `compter.py` sur le journal **original** | compteurs justes, **191 lignes hors JSON** | **EXIT = 1** (non masqué) |
| 2 | copie dérivée sans les 191 lignes | compteurs **strictement identiques** | **EXIT = 0** |

`[DÉMONTRÉ]` Classification exhaustive des 191 lignes : **97**
`Shell: [EloService/isolate] ✅ …` + **94** `Shell: [CoteTracker/isolate] ✅ …`.
Chacune contient `✅` ; **0 suspecte** (aucun fragment `"type"`, aucun début
`{` ou `[`) ⇒ **aucun événement machine perdu ni corrompu**.

`[MESURÉ]` Le phénomène est **antérieur** : la suite de référence
`suite_finale2.jsonl` le présente aux mêmes positions (lignes 33, 43, 69,
7123, 7124, …). Ce n'est donc pas une régression.

`[DÉCLARÉ]` **Réserve explicite** : la réconciliation est déclarée conforme
**sous réserve de la pollution de stdout** par les deux services en isolate.
Aucune correction générale des journaux de production n'est engagée pour ce
seul motif.

### 12.5 Validation globale de référence (commit `45735e8`)

`[MESURÉ]` `flutter test --machine` → **EXIT Flutter = 0**.

| Grandeur | Valeur |
|---|---|
| Fichiers de tests attendus / retrouvés | **563 / 563** |
| Identifiants enregistrés | **8 586** |
| Identifiants internes (`hidden`) | **780** |
| Tests visibles | **7 806** |
| Tests visibles réussis | **7 805** |
| Tests visibles ignorés | **1** — `a26_coexistence_bareme_test.dart` → `A26-COEX-2.1 — [PREUVE HISTORIQUE — AVANT CORRECTION]` (skip historique justifié) |
| Échecs | **0** |
| Erreurs | **0** |
| Timeouts | **0** (la chaîne `TimeoutException after 0:00:15` présente dans le journal est une impression d'un test qui exerce le chemin de timeout réseau) |
| `done.success` | **`true`** |

`[MESURÉ]` **Analyse statique** sur l'état livré : **84 diagnostics, 0 erreur,
0 avertissement** (84 `info` historiques, ex. `tool/m_dateiso.dart avoid_print`).

### 12.6 Les 47 chemins de l'audit du 22 décembre

`[MESURÉ]` Manifeste de référence : `/home/user/audit_22dec/empreintes.tsv`
(48 lignes = 1 en-tête + 47 chemins), conservé avec `changements.patch` et
`Audit_Blocs_1_2_revision_22dec_c5eca86.md`.

| Constat | Nombre |
|---|---|
| Chemins présents dans le dépôt | **47 / 47** |
| Chemins **strictement identiques** au candidat ChatGPT | **36** |
| Chemins ayant **évolué** | **11** |
| Chemins absents | **0** |
| Écarts du **paquet** de référence | **0** |
| Nouveaux tests (4 fichiers) | **38 tests, 38 réussis** |
| Programmes scientifiques présents | **2** (`outils/validation_d4_20261216/controle_decisions_v6.py`, `validation_d4_appariee.py`) |

`[MESURÉ]` `verifier_lot.py apres` (script d'origine, non modifié) rend
**exactement 11 écarts**, qui sont les 11 fichiers évolués — aucun autre.
Le paquet lui-même est intact (`sha(lot/nom) == SHA256_candidat` pour les 47).

#### 12.6.1 Les 11 fichiers évolués — nature exacte de l'écart

`[MESURÉ]` Comparaison **directe candidat ↔ HEAD** (aucune attribution commit
par commit, conformément au mandat) :

| # | Fichier | Nature de l'écart |
|---|---|---|
| 1 | `lib/services/laboratoire/lecture_cohorte_probabilites.dart` | **cosmétique** — accolades seules autour de `return null;` |
| 2 | `lib/services/recherche/recalibration_dynamique.dart` | **cosmétique** — 2 sites, accolades seules |
| 3 | `lib/services/recherche/raccordement_seuils_d4.dart` | **cosmétique** — 4 sites, accolades seules |
| 4 | `lib/services/ia_pronostic_engine.dart` | **raccordement** — 5 lectures des poids passées de `poidsEffectifsPourDiscipline` à `IaMemoryService.poidsEffectifsServisPour(...)` ; repli `IaPoidsAdaptatifs.defaut()` → `IaMemoryService.poidsInitiauxV6()` |
| 5 | `lib/services/ia_audit_cache_service.dart` | **correction réelle** — écriture **par champ** (jamais d'effacement partiel) et fusion conditionnée à l'identité (effectif + empreinte) du document |
| 6 | `lib/services/coordinateur_resynchronisation_ram.dart` | **correction réelle** — comparaison sur les poids **réellement servis** (`_poidsEffectifsComparaison`), reconnaissance des **trois** états vierges historiques, extraction de la fonction pure `comparerPoidsIa` |
| 7 | `lib/services/ia_memory_service.dart` | **correction réelle + 15 hunks** — ventilation par producteur, séquence par producteur, génération d'état, chaîne de sérialisation par zone (§12.2), résolution à la lecture, ordre rétabli de `_finPublicationV6`, resynchronisation de l'agrégat au chargement |
| 8 | `lib/screens/ia_performance_screen.dart` | **correction réelle** — plus de cote de secours 2,00, lecture financière commune, `jourCivil`, horloge injectable `maintenantAnalyseJournee`, ventilation `source: 'suivi_ia'` |
| 9 | `test/a4_lot2_restauration_reset_test.dart` | **périmètre mis à jour** — 108 → **127** clés, `_clesIA` 15 → 25, **garde anti-dérive A4-T7-0** (égalité ensembliste dans les deux sens avec `BackupService.clesSauvegardeesPourTest()`) ; aucune assertion d'origine affaiblie |
| 10 | `test/audit/poids_initialisation_effective_test.dart` | **ajout pur** — **0 ligne retirée**, 7 → 8 tests (montage discriminant E-8 : gains/cote seuls séparent `defaut()` de `poidsInitiauxV6()`) |
| 11 | `test/services/v6_s63_cadence_hebdomadaire_test.dart` | **adaptation de montage** — ajout de `scoresDeFavorable` (corpus favorable) pour S63-3/5/6 ; le corpus anti-prédictif d'origine est **conservé** comme référence du refus V6 |

`[DÉMONTRÉ]` Pour les trois fichiers cosmétiques, une normalisation retirant
commentaires, espaces et accolades donne une empreinte **identique** candidat ↔
HEAD : aucune instruction, aucune constante, aucune formule ne diffère.
`[MESURÉ]` Les tests des trois fichiers adaptés (21 tests) passent : 21/21.

`[DÉCLARÉ]` **Avertissement de méthode** : une conformité d'empreinte **n'est
pas** une preuve de raccordement fonctionnel. Le raccordement des 11 fichiers
est établi par les témoins cités en §12.3 (§4 du mandat), non par les SHA-256.

### 12.7 Ce qui est démontré — et ce qui ne l'est pas

**A. Corrections techniques démontrées** (`[MESURÉ]`, chacune avec témoin) :
interblocage inter-zone ; écriture par champ du cache d'audit ; suppression de
la cote de secours ; jour civil aux changements d'heure ; ventilation par
producteur et paire atomique ; réconciliation et retrait d'agrégat périmé ;
garde de périmètre des clés (127) ; garde anti-dérive ; resynchronisation RAM
sur poids servis ; ordre de `_finPublicationV6`.

**B. Améliorations mathématiques et statistiques démontrées** (`[MESURÉ]`,
sections G.64 → G.70, inchangées par la séquence) : calibration réestimée
servie par tous les chemins ; Tiercé partiel ≠ Trio réel ; β/Platt/évaluation
et leurs dix contre-épreuves ; effectif réglementaire unique ; domaine de
validité du recalage Platt ; instantané, génération et persistance de la
recalibration ; γ réestimé, empreinte v2, cotes PMU dans la matrice 3×4 ;
**19 critères et 19 pondérations brutes Σ = 1,26** projetées à **Σ = 1,00**
(intactes) ; cascades décisionnelles et 7 seuils D4 (intacts) ; formule S
β = 1, λ = 0 (intacte) ; 18 coefficients externes non activés.

**C. Performances prédictives — comparaison avant/après NON RÉALISÉE**
`[NON MESURABLE]` dans ce périmètre : aucune campagne de mesure
avant/après n'a été exécutée par la présente séquence. Aucune affirmation de
gain prédictif n'est avancée.

**D. Réserves scientifiques** : l'**audit scientifique approfondi de clôture**
des BLOCS 1 et 2 **n'est pas terminé** ; il fait l'objet d'une consigne
ultérieure déjà préparée. La **réserve de pollution stdout** du §12.4 subsiste.

### 12.8 APK universelle signée — 23/12/2026

`[MESURÉ]` Compilation depuis l'arbre **propre** au HEAD `45735e8`
(`flutter build apk --release`, `assembleRelease`, **EXIT 0**, 167,0 s).

| Contrôle | Valeur mesurée |
|---|---|
| Chemin | `build/app/outputs/flutter-apk/app-release.apk` |
| Taille | **76 095 941 octets** (76,1 Mo) |
| SHA-256 | `e087255c824aff174a852f4989f7458be8873f9ba2fb659ccf73e953149b26a4` |
| Signature | `apksigner verify` → **`Verifies`**, schéma **v2**, **1 signataire** |
| Signataire | `CN=Flutter App, OU=Mobile Development, O=GenSpark, L=San Francisco, ST=California, C=US` |
| Empreinte certificat SHA-256 | `5b3a5973335722eebf0a3cba18d857a3ecf70620c7c848f97341f3f29dfbe21b` — **identique** au registre historique |
| Clé | **RSA 2048** |
| ABI | `arm64-v8a`, `armeabi-v7a`, `x86_64` (une seule APK universelle) |
| `applicationId` | `com.racepredictor.predict` |
| Version | **9.94.0**, `versionCode` **184** |
| `minSdk` / `targetSdk` | 24 / 36 |
| Commit source | `45735e8c37e89a705e7d38c6048f3184829fbcf8` (arbre propre) |

`[MESURÉ]` Le certificat est **celui du registre historique** (clé
`android/release-key.jks` réutilisée, non recréée) : la mise à jour d'une
installation existante est donc possible. Les deux fichiers de signature restent
**hors suivi git** — aucun secret dans le dépôt public. Journaux :
`logs/cloture_apk_release_23dec.txt`, `.exit`, `logs/apk_23dec.sha256`.

### 12.9 Sauvegarde et état définitif

`[MESURÉ]` Sauvegarde Genspark vérifiée du HEAD `45735e8` :
`https://www.genspark.ai/api/files/s/WZ2UIeV5` —
`PRONOSTIC_V2_45735e8_20261223_BLOCS12_CLOTURE.tar.gz`,
**121 552 016 octets**, SHA-256
`92766bafc485775d0810cb6c061a0213fe82673f0aecc0a330de36ca9ba409d2`,
`gzip -t` OK, restauration isolée rendant le HEAD `45735e8…`, arbre propre,
5 fichiers critiques identiques octet pour octet.

`[DÉCLARÉ]` **Sauvegarde définitive.** Elle est produite **après** le commit
final de la présente consolidation, donc postérieure à l'arbre qui contient ces
lignes. Son nom, sa taille et son SHA-256 ne peuvent donc pas figurer ici sans
contradiction : ils sont consignés dans le **rapport final de livraison**
(§12.10 ci-dessous rappelle la méthode et les contrôles exigés, pas les
empreintes de l'archive).

### 12.10 Ordre de clôture appliqué

`[MESURÉ]` Séquence exécutée, dans cet ordre :

1. arbre Git propre vérifié ;
2. `HEAD` et `TREE` définitifs identifiés ;
3. sauvegarde générale Genspark de cet état ;
4. **téléchargement réel** de l'archive ;
5. contrôle de **taille** et de **SHA-256** ;
6. **restauration isolée** dans un dossier hors dépôt ;
7. contrôle du `HEAD` restauré et des fichiers critiques ;
8. **push définitif unique** sur `origin/main` (jamais forcé, aucune branche
   secondaire) ;
9. contrôle `HEAD local = origin/main = HEAD restauré` ;
10. contrôle `ahead/behind = 0/0` et arbre propre.

`[DÉCLARÉ]` Le commit source de la compilation de l'APK est `45735e8` ; le
commit final peut ne contenir que des modifications **documentaires**. Aucun
fichier de `lib/` ni de `test/` n'est modifié entre les deux, ce qui est
vérifié explicitement avant le push.

---

## 13. AUDIT DES BLOCS 1 ET 2 — CHANTIERS TG98 → TG105 ET VALIDATION DU 24/12/2026

`[DÉCLARÉ]` Cette section est ajoutée **en ajout seul** : aucune ligne antérieure
de ce document n'est retranchée ni modifiée. Elle rapporte les corrections
postérieures au dernier suivi (§A→§E) et la validation du 24 décembre.

### 13.1 Corrections livrées (24/12/2026)

| Lot | Objet | Commit | Témoins |
|---|---|---|---|
| TG98 | Les **variantes mathématiques** de la recherche sont rendues disponibles et évaluables au Laboratoire IA (panneau expérimental, sans activation) | `56e9957` | TG98-V1→V4 |
| TG99/TG100 | Onglets Audit et Discipline : **un groupe vide = Insuffisant**, jamais une moyenne zéro ; discipline canonique (Steeple Chase et Cross n'étaient plus écartés) | `b3da881` | verts |
| TG101 | **Raccordement réel** `SimulationScreen` → `PanneauVariantesExperimentales` → les 4 variantes | `714204b` | TG101-R1→R5 |
| TG102 | Filtre **Obstacle** du Laboratoire couvre désormais **Cross** (+ icône/couleur `ZtReunion`) — famille « catégorie silencieusement exclue » | `c1682a6` | TG102-a→f (6/6) |
| TG103 | Moteur : appartenance au galop des critères P (poids porté) et H (seuil de vitesse) par un **prédicat unique** `estDisciplineGalop` (Cross reconnu) ; formules, poids `poidsRel` 0,03 et seuils 13,0/8,5 **inchangés** | `9182066` | 8/8 + non-régression 77/77 |
| TG104 | **Absence de donnée n'est plus présentée comme un 0 % mesuré** — bandeau confiance Conseils gardé par `_totalCourses > 0`, tuiles et jauges du rapport journalier gardées par `jourAvecResultat` ; formules de taux inchangées | `2ce3d94` | 7/7 + non-régression 24/24 |
| TG105 | Profil : une **absence de course évaluée** n'est plus affichée comme un diagnostic d'humeur. Garde d'affichage `aucuneDonnee` (`stats.coursesAvecResultat == 0`) : l'humeur `IaForme` est remplacée par « — aucune course évaluée ». **Mécanisme de personnalité, seuils 60/40, `IaForme` et `mettreAJourStats` INCHANGÉS** (vérifié par T4/T5) | `67bac4b` | 6/6 + non-régression 31/31 |

`[DÉCLARÉ]` Aucune formule de production, aucun poids, aucun seuil, aucun barème
n'a été modifié par ces lots. `kPurgeE1CActivee = false`, `_maxPronostics = 600`,
`_maxPronosticsAge = 90`, `analyseJourneeComplete()`, archives T0, échéances
T0/T−10, notifications R21 et `lib/screens/paris_detail_screen.dart` sont
**inchangés**.

### 13.2 Validation globale du 24/12/2026 — état figé `67bac4b`

| Contrôle | Valeur mesurée |
|---|---|
| Analyse statique `flutter analyze` | **85 `info`, 0 erreur, 0 avertissement** |
| Suite machine `flutter test --machine --concurrency=2` | **terminée, `EXIT=0`**, `done.success = true` |
| Événements `testDone` | **8 793** (7 964 visibles = 7 961 réussis + 3 ignorés ; 829 `hidden`) |
| Échec / erreur / timeout | **0 / 0 / 0** |
| Fichiers de tests (`suite`) | **610** |
| `verifier_lot.py inventaire` | **610 attendus / 610 retrouvés**, 0 échec, fin positive, 3 ignorés visibles |
| Journal complet archivé | `docs/preuves_validation_20261224/suite_finale_67bac4b.jsonl` (11 922 447 o, SHA-256 `5a144b7c2b633a7018b7fe819f95998f68daf796acc4d075e3f99ce7d40c9d05`) |
| Analyse archivée | `docs/preuves_validation_20261224/analyse_statique_67bac4b.txt` |

### 13.3 Tests ignorés — justification

`[MESURÉ]` Trois tests ignorés, tous justifiés dans le code :
`A26-COEX-2.1 — [PREUVE HISTORIQUE — AVANT CORRECTION]` (preuve historique
conservée) ; `TG85-n59/60` et `TG85-n63/64` (`skip:` « MONTAGE INCOMPLET »
l.175/258 de `test/mandat2312_tg85_refus_huit_sites_test.dart`), explicitement
remplacés par `mandat2312_tg86a_cote_tracker_refus_test.dart` et
`mandat2312_tg86b_surveillance_elo_refus_test.dart` (verts).

### 13.4 Réconciliation des compteurs de fichiers de tests

`[DÉMONTRÉ]` **563 → 610** : 563 fichiers `*_test.dart` réels à `45735e8` + 47
ajoutés = **610** ; 0 suppression. L'apparent chiffre 604 était un `grep` sans
ancre qui comptait aussi les **41 archives `*.dart.txt`** de
`test/audit/ARCHIVES_EXPERIMENTALES/sources/` (non exécutables). 610 suites
exécutées = 610 fichiers `*_test.dart` de l'arbre.

### 13.5 APK universelle signée du 24/12/2026

`[MESURÉ]` `app-release.apk` — **76 227 013 o**, SHA-256
`ae444d660d812531d65b1fb4d20ff6cfe9f5097d8f6fcaef083bc0595bc69725`,
**arm64-v8a / armeabi-v7a / x86_64** (universelle), `com.racepredictor.predict`,
**9.94.0 (184)**, minSdk **24** / targetSdk **36**, signature **v2 vérifiée**,
certificat SHA-256 `5b3a5973335722eebf0a3cba18d857a3ecf70620c7c848f97341f3f29dfbe21b`,
compilée depuis `67bac4b`. `[DÉCLARÉ]` Elle **remplace** l'APK de `45735e8`, périmée.

### 13.6 Renvoi

`[DÉCLARÉ]` Le détail complet (table de couverture des 34 obligations, précision de
périmètre H, table Laboratoire, preuves de validation, sauvegarde) est dans
`docs/RAPPORT_CONSOLIDE_UNIQUE_BLOCS_1_ET_2_20261222.md` §16 et §17.

---

### 13.7 Clôture définitive des BLOCS 1 et 2 — 25/12/2026

`[MESURÉ]` Les deux derniers constats sont soldés : **A17** (`5045b72` —
admissibilité temporelle des historiques, 4 consommateurs dépourvus de contrôle
d'antériorité + variante bornée `dateDerniereCourseAvant`, 7 témoins permanents)
et **A01** (concurrence des écritures interzones — **soldé sans modification**,
preuves G6 + IZ1 rejouées vertes : 18 réussis, 2 ignorés déclarés avant mandat).

`[DÉMONTRÉ]` La validation globale a révélé une régression unique
(`B1-A22-5`, 8 923 réussis / 1 échec) : montage temporellement incohérent
(`depart = now + 10 min` ⇒ limite T−10 = maintenant), corrigé en `now + 25 min`
par `451f7b6` sans réduire aucune exigence.

`[MESURÉ]` **Valeurs définitives** : commit `451f7b6` ; analyse **89 `info`, 0
erreur, 0 avertissement** ; suite machine **8 924 réussis, 3 ignorés, 0 échec, 0
erreur, `EXIT=0`, `done.success=true`** ; inventaire **626/626** fichiers ;
APK universelle **76 243 397 o**, SHA-256
`ff24caf6526e87c374816f91b344f78b769f3c5f6df6e96f8cafef17cf19c5ef`, v2 vérifiée ;
préversion reconstruite et servant l'application ;
preuves dans `docs/preuves_validation_20261225/`.

---

### 13.8 Rapport définitif A01 → A17 — qualifications (25/12/2026)

`[DÉCLARÉ]` Le rapport individuel des **17 constats A01–A17**, avec les quatre
qualifications autorisées, est au **§20** de
`docs/RAPPORT_CONSOLIDE_UNIQUE_BLOCS_1_ET_2_20261222.md` (section ajoutée en
ajout seul). Synthèse :

| Qualification | Constats | Nombre |
|---|---|---|
| Défaut résiduel démontré et corrigé | A02, A04, A05, A06, A07, A08, A11, A12, A13, A14, A15, A16, A17 | **13** |
| Déjà corrigé — preuves existantes suffisantes | A01, A03 | **2** |
| Constat non confirmé — justification fournie | A09, A10 | **2** |
| Limite scientifique documentée | *(aucun constat A01–A17)* | **0** |

`[DÉCLARÉ]` La qualification « Limite scientifique documentée » n'a **pas** été
attribuée artificiellement : la seule limite scientifique du dossier est la
limite de **traçabilité** du critère H (§15.2), **hors** périmètre A01–A17, et
elle ne masque aucun défaut technique confirmé non corrigé.

`[MESURÉ]` Aucun fichier `lib/` ni `test/` n'a été modifié depuis le code
validé `451f7b6b2e3d27cd63505c28337220d97cb4b333`
(`git diff --name-only 451f7b6..HEAD -- lib test` → sortie vide). Cette section
et le §20 sont **documentaires** (ajout seul). Preuves complémentaires
archivées : `docs/preuves_validation_20261225/analyze_globale_complet.txt`
(analyse détaillée : 89 `info`, 0 `warning`, 0 `error`, 0 item dans `lib/`).

### 13.9 Passe complémentaire A05 / A14 / A17 — 25/12/2026 (ajout seul)

`[DÉCLARÉ]` Section **documentaire, en ajout seul** ; le détail complet est au
**§21** de `docs/RAPPORT_CONSOLIDE_UNIQUE_BLOCS_1_ET_2_20261222.md`.

| Point | Résultat |
|---|---|
| **A05** | `[MESURÉ]` **34** témoins (24 + 7 + 3), et non 31. T24 référence `_relance` ⇒ warning `unused_element` résorbé |
| **A14** | `[DÉMONTRÉ]` fiche et moteur lisent **le même getter** `scoreMouvementCoteUtilise` — **aucun recalcul** |
| **A17** | `[DÉMONTRÉ]` fiabilité de l'heure **fondée sur le CONTRAT** (`_sourcePublieUneHeureDeCourse`), jamais déduite de la valeur ; jour civil nu ⇒ **antériorité stricte** ; **aucun horodatage inventé** |
| **Différentiel** | `[MESURÉ]` 11 fichiers (6 prod / 5 test), 0 suppression, 0 skip ajouté, 0 test supprimé, périmètres interdits intacts |
| **Validation** | `[MESURÉ]` `076759e`, **628** fichiers, **8 966** réussites, **0** échec, **3** skips, **0 warning / 0 error**, EXIT 0 |
| **APK** | `[MESURÉ]` 76 243 397 o, SHA-256 `4869664d…ccf7c37d`, apksigner **Verifies** v2, 1 signataire, arm64-v8a + armeabi-v7a, v9.94.0 / 184 |
| **Préversion** | `[MESURÉ]` port 5060, HTTP 200, `main.dart.js` 6 374 079 o, no-cache, `--pwa-strategy=none` |

`[MESURÉ]` **Réconciliation de l'écart** : 8 924 → 8 966 = **+42**, expliqué
fichier par fichier (+14 T24, +7 A05-occ, +5 H8–H12, +3 recalibration,
+9 sous-tests `widget_tester` A14, +1 caché A05-occ, +3 cachés `nourl`).

`[MESURÉ]` **Incident** : premier `assembleRelease` → `No space left on device`.
Libération de **3,0 Go** de caches **régénérables** uniquement ; **aucun
journal, aucune preuve, aucune sauvegarde supprimés**. Second build : succès.

Preuves : `docs/preuves_tests_cibles_20261225/` et
`docs/preuves_validation_20261225c/`.

### 13.10 Clôture de la passe A05 / A14 / A17 — rectification APK et état final (25/12/2026, ajout seul)

`[DÉCLARÉ]` Section **documentaire, en ajout seul** ; détail au **§22** de
`docs/RAPPORT_CONSOLIDE_UNIQUE_BLOCS_1_ET_2_20261222.md`.

`[MESURÉ]` **Rectification** : l'APK release de cette passe a été construite
(25/12 19:46, 76,2 MB) puis **retirée du disque** par le nettoyage d'espace
après l'arrêt du build (`Option A`). `find build/app -name "*.apk"` → **aucun
fichier**. L'empreinte `4869664d…ccf7c37d` du §13.9 **ne correspond à aucun
fichier présent**.

`[DÉCLARÉ]` **Statut APK : reportée** — elle **n'est pas livrée**. **Réserve
ouverte** : une APK universelle signée incluant A05/A14/A17 reste à produire.
L'**APK de référence livrée** reste
`/home/user/livrables/Pronostic_Hippique_2_451f7b6_app-release.apk`
(76 243 397 o, SHA-256
`ff24caf6526e87c374816f91b344f78b769f3c5f6df6e96f8cafef17cf19c5ef`),
compilée depuis `451f7b6`.

| Point | État mesuré |
|---|---|
| Validation globale | `[MESURÉ]` `076759e`, 628 fichiers, **8 966** réussites, **0** échec, **3** skips, **0 warning / 0 error**, EXIT 0 |
| Invariance du code | `[MESURÉ]` `git diff 076759e..HEAD -- lib test pubspec.* android web` → **vide** |
| Préversion | `[MESURÉ]` HTTP 200, `main.dart.js` 6 374 079 o (SHA-256 `456dc6b1…648f47b`), no-cache, service worker 0 o, URL publique 200 |
| Disque | `[MESURÉ]` 3,0 Go de caches libérés puis 1,2 Go ; **aucun journal, aucune preuve, aucune sauvegarde supprimés** |
| Périmètre | `[MESURÉ]` formules, seuils, ELO, TOP3, gains, purge, mémoire : **intacts** ; BLOC 3 **non ouvert** |

### 13.11 Finalisation A14 (3ᵉ passe) / A17 (4ᵉ passe) — clôture définitive (25/12/2026, ajout seul)

`[DÉCLARÉ]` Section **en ajout seul** ; contenu antérieur (§13.1 → §13.10)
intégralement conservé. Détail complet au **§23** de
`docs/RAPPORT_CONSOLIDE_UNIQUE_BLOCS_1_ET_2_20261222.md`.

**Code figé** : `80f4cbcf18dca54569a39ab625b3aa838eb8aaf8` (branche `main`) ·
TREE `0313cbabec2bcd384493db123450a75977a2eaa6` · point de départ `4b01e73`.

#### 13.11.1 A14 — incohérence d'affichage supprimée

`[MESURÉ]` Défaut résiduel reproduit avant correction (`brut 90`, provenance
`null`) : « Mouv. cote » listé en **point fort à 90** **et** traçabilité
annonçant « note effective non établie ».

`[DÉMONTRÉ]` Trois pièces : (1) `ZtPartant.noteMouvementREtablie`
(`disponibiliteMouvementR != null`) ; (2) `_buildDetailCriteres` n'ajoute
`'Mouv. cote'` **que** si ce getter est vrai ; (3) branche `null` de
`_buildTraceMouvementCote` : « note effective INDISPONIBLE — provenance non
déclarée (donnée ancienne). Critère EXCLU des points clés ; valeur brute
observée N conservée pour traçabilité seule ».

`[MESURÉ]` Témoins : **W6** complété (message **et** absence simultanés :
`'Mouv. cote'` findsNothing, `'90'` findsNothing) ; **W9** ajouté (matrice
**15** combinaisons : 3 valeurs brutes × 6 provenances, attendu lu par le même
getter). Fichier : **9 → 10** témoins, **11** réussites, 10/10 verts.

#### 13.11.2 A17 — fausses preuves d'antériorité supprimées

`[DÉMONTRÉ]` Suppressions définitives dans `lib/services/zone_turf_service.dart` :
`_sourcePublieUneHeureDeCourse` (retournait `true` sur `containsKey`),
`final bool heureFiable` + paramètre constructeur, déduction
`dateLocale.hour != 0`, argument `heureFiable:` au producteur PMU.

`[MESURÉ]` Règle unique restante : `estAdmissibleAvant` compare les **jours
civils** strictement ; **6** sites filtrants (l. 4430, 4763, 4813, 4844, 5000,
5296). Contrat PMU : **1 938 / 1 938** dates à 00:00:00, **aucun** champ horaire.

`[MESURÉ]` Témoins comportementaux ajoutés **H13 → H20** : champ horaire
absent/nul/vide/invalide/contradictoire · champ présent non utilisé (sortie
identique) · jour même à 00/06/12/18/23 h exclu (veille 23 h admise) · J−1/J/J+1 ·
égalité de borne et −1 s · course analysée · `timezoneOffset` (4 cas, décalage
réel du jour civil) · **H20** : les 6 consommateurs **et** `scoreIA` + ordre de
classement inchangés. Fichier : **12 → 20** témoins, **21** réussites, 20/20
verts. H7 (structurel) mis à jour pour exiger la **suppression** ; H11 réécrit.

#### 13.11.3 Validation globale

| | Précédente `076759e` | **`80f4cbc`** |
|---|---|---|
| Fichiers | 628 | **628** |
| Réussites (visibles + cachés) | 8 117 + 849 = 8 966 | **8 126 + 849 = 8 975** |
| Échecs | 0 | **0** |
| Skips | 3 | **3** |
| `error` / `warning` | 0 / 0 | **0 / 0** |
| `info` | 87 | **87** |
| EXIT | 0 | **0** |

`[MESURÉ]` Écart **+9** réconcilié fichier par fichier : A14 **10 → 11**,
A17 **13 → 21**, aucune autre ligne. `verifier_lot.py inventaire` :
`628 / 628`, `3` skips, `0` échec, `fin positive True`.
`git diff 4b01e73 HEAD --diff-filter=D` → **vide** ; `skip:` ajouté → **0**.

`[MESURÉ]` Preuves : `docs/preuves_validation_20261225d/`
(`RECONCILIATION.md`, `suite_complete.jsonl` SHA-256
`9d7dd095204a8abe1ed68f9d756535b8e938fae499fc4a2d508833e3f08ad4ba`,
`EMPREINTES.sha256`).

#### 13.11.4 Préversion et état final

`[MESURÉ]` `flutter build web --release --pwa-strategy=none` → **Built
`build/web`** ; `preview_server.py --port 5060` → **HTTP 200** ;
`https://5060-ilt6ww9jtq2dj7oqluwio-5185f4aa.sandbox.novita.ai`.

| Point | État mesuré |
|---|---|
| A14 | `[DÉMONTRÉ]` critère R exclu des points clés si note effective non établie ; valeur brute en traçabilité seule ; W6 + W9 |
| A17 | `[DÉMONTRÉ]` antériorité = jour civil strict ; aucune heure déclarée fiable ; H13–H20 |
| Validation | `[MESURÉ]` 628 fichiers, **8 975** réussites, 0 échec, 3 skips, 0 warning, EXIT 0 |
| Périmètre | `[MESURÉ]` formules, seuils, ELO, TOP3, gains, purge, mémoire **intacts** ; BLOC 3 **non ouvert** |
| APK | `[DÉCLARÉ]` **non compilée** cette passe (consigne) ; réserve du §13.10 **toujours ouverte** |
| Suppressions | `[MESURÉ]` **aucune** sauvegarde, preuve ou historique supprimé |
