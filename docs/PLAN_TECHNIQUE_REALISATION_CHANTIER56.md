# PLAN TECHNIQUE DE RÉALISATION — CHANTIER 56

## Version 2 — corrigée et consolidée après vos arbitrages Q1 à Q5

**Date :** 2026-12-03 (v2)
**Remplace :** la version 1 du même jour. La v1 **n'est pas supprimée** : ses parties factuelles non contredites demeurent valides, et le §0 ci-dessous consigne chaque écart.
**Statut :** proposition soumise à validation. **Aucune étape n'est engagée.**
**Branche :** `main` uniquement. **HEAD :** `ff76f3d46bb20176040821541ddae6b1513c1e2a`
**Périmètre de ce document :** lecture du code, mesure, rédaction. **Aucune écriture dans `lib/` ni `test/`.**

### Convention d'étiquetage

| Étiquette | Signification |
|---|---|
| `[MESURÉ]` | Constaté par lecture du code ou exécution, avec référence de ligne |
| `[DÉRIVÉ]` | Déduction logique explicite à partir d'un `[MESURÉ]` |
| `[DÉCLARÉ]` | Affirmé par un document du projet ou par vous |
| `[HYPOTHÈSE]` | Non démontré. Ne fonde aucune décision |
| `[CORRIGÉ]` | Énoncé antérieur rectifié, avec la cause de l'erreur |
| `[NON MESURABLE]` | Impossible à établir avec l'instrumentation actuelle |

---

# 0. BILAN DE PRISE EN COMPTE DE VOS DÉCISIONS

## 0.1 Ce que j'avais faux — et pourquoi

Je dois nommer mes erreurs avant de les corriger, sans quoi la correction n'est qu'une réécriture.

### Erreur 1 — Inversion de signe sur la condition T−10 **`[CORRIGÉ]`**

J'avais écrit : `acquisLe − heureDepart ≥ 10 min`.

**C'est faux, et l'erreur est de sens, pas de notation.** Avec un départ à 15 h 00 et une acquisition à 14 h 45 : `14:45 − 15:00 = −15 min`, ce qui est **négatif** et donc **faux** alors que le cas est **éligible**. Ma formule niait exactement les cas qu'elle devait accepter.

Formulation correcte retenue :

```
heureDepart − acquisLe ≥ 10 min
⇔  acquisLe ≤ heureDepart − 10 min
```

Vérification sur vos quatre cas, course à 15 h 00 :

| Acquisition | `heureDepart − acquisLe` | Verdict |
|---|---|---|
| 14 h 45 | +15 min | **éligible** |
| 14 h 50 | +10 min | **éligible** (borne atteinte) |
| 14 h 55 | +5 min | **non éligible** |
| 15 h 05 | −5 min | **non éligible** |

**Cause de mon erreur :** j'ai recopié la forme `A − B ≥ seuil` en associant `A` à l'instant d'acquisition par réflexe de lecture « acquisition d'abord », sans vérifier la **dimension** de la différence. Une différence d'instants n'a de signe utile que si l'on sait lequel est l'**antécédent**. Je ne l'ai pas vérifié.

### Erreur 2 — Définition des trois mesures **`[CORRIGÉ]`**

J'avais défini M1, M2, M3 comme des écarts entre **étages de calcul** (brut → +λE → normalisé → affiché). **C'était une confusion de deux objets distincts :**

- les **étages de calcul** d'un même pronostic ;
- les **trois pronostics de référence** B, C, S, qui sont trois objets différents.

Vos définitions, seules retenues :

| Mesure | Définition | Objets comparés |
|---|---|---|
| **M1** | évolution entre le **pronostic IA initial** et l'**analyse IA de contrôle actualisée** | `B → C` |
| **M2** | évolution entre l'**analyse IA de contrôle actualisée** et le **pronostic IA + PMU** | `C → S` |
| **M3** | évolution entre le **pronostic IA initial** et le **pronostic IA + PMU** | `B → S` |

```
M1 = P(C) − P(B)
M2 = P(S) − P(C)
M3 = P(S) − P(B)

M3 = M1 + M2          ← identité algébrique, pas une hypothèse
```

À `λ = 0` : `S = C` ⇒ `M2 = 0` et `M3 = M1`. **`M1` n'est pas nécessairement nul**, puisque `C ≠ B` dès que les données ont évolué entre t₀ et t. Mon affirmation « `M1 = M3 = 0` à `λ = 0` » était **fausse** et contredisait votre propre §Q5 (« le champ initial peut différer du champ actualisé »).

**Conséquence : je retire le « terme d'interaction » de la v1.** Il n'existait que pour compenser mon identité mal interprétée. Une identité algébrique n'a pas de résidu.

### Erreur 3 — Périmètre transverse réduit à cinq écrans **`[CORRIGÉ]`**

J'avais listé cinq écrans comme cibles. Le plan fonctionnel contient déjà, au **§T.4**, un inventaire **mesuré** bien plus large. Ma liste était un **sous-ensemble**, présenté comme le périmètre. C'est un rétrécissement induit par mon `grep` (limité à `lib/screens/` et `lib/widgets/`, alors que des services en dépendent).

### Erreur 4 — « Comportement identique à l'issue d'É11 » **`[CORRIGÉ]`**

Formulation ambiguë, lisible comme « le chantier n'apporte rien ». Ce qui est identique, c'est **le moteur IA initial** ; ce que le chantier apporte, c'est **l'intégralité des fonctionnalités du plan fonctionnel**. Le §4 ci-dessous lève l'ambiguïté.

## 0.2 Tableau de prise en compte

| # | Votre décision | Intégration | Où |
|---|---|---|---|
| Q1 | Méthode sœur, 8 conditions obligatoires | §1.1 + É2 | |
| Q2 | SQLite pour les instantanés, `ia_poids_v3` intact | §1.2 + É2 | |
| Q3 | Persistance **dédiée**, schéma à présenter **avant** migration | §3 + É4 | |
| Q4 | Règle de purge **existante**, ne pas en proposer d'autre | §1.4 + É1 | |
| Q5 | Liste réelle des chevaux analysés | §1.5 + É2 | |
| §2 | Correction `heureDepart − acquisLe` | §0.1 + §2.3 | |
| §3 | Correction M1/M2/M3, retrait du terme d'interaction | §0.1 + §2.4 | |
| §4 | Transverse = toute l'application | §2.5 + É9 | |
| §5 | Distinguer identique / apporté | §4 | |
| §6 | DATAHIPPIQUE, chemin complet à vérifier | §2.6 + É3 | |
| §7 | Auras : tests de comportement réel | É8 | |
| §8 | É5 couvre **tous** les états adaptatifs | §2.7 + É5 | |
| §9 | É11 mesures réelles, téléphone cible | É11 | |
| §10 | Niveau 2 en 4 étapes distinctes | É12 | |
| §11 | Plan mis à jour, 13 étapes conservées | Partie V | |
| §12 | Point d'arrêt | Partie VI | |

---

# PARTIE I — LES CINQ ARBITRAGES, INTÉGRÉS

## 1.1 Q1 — Méthode sœur : conditions d'exécution

**Principe retenu :** méthode sœur indépendante, **réutilisant fidèlement les calculs existants**.

### Le fait qui rend cette exigence réalisable `[MESURÉ]`

`_calculerScoreBrutEtCriteres` (`ia_pronostic_engine.dart:249-251`) possède déjà la signature :

```dart
static (double, ScoresCriteres) _calculerScoreBrutEtCriteres(
    ZtPartant p, ZtCourse course,
    {IaPoidsAdaptatifs? poids, Map<String, double>? poidsEffectifs})
```

`[MESURÉ]` Les trois producteurs passent déjà `poids: poidsGlobaux` (l. 94-95, 131-132, 187-188 ; le code le documente lui-même à `:255-262` : « mesuré : 3 / 3 occurrences »).

`[DÉRIVÉ]` **La méthode sœur peut injecter les poids de t₀ comme paramètre déjà prévu.** Il n'y a donc **aucune duplication de formule** : la méthode sœur appelle la **même** fonction privée, avec un autre jeu de paramètres. C'est la réponse exacte à « ne pas dupliquer les formules des 19 critères » et « ne pas créer un deuxième moteur susceptible de diverger ».

`[DÉRIVÉ]` Corollaire : **il n'y a pas deux moteurs.** Il y a **un** moteur, appelé deux fois avec deux jeux de paramètres. La divergence est structurellement impossible sur la partie « critères », puisque c'est le même code.

### Les huit conditions, et comment chacune est satisfaite

| # | Votre condition | Réponse | Vérification |
|---|---|---|---|
| 1 | Ne pas modifier `analyserCourse` | **Aucune ligne touchée.** Méthode sœur `analyserCourseAvecBruts` ajoutée à côté | Test de non-régression n°4 |
| 2 | Ne pas modifier `analyserCourseAvecCriteres` | **Aucune ligne touchée** | Test n°4 |
| 3 | Préserver les six appelants | `zone_turf_service.dart:1704`, `:2159` ; `data_refresh_service.dart:147`, `:1222`, `:1499` ; `ia_memory_service.dart:6927` — **inchangés** | Test n°4 |
| 4 | Ne pas dupliquer les 19 formules | Appel à `_calculerScoreBrutEtCriteres`, **jamais** recopie | Test d'identité n°1 |
| 5 | Pas de second moteur divergent | Un seul `_calculerScoreBrutEtCriteres` | Test n°1 |
| 6 | **Identité des résultats** à données et paramètres identiques | Même fonction ⇒ identité **par construction** ; mesurée à 1e-9 | **Test n°1** |
| 7 | Aucun effet secondaire sur l'apprentissage | La méthode sœur **lit** un instantané, n'écrit rien | Test n°3 |
| 8 | Garanties vérifiées par tests | 5 tests, §É2 | — |

> **Votre réserve, intégrée comme règle : « une séparation structurelle ne dispense pas des tests ».** Le test n°1 est donc **obligatoire même si l'identité est évidente par construction** — précisément parce qu'une évidence non mesurée n'est pas une preuve.

### Point d'attention que je dois signaler `[MESURÉ]`

`_majDiagnosticDiscipline` (`:51-58`) écrit un **état statique** `_dernierDiagnosticDiscipline` (`:44`). C'est un effet de bord partagé entre appels. `[DÉRIVÉ]` La méthode sœur **écrasera** cet état. Comme `analyserCourse` le réécrit à son tour, aucun appelant existant ne change de résultat ; mais **si** un appelant lisait `dernierDiagnosticDiscipline` entre deux calculs, il verrait une valeur différente.

`[HYPOTHÈSE]` Ce risque est **non mesuré** — je ne sais pas si un appelant lit cet état dans cet intervalle. **Il doit être mesuré en É2, test n°5**, et non supposé inoffensif.

## 1.2 Q2 — Instantanés en SQLite, sans toucher `ia_poids_v3`

**Retenu : SQLite.** Les instantanés rejoignent la base structurée, pas `SharedPreferences`.

### Interdictions respectées, et le fait qui les rend tenables

| # | Votre interdiction | Réponse |
|---|---|---|
| 1 | Ne pas modifier `ia_poids_v3` | Clé laissée **strictement** intacte (`ia_memory_service.dart:127`, `:3228`) |
| 2 | Ne pas remplacer sauvegarde/apprentissage | `IaMemoryService` **non modifié** |
| 3 | Conserver les poids effectifs réellement utilisés | Lus par `poidsEffectifsPourDiscipline` (`ia_memory_models.dart:634-676`), **copiés** dans l'instantané |
| 4 | Association fiable course ↔ pronostic initial | Clé de course via le mécanisme validé `Identifiants.cleCourse` |
| 5 | Conservation transactionnelle | `DepotConnaissances.transaction<T>` (`depot.dart:558`) existe déjà |

`[MESURÉ]` La transaction est disponible : `Future<T> transaction<T>(Future<T> Function() action)` — « Si [action] lève, tout est annulé » (`depot.dart:557-558`). `[DÉRIVÉ]` L'instantané et le pronostic initial peuvent donc être écrits **atomiquement**.

### Le piège que la version 1 n'avait pas vu `[DÉRIVÉ]`

`[MESURÉ]` `poidsEffectifsPourDiscipline` construit sa table par **repli en cascade** : si la discipline n'a pas de table propre, elle retourne le **global** ; si la table existe mais est incomplète, elle **complète** les clés manquantes depuis le global (`:648-676`).

`[DÉRIVÉ]` **Deux courses de même discipline peuvent donc recevoir des poids effectifs différents**, si entre elles la table globale a appris. Ce n'est pas un défaut : c'est le fonctionnement normal. Mais cela signifie que **la discipline seule ne détermine pas les poids effectifs** — il faut conserver **la table effective résultante**, et pas seulement la discipline.

C'est exactement ce que votre Q2 exige (« les poids effectifs **réellement utilisés** »).

### Mutualisation des instantanés identiques

Vous demandez d'étudier la mutualisation « sans introduire de risque de modification rétroactive ».

`[DÉRIVÉ]` Analyse de la proposition :

| Aspect | Constat |
|---|---|
| Bénéfice | Deux courses consécutives de même discipline, sans apprentissage entre elles, ont des poids effectifs **identiques** |
| Mécanisme | Table de contenus hachés + référence par `id_contenu` (immuable, ajout seul) |
| **Risque** | Si un instantané est **mutualisé** puis qu'un seul des deux pronostics doit être **corrigé**, la correction se propage à l'autre ⇒ **modification rétroactive** |
| Parade | Table de contenus en **écriture seule** : aucun `UPDATE` jamais. Une correction crée un **nouveau** contenu |
| Verdict | **Favorable, sous la parade.** La parade est la même que celle déjà employée par `rapports` (`schema_sqlite.dart` principe 1) : l'original n'est jamais remplacé par une projection |

`[DÉRIVÉ]` **Gain attendu : non mesuré.** `[NON MESURABLE]` Le taux réel d'instantanés identiques dépend du nombre de courses par discipline et de la fréquence d'apprentissage — inconnu avant constitution du corpus. **Je ne propose donc pas la mutualisation en É2** : elle serait une optimisation sans mesure. Elle est **étudiée** (votre demande) et **différée** jusqu'à ce qu'É11 fournisse le volume réel.

