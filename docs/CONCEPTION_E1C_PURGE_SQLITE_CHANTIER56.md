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

Algorithme de C6, dans cet ordre exact :

| Étape | Test | Si vrai |
|---|---|---|
| 6.a | `contenu` décodable → `IdentiteCoursePmu` valide | sinon ⇒ **CONSERVÉ** (C5 échoue) |
| 6.b | `entreePourIdentite(identite)` rend `null` | ⇒ **CONSERVÉ** : entrée absente ≠ preuve d'absence (§6 de votre consigne : « Ne pas assimiler l'absence d'une entrée dans un stockage local à la preuve que le PMU n'a publié aucun résultat ») |
| 6.c | `entree`.arriveeDefinitive == `true` **ou** `false` **ou** `null` | `true` ⇒ **CONSERVÉ** (résultat établi) ; `false` ⇒ **CONSERVÉ** (provisoire) ; `null` ⇒ **CONSERVÉ** (définitif inconnu) |
| 6.d | `resultatOfficielEtabli(entree)` rend non-`null` | ⇒ **CONSERVÉ** |
| 6.e | Une exception, une source indisponible, un `contenu` illisible | ⇒ **CONSERVÉ** |

### 4.3 ★ RECTIFICATION — l'absence peut être PROUVÉE, mais seulement pour un cas

`[MESURÉ]` La source **S3** (§4.2) permet de distinguer un cas réel : une course
porte le statut PMU publié **`COURSE_ANNULEE`**, avec `ordreArrivee = null`,
`isArriveeDefinitive = null`, `arriveeDefinitive = null`. **Le PMU a déclaré la
course non disputée : aucun résultat ne sera jamais publié.** L'absence de
résultat est alors **un fait publié**, pas une ignorance.

C6 est donc réalisée ainsi, à côté de 6.a→6.e :

| Étape | Test | Si vrai |
|---|---|---|
| 6.f | `courses` porte, pour **cette identité** `(date, réunion, course)`, `statut = 'COURSE_ANNULEE'` | ⇒ **S3 fournit la preuve d'absence** : l'admissibilité peut être prononcée si C1–C5 tiennent |
| 6.g | `courses` porte `ARRIVEE_DEFINITIVE_COMPLETE` / `FIN_COURSE` / `ARRIVEE_PROVISOIRE_NON_VALIDEE` | ⇒ **CONSERVÉ** (le PMU a couru : un résultat existe ou existera) |
| 6.h | `courses` porte `'connue'`, une autre valeur, ou **aucune ligne** | ⇒ **CONSERVÉ** : absence de preuve |

`[DÉRIVÉ]` **Conséquence exacte, et c'est le résultat décisif d'É1-C :**

- La population **réellement supprimable** n'est **pas** « tout pronostic sans
  `resultat_officiel` depuis 90 jours ». Elle est **exactement** : « pronostic
  de plus de 90 jours dont la course porte le statut publié `COURSE_ANNULEE` ».
- Cette population est **mesurable** et, sur les fixtures, **petite** : 7 courses
  annulées sur 316 (2,2 %), dont 0 pronostic conservé (les courses annulées
  n'ont produit aucun pronostic externe dans la mesure).
- **Toute autre ligne sans résultat est CONSERVÉE.** La politique « 90 jours »
  s'applique donc **partiellement**, et c'est **la seule application honnête**
  compatible avec votre §6 (« une valeur NULL n'est jamais suffisante ») et
  votre §8 (« ne pas inventer une garantie absolue »).

> ★ **L'arbitrage D1 change donc de nature, et devient plus simple.**
>
> Il ne s'agit plus de choisir entre « ne rien supprimer » et « supprimer sur
> une hypothèse ». Il s'agit de choisir si l'on accepte que la purge soit
> **partielle** : elle ne supprime que les courses **prouvées annulées**, et
> laisse en place les pronostics dont le résultat est simplement **inconnu**
> (course non retrouvée dans `courses`, statut `'connue'`, ou statut effacé par
> un second producteur).
>
> - **Option A (retenue par défaut, conservatrice)** : la purge est
>   **partielle et prouvée**. Aucune perte possible. Le volume des lignes sans
>   résultat croît, mais seulement pour les cas **non prouvés**. C'est
>   l'application **littérale** de votre §2 et de votre §6.
> - **Option B (élargissement)** : ajouter un **délai de garde** pour que
>   l'absence d'entrée devienne une preuve suffisante. Cela **supprime des
>   lignes dont l'annulation n'est pas prouvée** ⇒ perte définitive possible si
>   le PMU publie tardivement. Cette option **modifie la politique** et exige
>   donc votre accord explicite (§8, dernière phrase).
>
> Je ne tranche pas seul. Voir §17.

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

## 17. Point de décision — **[ACTUALISÉ]**

La conception est **complète et non implémentée**. **Trois arbitrages** vous
appartiennent et je ne les trancherai pas seul :

### D1 — La preuve d'absence (le point décisif) — **[RÉDUIT APRÈS LA MESURE DE S3]**

`[MESURÉ]` La source **S3** (`courses.statut`, statut PMU publié et persisté) offre
une preuve d'absence **réelle** pour le seul cas `COURSE_ANNULEE` (7 courses sur
316 dans les fixtures). Le choix se réduit donc à :

- **Option A (par défaut, recommandée)** : purger **uniquement** les lignes dont
  la course porte `statut = 'COURSE_ANNULEE'`, avec `ordreArrivee`/drapeau
  `null`. Purge **partielle mais prouvée**. Aucune perte possible.
- **Option B (élargissement)** : accepter en outre qu'une absence d'entrée
  **au-delà d'un délai de garde** vaille preuve. Cela **sort du périmètre prouvé**
  et **modifie la politique de conservation** ⇒ votre accord explicite requis.

> `[DÉRIVÉ]` **Sans réponse à D1, É1-C ne peut pas être implémentée** : c'est la
> condition (C6), donc le cœur de la décision de suppression.
>
> `[DÉRIVÉ]` **Option A est implémentable sans toucher à la politique** : elle
> applique `pronostics_actifs` (purge 90 j sans résultat) **là où l'absence est
> démontrée**, et conserve partout ailleurs. Option B, non.

### D2 — Le délai de garde — **[NE S'APPLIQUE QU'EN OPTION B]**

`[DÉRIVÉ]` Si **Option A** est retenue (purge des seules courses prouvées
annulées), **aucun délai de garde n'est nécessaire** : une course annulée ne
recevra jamais de résultat. D2 devient sans objet.

Si **Option B** est retenue : **30 jours** après les 90 jours (soit 120 jours au
total) ? Votre §2 fixe la purge à « plus de 90 jours » ; un délai de garde
**repousse** la suppression, il ne la rend pas plus facile.

### D3 — Le budget de démarrage

**1 500 ms** est-il acceptable, ou faut-il un autre plafond ?

---

**Aucune ligne de code de purge ne sera écrite avant votre réponse sur D1, D2
et D3. Aucun push, aucune migration, aucune table `c56_*`, aucune suppression
réelle, aucune activation.**
