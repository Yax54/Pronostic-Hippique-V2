# CHANTIER 56 — É1-B : COUVERTURE HISTORIQUE, CHEMIN C, ET B1-T12 SUR LE CHEMIN RÉEL

**État : terminé, en attente de validation. Aucun commit, aucun push.**

Convention de marquage utilisée dans tout ce document :

- `[MESURÉ]` — résultat obtenu par exécution dans cet environnement, avec la
  commande ou l'observation citée.
- `[DÉRIVÉ]` — conséquence logique d'une définition ou d'une mesure citée.
- `[DÉCLARÉ]` — affirmation issue d'une consigne, non revérifiée ici.
- `[HYPOTHÈSE]` — piste non établie.
- `[NON MESURABLE]` — propriété qui ne peut pas être prouvée dans cet
  environnement, avec la raison.

---

## 0. Le défaut de production corrigé

`[DÉCLARÉ]` Le chemin C (`ZoneTurfService._rapprocherHistoriqueE1B`) traitait
les pronostics historiques sur une fenêtre **figée aux 90 derniers jours**,
c'est-à-dire qu'il ne pouvait structurellement jamais atteindre un pronostic
plus ancien — alors que la conservation, elle, va jusqu'à 600 lignes et 90
jours **par construction de la purge**, sans que ce plafond soit une limite de
recherche.

`[MESURÉ]` Le défaut est désormais corrigé par un **curseur durable** stocké
dans la table `meta` (clé `e1b_rapprochement_curseur`, schéma v4, `meta` existant
depuis `schema_sqlite.dart:38`). Le curseur avance par lots de exactement
`kMaxPronosticsAgeJours` (90), avec recouvrement nul et trou nul.

`[DÉRIVÉ]` Aucune migration, aucun nouvel index, aucun nouveau format L0,
aucune nouvelle table, aucune nouvelle file : le curseur n'utilise que `meta`,
qui existe déjà.

`[MESURÉ]` **RECTIFICATION (§13)** : j'avais écrit que `_maxPronostics = 600`
bornait le coût du rapprochement. C'est **faux**. Cette constante ne concerne
que la mémoire IA active (`ia_memory_service.dart:181`, blob `SharedPreferences`).
La table SQLite `pronostics` n'a **aucune borne de volume** (vérifié : 700
lignes insérées, 700 comptées) et les pronostics archivés avec résultat
officiel sont conservés **sans limite de durée**. La couverture historique est
donc conçue pour un stock de profondeur non bornée.

---

## 1. Ce qui a été ajouté (périmètre strict)

| Fichier | Nature | Lignes |
|---|---|---|
| `lib/data/connaissances/_core/depot.dart` | déclaration `plusAncienneDatePronostic()` | +35 |
| `lib/data/connaissances/_adapters/depot_sqlite.dart` | implémentation + filtre SQL forme **et** calendrier | +147 |
| `lib/services/zone_turf_service.dart` | injection dépôt + horloge, curseur, helper de date | +605 |
| `lib/services/service_gains_tardifs.dart` | injection du chargeur de résultat | +164 |
| `lib/services/chaine_financiere_officielle.dart` | raccordement sur preuves (É1-B) | +831 |

`[MESURÉ]` `git diff --stat` = 5 fichiers, **1 774 insertions, 8 suppressions**.
Aucun autre fichier de production n'est modifié.

---

## 2. La lecture du fond du stock (`plusAncienneDatePronostic`)

### 2.1 Pourquoi `MIN()` en SQL et pas un balayage Dart

`[DÉRIVÉ]` Lire toutes les lignes pour en extraire la plus petite date ferait
payer un transfert proportionnel au stock, à chaque passage du chemin C.
`MIN(date_course)` laisse ce travail à SQLite, sur l'index `idx_pronostics_date`
**déjà créé par le schéma v4** : aucune création d'index n'est donc nécessaire.

### 2.2 Premier défaut mesuré — `MIN()` est lexicographique

`[MESURÉ]` sur `{'2026-1-5', '2026-12-01'}`, `MIN()` brut rend `'2026-1-5'`.
Un filtre appliqué **après** la requête ne rendrait donc que `null`, alors
qu'une date valide existe. **Le filtre de forme doit être dans la requête.**

