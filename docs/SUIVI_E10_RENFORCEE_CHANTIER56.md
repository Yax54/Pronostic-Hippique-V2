# É10 RENFORCÉE — TABLEAU DE SUIVI ÉVOLUTIF

**Chantier** : 56 — BLOC 1 — LOT 4
**Document référencé par** : `docs/FEUILLE_DE_ROUTE_GENERALE.md`, §32.13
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

### E10-02 — RÉSERVE 2 : portée réelle de CP-18

| # | Champ | Contenu |
|---|---|---|
| 1 | Référence | **E10-02** |
| 2 | Lot | LOT 3 |
| 3 | Étape historique | R16 — contre-épreuves CP-1 à CP-18 |
| 4 | Exigence d'origine | « Vérifier si CP-18 démontre effectivement le traitement de deux identités valides mais contradictoires. Ne pas confondre : une identité invalide, une identité non résolue, deux identités valides désignant des courses différentes. » |
| 5 | Mécanisme de production | `ResolutionIdentitePmu.resolution` (`statistiques_comparatives.dart:611-631`) : `contradictoire` → `null/contradictoire` ; `identites.length > 1` → `null/ambigu` ; vide → `null/invalide` |
| 6 | Producteurs de données | `construireIndexIdentites` source ① (`contenu` de `pronostics`) et source ② (`ResultatOfficielRepository`) |
| 7 | Consommateurs | `statistiques_comparatives_panel.dart` — `c.resolution.identite`, `identitesNonResolues` publiée |
| 8 | Fichiers et lignes | `lib/services/statistiques_comparatives.dart:588-631` ; `test/services/l3_e9_d1_d4_panneau_raccordement_test.dart` (CP-18) |
| 9 | Raccordements réels | `ajouter(cle, id, invalide)` pose `contradictoire` quand `!id.estValide` ; les identités valides s'accumulent dans un `Set` |
| 10 | État actuel | `[DÉCLARÉ]` CP-18 existerait et serait verte. **Sa portée exacte n'a pas été revérifiée** : on ignore s'il éprouve « deux identités valides distinctes » ou seulement « une identité invalide ». |
| 11 | Preuves disponibles | `journaux/CP14_18_2.log` (R16) — à relire pour établir ce que CP-18 asserte réellement |
| 12 | Contre-épreuves existantes | CP-18 (à qualifier) |
| 13 | Insuffisances des preuves | Un test vert ne dit pas **ce qu'il** démontre. Le titre de CP-18 ne suffit pas : il faut lire ses assertions. |
| 14 | Investigation restante | Lire les assertions de CP-18 ; si elles ne construisent pas deux identités **valides et distinctes** sur une même clé canonique, écrire la contre-épreuve manquante (nécessite une collision de clé, cas rare mais réel : voir E10-01, où la collision était fabriquée par troncature). |
| 15 | Correction nécessaire | À déterminer |
| 16 | Résultats des tests | Non mesuré dans cette intervention |
| 17 | Limites résiduelles | La production d'une **vraie** collision de `cleCourseIdentite` (hash tronqué à 16 hex) reste `[NON MESURABLE]` sans démonstration dédiée |
| 18 | Statut de validation | **`À VÉRIFIER`** |
| 19 | Étiquettes | `[DÉCLARÉ]` existence de CP-18 ; `[HYPOTHÈSE]` sa portée |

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

## VALIDATION DE LA PREMIÈRE INTERVENTION

### Contre-épreuves ciblées

| Élément | Valeur | Étiquette |
|---|---|---|
| Contre-épreuves du contrat pur | 23 tests (ID-1 à ID-23) | `[MESURÉ]` |
| Contre-épreuves de bout en bout | 4 tests (ID-24 à ID-27) | `[MESURÉ]` |
| Résultat **avant** correction | **`+14 −12`**, `EXIT=1` | `[MESURÉ]` |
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

Les 100 diagnostics sont les mêmes que R16 (tous `info`, catégorie `avoid_print`
sur `tool/`). La correction n'en introduit aucun.

---

## PÉRIMÈTRE RESTANT D'É10 RENFORCÉE

**Aucune exigence des LOTS 1, 2 et 3 n'est déclarée conforme à ce stade sur la
seule base des rapports antérieurs.** L'inventaire exhaustif correspondant aux
§4.1 à §4.4 de la consigne est établi **ci-dessous**, section
« INVENTAIRE EXHAUSTIF DU PÉRIMÈTRE D'É10 RENFORCÉE » (§A à §D), où chaque
exigence reçoit sa ligne et son statut réel. Ce document est référencé par
`docs/FEUILLE_DE_ROUTE_GENERALE.md` **§33**, qui en est l'acte d'engagement.

**Sept points inscrits — un corrigé, six à instruire :**

| Référence | Objet | Statut |
|---|---|---|
| E10-01 | Validation numérique `identiteDepuisContenu` | `CORRECTION VALIDÉE` |
| E10-02 | Portée réelle de CP-18 | `À VÉRIFIER` |
| E10-03 | Repli `0.0` du décodeur | `À VÉRIFIER` |
| E10-04 | Comparaison PMU seul sans état S | `À VÉRIFIER` |
| E10-05 | Dernier état S vs verrou T−10 | `À VÉRIFIER` |
| E10-06 | Contradictions L0 / L1 | `À VÉRIFIER` |
| E10-07 | Profondeurs non mesurables | `À VÉRIFIER` |

