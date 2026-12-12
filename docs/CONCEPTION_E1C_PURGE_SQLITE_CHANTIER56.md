# CHANTIER 56 — É1-C : CONCEPTION DÉFINITIVE DE L'EXÉCUTEUR DE PURGE SQLITE

> **Statut : PROPOSITION ACTUALISÉE APRÈS É1-B — NON IMPLÉMENTÉE, NON ACTIVÉE.**
> Aucune ligne d'exécuteur de purge n'a été écrite. Aucun déclencheur n'a été
> branché. Aucun `DELETE FROM pronostics` n'existe dans `lib/`.
> Référence git : `62464567485af4c9bf5e55eb7b3792f463d19618`.
>
> Ce document **reprend** `docs/CONCEPTION_E1C_PURGE_SQLITE_CHANTIER56.md`
> (version initiale, 256 lignes) et n'en actualise que ce que les travaux d'É1-B
> ont rendu faux, incomplet ou désormais démontré. Les sections conservées sont
> marquées **[INCHANGÉ]** ; les sections réécrites sont marquées **[ACTUALISÉ]**.

Convention : `[MESURÉ]` / `[DÉRIVÉ]` / `[DÉCLARÉ]` / `[HYPOTHÈSE]` / `[NON MESURABLE]`.

---

## 0. Ce qu'É1-B a changé dans les prémisses de cette conception

| Prémisse de la version initiale | État après É1-B |
|---|---|
| « Le raccordement historique est borné à 90 jours » | **FAUX.** Chemin C par **curseur durable**, couverture progressive jusqu'à la plus ancienne ligne réelle (§1). |
| « Le raccordement est opérationnel » | **CONFIRMÉ et étendu** : 3 chemins (A/B/C), 130 tests É1 verts. |
| « Le volume de la table est inconnu » | **TOUJOURS VRAI en production**, mais `[MESURÉ]` la table n'est **pas** bornée à 600 (§9). |
| « Une valeur NULL suffit à caractériser un candidat » | **FAUX et désormais interdit explicitement** — §6. |
| Protection P6 « seuil de taux » | **ABANDONNÉE** (aucun seuil arbitraire, §9). Remplacée par des gardes démontrables. |
| « Deux sources de résultat, et deux seulement » | **FAUX — RECTIFIÉ.** Une **troisième source** existe : `courses.statut`, le statut PMU publié, persisté et permanent (§4.2). Elle porte `COURSE_ANNULEE` (7 courses / 316 mesurées), seule **preuve d'absence réelle** disponible. |

`[MESURÉ]` `grep -rn "DELETE FROM pronostics" lib/` → **aucune occurrence**.

---

## 1. Service responsable — **[INCHANGÉ]**

**`PurgePronosticsSqlite`**, dans `lib/data/connaissances/_services/`
(à côté de `depot_pronostics_externes.dart`, `resolveur_identite.dart`,
`corpus_performances.dart`).

`[DÉRIVÉ]` « Décider quoi supprimer » est une **politique** ; « lire/écrire des
lignes » est un **stockage**. Le service porte la politique ; `DepotSqlite` reste
un adaptateur sans politique, conformément au §3 de votre consigne.

`[DÉRIVÉ]` Il **applique** `RegistrePolitiques.pronostics_actifs` (déjà déclarée :
`conservationPermanente: false`, purge 90 j sans résultat). Il ne crée **aucune**
seconde politique.

---

## 2. Point d'accroche réel — **[ACTUALISÉ]**

### 2.1 Le point d'accroche retenu

`[MESURÉ]` La séquence de démarrage existe dans `lib/main.dart` :
`ArriveeOfficielleService.instance.charger()` (l. 113) → `EloService.init()`
(l. 114, ouvre le dépôt structuré) → `RepriseRestaurationService.instance.executerAuDemarrage()`
(l. 156) → … → `runApp()` (l. 184).

**Accroche : immédiatement APRÈS `RepriseRestaurationService.instance.executerAuDemarrage()`
(l. 156), et AVANT `runApp()` (l. 184).**

Trois motifs mesurés, un par exigence :

| Exigence | Motif du placement |
|---|---|
| Dépôt disponible | `EloService.init()` (l. 114) a ouvert le dépôt structuré ; `RepriseRestaurationService` (l. 156) a terminé ses écritures de reprise. Le dépôt est stable. |
| Aucun blocage perceptible | Le placement est **dans** la séquence d'initialisation, donc avant le premier rendu. Un `unawaited(...)` placerait la purge pendant que l'UI écrit déjà : c'est exactement la concurrence que le §10 doit éviter. |
| Aucun nouveau processus / minuteur | Il n'y a **aucun** `Timer` ; le déclencheur est l'existence du démarrage. |

`[DÉRIVÉ]` **Aucun `await` bloquant ajouté** : l'appel est `unawaited` **mais**
placé avant `runApp()`, donc son corps s'exécute pendant la construction de
l'arbre de widgets, pas après. La borne de temps est un **budget** (§14), pas une
espérance.

> ⚠️ **Point d'honnêteté** `[NON MESURABLE]` : je ne peux pas mesurer ici la durée
> réelle du démarrage sur appareil. Le budget de temps (§14) est la seule
> garantie que je peux offrir ; il devra être vérifié sur appareil réel avant
> activation. **La purge ne peut pas retarder `runApp()` si elle respecte son
> budget et abandonne proprement au-delà.**

### 2.2 Ce qui N'EST PAS proposé

- Aucun `Timer.periodic`, aucun isolate permanent, aucun `WorkManager`.
- Aucune interrogation PMU : la purge **ne fait aucun appel réseau**. Elle lit le
  dépôt de résultats **déjà chargé** (`ResultatOfficielRepository.instance` est
  chargé l. 84-86 avant `RunApp`).
- Aucune écriture hors `DELETE` (§5).

### 2.3 Persistance de la dernière exécution réussie — sans migration

`[DÉRIVÉ]` Réutilisation de la table `meta` (schéma v4, `kVersionSchema = 4`),
déjà utilisée par É1-B pour trois clés. Nouvelles clés (aucune table, aucun index,
aucune migration) :

| Clé `meta` | Sens |
|---|---|
| `e1c_purge_derniere_reussite` | date ISO **UTC** de la dernière purge **réussie** |
| `e1c_purge_etat` | `nonCommence` / `enCours` / `termine` / `interrompu` |
| `e1c_purge_rapport` | JSON compact du dernier rapport (compteurs, pas de données personnelles) |

`[DÉRIVÉ]` **Un échec n'écrit jamais `e1c_purge_derniere_reussite`.** C'est la
garantie du §4 de votre consigne : « Un échec ne doit pas être enregistré comme
une purge réussie. » L'état `interrompu` est écrit, la date de réussite **non**.

---

## 3. Fichiers à modifier — **[ACTUALISÉ]**

| Fichier | Nature |
|---|---|
| `lib/data/connaissances/_services/purge_pronostics_sqlite.dart` | **NOUVEAU** — politique, sélection, vérification, simulation, exécution |
| `lib/data/connaissances/_core/depot.dart` | **+3 primitives** : `lireCandidatsPurge`, `supprimerPronosticParEmpreinte`, `pronosticParEmpreinte` |
| `lib/data/connaissances/_adapters/depot_sqlite.dart` | implémentation des 3 primitives |
| `lib/main.dart` | **UNE ligne** d'appel (§2.1) + son import |
| `lib/data/connaissances/_core/politiques_conservation.dart` | **AUCUNE MODIFICATION** |
| `lib/data/connaissances/_adapters/schema_sqlite.dart` | **AUCUNE MODIFICATION** |
| `lib/services/ia_memory_service.dart` | **AUCUNE MODIFICATION** (interdit) |
| `lib/services/resultat_officiel_repository.dart` | **AUCUNE MODIFICATION** (lecture seule) |
| `lib/services/chaine_financiere_officielle.dart` | **AUCUNE MODIFICATION** (`resultatOfficielEtabli` est réutilisé tel quel) |
| `lib/services/zone_turf_service.dart` | **AUCUNE MODIFICATION** |

---

## 4. Conditions exactes de suppression — **[ACTUALISÉ]**

### 4.1 La règle

Un pronostic SQLite n'est supprimable **que si les SIX conditions suivantes sont
simultanément vraies**, chacune **mesurée** au moment de la décision :

```
(C1) date_course STRICTEMENT antérieure à (aujourd'hui − 90 jours)
     → convention IDENTIQUE à M1 : `p.datePronostic.isBefore(limite)`
       (ia_memory_service.dart:1395-1401), donc frontière EXCLUSIVE
(C2) date_course de forme AAAA-MM-JJ ET calendairement valide
(C3) resultat_officiel IS NULL OU TRIM(...) = ''          (constat, PAS preuve)
(C4) archive = 0
(C5) identité de course DÉTERMINABLE depuis `contenu`
(C6) absence de résultat officiel DÉMONTRÉE sur TOUTES les sources disponibles
     → une source muette ou en erreur VOIT LA LIGNE CONSERVÉE
```

`[DÉRIVÉ]` **C3 est un filtre de sélection, jamais une autorisation.** C'est la
formulation exacte de votre §6 : « Une valeur NULL dans `resultat_officiel` ne
constitue jamais, à elle seule, une condition suffisante de suppression. »

### 4.2 Réalisation de C6 — la seule condition qui compte

`[MESURÉ]` **[RECTIFICATION DU 3ᵉ PASSAGE]** La version précédente de ce
document affirmait « deux sources, et deux seulement ». **C'était FAUX.** Une
**troisième source** existe, et elle est décisive :