Correction : `WHERE date_course GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'`
(`GLOB` et non `LIKE`, qui traite `_` et `%` comme des jokers).

### 2.3 Second défaut mesuré — forme conforme ≠ date existante

`[MESURÉ]` `DateTime.tryParse` **normalise** au lieu de rejeter :

```
'2026-02-31' -> 2026-03-03      '2026-02-30' -> 2026-03-02
'2026-13-01' -> 2027-01-01      '2026-04-31' -> 2026-05-01
'2026-02-29' -> 2026-03-01      '2024-02-29' -> 2024-02-29   (réel)
```

`[MESURÉ]` Un contrôle de nullité seul ne prouve donc rien. Un premier montage
qui ne vérifiait que la forme a été **mesuré en échec** par le test P5bis :

```
Expected: '2026-06-15'
  Actual: <null>
```

cause : `'2026-02-31'` était le minimum lexicographique du stock, le filtre Dart
le rejetait ensuite, et la méthode rendait `null` **alors qu'une date valide
existait**.

`[MESURÉ]` SQLite `date()` permet de trancher dans la requête elle-même :

```
date('2026-02-31') -> '2026-03-03'   (≠ entrée ⇒ écartée)
date('2026-04-31') -> '2026-05-01'   (≠ entrée ⇒ écartée)
date('2026-13-01') -> NULL           (⇒ écartée)
date('2024-02-29') -> '2024-02-29'   (= entrée ⇒ conservée)
```

Correction : ajout de `AND date(date_course) = date_course`.

### 2.4 La requête finale

```sql
SELECT MIN(date_course) AS plus_ancienne FROM pronostics
WHERE date_course GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
  AND date(date_course) = date_course
```

### 2.5 « Aucune ligne » ≠ « lecture impossible »

`[DÉRIVÉ]` Une exception de lecture **REMONTE**. Elle n'est jamais convertie en
« base vide » : les confondre ferait croire au chemin C qu'il a atteint le fond
du stock, et arrêterait définitivement la couverture historique. P6 le vérifie
par `throwsA(isA<StateError>())`.

### 2.6 Double lecture de la même date

`[DÉRIVÉ]` Le dépôt rend une date déjà sûre (forme + calendrier). La conversion
en `DateTime` dans `zone_turf_service.dart` refait néanmoins **le même contrôle
d'aller-retour** (`_dateCalendairementValide`), pour que le curseur ne puisse
pas avancer sur une valeur simplement normalisée. Deux contrôles indépendants
pour la même propriété : c'est volontaire, car les deux chemins peuvent évoluer
séparément.

---

## 3. Le curseur durable — arithmétique des fenêtres

`[DÉRIVÉ]` Un lot courant couvre `[F - (T-1), F]` où `F = jourCourant - recul`
et `T = kMaxPronosticsAgeJours`. Le lot suivant doit commencer le jour qui
précède immédiatement le début du lot courant :

```
début suivant = F - (T-1) - 1 = F - T   ⇒  recul suivant = recul + T
```

Recouvrement = 0 jour, trou = 0 jour. Une progression de `T-1` laisserait **un
jour de trou** à chaque lot ; une progression de `T+1` sauterait `F - T`.

`[MESURÉ]` Q1 vérifie qu'un pronostic à 200 jours est atteint en 3 lots
(curseur `90 → 180 → 0`). Q2 vérifie l'absence de jour manqué sur
`{0, 89, 90, 179, 180, 269}`. Q3 vérifie qu'un pronostic de 350 jours importé
tardivement reste atteignable. Q4 vérifie qu'un lot fait exactement 90 cours.

### 3.1 Deux garanties de durabilité

`[DÉRIVÉ]` **(a)** L'avancement du curseur est dans la branche **de succès** du
`try`, jamais dans le `finally` : un `finally` déclaré `interrompu` ne peut donc
pas perdre une tranche déjà traitée.

`[DÉRIVÉ]` **(b)** Si le lot suivant dépasserait le fond réel, le curseur repart
à `'0'` (le présent). Couvrir davantage n'examinerait aucune journée
supplémentaire, et cela permet de consommer les preuves arrivées depuis, sans
arrêt définitif.

