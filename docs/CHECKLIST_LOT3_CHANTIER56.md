# CHECKLIST LOT 3 — CHANTIER 56

**Référence de départ** : `dfffc707b00299863e5a2503443b565c0bef7b6a`
(branche `main`, tree `36e7d35a12809f36cbb2a59879869987e2eacf58`, 594 commits, 1438 fichiers suivis).

**Étiquetage employé dans ce document**

| Étiquette | Signification |
|---|---|
| `[MESURÉ]` | Valeur ou comportement lu dans le code ou obtenu par exécution, reproductible. |
| `[DÉRIVÉ]` | Conséquence logique d'une règle écrite, sans mesure directe. |
| `[DÉCLARÉ]` | Contrat écrit dans un document de référence, non re-mesuré ici. |
| `[HYPOTHÈSE]` | Non vérifié. Toute hypothèse levée est conservée avec sa mesure. |
| `[NON MESURABLE]` | Ne peut pas être établi avec les instruments disponibles. |

**Statuts** : `FAIT` · `PARTIEL` · `À FAIRE` · `BLOQUÉ` · `HORS PÉRIMÈTRE`

---

## 0. Protections absolues — vérifiées à chaque étape

| # | Protection | Statut | Preuve |
|---|---|---|---|
| 0.1 | Σ des poids bruts = 1,26 | `FAIT` | Aucun fichier `ia_*` touché au LOT 3 `[MESURÉ]` |
| 0.2 | β = 1 | `FAIT` | Aucun fichier `ia_*` touché `[MESURÉ]` |
| 0.3 | λ = 0 (`kLambdaT0`) | `FAIT` | `kLambdaT0 = 0.0` ; assertion CE4.a `[MESURÉ]` |
| 0.4 | 18 coefficients externes NON activés | `FAIT` | Aucun fichier concerné touché `[MESURÉ]` |
| 0.5 | Fenêtre R = 30 min | `FAIT` | Aucune constante de fenêtre modifiée `[MESURÉ]` |
| 0.6 | `_maxPronostics = 600` | `FAIT` | `IaMemoryService` non modifié ; CE4.b l'éprouve `[MESURÉ]` |
| 0.7 | `_maxPronosticsAge = 90` | `FAIT` | Dérivé via `kAgeMinimumJoursPurge` `[MESURÉ]` |
| 0.8 | `kPurgeE1CActivee = false` | `FAIT` | CE2.a l'éprouve directement `[MESURÉ]` |
| 0.9 | Aucune modification du schéma SQLite | `FAIT` | `schema_sqlite.dart` / `schema_v6_c56.dart` non modifiés `[MESURÉ]` |
| 0.10 | Aucune nouvelle purge automatique | `FAIT` | É7 QUALIFIE, n'exécute jamais ; CE2.c le mesure `[MESURÉ]` |
| 0.11 | LOT 1 et LOT 2 préservés | `FAIT` | Suite complète de non-régression (§4) |
| 0.12 | Aucun second système d'archivage | `FAIT` | É7 lit les 8 tables `c56_*`, n'en crée aucune `[MESURÉ]` |

---

## 1. §1 — Concordance GitHub

| # | Exigence | Statut | Preuve |
|---|---|---|---|
| 1.1 | HEAD = `dfffc707b00299863e5a2503443b565c0bef7b6a` | `FAIT` | `git rev-parse HEAD` `[MESURÉ]` |
| 1.2 | Tree = `36e7d35a12809f36cbb2a59879869987e2eacf58` | `FAIT` | `git rev-parse HEAD^{tree}` `[MESURÉ]` |
| 1.3 | 594 commits | `FAIT` | `git rev-list --count HEAD` `[MESURÉ]` |
| 1.4 | 1438 fichiers suivis | `FAIT` | `git ls-files \| wc -l` `[MESURÉ]` |
| 1.5 | Ahead 0 / Behind 0 | `FAIT` | `git rev-list --left-right --count origin/main...HEAD` = `0	0` `[MESURÉ]` |
| 1.6 | Branche `main` uniquement | `FAIT` | `git branch -a` : `main`, `remotes/origin/main` `[MESURÉ]` |
| 1.7 | Aucune archive ancienne utilisée | `FAIT` | Travail mené sur l'arbre Git, pas sur une archive `[MESURÉ]` |
| 1.8 | Aucune sauvegarde supprimée | `FAIT` | `/home/user/sauvegardes/` intact `[MESURÉ]` |
| 1.9 | Tests du LOT 2 non relancés pour la seule concordance | `FAIT` | Aucune exécution de convenance `[MESURÉ]` |