**É10 renforcée n'est pas terminée.** Les six réserves restantes seront
examinées **une à une**, après examen du présent rapport par l'utilisateur.
Elles ne sont **ni** corrigées **ni** closes dans cette intervention.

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
| E10-L1-08 | Mécanismes de rapprochement | `construireIndexIdentites` | `À VÉRIFIER` (**cf. E10-02**) |
| E10-L1-09 | Protections contre les collisions | `ResolutionIdentitePmu` | `CONFORME ET DÉMONTRÉ` (**état courant**, depuis la correction E10-01-b ; état **historique** R16 : `ANOMALIE DÉMONTRÉE` — cf. E10-01) |
| E10-L1-10 | Conservation des pronostics | `pronostics.resultat_officiel` | `À VÉRIFIER` |
| E10-L1-11 | Conservation des observations permanentes | — | `À VÉRIFIER` |
| E10-L1-12 | Conservation **illimitée** des résultats officiels | `ResultatOfficielRepository` | `À VÉRIFIER` |
| E10-L1-13 | Protections de purge | `kPurgeE1CActivee = false` | `À VÉRIFIER` |
| E10-L1-14 | Mécanismes de sauvegarde | — | `À VÉRIFIER` |
| E10-L1-15 | Restaurations | `e4_b4_arb40_*` | `À VÉRIFIER` |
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
| E10-L3-04 | Intégrité des identités de course | E10-01 | `CORRECTION VALIDÉE` |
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
| E10-L3-15 | Résultats officiels | L0 / L1 | `À VÉRIFIER` (**cf. E10-06**) |
| E10-L3-16 | Rapports PMU | `RapportPmu` | `À VÉRIFIER` |
| E10-L3-17 | Simulations financières | `simulerPari` | `CONFORME ET DÉMONTRÉ` (CP-1, CP-13) |
| E10-L3-18 | Gains, pertes, remboursements | `VerdictGain` | `À VÉRIFIER` |
| E10-L3-19 | Calculs de ROI | — | `À VÉRIFIER` |
| E10-L3-20 | Mesures M1/M2/M3 affichées | panneau `:1527-1556` | `CONFORME ET DÉMONTRÉ` (CP-13, mutation D2) |
| E10-L3-21 | **Effectifs réellement mesurables** | `profondeursExaminables` | `À VÉRIFIER` (**cf. E10-07**) |
| E10-L3-22 | Catégories d'ajustements | `qualifierAjustementsCourse` | `CONFORME ET DÉMONTRÉ` (mutation D4) |
| E10-L3-23 | **Données non évaluables** | `Non évaluable` | `À VÉRIFIER` (**cf. E10-07**) |
| E10-L3-24 | Clôtures temporelles | — | `À VÉRIFIER` |
| E10-L3-25 | Raccordements L0/L1 | `arriveeOfficiellePourIdentite:1153` | `À VÉRIFIER` (**cf. E10-06**) |
| E10-L3-26 | Corrections D1 à D6 | CP-13 + 4 mutations | `CONFORME ET DÉMONTRÉ` (mutations D1-D4) |
| E10-L3-27 | Contre-épreuves CP-1 à CP-18 | `l3_e9_d1_d4_panneau_raccordement_test.dart` | `CONFORME ET DÉMONTRÉ` (18/18, `+276` avec consommateurs) |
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

| Lot | Lignes | `À VÉRIFIER` | `CONFORME PAR LECTURE` | `CONFORME ET DÉMONTRÉ` | `CORRECTION VALIDÉE` | `ANOMALIE` (courante) |
|---|---|---|---|---|---|---|
| LOT 1 | 22 | 15 | 4 | 3 | 0 | 0 |
| LOT 2 | 22 | 17 | 2 | 3 | 0 | 0 |
| LOT 3 | 28 | 21 | 0 | 6 | 1 | 0 |
| NON-RÉGRESSION | 15 | 15 | 0 | 0 | 0 | 0 |
| **Total** | **87** | **68** | **6** | **12** | **1** | **0** |

**Contrôle de cohérence** `[MESURÉ]` : 68 + 6 + 12 + 1 + 0 = **87**.
Le total des statuts est **égal** au nombre de lignes de l'inventaire.

**Rectification du 11/12/2026 (E10-01-b)** `[MESURÉ]` : la ligne `E10-L1-09` a
quitté `ANOMALIE DÉMONTRÉE` pour `CONFORME ET DÉMONTRÉ`, la saturation ayant été
corrigée **et** une contre-épreuve échouant sur l'ancien contrôle (ID-28, ID-30,
ID-31, ID-34, ID-37, ID-38, ID-39). Le bilan passe donc de 11 démontrées / 1
anomalie à **12 démontrées / 0 anomalie courante**. L'état `ANOMALIE` de R16 est
conservé comme **historique** dans la ligne E10-01, dans la ligne E10-L1-09 et
dans la section « Historique des statuts de la ligne E10-01 ».

`[DÉRIVÉ]` **68 exigences sur 87 restent à vérifier**, 6 ne sont conformes que
par lecture du code, 12 seulement sont réellement démontrées. **Aucune anomalie
courante ne subsiste dans l'inventaire**, mais cela ne signifie pas qu'il n'y en
a pas : 68 lignes n'ont **jamais** été éprouvées. **É10 renforcée est loin
d'être terminée** — et c'est précisément ce que cet inventaire rend visible,
contre toute tentation de clore sur l'apparence d'une suite verte.

**Fin de l'inventaire.**