`[MESURÉ]` **(c) Si le fond est INDÉTERMINABLE, le curseur repart aussi du
présent** — défaut réel reproduit puis corrigé, voir §14. Sans cette garantie,
une base dont aucune date n'est exploitable faisait reculer le curseur sans
borne (mesure : `90 → 180 → 270 → 360 → 450`), en examinant des fenêtres de
plus en plus vides.

---

## 4. Les points d'injection (minimaux, explicites)

`[DÉCLARÉ]` La consigne préférait une injection explicite minimale à des
fonctions statiques globales de test. Trois points d'injection seulement :

1. `ServiceGainsTardifs({..., ChargeurResultatOfficielCourse? chargeurResultat})`
   — défaut : `chargerResultatOfficielCourse` (le vrai chargeur HTTP).
2. `ZoneTurfService.configurerDependancesRapprochementE1B({fournisseurDepot, horloge})`
   — défaut : `PontElo.instance.depotPourSauvegarde` et `DateTime.now`.
3. `ZoneTurfService.executerRapprochementHistoriqueE1BPourTest()` — point
   d'entrée de test du chemin C réel.

`[MESURÉ]` T1 et T2 prouvent que **sans injection**, le comportement de
production est inchangé : T1 vérifie le repli sur `PontElo` et l'absence de
toute écriture dans un dépôt de test ; T2 vérifie que l'horloge réelle est
utilisée quand aucune n'est injectée.

`[MESURÉ]` `main.dart`, `ia_memory_service.dart`, `arrivee_officielle_service.dart`
et `PontElo` **ne sont pas modifiés** (`git diff` vide sur ces fichiers).

---

## 5. Résultats des tests du chemin C — 31 tests

`[MESURÉ]` `flutter test test/audit/chantier56_e1b_chemin_c_reel_test.dart`
→ **+31 : All tests passed!** (P 9, Q 4, R 7, S 3, **W 6**, T 2)

### Groupe P — `plusAncienneDatePronostic` (9 tests)

| Test | Garantie |
|---|---|
| P1 | base vide ⇒ `null` (et non une exception) |
| P2 | une seule ligne ⇒ cette date |
| P3 | plusieurs lignes ⇒ la plus ancienne, **pas** la première insérée |
| P4 | date `NULL` ⇒ ignorée, jamais inventée |
| P5 | forme non `AAAA-MM-JJ` (`2026-1-5`) ⇒ écartée |
| **P5bis** | **forme conforme mais date impossible (`2026-02-31`) ⇒ écartée** |
| **P5ter** | 5 formes impossibles écartées ; `2024-02-29` (réel) conservé |
| P6 | erreur de lecture ⇒ **exception qui remonte** |
| P7 | dépôt indisponible ⇒ aucune écriture |

`[MESURÉ]` P5bis et P5ter sont **les deux tests qui distinguent
explicitement** une date de forme conforme d'une date calendairement valide.
P5ter inclut `2026-02-29`, impossible car 2026 n'est pas bissextile, avec
`2024-02-29` comme témoin réel.

### Groupe Q — couverture au-delà de 90 jours (4 tests)

Q1 (200 jours atteints en 3 lots), Q2 (aucun jour manqué sur 6 frontières),
Q3 (350 jours importés tardivement restent atteignables), Q4 (un lot = 90 cours).

### Groupe R — fenêtre d'une heure, exécution réelle (7 tests)

R1 succès ⇒ état + horodatage. R2 second déclenchement dans l'heure ⇒ **rien**
n'est retraité (sentinelle `dernierRapprochementMarquees = -1` inchangée).
R3 après 61 min ⇒ autorisé, curseur `90 → 180`. R4 un passage en erreur n'est
**jamais** soumis à la fenêtre. R5 reprise 1 min après un échec. R6 la
progression survit au redémarrage. R7 un état `enCours` est reprenable.

### Groupe S — reset, concurrence, génération (3 tests)