---

## 2. É7 — Historisation, archivage, conservation (§3 à §8)

### 2.1 Inventaire préalable des infrastructures réutilisables (§3)

| # | Exigence | Statut | Preuve |
|---|---|---|---|
| 2.1.1 | `IaArchiveService` identifié et NON dupliqué | `FAIT` | Lecture de `ia_archive_service.dart` ; aucun appel ajouté `[MESURÉ]` |
| 2.1.2 | Tables `c56_*` identifiées comme porteur de l'archive | `FAIT` | 8 tables, `schema_v6_c56.dart` `[MESURÉ]` |
| 2.1.3 | Persistance du LOT 2 identifiée (`PersistanceT0`, `PersistanceActualisationT0`) | `FAIT` | Lecture des deux services `[MESURÉ]` |
| 2.1.4 | Politique de conservation existante identifiée | `FAIT` | `kAgeMinimumJoursPurge` ⇒ `kMaxPronosticsAgeJours` = 90 `[MESURÉ]` |
| 2.1.5 | Aucune table `c56_*` dans le périmètre de purge | `FAIT` | `kTablesAPurgeExplicite = ['pronostics']` `[MESURÉ]`, éprouvé par CE2.d |

### 2.2 Capture T₀ existante — satisfait-elle déjà §5.6 ? (§5, interdiction de stockage redondant)

| # | Exigence | Statut | Preuve |
|---|---|---|---|
| 2.2.1 | La copie fidèle du pronostic IA initial est déjà persistée | `FAIT` | `c56_pronostic_initial` + 7 tables filles `[MESURÉ]` |
| 2.2.2 | Cette copie est en LECTURE SEULE depuis la mémoire IA | `FAIT` | `RaccordementCycleT0.capturerSiAbsent` lit `_pronostics`, n'y écrit pas `[DÉRIVÉ]` |
| 2.2.3 | Aucune table nouvelle n'est nécessaire | `FAIT` | §5.6 satisfait par les 8 tables existantes `[DÉRIVÉ]` |
| 2.2.4 | Aucune reconstruction rétroactive | `FAIT` | `EtatReferenceInitiale.manquante` publié, jamais fabriqué `[MESURÉ]` CE3.b |

### 2.3 Conservation des deux pronostics et des transitions (§4, §6)

| # | Exigence | Statut | Preuve |
|---|---|---|---|
| 2.3.1 | Historique résumé = UN SEUL objet portant les transitions | `FAIT` | `TransitionCheval` + extension `toJson()` → `hist-v1` `[MESURÉ]` |
| 2.3.2 | Les 11 informations de §5.3 sont portées ensemble | `FAIT` | `TransitionCheval` : identité course, identité cheval, T₀, instant de référence, rang A/B, score A/B, variation, cause, justification, contexte `[MESURÉ]` |
| 2.3.3 | Distinction des 6 (+1) situations | `FAIT` | `SituationComparaison` (6 valeurs) + `VerdictVerrouillage` (3 valeurs) `[MESURÉ]` |
| 2.3.4 | Aucune situation présentée comme une autre | `FAIT` | `_qualifierSituation` ordonne : annulée → sans PMU → actualisation non réalisée → avec/sans évolution `[MESURÉ]` |
| 2.3.5 | `mesure_m1_m2_m3.dart` raccordé aux indicateurs P réels | `À FAIRE` | **Obligation du LOT 3, reportée à É9 (§18)** |

### 2.4 Règles de conservation (§4)