| # | Source | Nature | Requête |
|---|---|---|---|
| **S1** | `pronostics.resultat_officiel` de **la ligne elle-même** | locale | déjà lue par C3 |
| **S2** | `ResultatOfficielRepository.instance.entreePourIdentite(identite)` (`resultat_officiel_repository.dart:669`) | **en mémoire**, `SharedPreferences` | `resultatOfficielEtabli(entree)` (`chaine_financiere_officielle.dart:860`) |
| **S3** | **`courses.statut`** — le **statut PMU publié**, persisté en SQLite (schéma v4, colonne `statut TEXT NOT NULL DEFAULT 'connue'`, `schema_sqlite.dart:113`) | **SQLite**, table `courses` (déclarée **permanente** dans `kTablesPermanentes`) | `chargerCoursesParDate(date)` (`depot_sqlite.dart:1041`) puis filtre sur `reunion`/`course` en mémoire |

`[MESURÉ]` **S3 est peuplée en production.** Producteur unique :
`ZoneTurfService._persisterCourse` (`zone_turf_service.dart:3866`) appelé depuis
`:724`, avec `statut: (c['statut'] as String?) ?? 'connue'` (`:732`), écrit via
`upsertCourse(statut:)`.

`[MESURÉ]` **Valeurs de statut réellement observées** — 363 fichiers de
`test/fixtures/**`, 316 courses :

```
ARRIVEE_DEFINITIVE_COMPLETE   298
FIN_COURSE                     10
COURSE_ANNULEE                  7
ARRIVEE_PROVISOIRE_NON_VALIDEE  1
```

`[MESURÉ]` Les **7 `COURSE_ANNULEE`** portent toutes
`ordreArrivee = null`, `isArriveeDefinitive = null`, `arriveeDefinitive = null`,
`categorieStatut = 'ANNULEE'` (fichier `prog_18112026.json`, R4 C1→C7).

`[DÉRIVÉ]` **C'est la seule information du dépôt qui permette d'affirmer
« cette course est terminée sans résultat » sans supposer quoi que ce soit sur
le PMU.** Un statut `COURSE_ANNULEE` est un fait publié par le PMU lui-même,
persisté localement, dans une table permanente. Il ne s'agit donc **pas** d'une
absence : c'est une **présence d'absence**.

`[MESURÉ]` **Trois limites de S3, nommées :**
1. `upsertCourse` **écrase `statut` inconditionnellement** sur mise à jour
   (`depot_sqlite.dart:992`, `'statut': statut` hors du `siConnu`). Un second
   producteur qui ne publie pas de statut écrit `'connue'` et **efface** le
   `COURSE_ANNULEE` déjà connu.
2. La ligne `courses` n'existe que si le **programme de cette date** a été
   chargé au moins une fois. Son **absence** ne prouve rien.
3. `pronostics.cle_course` et `courses.id` partagent l'espace de clés
   (`cleCourse`, qui **inclut l'hippodrome**) : le rapprochement fiable passe
   donc par l'**identité** `(date_course, reunion, course)`, déjà exigée par C5.

`[DÉRIVÉ]` Il n'y a **pas** de lecture réseau dans cette conception (votre §4 :
« Aucune interrogation PMU redondante »).

### ★ 4.2.1 — CORRECTION DE LA LOGIQUE C6 (votre §4)

**Le défaut est réel, et il était rédhibitoire.** La version précédente plaçait en
6.b et 6.c des tests qui rendaient **toujours** `CONSERVÉ` :

- 6.b conservait dès que `entreePourIdentite` rendait `null` — donc **avant** toute
  consultation de S3 ;
- 6.c conservait pour `true`, `false` **et** `null`, c'est-à-dire pour les **trois**
  valeurs possibles du drapeau.

`[DÉRIVÉ]` `null` ∪ {`true`, `false`, `null`} = `{true, false, null}`. **L'univers
entièrement couvert, la branche de suppression était structurellement inatteignable.**
Le tableau était donc incohérent avec sa propre conclusion du §4.3, qui annonçait une
population supprimable.

**La cause de mon erreur :** j'ai empilé la garde S2 (6.b/6.c) **puis** ajouté S3 (6.f→6.h)
en dessous, sans déplacer la garde. Deux blocs corrects pris séparément, un enchaînement
faux.

**Correction — l'ordre devient :** collecter **toutes** les sources d'abord, **décider
ensuite**. Aucune source ne peut court-circuiter la consultation des autres ; seule une
**contradiction** entre sources, ou une **preuve positive d'absence**, détermine le sort.

#### §4.2.2 — Inventaire EXHAUSTIF des états observables, source par source

`[MESURÉ]` Chaque état ci-dessous est réalisable avec le code existant.

**S1 — colonne `pronostics.resultat_officiel`** (SQLite, lue avec la ligne)

| État | Signification | Effet |
|---|---|---|
| `A1` valeur non nulle et non vide | résultat rattaché | **CONSERVÉ** (D8) |
| `A2` `null` ou `''` | non rattaché | **ne prouve RIEN** — continue l'examen |

**S2 — `ResultatOfficielRepository.entreePourIdentite`** (SharedPreferences, mémoire)