**S1** : un reset survenu pendant le rapprochement **interdit** l'écriture
`termine` (l'état reste `interrompu`). **S2** : 3 exécutions simultanées ⇒ une
seule travaille, le curseur reste `90`, **aucune ligne dupliquée**. **S3** : une
erreur de lecture du fond **n'avance pas** le curseur.

### Groupe T — les injections ne changent rien en production (2 tests)

**T1** : sans dépôt injecté, le chemin C retombe sur `PontElo` et n'écrit rien
dans le dépôt de test. **T2** : l'horloge réelle est utilisée quand aucune n'est
injectée.

---

## 6. Les trois situations B1-T12 sur le vrai chemin — 7 tests

`[MESURÉ]` `flutter test test/audit/chantier56_e1b_b1t12_et_ia_test.dart`
→ **+10 : All tests passed!** (U1–U7 + V1–V3)

### 6.1 La cause des sept échecs initiaux — mesurée, pas supposée

`[MESURÉ]` Diagnostic temporaire (supprimé depuis) sur
`construireTicketPrediction` :

```
MON TICKET    : estExploitable=false  issue=IssueConstructionTicket.codePmuAbsent
TICKET VALIDE : estExploitable=true   issue=null
resoudrePrediction(MON TICKET) : aUneIssue=true issue=codePmuAbsent enregistrement=null
```

`[MESURÉ]` Après ajout de `codePmuOfficiel: 'E_SIMPLE_GAGNANT'` :
`etat=EtatGain.attribue`, `total=42.0`, `enregistrement=enregistre`.

**Conclusion : Situation A — défaut de mes données de test, pas de la
production.** La chaîne financière n'a pas été touchée.

Deux défauts successifs, mesurés l'un après l'autre :

1. `numerosJoues` absent ⇒ refus à l'étape ② (`tailleCombinaisonAnormale`).
2. `codePmuOfficiel` absent ⇒ refus à l'étape ④ (`codePmuAbsent`,
   `branchement_verdict_course.dart:361-364`).

`[DÉRIVÉ]` Le dispositif déjà validé
(`test/b1_t12_lot2c_ecriture_securisee_test.dart:190-210`) renseigne bien ce
champ : il a été repris **à l'identique** (même type de pari, même code PMU,
même rapport cohérent `E_SIMPLE_GAGNANT`, `miseBaseCentimes = 100`, mise 10 €,
dividende 4,20 ⇒ gain officiel 42,00 €).

### 6.2 Le correctif des données, et le correctif d'assertion

`[MESURÉ]` Un huitième écart restait, dans **mon assertion** (U7) :

```
Expected: empty
  Actual: [ResultatRattrapageTicket(u7 → rienAAppliquer | manuel=42.0)]
```

`[DÉRIVÉ]` La production a raison : le ticket est **examiné** (utile à l'audit)
mais rien n'est appliqué. Le contrôle discriminant est donc l'**issue**, pas la
longueur du bilan. U7 vérifie maintenant
`tickets.single.issue == IssueRattrapage.rienAAppliquer` et
`gainOfficiel == null`.

### 6.3 Les sept situations

| Test | Situation | Issue attendue | Vérifié |
|---|---|---|---|
| U1 | gain manuel **égal** à l'officiel | `appliqueEtNotifie` | 1 seule notification « identique à votre gain déclaré », `decisionGainPmu == null`, aucune ligne inventée |
| U2 | idem avec un pronostic conservé | — | raccordement SQLite réel (`'5-3-1'`) **sans** notification supplémentaire ; contenu original intact |
| U3 | gain manuel **différent** | `divergenceNotifiee` | message offrant **Accepter ou Refuser**, `gainManuel = 20.0` retenu, `decisionGainPmu == null` |
| U4 | **aucun** gain manuel | `appliqueSilencieusement` | gain officiel 42,0 appliqué, **aucune** notification |
| U5 | second cycle | — | aucune notification dupliquée |
| U6 | redémarrage | — | décision en attente **persistée**, gain déclaré et montant officiel relus |
| U7 | arrivée **provisoire** | `rienAAppliquer` | rien rattaché, aucun montant retenu, aucune notification |

`[DÉRIVÉ]` U1 et U7 sont le **couple témoin** : même ticket, seule l'arrivée
(définitive vs provisoire) change, et l'issue change de `appliqueEtNotifie` à
`rienAAppliquer`.

---

## 7. Absence d'apprentissage supplémentaire — 3 tests

`[MESURÉ]` V1, V2, V3 verts. Aucun accesseur ajouté à `ia_memory_service.dart`
(fichier protégé, `git diff` vide).

- **V1** : empreinte de **tout l'état IA persisté** (toutes les clés `ia_*`
  listées par `BackupService.clesSauvegardeesPourTest()`, sérialisées)
  identique avant/après, avec **précondition** que le raccordement a bien eu
  lieu.