## 1.3 Q3 — Persistance dédiée : le schéma, présenté avant toute migration

**Retenu : persistance dédiée au chantier 56**, pas de mélange avec `pronostics` (pronostics externes).

### Les onze objets exigés, et où chacun est couvert

| # | Objet exigé | Support proposé | Justification |
|---|---|---|---|
| 1 | Pronostic IA **initial** | `c56_pronostic_initial` | Corps figé, ajout seul |
| 2 | **Scores bruts** | `c56_score_brut` | Un enregistrement/cheval, **le verrou** (§2.4) |
| 3 | Scores **normalisés** | `c56_score_normalise` | Séparé du brut : la comparaison est la mesure |
| 4 | **Paramètres figés** | `c56_parametre_fige` (immuable) | Poids effectifs + min/max/range/ratioNorme |
| 5 | **Actualisations** IA + PMU | `c56_actualisation` | Une ligne par actualisation, jamais d'`UPDATE` |
| 6 | **Données externes** ou références | `c56_reference_externe` | **Référence** vers `pronostics` existant, pas de copie |
| 7 | **Preuves temporelles** | Colonnes de `c56_reference_externe` | `acquisLe`, `heureDepart`, `disponibleAvantT10` |
| 8 | **Verrouillage** | `c56_verrou` | Instant T−10, état, heure réelle |
| 9 | **Résultats officiels** | `c56_resultat` ou référence | À trancher, voir ci-dessous |
| 10 | Statistiques comparatives | **Dérivées, non stockées** | Plan fonctionnel §5.5 : « ne pas stocker inutilement » |
| 11 | Futur Niveau 2 | Couvert par 1-9 | Aucune table supplémentaire nécessaire |

### Le point 6 — éviter la duplication que vous interdisez `[DÉRIVÉ]`

`[MESURÉ]` Les pronostics externes sont déjà persistés dans `pronostics` avec leur contenu JSON complet (`depot_pronostics_externes.dart:336-365`), relus par `pourCourse` (`:405`).

`[DÉRIVÉ]` **Recopier ce contenu dans une table `c56_*` serait la duplication interdite.** La table `c56_reference_externe` ne contient donc que : la **clé** vers `pronostics.empreinte`, la **course**, et les **décisions du chantier** (retenu/écarté, motif, disponibilité T−10). Le contenu reste dans `pronostics`, **une seule fois**.

### Le point 9 — une question ouverte, pas un choix arbitraire `[MESURÉ]`

`pronostics.resultat_officiel` **n'a aucun écrivain** (§2.8). Deux options :

| Option | Mécanisme | Conséquence |
|---|---|---|
| **9-A** | Écrire `pronostics.resultat_officiel` | Réutilise la colonne **et** l'index (`schema_sqlite.dart:378`) ; désarme la purge conforme à Q4 |
| **9-B** | Table `c56_resultat` dédiée | Duplique un fait déjà disponible ailleurs (`resultat_officiel_repository.dart`) |

`[DÉRIVÉ]` **9-A est préférée** : elle respecte « ne pas dupliquer inutilement les données déjà disponibles » et s'articule directement avec votre Q4. **Mais elle exige de lever d'abord l'obstacle d'écriture**, ce qui est précisément l'**É1**.

### Compatibilité sauvegarde / restauration / export

`[MESURÉ]` `backup_service.dart:411` énumère explicitement les clés sauvegardées, dont `ia_seuils_v1`. `[DÉRIVÉ]` **Toute nouvelle table SQLite doit être vérifiée contre ce mécanisme**, sans quoi le corpus serait absent des sauvegardes — et donc perdu à la restauration. C'est un test d'É7.

**Aucune migration n'est autorisée à ce stade.** Ce schéma est une **proposition** soumise à votre validation avant É4.

## 1.4 Q4 — Purge : la règle existante, appliquée sans en créer d'autre

**Vous avez raison de me rappeler que cette décision était déjà validée.** Je ne propose **aucune** politique nouvelle. J'applique :

| Règle | Source | Application |
|---|---|---|
| Pronostic **avec** résultat officiel ⇒ conservé **sans limite** | `politiques_conservation.dart:178-186` (`pronostics_archives`, `conservationPermanente: true`) | Le corpus du Niveau 2 est permanent |
| Pronostic **sans** résultat officiel ⇒ purgé après **90 jours** | `:165-176` (`pronostics_actifs`) | Inchangé |
| Données intermédiaires détaillées et résumés de transitions | Plan fonctionnel §5.1, §5.2 | Respectés |
| **Ne jamais purger** l'historique nécessaire à l'évaluation et à l'apprentissage | Votre instruction | Contrôle bloquant |

`[DÉRIVÉ]` **La règle est donc déjà correcte. Ce qui est défaillant, c'est son alimentation.** Le mécanisme de bascule `pronostics_actifs → pronostics_archives` repose sur `resultat_officiel` non nul, et **rien n'écrit `resultat_officiel`**.

### L'obstacle technique exact `[MESURÉ]`

| Élément | Constat |
|---|---|
`kTablesAPurgeExplicite = ['pronostics']` | `schema_sqlite.dart:450` |
| Purge effective | **Non implémentée** : la constante n'apparaît que là, et dans 2 assertions de test |
| `resultat_officiel` | Écrit en paramètre (`depot_sqlite.dart:1253`), **jamais fourni** |
| Unique appelant | `depot_pronostics_externes.dart:385` — ne passe pas le paramètre |
| Résultat officiel réel | Vit dans `resultat_officiel_repository.dart` (shards mensuels, `:456`) |

`[DÉRIVÉ]` **Il manque une liaison** entre `resultat_officiel_repository` (où le résultat est connu) et `pronostics.resultat_officiel` (où la purge le lit). C'est un **raccordement**, pas une nouvelle politique. **É1 le traite.**

## 1.5 Q5 — Le champ réellement analysé

**Retenu : la liste réelle des chevaux effectivement analysés**, telle que le moteur la reçoit.

### Ce qu'il faut conserver, et où c'est disponible `[MESURÉ]`

