# CHANTIER 56 — É1-C : ARBITRAGE FINAL SUR PREUVES EXÉCUTÉES

**Date** : 4 décembre 2026
**Référence de départ** : commit `450041d`, branche `main`, 4 666 tests, 1 skip, 0 échec, 89 tests É1-C.
**Statut de ce document** : réponses aux trois points du mandat, sur **exécution** et non sur lecture de code.

---

## 0. Ce qui a changé depuis le rapport de clôture

Le rapport précédent affirmait :

> « R8 exige un statut que PERSONNE n'écrit. La seule branche de suppression est morte en production réelle. »

**Cette affirmation était fausse.** Elle reposait sur un `grep` qui établissait seulement qu'aucun **littéral** `COURSE_ANNULEE` n'apparaissait dans `lib/`. Un `grep` ne peut pas démontrer qu'une valeur **externe** est inarrivable. La contestation était fondée et le résultat est à l'opposé de ma conclusion : **R8 est atteignable et fonctionne.**

Deux nouveaux fichiers de test ont été écrits, exécutés et sont verts :

| Fichier | Tests | Objet |
|---|---|---|
| `test/data/connaissances/e1c_chaine_reelle_pmu_test.dart` | **8** | chaîne PMU → SQLite → purge, sur la fixture originale |
| `test/data/connaissances/e1c_curseur_progression_test.dart` | **8** | progression du curseur, 4 situations + capacité mesurée |

**16 nouveaux tests, tous verts.** Aucune ligne de production n'a été modifiée. `git status` ne montre que ces deux fichiers.

---

## 1. Synchronisation : quel dispositif a été retenu

### 1.1 Ce que j'ai cherché, et ce que j'ai trouvé

| Dispositif demandé | Existe ? | Preuve |
|---|---|---|
| Injection du dépôt | **Non** | `PontElo._depot` est privé (`:75`) ; `DepotSqlite` est une classe **concrète** (`depot_sqlite.dart:34`) qui `implements DepotConnaissances` — on ne peut pas la sous-classer pour espionner sans la modifier |
| Sonde de dépôt | **Non** | `grep "nbEcritures\|derniereEcriture\|compteurEcriture"` sur `depot_sqlite.dart` ⇒ **0 résultat** |
| Observation de fin de transaction | **Non** | aucune API de ce type exposée |
| Interception de `upsertCourse` dans le harnais | **Non** | aucune fabrique de dépôt n'est exposée à `ZoneTurfService` : il lit `PontElo.instance.depotPourSauvegarde` en dur (`:3877`) |
| `Completer` lié à la fin d'écriture | **Non** | le `Future` de `_persisterCourse` est consommé par `unawaited(...)` (`:721`) : il n'est **pas accessible** de l'extérieur |

**Conclusion `[MESURÉ]`** : aucun dispositif existant ne permet d'observer la fin de l'écriture. **Option A retenue**, conformément à votre instruction.

### 1.2 L'attente retenue — condition observable, jamais un délai fixe

L'attente ne dort pas un temps fixe : elle **interroge le lecteur de production** `chargerCoursesParDate` jusqu'à ce que la ligne attendue soit **réellement relisible**, avec timeout et échec obligatoire.

```dart
Future<Map<String, Object?>> attendreCourse({...}) async {
  final Stopwatch chrono = Stopwatch()..start();
  int iterations = 0;
  while (chrono.elapsed < timeout) {            // timeout = 30 s, explicite
    iterations++;
    final lignes = await depot.chargerCoursesParDate(kDateCourse);
    for (final l in lignes) {
      if (l['reunion'] == reunion && l['course'] == course) { ... return l; }
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('PERSISTANCE NON OBSERVÉE — ... ');      // ÉCHEC OBLIGATOIRE
}
```

Mesures relevées sur les 7 courses, à chaque exécution :

```
[ATTENTE] R4C1 observée après 1 itération(s), 7 ms
[ATTENTE] R4C2 observée après 1 itération(s), 4 ms
[ATTENTE] R4C3 observée après 1 itération(s), 3 ms
... (7/7)
[QUIESCENCE] stable (31/0) après 6 itération(s), 43 ms
```

Un second dispositif, `attendreQuiescence()`, exige que les compteurs (`compterCourses()`/`compterPronostics()`) restent **identiques sur 5 échantillons consécutifs** avant de fermer le dépôt : c'est la vérification d'absence de tâche résiduelle que vous demandez. Il échoue si la stabilité n'est pas atteinte.

### 1.3 Les conditions obligatoires, une par une