- **V2** : état relu par `IaMemoryService.instance.recharger()` identique champ
  par champ — `poids.toJson()`, `poids.nbMisesAJour` (trace **directe** d'un
  apprentissage), `seuils`, pronostics, journal, rapports, bilans.
- **V3** : **contrôle positif** — écrire `ia_poids_v3` change l'empreinte, ce
  qui prouve que V1 et V2 ne sont pas verts parce que l'empreinte ne voit rien.

`[NON MESURABLE]` Un état IA purement en RAM, jamais écrit sur disque,
échapperait à V1. Cet angle mort est borné par V2 (relecture par les objets
publics) mais pas éliminé : le prouver exigerait d'inspecter la mémoire vive du
moteur, ce qui suppose d'ajouter un accesseur au fichier protégé.

---

## 8. Mesures de performance et d'intégrité

`[MESURÉ]` `test/audit/chantier56_e1b_mesures_integrite_test.dart` →
**+10 : All tests passed!**

Toutes les valeurs sont **`[SYNTHÉTIQUE]`** : jeux fabriqués, moteur SQLite réel
(`sqflite_common_ffi`). Aucune n'est une mesure de production.

| Mesure | Valeur |
|---|---|
| M1 lectures / écritures / transactions (1 course, 1 pronostic) | 2 / 1 / 1 |
| M1 durée | 40 ms |
| M2 lectures (90 jours, 180 lignes) | **90** — une par jour, jamais un balayage |
| M2 écritures sans preuve | **0** |
| M2 courses examinées | 180 |
| M2 durée | 139 ms |
| M2b lectures sur intervalle refusé | **0** — refus avant toute lecture |
| **M2c curseur après 1 lot (stock de 300 lignes)** | **90** |
| **M2c état durable** | `termine` |
| **M2c durée du lot** | 122 ms |
| **M2c plus ancienne ligne du stock** | `2026-02-02`, conservée |

`[DÉRIVÉ]` M2c est **la mesure ajoutée par É1-B** : M2 ne mesurait qu'un lot
choisi à la main et ne disait rien du mécanisme qui a remplacé le défaut de
production. M2c mesure le coût réel d'un passage du chemin C sur un stock plus
profond que 90 jours, et vérifie que le curseur avance d'exactement 90.

### Intégrité

`[MESURÉ]` N1 : `PRAGMA integrity_check` = `ok`, `PRAGMA foreign_key_check` =
aucune violation, `versionSchema` = `kVersionSchema` (4). N2 : contenus et
empreintes originaux intacts après un raccordement **et** un conflit.

`[MESURÉ]` `compterPronostics()` reste à sa valeur initiale après tous les
passages : **aucune suppression**.

---

## 9. Suite complète

`[MESURÉ]` `flutter test` sur l'état final :

```
12:39 +4577 ~1: All tests passed!
```

Décomposition exacte :

| Apport | Tests | Justification du décompte |
|---|---|---|
| Dernier état vert connu | 4 535 | mesure antérieure |
| Chemin C réel | +23 | `chantier56_e1b_chemin_c_reel_test.dart`, groupe P à T |
| B1-T12 + IA | +10 | `chantier56_e1b_b1t12_et_ia_test.dart`, U1–U7 + V1–V3 |
| Date formatée vs calendaire | +2 | P5bis, P5ter — **ajoutés après** l'estimation de la consigne |
| Coût du curseur | +1 | M2c — **ajouté après** l'estimation de la consigne |
| Fond indéterminable (groupe W) | +6 | W1–W6 — **défaut réel reproduit et corrigé** (§14) |
| **Total** | **4 577** | |

`[MESURÉ]` La correspondance est exacte : `+4577` s'obtient en retirant ces 42
tests du compte final, ce qui redonne 4 535. Les décomptes par fichier sont
confirmés : 31 (`chemin_c_reel`, 25 + 6 du groupe W), 10 (`b1t12_et_ia`),
10 (`mesures_integrite`, dont M2c).