| Élément exigé | Source mesurée |
|---|---|
| Identité des chevaux analysés | `ZtPartant.numero` (clé d'itération de `analyserCourse`, `:97-101`) |
| Nombre exact de partants à t₀ | `course.partants.length` |
| État des non-partants à t₀ | `ZtPartant` porte l'état ; **à vérifier en É2** |
| Nombre de partants aux actualisations | `course.partants.length` à l'instant de l'actualisation |
| Évolution du champ | Comparaison des deux listes |
| Paramètres de normalisation | `minS`, `maxS`, `range`, `ratioNorme` (`:227-232`) |

### Le point que votre Q5 rend explicite `[DÉRIVÉ]`

Vous écrivez : « le champ initial peut différer du champ actualisé ». Cela a une conséquence directe sur M1 :

```
M1 = P(C) − P(B)

M1 ≠ 0  —— pour DEUX raisons distinctes :
  (a) les DONNÉES ont changé entre t₀ et t ;
  (b) le CHAMP a changé (non-partant, ajout, retrait).
```

`[DÉRIVÉ]` **Il faut donc conserver séparément les deux champs**, sinon M1 devient ininterprétable : on ne saurait pas si l'écart vient de l'information ou d'un retrait de partant.

C'est un argument supplémentaire — et décisif — pour que **`nombre de partants` fasse partie de l'instantané** (votre complément du tour précédent, confirmé par Q5).

`[MESURÉ]` `participations` est **vide** : aucun écrivain (§2.9). Votre instruction « ne pas utiliser une table vide ou un nombre théorique » interdit donc explicitement de s'y référer. **La source est `ZtCourse.partants`**, la seule réellement analysée.

---

# PARTIE II — BASE DE FAITS

## 2.1 Le chemin de lecture externe existe `[CORRIGÉ]`

| Élément | Référence |
|---|---|
| Interface | `_core/depot.dart:532` — `chargerPronosticsParDate` |
| Implémentation | `_adapters/depot_sqlite.dart:1264` |
| Service | `_services/depot_pronostics_externes.dart:405` — `pourCourse()` |
| Tests | `test/audit/identite_pronostics_pmu_chemin_reel_test.dart:270`, `:407` |

## 2.2 Information temporelle déjà persistée `[MESURÉ]`

`depot_pronostics_externes.dart:336-365` : `version, auteur, plateforme, source, auteurRevendique, classement, publieLe, acquisLe, heureDepart, preuveTemporelle, utilisableAvantCourse, discipline, hippodrome, reunion, course, dateCourse`.

`[DÉRIVÉ]` La vérification T−10 se calcule **sans collecte supplémentaire**. **Votre exigence « pas de collecte redondante » est satisfaite par construction.**

## 2.3 Fiabilité, fuseau horaire, correspondance de l'horaire — votre réserve du §2

Vous demandez de vérifier « leur fiabilité, leur fuseau horaire et leur correspondance avec l'horaire de départ applicable ». **Ce contrôle a déjà été fait, et un défaut réel a été corrigé.**

`[MESURÉ]` `test/audit/fuseau_chaine_heure_depart_test.dart` documente :

> « `heureParis()` renvoie un DateTime marqué UTC portant l'HEURE MURALE de Paris. Utilisé comme instant de départ, il accuse **+1 h en hiver et +2 h en été**. Conséquence mesurée : une course partant dans 10 minutes annonçait 69 minutes de marge, et `acquisLe.isAfter(heureDepart)` accordait à tort la preuve à un pronostic acquis APRÈS le départ. »

`[MESURÉ]` Le test couvre la chaîne complète : `JSON /programme → PmuCourse.fromJson → heureDepart → PronosticExterneBrut.heureDepart → conserver()`.

`[MESURÉ]` `pmu_provider.dart:456` : `heureDepart: course.heureDepartConnue ? course.heureDepart : null` — un départ inconnu reste `null`, **jamais deviné**.

`[DÉRIVÉ]` **Fiabilité : couverte par un test existant, défaut corrigé, non-tautologique** (« aucun calcul d'attendu ne réutilise `fuseau_paris.dart` »). **Mais ce test vérifie la chaîne du pronostic externe, pas la condition T−10** qui n'existe pas encore. `[DÉRIVÉ]` **Le nouveau filtre devra être testé sur cette même base de fuseau**, avec des attendus explicites — sinon la correction de fuseau serait contournée par un nouveau calcul naïf.

`[DÉRIVÉ]` **Règle de report de course** : si `heureDepart` change (report), les pronostics déjà acquis restent acquis — mais leur éligibilité T−10 doit être **recalculée contre le nouvel horaire**. `[MESURÉ]` La preuve `acquisLe ≤ heureDepart` stockée est figée au moment de l'acquisition. `[DÉRIVÉ]` **Un report peut donc rendre rétroactivement faux un `disponibleAvantT10 = true`.** Ce cas est traité en **É3, test n°5**.

## 2.4 `Cᵢ(t₀)` brut n'est pas persisté — le verrou

`[MESURÉ]` `analyserCourse` : bruts calculés (`:97-101`), puis **écrasés en place** par `_normaliserScores(scores)` (`:103`), puis `scoreIA: scoreAff` (`:111`).

`[DÉRIVÉ]` `ZtPartant.scoreIA` et `PronosticIA.top5[].scoreIA` ne contiennent **que le normalisé**. Le brut n'atteint aucun persistant.

`[MESURÉ]` `_normaliserScores` (`:226-244`) : sortie immédiate si `vals.length < 3` ou `range <= 1.0` ; `ratioNorme = n<=6?0.40 : n<=12?0.60 : 0.75`.

`[DÉRIVÉ]` **Trois raisons de persister le brut directement plutôt que le déduire :**
1. si `range <= 1.0`, `scoresIA` **est** le brut — indiscernable du normalisé sans marqueur ;
2. `minS`/`maxS` dépendent du **champ entier** ; après retrait d'un partant, la reconstitution est impossible ;
3. `n` a changé entre t₀ et t (Q5) ⇒ `ratioNorme` a changé ⇒ reconstitution fausse.

## 2.5 Périmètre transverse réel `[MESURÉ]`

`grep -rc "partantsParRangIA" lib/` — **95 occurrences dans 13 fichiers** :

| Occurrences | Fichier |
|---:|---|
| 16 | `lib/screens/conseils_screen.dart` |
| 12 | `lib/screens/home_screen.dart` |
| 11 | `lib/screens/course_detail_screen.dart` |
| 10 | `lib/widgets/bet_bottom_sheet.dart` |
| 7 | `lib/services/alert_service.dart` |
| 6 | `lib/services/recommandation_pari_service.dart` |
| 6 | `lib/services/ia_pronostic_engine.dart` |
| 5 | `lib/screens/programme_screen.dart` |
| 4 | `lib/screens/races_screen.dart` |
| 5 | `lib/screens/best_bet_screen.dart` |
| 2 | `lib/services/widget_service.dart` |
| 2 | `lib/models/zt_models.dart` |
| 1 | `lib/utils/premium_utils.dart` |

`[CORRIGÉ]` Le plan fonctionnel §T.1 comptait **87 occurrences**. La mesure du jour en donne **95**. `[DÉRIVÉ]` L'écart de 8 n'est **pas** une divergence de périmètre : c'est la conséquence normale de l'ajout de code depuis. **La liste de fichiers, elle, est identique (13).** Le §T.1 reste la référence ; le chiffre d'occurrences doit être réactualisé, pas la liste.

`[MESURÉ]` Les **quatre points d'entrée de calcul** subsistent : `analyserCourse`, `analyserCourseAvecCriteres`, `genererPronostic`, `extraireScoresCriteres` (`bet_bottom_sheet.dart:3163`).

`[MESURÉ]` `ZtCourse.pronosticPMU` (`zt_models.dart:1384-1392`) est **recalculé à la volée** : tri par `coteDecimale`, `take(5)`. Ce n'est pas la ligne 2 du chantier.

`[DÉRIVÉ]` **Conclusion inchangée et structurante :** la ligne 1 est déjà mutualisée par `partantsParRangIA` ; **la ligne 2 n'existe pas** ; l'exigence transverse consiste à créer **un conteneur unique de ligne 2, un producteur unique, et 13 fichiers consommateurs** — pas à réécrire les écrans.

## 2.6 DATAHIPPIQUE — chaîne complète à vérifier

Votre §6 demande de vérifier le chemin **complet**, de l'acquisition à l'exploitation. Les maillons mesurés :

| # | Maillon | Référence | État |
|---|---|---|---|
| 1 | Source API | `pmu_api_service.dart:262-270` | `[MESURÉ]` DATAHIPPIQUE est l'**auteur**, relayé par l'API PMU |
| 2 | Modèle | `pmu_models.dart:540` (`EquidiaSelection`), `:572` (`EquidiaPronostics`) | `[MESURÉ]` |
| 3 | Écriture | `pmu_provider.dart:576` | `[MESURÉ]` |
| 4 | Preuve temporelle | `depot_pronostics_externes.dart:325-336` | `[MESURÉ]` |
| 5 | Persistance | `depot_sqlite.dart:1236` | `[MESURÉ]` |
| 6 | Relecture | `depot_sqlite.dart:1264` + `pourCourse` `:405` | `[MESURÉ]` |
| 7 | **Exploitation par le chantier 56** | — | **N'existe pas** |

`[DÉRIVÉ]` **Le maillon manquant est le n°7, et lui seul.** Les six premiers fonctionnent. Ce que le chantier 56 ajoute, c'est **l'exploitation** — jamais une seconde collecte.

`[DÉRIVÉ]` **Cohérence du classement partiel** : `classement` est `final List<int>` (`:146`), construit depuis `prono.selections` où `numPartant > 0` (`pmu_provider.dart`). Un cheval absent **n'y figure pas**. `[DÉRIVÉ]` **La non-pénalisation est l'état actuel du code** ; le risque est de la dégrader en aval. Interdiction explicite inscrite en É8.

## 2.7 États adaptatifs influençant le score — votre §8

Vous demandez que le test d'É5 couvre **tous** les états adaptatifs, pas seulement les 19 poids. Inventaire mesuré :

| # | État adaptatif | Portée | Influence |
|---|---|---|---|
| 1 | `ia_poids_v3` + `poidsParDiscipline` | Poids des 19 critères | **Score brut** (`_calculerScoreBrutEtCriteres`) |
| 2 | `IaCalibrationRegistry._calibrationScore` | Statique (`zt_models.dart:19-26`) | **Confiance globale** (`:853`) |
| 3 | `ia_seuils_v1` (`SeuilsConfianceAdaptatifs`) | Seuils par hippodrome | **Libellé de pari / recommandation** (`:1073`), **pas** le score par cheval |
| 4 | `ia_pronostics_v2` | Historique | Aucune influence sur `Sᵢ` |
| 5 | `_dernierDiagnosticDiscipline` | Statique (`:44`) | Diagnostic, pas le score |
| 6 | `mouvCote` (fenêtre 30 min) | Critère R | **Score brut**, via `p.scoreMouvementCote` |

`[DÉRIVÉ]` **Le test d'É5 doit couvrir les états 1, 2 et 6** pour le score, **et 3 pour le libellé**. Les états 4 et 5 sont hors du score mais doivent être **vérifiés non perturbés**.

`[MESURÉ]` État 6 : `p.scoreMouvementCote` est lu depuis `ZtPartant` (`:340`), déjà calculé. `[DÉRIVÉ]` Il est **déjà figé dans le partant analysé** ; le conserver dans l'instantané n'est pas nécessaire pour le score, mais **son instant l'est** (fenêtre 30 min).

## 2.8 `resultat_officiel` sans écrivain + purge

`[MESURÉ]` `depot_sqlite.dart:1253` (paramètre), `:1294` (`COUNT`). Aucun `UPDATE`. Unique appelant : `depot_pronostics_externes.dart:385`.

`[MESURÉ]` `kTablesAPurgeExplicite = ['pronostics']` (`schema_sqlite.dart:450`) ; purge **non implémentée**.

## 2.9 Les poids ne sont pas versionnés

`[MESURÉ]` Une clé `ia_poids_v3` (`ia_memory_service.dart:127`), écrasée (`:3228`). Politique `remplacementVersionne` déclarée (`politiques_conservation.dart:187-198`), **non implémentée**.

`[DÉRIVÉ]` C'est pourquoi **Q2 (instantanés SQLite) est la bonne réponse** : on ne versionne pas `ia_poids_v3`, on **archive à côté**.

## 2.10 `participations` est vide

`[MESURÉ]` Aucun `insererParticipation`. Seules occurrences de la chaîne : `schema_sqlite.dart:435` (`kTablesPermanentes`) et `depot_sqlite.dart:1561` (liste d'intégrité).

## 2.11 Synthèse

| Besoin | État | Travail |
|---|---|---|
| Lire les pronostics externes | **Existe** | Étendre (T−10, partiels) |
| Prouver la disponibilité avant départ | **Existe** | Exploiter + tester fuseau |
| Représenter un partiel | **Existe** | Ne pas dégrader |
| Persister `Cᵢ(t₀)` brut | **Absent** | **Construire** |
| Conserver poids effectifs à t₀ | **Absent** | **Construire** |
| Conserver min/max/range/ratioNorme | **Absent** | **Construire** |
| Champ réel + évolution | **Absent** | **Construire** |
| Écrire `resultat_officiel` | **Absent** | **Construire (É1)** |
| Conteneur ligne 2 | **Absent** | **Construire** |
| Intégration transverse | **Absent** | **Construire (13 fichiers)** |

---

# PARTIE III — SCHÉMA DE PERSISTANCE PROPOSÉ (à valider avant É4)

**Aucune migration n'est autorisée.** Ce schéma est une **proposition**. Il est présenté ici, avant É4, conformément à votre Q3.

## 3.1 Principes de conception

`[DÉRIVÉ]` Cinq règles, dérivées des principes déjà écrits dans `schema_sqlite.dart:9-24` :

1. **Ajout seul.** Aucun `UPDATE` sur un contenu figé. Une correction crée une nouvelle ligne.
2. **Aucune donnée source perdue.** Le contenu brut reste en colonne `TEXT` (JSON).
3. **Aucune déduplication par date.**
4. **Référence, pas copie**, pour ce qui existe déjà (`pronostics`).
5. **Versionnement explicite** de chaque contenu (`version`).

## 3.2 Les tables consolidées — version É0 (après S1, S2, S3)

> **Cette section remplace intégralement la version v2.** Trois corrections ont été apportées après vos arbitrages S1, S2 et S3. Le détail des causes est au §2 du rapport É0.

### 3.2.1 Les huit tables

```sql
-- ─── 1. Contenu des paramètres : L'OBJET UNIQUE (S1) ────────────────────
CREATE TABLE c56_contenu_parametres (
  empreinte_contenu  TEXT PRIMARY KEY,   -- sha256 canonique (empreinte_contenu.dart)
  contenu            TEXT NOT NULL,      -- JSON, AJOUT SEUL, jamais d'UPDATE
  cree_le            TEXT NOT NULL
);
-- IMMUABILITÉ : aucune méthode d'UPDATE ne sera écrite.
--                Une correction produit une NOUVELLE empreinte.

-- ─── 2. Pronostic initial (S3 : états d'arrivée séparés) ────────────────
CREATE TABLE c56_pronostic_initial (
  id                    TEXT PRIMARY KEY,
  cle_course            TEXT NOT NULL,     -- Identifiants.cleCourse
  cle_identite          TEXT,              -- Identifiants.cleCourseIdentite
  empreinte             TEXT NOT NULL,
  instant_t0            TEXT NOT NULL,
  heure_depart          TEXT,              -- null = inconnu, JAMAIS deviné
  discipline            TEXT NOT NULL,
  discipline_normalisee TEXT NOT NULL,
  nombre_partants       INTEGER NOT NULL,  -- Q5 : champ RÉEL analysé
  numeros_analyses      TEXT NOT NULL,     -- Q5 : JSON List<String>
  arrivee_groupes       TEXT,              -- S3 : JSON List<List<int>>, NULL = INCONNU
  arrivee_definitive    INTEGER,           -- S3 : 1 / 0 / NULL
  statut_course         TEXT,
  version_moteur        TEXT NOT NULL,
  version_schema        INTEGER NOT NULL,
  contenu               TEXT NOT NULL,
  cree_le               TEXT NOT NULL,
  UNIQUE (empreinte)
);
CREATE INDEX idx_c56_pi_cle      ON c56_pronostic_initial(cle_course);
CREATE INDEX idx_c56_pi_identite ON c56_pronostic_initial(cle_identite);
CREATE INDEX idx_c56_pi_t0       ON c56_pronostic_initial(instant_t0);

-- ─── 3. Paramètres figés : la RÉFÉRENCE (S1 : aucun UNIQUE sur le contenu) ─
CREATE TABLE c56_parametre_fige (
  id                      TEXT PRIMARY KEY,
  id_pronostic_initial    TEXT NOT NULL,
  empreinte_contenu       TEXT NOT NULL,   -- FK, PAS unique
  poids_effectifs         TEXT NOT NULL,   -- JSON : 19 clés RÉELLEMENT utilisées
  poids_complets          TEXT NOT NULL,   -- JSON : IaPoidsAdaptatifs.toJson()
  calibration             REAL NOT NULL,
  min_s REAL, max_s REAL, range_s REAL,
  ratio_norme             REAL,
  normalisation_effectuee INTEGER NOT NULL,
  motif_sortie            TEXT,
  cree_le                 TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial) REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  FOREIGN KEY (empreinte_contenu)    REFERENCES c56_contenu_parametres(empreinte_contenu) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial)
);
CREATE INDEX idx_c56_pf_contenu ON c56_parametre_fige(empreinte_contenu);

-- ─── 4. Scores bruts : LE VERROU ────────────────────────────────────────
CREATE TABLE c56_score_brut (
  id                   TEXT PRIMARY KEY,
  id_pronostic_initial TEXT NOT NULL,
  numero               TEXT NOT NULL,
  score_brut           REAL NOT NULL,
  cree_le              TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial) REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial, numero)
);

-- ─── 5. Scores normalisés ───────────────────────────────────────────────
CREATE TABLE c56_score_normalise (
  id                   TEXT PRIMARY KEY,
  id_pronostic_initial TEXT NOT NULL,
  numero               TEXT NOT NULL,
  score_normalise      REAL NOT NULL,
  rang_initial         INTEGER NOT NULL,
  cree_le              TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial) REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial, numero)
);

-- ─── 6. Actualisations (Q5 : le champ peut évoluer) ─────────────────────
CREATE TABLE c56_actualisation (
  id                        TEXT PRIMARY KEY,
  id_pronostic_initial      TEXT NOT NULL,
  instant_actualisation     TEXT NOT NULL,
  nombre_partants_actualise INTEGER NOT NULL,
  numeros_actualises        TEXT NOT NULL,
  champ_evolue              INTEGER NOT NULL,
  contenu                   TEXT NOT NULL,
  cree_le                   TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial) REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT
);
CREATE INDEX idx_c56_act_pi ON c56_actualisation(id_pronostic_initial);

-- ─── 7. Références externes : instantané minimal, SANS FK (S2) ──────────
CREATE TABLE c56_reference_externe (
  id                   TEXT PRIMARY KEY,
  id_pronostic_initial TEXT NOT NULL,
  auteur               TEXT NOT NULL,
  classement           TEXT NOT NULL,
  acquis_le            TEXT NOT NULL,
  heure_depart         TEXT,
  preuve_temporelle    TEXT NOT NULL,
  disponible_avant_t10 INTEGER,
  marge_minutes        INTEGER,
  libelle_source       TEXT NOT NULL,
  retenu               INTEGER NOT NULL,
  motif_ecart          TEXT,
  empreinte_origine    TEXT NOT NULL,   -- TRACE d'audit, PAS une FK
  cree_le              TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial) REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial, auteur, classement)
);
CREATE INDEX idx_c56_ref_pi   ON c56_reference_externe(id_pronostic_initial);
CREATE INDEX idx_c56_ref_orig ON c56_reference_externe(empreinte_origine);

-- ─── 8. Verrou T−10 ─────────────────────────────────────────────────────
CREATE TABLE c56_verrou (
  id                   TEXT PRIMARY KEY,
  id_pronostic_initial TEXT NOT NULL,
  cible_t10            TEXT NOT NULL,
  instant_verrouillage TEXT NOT NULL,
  etat                 TEXT NOT NULL,
  cree_le              TEXT NOT NULL,
  FOREIGN KEY (id_pronostic_initial) REFERENCES c56_pronostic_initial(id) ON DELETE RESTRICT,
  UNIQUE (id_pronostic_initial)
);
```

### 3.2.2 Corrections apportées à la version v2, et leur cause

| # | Correction | Cause (arbitrage) |
|---|---|---|
| 1 | `UNIQUE` déplacé de `c56_parametre_fige` vers `c56_contenu_parametres` | **S1** — la portée ne correspondait pas à l'objet unique ; deux courses distinctes aux paramètres identiques auraient été bloquées |
| 2 | FK vers `pronostics` **supprimée** ; `empreinte_origine` devient une trace | **S2** — une FK vers une table purgable soit casse, soit bloque la purge (`ON DELETE RESTRICT`) |
| 3 | `etat_ordre_arrivee TEXT` → `arrivee_groupes` + `arrivee_definitive` + `statut_course` | **S3** — cinq états distincts étaient confondus en une colonne |
| 4 | Ajout de `cle_identite` | Rapprochement indépendant de la graphie de l'hippodrome |
| 5 | Ajout de `numeros_analyses` / `numeros_actualises` | **Q5** — identité réelle des chevaux analysés |
| 6 | Ajout de `discipline_normalisee` | `poidsEffectifsPourDiscipline` normalise ; la discipline brute ne suffit pas |

### 3.2.3 Les trois identités, désormais distinctes (S1)

| Identité | Support | Unicité |
|---|---|---|
| D'une **course** | `cle_course` + `cle_identite` | Hors unicité de table |
| D'un **pronostic** | `c56_pronostic_initial.empreinte` | **Unique** |
| D'un **instantané de paramètres** | `c56_contenu_parametres.empreinte_contenu` | **Unique, partageable entre courses** |

`[DÉRIVÉ]` La mutualisation est **préparée** sans être **activée** : structurellement possible, aucun dédoublonnage implémenté en É2. Conforme à « pas de mutualisation complexe sans bénéfice démontré ».

### 3.2.4 Immutabilité des instantanés partagés (S1)

Règle du projet (`schema_sqlite.dart:9-24`, principe 1) : **ajout seul, aucun `UPDATE`**.

`[DÉRIVÉ]` Une correction de paramètre crée un **nouveau** `empreinte_contenu`. L'ancien reste intact ; les pronostics qui le référencent continuent de le référencer. **Modification rétroactive structurellement impossible.**

## 3.3 Index

Tous les index sont déclarés dans le bloc de création du §3.2.1. Aucun index supplémentaire n'est nécessaire : les `UNIQUE` composites (`id_pronostic_initial, numero`) couvrent les accès par pronostic.

## 3.4 Couverture des dix objets exigés en Q3

| Exigence Q3 | Table | Colonne(s) |
|---|---|---|
| Pronostic IA initial | `c56_pronostic_initial` | ligne entière |
| Scores bruts | `c56_score_brut` | `score_brut` |
| Scores normalisés | `c56_score_normalise` | `score_normalise` |
| Paramètres figés | `c56_parametre_fige` + `c56_contenu_parametres` | toutes |
| Actualisations | `c56_actualisation` | ligne entière |
| Données externes / réf. | `c56_reference_externe` | instantané minimal |
| Preuves temporelles | `c56_reference_externe` | `disponible_avant_t10`, `marge_minutes` |
| Verrouillage | `c56_verrou` | `etat`, `instant_verrouillage` |
| Résultats officiels | `pronostics.resultat_officiel` | **pas de duplication** |
| Statistiques / Niveau 2 | **Dérivées** | Aucune table |

`[DÉRIVÉ]` **10 / 10 couverts, sans duplication.**

## 3.5 Points résolus par É0 et points restant pour É4

| # | Point | État |
|---|---|---|
| S1 | Portée de l'unicité | **RÉSOLU** §2.1 du rapport É0 |
| S2 | Référence externe / purge | **RÉSOLU** §2.2 du rapport É0 |
| S3 | Type de l'état d'arrivée | **RÉSOLU** §2.3 du rapport É0 |
| S4 | Migration groupée 4 → 5 | **RETENU** §2.4 du rapport É0 |
| — | Frais d'écriture réels (6 tables / pronostic) | **Non mesuré** — É4 / É11 |
| — | `backup_service.dart:411` doit-il lister les `c56_*` ? | **À vérifier** — É4 |
| — | `kTablesPermanentes` doit-il inclure les `c56_*` ? | **À trancher** — É4 |

---


| # | Question | Pourquoi |
|---|---|---|
| S1 | `c56_parametre_fige.empreinte_contenu UNIQUE` dès maintenant, ou plus tard ? | La mutualisation n'est **pas** retenue en É2 (volume inconnu) ; l'unicité la préparerait sans l'imposer |
| S2 | `c56_reference_externe` référence `pronostics.empreinte` : que faire si la ligne est purgée ? | Une purge à 90 j casserait la référence. **É1 doit répondre** |
| S3 | `etat_ordre_arrivee` : type exact | `[HYPOTHÈSE]` à vérifier en É2 |
| S4 | Incrément de `kVersionSchema` : 4 → 5 ? | Une seule migration groupée, ou une par étape ? |

---

# PARTIE IV — LES 13 ÉTAPES

Chaque étape suit le formalisme exigé au §11 : **périmètre exact · fichiers · modifications · protections · tests · critères · point d'arrêt**.

---

## ÉTAPE 0 — Périmètre, décisions ouvertes et arrêt de principe

**Périmètre exact.** Aucune ligne de code. Verrouiller le périmètre et vider les questions qui conditionnent l'architecture.

**Fichiers concernés.** Documentation uniquement. `docs/PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md` (inventaire des 14 points ouverts), le présent plan.

**Modifications prévues.** Aucune dans `lib/` ni `test/`.

**Protections.** Sans objet.

**Contenu.** Les questions ci-dessous doivent recevoir une réponse écrite. Q1–Q5 sont **répondues** ; restent les questions dérivées.

| # | Question | Statut |
|---|---|---|
| Q1 | Méthode sœur | **RÉPONDUE** (§1.1) |
| Q2 | SQLite pour les instantanés | **RÉPONDUE** (§1.2) |
| Q3 | Persistance dédiée, schéma avant migration | **RÉPONDUE** (Partie III) |
| Q4 | Purge : règle existante | **RÉPONDUE** (§1.4) |
| Q5 | Champ réellement analysé | **RÉPONDUE** (§1.5) |
| **S1–S4** | Détails du schéma (§3.5) | **À trancher** |
| **S5** | `_dernierDiagnosticDiscipline` : un appelant le lit-il entre deux calculs ? | **À mesurer** (§1.1) |

**Tests.** Aucun test de code.

**Critère de validation.** S1–S5 tranchés ou mesurés. **Aucune étape suivante ne démarre sans cela.**

**Point d'arrêt.** Validation par vous.

---

## ÉTAPE 1 — Raccorder `resultat_officiel` pour que la purge existante s'applique

**Périmètre exact.** Rendre opérationnelle la règle de purge **déjà validée**, sans en créer d'autre. Ce n'est pas un choix de politique : c'est un raccordement manquant.

**Fichiers concernés.**

| Fichier | Rôle | Intervention |
|---|---|---|
| `lib/data/connaissances/_adapters/depot_sqlite.dart:1236` | `insererPronostic` | Ajouter une méthode d'écriture du résultat |
| `lib/data/connaissances/_core/depot.dart:511` | Interface | Déclarer la nouvelle méthode |
| `lib/services/resultat_officiel_repository.dart:456` | Résultat officiel réel (shards) | **Source** de la valeur |
| `lib/data/connaissances/_core/politiques_conservation.dart:165-185` | `pronostics_actifs` / `pronostics_archives` | **Aucune modification** |
| `lib/data/connaissances/_adapters/schema_sqlite.dart:450` | `kTablesAPurgeExplicite` | **Aucune modification** |

**Modifications prévues.**
1. Nouvelle méthode `marquerResultatOfficiel(empreinte, resultat)` — `UPDATE` de `resultat_officiel` **uniquement**, jamais du `contenu`.
2. Liaison : quand un résultat officiel devient disponible, marquer les pronostics de la course.
3. **Aucun `DELETE`.** La purge reste non implémentée : on **désarme** simplement ce qui devrait l'être, pour que la règle écrite et le comportement réel coïncident.

**Protections.**
- `contenu` n'est **jamais** réécrit (principe 1 de `schema_sqlite.dart`).
- Aucun changement de `kTablesAPurgeExplicite`, donc `test/data/connaissances/depot_sqlite_test.dart:441` reste vert.
- Aucune politique nouvelle : les quatre règles du §1.4 sont appliquées telles quelles.

**Tests.**
1. Un pronostic marqué avec résultat devient **non purgable** (simulation).
2. Un pronostic **sans** résultat reste purgable à 90 j.
3. `contenu` est **bit à bit identique** avant/après le marquage.
4. `test/data/connaissances/depot_sqlite_test.dart` reste vert.
5. **Aucune** donnée historique nécessaire à l'évaluation ou à l'apprentissage n'est supprimée (test bloquant, votre §Q4).

**Critère de validation.** Les 5 tests verts, dont le n°5.

**Point d'arrêt.** Validation par vous avant É2.

---

## ÉTAPE 4 — Migration additive groupée du socle SQLite (exécutée AVANT É2, ordre V-A)

**Périmètre exact.** Créer les tables de la Partie III. **Aucune migration n'est exécutée avant votre validation du schéma** (§3.5).

**Fichiers concernés.** `schema_sqlite.dart:32` (`kVersionSchema = 4`), `:466-510` (`migrerSchema`).

**Modifications prévues.**
- Incrément de `kVersionSchema`.
- Bloc `CREATE TABLE` + `ALTER` / `CREATE INDEX`, **idempotent** (motif existant `:474-486` : vérification préalable).
- **Aucune table existante n'est modifiée**, sauf ajout de colonne si S1 l'exige.

**Protections.**
- Migration **additive**, **idempotente**, **sans perte**, **sans modification des données historiques** (plan fonctionnel §5.4).
- **Aucune écriture dans `pronostics`** par cette étape.
- Compatibilité sauvegarde/restauration : test dédié.

**Tests.**
1. Migration rejouable **sans effet supplémentaire**.
2. Base v4 existante migre sans perte (comptages avant = après).
3. Les index sont créés et utilisés (`EXPLAIN QUERY PLAN`).
4. Les 10 objets du §3.4 sont couverts.
5. **Sauvegarde → restauration** restitue les tables `c56_*` (test croisé avec `backup_service.dart:411`).

**Critère de validation.** Les 5 tests verts.

**Point d'arrêt.** Validation par vous avant É5.

---

## ÉTAPE 2 — T₀ : capture des paramètres de référence (exécutée APRÈS É4, ordre V-A)

**Périmètre exact.** Rendre `t₀` **reproductible bit à bit** : bruts, poids effectifs réels, paramètres de normalisation, champ analysé.

**Fichiers concernés.**

| Fichier | Rôle |
|---|---|
| `lib/services/ia_pronostic_engine.dart:63-122` | Chaîne `analyserCourse` — **méthode sœur, `analyserCourse` intacte** |
| `lib/services/ia_pronostic_engine.dart:249-251` | `_calculerScoreBrutEtCriteres` — **réutilisée telle quelle** |
| `lib/services/ia_pronostic_engine.dart:634` | `poidsEffectifsPourDiscipline` — **lecture seule** |
| `lib/services/ia_memory_models.dart:1192`, `:1358` | `toJson`/`fromJson` — symétriques, sans `clamp` |
| `lib/services/ia_memory_service.dart:127`, `:3228` | `ia_poids_v3` — **NON MODIFIÉ** |
| `lib/models/zt_models.dart:19-26` | `IaCalibrationRegistry` — **lecture seule** |

**Modifications prévues.**
1. Ajout de `analyserCourseAvecBruts(course, {poidsOverride, instantane})` — **nouvelle** méthode, à côté des existantes.
2. Modèle `InstantaneT0` + sérialisation, avec les 11 champs du §1.5 et §2.4.
3. Écriture SQLite des tables `c56_pronostic_initial`, `c56_parametre_fige`, `c56_score_brut`, `c56_score_normalise`, **dans une seule transaction** (`depot.dart:560`).

**Protections.**
- `analyserCourse` et `analyserCourseAvecCriteres` : **zéro ligne modifiée**.
- Les **six** appelants : inchangés (§1.1).
- `_calculerScoreBrutEtCriteres` : **zéro ligne modifiée** ⇒ aucune duplication de formule.
- `IaMemoryService` : **lecture seule**, aucune écriture.
- Instantané = **donnée de mesure**, jamais entrée d'apprentissage.

**Tests.**
1. **Identité** `[exigence Q1-6]` : avec mêmes données et mêmes paramètres, la méthode sœur produit exactement les mêmes résultats que `analyserCourse`, à **1e-9**. Test **obligatoire** malgré l'évidence structurelle.
2. **Reproductibilité** : rejouer depuis l'instantané redonne les bruts à 1e-9.
3. **Non-contamination** : écrire un instantané ne modifie ni `ia_poids_v3`, ni `nbMisesAJour`, ni `calibrationScore`.
4. **Isolement des appelants** : les six produisent des résultats **inchangés**.
5. **Effet de bord statique** `[S5]` : mesurer si `_dernierDiagnosticDiscipline` est lu entre deux calculs par un appelant.
6. **Champ réel (Q5)** : identité des numéros, nombre à t₀, état des non-partants — tous conservés.
7. **Sortie anticipée** : une course à `range <= 1.0` est marquée `normalisation_effectuee = 0` avec motif.
8. **Transaction** : une erreur en cours d'écriture ne laisse **aucune** ligne partielle.

**Critère de validation.** Les 8 tests verts. Le n°1 est le **test d'identité exigé par Q1**.

**Point d'arrêt.** Validation par vous avant É3.

---

## ÉTAPE 3 — Lecture externe étendue : T−10 et partiels (exécutée APRÈS É2, ordre V-A)

**Périmètre exact.** Exploiter l'infrastructure existante ; ajouter la vérification T−10 **correctement signée** et le marquage des partiels.

**Fichiers concernés.**

| Fichier | Rôle | Intervention |
|---|---|---|
| `depot_pronostics_externes.dart:405` | `pourCourse()` | **Étendre**, ne pas remplacer |
| `…:336-365` | JSON persisté | **Aucune clé nouvelle** |
| `…:205` | `kTolerancePublication = 2 min` | **Ne pas toucher** (concerne la publication **déclarée**) |
| `depot_sqlite.dart:1264` | `chargerPronosticsParDate` | Lecture déjà suffisante |
| `pmu_provider.dart:576` | Écriture de production | **Inchangée** |

**Modifications prévues.**

```dart
// CONDITION CORRIGÉE (v2) — votre §2
// Éligible ssi le pronostic était acquis AU MOINS 10 min AVANT le départ.
bool disponibleAvantT10(DateTime acquisLe, DateTime heureDepart) =>
    heureDepart.difference(acquisLe) >= const Duration(minutes: 10);
// Équivalent : acquisLe <= heureDepart - 10 min
```

Plus : `estPartiel` (comparaison `classement.length` vs `nombrePartants`), `profondeur`.

**Protections.**
- Aucune requête réseau ajoutée **aucun champ collecté en plus**.
- `kTolerancePublication` reste hors du calcul de la preuve.
- `heureDepart == null` ⇒ **`disponibleAvantT10 = NULL`**, jamais `true`.
- Fuseau : le calcul **réutilise** la chaîne corrigée (§2.3), pas un nouveau calcul naïf.

**Tests.**
1. **Vos quatre cas** : 14 h 45 → éligible ; 14 h 50 → éligible ; 14 h 55 → non ; après départ → non.
2. `heureDepart` inconnu ⇒ `NULL`, jamais `true`.
3. Classement 8/16 ⇒ partiel ; les 8 absents ne reçoivent **aucune** valeur.
4. **Zéro requête réseau** (compteur, modèle `mecanismes_actualisation_mesure_test.dart`).
5. **Report de course** `[§2.3]` : `heureDepart` modifié ⇒ l'éligibilité est **recalculée** contre le nouvel horaire ; le test vérifie qu'un `true` figé ne subsiste pas.
6. **Fuseau** : un départ d'hiver et un départ d'été donnent la bonne marge (protection contre la régression +1 h / +2 h).

**Critère de validation.** Les 6 tests verts, dont le n°1 qui **échouerait avec la formule inversée de la v1**.

**Point d'arrêt.** Validation par vous avant É4.

---

## ÉTAPE 5 — Moteur de contrôle à paramètres figés

**Périmètre exact.** Recalculer avec les paramètres de t₀ **pendant que l'apprentissage normal continue**.

**Fichiers concernés.** `ia_pronostic_engine.dart` (méthode sœur), `ia_memory_models.dart` (désérialisation), `ia_memory_service.dart` (**lecture seule**).

**Modifications prévues.**

```
contrôle(course, instantane) :
  1. charger les poids depuis instantane.poids_effectifs   ← PAS ia_poids_v3
  2. appeler _calculerScoreBrutEtCriteres (LA MÊME fonction)
  3. ajouter λ·E (= 0) AVANT normalisation
  4. normaliser avec min_s/max_s/range_s/ratio_norme de l'instantané
  5. comparer au brut conservé → écart ≠ 0 ⇒ ARRÊTER
```

**Protections.**
- `ia_poids_v3` **jamais écrit**.
- **Aucun gel global de l'apprentissage** (votre §8).
- L'étape 5 est un **garde-fou** : la reproductibilité devient une assertion à chaque calcul.

**Tests.** **Le test central**, dans la forme que vous avez validée :

1. Créer le pronostic initial, conserver ses paramètres effectifs.
2. Déclencher un **apprentissage normal** entre t₀ et t.
3. Vérifier que le moteur IA initial **poursuit normalement son apprentissage**.
4. Vérifier que le contrôle utilise **exclusivement** les paramètres conservés.
5. Vérifier que le différentiel est **identique** à celui obtenu sans modification intermédiaire.

**Extension exigée par votre §8** — couvrir **tous** les états adaptatifs (inventaire §2.7) :

| Test | État couvert |
|---|---|
| 6 | **Poids** (`ia_poids_v3`, `poidsParDiscipline`) modifiés entre t₀ et t ⇒ contrôle inchangé |
| 7 | **Calibration** (`IaCalibrationRegistry`) modifiée ⇒ identité de la confiance reproduite |
| 8 | **Seuils** (`ia_seuils_v1`) modifiés ⇒ libellé reproduit depuis l'instantané |
| 9 | **`mouvCote` / fenêtre 30 min** : un mouvement postérieur à t₀ n'entre pas dans le contrôle |
| 10 | **`_dernierDiagnosticDiscipline`** : non perturbé de façon observable (§S5) |
| 11 | Altération volontaire d'un paramètre ⇒ le **garde-fou déclenche** |

**Critère de validation.** Les 11 tests verts. Le n°5 est **le test de non-fuite** ; les n°6–10 sont **l'extension que vous avez exigée**.

**Point d'arrêt.** Validation par vous avant É6.

---

## ÉTAPE 6 — Les trois mesures, dans vos définitions

**Périmètre exact.** Calculer M1, M2, M3 **telles que vous les avez définies**, sans terme d'interaction.

**Fichiers concernés.** Service de mesure **nouveau**, hors du moteur. **Aucun fichier `ia_*` modifié.**

**Modifications prévues.**

```
M1 = P(C) − P(B)      B = pronostic IA initial
M2 = P(S) − P(C)      C = analyse IA de contrôle actualisée
M3 = P(S) − P(B)      S = pronostic IA + PMU

Identité : M3 = M1 + M2        (algébrique, pas un résidu)
λ = 0 ⇒ S = C ⇒ M2 = 0, M3 = M1   (M1 libre, C ≠ B possible)
```

**Protections.**
- `P` est le **même indicateur** pour les trois mesures (votre condition explicite).
- **Aucun terme d'interaction** : il a été **retiré** (§0.1, erreur 2).

**Tests.**
1. **Identité** : `M3 = M1 + M2` exactement, à 1e-12.
2. **À λ = 0** : `M2 = 0` et `M3 = M1` **exactement**.
3. **M1 non nul possible** : un cas où `C ≠ B` seul (champ inchangé, données modifiées) donne `M1 ≠ 0`.
4. **M1 ≠ 0 par changement de champ** (Q5) : retrait d'un partant ⇒ `M1 ≠ 0`, et le test vérifie que la cause est bien le **champ** et non l'information.
5. **Même indicateur** : les trois mesures partagent `P` (test structurel).

**Critère de validation.** Les 5 tests verts. Le n°3 **échouerait avec ma définition v1** (`M1 = 0`), ce qui prouve la correction.

**Point d'arrêt.** Validation par vous avant É7.

---

## ÉTAPE 7 — Historisation, archivage, purge

**Périmètre exact.** Constituer le corpus du Niveau 2 **survivant à la purge**, en réutilisant l'archivage existant.

**Fichiers concernés.** `ia_archive_service.dart:187`, `:304`, `:753`, `:1081` ; `politiques_conservation.dart` ; `backup_service.dart:411`.

**Modifications prévues.**
- Réutiliser les **primitives** de sérialisation par shards mensuels de `IaArchiveService`.
- **Ne pas écrire** un second archivage.
- Vérifier l'inclusion des tables `c56_*` dans les sauvegardes.

**Protections.**
- **É1 obligatoirement terminée** : archiver dans une base purgée serait un contresens.
- Aucune donnée d'apprentissage n'est remplacée par le pronostic IA + PMU (votre §4).
- **Réserve R-M1** attachée au chantier 56 : non levée.

**Tests.**
1. Cycle écriture → archive → relecture : contenu **identique**.
2. Une purge simulée ne supprime **aucune** ligne du corpus (rattachée à un résultat).
3. Sauvegarde → restauration restitue instantanés et paramètres figés.
4. Les données d'apprentissage sont **intactes** après archivage.

**Critère de validation.** Les 4 tests verts.

**Point d'arrêt.** Validation par vous avant É8.

---

## ÉTAPE 8 — Affichage des deux lignes et comportement réel des auras

**Périmètre exact.** Conteneur unique de ligne 2, producteur unique, **aucun seuil θ**.

**Fichiers concernés.** Couche d'affichage, en aval de `lib/services/`. Conteneur calqué sur `partantsParRangIA` (`zt_models.dart:1376`), qui est le **modèle** de mutualisation validé.

**Modifications prévues.**
- Conteneur unique `pronosticIAPlusPMU` (nom indicatif).
- Appliquer les quatre situations du plan fonctionnel §2.5 (aucune donnée, aucun changement, app fermée, score modifié sans changement de position).
- Auras selon les **règles déjà validées**, **sans seuil nouveau**.

**Protections.**
- Les quatre règles d'aura validées restent **seules** applicables.
- Aucune pénalisation du cheval absent d'un partiel.
- **Aucune aura pour un déplacement purement mécanique.**

**Tests.** **Ce que vous exigez : des tests de comportement réel, pas une recherche d'absence de symbole.**

| # | Test | Ce qu'il vérifie réellement |
|---|---|---|
| 1 | **Ajustement non nul, rang inchangé** ⇒ **aucune aura** | La dissociation ajustement/aura |
| 2 | **Déplacement mécanique** (un autre cheval se déplace, celui-ci non) ⇒ **aucune aura** | Le cas « déplacement purement mécanique » |
| 3 | **Ajustement de signe opposé au changement de rang** ⇒ aucune aura | La concordance de signe |
| 4 | **Attribution individuelle démontrable** : ajustement propre + rang change dans le même sens ⇒ aura | Le cas positif |
| 5 | **À λ = 0** : ligne 2 = ligne 1 ⇒ aucune aura possible | Cohérence globale |
| 6 | **Cheval absent d'un partiel** : ni f, ni pénalité, ni aura | Non-pénalisation |

`[DÉRIVÉ]` Le test n°2 est celui que la v1 ne savait pas produire : il vérifie le **comportement**, pas l'absence d'un identifiant.

**Critère de validation.** Les 6 tests verts.

**Point d'arrêt.** Validation par vous avant É9.

---

## ÉTAPE 9 — Intégration transverse : les 13 fichiers, pas cinq

**Périmètre exact.** **Votre §4 : le périmètre n'est pas limité à cinq écrans.** Il couvre toute l'application.

**Fichiers concernés** `[MESURÉ]` §2.5 — **13 fichiers, 95 occurrences** :

| Fichier | Occ. | Nature |
|---|---:|---|
| `lib/screens/conseils_screen.dart` | 16 | Conseils |
| `lib/screens/home_screen.dart` | 12 | Accueil |
| `lib/screens/course_detail_screen.dart` | 11 | Détail course |
| `lib/widgets/bet_bottom_sheet.dart` | 10 | Fiche de pari |
| `lib/services/alert_service.dart` | 7 | Notifications |
| `lib/services/recommandation_pari_service.dart` | 6 | Recommandation |
| `lib/services/ia_pronostic_engine.dart` | 6 | Moteur |
| `lib/screens/programme_screen.dart` | 5 | Programme |
| `lib/screens/best_bet_screen.dart` | 5 | Best Bet / Meilleurs paris |
| `lib/screens/races_screen.dart` | 4 | Réunions / Courses |
| `lib/services/widget_service.dart` | 2 | Widget d'accueil |
| `lib/models/zt_models.dart` | 2 | Accesseur |
| `lib/utils/premium_utils.dart` | 1 | Premium |

`[DÉRIVÉ]` **Conforme à votre inventaire** : accueil, réunions, courses, détails, meilleurs paris, Best Bet/PARIS, conseils, notifications, recommandation, widget, premium. **La liste n'est pas limitative** ; tout fichier présentant un pronostic IA entre dans le périmètre.

**Modifications prévues.**
- **Une seule source de référence.** Aucun recalcul indépendant par écran.
- Les **deux écrans** qui recalculent (`course_detail_screen.dart:61`, `paris_detail_screen.dart:134` via `genererPronostic`) deviennent **consommateurs**.
- `bet_bottom_sheet.dart:3163` (`extraireScoresCriteres`) : consommateur.

**Protections.**
- Ligne 1 **strictement inchangée**.
- **Ne pas remplacer** les données historiques ou d'apprentissage par le pronostic IA + PMU (votre §4).

**Tests** — les six vérifications de T.5, plus la vôtre :
1. Inventaire complet, grep reproductible, **chiffré et daté** (référence : 13 fichiers / 95 occurrences au 2026-12-03).
2. **Identité inter-écrans** : égalité stricte du classement de ligne 2 dans les 13 fichiers.
3. **Propagation** : une actualisation atteint **tous** les consommateurs.
4. **Absence de recalcul** : compteur d'appels ; un affichage ne déclenche aucun calcul.
5. **Non-régression ligne 1**.
6. **Protection de l'apprentissage** : afficher la ligne 2 ne produit **aucune** écriture d'apprentissage.
7. **Écran oublié = défaut bloquant**, pas une amélioration ultérieure (§T.5).

**Critère de validation.** Les 7 tests verts, dont l'inventaire **re-mesuré** (le nombre d'occurrences peut avoir changé ; le test doit échouer si un fichier apparaît).

**Point d'arrêt.** Validation par vous avant É10.

---

## ÉTAPE 10 — Non-régression

**Périmètre exact.** Prouver que **rien de protégé** n'a bougé.

**Modifications prévues.** Aucune : uniquement des tests.

**Les 10 contrôles.**

| # | Contrôle | Méthode |
|---|---|---|
| 1 | 19 critères : mêmes scores | Comparaison avant/après, corpus réel |
| 2 | Σ = 1.26 par défaut | `poids_projection_test.dart:217`, `:1214` |
| 3 | `projeter()` ⇒ Σ = 1 | Test existant |
| 4 | Seuils IA inchangés | Test d'absence de modification |
| 5 | Gradient descent : trajectoire identique | Rejeu |
| 6 | TOP3 learning, ELO, calibration | Tests existants |
| 7 | Critère R + fenêtre 30 min | Test existant |
| 8 | `cascadeRecommandation` | Test existant |
| 9 | Règles PMU et gains | `estimation_best_bet.dart:22-29`, `:118-130` |
| 10 | Les **six** appelants : sortie identique | Test par appelant |

**Protections.** Structurelles (§1.1) **et** testées — votre règle : « une séparation structurelle ne dispense pas des tests ».

**Critère de validation.** Les 10 contrôles verts, trois suites complètes, seeds `20260612` / `77314429`.

**Point d'arrêt.** Validation par vous avant É11.

---

## ÉTAPE 11 — Performance et stockage, sur le téléphone cible

**Périmètre exact.** Produire les mesures que vous énumérez. **Aucun seuil métier arbitraire.**

**Modifications prévues.** Instrumentation de mesure uniquement.

**Les mesures exigées (votre §9).**

| # | Mesure | Méthode |
|---|---|---|
| 1 | Temps de calcul | Chronométrage du contrôle vs calcul initial |
| 2 | Temps de rafraîchissement | Passe d'actualisation complète |
| 3 | CPU | Profilage |
| 4 | RAM | Profilage |
| 5 | Volume de stockage | Octets par course |
| 6 | Croissance quotidienne / mensuelle / annuelle | Extrapolation depuis le volume mesuré |
| 7 | Impact sur sauvegardes/restaurations | Durée et taille |
| 8 | Impact des accès SQLite | Nombre et durée des requêtes |
| 9 | **Téléphone cible** | Mesure sur l'appareil, pas seulement sur poste de développement |

`[DÉRIVÉ]` **Aucun seuil n'est fixé ici.** Votre §9 est explicite : « les limites acceptables seront validées sur la base de mesures et des contraintes réelles ». Fixer un seuil serait reproduire l'erreur du θ.

**Protections.** Aucune modification fonctionnelle.

**Critère de validation.** Les 9 mesures produites, **chiffrées**, soumises. **Aucune conclusion d'acceptabilité** n'est écrite sans votre validation.

**Point d'arrêt.** Validation par vous avant É12.

---

## ÉTAPE 12 — La porte du Niveau 2, en quatre étapes distinctes

**Périmètre exact.** Distinguer ce que la v1 confondait en un seul bloc (votre §10).

**Les quatre étapes, désormais séparées.**

| # | Étape | Ce qu'elle produit | Ce qu'elle n'autorise pas |
|---|---|---|---|
| **A** | Clôture du développement et stabilisation du **Niveau 1** | Les 13 fonctionnalités livrées, testées, non régressives | Aucune activation externe |
| **B** | Constitution du **corpus** | Les courses s'accumulent, rattachées à un résultat officiel | Aucune décision mathématique |
| **C** | **Validation statistique ultérieure** des coefficients externes | Étude de l'importance individuelle, relative, globale ; détermination des `aₖ` et de `λ` | Aucune activation |
| **D** | **Autorisation explicite d'activer le Niveau 2** | Votre décision | — |

`[DÉRIVÉ]` **A, B et C ne sont pas des préalables « en bloc » mais une séquence.** A peut être clos alors que B est en cours. C ne peut démarrer qu'après B. **D n'est franchissable que par vous.**

**Interdits permanents, inscrits ici et non après.**
- **Aucune activation automatique de λ.**
- **Aucun coefficient externe déclaré définitivement nul** (votre §10 ; cohérent avec le §16.2 de la clôture).
- **Aucune modification de l'apprentissage de l'IA.**

**État du corpus** `[MESURÉ]` **40 courses / 4 jours utiles**. Besoin **63 à 174 courses**. `[MESURÉ]` McNemar exact : discordances ≤ 3 ⇒ `p = 1.0000` par construction ; `b=13, c=7` → `0.2632` ; `b=15, c=9` → `0.3075`. **Aucun `p` n'atteint 0.05.** La non-significativité est une **impossibilité arithmétique**, pas un résultat.

**Tests.** Aucun test de code. **Critère de validation** : les quatre étapes écrites, **aucune cochée**, et vous seul pouvez cocher D.

**Point d'arrêt.** **Fin du chantier technique. Le chantier s'arrête ici.**

---

# PARTIE V — DÉPENDANCES ET COHÉRENCE DES 13 ÉTAPES

## 5.1 Vos 13 étapes sont-elles conservées ?

**Oui, les 13 sont conservées.** `[DÉRIVÉ]` Aucune n'a été supprimée par les corrections. Deux ont changé de **contenu**, pas de place :

| Étape | Changement v2 |
|---|---|
| **É1** | Sens inversé : la v1 proposait trois options de politique ; la v2 **applique votre règle** et se limite au **raccordement** |
| **É6** | Terme d'interaction **retiré** ; M1/M2/M3 dans **vos** définitions |
| **É2** | Ajout du **champ réel** (Q5) et de l'**extension aux états adaptatifs** (§8) |
| **É3** | Condition **corrigée** ; ajout du cas **report de course** |
| **É9** | Périmètre **13 fichiers** au lieu de 5 |
| **É12** | **Quatre étapes** distinctes au lieu d'un bloc |

## 5.2 Ordre d'exécution ARRÊTÉ après É0 — V-A

**Vous avez retenu V-A : la persistance doit exister avant son utilisation.**

### 5.2.1 Ordre définitif

```
É0  Vérifications techniques et validation du périmètre          ✔ FAIT
É1  Conservation, purge, raccordement du résultat officiel
É4  Migration additive groupée du socle SQLite (v4 → v5)
É2  Capture et conservation des données de référence à t₀
É3  Exploitation du chemin existant de lecture des externes
É5  Analyse IA de contrôle à paramètres figés
É6  Trois mesures M1 / M2 / M3
É7  Historisation, archivage, purge
É8  Affichage deux lignes, auras (sans seuil θ)
É9  Intégration transverse
É10 Non-régression
É11 Performance et stockage
É12 Porte du Niveau 2
```

`[DÉRIVÉ]` **Aucune étape n'est supprimée. Aucun objectif fonctionnel n'est modifié.** Seules les positions d'É4 et d'É3 changent.

### 5.2.2 Graphe des dépendances

```
É0 ──► É1 ──► É4 ──► É2 ──► É3 ──► É5 ──► É6 ──► É8 ──► É9 ──► É10 ──► É11 ──► É12
              │                              │
              └──────────► É7 ◄──────────────┘
                   (dépend de É1 et É4)
```

| Étape | Dépend de | Vérification |
|---|---|---|
| É1 | É0 | `[DÉRIVÉ]` Ne touche que `pronostics` (existant) ⇒ **aucune dépendance à É4** |
| É4 | É1 | `[DÉRIVÉ]` La migration crée `c56_*` ; elle n'exige d'É1 que la règle de purge arrêtée |
| É2 | **É4** | `[MESURÉ]` Écrit dans `c56_*` ⇒ **les tables doivent exister** |
| É3 | É2 | `[DÉRIVÉ]` Écrit `c56_reference_externe` ⇒ exige `c56_pronostic_initial` |
| É5 | É2, É3 | `[DÉRIVÉ]` Lit l'instantané et les références |
| É6 | É5 | `[DÉRIVÉ]` Mesure les trois pronostics |
| É7 | É1, É4 | `[DÉRIVÉ]` Archive les `c56_*` et dépend de la purge raccordée |
| É8 | É5 | `[DÉRIVÉ]` |
| É9 | É5, É8 | `[DÉRIVÉ]` |
| É10 | toutes | — |
| É11 | É2, É5, É7 | — |
| É12 | — | — |

### 5.2.3 Les deux points que É0 devait vérifier

**1. É1 dépend-il de tables créées en É4 ?** → **NON.** `[DÉRIVÉ]`

Votre instruction : « Si une telle dépendance existe, distinguer la conception de la politique de conservation de son raccordement technique effectif. »

| Opération d'É1 | Table touchée | Créée par |
|---|---|---|
| Écrire `resultat_officiel` | `pronostics` | **schéma v1 (existant)** |
| Lire le pronostic à marquer | `pronostics` | **existant** |
| Lire le résultat officiel | `resultat_officiel_repository` (SharedPreferences) | **existant** |

`[DÉRIVÉ]` **Aucune table `c56_*` n'est utilisée par É1.** La distinction que vous demandez est donc satisfaite sans aménagement : la **conception de la politique** est déjà validée (§17.3 de la clôture), et son **raccordement technique** (É1) se fait **entièrement sur l'existant**.

**2. L'inversion de la v1 est-elle corrigée ?** → **OUI.**

`[CORRIGÉ]` La v1 écrivait (`É2` → `É4`) alors que la persistance n'existait pas. L'ordre V-A inverse : **É4 précède É2**.

### 5.2.4 Une conséquence à signaler : É3 n'est plus parallélisable

`[DÉRIVÉ]` Dans la v1, É3 pouvait démarrer immédiatement (elle ne lisait que l'existant). Désormais, É3 **écrit** `c56_reference_externe`, donc elle **dépend d'É2**.

`[DÉRIVÉ]` Ce n'est pas une régression : c'est la conséquence directe de V-A. **Aucun objectif d'É3 n'est modifié** — seule sa position change.

---

# PARTIE VI — CE QUE LE CHANTIER APPORTE, ET CE QUI RESTE IDENTIQUE

## 6.1 Votre §5, intégré sans ambiguïté

**Reste strictement identique** — et n'est **pas** concerné par le chantier :

le moteur IA initial ; ses 19 critères ; ses formules ; ses poids ; ses seuils ; ses mécanismes d'apprentissage ; ses historiques ; toutes les fonctionnalités déjà validées.

**Est apporté par le chantier 56** — la liste complète, sans réduction :

| # | Fonctionnalité | Étape |
|---|---|---|
| 1 | Deux lignes de pronostic | É8 |
| 2 | Pronostic IA initial **figé** | É2 |
| 3 | Pronostic IA + PMU **indépendant** | É5, É8 |
| 4 | Actualisation | É5 |
| 5 | Verrouillage à T−10 | É8, É3 |
| 6 | Commentaires adaptés | É8 |
| 7 | Auras | É8 |
| 8 | Fenêtres explicatives | É8 |
| 9 | Historiques | É7 |
| 10 | Statistiques comparatives | É6, dérivées |
| 11 | Archivage | É7 |
| 12 | Collecte et évaluation indépendante des externes | É3 |
| 13 | Intégration transverse | É9 |

`[DÉRIVÉ]` **Le chantier n'est pas une constitution de corpus.** Le corpus (É7) est **une** des 13 fonctionnalités, et il n'existe que pour rendre la mesure possible.

## 6.2 Critère de succès global

`[DÉRIVÉ]` À `λ = 0`, le **pronostic publié** est inchangé (ligne 1 = ligne 2, `M2 = 0`), et :

- les **12 autres** fonctionnalités sont livrées ;
- le corpus est constitué, rattaché à un résultat officiel, et **prouvé non fuité** (É5, tests 1–10) ;
- **aucune** ligne de `lib/services/ia_*` protégée n'a changé de comportement.

---

# PARTIE VII — POINT D'ARRÊT

**État vérifié après É0 :**

| Élément | Valeur `[MESURÉ]` |
|---|---|
| Branche | `main` (seule) |
| HEAD | `ff76f3d46bb20176040821541ddae6b1513c1e2a` |
| `git status --porcelain -- lib/ test/` | **vide** — 0 ligne |
| Fichiers d'étude conservés | **45** |
| Push GitHub | **aucun** |

## VII.1 Ce que É0 a résolu

| # | Arbitrage | Résultat |
|---|---|---|
| **S1** | Portée de l'unicité | `UNIQUE` **déplacé** de `c56_parametre_fige` vers `c56_contenu_parametres` — mon schéma v2 était faux |
| **S2** | Référence externe / purge | FK vers `pronostics` **supprimée** ; instantané minimal + `empreinte_origine` en trace |
| **S3** | Type de l'état d'arrivée | `TEXT` unique → **trois colonnes** (`arrivee_groupes`, `arrivee_definitive`, `statut_course`) |
| **S4** | Migration groupée | **Retenu** : v4 → v5, une seule migration |
| **S5** | `_dernierDiagnosticDiscipline` | **Aucun consommateur dans `lib/`.** Risque latent, solution proposée, **non appliquée** |
| **V** | V-A | **Retenu.** É1 ne dépend pas d'É4 (vérifié). É3 devient dépendante d'É2 |

## VII.2 Ce que É0 laisse ouvert

| # | Point | Où |
|---|---|---|
| 1 | Frais d'écriture réels (6 tables / pronostic) | É4 / É11 |
| 2 | `backup_service.dart:411` doit-il lister les `c56_*` ? | É4 |
| 3 | `kTablesPermanentes` doit-il inclure les `c56_*` ? | É4 |
| 4 | Solution S5 appliquée en É2 ? | **Votre décision** |

## VII.3 Documents du chantier

| Document | Lignes |
|---|---|
| `docs/CLOTURE_PHASE_MATHEMATIQUE_CHANTIER56.md` | §1–§17 |
| `docs/PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` | **ce document**, corrigé par É0 |
| `docs/ETAPE_0_RAPPORT_VERIFICATIONS_CHANTIER56.md` | rapport É0 |

**Aucune modification de `lib/` ni `test/`. Aucune migration SQLite. Aucune intégration de formule. Aucun développement fonctionnel. Aucun passage à É1. Une seule branche : `main`. Aucun push GitHub.**

**J'arrête le travail ici et j'attends votre validation d'É0 avant d'engager É1.**

---

# VIII — MISE À JOUR APRÈS É1 ET É1-B (3 décembre 2026)

## VIII.1 État réel des étapes

| Étape | Statut `[MESURÉ]` |
|---|---|
| É0 — vérifications | **close** |
| É1 — raccordement du résultat officiel | **close** (rapport : `docs/RAPPORT_E1_RACCORDEMENT_CHANTIER56.md`, 25 tests) |
| **É1-B — couverture historique, chemin C, B1-T12 réel** | **close** (rapport : `docs/RAPPORT_E1B_CHEMIN_C_ET_B1T12_CHANTIER56.md`, 31 + 10 tests) |
| É1-C — purge SQLite | **NON IMPLÉMENTÉE — conception à définir** |
| É4 | **non engagé** |

## VIII.2 Ce que l'architecture réelle a retenu

1. **Deux mécanismes de purge, jamais fusionnés.** M1 (`_purgerVieuxPronostics`,
   `ia_memory_service.dart:1393`) agit sur `SharedPreferences` et la mémoire IA
   active : 90 jours, `_maxPronostics = 600`. M2 (purge SQLite) **n'existe pas**.
2. **Deux espaces de clés.** `pronostics.cle_course` = `'co_' + sha256[0:16]`
   (irréversible) ; le dépôt de résultats utilise `courseKey` =
   `'R{n}C{n}_{ddmmyyyy}'` (réversible). Le pont est le décodage de `contenu`
   via `IdentiteCoursePmu.construire`.
3. **Trois chemins distincts** A (gains tardifs, réseau), B (capture L0 +
   courses admises, réseau), C (historique, **sans réseau**).
4. **Un curseur durable dans `meta`** pour la couverture historique : +90 jours
   par lot réussi, jusqu'à la plus ancienne ligne réellement présente, puis
   retour au présent. Aucune nouvelle table, aucun nouvel index, **aucune
   migration** : `meta` existe en v4.
5. **Trois points d'injection minimaux**, sans effet en production : chargeur de
   résultat (`ServiceGainsTardifs`), fournisseur de dépôt et horloge
   (`ZoneTurfService`).

## VIII.3 Rectification importante pour É1-C

`[MESURÉ]` `_maxPronostics = 600` **ne borne pas** la table SQLite : il est
propre à la mémoire IA active et n'est référencé par aucune requête SQLite.
Preuve : 700 pronostics insérés, 700 comptés (dont 650 avec `resultat_officiel`).
Aucun `DELETE FROM pronostics` dans `lib/`, aucun `LIMIT` sur la lecture.

`[DÉRIVÉ]` **La conception d'É1-C doit donc partir d'une table de volume non
borné**, avec conservation sans limite de durée des pronostics portant un
résultat officiel (règle D8). Les mesures de coût disponibles sont synthétiques
(122 ms pour un lot de 90 jours sur 300 lignes) et ne préjugent pas du volume
réel des archives.

## VIII.4 Limites résiduelles transmises à É1-C

Mesures synthétiques uniquement. Concurrence démontrée dans un seul isolate.
Aucune information permettant d'établir la chronologie de publication de deux
réponses PMU contradictoires. État IA vérifié par le disque, sans accès aux états
purement en RAM.

**Aucune migration SQLite. Aucun exécuteur de purge. Aucune suppression de
pronostic. Une seule branche : `main`. Aucun push GitHub.**

**É1-B est close. J'arrête le travail et j'attends votre autorisation pour
É1-C.**

---

# IX — MISE À JOUR DU 3 DÉCEMBRE 2026 (R6) — PLANIFICATION DE L'AUDIT GLOBAL

`[DÉCLARÉ]` **Cette partie n'ouvre aucun chantier et n'autorise aucun développement.**
Elle étend la **planification de l'audit global** aux exigences validées après É1-B.
Elle ne modifie **aucune** des parties 0 à VIII.

## IX.1 — Objet

L'audit total devra vérifier **les deux mécanismes** issus du chantier 56, séparément puis
conjointement. Cette extension est une **décision validée**, pas une proposition.

## IX.2 — Extension du Bloc 1

Le Bloc 1 reste **CLOS dans son périmètre d'origine** (`FEUILLE_DE_ROUTE_GENERALE.md` §6.1 :
« CLOS, NE PAS ROUVRIR »). Les points ci-dessous sont un **ajout**, pas une réouverture.

| # | Vérification | Méthode attendue |
|---|---|---|
| B1-E1 | Intégrité de l'IA : 19 critères, poids, formules | inventaire + diff contre référence |
| B1-E2 | **Séparation effective** des deux mécanismes | prouver qu'aucune écriture du second n'atteint la mémoire IA |
| B1-E3 | Exactitude des calculs du pronostic **actualisé** | recalcul indépendant, comparaison terme à terme |
| B1-E4 | **Absence d'apprentissage** sur le second pronostic | prouver l'absence de tout appel d'écriture de poids |
| B1-E5 | Pertinence des mises à jour t₀ → T−10 | diff des informations avant / après |
| B1-E6 | Qualité des évaluations | contrôle des Modes 1, 2, 3 |
| B1-E7 | Fiabilité des indicateurs de performance | recalcul sur échantillon connu |
| B1-E8 | **Absence de dérive** | séries temporelles, détection de rupture |
| B1-E9 | **Reproductibilité** des analyses | même entrée ⇒ même sortie, horodatage + version de poids |

`[DÉCLARÉ]` **Aucune correction automatique.** Toute amélioration doit être **démontrée**,
puis **soumise à validation** avant application.

## IX.3 — Extension du Bloc 3

Cohérence de bout en bout, sans outil oublié : écrans, onglets, menus, fenêtres, profil,
historiques, imports, exports, sauvegardes, restaurations, statistiques, navigation,
affichage des résultats.

`[DÉCLARÉ]` La liste est **explicitement non limitative**. L'audit devra l'étendre.

## IX.4 — Adaptation des outils — condition technique de l'audit

L'audit ne peut pas comparer ce que les outils ne savent pas montrer. Les outils suivants
devront donc être adaptés **avant** la phase de comparaison :

laboratoire IA, statistiques IA, statistiques générales, outils de vérification, de test,
d'évaluation, de diagnostic, de simulation, analyses historiques, analyses de ROI, analyses
d'erreurs, détection de dérive.

`[DÉCLARÉ]` Les outils **exclusivement dédiés à l'apprentissage** conservent leur
responsabilité d'origine et **ne sont pas adaptés**.

`[MESURÉ]` Le terme « IA interactive » **n'existe pas** dans `lib/` (0 occurrence). Il ne
peut donc pas figurer dans la liste des outils à adapter sans clarification préalable.

## IX.5 — Les trois mesures et leur verrou

`[MESURÉ]` `M1 = P(C) − P(B)`, `M2 = P(S) − P(C)`, `M3 = M1 + M2 + terme d'interaction`.
Le terme d'interaction **n'est pas nul en général** et doit être **calculé**, non supposé.

`[MESURÉ]` **Le pronostic IA initial figé n'existe pas.** `insererPronostic` n'a **qu'un
seul appelant** — `depot_pronostics_externes.dart:385` — et c'est le pronostic **externe**.

`[DÉRIVÉ]` **M1, M2 et M3 ne sont pas calculables aujourd'hui.** Le Bloc 1 étendu
(B1-E3, B1-E6) et toute référence PMU seule sont **bloqués par le même verrou**.

`[DÉRIVÉ]` **Ce verrou doit être levé avant l'audit**, et il relève d'une **décision
utilisateur** : il touche à l'architecture d'enregistrement du pronostic, pas à une formule.

## IX.6 — Conditions de comparaison exigées par l'audit

Une comparaison n'est recevable que si, au minimum : mêmes courses ; mêmes conditions
d'éligibilité ; **mêmes instants de référence** ; mêmes règles PMU ; mêmes mises unitaires ;
même source de résultat officiel ; **aucun recalcul rétroactif** ; **aucune information
post-course** ; séparation stricte apprentissage / évaluation ; traçabilité ;
reproductibilité ; **mesure de l'incertitude statistique**.

`[MESURÉ]` Le corpus appariable compte **22 courses** et **249 participants**.
`[DÉRIVÉ]` **À cette taille, aucun écart de performance modéré ne peut être déclaré
significatif.** Un rapport d'audit qui présenterait un tel écart comme une preuve serait
faux.

## IX.7 — Point d'arrêt de cette partie

**Aucun développement fonctionnel. Aucune modification d'É1-C. Aucune modification des
formules validées. Une seule branche : `main`. Aucun push GitHub supplémentaire sans
autorisation.**

**Fin IX.**

---

# X — MISE À JOUR DU 4 DÉCEMBRE 2026 — É1-C IMPLÉMENTÉE, ET ARBITRAGES B1 À B8

> ⚠️ Cette partie **actualise** VIII.1 (qui indiquait « É1-C NON IMPLÉMENTÉE ») et
> IX.7 (qui interdisait toute modification d'É1-C). Les deux formulations étaient
> exactes **à leur date**. Elles ne le sont plus.

## X.1 — État réel des étapes au 4 décembre 2026

| Étape | Statut `[MESURÉ]` |
|---|---|
| É0 | **close** |
| É1 | **close** (25 tests) |
| É1-B | **close** (130 tests) |
| **É1-C** | **IMPLÉMENTÉE ET TESTÉE — 67 tests verts — NON ACTIVÉE** (`kPurgeE1CActivatee = false`) |
| É4 | **non engagé** |

## X.2 — Ce que l'implémentation d'É1-C a réellement changé au plan

Trois écarts entre le plan de VIII et le code livré, tous assumés :

| # | Le plan prévoyait | Le code fait | Pourquoi |
|---|---|---|---|
| 1 | Une collecte des 4 sources supposées chargées | **Une préparation explicite** de S2 et L0 (`if (!_s2.estCharge) await _s2.charger();`) | `[MESURÉ]` `ResultatOfficielRepository.charger()` n'a **aucun appelant** dans `lib/` hors `enregistrer()` et `restaurerDepuisBackup()` ; son lecteur `entreePourIdentite` ne charge pas. Sans préparation, S2 est silencieusement « vide ». |
| 2 | Un rapport à 4 sources | Un rapport à 4 sources **plus** un champ `dependances` | Une source non chargée n'est pas une source vide : l'état doit être **déclaré**, pas supposé. |
| 3 | R8 `ADMISSIBLE` sur S3 seule | R8 exige **S2 lue et vide** et **S4 lue et vide** | Une source douteuse interdit de conclure à l'absence. Le motif de refus est explicite (`sourceS2Indisponible`, `sourceL0Indisponible`). |

## X.3 — Arbitrages B1 à B8 intégrés au plan

| # | Arbitrage | Où il est consigné |
|---|---|---|
| **B1** | Référence PMU seule **retenue** comme instrument d'évaluation interne : pas un troisième moteur, aucun apprentissage, invisible dans les écrans normaux, aucun mécanisme de fusion. | `FEUILLE_DE_ROUTE_GENERALE.md` §24.5.1 ; `ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md` §17.1 |
| **B2** | **Quatre repères temporels** pour le futur Bloc 2 : T1 (t₀), T2 (T−10), T3 (cote directe), T4 (post-départ). T1 et T2 **n'existent pas en base**. | `ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md` §17.2 |
| **B3** | « PMU seule » = **classement par cotes croissantes**, au repère choisi. **Ma thèse de redondance à 65 % est RETIRÉE** : la saturation du critère `cote` (34,6 %) rend les deux classements non superposables. | `ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md` §17.3 |
| **B4** | Cotes post-départ : **contrôle de conformité temporelle uniquement**, pas de diagnostic de dysfonctionnement. | `ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md` §17.4 |
| **B5** | Cotes post-départ : position simple, pas d'observation transformée en défaut confirmé. | `ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md` §17.4 |
| **B6** | L'« IA interactive » **EXISTE** : c'est **« Conseil IA »** (`AlertType.conseilIA`). Ma conclusion antérieure était **fausse**. | `RECHERCHE_IA_INTERACTIVE_CHANTIER56.md` (document dédié) |
| **B7** | Le futur agent IA indépendant devra **réutiliser** cette chaîne, pas la réinventer. | `PREPARATION_AGENT_IA_INDEPENDANT.md` §9 |
| **B8** | Les futurs outils de contrôle devront **distinguer** les 4 repères temporels et refuser toute comparaison non homogène. | `PREPARATION_AGENT_IA_INDEPENDANT.md` §10 |

## X.4 — Ce que X ne change pas

- **Aucune migration SQLite.** Le schéma reste **v4** (`kVersionSchema = 4`).
- **Aucune table `c56_*`.** Aucun nouvel index.
- **Aucune activation.** `kPurgeE1CActivatee = false`.
- **Aucune modification** des 19 critères, des formules, des poids (Σ = 1,26),
  des seuils, de la descente de gradient, du TOP3, de l'ELO, de la calibration,
  de la normalisation, de la mémoire IA, de `_maxPronostics = 600`, de
  `_maxPronosticsAge = 90`, ni du critère R.
- **Un seul exécuteur de purge** (M2), **jamais fusionné** avec M1
  (`_purgerVieuxPronostics`), qui reste intact.

**Une seule branche : `main`. Aucun push sans validation. Aucune suppression réelle.**

**Fin X.**

---

# XI — MISE À JOUR DU 5 DÉCEMBRE 2026 — F-1 ET F-2 LIVRÉS, É1-C CLOSE (NON ACTIVÉE)

> ⚠️ Cette partie **actualise** X.1 (qui indiquait « É1-C = 67 tests verts ») et
> X.4 (qui listait les interdictions). Les deux étaient exactes **à leur date**.
> Toutes les décisions de I à X sont conservées.

## XI.1 — État réel des étapes au 5 décembre 2026

| Étape | Statut `[MESURÉ]` |
|---|---|
| É0 | **close** |
| É1 | **close** (25 tests) |
| É1-B | **close** (130 tests) |
| **É1-C** | **CLOSE — 161 tests verts — TOUJOURS NON ACTIVÉE** (`kPurgeE1CActivatee = false`) |
| É4 | **non engagé** |

## XI.2 — Ce que les correctifs ont changé au plan

| # | Le plan prévoyait | Le code fait | Pourquoi |
|---|---|---|---|
| 1 | Un curseur « déterministe » suffisant | Le curseur est **persisté** (`e1c_purge_curseur`) **et relu** | Sans persistance, chaque passage repartait du début : les 100 premiers candidats étaient réexaminés indéfiniment |
| 2 | Un plafond de 100 **par passage** | Un plafond **cumulé** de 100 / 24 h **glissantes**, en plus du plafond par passage | 100 par passage = 100 × N passages. Le mandat exigeait une borne cumulée |
| 3 | « Relecture sous verrou » (§7) | La relecture couvre aussi le **quota**, dans la transaction | Un instantané de début de passage devient obsolète : deux écrivains pouvaient dépasser 100 ensemble |
| 4 | `lireMeta` hors transaction acceptable | `lireMeta` passe à `_executeur` | Dans une transaction, `_base` sortait de l'unité atomique (interblocage documenté `:104-117`) |

## XI.3 — Concurrence : ce que le plan peut affirmer, et ce qu'il ne peut pas

- `[MESURÉ]` Deux **connexions indépendantes** sur le même fichier ⇒ cumul borné à 100.
- `[MESURÉ]` Deux passages simultanés dans le même processus ⇒ 1 seul accepté
  (`dejaEnCours`), garde limité à `ModePurge.execution` (la simulation n'est jamais bloquée).
- `[MESURÉ]` `PontElo` est un singleton, `ouvrir()` idempotent, un unique appelant
  (`elo_service.dart:2439`) ⇒ **une seule connexion d'écriture par processus**.
- `[NON MESURÉ]` **Deux processus applicatifs distincts** simultanés : non instrumenté.
  Le plan **ne doit pas** inscrire cette garantie.

## XI.4 — Performance : les chiffres, sans arrondi flatteur

`[MESURÉ]` sur ce bac à sable FFI, **pas** sur Android de production :

| Volume | Simulation | µs/ligne | Sous 1 500 ms |
|---|---|---|---|
| 600 | 287–367 ms | 479 à 612 | oui |
| 3 000 | 1 194–1 560 ms | 398 à 520 | limite, instable |
| 10 000 | 3 230–4 477 ms | 323 à 448 | **non** |

> ⚠️ **Valeurs en INTERVALLE, jamais des constantes.** Deux exécutions
> successives sur la même machine diffèrent.

Exécution : 4 passages de 100 suppressions chacun, ≈ 700–800 ms par passage,
`dureeTotale` de **2 803 à 3 406 ms** selon le volume et la charge.

⚠️ **RECTIFICATION (voir XII.4)** : il est **faux** d'en conclure que le coût est
« borné par le plafond, pas par la taille du stock » de manière générale. Le
plafond borne les **suppressions**, pas les **examens**. Dans ces scénarios
seulement, la boucle s'arrête au plafond avant d'avoir parcouru tout le stock.

`_maxPronostics = 600` borne la **mémoire IA active**, pas SQLite (`G-loi` :
601 lignes stockées, 601 examinées).

## XI.5 — Ce que XI ne change pas

- **Aucune migration SQLite.** Schéma **v4** (`kVersionSchema = 4`).
- **Aucune table `c56_*`.** Aucun nouvel index.
- **Aucune activation.** `kPurgeE1CActivatee = false`.
- **Aucune modification** des 19 critères, des formules, des poids (Σ = 1,26),
  des seuils, de la descente de gradient, du TOP3, de l'ELO, de la calibration,
  de la normalisation, de la mémoire IA, de `_maxPronostics = 600`, de
  `_maxPronosticsAge = 90`, ni du critère R.
- **Un seul exécuteur de purge** (M2), **jamais fusionné** avec M1.

**Une seule branche : `main`. Aucun push. Aucune suppression réelle. Aucun É4.**

**Fin XI.**

---

# XII — MISE À JOUR DU 5 DÉCEMBRE 2026 — L-F2-a ET L-F2-b CORRIGÉS

> ⚠️ **Ajout.** XI.3 et XI.4 sont **rectifiés** ci-dessous. Les décisions de I à XI
> restent intégralement valides.

## XII.1 — État réel des étapes

| Étape | Statut `[MESURÉ]` |
|---|---|
| É0, É1, É1-B | **closes** |
| **É1-C** | **CLOSE — 161 tests verts — TOUJOURS NON ACTIVÉE** |
| É4 | **non engagé** |

## XII.2 — Les deux derniers écarts plan/code, corrigés

| # | Le plan prévoyait | Le code fait désormais | Pourquoi |
|---|---|---|---|
| 5 | Un registre de fenêtre suffisant pour le plafond cumulé | Registre **+ preuve de vie** (`e1c_purge_derniere_suppression`), écrite dans la transaction | Le registre seul ne distinguait pas « première utilisation » de « disparition après usage » : une perte de la méta rendait 100 suppressions |
| 6 | Une fenêtre bornée des deux côtés | Fenêtre `]maintenant − 24 h, +∞[`, **sans borne haute** | La borne haute faisait sortir les suppressions réelles de la fenêtre lors d'un recul d'horloge, rendant 100 suppressions |

## XII.3 — Rectification de XI.3 (concurrence)

Les garanties déjà démontrées sont **préservées et re-vérifiées** : lecture
transactionnelle du quota, vérification avant suppression, comptabilisation
atomique, rollback cohérent, absence de double comptage, plafond cumulé, garde
anti-déclenchement. Les groupes `C` et `E` (9 tests) restent verts après
correctifs.

**La limite multi-processus reste déclarée** : aucune garantie n'est affirmée sur
deux **processus applicatifs** distincts. Aucune refactorisation d'architecture
Android ou SQLite n'a été engagée pour ce seul point, conformément au mandat.

## XII.4 — RECTIFICATION de XI.4 (performances)

> **XI.4 était trop générale.** La phrase « le coût est borné par le plafond, pas
> par la taille du stock » ne vaut que **pour les scénarios mesurés**. Elle ne
> doit **pas** être présentée comme une propriété générale du dispositif.

Formulation exacte : `kPlafondSuppressionsParPassage` limite les **suppressions**,
pas nécessairement le nombre de pronostics **examinés**. Dans les scénarios
mesurés, la boucle s'arrête au plafond avant d'avoir parcouru tout le stock — ce
qui borne le coût **dans ces scénarios**, et non par construction.

Les six grandeurs à distinguer systématiquement :

| Grandeur | Définition |
|---|---|
| **Stock total** | lignes présentes dans `pronostics` |
| **Candidats examinés** | lignes effectivement lues et jugées par la boucle |
| **Candidats admissibles** | lignes ayant satisfait toutes les conditions de suppression |
| **Suppressions réalisées** | lignes effectivement supprimées et validées |
| **Budget consommé** | durée réelle, comparée à `kBudgetCibleMs` |
| **Nombre de passages** | nombre d'appels à `executerPassage` nécessaires |

`[MESURÉ]` sur bac à sable FFI, **jamais** sur Android de production :

| Scénario | Stock | Examinés | Admissibles | Supprimés | Durée | Passages |
|---|---|---|---|---|---|---|
| `G-SIM-600` | 600 | 600 | 0 | 0 | 287–367 ms | 1 |
| `G-SIM-3000` | 3 000 | 3 000 | 0 | 0 | 1 194–1 560 ms | 1 |
| `G-SIM-10000` | 10 000 | 10 000 | 0 | 0 | 3 230–4 477 ms | 1 |
| `G-EXEC-600` | 600 | 400 | 600 | 400 | 3 188 ms | 4 |
| `G-EXEC-3000` | 3 000 | 400 | ≥ 400 | 400 | 3 406 ms | 4 |
| `G-EXEC-10000` | 10 000 | 400 | ≥ 400 | 400 | 3 198 ms | 4 |

> ⚠️ **Les durées sont des INTERVALLES, pas des constantes** `[MESURÉ]`. Deux
> exécutions successives sur la même machine donnent des valeurs différentes
> (1 194 / 1 560 ms à 3 000 lignes ; 4 477 / 3 230 ms à 10 000). Seuls les
> **examens**, les **suppressions** et les **passages** sont stables.

**Aucune campagne de performance nouvelle** : ces mesures suffisent à documenter
la distinction. Le budget de 1 500 ms reste un **objectif technique**, dépassé en
simulation à 10 000 lignes — ce qui n'a pas d'incidence sur l'exécution, bornée
par le plafond.

## XII.5 — Ce que XII ne change pas

Aucune migration (v4), aucune table `c56_*`, aucun index nouveau,
`kPurgeE1CActivatee = false`, aucun É4, branche `main` seule, aucun push,
aucune modification des 19 critères, des formules, des poids (Σ = 1,26), des
seuils, de la descente de gradient, du TOP3, de l'ELO, de la calibration, de la
normalisation, de la mémoire IA, de `_maxPronostics = 600`, de
`_maxPronosticsAge = 90`, ni du critère R.

**Fin XII.**

---

# XIII — VALIDATION TECHNIQUE D'É1-C ET JALON É1 (révision R8)

> ⚠️ **Ajout.** Aucune décision de I à XII n'est modifiée. Cette section inscrit
> le **statut définitif** et la **condition préalable d'activation**, qui ne
> figuraient jusqu'ici dans aucune table de statut.

## XIII.1 — Statut définitif

| Étape | Statut `[MESURÉ]` |
|---|---|
| **É1-A** — étude de conservation | **TERMINÉ** |
| **É1-B** — raccordement des résultats officiels | **TERMINÉ** |
| **É1-C** — implémentation et vérification technique | **TECHNIQUEMENT TERMINÉ ET VALIDÉ** |
| **Activation réelle de la purge** | **NON AUTORISÉE** — condition en XIII.2 |
| **É4** | **prochaine étape technique**, non engagée |

**Un statut « techniquement terminé » n'est pas un statut « activé ».** Le code
porte `kPurgeE1CActivatee = false`, et le restera jusqu'à décision écrite.

## XIII.2 — Condition préalable d'activation — **inscrite pour ne pas être oubliée**

> ⚠️ **Aucune clôture technique n'autorise l'activation.**

Deux vérifications, **dans cet ordre**, précèdent toute activation :

1. **Comportement représentatif sur l'appareil.** Un passage **réel** observé sur
   un appareil Android. Les mesures dont nous disposons proviennent d'un **bac à
   sable FFI**, pas d'Android : aucune performance Android n'est démontrée.
2. **Examen des résultats de simulation sur les données réelles.** Le volume réel
   de la table `pronostics` est **inconnu** (limite **R-1**). Aucune extrapolation
   depuis 600 / 3 000 / 10 000 lignes ne le remplace.

**Aucune suppression réelle** avant cette validation. Cette condition est
également inscrite dans `FEUILLE_DE_ROUTE_GENERALE.md` §27.2.

Politique métier **inchangée** :

- conservation **illimitée** des pronostics avec résultat officiel ;
- suppression après **90 jours** seulement si l'absence de résultat est établie
  **de manière fiable** ;
- **conservation en cas d'incertitude**.

## XIII.3 — Ce que XIII ne change pas

Aucune migration (schéma **v4**), aucune table `c56_*`, aucun index nouveau,
`kPurgeE1CActivatee = false`, aucun passage à **É4** avant validation, branche
`main` seule, aucune modification des 19 critères, des formules, des poids
(Σ = 1,26), des seuils, de la descente de gradient, du TOP3, de l'ELO, de la
calibration, de la normalisation, de la mémoire IA, de `_maxPronostics = 600`, de
`_maxPronosticsAge = 90`, ni du critère R.

**Toutes les études validées restent validées. Aucune n'est rouverte.**

**Fin XIII.**

---

# XIV — ÉTAT DE REPRISE APRÈS SAUVEGARDE (révision R9)

> ⚠️ **Ajout.** Aucune décision de I à XIII n'est modifiée. Cette section fixe
> **le statut du chantier 56** et **le point de reprise** pour toute session
> future, sans dépendre d'un historique de conversation.

## XIV.1 — Le chantier 56 **n'est pas terminé** — avancement 2 / 13

| Étape | Objet | Statut |
|---|---|---|
| **É0** | Vérifications techniques préalables | **TERMINÉE** |
| **É1-A** | Étude de la conservation | **TERMINÉE** |
| **É1-B** | Raccordement des résultats officiels | **TERMINÉE** |
| **É1-C** | Implémentation et validation technique de la purge SQLite | **TERMINÉE TECHNICALEMENT** — activation différée |

| # | Étape restante | Statut |
|---|---|---|
| 1 | **É4** — migration additive **v4 → v5** | **PROCHAIN** |
| 2 | **É2** — capture du pronostic initial | à faire |
| 3 | **É3** — lecture des informations externes | à faire |
| 4 | **É5** — moteur à paramètres figés | à faire |
| 5 | **É6** — mesures **M1 / M2 / M3** | à faire |
| 6 | **É7** — historisation et conservation | à faire |
| 7 | **É8** — deux pronostics et auras | à faire |
| 8 | **É9** — intégration transversale | à faire |
| 9 | **É10** — non-régression | à faire |
| 10 | **É11** — performances et stockage | à faire |
| 11 | **É12** — conditions du **Niveau 2** | à faire |

**Ne jamais présenter le chantier 56 comme terminé. Le deuxième pronostic
IA + PMU n'est pas opérationnel.**

## XIV.2 — Décisions à préserver

Formules retenues · **18 coefficients externes non démontrés** · **β = 1** ·
**λ = 0** au Niveau 1 · conditions du **Niveau 2** · paramètres **figés à t₀** ·
**verrouillage T−10** · **M1 / M2 / M3** · **auras jaune et orange** · fenêtres
explicatives · historiques · règles de conservation · intégration transversale ·
protection contre les **recalculs rétroactifs**.

**L'IA actuelle reste la seule qui apprend.** IA + PMU réutilise les mécanismes de
calcul, **ne participe jamais à l'apprentissage**.

## XIV.3 — É4 : ce qui est exigé avant de commencer

> ⚠️ **É4 ne démarre pas sans validation explicite de la sauvegarde et du ZIP.**

É4 est une **migration additive** v4 → v5. Elle est **interdite aujourd'hui** :
le schéma reste **v4**, aucune table `c56_*`, aucun index nouveau. Toute
proposition d'É4 devra démontrer :

1. le **caractère additif** (aucune colonne détruite, aucune donnée perdue) ;
2. la **réversibilité** ou, à défaut, l'absence de besoin de retour arrière ;
3. l'**absence d'impact** sur les 19 critères, les formules, les poids (Σ = 1,26),
   les seuils, la descente de gradient, le TOP3, l'ELO, la calibration, la
   normalisation, la mémoire IA, `_maxPronostics = 600`, `_maxPronosticsAge = 90` ;
4. la **non-régression** de la suite intégrale.

## XIV.4 — Réflexion sauvegardes JSON

Inscrite dans `FEUILLE_DE_ROUTE_GENERALE.md` **§24.11** au titre du **Bloc 3**.
Statut : **à étudier — aucune modification autorisée — décision conditionnée à
une plus-value mesurée**. Aucune modification du système de sauvegarde
n'est autorisée.

## XIV.5 — Ce que XIV ne change pas

Aucune migration, aucune table `c56_*`, aucun index, `kPurgeE1CActivatee = false`,
aucun É4 engagé, branche `main` seule, aucune étude validée rouverte.

**Fin XIV.**