| Condition exigée | Satisfaite ? | Preuve |
|---|---|---|
| Base initialement dépourvue de la course | **Oui** | dossier temp créé par test ; `attendreCourse` **échoue** si la ligne est déjà là (elle ne peut pas l'être) |
| Véritable réponse PMU de la fixture | **Oui** | `File(kCheminFixture).readAsStringSync()`, octet pour octet. Aucune date, identité ni statut modifié |
| Véritable `ZoneTurfService.chargerProgramme` | **Oui** | `await ZoneTurfService.chargerProgramme(forceRefresh: true, date: ...)` |
| Véritable persistance SQLite | **Oui** | `depot.chargerCoursesParDate` relit ce que `upsertCourse` a écrit |
| Attente sur condition observable | **Oui** | cf. §1.2 |
| Identité exacte et statut persisté vérifiés | **Oui** | `expect(ligne['statut'], 'COURSE_ANNULEE')` et `expect(ligne['date_course'], '2026-11-18')` |
| Timeout explicite | **Oui** | 30 s |
| Échec obligatoire si non persisté | **Oui** | `fail(...)` |
| Mesure itérations + durée | **Oui** | imprimé à chaque attente |
| Attente de fin des écritures avant la purge | **Oui** | `attendreQuiescence()` |
| Aucune tâche résiduelle à la fermeture | **Oui** | `attendreQuiescence()` échoue sinon |
| **Pas d'appel manuel à `upsertCourse`** | **Oui** | la seule écriture de `courses` vient du producteur |
| Reproductibilité | **Oui** | `Y7` : 3 exécutions indépendantes, base neuve à chaque fois |

### 1.4 Ce qui est substitué, et ce qui ne l'est pas

**Substitué** : le réseau, par `http.runWithClient` + `MockClient` (dispositif déjà employé par 10 fichiers de test du dépôt).

**Non substitué** : le producteur, le dépôt, la purge, les lecteurs, les services S2 et L0.

**Une limite déclarée** : la fixture ne publie **aucun** participant pour ces courses (`participants: []` — mesuré). Le harnais répond donc `{"participants": []}` pour les endpoints secondaires. Ce n'est pas une invention : c'est **exactement** ce que la fixture déclare. Conséquence assumée : le test prouve la chaîne de persistance du **statut**, pas celle des partants.

---

## 2. POINT 1 — R8 EST-IL RÉELLEMENT ACCESSIBLE ?

### 2.1 Le corpus exact `[MESURÉ]`

`test/fixtures/recherche_pmu/multi/prog_18112026.json` :

```
9 réunions, 68 courses
Répartition des statuts : ARRIVEE_DEFINITIVE_COMPLETE 298, TERMINEE 40,
  FIN_COURSE 10, COURSE_ANNULEE 7, ANNULEE 1, PROGRAMMEE 1,
  ARRIVEE_PROVISOIRE_NON_VALIDEE 1
```

`[Y0-MESURE] COURSE_ANNULEE = [R4C1, R4C2, R4C3, R4C4, R4C5, R4C6, R4C7]`
`[Y0-MESURE] statut de la réunion 4 = ANNULEE`

**Deux valeurs distinctes** sont en jeu, et le test l'exige explicitement :
- statut de **réunion** : `ANNULEE`
- statut de **course** : `COURSE_ANNULEE`

La purge ne lit que le second. Les confondre serait un défaut ; le test vérifie qu'ils diffèrent.

Caractéristiques des 7 courses, **lues dans la fixture**, pas supposées :
- `participants: []`
- `nombreDeclaresPartants: 12` (ou 9, 10, 11 selon la course)
- `ordreArrivee` : **absent**
- `arriveeDefinitive` / `isArriveeDefinitive` : **absents**

### 2.2 Aucune condition en amont n'élimine une course annulée sans participant `[MESURÉ]`

C'était votre question explicite. Réponse : **aucune**.

`[Y1-MESURE] réunions produites (françaises) = [1, 2, 4, 6]`

Sur 9 réunions, 4 sont retenues. Les 5 autres sont écartées par `_estHippodromeFrancais` (`:2645`) : Happy Valley HK, Kempton Park GB, Solvalla, San Isidro ARG, Valparaiso CHILI. **C'est un comportement attendu et documenté, pas un contournement.** La réunion 4 — AMIENS, `ANNULEE` — est **française**, donc retenue.

Ensuite, la boucle des courses (`:509`–`:734`) n'a **aucun** `continue` conditionné par :
- `statut` (jamais testé) ;
- `participants` vide (jamais testé) ;
- `ordreArrivee` absent (seul l'enregistrement L0 est conditionné, pas la course).

`_persisterCourse` (`:3866`) → `upsertCourse` (`:3895`) est atteint **inconditionnellement** pour chaque course de la réunion retenue. Et `upsertCourse` écrit `statut` **sans garde `siConnu()`** (`depot_sqlite.dart:994`), contrairement aux autres champs : la valeur PMU brute est donc bien persistée.

Résultat mesuré : **31 courses persistées** (`[QUIESCENCE] stable (31/0)`), dont les 7 annulées :

```
[ATTENTE] R4C1 ... R4C7 → statut PERSISTÉ = COURSE_ANNULEE
                           date_course = 2026-11-18 (produite par le producteur)
```

### 2.3 Contrôle croisé : S4 est-elle vraiment absente, ou le harnais est-il aveugle ? `[MESURÉ]`

Sans ce contrôle, « S4 absente » serait ininterprétable : peut-être que la capture L0 ne fonctionne pas du tout dans ce harnais.

La **même** fixture contient des réunions `TERMINEE`. Elles **doivent** produire des archives.

```
[Y2-MESURE] statut annulée  = COURSE_ANNULEE ; L0(R4C1_18112026) = null
[Y2-MESURE] statut courue   = ARRIVEE_DEFINITIVE_COMPLETE ; L0(R1C1_18112026) = 18 groupe(s)

[ZoneTurf] 📥 capture L0 (18112026) : 24 arrivée(s) définitive(s) complète(s)
           — écrites=24, enAttente=0, mois=2026-11
```

**24 arrivées capturées, 18 groupes pour R1C1, 0 pour l'annulée.** La capture fonctionne. L'absence sur l'annulée est donc une absence **réelle**, pas un défaut d'instrumentation. `derniereErreur` est `null` : aucune erreur de chargement ne pèse sur le verdict.

### 2.4 La décision R8, exécutée `[MESURÉ]`

Pronostic portant l'identité **lue depuis la ligne persistée** (jamais reconstruite), remplissant les autres conditions : > 90 jours, aucun `resultat_officiel`, non archivé, S2 absente, S4 absente.

```
[Y3-MESURE] examines=1 admissibles=1 supprimes=1 conserves=0
            parMotif={preuveAbsencePubliee: 1}
            dependances={s2: sourcePrete, l0: sourcePrete}
```

`preuveAbsencePubliee` **est** le nom de code de R8. Le pronostic est réellement supprimé (`compterPronostics() == 0`), la table `courses` reste intacte, `versionSchema() == 4`.

**Conclusion du point 1 : R8 est ATTEIGNABLE en fonctionnement représentatif de la production. Ma conclusion antérieure était erronée et est retirée.**

### 2.5 Bornes temporelles, mesurées sur la date réelle `[MESURÉ]`

Fixture datée du **2026-11-18** (`heureDepart` → `1795018020000`). Système au **2026-12-04**. La date n'est **pas** modifiée : c'est `maintenant` qui est déplacé.

| `maintenant` | Âge | `examines` | `supprimes` | Motif |
|---|---|---|---|---|
| 2026-12-04T15:00Z | 16 j | **0** | 0 | *(hors fenêtre SQL)* |
| 2027-02-16T23:59:59Z | **90 j exactement** | **0** | 0 | *(hors fenêtre SQL)* |
| 2027-02-17T00:00:00Z | 91 j | **1** | **1** | `preuveAbsencePubliee` |

Deux mécanismes concordent à la borne, et c'est ce qui la rend sûre :
- `lireCandidatsPurge` exige `date_course < now − 90 j` (strictement) ;
- `_examiner` exige `age <= 90 ⇒ tropRecent`.

Aucune des deux ne peut être franchie par erreur. **Fuseaux** : la date de course est normalisée en `DateTime.utc(y, m, d)` (`_dateDepuisIso:925`), la borne est calculée en UTC (`:468`). Aucune conversion locale n'intervient dans la décision.

### 2.6 Information contradictoire et redémarrage `[MESURÉ]`

```
[Y5-MESURE] avant redémarrage : supprimes=0 mot={contradictionS3S2: 1}
[Y5-MESURE] après redémarrage : supprimes=0 mot={contradictionS3S2: 1}
[Y5-MESURE] après retrait de S2 : supprimes=1 mot={preuveAbsencePubliee: 1}
```

La contradiction est **nommée** (`contradictionS3S2`), pas fondue dans R1. Elle survit au redémarrage. Et la dernière ligne prouve que la protection venait bien de **la présence S2**, pas d'un autre facteur : retirer S2 rend R8 de nouveau accessible.

```
[Y6-MESURE] statut écrasé en ARRIVEE_DEFINITIVE_COMPLETE : supprimes=0 mot={courseCourue: 1}
```

Une nouvelle acquisition officielle qui requalifie la course **empêche** la suppression.

### 2.7 Reproductibilité `[MESURÉ]`

Trois exécutions indépendantes, base neuve à chaque fois :

```
[Y7-MESURE] essai 1 : [COURSE_ANNULEE ×7]
[Y7-MESURE] essai 2 : [COURSE_ANNULEE ×7]
[Y7-MESURE] essai 3 : [COURSE_ANNULEE ×7]
```

---

## 3. POINT 5 — DÉFAUT L0 : VOUS AVEZ RAISON, C'EST UN DÉFAUT

### 3.1 Ce que la purge consulte réellement

```
purge_pronostics_sqlite.dart:428   s2Douteuse = _s2.derniereErreur != null;
purge_pronostics_sqlite.dart:437   l0Douteuse = _l0.derniereErreur != null;
```

`derniereVerification` n'apparaît **nulle part** dans la purge (`grep` ⇒ 0 occurrence).

### 3.2 Pourquoi consulter `derniereVerification.parfaite` ne suffirait pas

Vous l'avez anticipé, et c'est exact. Le décodeur (`_decoderShard:1016-1030`) rejette **silencieusement** une entrée dans quatre cas :

```dart
if (courseKey is! String) continue;                    // :1020
if (v is! Map) continue;                               // :1022
final rangs = lireOrdreArrivee(v['rangs']);
if (rangs == null) continue;                           // :1025  ← le cas du test U2
if (moisDepuisCourseKey(courseKey) != mois) continue;   // :1028
```

**Aucun de ces `continue` ne renseigne `derniereErreur`.** Et comme le shard est décodable, `_chargerInterne` le compte dans `clesLues` :

```dart
final shard = _decoderShard(prefs.getString(cle), mois);
if (shard == null) { illisibles.add(cle); } else { _shards[mois] = shard; lues++; }
```

Donc `VerificationArrivees.parfaite` (`clesIllisibles.isEmpty`) vaut **`true`** alors qu'une entrée a été jetée. **Ce canal mentirait.**

**C'est un défaut, pas une limite documentaire. Je retire la qualification de « limite résiduelle ».**

### 3.3 Chaîne de la conséquence

1. **En mémoire** : `enregistrer` a accepté l'entrée ; `arrivee()` rend `[]` (liste vide, non `null`).
   → Dans `_examiner` : `l0 != null` mais `l0Confirmee == false` → **R3 protège**. Correct.
2. **Après rechargement** : l'entrée est jetée → `arrivee()` rend `null`.
   → `l0 == null` → R3 ne s'applique pas → **R8 supprime**. Incorrect.

Le pronostic passe de « protégé » à « supprimé » simplement en redémarrant l'application. C'est bien le scénario mesuré par votre test U2, et il est **atteignable par toute donnée L0 corrompue, importée ou restaurée**, pas seulement par un producteur.

### 3.4 Correction minimale proposée — périmètre exact

**Principe** : traiter la cause réelle, c'est-à-dire rendre le rejet **visible**. Ne pas se contenter d'exposer un booléen qui ne change pas.

**Fichier 1 — `lib/services/arrivee_officielle_service.dart`** *(fichier protégé : modification soumise à votre autorisation)*

| Élément | Modification |
|---|---|
| `class VerificationArrivees` (`:249`) | **+1 champ** `final int entreesRejetees;` (constructeur nommé requis, `default 0`) |
| `bool get parfaite` (`:269`) | devient `clesIllisibles.isEmpty && entreesRejetees == 0` |
| `_decoderShard` (`:1001`) | signature → `_decoderShard(String? b64, String mois, {required void Function(String motif) surRejet})`, **ou** retour d'un petit objet `(Map<String,EntreeArrivee>, int rejets)`. Appel de `surRejet('rangs invalides $courseKey')` sur les 4 `continue` |
| `_chargerInterne` (`:479`) | accumule les rejets, les passe à `VerificationArrivees` |

**Fichier 2 — `lib/data/connaissances/_services/purge_pronostics_sqlite.dart`**

```dart
// :437 — remplace
l0Douteuse = _l0.derniereErreur != null;
// par
l0Douteuse = _l0.derniereErreur != null ||
             (_l0.derniereVerification?.parfaite == false);
```

**Ce qui n'est PAS touché** :
- format L0 (`toJson`, `_toJsonShard`, versions) : **inchangé** ;
- règles d'admission des arrivées (`lireOrdreArrivee`, `depuisJsonCourse`, `estArriveeDefinitiveComplete`) : **inchangées** ;
- consommateurs existants de `VerificationArrivees` : **aucun** n'existe hors du service lui-même (`grep` : `derniereVerification` n'est lu nulle part dans `lib/` sauf `:450`/`:492` en écriture) → l'ajout d'un champ est **additif et sans effet de bord** ;
- aucun schéma, aucune migration, aucune table.

**Effet** : dès qu'une entrée L0 est rejetée au décodage, `parfaite == false` → `sourceDouteuse` → `arriveeL0Protectrice` n'est même pas atteint : la purge sort à `sourceL0Indisponible` et **conserve**. Le pronostic ne peut plus devenir supprimable en redémarrant.

**Coût** : 2 fichiers, ~25 lignes, aucune structure de données nouvelle.

---

## 4. POINT 6 — DÉFAUT DE PROGRESSION : MESURÉ, RÉEL, GRAVE

### 4.1 Ce qui va bien

`[Z1-MESURE] examines=401 supprimes=1 conserves=400 plafond=false budgetDepasse=false duree=82ms`

**À l'intérieur d'un passage, la pagination fonctionne** : 400 non-admissibles puis la cible → les 401 sont examinés, la cible est atteinte. Le curseur avance après chaque ligne **examinée**, pas après chaque ligne supprimée (`lireCandidatsPurge`, commentaire `:1480-1492`). Ce point est confirmé.

### 4.2 Capacité réelle au budget de production `[MESURÉ]`

Mesure sur 3 000 lignes **coûteuses** (chacune consulte S3 en SQL, S2 et L0 — c'est-à-dire un pronostic réel non admissible), budget de production de 1 500 ms :

```
[Z7-MESURE] budget=1500ms examines=87/3000 duree=1522ms
            budgetDepasse=true us/ligne=17494.3 mot={courseCourue: 87}
[Z7-CONCLUSION] fondAtteint=false capacite=87/passage passagesNecessaires=35
```

**87 lignes par passage**, soit **17,5 ms par ligne**. À comparer aux **8 ms par ligne** que produit une base parfaitement saine de 600 pronostics : le coût par ligne est **dominé par S3**, une requête SQL `date_course = ?` par pronostic.

### 4.3 Le défaut, démontré `[MESURÉ]`

```
[Z8-MESURE] passage 1  : examines=1 supprimes=0 budget=true cumul=1   cible=hors portée
[Z8-MESURE] passage 2  : examines=1 supprimes=0 budget=true cumul=2   cible=hors portée
[Z8-MESURE] passage 3  : examines=1 supprimes=0 budget=true cumul=3   cible=hors portée
[Z8-MESURE] passage 10 : examines=3 supprimes=0 budget=true cumul=20  cible=hors portée
[Z8-MESURE] passage 20 : examines=2 supprimes=0 budget=true cumul=37  cible=hors portée
[Z8-MESURE] passage 30 : examines=3 supprimes=0 budget=true cumul=64  cible=hors portée
[Z8-MESURE] passage 40 : examines=3 supprimes=0 budget=true cumul=88  cible=hors portée
[Z8-CONCLUSION] 40 passages, 88 examens cumulés (sur 3000 lignes + 1 cible),
                cible atteinte = false
```

**40 passages, 88 examens cumulés, sur 3 001 lignes. La cible n'est jamais atteinte.** Les passages 20, 30 et 40 examinent **2 à 3 lignes** : le budget est consommé par le coût d'ouverture, pas par le travail utile.

La cause est structurelle : `curseurDate` et `curseurEmpreinte` sont des **variables locales** (`:482-483`), écrites dans `kMetaRapport` (`:610`) mais **jamais relues**. `executerPassage` n'accepte aucun paramètre de reprise.

```
[Z3-MESURE] passage 1 : examines=0 budget=true curseur=null      ← interrompu
[Z3-MESURE] passage 2 : examines=401                          ← repart de zéro
[Z4-MESURE] avant redémarrage : examines=401
[Z4-MESURE] après redémarrage : examines=400 (les 400 bouchons RÉEXAMINÉS)
[Z4-MESURE] méta curseurDate présent = true                    ← il est écrit…
```

Le curseur **est écrit** dans la méta, il **n'est jamais relu**. C'est exactement le défaut que vous soupçonniez.

### 4.4 Les quatre progressions, distinguées

| Situation | Résultat `[MESURÉ]` |
|---|---|
| **À l'intérieur d'un passage** | ✅ **fonctionne** (Z1 : 401/401) |
| **Entre plusieurs passages** (fond atteint) | ✅ **fonctionne** — mais seulement si le fond est atteint en un passage (`curseurDate = null` ⇒ cycle complet) |
| **Entre plusieurs passages** (budget dépassé) | ❌ **ne progresse pas** — repart de zéro (Z8) |
| **Après interruption** | ❌ repart de zéro (Z3)` |
| **Après redémarrage** | ❌ repart de zéro (Z4) |
| **Respect du plafond de 100** | ✅ respecté (mesuré, et test X3 déjà vert) |
| **Respect des 24 h** | ✅ respecté (test X1 déjà vert) |
| **Simulation sans méta** | ✅ garanti (Z6 vert) |

### 4.5 Correction minimale proposée — périmètre exact

**Principe** : réutiliser les métadonnées existantes. `meta` existe déjà, `kMetaRapport` contient déjà `curseurDate`/`curseurEmpreinte`. **Aucune table, aucune migration.**

**Une seule constante à ajouter** :
```dart
const String kMetaCurseur = 'e1c_purge_curseur';   // ADDITIF
```

**Trois points de modification dans `purge_pronostics_sqlite.dart`** :

1. **Lecture, au début de `executerPassage`, en `ModePurge.execution` seulement**
```dart
String? curseurDate;
String? curseurEmpreinte;
if (mode == ModePurge.execution) {
  final repr = await _lireCurseurPersiste(d);   // sur kMetaCurseur
  if (repr != null) { curseurDate = repr.$1; curseurEmpreinte = repr.$2; }
}
```
Un curseur illisible ou absent ⇒ `null` ⇒ parcours depuis le début : **dégradation sûre**, jamais un blocage.

2. **Écriture, à la fin, en `ModePurge.execution` seulement**
```dart
if (fondAtteint) {
  await d.supprimerMeta(kMetaCurseur);          // cycle terminé : on repartira du début
} else {
  await d.ecrireMeta(kMetaCurseur, jsonEncode([curseurDate, curseurEmpreinte]));
}
```
La **remise à zéro au fond atteint** est ce qui garantit le *réexamen ultérieur des lignes précédemment conservées*. Sans elle, un curseur persistant gèlerait le parcours pour toujours.

3. **Simulation : rien.** Aucune lecture, aucune écriture. Garanti par la garde `mode == ModePurge.execution` (déjà testé en Z6).

**Les garanties exigées, une par une** :

| Garantie | Comment elle est obtenue |
|---|---|
| Reprise après interruption | curseur persisté en fin de passage partiel |
| Reprise après redémarrage | la méta vit en SQLite, survit au redémarrage |
| Pas de blocage sur les premières lignes | si le curseur devient invalide ⇒ `null` ⇒ depuis le début |
| Réexamen des conservées | remise à `null` quand `fondAtteint` |
| Nouvelles lignes importées | une ligne plus ancienne que le curseur est prise au cycle suivant (retour à `null` en fin de cycle) — test X5 déjà vert |
| Cohérence après restauration/réinitialisation | la méta est purgée si la base est remplacée ; un curseur orphelin ne bloque pas (comparaison `>` stricte sur `(date, empreinte)`) |
| Plafond de 100 | inchangé, vérifié avant la reprise |
| Fréquence 24 h | **inchangée** : le curseur ne modifie pas la garde d'intervalle |
| Cohérence avec les transactions validées | le curseur n'est écrit qu'**après** la boucle, donc après les suppressions effectives |
| Pas de mutation en simulation | garde `mode` |

**Ce qui n'est PAS touché** : `lireCandidatsPurge` (déjà correct), `kPlafondSuppressionsParPassage`, `kBudgetCibleMs`, `kIntervalleEntrePassages`, les règles R0–R10, `kPurgeE1CActivee`, le schéma.

**Effet mesurable attendu** : avec 87 lignes/passage, 3 001 lignes exigeraient **35 passages** au lieu d'un nombre infini. Sur une base de production plafonnée à `_maxPronostics = 600`, un cycle complet demanderait **≈ 7 passages** (600 / 87), soit, à un passage par 24 h, **une semaine** — et non plus jamais.

**Estimation `[DÉRIVÉ]` de la durée résiduelle, déclarée comme telle** : en supposant à la fois (a) un budget en mode `execution` au moins aussi favorable qu'en `simulation`, et (b) un coût par ligne égal à celui mesuré en Z7. Ces deux hypothèses sont **non vérifiées** et le chiffre qui en découle ne doit pas être lu comme une prévision.

---

## 5. Point 7 du mandat — la classification exigée

| Affirmation | Statut |
|---|---|
| Le producteur persiste les 7 courses annulées sans participant | **DÉMONTRÉ PAR TEST** (Y1) |
| Le statut `COURSE_ANNULEE` est transmis brut, sans normalisation | **DÉMONTRÉ PAR CODE** (`:732`) + test (Y1) |
| Aucun filtre en amont n'élimine une course annulée | **DÉMONTRÉ PAR TEST** (Y1 : 31 courses persistées) |
| S4 est réellement absente pour une annulée | **DÉMONTRÉ PAR TEST** (Y2, avec contrôle croisé) |
| R8 s'exécute et supprime réellement | **DÉMONTRÉ PAR TEST** (Y3 : `preuveAbsencePubliee`) |
| Les bornes 90 j sont sûres dans les deux sens | **DÉMONTRÉ PAR TEST** (Y4) |
| Une contradiction S2 empêche la suppression, y compris après redémarrage | **DÉMONTRÉ PAR TEST** (Y5) |
| Un statut requalifié empêche la suppression | **DÉMONTRÉ PAR TEST** (Y6) |
| Le résultat est reproductible | **DÉMONTRÉ PAR TEST** (Y7, 3 essais) |
| Le décodeur L0 rejette sans signaler | **DÉMONTRÉ PAR CODE** (`:1020/1022/1025/1028`) |
| `derniereVerification.parfaite` mentirait | **DÉMONTRÉ PAR CODE** (`clesLues` compte le shard rejeté) |
| Le curseur n'est jamais relu | **DÉMONTRÉ PAR TEST** (Z3, Z4) + code (`:482-483`) |
| La progression entre passages est nulle quand le budget coupe | **DÉMONTRÉ PAR TEST** (Z8 : 40 passages, 88 examens) |
| Le coût par ligne est dominé par S3 | **HYPOTHÈSE** : le coût total est mesuré à 17,5 ms/ligne (Z7) et le code exécute une requête SQL par ligne, mais la ventilation S2 / S3 / L0 n'a **pas** été isolée — non mesurée |
| Un cycle complet de 600 pronostics demanderait ≈ 7 passages | **DÉRIVÉ** de Z7, non mesuré après correction |
| La correction L0 supprime toute suppression injustifiée | **NON VÉRIFIÉ** — non implémentée |
| La correction du curseur garantit la progression | **NON VÉRIFIÉ** — non implémentée |
| Un producteur normal peut créer une entrée L0 vide | **NON DÉMONTRÉ** — et sans importance : la corruption/restauration suffit |

---

## 6. Corrections demandées — périmètre soumis à validation

Conformément au §5 de votre mandat (« présenter la correction minimale avant implémentation »), **rien n'a été implémenté**.

| # | Défaut | Fichiers | Volume | Format L0 | Schéma | Migration |
|---|---|---|---|---|---|---|
| **F-1** | Rejet L0 silencieux | `arrivee_officielle_service.dart` (protégé), `purge_pronostics_sqlite.dart` | ~25 lignes | **inchangé** | **inchangé** | **aucune** |
| **F-2** | Curseur jamais relu | `purge_pronostics_sqlite.dart`, +1 constante | ~30 lignes | n/a | **inchangé** | **aucune** |

**Aucune des deux ne touche** : les 19 critères, les formules, les poids (Σ = 1,26), les seuils, la descente de gradient, le TOP3 learning, l'ELO, la calibration, la normalisation, la mémoire IA, `_maxPronostics`, la purge SharedPreferences, les historiques, les règles PMU, les gains, les notifications, B1-T12, l'archive L0, `estExploitable`, les règles financières, `_maxPronosticsAge = 90`, le critère R et sa fenêtre de 30 min, `cascadeRecommandation`, la fiche initiale, la sauvegarde/archivage, le format L0 initial.

**`kPurgeE1CActivee` reste `false`.** Aucune suppression réelle en production.

---

## 7. État du dépôt

```
Branche          main (unique)
HEAD             450041d
origin/main...HEAD  0 6   (6 commits locaux, aucun push)
git status       ?? test/data/connaissances/e1c_chaine_reelle_pmu_test.dart
                 ?? test/data/connaissances/e1c_curseur_progression_test.dart
```

**Empreintes SHA-256 (12 premiers caractères) — aucun fichier protégé n'a bougé :**

| Fichier | SHA-256 |
|---|---|
| `ia_memory_service.dart` | `87b65f1dcb7d` |
| `arrivee_officielle_service.dart` | `e8858f901a49` |
| `resultat_officiel_repository.dart` | `0d96491a7cbb` |
| `schema_sqlite.dart` | `3e0857715a2d` |
| `chaine_financiere_officielle.dart` | `6235901d80d8` |
| `pont_elo.dart` | `534e5cbd4471` |
| `zone_turf_service.dart` | `9f9185420e79` |
| `alert_service.dart` | `34c493d2286b` |

Tests lancés : **8/8 verts** (`e1c_chaine_reelle_pmu_test.dart`), **8/8 verts** (`e1c_curseur_progression_test.dart`).
Les **89 tests É1-C** existants n'ont **pas** été relancés : aucune ligne de production n'a changé.
`flutter analyze` sur les deux nouveaux fichiers : **No issues found!**

---

## 8. Ce que j'attends de vous

1. **Validation de F-1** (rejet L0 visible) — périmètre au §3.4.
2. **Validation de F-2** (curseur persisté et relu) — périmètre au §4.5.

Après autorisation : implémentation, tests de non-régression, **relance de la suite intégrale** (4 666 + 16 = 4 682 attendus, 1 skip, 0 échec), puis clôture d'É1-C.

**Aucun push. Aucune migration. Aucune table `c56_*`. Aucun passage à É4.**

---

# IX — ADDENDUM DU 5 DÉCEMBRE 2026 : F-1 ET F-2 SONT RÉALISÉS, CE RAPPORT EST PÉRIMÉ SUR DEUX POINTS

> **Ce qui précède reste le compte rendu exact de la situation au 4 décembre 2026.**
> Cette partie **ajoute** l'état postérieur. Elle ne réécrit rien.

## IX.1 — Ce qui est périmé ici

| Réf. | Affirmation du 4 décembre | Statut au 5 décembre 2026 |
|---|---|---|
| §0 et §2 | R8 est atteignable, la branche vit | **CONFIRMÉ** — aucune rectification |
| §5, tableau des refus | « La correction L0 … **NON VÉRIFIÉ — non implémentée** » | **PÉRIMÉ** — commit `9a934b8` |
| §5 | « La correction du curseur garantit la progression — **NON VÉRIFIÉ — non implémentée** » | **PÉRIMÉ** — commit `6bfa568` |
| §6 | « **rien n'a été implémenté** » | **PÉRIMÉ** — les deux corrections sont livrées |
| §7 | `HEAD 450041d`, 16 tests non commités | **PÉRIMÉ** — `HEAD 4e8acca`, arbre propre |
| §8 | « j'attends votre validation de F-1 et F-2 » | **PÉRIMÉ** — validation reçue, travaux exécutés |

## IX.2 — Ce que le §6 annonçait, et ce qui a été livré

Le §6 chiffrait F-1 à « ~25 lignes » / F-2 à « ~30 lignes ». **Mesure réelle** sur
le diff `dfdd3e5..HEAD` :

| Correctif | Fichier | Volume réel `[MESURÉ]` |
|---|---|---|
| **F-1** | `arrivee_officielle_service.dart` | **+91 / −9** |
| **F-1 + F-2 + E** | `purge_pronostics_sqlite.dart` | inclus dans le même lot |
| **E** | `depot_sqlite.dart` | `lireMeta` : `_base` → `_executeur` |

L'écart entre l'estimation et le volume réel est **assumé** : l'estimation ne
comptait ni les accumulateurs `rejets`, ni la documentation des motifs, ni la
classe `RegistreFenetre`. **Le volume annoncé était sous-estimé**, et c'est
l'estimation qui était fausse, pas le travail.

## IX.3 — Le périmètre du §6 a-t-il été respecté ?

**Oui, `[MESURÉ]` par `git diff --name-status dfdd3e5 HEAD`** : sept entrées, dont

```
M  lib/data/connaissances/_adapters/depot_sqlite.dart
M  lib/data/connaissances/_services/purge_pronostics_sqlite.dart
M  lib/services/arrivee_officielle_service.dart
M  test/…/e1c_cloture_verifications_test.dart
M  test/…/e1c_curseur_progression_test.dart
A  test/…/e1c_f1_rejets_l0_test.dart
A  test/…/e1c_f2_fenetre_atomicite_test.dart
```

`depot_sqlite.dart` **n'était pas prévu au §6**. Il a été ajouté pour une raison
précise : sans le passage de `lireMeta` à `_executeur`, la relecture du quota
**dans** la transaction aurait interrogé la base hors de l'unité atomique. Ce
n'est pas une refactorisation : c'est la condition de l'atomicité demandée.
Les six autres fichiers protégés sont **identiques** (`git diff --stat` vide).

**Fin IX.**

---

# X — ADDENDUM DU 5 DÉCEMBRE 2026 : L-F2-a ET L-F2-b SONT CORRIGÉS

> **Ajout.** Les deux limites que ce rapport laissait ouvertes sont levées.

## X.1 — Ce qui est périmé dans IX

| Réf. IX | Affirmation | Statut |
|---|---|---|
| IX.1 (tableau) | F-1 et F-2 « livrés » | **CONFIRMÉ** |
| IX.2 | Estimation « ~25 / ~30 lignes » | **PÉRIMÉ** — voir X.3 |

## X.2 — Les deux défauts corrigés

| Défaut | Correction minimale | Preuve |
|---|---|---|
| **L-F2-a** — une disparition du registre rendait un quota de 100 | Méta `e1c_purge_derniere_suppression`, écrite **dans la transaction** de la suppression. `RegistreFenetre.confronter` : registre vide + marqueur < 24 h = disparition démontrable = conservation | `[D6-MESURE] quota=0` · `[D6b-MESURE] quota=100` (expiration légitime) |
| **L-F2-b** — un recul d'horloge de 2 h rendait 100 suppressions | Borne haute de la fenêtre **supprimée** : `]maintenant − 24 h, +∞[`. Les horodatages futurs sont **comptés** | `[B4-MESURE] dansFenetre=100` (était `0`) |

## X.3 — Volume réel de cette révision

`[MESURÉ]` sur le diff `c7a84d4` :

| Élément | Volume |
|---|---|
| `purge_pronostics_sqlite.dart` | 1 méta + 2 méthodes + 1 fonction `confronter` |
| `e1c_f2_fenetre_atomicite_test.dart` | 37 → **42** tests (+5) |
| Tables nouvelles | **0** |
| Migrations | **0** (schéma v4) |
| Dépendances ajoutées | **0** |

## X.4 — Ce que l'arbitrage demandait, et ce qui a été respecté

| Exigence du mandat §1 et §2 | Respectée ? |
|---|---|
| Première initialisation légitime fonctionnelle | **oui** — `D1`, `D6b` |
| Disparition détectable ⇒ pas de quota restitué | **oui** — `D6` |
| Incohérence entre métadonnées ⇒ conservation | **oui** — `D6c` |
| Corruption détectable ⇒ conservation | **oui** — `D3`, `D4`, `D5` |
| Réinitialisation du curseur ⇒ pas de quota | **oui** — `F1` |
| Restauration traitée de manière cohérente | **oui** — `C4`, `D6b` |
| Simulation ne modifie aucun état | **oui** — `F2`, `E3` |
| Preuves persistées cohérentes avec les transactions | **oui** — marqueur écrit dans la transaction |
| Ne pas prétendre détecter une disparition simultanée | **oui** — `D6d` consigne la limite |
| Aucune table, aucune migration | **oui** |
| D6 modifié pour démontrer la correction | **oui** — non contourné |
| Aucun quota rendu après recul d'horloge | **oui** — `B4` |
| Conservation des horodatages, aucune perte d'historique | **oui** — `B4`, `B3` |
| Reprise cohérente quand l'heure redevient valide | **oui** — `B4`, `B4b` |
| Frontière normale des 24 h respectée | **oui** — `B2` |
| Aucun blocage injustifié en fonctionnement normal | **oui** — `D6b`, `B5` |
| Avance anormale examinée sans prétendre à une durée physique | **oui** — `B4c`, `[HYPOTHÈSE]` déclarée |
| Aucune dépendance externe, horloge contrôlée | **oui** — `maintenant:` |

## X.5 — Concurrence : aucune garantie dégradée

Les deux correctifs ne touchent ni la lecture transactionnelle du quota, ni la
vérification avant suppression, ni la comptabilisation atomique, ni le rollback,
ni le plafond cumulé, ni la garde anti-déclenchement. **42/42 tests F-2 verts**,
groupes `C` (atomicité) et `E` (concurrence) inclus.

La limite **multi-processus** reste déclarée, sans refactorisation d'architecture.

## X.6 — Rectification des performances

Le coût d'exécution n'est **pas** indépendant du volume du stockage de manière
générale. Le plafond de 100 borne les **suppressions**, pas les **examens**.
Dans les scénarios mesurés, la boucle s'arrête au plafond avant d'avoir parcouru
tout le stock — c'est ce qui borne le coût, pas une propriété générale. Les six
grandeurs (stock, examinés, admissibles, supprimés, budget, passages) sont
tabulées dans `RAPPORT_CLOTURE_E1C_CHANTIER56.md` §K.

**Fin X.**