`[MESURÉ]` Le `~1` est l'**unique test historique marqué `skip`**, maintenu :
`grep "skip:"` sur les six fichiers É1-B ne rend **aucun** résultat — aucun
`skip` n'a été ajouté ni retiré par É1-B.

`[DÉRIVÉ]` L'estimation de 4 568 annoncée dans la consigne (4 535 + 33) portait
sur 23 + 10 tests. Les 3 tests supplémentaires (P5bis, P5ter, M2c) sont des
ajouts **postérieurs à cette estimation**, rendus nécessaires par le second
défaut mesuré (§2.3) et par la demande explicite de re-mesurer le coût sur le
nouveau curseur. Le total est donc supérieur de 3, pas divergent.

---

## 10. Fichiers protégés — diff nul, vérifié

`[MESURÉ]` `git diff --stat` **vide** sur :

`lib/services/ia_memory_service.dart`, `lib/services/arrivee_officielle_service.dart`,
`lib/main.dart`, `lib/data/connaissances/_adapters/pont_elo.dart`,
`lib/providers/pmu_provider.dart`, `lib/services/branchement_verdict_course.dart`,
`lib/services/resolution_gain_ticket_pmu.dart`,
`lib/services/moteur_gain_pmu.dart`,
`lib/services/resultat_officiel_repository.dart`,
`lib/data/connaissances/_adapters/schema_sqlite.dart`.

`[DÉRIVÉ]` Aucun des mécanismes protégés n'est modifié : 19 critères, formules,
poids (Σ = 1,26), seuils, descente de gradient, TOP3, ELO, calibration,
normalisation, critère R et sa fenêtre 30 min, `cascadeRecommandation`, règles
PMU, calculs de gain, historiques d'apprentissage, pronostic fiche initial,
`_purgerVieuxPronostics()`, `_maxPronostics = 600`, `_maxPronosticsAge = 90`,
mémoire IA, sauvegarde/archivage, règles de notification, règles B1-T12,
`estExploitable`, règles financières, format L0 historique.

`[MESURÉ]` Suites protégées B1-T12 et F1–F6 exécutées ensemble :
**+479 : All tests passed!**

`[MESURÉ]` `flutter analyze lib` → **`No issues found!`**

`[MESURÉ]` 46 fichiers dans `docs/etudes/chantier56_confrontation/` : aucun
n'est supprimé.

---

## 11. État Git

`[MESURÉ]` Branche `main`, `HEAD = d36652e4ccd15271b7e6bf50fccc7e487bf2b91c`,
identique à `origin/main`. **Aucun commit, aucun push.**

Fichiers suivis modifiés : 5 (voir §1). Fichiers **non suivis** (nouveaux tests) :

- `test/audit/chantier56_e1b_b1t12_et_ia_test.dart` (10 tests)
- `test/audit/chantier56_e1b_chemin_c_reel_test.dart` (25 tests)
- `test/audit/chantier56_e1b_chemin_production_test.dart`
- `test/audit/chantier56_e1b_chemins_bc_test.dart`
- `test/audit/chantier56_e1b_mesures_integrite_test.dart`
- `test/audit/chantier56_e1b_priorite_concurrence_test.dart`

---

## 12. Limites et points résiduels — assumés

1. `[NON MESURABLE]` **Aucune mesure sur données de production.** Toutes les
   mesures sont synthétiques, réalisées sur **le volume effectivement construit
   dans le test**. Voir la rectification du §13 : ce ne sont pas des garanties
   de performance maximale sur les futures archives.
2. `[DÉRIVÉ]` **Le filtre `date()` n'est pas indexable.** La requête reste un
   agrégat unique sur `pronostics`, une fois par lot de 90 jours.
3. `[MESURÉ]` **Le fond indéterminable ne bloque plus rien** (§14) : quand
   aucune date n'est exploitable, le curseur repart du présent à chaque lot.
4. `[NON MESURABLE]` V1 (§7) ne couvre pas un état IA purement en RAM.
5. `[DÉCLARÉ]` Les sept tests U ne traversent pas le **détecteur**
   (`executerCycle`) : sa sélection dépend d'un backoff persistant et de l'heure
   réelle. `appliquerCourse` est publique et tout ce que la garantie couvre est
   en aval de son entrée. Ce choix est documenté dans le fichier de test.