| # | Exigence | Statut | Preuve |
|---|---|---|---|
| 2.4.1 | Pronostic final AVEC résultat officiel ⇒ conservation ILLIMITÉE | `FAIT` | Règle 1 de `qualifierConservation`, éprouvée CE2.b `[MESURÉ]` |
| 2.4.2 | Cette règle PRIME sur toute durée | `FAIT` | Ordre des règles ; CE2.b avec horloge à +10 ans `[MESURÉ]` |
| 2.4.3 | Pronostic final SANS résultat officiel ⇒ 90 jours | `FAIT` | Règle 3 ; CE2.c éprouve le dépassement `[MESURÉ]` |
| 2.4.4 | 90 jours DÉRIVÉS de la source unique, pas réécrits | `FAIT` | `kConservationPronosticSansResultatJours = kAgeMinimumJoursPurge` ; CE2.a l'assert `[MESURÉ]` |
| 2.4.5 | Référence initiale manquante/non intègre ⇒ CONSERVER | `FAIT` | Règle 2 ; CE3.b éprouve le refus `[MESURÉ]` |
| 2.4.6 | Âge non mesurable ⇒ CONSERVER (« le doute conserve ») | `FAIT` | Branche `ageJours == null` `[MESURÉ]` |
| 2.4.7 | Course annulée ⇒ CONSERVER | `FAIT` | Règle `courseAnnulee` `[MESURÉ]` |
| 2.4.8 | Chaque décision est NOMMÉE et vérifiable | `FAIT` | `DecisionElementaire` ; CE2.b vérifie la règle gagnante `[MESURÉ]` |
| 2.4.9 | Le service ne supprime jamais | `FAIT` | Aucun `DELETE` dans le fichier ; CE2.c mesure l'invariance du compte `[MESURÉ]` |

### 2.5 DÉFAUTS MESURÉS ET CORRIGÉS DANS CE LOT

Ces trois points sont des **écarts réels**, mesurés, entre le contrat écrit et le comportement
du code. Ils sont consignés ici parce qu'ils étaient **documentés faux** avant mesure.

| # | Défaut mesuré | Correction | Preuve de la correction |
|---|---|---|---|
| 2.5.1 | La jonction par `cle_course` était **impossible** : `cle_course` n'est pas `R{nR}C{nC}_{date}` mais un condensé `co_<16 hex>` ; **et** les deux producteurs l'appellent avec des arguments différents (hippodrome omis côté `c56_*`, fourni côté `pronostics`). Mesure : `co_fc46bf4d5fef661f` ≠ `co_aabb66e661f86294` pour la **même** course. | Jonction par les trois composantes via `identiteDepuisContenu` + `cleCourseIdentite`, patron **déjà employé en production** par `PurgePronosticsSqlite` | CE2.b vert ; assertion sur le préfixe `co_` réellement persisté |
| 2.5.2 | `InstantaneT0.integre()` ne voit **ni** les colonnes de la ligne **ni** les tables enfants : après `UPDATE c56_score_brut SET score_brut = 999.0`, il rendait `true` | `_qualifierReference` passe par `PersistanceT0.relire()`, qui exécute `_verifierCoherenceColonnes` — le contrôle de production qui cite **exactement** ce scénario | CE3.b vert, avec vérification que l'altération a bien pris effet |
| 2.5.3 | La clôture à `depart − 15 min` sort **avant** toute actualisation (`encoreOuvert` → `continue`) : aucune ligne `c56_actualisation` | Clôture à `depart − 10 min`, où l'**égalité est admise** par le contrat | CE1.b, CE3.a, CE4.a verts, avec assertion intermédiaire sur `c56_actualisation` |

**Règle de méthode retenue** : une valeur de production n'est jamais **supposée**. Les trois
défauts ci-dessus provenaient tous d'une valeur supposée au lieu d'être mesurée.

### 2.6 Les 4 contre-épreuves obligatoires (§8)

| # | Contre-épreuve | Test | Statut |
|---|---|---|---|
| CE1 | Écriture → archivage → relecture : contenu identique | `CE1.a`, `CE1.b` | `FAIT` `[MESURÉ]` |
| CE2 | Purge simulée : aucune perte des pronostics avec résultat officiel | `CE2.a` à `CE2.d` | `FAIT` `[MESURÉ]` |
| CE3 | Sauvegarde → restauration : restitution fidèle | `CE3.a`, `CE3.b` | `FAIT` `[MESURÉ]` |
| CE4 | Données d'apprentissage intactes après archivage | `CE4.a`, `CE4.b` | `FAIT` `[MESURÉ]` |

**Résultat mesuré** : `10` tests, `10` réussis, `0` échec, `0` skip.

### 2.7 Réutilisation des preuves du LOT 2 (interdiction de refaire une validation acquise)

| Preuve existante | Réutilisation |
|---|---|
| `l2_e2_persistance_t0_test.dart` (CE4, L2-2.17) | Ré-exercée en CE1 (relecture intégrale) |
| `l2_e5_arb55_restauration_test.dart` | Ré-exercée en CE3 (cycle fermeture/réouverture) |
| `l2_e5_arb54_conservation_evolution_test.dart` | Ré-exercée en CE2 et CE4 (immuabilité) |
| `l2_e2_transaction_tardive_test.dart` | Ré-exercée en CE3 (transaction) |