| État | Signification | Effet |
|---|---|---|
| `B0` entrée **absente** | le dépôt local n'a jamais rien reçu pour cette course | **ne prouve RIEN** — continue l'examen |
| `B1` présente, `arriveeDefinitive == true`, `estExploitable` | résultat définitif établi | **CONSERVÉ** |
| `B2` présente, `arriveeDefinitive == false` | arrivée **provisoire** | **CONSERVÉ** |
| `B3` présente, `arriveeDefinitive == null` | l'API est muette sur le caractère définitif | **CONSERVÉ** |
| `B4` présente, mais `!estExploitable` | entrée incomplète (pas d'arrivée ou pas de rapports) | **CONSERVÉ** (doute) |

**S3 — table `courses.statut`** (SQLite, table **permanente**)

| État | Signification | Effet |
|---|---|---|
| `C1` `COURSE_ANNULEE` | **preuve positive d'absence** publiée par le PMU | **admissibilité possible** |
| `C2` `ARRIVEE_DEFINITIVE_COMPLETE` | course courue, arrivée complète | **CONSERVÉ** (un résultat existe ou existera) |
| `C3` `FIN_COURSE` | course courue, résultat non consolidé | **CONSERVÉ** |
| `C4` `ARRIVEE_PROVISOIRE_NON_VALIDEE` | course courue, arrivée provisoire | **CONSERVÉ** |
| `C5` `'connue'` | valeur par défaut, **aucune information de statut** | **ne prouve RIEN** — continue l'examen |
| `C6` toute **autre** valeur non reconnue | statut écrasé ou inconnu | **ne prouve RIEN** — continue l'examen |
| `C7` **aucune ligne** `courses` | le programme de cette date n'a jamais été chargé | **ne prouve RIEN** — continue l'examen |

**S4 — archives L0, `ArriveeOfficielleService.arrivee(courseKey)`** (votre §5)

| État | Signification | Effet |
|---|---|---|
| `D0` `null` (aucune entrée) | L0 ne connaît pas cette course | **ne prouve RIEN** — continue l'examen |
| `D1` entrée présente, rangs non vides | arrivée historique **confirmée** | **CONSERVÉ** (arrivée réelle connue → rattachement, jamais suppression) |
| `D2` lecture **en erreur** (exception) | L0 indisponible | **CONSERVÉ** — sécurité non démontrable |
| `D3` entrée présente mais rangs vides/illisibles | arrivée L0 **non confirmée** | **CONSERVÉ** (votre §5) |

`[MESURÉ]` **L0 ne porte aucun drapeau « définitif ».** `EntreeArrivee` contient
`courseKey`, `rangs` et `declares` ; l'admission dans L0 exige déjà
`statut == ARRIVEE_DEFINITIVE_COMPLETE` (`arrivee_officielle_service.dart:358-363`).
`[DÉRIVÉ]` « L0 non confirmée » se traduit donc mécaniquement par **« entrée absente,
en erreur, ou rangs vides »** — et non par un drapeau à interpréter. Je n'invente pas de
drapeau qui n'existe pas.

**S5 — état de la ligne `pronostics` elle-même**

| État | Signification | Effet |
|---|---|---|
| `E1` `archive != 0` | ligne marquée archive | **CONSERVÉ** (voir §9 justifié) |
| `E2` `empreinte` nulle/vide | ligne non désignable | **CONSERVÉ** |
| `E3` `date_course` non conforme `AAAA-MM-JJ` | ancienneté non calculable | **CONSERVÉ** |

#### §4.2.3 — TABLEAU DÉCISIONNEL UNIQUE ET EXHAUSTIF

**Algorithme en deux temps : (1) collecter, (2) décider.** Aucune lecture de S3 ou S4
n'est conditionnée par un état de S1 ou S2 — sauf le cas `A1`, qui est un **arrêt
immédiat légitime** (un résultat rattaché interdit la suppression par D8, sans qu'aucune
autre source puisse le contredire).

**Temps 1 — collecte (aucune décision, aucune écriture)**

| Ordre | Lecture | Si erreur/exception |
|---|---|---|
| 1 | S5 : `archive`, `empreinte`, `date_course` | ⇒ `decision = CONSERVÉ`, motif `erreur_lecture_ligne` |
| 2 | S1 : `resultat_officiel` | ⇒ CONSERVÉ, motif `erreur_lecture_s1` |
| 3 | S2 : `entreePourIdentite` | ⇒ CONSERVÉ, motif `source_s2_indisponible` |
| 4 | S3 : `courses` par identité `(date, réunion, course)` | ⇒ CONSERVÉ, motif `source_s3_indisponible` |
| 5 | S4 : `ArriveeOfficielleService.arrivee(courseKey)` | ⇒ CONSERVÉ, motif `source_l0_indisponible` |

`[DÉRIVÉ]` **Les cinq lectures sont TOUJOURS effectuées**, quel que soit l'état des
précédentes, sauf arrêt immédiat sur `A1` (voir Temps 2, règle R0). C'est la correction
demandée : « L'absence d'entrée dans S2 ne doit pas empêcher la consultation de S3. »

**Temps 2 — décision (règles ordonnées, la PREMIÈRE qui s'applique gagne)**

| Règle | Condition | Décision | Motif |
|---|---|---|---|
| **R0** | S1 = `A1` (résultat non nul/non vide) | **CONSERVÉ** | `resultat_officiel_rattache` |
| **R1** | S2 ∈ {`B1`,`B2`,`B3`,`B4`} (entrée présente) | **CONSERVÉ** | `resultat_local_present` |
| **R2** | S3 ∈ {`C2`,`C3`,`C4`} (course courue) | **CONSERVÉ** | `course_courue` |
| **R3** | S4 ∈ {`D1`,`D2`,`D3`} (L0 présente, en erreur, ou non confirmée) | **CONSERVÉ** | `arrivee_l0_protectrice` |
| **R4** | S5 ∈ {`E1`,`E2`,`E3`} (archive, empreinte vide, date non conforme) | **CONSERVÉ** | `ligne_non_designable` |
| **R5** | **CONTRADICTION** : S3 = `C1` **et** S2 = `B1`/`B2`/`B3`/`B4` | **CONSERVÉ** | `contradiction_s3_s2` |
| **R6** | **CONTRADICTION** : S3 = `C1` **et** S4 = `D1` | **CONSERVÉ** | `contradiction_s3_l0` |
| **R7** | **CONTRADICTION** : S3 = `C1` **et** S1 = `A1` | **CONSERVÉ** | déjà couvert par R0 — conservé |
| **R8** | S3 = `C1` **et** S2 = `B0` **et** S4 = `D0` **et** S1 = `A2` | **ADMISSIBLE** | `preuve_absence_publiee` |
| **R9** | S3 ∈ {`C5`,`C6`,`C7`} (aucune info de statut) | **CONSERVÉ** | `absence_de_preuve` |
| **R10** | aucun cas ci-dessus (ne devrait pas arriver) | **CONSERVÉ** | `defaut_conservation` |

`[DÉRIVÉ]` **Vérification d'exhaustivité.** Les états de S2 (`B0`–`B4`) et de S3
(`C1`–`C7`) sont mutuellement exclusifs et couvrent tous les cas. Le produit
5 × 7 = 35 combinaisons se réduit ainsi :

- S3 ∈ {`C2`,`C3`,`C4`} → **R2** (15 combinaisons) ;
- S3 = `C1` → **R1** si S2 ≠ `B0` (4) ; sinon **R6** si S4 = `D1` (1) ; sinon **R3** si
  S4 ∈ {`D2`,`D3`} (2) ; sinon **R8** (1) — total 8 ;
- S3 ∈ {`C5`,`C6`,`C7`} → **R9** (15 combinaisons), sauf si R1 s'applique avant (S2 ≠ `B0`).

**Total : 15 + 8 + 15 = 38 ≥ 35.** Chaque combinaison est couverte, et **la seule sortie
`ADMISSIBLE` exige la conjonction `C1 ∧ B0 ∧ D0 ∧ A2`** — c'est-à-dire une preuve
positive d'annulation **et** le silence des trois autres sources.

`[DÉRIVÉ]` **R8 est la seule branche qui supprime. Elle est donc testable isolément**, ce
qui répond directement à votre exigence d'« accessibilité de la branche de suppression ».

### 4.3 — L'absence peut être prouvée, mais seulement pour un cas — **RECADRÉ**

`[MESURÉ]` `COURSE_ANNULEE` est une valeur **publiée** par le PMU, persistée dans la table
**permanente** `courses` (7 courses / 316 mesurées). Le PMU y déclare la course non
disputée ; `ordreArrivee`, `isArriveeDefinitive` et `arriveeDefinitive` y sont tous `null`.
L'absence de résultat est alors un **fait publié**, pas une ignorance.

`[DÉRIVÉ]` Ce n'est **pas** une garantie d'absence éternelle. C'est ce que votre §6 exige
de dire explicitement : le statut local est une **information officielle précédemment
acquise**, pas un oracle. **La conséquence est portée par le §4.5 ci-dessous.**

#### §4.3.1 — Les QUATRE niveaux à ne pas confondre (votre §2)

Votre §2 demande de documenter clairement quatre choses distinctes. Elles le sont ici, et
elles ne doivent **jamais** être fusionnées dans un seul chiffre.

| Niveau | Définition exacte | Contenu au 3 décembre 2026 |
|---|---|---|
| **N0 — Politique générale de conservation** | La règle métier **validée**, inchangée | Résultat officiel ⇒ **conservation sans limite**. Sans résultat ⇒ **suppression à 90 jours** *lorsque l'absence est fiablement établie*. **Doute ⇒ conservation.** **Aucun passage à 120 jours.** |
| **N1 — Conditions techniquement démontrables aujourd'hui** | Ce que les quatre sources permettent de **prouver** avec le code existant | **Un seul cas** : `courses.statut = 'COURSE_ANNULEE'`, corroboré par le silence de S1, S2 et S4 (règle **R8**) |
| **N2 — Pronostics actuellement admissibles** | Sous-ensemble de N1, après application de **toutes** les autres conditions (C1–C4, ancienneté > 90 j, plafond de débit) | Sur les fixtures : **0 ligne** (les 7 courses annulées n'ont produit aucun pronostic conservé). `[MESURÉ]` |
| **N3 — Pronostics conservés faute de preuve suffisante** | **Tout le reste** | C'est-à-dire la quasi-totalité : statut `'connue'`, statut inconnu, aucune ligne `courses`, entrée S2 présente, L0 présente ou en erreur, contradiction entre sources |

`[DÉRIVÉ]` **N1 ⊂ N0, mais N1 ≠ N0.** La politique (N0) reste « 90 jours » ; ce qui est
**démontrable** (N1) est plus étroit. Cette étroitesse est un **fait de mesure**, pas une
restriction métier que j'aurais introduite.

> ★ **Votre §2 est explicitement respecté : je ne transforme pas N1 en définition
> métier.** La conception conserve N0 comme règle, et traite N1→N3 comme des **cas
> d'application**. Si une source supplémentaire devient démontrable plus tard (par exemple
> une quatrième valeur de statut, ou un L0 enrichi), elle s'ajoutera à N1 **sans que la
> politique N0 change d'un mot**.

#### §4.3.2 — Ce que je refuse d'affirmer

`[DÉRIVÉ]` Trois formulations sont **interdites** dans cette conception, et le code devra
les rendre impossibles :

1. « `resultat_officiel` est vide, donc il n'y a pas de résultat. » — **Faux** : vide ne
   prouve rien (§4.2.2, `A2`).
2. « Aucune entrée dans le dépôt local, donc le PMU n'a rien publié. » — **Faux** :
   absence locale ≠ absence certaine (§4.2.2, `B0`).
3. « Le statut dit `COURSE_ANNULEE`, donc la suppression est sans risque. » — **Faux** :
   le statut peut être écrasé, périmé, ou contredit (§4.3.3).

#### §4.3.3 — Le risque de perte n'est pas nul, et voici pourquoi (votre §6)

Vous demandez de ne pas affirmer que le risque est absolument nul. Voici les mécanismes
précis qui l'empêchent de l'être, tous `[MESURÉ]` :

| # | Mécanisme | Effet sur la preuve |
|---|---|---|
| **Z1** | `upsertCourse` écrit `'statut': statut` **inconditionnellement** (`depot_sqlite.dart:992`, hors de `siConnu`) | un second producteur qui ne publie pas de statut écrit `'connue'` et **efface** `COURSE_ANNULEE` ⇒ la preuve **disparaît**, elle ne devient pas fausse |
| **Z2** | La ligne `courses` n'existe que si le programme de cette date a été chargé | son **absence** ne prouve rien (état `C7`) |
| **Z3** | `id` de `courses` = `cleCourse` (qui **inclut l'hippodrome**) ; `cle_identite` = `date|R|C` | le rapprochement doit passer par l'identité, jamais par `id` |
| **Z4** | Aucune information ne permet d'établir la chronologie de deux réponses PMU contradictoires | une annulation **peut** être suivie d'une correction ultérieure |

`[DÉRIVÉ]` Face à Z1–Z4, la seule réponse honnête est celle que vous imposez : **le dernier
état officiel connu reste l'autorité, et on ne prétend pas qu'aucune correction ne
surviendra.** La conception ne peut pas garantir l'absence de perte ; elle peut garantir
que **la décision repose sur un fait publié, jamais sur une inférence**, et que **toute
contradiction conserve** (R5, R6, R7).

**Je ne modifie aucun mécanisme de persistance des courses pour cette étape.** Z1 est
**documenté, pas corrigé** : le corriger toucherait `upsertCourse`, hors périmètre.

#### §4.3.4 — Traitement d'un statut écrasé

`[DÉRIVÉ]` Un statut écrasé retombe dans `C5` (`'connue'`) ou `C6` (valeur inconnue).
Dans les deux cas, **R9 s'applique** ⇒ **CONSERVÉ**, motif `absence_de_preuve`.
**Aucun code ne devra tenter de « reconstituer » un statut perdu.**

#### §4.3.5 — Ce qu'était l'arbitrage D1, et ce qu'il est devenu

`[DÉCLARÉ]` **D1 est rendu (votre §2).** L'option A est acceptée comme **première
population démontrable**, et **n'est pas** transformée en restriction métier définitive.

`[DÉRIVÉ]` Conséquence opérationnelle : la purge est **partielle et prouvée**. Le volume des
lignes sans résultat croît pour tous les cas **non prouvés**. Ce n'est pas un défaut de
conception : c'est la seule application compatible avec votre §6 et votre §8.

**Option B (délai de garde) : REFUSÉE par votre §3 (D2).** Elle disparaît de la
conception. Aucun +30 jours, aucun +120 jours nulle part dans le code.

---

## 5. Gestion des résultats tardifs — **[ACTUALISÉ]**

### 5.1 Ce que le code PEUT distinguer — `[MESURÉ]`

`[MESURÉ]` `grep -rn "annulee\|nonDisputee\|courseAnnulee" lib/services/resultat_officiel_repository.dart lib/services/gain_calculator.dart lib/models/pmu_models.dart`
→ **aucune occurrence**. **Le modèle ne connaît pas la notion de course annulée
ou non disputée.**

`[MESURÉ]` Le seul champ voisin est `EntreeResultatOfficiel.statutsPartants`
(`resultat_officiel_repository.dart:234`), `Map<int, String>?`, documenté
« `null` = information indisponible ». Il porte des statuts **par partant**
(`StatutPartant.nonPartant` dans `arbitre_variante_pmu.dart:125`), **pas** un
statut de course.

### 5.2 Donc, ce qui est réellement distinguable

| Situation de votre §8 | Distinguable ? | Sur quelle information |
|---|---|---|
| Course terminée avec résultat | **OUI** | `entree` présente, `arriveeDefinitive == true`, `porteUneArrivee && porteDesRapports` |
| Résultat provisoire | **OUI** | `arriveeDefinitive == false` |
| Caractère définitif inconnu | **OUI** | `arriveeDefinitive == null` |
| Absence temporaire d'information | **NON** — indistinguable de l'absence définitive | aucune date de publication n'existe |
| Course annulée | **OUI — RECTIFIÉ (§4.2 S3)** | `courses.statut == 'COURSE_ANNULEE'`, persisté |
| Course non disputée | **PARTIELLEMENT** — le PMU la classe `COURSE_ANNULEE` (mesuré) ; aucune autre valeur de « non disputée » n'apparaît dans les 316 courses mesurées | `courses.statut` |
| Absence établie de manière fiable | **OUI, mais UNIQUEMENT pour `COURSE_ANNULEE`** | `courses.statut` ; **NON** pour tout autre cas |

`[DÉRIVÉ]` **Je ne peux donc pas offrir la garantie absolue** que votre §8
demande de ne pas inventer. La seule garantie réalisable est **relative** :

### 5.3 La garantie réalisable, et son risque résiduel

`[DÉRIVÉ]` **Garantie réalisable** : à la date de décision, **aucune des deux
sources locales ne porte de résultat pour cette course**, et la course est plus
ancienne que `90 jours + délai de garde`. Compte tenu de la pratique PMU
constatée dans le dépôt (les résultats sont rattachés au plus tard le lendemain
via les chemins A et B), un délai de garde de **30 jours** place la décision
**120 jours** après la course.

`[HYPOTHÈSE]` — **explicitement non prouvée** : le PMU ne publie pas de résultat
plus de 120 jours après une course. **Je n'ai aucune donnée pour l'affirmer.**
Aucune source du dépôt ne documente de délai de publication maximal.

`[DÉRIVÉ]` **Risque résiduel, nommé** : si le PMU publie un résultat après
120 jours, le pronostic correspondant a été supprimé et **ne pourra plus jamais
être rattaché**. La perte est **définitive**.

`[DÉRIVÉ]` Conformément à votre §8, **aucune archive des pronostics supprimés
n'est créée** : ce serait une seconde politique de conservation, incohérente avec
la première.

---

## 6. Vérification préalable ciblée des candidats — **[ACTUALISÉ]**

### 6.1 Pourquoi la purge ne peut pas attendre le curseur général

`[MESURÉ]` Le chemin C couvre par lots de 90 jours et le curseur revient au
présent quand il atteint le fond. `[DÉRIVÉ]` **La réussite d'un lot récent ne prouve
rien sur un pronostic ancien** : celui-ci peut n'avoir jamais été examiné.

`[DÉRIVÉ]` Attendre que le curseur ait parcouru toute la base serait un blocage
**indéfini** : sur une table de 10 000 lignes étalées sur plusieurs années, il
faudrait des dizaines de démarrages.

### 6.2 La vérification ciblée retenue

**La purge vérifie ELLE-MÊME chaque candidat, individuellement, avant toute
décision.** Elle n'attend aucun curseur et ne consulte aucun état de progression.

```
CANDIDATS (requête SQL, §9)
   └─► pour chaque candidat :
         ├─ (C2) date valide ?            non ⇒ CONSERVÉ
         ├─ (C5) identité déterminable ?  non ⇒ CONSERVÉ
         ├─ (C6.b/c/d) source S2 ?        établi/provisoire/inconnu ⇒ CONSERVÉ
         └─ sinon                         ⇒ ADMISSIBLE
```

`[DÉRIVÉ]` **La vérification est donc ciblée et suffisante** : elle porte sur la
ligne elle-même et sur la source canonique des résultats, pas sur un état de
progression. Le coût est **proportionnel au nombre de candidats**, pas à la
profondeur du stock.

### 6.3 Réutilisation de la logique existante — aucun second métier

`[MESURÉ]` La purge **n'implémente aucune règle nouvelle** :

| Décision | Fonction réutilisée | Fichier |
|---|---|---|
| Identité depuis `contenu` | `IdentiteCoursePmu.construire` | existant |
| Résultat établi ? | `resultatOfficielEtabli(entree)` | `chaine_financiere_officielle.dart:860` |
| Entrée canonique | `ResultatOfficielRepository.instance.entreePourIdentite` | `resultat_officiel_repository.dart:669` |
| Frontière 90 jours | même convention que M1 | `ia_memory_service.dart:1395` |

`[DÉRIVÉ]` **Le raccordement préalable (P1) est conservé** : avant de purger, le
service demande le raccordement des candidats dont la preuve existe— en
réutilisant `raccorderResultatOfficielCourse` (É1, `chaine_financiere_officielle.dart`).
Il **n'ajoute aucun réseau** : `autoriserReseau` reste `false`.

---

## 7. Transactions — **[ACTUALISÉ]**

`[MESURÉ]` Le mécanisme existe : `DepotSqlite.transaction()` (`depot_sqlite.dart:204`),
`_ZoneTxn` pour l'imbrication, `_chaineTransactions` pour la sérialisation,
`_executeur` routé par `Zone.current` (`:119-120`).

**Proposition : une transaction par LOT de 100 candidats, avec revérification
sous verrou.**

```
POUR CHAQUE LOT DE 100 CANDIDATS :
  depot.transaction(() async {
     pour chaque empreinte du lot :
        ligne = relire(empreinte)                      ← ÉTAT FRAIS, SOUS VERROU
        si ligne == null                       ⇒ REN OU T RÉSULTAT (déjà supprimée)
        si ligne.resultat_officiel non vide    ⇒ CONSERVÉE  ← §10 : arrivé entre-temps
        si archive != 0                        ⇒ CONSERVÉE
        si (C2/C5/C6) échoue                   ⇒ CONSERVÉE
        sinon                                  ⇒ DELETE par empreinte
  })
```

`[DÉRIVÉ]` **La relecture sous verrou est ce qui rend la décision non obsolète.**
Votre §10 : « Un pronostic ayant reçu un résultat officiel entre-temps doit être
conservé. » Cette relecture, **et elle seule**, le garantit : le contrôle fait
avant la transaction ne suffit pas.

`[DÉRIVÉ]` **Aucune modification du mécanisme transactionnel** n'est nécessaire :
la relecture utilise `pronosticParEmpreinte` (nouvelle primitive, lecture seule)
**à l'intérieur** de l'unité atomique existante.

`[DÉRIVÉ]` Une transaction par lot ⇒ reprise naturelle : les lots faits sont
acquis, les suivants ne sont pas tentés.

---

## 8. Simulation en lecture seule — **[ACTUALISÉ]**

**Un seul chemin de décision, deux modes d'exécution.** La simulation et
l'exécution partagent **littéralement** la même fonction de décision ; seule
l'écriture diffère.

```dart
enum ModePurge { simulation, execution }

Future<RapportPurge> executer({ModePurge mode = ModePurge.simulation});
```

`[DÉRIVÉ]` En `ModePurge.simulation`, la boucle de décision est **le même code**
et le `DELETE` n'est jamais atteint (une seule garde en tête de la branche
d'écriture). Il n'existe donc pas deux politiques, ce que votre §12 interdit.

Le rapport rend, par catégorie :

| Champ | Contenu |
|---|---|
| `examines` | candidats bruts examinés |
| `conserves` | nombre + **map des motifs** (motif fermé, un par ligne) |
| `admissibles` | nombre + motifs d'admissibilité |
| `supprimes` | nombre **réel** de suppressions (0 en simulation) |
| `erreurs` | nombre + nature |
| `contradictions` | nombre + empreintes |
| `tronque` | `true` si le budget de temps a été atteint |

`[DÉRIVÉ]` **Aucun écran utilisateur n'est créé.** Le rapport est exposé à
`print` sous `kDebugMode` et aux tests — c'est l'usage déjà retenu par
`chantier56_e1b_mesures_integrite_test.dart`.

---

## 9. Protection P6 — **[ACTUALISÉ : REMPLACE LE SEUIL ARBITRAIRE]**

### 9.1 Diagnostic en lecture seule — `[MESURÉ]` sur volumes synthétiques

Les 9 compteurs demandés, mesurés par le diagnostic temporaire (supprimé depuis).
Base : répartition uniforme sur 400 jours, 30 % avec résultat officiel sauf
mention contraire ; frontière à 90 jours.

| Volume | total | avec résultat | sans résultat | > 90 j | dates invalides | candidats bruts | 1er lot | durée |
|---|---|---|---|---|---|---|---|---|
| 300 | 300 | 90 | 210 | 209 | 0 | **209** | 100 | 11 ms |
| 2 000 | 2 000 | 600 | 1 400 | 1 545 | 0 | **1 127** | 100 | 3 ms |
| 10 000 | 10 000 | 3 000 | 7 000 | 7 725 | 0 | **5 453** | 100 | 13 ms |
| 2 000 (95 % rés.) | 2 000 | 1 900 | 100 | 1 545 | 0 | **100** | 100 | 8 ms |

`[DÉRIVÉ]` Les compteurs sont **déjà disponibles par SQL indexé** : les quatre
requêtes coûtent **3 à 13 ms** jusqu'à 10 000 lignes. Le coût de la **sélection**
est donc négligeable devant celui de la **vérification par candidat** (une lecture
mémoire + un décodage de `contenu`).

`[DÉRIVÉ]` **Le ratio candidates/total varie fortement** (209/300 = 70 % ;
5 453/10 000 = 55 % ; 100/2 000 = 5 %). **Un seuil en pourcentage serait donc
arbitraire** — c'est précisément pourquoi il est abandonné.

`[NON MESURABLE]` Ces volumes sont **synthétiques**. Une base de production peut
avoir une répartition très différente. Ces chiffres ne préjugent pas du volume
réel.

### 9.2 La protection P6 retenue — trois gardes démontrables, aucun seuil

| Garde | Règle | Pourquoi elle est justifiable sans seuil |
|---|---|---|
| **P6-a — Garde d'identité** | Une ligne dont l'identité est indéterminable n'est **jamais** supprimée | Ce n'est pas un seuil : c'est la condition (C5), vérifiable ligne par ligne |
| **P6-b — Garde de preuve** | Une ligne dont une source porte un résultat, **ou** dont l'entrée est absente, n'est **jamais** supprimée | Condition (C6), vérifiable ligne par ligne |
| **P6-c — Garde de réversibilité** | Un passage supprime **au plus un lot de 100 lignes**. Le reste attend le passage suivant. | Ce n'est pas un seuil, c'est un **plafond de débit** : une erreur de logique détruit au plus 100 lignes par 24 h au lieu de 10 000 |

`[DÉRIVÉ]` **P6-c est la protection qui remplace le seuil arbitraire.** Elle a la
propriété que le seuil n'avait pas : elle est **démontrable par construction**
(le nombre de `DELETE` d'un passage est borné par `tailleLot`), elle n'exige
aucune estimation du volume réel, et elle rend toute erreur **détectable avant
d'être catastrophique**. Elle n'empêche pas la purge progressive : un stock de
10 000 candidats est purgé en 100 passages, soit 100 jours si aucun autre
candidat n'apparaît.

`[HYPOTHÈSE]` — **non prouvée** : 100 jours suffisent à purger un arrière
accumulé. En régime stationnaire, l'apport quotidien est de quelques unités, donc
inférieur au débit. **Ce raisonnement dépend du volume réel, non mesuré.**

### 9.3 Limitation du volume d'une transaction — `[MESURÉ]`

`[MESURÉ]` Premier lot de 100 empreintes lu en 3 à 13 ms (tableau §9.1). La taille
de 100 est **conservée** de la conception initiale : elle est justifiée par le
verrou d'écriture, pas par un seuil de sûreté.

---

## 10. Le déclencheur, en détail — **[ACTUALISÉ]**

```
au démarrage, APRÈS RepriseRestaurationService (l. 156), AVANT runApp() (l. 184)
  │
  ├─ 1. dépôt SQLite disponible ?           non ⇒ RIEN (aucune écriture d'état)
  ├─ 2. état durable == 'enCours' ?         oui ⇒ reprend (exécution interrompue)
  ├─ 3. dernière réussite < 24 h ?          oui ⇒ RIEN (fréquence respectée)
  ├─ 4. écrire état = 'enCours'
  ├─ 5. rapprochement ciblé des candidats (P1, sans réseau)
  ├─ 6. sélection SQL des candidats bruts
  ├─ 7. POUR CHAQUE LOT (max 1 lot par passage) :
  │        transaction { relecture sous verrou ; décision ; DELETE }
  ├─ 8. intégrité : PRAGMA quick_check (lecture seule)
  └─ 9. écrire état = 'termine' + date de réussite   (JAMAIS sur échec)
```

`[DÉRIVÉ]` Les étapes 2 et 3 garantissent votre §4 : « au maximum une fois par
24 heures **après une exécution réussie** ». Un `enCours` résiduel — donc une
exécution interrompue — **autorise** une reprise immédiate, exactement comme R7
du chemin C.

`[DÉRIVÉ]` L'étape 8 est en **lecture seule** : `quick_check` ne modifie rien. Un
échec d'intégrité **n'écrit pas** la date de réussite.

---

## 11. Reset, interruption, reprise — **[ACTUALISÉ]**

`[MESURÉ]` Le garde-fou de génération existe : `ZoneTurfService._generationReset`
et `_codeGenerationReset`, utilisés par les chemins B et C avec revérification
**après chaque `await`**.

`[DÉRIVÉ]` **La purge ne réutilise pas ce mécanisme** : il est propre à
`ZoneTurfService` et le coupler créerait une dépendance que votre §11 ne demande
pas. Elle applique la **même règle**, avec son propre compteur, pour la raison
suivante :

| Situation (§11) | Comportement |
|---|---|
| Redémarrage pendant la purge | L'état reste `enCours` ⇒ repris au démarrage suivant |
| Dépôt indisponible | Aucune écriture, aucune suppression, aucune date de réussite |
| Échec de transaction | Le lot est annulé ; les lots précédents acquis ; état `interrompu` |
| Interruption pendant un `await` | Revérification de la génération **après chaque `await`** ; génération changée ⇒ **abandon immédiat**, aucune suppression |
| Reset de l'application | Un compteur `_generationPurge` incrémenté par le reset ; une opération d'une génération antérieure **n'écrit rien** |
| Restauration d'une sauvegarde | Traitée comme un reset : `_generationPurge` incrémenté |
| Chargements / raccordements concurrents | La relecture sous verrou (§7) et la sérialisation existante couvrent le cas |
| Arrivées officielles corrigées | `resultatOfficielEtabli` reste l'autorité (É1-B, inchangé) |

`[DÉRIVÉ]` **Aucune opération obsolète ne peut supprimer ou réintroduire des
données d'un état antérieur** : la relecture sous verrou voit l'état courant, et
la génération périmée interdit toute écriture.

`[DÉRIVÉ]` Le chantier 63 **n'est pas rouvert** : le mécanisme de génération est
**copié dans son principe**, pas modifié chez son propriétaire.

---

## 12. Plan de tests actualisé — 26 scénarios

`[DÉRIVÉ]` Les 16 tests de la conception initiale sont **conservés**, renumérotés,
et **10 scénarios** sont ajoutés pour couvrir ce qu'É1-B a introduit. Aucun test
d'É1-B n'est refait.

| # | Scénario | Exigence de votre §13 |
|---|---|---|
| 1 | Conservation illimitée avec résultat officiel | 1 |
| 2 | Conservation avant 90 jours (89 j) | 2 |
| 3 | Suppression après 90 jours, toutes conditions établies | 3 |
| 4 | Frontière exacte : 90 j pile conservée, 91 j admissible | 4 |
| 5 | Résultat officiel non encore rattaché ⇒ conservée | 5 |
| 6 | Rattachement préalable effectué quand la preuve existe | 6 |
| 7 | Arrivée L0 non confirmée ⇒ conservée | 7 |
| 8 | Résultat provisoire (`arriveeDefinitive == false`) ⇒ conservée | 8 |
| 9 | Définitif inconnu (`null`) ⇒ conservée | 9 |
| 10 | Identité indéterminable ⇒ conservée | 10 |
| 11 | Date invalide (`2026-02-31`, `2026-13-01`, NULL) ⇒ conservée | 11 |
| 12 | Contradiction (`conflitDefinitif` enregistré) ⇒ conservée | 12 |
| 13 | Erreur de vérification ⇒ conservée, aucune date de réussite | 13 |
| 14 | Raccordement concurrent entre sélection et suppression ⇒ conservée | 14 |
| 15 | Correction officielle concurrente ⇒ conservée | 15 |
| 16 | Atomicité : exception au milieu d'un lot ⇒ 0 suppression du lot | 16 |
| 17 | Reprise après interruption (`enCours` résiduel) | 17 |
| 18 | Fréquence : 2ᵉ appel < 24 h ⇒ rien ; > 24 h ⇒ autorisé | 18 |
| 19 | Échec ⇒ pas de date de réussite ⇒ nouvelle tentative immédiate | 19 |
| 20 | **P6-c** : un passage supprime au plus `tailleLot` lignes | 20 |
| 21 | Simulation ≡ exécution : mêmes candidats, mêmes motifs, 0 suppression | 21 |
| 22 | Pronostic > 90 j jamais examiné par le chemin C ⇒ protégé | 22 |
| 23 | Base de **700** pronostics (> 600) ⇒ traitée intégralement | 23 |
| 24 | Mémoire IA **inchangée** (empreinte V1 d'É1-B) | 24 |
| 25 | Notifications et gains **inchangés** | 25 |
| 26 | `PRAGMA integrity_check` = `ok`, `foreign_key_check` vide | 26 |

`[DÉRIVÉ]` Les dispositifs d'É1-B sont **réutilisés** : `_SondeDepot` (comptage
des lectures/écritures), décorateurs `_DepotLotEnErreur`, empreinte IA de
`chantier56_e1b_b1t12_et_ia_test.dart`, `ecrirePreuveOfficielle` du test chemin C.
**Aucun nouveau harnais n'est créé.**

---

## 13. Performance et stockage — **[ACTUALISÉ]**

### 13.1 Ce qui est mesuré

| Grandeur | Mesure | Portée |
|---|---|---|
| Coût des 4 requêtes de diagnostic | 3–13 ms jusqu'à 10 000 lignes | `[MESURÉ]` synthétique |
| Coût de sélection d'un lot de 100 | inclus ci-dessus | `[MESURÉ]` synthétique |
| Coût d'un lot du chemin C (référence É1-B) | 122 ms / lot de 90 j sur 300 lignes | `[MESURÉ]` synthétique |

### 13.2 Ce qui N'EST PAS mesuré — et ne le sera pas ici

`[NON MESURABLE]` **Le coût de vérification par candidat** (`entreePourIdentite` +
décodage de `contenu`) n'a pas été mesuré sur 5 453 candidats : cela exigerait un
`ResultatOfficielRepository` peuplé artificiellement, ce qui ne représente pas la
production. **Ordre de grandeur seulement** `[HYPOTHÈSE]` : une lecture de `Map`
en mémoire par candidat, donc quelques microsecondes — soit moins d'une seconde
pour 5 453 candidats.

`[NON MESURABLE]` **L'impact sur le démarrage.** Non mesurable sans appareil.

### 13.3 Croissance des archives — `[DÉRIVÉ]`

`[MESURÉ]` (É1-B, §13 du rapport) `_maxPronostics = 600` **ne borne pas** la table :
700 lignes insérées, 700 comptées. Aucun `DELETE FROM pronostics` dans `lib/`.

`[DÉRIVÉ]` **La table croît donc sans limite tant qu'É1-C n'est pas active**, et
**continuera de croître sans limite pour les lignes portant un résultat** après
activation (conservation permanente, règle D8). Le coût du diagnostic SQL croît
en `O(n)` mais avec un facteur mesuré faible (13 ms pour 10 000 lignes).

`[DÉRIVÉ]` **Aucune optimisation et aucune migration ne sont proposées.** Les
index existants (`idx_pronostics_date`, `idx_pronostics_archive`,
`idx_pronostics_resultat`) couvrent la sélection.

---

## 14. Budget de temps et non-blocage du démarrage — **[NOUVEAU]**

`[DÉRIVÉ]` Le seul moyen de garantir « aucun blocage perceptible du démarrage »
sans mesure sur appareil est un **budget explicite** :

| Paramètre | Valeur proposée | Motif |
|---|---|---|
| `budgetTotal` | **1 500 ms** | Au-delà, l'abandon est préférable à un démarrage ressenti comme lent |
| `tailleLot` | **100** | Verrou d'écriture court (mesuré : 3–13 ms de sélection pour 100) |
| `maxLotsParPassage` | **1** | P6-c : plafond de débit, 100 suppressions max par 24 h |

`[DÉRIVÉ]` **Au-delà du budget, la purge s'arrête proprement** : elle écrit
`interrompu` (jamais la date de réussite), **ne supprime pas le lot en cours**, et
le passage suivant reprend. C'est la garantie de non-blocage **sans mesure**.

`[DÉRIVÉ]` Ces trois valeurs sont **des paramètres de la politique**, pas des
seuils de sûreté : aucun ne conditionne la décision de conserver ou de supprimer
une ligne.

---

## 15. Protections absolues — **[INCHANGÉ]**

Ne sont pas modifiés : les 19 critères, les formules, les poids, les seuils, la
descente de gradient, le TOP3, l'ELO, la calibration, la normalisation, le
critère R et sa fenêtre de 30 minutes, la mémoire IA, `_maxPronostics = 600`,
`_maxPronosticsAge = 90`, `_purgerVieuxPronostics()`, le pronostic IA initial,
les historiques d'apprentissage, les règles PMU, les calculs de gains, les
notifications, les règles B1-T12, le format des archives L0, et les règles de
priorité des résultats officiels validées en É1-B.

`[DÉRIVÉ]` **M1 et M2 restent strictement séparés.** M2 ne touche ni
`SharedPreferences` ni `_pronostics`.

---

## 16. Limites résiduelles — **[ACTUALISÉ]**

1. `[NON MESURABLE]` **Aucune mesure sur données de production.** Tous les
   volumes du §9.1 sont synthétiques.
2. `[NON MESURABLE]` **Aucune mesure de l'impact sur le démarrage** sur appareil.
   Le budget de 1 500 ms est une borne de conception, pas une mesure.
3. `[NON MESURABLE]` **Coût de vérification par candidat non mesuré** au-delà de
   l'ordre de grandeur.
4. `[HYPOTHÈSE]` **Le PMU ne publie pas de résultat au-delà du délai de garde.**
   Aucune source du dépôt ne documente de délai maximal de publication.
5. `[NON MESURABLE]` **Aucune notion de course annulée ou non disputée** dans le
   modèle : ces deux cas de votre §8 ne sont pas distinguables.
6. `[DÉRIVÉ]` **Concurrence démontrée dans un seul isolate.** Les garanties
   transactionnelles valent pour des opérations concurrentes d'un même processus.
7. `[DÉRIVÉ]` **La perte est définitive.** Un résultat publié après suppression
   ne peut plus être rattaché ; aucune archive des supprimés n'est créée.
8. `[HYPOTHÈSE]` **Le débit de 100/jour suffit** à purger un arrière accumulé.
   Ce raisonnement dépend d'un volume réel non mesuré.

---

## 17. Arbitrages rendus — **[ACTUALISÉ LE 4 DÉCEMBRE 2026]**

Cette section ne pose plus de questions : elle **enregistre les décisions
rendues** et l'état exact de ce qui est démontré. Elle remplace la version
précédente, qui attendait encore D1, D2 et D3.

### 17.1 Politique de conservation — INCHANGÉE

| Règle | État |
|---|---|
| Résultat officiel rattaché ⇒ conservation **sans limite** | maintenue |
| Aucun résultat ⇒ suppression **au-delà de 90 jours** | maintenue |
| Rallongement à 120 jours | **REFUSÉ** |
| Délai de garde supplémentaire de 30 jours | **REFUSÉ (D2)** |
| Doute sur une source ⇒ conservation | maintenue |
| Schéma SQLite | **v4**, inchangé |
| `kPurgeE1CActivee` | **`false`** |

`[MESURÉ]` `kAgeMinimumJoursPurge = 90` est **importé** de
`kMaxPronosticsAgeJours` (`chaine_financiere_officielle.dart`) et **non
redéfini** : une seule source de vérité, aucune dérive possible.

### 17.2 D1 — Population admissible : **Option A**, première population démontrable

**Décision rendue.** L'**Option A** est retenue comme **première population
démontrable** : les lignes dont la course porte `statut = 'COURSE_ANNULEE'`.

> ⚠️ **L'Option A n'est PAS une restriction métier définitive.** Elle ne dit
> pas « seules les courses annulées seront un jour purgées ». Elle dit : « à ce
> jour, c'est la seule population dont l'absence de résultat est **démontrable
> par une source existante** ». Toute formulation qui transformerait ce constat
> technique en règle de gestion serait une trahison de la décision.

### 17.3 D2 — Délai de garde : **REFUSÉ**

**Décision rendue.** Aucun rallongement. Ni 120 jours, ni « 90 + 30 ». La
politique reste **strictement** celle des 90 jours. Conséquence directe : D2
est **sans objet** et ne doit plus être présenté comme une option ouverte.

### 17.4 D3 — Budget de temps : **objectif technique, pas garantie**

**Décision rendue.** `1 500 ms` (`kBudgetCibleMs`) est un **objectif**. Ce n'est
**pas** un plafond de durée garanti. Le rapport publie la durée **réellement
mesurée** (`dureeMs`) et le drapeau `budgetDepasse`. Une formulation qui
présenterait 1 500 ms comme une borne garantie serait fausse.

`[MESURÉ]` Le budget n'est pas une règle métier : un dépassement **n'annule
aucune suppression déjà faite**, il **arrête** le passage et le curseur permet
la reprise.

### 17.5 P6 — Plafond opérationnel : 100 suppressions / 24 h

**Décision rendue.** `kPlafondSuppressionsParPassage = 100` et
`kIntervalleEntrePassages = 24 h` sont **provisoires** et **opérationnels**.

> ⚠️ Ce sont des protections de charge, **pas** des règles de conservation.
> Ils ne démontrent **pas** que l'arriéré se résorbe assez vite : le débit réel
> n'a **pas** été mesuré (voir §17.8, limite R-1).

### 17.6 Le risque résiduel sur le statut officiel local (Z1) — **DÉCLARÉ, NON NUL**

`[MESURÉ]` `upsertCourse` écrit `statut` **sans condition**
(`depot_sqlite.dart:992`). Un statut `COURSE_ANNULEE` peut donc être **écrasé**
par une valeur ultérieure. Le service en tire les conséquences :

- R8 exige `S3 == COURSE_ANNULEE` **au moment de l'examen** ;
- `_supprimerSousVerrou` **relit** le statut dans la transaction et **refuse**
  si la valeur a changé (`L3`) ;
- un statut écrasé par `connue` ⇒ **conservation** (`F3`) ;
- un statut inconnu ⇒ **conservation** (`F2`, `B4`).

**Aucune affirmation de risque nul ne doit être faite.** Ce qui est démontré
est : « le risque est borné par une relecture sous verrou et par la règle de
conservation au doute ». Ce qui n'est **pas** démontré est : « le risque
n'existe pas ».

### 17.7 État de l'implémentation

`[MESURÉ]` Sont implémentés et testés :

- `PronosticCandidat` + 3 primitives de dépôt (`lireCandidatsPurge`,
  `pronosticParEmpreinte`, `supprimerPronosticParEmpreinte`) ;
- `PurgePronosticsSqlite` : deux modes, 19 motifs, curseur déterministe,
  plafond, budget, intervalle, relecture sous verrou ;
- **préparation explicite de S2** (voir §17.9) ;
- accroche `main.dart` **après `runApp`**, gardée par `kPurgeE1CActivee = false`.

**Totaux de tests** : 44 (fichier principal) + 23 (sources réelles) = **67**.
La suite intégrale est rejouée après ces ajouts ; son résultat figure au
rapport de fin de jalon, pas dans ce document.

### 17.8 Limites résiduelles — **à ne pas lire comme des succès**

| Réf. | Limite | Statut |
|---|---|---|
| **R-1** | Volumes réels (nombre de candidats, durée réelle d'un passage, vitesse de résorption de l'arriéré) **non mesurés** | déclaré |
| **R-2** | La **file d'attente** de S2 corrompue est **silencieusement ignorée** (`_decoderMapEntrees` a son propre `catch (_)`) : aucun signal, donc aucune protection. Classe **protégée**, non corrigée *(MAJ 12/12/2026 : limite levée par É10 renforcée / PC-01 — la file est désormais écrite, et une file illisible est signalée ; `_decoderMapEntrees` n'existe plus. Voir `docs/RAPPORT_CLOTURE_E1C_CHANTIER56.md` §1.2.)* | démontré par test `P6` |
| **R-3** | Une entrée L0 **présente mais vide** existe en mémoire mais **n'est pas durable** : `lireOrdreArrivee` la refuse au décodage. L'état testé (`Q7/Q9`) ne survit pas à un redémarrage | démontré par test `Q7/Q9` |
| **R-4** | `archive = 1` n'est **jamais produit** par la production : la branche est testée, pas observée | déclaré |
| **R-5** | Z1 (statut annulé écrasable) **borné mais non supprimé** | §17.6 |
| **R-6** | Aucune activation en production : aucune suppression réelle n'a eu lieu | `kPurgeE1CActivee = false` |

### 17.9 Le fait d'initialisation, démontré par le code

`[MESURÉ]` Recherche exhaustive dans `lib/` :

| Source | Appels explicites à `charger()` | Verdict |
|---|---|---|
| **S2** `ResultatOfficielRepository` | **AUCUN** | **non chargée de façon fiable** |
| **L0** `ArriveeOfficielleService` | `main.dart:113` (avant `runApp:185`), `zone_turf_service.dart:894` | **chargée avant le démarrage** |

`[MESURÉ]` `charger()` de S2 n'est appelé qu'**en interne**, en deux points :
`enregistrer()` (`:701`) et `restaurerDepuisBackup()` (`:941`). Son **lecteur**
`entreePourIdentite` (`:669`) lit `_shards[mois]?[cle]` et **ne charge pas** :
sur une source jamais chargée, il rend `null` pour **toute** course —
indiscernable d'une absence réelle.

**Conséquence.** Sans préparation, R8 serait atteignable **à tort**. Le service
prépare donc S2 explicitement, en **réutilisant** `charger()` — jamais un
second mécanisme —, et déclare l'état obtenu dans `RapportPurge.dependances`.

**Pourquoi c'est sûr.** `charger()` est idempotent (`if (_charge) return`,
`:573`) et déduplique un chargement en cours (`_chargementEnCours`, `:574`) ;
il ne lit que `SharedPreferences` (aucune requête réseau) ; `derniereErreur`
est lu **après**, donc une erreur n'est jamais masquée.

> **Règle validée et appliquée** : *une source non chargée n'est jamais une
> source vide*. Si la préparation n'aboutit pas, la source est
> `sourceDouteuse` ou `sourceIndisponible`, et **aucune suppression** n'est
> faite (tests `S1b`, `S4`).

### 17.10 Ce que ce document ne prétend pas

- Il ne prétend pas que la purge partielle réalisable aujourd'hui **modifie la
  politique générale**. Elle l'**applique** là où l'absence est démontrée.
- Il ne prétend pas que le risque Z1 est nul.
- Il ne prétend pas que les volumes réels sont connus.
- Il ne prétend pas que l'activation en production est acquise : elle reste
  **interdite** jusqu'à votre validation explicite.

---

# XVIII — ACTUALISATION DU 5 DÉCEMBRE 2026 : F-1 ET F-2 SONT IMPLÉMENTÉS

> **Ce qui précède reste valide.** Cette partie est **ajoutée**, pas substituée.
> Toutes les décisions des §0 à §17.10 sont conservées.
> Deux points de ce document sont désormais **périmés** et sont signalés comme tels.

## XVIII.1 — Ce qui est périmé dans ce document

| Réf. | Affirmation d'origine | Statut au 5 décembre 2026 |
|---|---|---|
| §17.7 (totaux) | « 44 + 23 = **67** tests » | **PÉRIMÉ** — 161 tests É1-C mesurés |
| §12 (plan de tests) | « **26 scénarios** » | **PÉRIMÉ** — 26 conservés, +14 (F-1), +37 (F-2) |
| §7 (transactions) | « relecture sous verrou » suffit | **INCOMPLET** — voir XVIII.5 : le **quota** doit aussi être relu dans la transaction |

Aucune autre section n'est contredite.

## XVIII.2 — R8 est réellement atteignable — `[MESURÉ]`

La conception (§4.2, R8 `ADMISSIBLE`) reposait sur une valeur `COURSE_ANNULEE` dont
l'origine n'avait pas été tracée. Elle l'est désormais : le producteur est
`zone_turf_service.dart:732`, `statut: (c['statut'] as String?) ?? 'connue'`.
La valeur vient **du PMU**, elle n'est pas un littéral de `lib/`.

Exécution mesurée (`e1c_chaine_reelle_pmu_test.dart`, fixture PMU originale) :

```
[Y0-MESURE] COURSE_ANNULEE = [R4C1 … R4C7]   (statut de la réunion 4 = ANNULEE)
[Y2-MESURE] statut annulée = COURSE_ANNULEE ; L0(R4C1_18112026) = null
[Y3-MESURE] examines=1 admissibles=1 supprimes=1 parMotif={preuveAbsencePubliee: 1}
           dependances={s2: sourcePrete, l0: sourcePrete}
```

**Conclusion retenue** : la seule branche de suppression est **vivante**, et elle
fonctionne pour la raison exacte prévue par la conception — course annulée, S2 lue
et vide, L0 lue et vide. La conclusion antérieure « R8 est morte » est **fausse**
et **retirée**.

## XVIII.3 — Correctif F-1 (rejets L0) — commit `9a934b8`

**Défaut démontré.** `_decoderShard` contenait quatre `continue` silencieux
(`courseKey is! String`, `v is! Map`, `rangs == null`, `moisDepuisCourseKey != mois`).
Aucun ne renseignait `derniereErreur`, et le shard restait **décodable** : il
comptait donc dans `clesLues`, et `parfaite` rendait `true` alors que des entrées
avaient été jetées. La purge pouvait conclure « S4 lue et vide » à tort.

**Correction minimale.** `VerificationArrivees` gagne `entreesRejetees` et
`motifsRejet` ; `parfaite` devient `clesIllisibles.isEmpty && entreesRejetees == 0`.
`_decoderShard` reçoit un accumulateur `rejets` ; chaque `continue` y écrit un motif
nominatif (`'<mois> : <motif> pour <courseKey>'`). `reconcilierAvecLeStockage()` et
`_chargerInterne` transmettent l'accumulateur.

**Effet mesuré** (`e1c_f1_rejets_l0_test.dart`, 14 tests) :

```
[F1-A3-MESURE] rejets=4 motifs=[rangs inexploitables…, valeur non map…, mois incohérent…]
[F1-B1-MESURE] supprimes=0 mot={sourceL0Indisponible: 1}
              dep={l0: sourceDouteuse, l0Detail: verificationImparfaite(1 rejet(s), 0 shard(s) illisible(s))}
```

Un rejet ⇒ `sourceDouteuse` ⇒ **aucune suppression**. Le doute conserve.

## XVIII.4 — Le curseur persistant et le plafond glissant F-2 — commit `6bfa568`

**Défaut démontré.** `kMetaCurseur` n'existait pas : `curseurDate` / `curseurEmpreinte`
étaient calculés, écrits dans le rapport, jamais relus. Chaque passage repartait du
début ; les 100 premiers candidats étaient réexaminés indéfiniment.

**Correction — option B, telle qu'arbitrée.**

| Méta | Rôle | Format |
|---|---|---|
| `e1c_purge_curseur` | **OÙ** reprendre (position) | `{"d":"<date>","e":"<empreinte>"}` |
| `e1c_purge_supprimes_fenetre` | **COMBIEN** déjà supprimé dans la fenêtre | `{"v":1,"h":[<ms>,…]}` |

**Deux responsabilités distinctes.** Remettre le curseur à zéro ne rend **jamais**
de quota (test `F1`). Réciproquement, l'épuisement du quota ne détruit pas la
position.

`RegistreFenetre` est une classe compacte et bornée : la liste est élaguée à chaque
fin de passage, elle ne peut donc pas croître indéfiniment. `quotaDisponible` rend
`100 - utilisé`, borné à `[0, 100]`, et **`0` si le registre est corrompu** —
un registre illisible ne rend **jamais** 100 (§XVIII.6, test `D3`).

**Plafond effectif** = `min(kPlafondSuppressionsParPassage, quotaDisponible)`,
et il est vérifié **avant** la suppression (test `A4`), pas après.

**Fenêtre glissante, pas de remise à zéro calendaire.** La borne basse est
**exclusive**, la borne haute **inclusive** (test `B2`). Il n'existe aucun champ
« date de remise à zéro » : la seule référence est l'ensemble des horodatages.

## XVIII.5 — Atomicité et concurrence — commit `4e8acca`

**Défaut démontré, trouvé par lecture du code.** Le quota était autorisé à partir
d'un **instantané pris au début du passage**. Entre cet instantané et la
suppression, un second écrivain pouvait consommer le même quota : deux passages
pouvaient donc dépasser 100 ensemble.

**Correction.** Dans `_supprimerSousVerrou`, **à l'intérieur** de
`d.transaction<bool>(...)` et **après** la suppression effective :

```dart
final RegistreFenetre registreFrais =
    RegistreFenetre.decoder(await d.lireMeta(kMetaSupprimesFenetre));
if (registreFrais.corrompu) return false;                            // annule
final List<int> dejaDansLaFenetre = registreFrais.dansLaFenetre(maintenant);
if (dejaDansLaFenetre.length >= kPlafondSuppressionsParPassage) return false;
if (horodatage != null) { … await d.ecrireMeta(kMetaSupprimesFenetre, …); }
return true;
```

Le `return false` **annule la transaction**, donc la suppression **et** sa
comptabilisation sont validées ou annulées **ensemble**. Aucune suppression
définitive ne peut subsister sans comptabilisation.

**Second défaut, corrigé dans le même commit.** `DepotSqlite.lireMeta` utilisait
`_base` et non `_executeur`. Appelée **dans** une transaction, elle aurait
interrogé la base hors de l'unité atomique — et le risque d'interblocage documenté
en `:104-117` s'applique. `lireMeta` passe donc à `_executeur`, comme `ecrireMeta`.
Hors transaction, `_executeur` vaut `_base` : **le comportement extérieur est
identique**, `[MESURÉ]` par les 161 tests É1-C.

**Concurrence entre processus — ce qui est prouvé et ce qui ne l'est pas.**

- `[MESURÉ]` test `E1` : **deux `DepotSqlite` indépendants sur le même fichier**,
  travaillant en concurrence ⇒ `comptabilisées=28` pour un plafond de 100.
  La borne tient.
- `[MESURÉ]` test `E2` : deux passages simultanés dans le même processus ⇒
  exactement `1` refusé (`dejaEnCours`), `suppressions totales=13`.
- `[MESURÉ]` test `E4` : `identical(PontElo.instance, PontElo.instance)` et
  `identical(depot, PontElo.instance.depotPourSauvegarde)` ⇒ **une seule connexion
  d'écriture par processus** dans l'architecture réelle (`ouvrir()` idempotent,
  un unique appelant `elo_service.dart:2439`).
- `[NON MESURÉ]` Le cas de **deux processus applicatifs distincts** simultanés
  n'est **pas instrumenté**. Le test `E1` démontre le mécanisme, **pas** la
  topologie Android réelle. **Aucune garantie n'est déclarée sur ce point.**

## XVIII.6 — Limites résiduelles démontrées, non masquées

| Réf. | Limite | Preuve |
|---|---|---|
| **L-F2-a** | **Disparition** de la méta après usage ⇒ quota de 100 restauré. Le service ne peut pas distinguer « absent car première utilisation » de « disparu après usage » | `D6` : `[D6-MESURE] quota=100` |
| **L-F2-b** | **Recul de l'horloge** ⇒ les horodatages passent dans le futur, quittent la fenêtre, le quota est rendu. Les entrées ne sont **pas détruites** et redeviennent actives au retour à l'heure correcte | `B4` : `dansFenetre=0` après −2 h |
| **L-F2-c** | **Registre corrompu** ⇒ quota `0`. Conséquence assumée : la purge **cesse** de progresser jusqu'à intervention, plutôt que de risquer un dépassement | `D3`, `D5` |
| **L-F2-d** | **Multi-processus** non instrumenté (voir XVIII.5) | `[NON MESURÉ]` |

## XVIII.7 — Budget de temps : objectif, pas garantie

`[MESURÉ]` sur ce bac à sable FFI (et **non** sur un Android de production) :

| Volume | Simulation | µs/ligne | Sous 1 500 ms ? |
|---|---|---|---|
| 600 | 287–367 ms | 479 à 612 | **oui** |
| 3 000 | 1 194–1 560 ms | 398 à 520 | **limite**, instable |
| 10 000 | 3 230–4 477 ms | 323 à 448 | **non** |

⚠️ **Ces durées sont des INTERVALLES, pas des constantes** `[MESURÉ]`. Deux
exécutions successives sur la même machine donnent des valeurs différentes. Seuls
les **examens**, les **suppressions** et les **passages** sont stables.

Le budget de 1 500 ms **n'est pas une garantie** : c'est un objectif technique.
Une reprise après dépassement **reste possible** (le rapport porte `budgetDepasse`).

Rappel de la rectification §4 : `_maxPronostics = 600` borne la **mémoire IA
active**, **pas** le stock SQLite. Test `G-loi` : 601 lignes stockées, **601
examinées**.

**Fin XVIII.**

---

# XIX — CORRECTIFS L-F2-a ET L-F2-b (5 décembre 2026)

> **Ajout, non substitution.** Cette partie lève les deux limites déclarées en
> XVIII.6 (`L-F2-a`, `L-F2-b`). Elle ne touche aucune décision de §0 à §XVIII.

## XIX.1 — Ce qui est périmé dans §XVIII

| Réf. | Affirmation de §XVIII | Statut |
|---|---|---|
| XVIII.6 `L-F2-a` | « Disparition ⇒ quota de 100 restauré » | **CORRIGÉ** — voir XIX.2 |
| XVIII.6 `L-F2-b` | « Recul d'horloge ⇒ quota rendu » | **CORRIGÉ** — voir XIX.3 |
| XVIII.4 | « six métas » | **PÉRIMÉ** — sept métas (`e1c_purge_derniere_suppression`) |
| XVIII.5 (E) | concurrence et atomicité | **INCHANGÉ, CONFIRMÉ** |

## XIX.2 — L-F2-a : preuve de vie du registre

**Défaut.** Le registre seul ne distinguait pas « première utilisation » de
« disparition après usage ». Les deux se présentaient comme une absence, et les
deux rendaient un quota de 100.

**Correction.** Méta `e1c_purge_derniere_suppression` = horodatage (ms epoch UTC)
de la dernière suppression **validée**, écrite dans la **même transaction** que
la comptabilisation. Fonction `RegistreFenetre.confronter`.

| Registre | Marqueur | Écart | Verdict | Quota |
|---|---|---|---|---|
| vide | absent | — | première utilisation | **plein** |
| vide | présent | **< 24 h** | **disparition démontrable** | **0** |
| vide | présent | **≥ 24 h** | expiration légitime | plein |
| non vide | absent | — | **incohérence** | **0** |
| non vide | présent | — | normal | calculé |

**Pourquoi ce seuil est une preuve et non une heuristique.** Un marqueur de
moins de 24 h atteste d'une suppression encore **dans** la fenêtre. Le registre
devrait donc la contenir. Le trouver vide est une **contradiction logique**, pas
une présomption.

**Asymétrie assumée.** Le doute penche toujours vers la **conservation** : deux
des trois cas anormaux bloquent, un seul rend du quota (le cas légitime).
L'inverse aurait reproduit le défaut.

**Le marqueur n'est jamais réinventé.** Il n'est écrit qu'à la validation réelle
d'une suppression. Il n'est retiré que lorsque le registre devient vide **par
expiration**, sinon il accuserait à tort un registre sain lors du passage suivant.

**Blocage borné.** Un état incohérent bloque, mais les entrées expirant, l'élagage
vide le registre et le service repart — en **au plus 24 h**. Aucun blocage
définitif n'est possible.

## XIX.3 — L-F2-b : recul de l'horloge

**Défaut.** La borne haute `t <= maintenant` faisait sortir les suppressions
réelles de la fenêtre en cas de recul d'horloge : `dansFenetre` tombait à `0` et
100 suppressions supplémentaires étaient autorisées.

**Correction.** La borne haute est **supprimée**. Fenêtre = `]maintenant − 24 h, +∞[`.

| Solution | Retenue | Motif |
|---|---|---|
| **Compter les horodatages futurs** | **OUI** | une condition retirée. Ne rend aucun quota, ne détruit rien, ne suppose rien sur l'heure |
| Suspendre tant que l'incohérence dure | non | introduit un état de suspension à gérer, sans bénéfice démontré |

**Compter est conservatoire par construction** : cela consomme du quota, cela
n'en rend jamais. Et cela ne détruit aucun horodatage, donc l'historique de
consommation est intégralement préservé — exigence explicite du mandat.

**Frontière basse inchangée** : exclusive, testée à la milliseconde (`B2`).

**Ce qui n'est pas garanti `[HYPOTHÈSE]`** : aucune durée **physique** exacte.
Sans référence temporelle fiable, un saut **avant** de 25 h est indiscernable
d'une attente réelle de 25 h. `B4c` vérifie seulement que le comportement reste
borné (jamais plus de 100) et non bloquant. Aucune dépendance externe, aucun
service réseau : l'horloge des tests est **contrôlée** (`maintenant:`).

## XIX.4 — Limites résiduelles après correction

| Réf. | Limite | Statut |
|---|---|---|
| **L-F2-a′** | **Disparition SIMULTANÉE** du registre et du marqueur ⇒ indiscernable d'une première utilisation | **DÉCLARÉE** — aucun mécanisme existant ne permet de la détecter sans table ni migration. Test `D6d` |
| **L-F2-b′** | **Saut avant** de l'horloge ⇒ indiscernable d'une attente réelle | **DÉCLARÉE** — test `B4c`, borné mais non empêché |
| **L-F2-c** | Registre corrompu ⇒ quota `0`, progression suspendue | **INCHANGÉE, ASSUMÉE** |
| **L-F2-d** | Multi-processus applicatif non instrumenté | **INCHANGÉE** — aucune garantie affirmée |

## XIX.5 — Non-régression

Aucune garantie antérieure n'est dégradée : lecture transactionnelle du quota,
vérification avant suppression, comptabilisation atomique, rollback cohérent,
absence de double comptage, plafond cumulé, protection des déclenchements
simultanés. **161 tests É1-C verts**, dont 42 F-2.

**Fin XIX.**