6. `[DÉCLARÉ]` **Concurrence démontrée dans un seul isolate.** Les garanties
   transactionnelles (`_ZoneTxn`, `_chaineTransactions`) sont prouvées pour des
   opérations concurrentes au sein du même processus. Un accès concurrent
   depuis plusieurs isolate ou plusieurs processus n'est pas couvert.
7. `[NON MESURABLE]` **Chronologie de publication de deux réponses PMU
   contradictoires.** Aucune information ne permet de la déterminer ; la
   politique actuelle conserve le résultat local et enregistre le conflit
   (§4 du rapport É1), elle ne tranche pas.

---

## 13. RECTIFICATION — le plafond de 600 ne borne PAS la table SQLite

`[MESURÉ]` **Affirmation antérieure FAUSSE, corrigée ici.** J'avais écrit que
`_maxPronostics = 600` « borne le coût » du rapprochement historique. C'est
inexact, et la vérification demandée le confirme.

### 13.1 Le plafond de 600 est propre à la mémoire IA active

`[MESURÉ]` `grep -rn "_maxPronostics\s*=" lib/` ne rend **qu'une** déclaration :

```
lib/services/ia_memory_service.dart:181:  static const _maxPronostics = 600;
```

`[DÉRIVÉ]` Ses seuls usages (l. 3044, 3056, 3058, 3233) plafonnent le **blob de
mémoire IA** sérialisé dans `SharedPreferences` (`ia_pronostics_v2`). Cette
constante ne s'applique à aucune requête SQLite : elle n'est référencée ni par
`depot_sqlite.dart` ni par `chaine_financiere_officielle.dart`.

### 13.2 La table `pronostics` n'a aucune borne de volume

`[MESURÉ]` Preuve par construction : insertion de **700** pronostics dont **650**
avec `resultat_officiel` renseigné, puis comptage réel :

```
MESURE lignes totales                 = 700
MESURE lignes AVEC resultat_officiel  = 650
MESURE plusAncienneDatePronostic      = 2026-06-01
```

`[DÉRIVÉ]` La DDL confirme l'intention (`schema_sqlite.dart`, table
`pronostics`) : la ligne de commentaire est explicite —
« `resultat_officiel` non nul ⇒ conservation permanente ». Aucune contrainte,
aucun `TRIGGER`, aucun `LIMIT` n'existe.

`[MESURÉ]` `grep -rn "DELETE FROM pronostics" lib/` → **aucune occurrence** :
aucun code de production ne supprime de pronostic. La purge SQLite (É1-C)
n'est pas implémentée.

`[MESURÉ]` `chargerPronosticsAvecEmpreinte` (l. 1432-1443) filtre uniquement par
`date_course = ?`, **sans `limit`**.

### 13.3 Conséquence sur la lecture des mesures

`[DÉRIVÉ]` Les mesures M1, M2, M2c sont donc **des mesures sur le volume testé**,
pas des bornes supérieures :

| Mesure | Volume réellement testé | Ce qu'elle NE dit PAS |
|---|---|---|
| M1 | 1 course, 1 pronostic | rien sur un stock profond |
| M2 | 90 jours, **180 lignes** | rien au-delà de 180 lignes |
| M2b | intervalle refusé, 0 lecture | — |
| M2c | **300 lignes**, 1 lot | rien sur 3 000 ou 30 000 lignes |

`[MESURÉ]` M2c : 122 ms pour un lot sur 300 lignes. `[HYPOTHÈSE]` Ce coût croît
avec le nombre de lignes **de la fenêtre examinée**, pas avec la taille totale
de la table (la requête filtre sur `date_course`, et l'index
`idx_pronostics_date` existe) — mais **cette croissance n'a pas été mesurée sur
un volume d'archive réel**. Les essais sur l'application fourniront ces mesures.

`[DÉRIVÉ]` **Correction de l'affirmation du §0** : la couverture historique est
conçue pour un stock de profondeur **non bornée**. La conservation permanente des
pronostics archivés est un choix assumé, et c'est précisément pourquoi É1-C
(conception de la purge SQLite) reste à définir.