Aucun de ces fichiers n'a été modifié ni dupliqué.

---

## 3. É8 — Affichage deux pronostics + auras (§9 à §15) — `VALIDÉ EN LOCAL`

| # | Exigence | Statut |
|---|---|---|
| 3.1 | Deux lignes : IA initiale / IA + PMU | `FAIT` — `ProjectionPronosticsService` + `DoublePronosticView` ; ligne 1 `afficherAuras: false`, ligne 2 `true` |
| 3.2 | **ARBITRAGE : aura ROUGE remplace l'ORANGE** (graphique uniquement) | `FAIT` — **ARB-51** ; `Aura` n'a que 3 états, aucun orange (`CO1` testé) |
| 3.3 | Jaune = amélioration individuelle démontrée | `FAIT` — conjonction : différentiel non nul **et** rang qui bouge **et** même sens |
| 3.4 | Rouge = dégradation individuelle démontrée | `FAIT` — même conjonction, sens opposé |
| 3.5 | Aucune aura si causalité individuelle non démontrée | `FAIT` — 6 motifs de refus (`deplacementMecanique`, `scoreSansEffetSurRang`, `sensContradictoire`, `champModifie`, `partantAbsent`, `champModifie`) |
| 3.6 | Règles strictes d'attribution (§11) | `FAIT` — `_attribuer` en 5 étapes ; 21 contre-épreuves service |
| 3.7 | Fenêtre explicative au clic avec croix rouge (§13) | `FAIT` — croix `0xFFD32F2F` en haut à droite, défilement vertical, transitions successives |
| 3.8 | Respect absolu du verrouillage T−10 (§14) | `FAIT` — `ClotureTemporellePronostic` sort AVANT actualisation ; `VE1`/`VE2` |
| 3.9 | **Nom authentique du cheval** (raccordement nominatif) | `FAIT` — relu dans `observations` / `composition_course` via `CorpusPerformancesService` ; sinon « Nom indisponible » littéral |
| 3.10 | Conservation nominative **dès l'acquisition** | `FAIT` — `_chargerPartants` (point commun aux 2 parcours), **avant** filtrage `NON_PARTANT` |
| 3.11 | Écriture nominative **cumulative** (une réponse partielle ne perd rien) | `FAIT` — défaut mesuré (16 → 12 noms) corrigé par fusion ; `②` |
| 3.12 | Écriture nominative **déterministe** (ordre différent = même empreinte) | `FAIT` — défaut mesuré corrigé par tri canonique ; `③` |
| 3.13 | Le nom n'influence **aucun** calcul | `FAIT` — information de présentation, résolue APRÈS la projection |
| 3.14 | Raccordement **réel** à un écran | `FAIT` — `BlocDoublePronostic` monté dans `CourseDetailScreen._buildTabIA()` |

> **Note** : les vocabulaires nécessaires à É8 (`CauseTransition`, `variationIndividuelle`,
> `deplacementMecanique`, `scoreSansEffetSurRang`, `nonDeterminee`) sont **déjà livrés par É7**
> (§2.3.1). É8 devra les **consommer**, non les redéfinir.

### 3.bis — Réserves `É8-R1` / `É8-R2` / `É8-R3` : levées par la mesure

| Réserve | Ce qui était en cause | Défaut mesuré | Correction | Statut |
|---|---|---|---|---|
| **É8-R1** | Une écriture nominative non qualifiée pouvait écraser une identité authentique | `MESURE_R1 nom_attribue=CHEVAL_ETRANGER place_lue=9 verdict=ECRASE` → après correction `verdict=PRESERVE place_lue=1` `[MESURÉ]` | Qualification D-11 réutilisée (`fournisseur` > `composite` > `provisoire`) : `corpus_performances.dart` porte désormais `_EntreeNom{nom, idFournisseur}` ; `zone_turf_service.dart` transmet `idCheval` (déjà publié 471/471 partants, **dans la même réponse**) | **LEVÉE** |
| **É8-R2** | Aucune preuve de durabilité de la conservation nominative | Deux harnais étaient **faux** (voir 3.ter) | 6 contre-épreuves D1–D6, exécutées sur le **véritable** dépôt SQLite | **LEVÉE** |
| **É8-R3** | Sauvegarde complète non revérifiée après modification du code | — | Archive `LOT3_E8_R1R2_COMPLET_20261209_190552.tar.gz` : 81 488 087 o, SHA-256 `d1d83d03…b5244a`, 1 651 entrées, `gzip -t` OK, **restauration réelle** (1 567 fichiers, 598 commits, HEAD `abac01a`, 0 modification) `[MESURÉ]` | **LEVÉE** |