`[MESURÉ]` Aucune modification n'a été apportée au plafond de 600 ni aux
mécanismes de mémoire IA : `git diff` vide sur `ia_memory_service.dart`.

---

## 14. DÉFAUT RÉEL REPRODUIT PUIS CORRIGÉ — le fond indéterminable

`[MESURÉ]` La vérification demandée a reproduit un défaut **avant** correction.
Il ne s'agissait pas d'une hypothèse.

### 14.1 Reproduction

`[MESURÉ]` Base de 3 pronostics dont **aucune** date n'est exploitable
(`2026-02-31`, `2026-13-01`, `2026-02-30`), cinq passages du chemin C espacés de
61 minutes, horloge injectée :

```
MESURE plusAncienneDatePronostic = null
MESURE passage 1 : curseur=90   etat=termine
MESURE passage 2 : curseur=180  etat=termine
MESURE passage 3 : curseur=270  etat=termine
MESURE passage 4 : curseur=360  etat=termine
MESURE passage 5 : curseur=450  etat=termine
MESURE lignes avant = 3   /   lignes après = 3   (resultat=null partout)
```

`[DÉRIVÉ]` **Cause exacte** : la remise à `'0'` du curseur était conditionnée
par `plusAncienne != null`. Or `null` signifie ici « fond indéterminable », et
la condition n'était donc **jamais** satisfaite. Le curseur reculait de 90 jours
à chaque passage réussi, examinant des fenêtres de plus en plus **anciennes**
donc de plus en plus **vides**, sans jamais atteindre les lignes du stock.

### 14.2 Ce que la reproduction a confirmé de NÉGATIF (aucun de ces défauts)

`[MESURÉ]` Aucune **boucle infinie** (cinq passages bornés, ~150 ms chacun).
Aucune **suppression** (3 lignes avant, 3 après). Aucune **date inventée**
(`2026-02-31` reste `2026-02-31`, elle ne devient pas `2026-03-03`). Aucune
**erreur présentée comme un succès** : l'état `termine` décrivait un lot
réellement traité, ce qui était exact.

### 14.3 Correction minimale

`[DÉRIVÉ]` Quand le fond n'est pas déterminable, le lot suivant **repart du
présent** — exactement comme lorsqu'il dépasserait le fond. C'est le principe
**« le doute conserve »** : on n'affirme jamais que le stock est épuisé, on
revient à la seule fenêtre dont la pertinence soit démontrable. Coût : un lot
par passage, comme avant. Aucune nouvelle table, aucun nouveau champ, aucune
migration.

`[MESURÉ]` Après correction, même base, cinq passages :

```
MESURE passage 1..5 : curseur=0  etat=termine  (chaque passage examiné)
MESURE lignes avant = 3   /   lignes après = 3
```

### 14.4 Le test permanent — groupe W (6 tests)

`[MESURÉ]` `chantier56_e1b_chemin_c_reel_test.dart` → **+31 : All tests passed!**

| Test | Exigence couverte |
|---|---|
| W1 | fond **indéterminable** (`null`) ≠ base vide (3 lignes) ; **aucune date inventée** (`2026-02-31` reste `2026-02-31`) |
| W2 | ★ **aucune dérive** : `[0,0,0,0,0]` (avant correction : `[90,180,270,360,450]`) |
| W3 | **aucune répétition incontrôlée** : les 5 passages examinent la même fenêtre |
| W4 | état `termine` exact pour le lot, mais couverture **non** déclarée achevée |
| W5 | **aucune suppression** : empreintes, contenus et dates intacts après 3 passages |
| W6 | ★ **chemins A et B non bloqués** : une ligne saine ajoutée après 3 passages est raccordée normalement |

`[MESURÉ]` Deux défauts **de mes propres tests** ont été mesurés puis corrigés
(la production n'était pas en cause) : (a) ordre lexicographique attendu faux en
W1 (`'2026-02-30'` < `'2026-02-31'` octet à octet) ; (b) en W6, un 4ᵉ passage à
la même heure était court-circuité par la fenêtre d'une heure (R2) et ne
prouvait donc rien — l'horloge est avancée de 90 minutes.