### 3.ter — Harnais d'É8 corrigés (défauts de MESURE, pas de production)

Ces trois défauts ne touchaient **aucun** code de production : ils rendaient les preuves invalides. Ils sont consignés parce qu'ils ont été mesurés, pas supposés.

| # | Défaut du harnais | Ce qu'il produisait | Correction |
|---|---|---|---|
| H1 | D1 **supprimait la base SQLite** pour « simuler » le reset | Une preuve qui ne correspondait à aucun parcours réel : `reinitialiserComplet()` n'efface que des clés `SharedPreferences` (`_toutesLesCles`, `backup_service.dart:840`, 11 groupes, **aucune table SQLite**) `[MESURÉ]` | D1 exerce le **véritable** `reinitialiserComplet()`, sans jamais supprimer la base |
| H2 | Le faux `PathProvider` ne fournissait pas `getApplicationSupportPath` | `[PontElo] ⚠️ ouverture impossible (UnimplementedError: getApplicationSupportPath() has not been implemented.) — repli sur SharedPreferences` : D2/D3/D5 « réussissaient » en mesurant **un autre stockage que SQLite** `[MESURÉ]` | `getApplicationSupportPath` ajouté ; **précondition `exigerDepotSqliteReel()`** (fichier de base sur disque + table `observations` interrogeable par SQL + identité d'instance du dépôt) |
| H3 | D4 assertait `ecrit == true` | Le contrat documenté (`corpus_performances.dart:376-382`) est que `false` = « aucune nouvelle information », et `true` = « écriture demandée et acceptée ». **Aucune des deux valeurs ne décrit l'état persisté** `[MESURÉ]` | Assertion retirée ; la mesure porte sur le **contenu lu par SQL direct** |
| H4 | D4 croyait observer un état « pendant le vol » | Un `Future` Dart **ne s'exécute pas en parallèle** : ne pas l'attendre ne fait que différer la même instruction. Ce n'était donc pas une interruption `[MESURÉ]` | Une **véritable** interruption avant validation est provoquée : écriture dans une unité de travail, ligne **mesurée visible dedans**, puis unité **abandonnée** |

> **Ce qui n'a pas été fait, et ne doit pas être présenté comme fait** : aucune correction de production n'a été appliquée au titre de `É8-R2`. Le mécanisme nominal (fusion + `UNIQUE(empreinte)` + `ConflictAlgorithm.ignore`) a résisté aux six contre-épreuves **sans** être modifié.

### 3.quater — Les six contre-épreuves de durabilité (résultats mesurés)

| # | Contre-épreuve | Ce qu'elle démontre | Résultat |
|---|---|---|---|
| **D1** | Compositions permanentes vs **véritable** `reinitialiserComplet()` | Les compositions survivent au reset (elles sont dans `observations`, `kTablesPermanentes`) ; le reset n'écrit ni ne supprime aucune ligne ; une acquisition ancienne non qualifiée ne dégrade pas une identité ; une acquisition qualifiée **contradictoire** ne substitue pas (Q6) ; une information **complémentaire** est conservée et qualifiée | `[MESURÉ]` vert |
| **D2** | Export production → perte totale → `restaurerDepuisContenu` | 16 noms + leurs qualifications survivent au cycle complet | `[MESURÉ]` vert |
| **D3** | Export d'un dépôt → restauration dans un **AUTRE** dépôt (autre appareil simulé) | Conservation effective hors du dépôt d'origine, qualifications comprises ; aucun contrôle manuel par appareil | `[MESURÉ]` vert |
| **D4** | **Interruption réelle avant validation** | ① état initial intègre (`PRAGMA integrity_check` = `ok`) ; ② écriture non attendue ⇒ jamais d'état partiel ; ③ **écriture mesurée visible dans l'unité de travail, puis unité abandonnée ⇒ AUCUNE trace, état antérieur conservé** ; ④ la même écriture **validée** est réellement conservée ; ⑤ reprise **idempotente** (aucun doublon) ; ⑥ composition finale complète ; ⑦ aucun contenu dupliqué (`COUNT(DISTINCT empreinte)` = `COUNT(*)`) ; ⑧ identités authentiques intactes | `[MESURÉ]` vert |
| **D5** | Écriture **obsolète** postérieure à une restauration | Ne détruit pas l'état restauré ; une écriture qualifiée d'un **autre** cheval ne substitue pas (D-11) | `[MESURÉ]` vert |
| **D6** | **Concurrence complémentaire répétée + atomicité** | 30 courses distinctes × 2 acquisitions simultanées complémentaires (numéros impairs qualifiés / pairs non qualifiés) : union **exacte** (comparaison map à map, pas seulement une taille), intégrité SQL et absence de doublon d'empreinte **à chaque itération**, qualification préservée ; puis **6 écrivains simultanés** sur des numéros disjoints, répétés sur **5 courses** : aucune perte, aucune ligne fragmentaire, `PRAGMA integrity_check` = `ok` | `[MESURÉ]` vert |

**Décompte de D6** `[MESURÉ]` : 30 itérations × 2 écrivains + 30 contrôles d'intégrité, puis 5 rotations × 6 écrivains simultanés, soit **35 situations concurrentes distinctes**, toutes sans perte. Aucune correction de production n'a été nécessaire : le défaut de perte **n'a pas été démontré**, et le §3 interdit de modifier le mécanisme sans défaut réel.

**Ce que D4 ne prouve PAS, et qu'il ne faut pas prétendre** `[NON MESURABLE]` : si le **processus** est tué pendant la transaction, la composition en cours n'est pas conservée. Aucune API ne peut promettre le contraire. C'est l'**idempotence** qui rattrape l'interruption à la prochaine acquisition, pas une boucle de reprise.

**Note d'exécution** `[MESURÉ]` : les six contre-épreuves s'exécutent sans **aucune** occurrence de « repli sur SharedPreferences » ni de « ouverture impossible », et produisent 10 ouvertures réelles du dépôt (`[PontElo] ✅ dépôt structuré ouvert : /tmp/l3_e8_durabilite_*/base/pronostic.db`).

---

## 4. É9 — Intégration complète (§16 à §20) — `EN COURS`

### 4.0 Les 13 consommateurs — recensement mesuré

`[MESURÉ]` `grep -rn "partantsParRangIA" lib/` → **90 occurrences**, réparties sur
**13 fichiers**. Le recensement de la consigne (95) datait d'avant É8 ; É8 a
retiré les occurrences qu'elle a remplacées par `BlocDoublePronostic`.

| # | Fichier | Occ. | Nature | Statut |
|---|---|---|---|---|
| 1 | `screens/home_screen.dart` | 12 | **affichage** (Conseil IA) | `RACCORDÉ` brique 2 |
| 2 | `screens/races_screen.dart` | 4 | **affichage** (carte course) | `RACCORDÉ` brique 2 |
| 3 | `screens/programme_screen.dart` | 5 | **affichage** (tuile programme) | `RACCORDÉ` brique 2 |
| 4 | `screens/best_bet_screen.dart` | 6 | **affichage** (Top Bet + ligne) | `RACCORDÉ` brique 2 |
| 5 | `screens/conseils_screen.dart` | 17 | **affichage** (Conseil card) | `RACCORDÉ` brique 2 |
| 6 | `screens/course_detail_screen.dart` | 11 | **affichage** (fiche course) | `RACCORDÉ` **dès É8** via `BlocDoublePronostic(nombreAffiche: 5)` |
| 7 | `widgets/bet_bottom_sheet.dart` | 11 | **affichage** + sélection | `RACCORDÉ` brique 2 (affichage seul) |
| 8 | `services/alert_service.dart` | 7 | service interne | `NON MODIFIÉ` — par conception |
| 9 | `services/recommandation_pari_service.dart` | 6 | service interne | `NON MODIFIÉ` — par conception |
| 10 | `services/ia_pronostic_engine.dart` | 6 | **PROTÉGÉ** (moteur IA) | `NON MODIFIÉ` — interdit |
| 11 | `services/widget_service.dart` | 2 | service interne | `NON MODIFIÉ` — par conception |
| 12 | `models/zt_models.dart` | 2 | modèle (getter) | `NON MODIFIÉ` — lecture seule |
| 13 | `utils/premium_utils.dart` | 1 | utilitaire | `NON MODIFIÉ` — par conception |

### 4.0.bis Pourquoi les 7 fichiers de service ne sont PAS modifiés

Ce ne sont pas des affichages : ils **exploitent la ligne 1** (trier, prendre le
top, calculer un score) pour les notifications, le texte de recommandation, le
widget Android et le getter du modèle. La ligne 1 est la **seule** source de
l'apprentissage historique : y réinjecter la ligne 2 est **interdit** par les
protections permanentes. Les raccorder ne consisterait donc pas à « afficher deux
lignes » mais à changer la sémantique de l'apprentissage — ce que la consigne
exclut explicitement.

### 4.1 Raccordements réalisés (brique 2)

| # | Écran | Règle de sélection conservée | Forme | Diff | Preuve |
|---|---|---|---|---|---|
| 1 | Accueil | TOP3 (règle de l'écran) | `LigneDoubleCompacte` | 41 / 0 | C1+C2, C2bis, C3–C8 (8 verts) |
| 2 | Courses | TOP3 | idem | 35 / 0 | idem |
| 3 | Programme | TOP3 | idem | 39 / 0 | idem |
| 4 | Best Bet | `nbNumerosPourTypePari` (5/4/3/2/1) | idem | 58 / 0 | B1, B1bis, B2 (3 verts) |
| 5 | Conseils | `nbSelectionAffiche` (5/4/3) | idem | 41 / 0 | B1bis (cas 5) + C2bis (mécanique) |
| 6 | Fiche course | TOP5 | `BlocDoublePronostic` | **0** (déjà fait en É8) | É8 `l3_e8_affichage_widget_test.dart` |
| 7 | Sheet de pari | 5/4/3 | `LigneDoubleCompacte` | 40 / 0 | affichage seul ; sélection ligne 1 préservée |

**Aucun plafond à trois chevaux n'est appliqué** : la règle de chaque écran est
passée telle quelle, et `Wrap` replie au lieu de retirer (§1 de la consigne).

### 4.2 Exigences

| # | Exigence | Statut |
|---|---|---|
| 4.1 | Intégration dans l'application | `FAIT` pour les 7 affichages |
| 4.2 | Source commune des données | `FAIT` — `SourceProjections` (brique 1) |
| 4.3 | **Raccordement de `mesure_m1_m2_m3.dart` aux indicateurs P réels** | `À FAIRE` — **obligation du LOT 3** |
| 4.4 | M1 = P(C) − P(B) ; M2 = P(S) − P(C) ; M3 = P(S) − P(B) ; M3 = M1 + M2 | `À FAIRE` |
| 4.5 | λ = 0 ⇒ S = C, M2 = 0, M3 = M1, M1 possiblement non nul | `À FAIRE` |
| 4.6 | Préservation du fonctionnement actuel | `FAIT` — 20/20 + 3/3 verts, analyse 100/0 |

---

## 5. État des preuves techniques

| # | Preuve | Valeur mesurée |
|---|---|---|
| 5.1 | `flutter analyze` global | `100 issues found` — identique à la référence LOT 2, **0 nouveau** `[MESURÉ]` |
| 5.2 | `flutter analyze` sur les 2 fichiers É7 | `No issues found!` `[MESURÉ]` |
| 5.3 | Tests ciblés É7 | `+10 : All tests passed!` `[MESURÉ]` |
| 5.4 | Suite complète de non-régression (clôture É8) | **`+5822 ~1 : All tests passed!`**, `EXIT=0` `[MESURÉ]` |
| 5.5 | Tests É8 service (auras) | **`+21 : All tests passed!`** `[MESURÉ]` |
| 5.6 | Tests É8 widgets | **`+14 : All tests passed!`** `[MESURÉ]` |
| 5.7 | Tests É8 conservation nominative | **`+16 : All tests passed!`** `[MESURÉ]` — 14 d'origine + ⑧quater + ⑧quinquies |
| 5.7bis | Tests É8 **qualification nominale** (`É8-R1`) | **`+9 : All tests passed!`** `[MESURÉ]` — Q1–Q7bis |
| 5.7ter | Tests É8 **durabilité nominale** (`É8-R2`) | **`+6 : All tests passed!`** `[MESURÉ]` — D1–D6, sur le **véritable** dépôt SQLite |
| 5.7quater | Tests É8 absence de dérive | **`+7 : All tests passed!`** `[MESURÉ]` |
| 5.8 | Restauration 13/11 (débit mesuré) | **8 289 ms** projet / **8 201 ms** É7 `95d9223` `[MESURÉ]` |
| 5.9 | Vérifications Android réelles | `AUCUNE` `[NON MESURABLE]` en sandbox — à faire sur appareil |

### 5.bis — Lecture du décompte de la suite complète

| Élément | Valeur | Interprétation |
|---|---|---|
| Référence (clôture É7) | `+5756 ~1` | Base de comparaison `[MESURÉ]` |
| É8 livré à la référence 5805 | `+49` | conservation 14 + affichage 14 + auras 21 `[MESURÉ]` |
| **Référence validée avant `É8-R1`/`É8-R2`** | **`+5805 ~1`** | Base de la consigne `[MESURÉ]` |
| `l3_e8_qualification_nominale_test.dart` | **+9** | Q1–Q7bis, **fichier neuf** `[MESURÉ]` |
| `l3_e8_durabilite_nominale_test.dart` | **+6** | D1–D6, **fichier neuf** `[MESURÉ]` |
| `l3_e8_conservation_nominative_test.dart` | **+2** | ⑧ réécrit + ⑧quater + ⑧quinquies (14 → 16) `[MESURÉ]` |
| **Résultat mesuré (clôture É8)** | **`+5822 ~1`** | `[MESURÉ]` |
| **Delta depuis 5805** | **+17** | = 9 + 6 + 2, **exactement** les tests ajoutés `[DÉRIVÉ puis MESURÉ]` |
| Échecs | `0` | Aucune régression `[MESURÉ]` |
| `~1` (skip) | `1` | Skip **historique** dans `a26_coexistence_bareme_test.dart` (A26-COEX-2.2) — **préservé, toujours un seul** `[MESURÉ]` |

> **Vérification du décompte** : `5805 + 9 + 6 + 2 = 5822`. Le résultat mesuré est **exactement** 5822.
> Aucun test historique supprimé, aucun skip ajouté, aucune assertion affaiblie : le delta est
> intégralement attribuable aux trois apports ci-dessus `[MESURÉ]`.

---

## 6. Réserves restantes — à ne pas perdre

| # | Réserve | Portée |
|---|---|---|
| R1 | Raccordement des **indicateurs P réels** de production à `mesure_m1_m2_m3.dart` | **Obligation du LOT 3**, É9 §18 |
| R2 | Aucune vérification sur **appareil Android réel** | É9 ou clôture de lot |
| R3 | `ConservationComparativeT0` **n'est raccordé à aucun écran** | É9 — É7 est un service de qualification ; É8 lit `c56_*` directement par `ProjectionPronosticsService` |
| R4 | ~~attribution d'aura à faire~~ | **LEVÉE** — É8, 21 contre-épreuves |
| R5 | ~~fenêtre explicative à faire~~ | **LEVÉE** — É8, 14 contre-épreuves |
| R7 | Nom **historique** d'une course jamais acquise avec composition | `NON MESURABLE` — affichage « Nom indisponible », aucune récupération rétroactive |
| R8 | Conservation nominative **avant** tout `_chargerPartants` (courses déjà en base) | `NON MESURABLE` — aucune reconstruction rétroactive, par décision |
| R6 | Aucun push GitHub n'a été effectué | §23 — commit local uniquement |
| É8-R1 | ~~écrasement d'identité authentique~~ | **LEVÉE** — défaut mesuré (`verdict=ECRASE`) puis corrigé (`verdict=PRESERVE`), 9 contre-épreuves |
| É8-R2 | ~~aucune preuve de durabilité~~ | **LEVÉE** — D1–D6 sur le véritable dépôt SQLite, 3 harnais faux corrigés et consignés |
| É8-R3 | ~~sauvegarde complète non revérifiée~~ | **LEVÉE** — archive 81 488 087 o, SHA-256 `d1d83d03…b5244a`, restauration réelle vérifiée |

---

## 7. Ce que ce LOT 3 n'a PAS fait, et qui ne doit pas être présenté comme fait

- ~~Aucune aura n'est affichée~~ : **É8 est réalisé et validé en local** (49 contre-épreuves).
- Aucune **vue** ne consomme `ConservationComparativeT0` : le service qualifie, il n'affiche pas.
- Les **statistiques comparatives** de §5.5 (taux de réussite, rang moyen, TOP3, TOP5, par type
  de pari, ajustements bénéfiques/défavorables/sans effet, amplitude) ne sont **ni calculées ni
  exposées** : seules les **situations** qui devront les distinguer sont qualifiées.
- Le **protocole apparié** de §5.7 n'est pas implémenté.
- Aucune **mesure de performance réelle** sur données de production : les tests utilisent des
  courses synthétiques et un dépôt SQLite temporaire.
