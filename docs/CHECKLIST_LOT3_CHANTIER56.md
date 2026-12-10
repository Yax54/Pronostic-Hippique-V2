# CHECKLIST LOT 3 — CHANTIER 56

**Référence de départ** : `dfffc707b00299863e5a2503443b565c0bef7b6a`
(branche `main`, tree `36e7d35a12809f36cbb2a59879869987e2eacf58`, 594 commits, 1438 fichiers suivis).

> ## ÉTAT : **LOT 3 CLOS EN LOCAL** — `VALIDÉ PAR LA SUITE COMPLÈTE`
>
> - Suite complète : **`+5910 ~1 : All tests passed!`**, `EXIT=0`, **1088 s** `[MESURÉ]`
> - `flutter analyze` : **100** (identique, 0 nouvelle) · `flutter analyze lib/` : **No issues found!**
> - Journal : `/home/user/journaux/LOT3_SUITE_COMPLETE_20261210_063652.log`
> - **Aucun push GitHub** · **branche `main` unique** · **arbre propre**
> - **LOT 4 NON ENGAGÉ**
> - **Vérifications Android réelles : NON FAITES** — voir §9, à ne pas masquer.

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

**Statut global de ces protections : `INTACTES`** `[MESURÉ]` — re-vérifiées par
lecture directe de la source à la clôture du LOT 3, et non par simple
« fichier non modifié ».

| # | Protection | Statut | Preuve (lecture source, clôture LOT 3) |
|---|---|---|---|
| 0.1 | Σ des poids bruts = 1,26 | `FAIT` | `ia_memory_models.dart:615` — « total brut RÉEL = 1,26 » ; somme des littéraux du constructeur `[MESURÉ]`. **Aucun fichier `ia_*` modifié au LOT 3.** |
| 0.2 | β = 1 | `FAIT` | `ia_pronostic_engine.dart:762` — « β = 1 définitif → aucun amortissement n'est appliqué » `[MESURÉ]` |
| 0.3 | λ = 0 (`kLambdaT0`) | `FAIT` | `ia_pronostic_engine.dart:73` — `const double kLambdaT0 = 0.0;` `[MESURÉ]` |
| 0.4 | 18 coefficients externes **NON activés** | `FAIT` | `ia_pronostic_engine.dart:71` + `:79` ; `kEnergieT0NonCalculee = 0.0` **déclare l'absence de calcul** `[MESURÉ]` |
| 0.5 | Fenêtre R = 30 min | `FAIT` | `home_screen.dart:137` — `Duration(minutes: 30)` ; aucune constante de fenêtre modifiée `[MESURÉ]` |
| 0.6 | `_maxPronostics = 600` | `FAIT` | `ia_memory_service.dart:181` — `static const _maxPronostics = 600;` `[MESURÉ]` |
| 0.7 | `_maxPronosticsAge = 90` | `FAIT` | `ia_memory_service.dart:183` — `static const _maxPronosticsAge = 90;` `[MESURÉ]` |
| 0.8 | `kPurgeE1CActivee = false` | `FAIT` | `purge_pronostics_sqlite.dart:63` — `const bool kPurgeE1CActivee = false;` `[MESURÉ]` |
| 0.9 | Aucune modification du schéma SQLite | `FAIT` | `schema_v5_c56.dart` / `schema_v6_c56.dart` : **aucun commit du LOT 3 ne les touche** `[MESURÉ]` |
| 0.10 | Aucune nouvelle purge automatique | `FAIT` | `kPurgeE1CActivee = false` + É7 **QUALIFIE** sans exécuter `[MESURÉ]` |
| 0.11 | LOT 1 et LOT 2 préservés | `FAIT` | **`+5910 ~1`, 0 échec** — aucun test historique supprimé ni affaibli `[MESURÉ]` |
| 0.12 | Aucun second système d'archivage | `FAIT` | É7 lit les 8 tables `c56_*`, n'en crée aucune ; É9 **lit** `c56_*` et n'écrit rien `[MESURÉ]` |
| 0.13 | 19 critères, formules, poids, descente de gradient, seuils IA, TOP3 learning, ELO, calibration, normalisation | `FAIT` | **Aucun fichier du moteur IA ni de la mémoire IA modifié** au LOT 3 ; `flutter analyze lib/` = `No issues found!` `[MESURÉ]` |
| 0.14 | Une **seule** APK pour tous les smartphones et tablettes compatibles | `FAIT` (par construction) | Aucune `abiFilters`, aucun `splits` ajouté ; **build APK non réalisé dans ce sandbox** — voir §9.10 `[NON MESURÉ]` |
| 0.15 | Aucun apprentissage nouveau, aucun stockage parallèle | `FAIT` | É9 n'écrit rien : `P6` le vérifie sur les imports réels `[MESURÉ]` |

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
| 2.3.5 | `mesure_m1_m2_m3.dart` raccordé aux indicateurs P réels | `FAIT` — **LEVÉE en É9 brique 4** | `statistiques_comparatives.dart:891` `mesurerPourCourse` **et consommation réelle** par le panneau `statistiques_comparatives_panel.dart:363` `[MESURÉ]`. Était `À FAIRE` à la rédaction d'É7 ; ne pas relire cette ligne comme une réserve ouverte. |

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

## 4. É9 — Intégration complète (§16 à §20) — `RÉALISÉ EN LOCAL · VALIDÉ PAR LA SUITE COMPLÈTE`

> **État au commit de clôture** : les **quatre briques** d'É9 sont réalisées et
> éprouvées. La suite complète de non-régression est **verte** :
> `+5910 ~1 : All tests passed!`, `EXIT=0`, **1088 s** `[MESURÉ]`. Les
> vérifications **sur appareil Android réel** restent **NON FAITES** (§5.9) et ne
> doivent pas être présentées comme faites.

### 4.0 Les 13 consommateurs — recensement mesuré

`[MESURÉ]` `grep -rn "partantsParRangIA" lib/` → **90 occurrences**, réparties sur
**13 fichiers** (re-mesuré à la clôture : identique). Le recensement de la
consigne (95) datait d'avant É8 ; É8 a retiré les occurrences qu'elle a
remplacées par `BlocDoublePronostic`.

| # | Fichier | Occ. | Nature | Statut | Preuve de raccordement |
|---|---|---|---|---|---|
| 1 | `screens/home_screen.dart` | 12 | **affichage** (Conseil IA) | `RACCORDÉ` brique 2 | `l3_e9_brique2_accueil_test.dart` — 8 verts |
| 2 | `screens/races_screen.dart` | 4 | **affichage** (carte course) | `RACCORDÉ` brique 2 | `l3_e9_brique2_accueil_test.dart` (C-series) |
| 3 | `screens/programme_screen.dart` | 5 | **affichage** (tuile programme) | `RACCORDÉ` brique 2 | idem |
| 4 | `screens/best_bet_screen.dart` | 6 | **affichage** (Top Bet + ligne) | `RACCORDÉ` brique 2 | `l3_e9_brique2_best_bet_test.dart` — 3 verts (B1/B1bis/B2) |
| 5 | `screens/conseils_screen.dart` | 17 | **affichage** (Conseil card) | `RACCORDÉ` brique 2 | `l3_e9_brique2_accueil_test.dart` (règle 5/4/3) |
| 6 | `screens/course_detail_screen.dart` | 11 | **affichage** (fiche course) | `RACCORDÉ` **dès É8** via `BlocDoublePronostic(nombreAffiche: 5)` | `l3_e8_affichage_widget_test.dart` — 14 verts |
| 7 | `widgets/bet_bottom_sheet.dart` | 11 | **affichage** + sélection | `RACCORDÉ` brique 2 (affichage seul) | `l3_e9_brique2_best_bet_test.dart` ; sélection ligne 1 préservée |
| 8 | `services/alert_service.dart` | 7 | service interne | `NON MODIFIÉ` — par conception | §4.0.bis |
| 9 | `services/recommandation_pari_service.dart` | 6 | service interne | `NON MODIFIÉ` — par conception | §4.0.bis |
| 10 | `services/ia_pronostic_engine.dart` | 6 | **PROTÉGÉ** (moteur IA) | `NON MODIFIÉ` — interdit | §4.0.bis |
| 11 | `services/widget_service.dart` | 2 | service interne | `NON MODIFIÉ` — par conception | §4.0.bis — **les affichages qu'il alimente sont couverts par 1/2/3/4/5/7** |
| 12 | `models/zt_models.dart` | 2 | modèle (getter) | `NON MODIFIÉ` — lecture seule | §4.0.bis |
| 13 | `utils/premium_utils.dart` | 1 | utilitaire | `NON MODIFIÉ` — par conception | §4.0.bis |

**Précision sur `widget_service.dart`** `[MESURÉ]` : ses deux lectures
(`:87` `course.partantsParRangIA`, `:230` `topCourseIA.course.partantsParRangIA`)
**alimentent le widget Android** — un affichage hors application. Ce fichier est
volontairement **non modifié** : il construit un texte de notification à partir
de la **ligne 1**, seule source de l'apprentissage historique. Le raccorder
reviendrait à changer la sémantique de l'apprentissage, ce que la consigne
exclut. Les **affichages dans l'application** qui consomment le même service
sont, eux, raccordés (lignes 1 à 7 du tableau).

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

### 4.2 BRIQUE 1 — Source commune des projections

`lib/services/…` → `SourceProjections` : cache par identité + capacité réelle,
verrou **T−10 relu dans les trois retours anticipés**. Commit `43e78c7`.

| # | Exigence | Statut | Preuve |
|---|---|---|---|
| 4.2.1 | Source commune unique des deux lignes | `FAIT` | `l3_e9_brique1_source_projections_test.dart` — **12 verts** |
| 4.2.2 | Cache par clé d'identité (pas deux lectures) | `FAIT` | S1–S3 `[MESURÉ]` |
| 4.2.3 | Capacité réelle distinguée de « zéro cheval » | `FAIT` | S4 / S7 `[MESURÉ]` |
| 4.2.4 | Verrou T−10 respecté **y compris** en retour anticipé | `FAIT` | S5 / S6 `[MESURÉ]` |
| 4.2.5 | Dépôt fermé ⇒ `depotIndisponible`, aucune projection | `FAIT` | **S7** `[MESURÉ]` |

### 4.3 BRIQUE 2 — Affichage des deux pronostics dans les 7 écrans

| # | Exigence | Statut | Preuve |
|---|---|---|---|
| 4.3.1 | Intégration dans l'application | `FAIT` | §4.1 — 7 affichages, **11 verts** (`brique2_accueil` 8 + `brique2_best_bet` 3) |
| 4.3.2 | Source commune des données | `FAIT` | brique 1 |
| 4.3.3 | Règle de sélection de chaque écran conservée | `FAIT` | §4.1, colonne « règle » `[MESURÉ]` |
| 4.3.4 | Aucun plafond à 3 chevaux (repli sans retrait) | `FAIT` | `Wrap` ; B1 (5 chevaux) `[MESURÉ]` |
| 4.3.5 | Sélection et apprentissage restent sur la ligne 1 | `FAIT` | `bet_bottom_sheet` : affichage seul `[MESURÉ]` ; §0.11 |

### 4.4 BRIQUE 3 — Consultation des archives SANS aura

**Défaut §1.2 corrigé** (commit `5d780c1`) : la consultation des archives sortait
du branchement sur l'aura ; elle est désormais accessible **sans aucune aura**.
Raccordement de `ConservationComparativeT0` (commit `073b6fb`) — **aucun
consommateur applicatif jusqu'alors**, lecture seule, aucune purge, aucune écriture.

| # | Exigence | Statut | Preuve |
|---|---|---|---|
| 4.4.1 | `ConservationComparativeT0` réellement raccordé | `FAIT` | `073b6fb` |
| 4.4.2 | Les **deux pronostics historiques** sont consultables | `FAIT` | `l3_e9_brique3_consultation_sans_aura_test.dart` — **3 verts** |
| 4.4.3 | Consultation **indépendante de l'aura** | `FAIT` | **H1** `[MESURÉ]` |
| 4.4.4 | Section rendue **une seule fois** (pas de duplication) | `FAIT` | **H2** `[MESURÉ]` |
| 4.4.5 | Sans clé d'identité, section **absente** (jamais vide) | `FAIT` | **H3** `[MESURÉ]` |
| 4.4.6 | Lecture seule — aucune écriture, aucune purge | `FAIT` | É7 §2.4 + relecture source `[MESURÉ]` |

### 4.5 BRIQUE 4 — Statistiques comparatives

Cinq fichiers de contre-épreuves, **60 tests** `[MESURÉ]` :

| Fichier | Tests | Objet |
|---|---|---|
| `l3_e9_brique4_premier_indicateur_test.dart` | 4 | premier indicateur P réel ; C=S sous λ=0 |
| `l3_e9_brique4_indicateurs_test.dart` | 9 | TOP N et rang moyen |
| `l3_e9_brique4_mouvements_test.dart` | 9 | amplitude, entrées/sorties, ordre vs champ |
| `l3_e9_brique4_profondeurs_test.dart` | 5 | performances par profondeur 1→5 |
| `l3_e9_brique4_references_test.dart` | 14 | quatre références temporelles, SQLite réel |
| `l3_e9_brique4_roi_test.dart` | 15 | simulation, ROI, **projection locale (R8)** |
| `l3_e9_brique4_panneau_test.dart` | 6 | panneau monté, historique préservé |
| **Total** | **62** | 4+9+9+5+14+15+6 |

| # | Exigence | Statut | Preuve |
|---|---|---|---|
| 4.5.1 | `mesure_m1_m2_m3.dart` **effectivement raccordé** | `FAIT` | `statistiques_comparatives.dart:891` `mesurerPourCourse` ; **consommé** par le panneau `:363` `[MESURÉ]` |
| 4.5.2 | M1 = P(C) − P(B) ; M2 = P(S) − P(C) ; M3 = P(S) − P(B) ; M3 = M1 + M2 | `FAIT` | brique4_premier_indicateur + `MesureM1M2M3` (pure) `[MESURÉ]` |
| 4.5.3 | λ = 0 ⇒ S = C, **M2 = 0 DÉDUIT** (jamais mesuré), M3 = M1 | `FAIT` | `kToleranceIdentite = 1e-12` ; en-tête du service `[MESURÉ]`/`[DÉRIVÉ]` |
| 4.5.4 | **Quatre références temporelles** | `FAIT` | `lireQuatreReferences` ; `pmuT0` exige `acquis_le ≤ instant_t0`, `pmuT10` exige `disponible_avant_t10 = 1` ; **aucune substitution** `[MESURÉ]` |
| 4.5.5 | Cohortes **réellement appariées** | `FAIT` | `mesurerPourCourse` exige les **deux** états ; sinon `null` `[MESURÉ]` |
| 4.5.6 | **Neuf situations contractuelles**, réparties sur 3 sources | `FAIT` | §4.5.bis ci-dessous `[MESURÉ]` |
| 4.5.7 | **Rang moyen** | `FAIT` | `indicateurRangMoyen(arrivee, 3, nonClasse: 99)` ; non classé **jamais 0** `[MESURÉ]` |
| 4.5.8 | **ROI sur rapports PMU authentiques** | `FAIT` | `EntreeResultatOfficiel.rapports` persistés ; `simulerPari` réutilise le **moteur unique** `resoudreGainTicketDepuisDonnees` ; **R2** prouve l'identité du montant avec le moteur appelé à nu `[MESURÉ]` |
| 4.5.9 | **Respect du verrouillage T−10** | `FAIT` | `pmuT10` filtré sur `disponible_avant_t10 = 1` ; Q-series `[MESURÉ]` |
| 4.5.10 | **Aucune influence sur l'apprentissage** | `FAIT` | `P6` (imports réels) ; le fichier n'écrit rien `[MESURÉ]` |
| 4.5.11 | Premier consommateur applicatif **réel** | `FAIT` | `StatistiquesComparativesPanel` monté dans `IaTabStats` — `P1` `[MESURÉ]` |
| 4.5.12 | Statistiques **historiques préservées** | `FAIT` | `P4` : les 4 sections d'origine restent appelées `[MESURÉ]` |
| 4.5.13 | Simulation **jamais présentée comme un gain encaissé** | `FAIT` | `P5` + bandeau « ⚠️ SIMULATION, pas un gain encaissé » `[MESURÉ]` |

#### 4.5.bis — Les neuf situations contractuelles et leurs trois sources

| # | Situation contractuelle | Source réelle | Nature |
|---|---|---|---|
| 1 | analyse **avec** évolution | `SituationComparaison.analyseAvecEvolution` | mesurable |
| 2 | analyse **sans** évolution | `SituationComparaison.analyseSansEvolution` | mesurable |
| 3 | **aucune** donnée PMU | `SituationComparaison.sansDonneesPmu` | mesurable |
| 4 | actualisation **non réalisée** | `SituationComparaison.actualisationNonRealisee` | mesurable |
| 5 | verrouillage **normal** | `SituationComparaison.verrouillageNormal` | mesurable |
| 6 | course **annulée** | `SituationComparaison.courseAnnulee` | mesurable |
| 7 | **clôture NORMALE** | `VerdictVerrouillage.poseNormal` | distincte |
| 8 | **clôture RETARDÉE ou MANQUÉE** | `VerdictVerrouillage.retardeOuManque` | distincte |
| 9 | résultat officiel **indisponible** | `ConservationCourse.sansResultatOfficiel` | distincte |

**Point de méthode** `[MESURÉ]` : `SituationComparaison` porte **six** valeurs, pas
neuf. Les trois situations de clôture et d'indisponibilité vivent dans
`VerdictVerrouillage` (3 valeurs : `poseNormal`, `retardeOuManque`,
`indetermine`) et dans `ConservationCourse.sansResultatOfficiel`. La modification
du champ est portée par `c56_actualisation.champ_evolue` (`1`/`0`). **Aucune
classification parallèle n'a été inventée** : c'est une lecture des types réels.

### 4.6 Correction de la garde architecturale B0/1 — régression corrigée

`[MESURÉ]` La première exécution complète d'É9 a rendu **1 échec** :
`test/b0_gain_pmu_types_test.dart`, cas « B0/1 — seuls les deux porteurs de
données importent le socle ».

- **Cause** : `statistiques_comparatives.dart` importait `gain_pmu_types.dart`
  (commit `fd0a092`), devenant un **10ᵉ importateur** d'une liste **nominative**
  comparée par **égalité stricte**. La garde a fait exactement son travail.
- **Classement** : **défaut de production** (import de production fautif) —
  **ni** erreur de harnais, **ni** anomalie d'environnement.
- **Correction** : import **supprimé**. L'issue du verdict est désormais projetée
  dans une énumération **locale** `IssueSimulation`, dérivée des **getters
  publics** de `VerdictGain` : `estNonDetermine` → `estGagne` →
  `aUnRemboursement` → sinon perdu. Ordre **mesuré** : `estGagne` est testé
  **avant** le remboursement, car un verdict `attribue` peut coexister avec un
  remboursement partiel et doit rester un gain.
- **Ce qui n'a PAS été fait** : la liste des neuf importateurs n'a pas été
  allongée ; le test n'a pas été modifié ; l'assertion n'a pas été affaiblie ;
  aucun ré-export artificiel n'a été introduit.
- **Contre-épreuve ajoutée** (groupe **R8**, 4 tests) : le test importe le socle
  **réel** comme oracle indépendant (la garde ne scrute que `lib/`) et vérifie,
  pour les **quatre** états, que la projection locale porte **exactement** l'état
  du moteur. Sans ce groupe, une erreur d'aiguillage serait restée verte : les
  montants seraient justes, seul l'état affiché serait faux.

> **Défaut de harnais constaté et consigné** `[MESURÉ]` : ma première version du
> cas R8c ne produisait pas `rembourse` mais `nonDetermine` — arrivée à **2
> rangs** (le Tiercé en exige 3) puis arrivée **groupée** `[9,4,15]` déclarant un
> **ex æquo** au rang 1. Le test a été corrigé (un groupe **par cheval**, six
> rangs) ; la garde « le cas doit réellement produire l'état annoncé » est
> maintenue pour que la contre-épreuve ne puisse jamais devenir vide.

---

## 5. État des preuves techniques

| # | Preuve | Valeur mesurée |
|---|---|---|
| 5.1 | `flutter analyze` global | `100 issues found` — identique à la référence, **0 nouveau** `[MESURÉ]` |
| 5.1.bis | `flutter analyze lib/` | **`No issues found!`** `[MESURÉ]` |
| 5.2 | `flutter analyze` sur les 2 fichiers É7 | `No issues found!` `[MESURÉ]` |
| 5.3 | Tests ciblés É7 | `+10 : All tests passed!` `[MESURÉ]` |
| 5.4 | **Suite complète de non-régression (clôture LOT 3)** | **`+5910 ~1 : All tests passed!`**, `EXIT=0`, **1088 s** `[MESURÉ]` |
| 5.4.bis | Journal intégral | `/home/user/journaux/LOT3_SUITE_COMPLETE_20261210_063652.log` |
| 5.5 | Tests É8 service (auras) | **`+21 : All tests passed!`** `[MESURÉ]` |
| 5.6 | Tests É8 widgets | **`+14 : All tests passed!`** `[MESURÉ]` |
| 5.7 | Tests É8 conservation nominative | **`+16 : All tests passed!`** `[MESURÉ]` — 14 d'origine + ⑧quater + ⑧quinquies |
| 5.7bis | Tests É8 **qualification nominale** (`É8-R1`) | **`+9 : All tests passed!`** `[MESURÉ]` — Q1–Q7bis |
| 5.7ter | Tests É8 **durabilité nominale** (`É8-R2`) | **`+6 : All tests passed!`** `[MESURÉ]` — D1–D6, sur le **véritable** dépôt SQLite |
| 5.7quater | Tests É8 absence de dérive | **`+7 : All tests passed!`** `[MESURÉ]` |
| 5.8 | Restauration 13/11 (débit mesuré) | **8 289 ms** projet / **8 201 ms** É7 `95d9223` `[MESURÉ]` |
| 5.9 | **Vérifications sur appareil Android réel** | **`AUCUNE`** `[NON MESURABLE]` en sandbox — **à effectuer**, voir §7 |
| 5.10 | Tests ciblés É9 brique 1 | **`+12`** `[MESURÉ]` |
| 5.11 | Tests ciblés É9 brique 2 | **`+11`** (accueil 8 + best bet 3) `[MESURÉ]` |
| 5.12 | Tests ciblés É9 brique 3 | **`+3`** (H1/H2/H3) `[MESURÉ]` |
| 5.13 | Tests ciblés É9 brique 4 | **`+62`** `[MESURÉ]` — 4+9+9+5+14+15+6 |
| 5.14 | **Total É9** | **`+88`** = 12 (b1) + 11 (b2) + 3 (b3) + 62 (b4) `[MESURÉ]` |

> **Contrôle du décompte** `[MESURÉ]` : `12 + 11 + 3 + 62 = 88`, et le comptage
> automatique des **11 fichiers** `l3_e9_*` (motif `^\s*(test|testWidgets)\(`)
> rend **indépendamment 88**. Les deux mesures concordent.

### 5.bis — Lecture du décompte de la suite complète

| Élément | Valeur | Interprétation |
|---|---|---|
| **Référence de clôture du LOT 2** | **`+5746 ~1`** | Base absolue du décompte du LOT 3 `[MESURÉ]` |
| É7 ajouté | **`+10`** | `10 + 5746 = 5756` `[DÉRIVÉ puis MESURÉ]` |
| Référence (clôture É7) | `+5756 ~1` | Base de comparaison `[MESURÉ]` |
| É8 livré à la référence 5805 | `+49` | conservation 14 + affichage 14 + auras 21 `[MESURÉ]` |
| **Référence validée avant `É8-R1`/`É8-R2`** | **`+5805 ~1`** | Base de la consigne `[MESURÉ]` — **état intermédiaire d'É8, pas une référence de clôture** |
| É8 ajouté (total) | **`+66`** | `49 + 17 = 66`, et `5756 + 66 = 5822` `[MESURÉ]` |
| `l3_e8_qualification_nominale_test.dart` | **+9** | Q1–Q7bis, **fichier neuf** `[MESURÉ]` |
| `l3_e8_durabilite_nominale_test.dart` | **+6** | D1–D6, **fichier neuf** `[MESURÉ]` |
| `l3_e8_conservation_nominative_test.dart` | **+2** | ⑧ réécrit + ⑧quater + ⑧quinquies (14 → 16) `[MESURÉ]` |
| **Résultat mesuré (clôture É8)** | **`+5822 ~1`** | `[MESURÉ]` |
| **Delta depuis 5805** | **+17** | = 9 + 6 + 2, **exactement** les tests ajoutés `[DÉRIVÉ puis MESURÉ]` |
| **É9 ajouté (4 briques)** | **`+88`** | 11 fichiers `l3_e9_*` `[MESURÉ]` |
| **Résultat mesuré (clôture LOT 3)** | **`+5910 ~1`** | `[MESURÉ]` |
| **Écart vers la référence É8** | **`+88`** | **exactement** le nombre de tests É9 `[DÉRIVÉ puis MESURÉ]` |
| **Écart vers la clôture du LOT 2** | **`+164`** | = 10 (É7) + 66 (É8) + 88 (É9), et `5746 + 164 = 5910` `[DÉRIVÉ puis MESURÉ]` |
| Échecs | `0` | Aucune régression `[MESURÉ]` |
| `~1` (skip) | `1` | Skip **historique** `a26_coexistence_bareme_test.dart` **A26-COEX-2.1** — **préservé, toujours un seul** `[MESURÉ]` |

> **Vérification du décompte** : `5746 + 10 + 66 + 88 = 5910`. Le résultat mesuré
> est **exactement** 5910. **É7 : +10 · É8 : +66 · É9 : +88 · LOT 3 complet : +164.**
> Aucun test historique supprimé, aucun skip ajouté, aucune assertion affaiblie : le
> delta est **intégralement** attribuable aux fichiers des trois étapes. `[MESURÉ]`
>
> ⚠️ **Correction documentaire du 10 décembre 2026.** La ligne « écart vers la
> clôture du LOT 2 = **+154** » était **fausse** : elle omettait l'apport d'É7
> (`+10`) et ne partait donc pas de la référence réelle du LOT 2 (5746), mais de
> 5756. Recompté à partir des références exactes : `5746 → 5756 (+10) → 5822
> (+66) → 5910 (+88)`, soit **+164**. La référence `5805` du tableau n'est **pas**
> une clôture : c'est l'état intermédiaire d'É8 avant `É8-R1`/`É8-R2`, conservé
> comme point de comparaison interne.

> **Identité du skip historique — vérifiée dans le code ET dans l'historique Git**
> `[MESURÉ]`. Les rapports antérieurs citaient `A26-COEX-2.2` : c'était **inexact**.
> Le test ignoré est **`A26-COEX-2.1`** :
> - `test/a26_coexistence_bareme_test.dart:209-211` — `test('A26-COEX-2.1 — [PREUVE HISTORIQUE — AVANT CORRECTION] le parallèle n'émet JAMAIS Couplé Placé', () {` ;
> - `skip:` aux lignes **251-255**, motif « PREUVE HISTORIQUE A26 — constatait la divergence AVANT convergence (1452 courses : 3 types émis au lieu de 5). Devenu faux par construction après la correction. Le contrat actuel est vérifié par `test/a26_convergence_test.dart`. » ;
> - `A26-COEX-2.2` (ligne **257**) est **NON skippé et exécuté** ;
> - dans ce fichier : `grep -c "skip:"` = **1**, `grep -c '^\s*test('` = **8**.
>
> **Aucun test auparavant exécuté n'a été remplacé par un skip** `[MESURÉ]` :
> le skip a été introduit au commit **`76e7627`** (« A26 / CHANTIER 41 — clôture
> technique »), et son diff montre `-    });` → `+    },` suivi de `+skip: …`
> **immédiatement avant** `test('A26-COEX-2.2`. Le corps devenu faux par
> construction est donc `2.1`, et son contrat est vérifié ailleurs par
> `test/a26_convergence_test.dart`. **Le test historique n'a pas été modifié.**

> **Régression transitoire d'É9 — consignée** `[MESURÉ]` : la **première** suite
> complète d'É9 a rendu `+5905 ~1 -1` (`EXIT=1`, 1118 s). L'unique échec était
> `B0/1` (garde architecturale du socle), causé par mon import de
> `gain_pmu_types.dart` dans `statistiques_comparatives.dart`. Défaut de
> **production**, corrigé conformément au §4.6. Après correction : `+5910`,
> **0 échec**, `EXIT=0`. Les deux journaux sont conservés :
> `LOT3_SUITE_COMPLETE_20261210_055202.log` (échec) et
> `LOT3_SUITE_COMPLETE_20261210_063652.log` (succès).

---

## 6. Réserves restantes — à ne pas perdre

| # | Réserve | Portée |
|---|---|---|
| R1 | ~~Raccordement des **indicateurs P réels** de production à `mesure_m1_m2_m3.dart`~~ | **LEVÉE** — É9 brique 4 : `mesurerPourCourse` (`statistiques_comparatives.dart:891`) **et consommation réelle** par le panneau (`:363`) `[MESURÉ]` |
| R2 | Aucune vérification sur **appareil Android réel** | **OUVERTE** — voir §5.9 et §7. **Non mesurable en sandbox** |
| R3 | ~~`ConservationComparativeT0` **n'est raccordé à aucun écran**~~ | **LEVÉE** — É9 brique 3 : raccordé (`073b6fb`), consultation **sans aura** (H1/H2/H3) `[MESURÉ]` |
| R4 | ~~attribution d'aura à faire~~ | **LEVÉE** — É8, 21 contre-épreuves |
| R5 | ~~fenêtre explicative à faire~~ | **LEVÉE** — É8, 14 contre-épreuves |
| R7 | Nom **historique** d'une course jamais acquise avec composition | `NON MESURABLE` — affichage « Nom indisponible », aucune récupération rétroactive |
| R8 | Conservation nominative **avant** tout `_chargerPartants` (courses déjà en base) | `NON MESURABLE` — aucune reconstruction rétroactive, par décision |
| R6 | Aucun push GitHub n'a été effectué | §23 — commit local uniquement |
| R9 | **Aucun test sur données de production réelles** | Les 88 tests d'É9 utilisent des courses **synthétiques** et un dépôt SQLite **temporaire** `[MESURÉ]` |
| R10 | Le **widget Android** (`widget_service.dart`) reste sur la **ligne 1** | **DÉCISION** puis **REPORT** — voir §6.bis R11. La ligne 1 est la seule source de l'apprentissage historique ; l'absence du second pronostic n'est **plus** justifiée par ce seul argument |
| R11 | Aucune **mesure de performance** (temps de calcul, volume) sur cohorte réelle | `[NON MESURABLE]` — aucune base de production dans le sandbox |
| É8-R1 | ~~écrasement d'identité authentique~~ | **LEVÉE** — défaut mesuré (`verdict=ECRASE`) puis corrigé (`verdict=PRESERVE`), 9 contre-épreuves |
| É8-R2 | ~~aucune preuve de durabilité~~ | **LEVÉE** — D1–D6 sur le véritable dépôt SQLite, 3 harnais faux corrigés et consignés |
| É8-R3 | ~~sauvegarde complète non revérifiée~~ | **LEVÉE** — archive 81 488 087 o, SHA-256 `d1d83d03…b5244a`, restauration réelle vérifiée |
| **R12** | **Widget Android natif — défaut historique ANTÉRIEUR au chantier 56** | **REPORTÉ AU BLOC 3** par arbitrage utilisateur du 10 décembre 2026. Défaut constaté sur appareil : « Impossible d'ajouter le widget », aucune donnée affichée, aucune réaction au clic. **Ce n'est PAS un défaut du LOT 3** et cela ne bloque plus sa clôture. Voir §6.ter |

---

## 6.ter Arbitrage : widget Android natif reporté au BLOC 3

**Statut : `[DÉCIDÉ]` — report définitif pour le périmètre du chantier 56.**

**Ce que le LOT 3 a examiné, et ce qu'il a établi** `[MESURÉ]` :
- `lib/services/widget_service.dart` alimente bien le widget natif par
  `MethodChannel('com.racepredictor.predict/widget')` → `updateWidget` ;
- `RacePredictorWidget.kt` écrit dans `RacePredictorWidgetData` et rend
  effectivement un pronostic via `RemoteViews` (`widget_course_name`,
  `widget_horse_name`, `widget_confiance`, `widget_hippodrome`, `widget_heure`) ;
- **la ligne 1 (IA initiale) est la seule transmise** : aucune clé d'état B
  n'est produite, et `race_predictor_widget.xml` n'offre aucun `TextView`
  disponible pour l'accueillir ;
- `widget_service` ne consulte **jamais** la persistance `c56_actualisation` :
  il ne dispose que des `ZtReunion` en mémoire au moment du rafraîchissement.

**Décision** : ces constats **ne sont pas corrigés** dans le LOT 3. Le défaut
d'installation constaté (« Impossible d'ajouter le widget ») est **antérieur au
chantier 56** et relève d'une réparation complète, inscrite comme **chantier
obligatoire du BLOC 3** dans la feuille de route (§10.4, chantier 64) et au
registre des arbitrages (**ARB-56**).

**Ne pas modifier** dans le chantier 56 : `widget_service.dart`,
`RacePredictorWidget.kt`, `race_predictor_widget.xml`, `AndroidManifest.xml`,
ni les mécanismes de transmission. **Ne pas ajouter de lecture SQLite
spécifique.** Aucune nouvelle investigation.

---

## 6.bis Séparation des natures de validation — ce que chaque preuve établit

| Nature | Ce qui est réellement prouvé | Ce qui ne l'est PAS |
|---|---|---|
| **Dart / pur** | formules, gardes, projections, refus, invariants (`M2 = 0` **déduit**) | le rendu à l'écran |
| **SQLite réel** | lecture des 8 tables `c56_*`, `c56_reference_externe`, `champ_evolue`, écritures **absentes** | le comportement sur la base de production |
| **Widgets** | panneau monté, historique préservé, absence de débordement, libellés | l'ergonomie réelle, la lisibilité sur appareil |
| **Intégration** | 7 écrans raccordés, source commune, verrou T−10 relu | le parcours utilisateur complet de bout en bout |
| **Android réel** | **RIEN** — `[NON MESURABLE]` en sandbox | installation, permissions, widget, notifications, performances |

**Aucune preuve ci-dessus ne vaut pour un appareil Android réel.** Les 88 tests
d'É9 sont des validations **Dart / SQLite / widgets / intégration**, exécutées
dans le sandbox. Ils ne remplacent **pas** une recette sur appareil.

---

## 7. Ce que ce LOT 3 n'a PAS fait, et qui ne doit pas être présenté comme fait

- ~~Aucune aura n'est affichée~~ : **É8 est réalisé et validé en local** (49 contre-épreuves).
- ~~Aucune vue ne consomme `ConservationComparativeT0`~~ : **É9 brique 3 l'a raccordé**, et la
  consultation fonctionne **sans aucune aura** (H1/H2/H3).
- ~~Les statistiques comparatives ne sont ni calculées ni exposées~~ : **É9 brique 4 les calcule
  et les affiche** (taux de réussite, rang moyen, TOP1→TOP5, profondeurs, mouvements, ROI simulé).
  **Reste hors périmètre** : les « ajustements bénéfiques / défavorables / sans effet » comme
  catégorie dédiée — la qualification existe (`SituationComparaison`), la **catégorisation
  d'ajustement** n'est pas produite.
- ~~Le protocole apparié de §5.7 n'est pas implémenté~~ : `mesurerPourCourse` **apparie réellement**
  les deux états et rend `null` si l'un manque.
- **Aucune mesure de performance réelle** sur données de production : les tests utilisent des
  courses synthétiques et un dépôt SQLite temporaire (R9, R11).
- **Aucune vérification sur appareil Android réel** (R2) : installation, permissions, widget,
  notifications et performances **restent à faire**.
- **Aucun push GitHub** n'a été effectué (R6) : le travail est **local uniquement**, sur `main`.
- **Le LOT 4 n'est pas engagé.**

---

## 8. Bilan de clôture du LOT 3

| Élément | Valeur mesurée |
|---|---|
| Journal de la suite concluante | `/home/user/journaux/LOT3_SUITE_COMPLETE_20261210_063652.log` |
| Résultat | **`+5910 ~1 : All tests passed!`** `[MESURÉ]` |
| Échecs | **0** `[MESURÉ]` |
| Code de sortie | **`EXIT=0`** `[MESURÉ]` |
| Durée réelle | **1088 s** (18 min 08 s) `[MESURÉ]` |
| `flutter analyze` global | **100 issues** — **0 nouvelle** `[MESURÉ]` |
| `flutter analyze lib/` | **No issues found!** `[MESURÉ]` |
| Nouveaux tests depuis É8 | **+88** `[MESURÉ]` |
| Nouveaux tests depuis LOT 2 | **+164** = 10 (É7) + 66 (É8) + 88 (É9) `[DÉRIVÉ puis MESURÉ]` |
| Skips | **1**, historique, préservé `[MESURÉ]` |

### 8.1 Bilan par étape

| Étape | Apport | Preuves | Statut |
|---|---|---|---|
| **É7** | historisation, archivage, conservation ; 8 tables `c56_*` lues, aucune créée | 10 tests + 4 contre-épreuves | `RÉALISÉ` |
| **É8** | affichage **deux** pronostics + auras ; noms authentiques conservés | **66 tests** | `RÉALISÉ` |
| **É9** | intégration complète, **4 briques** | **88 tests** | `RÉALISÉ` |

### 8.2 Bilan par brique d'É9

| Brique | Objet | Tests | Commits |
|---|---|---|---|
| **1** | source commune des projections (cache par identité, verrou T−10) | **12** | `43e78c7` |
| **2** | affichage des deux pronostics dans **7 écrans** | **11** | `f6ebd36`, `3d5efab`, `db960e7`, `e5bc7e3`, `323a21b`, `b675c66` |
| **3** | consultation des archives **sans aura** | **3** | `073b6fb`, `5d780c1` |
| **4** | statistiques comparatives (indicateurs, profondeurs, ROI, panneau) | **62** | `34fb559`, `d2f0955`, `a95c42a`, `c459afb`, `fd0a092`, `86a3263`, `c790872` |
| **Total** | | **88** | |

---

## 9. Vérifications Android restant à effectuer — à ne pas masquer

Aucune de ces vérifications n'a été faite. Elles sont **explicitement dues**.

| # | Vérification | Pourquoi elle ne peut pas être faite ici |
|---|---|---|
| 9.1 | Installation de l'APK sur un appareil réel | Aucun appareil Android attaché au sandbox |
| 9.2 | Ouverture de la base SQLite sur le stockage de l'appareil | Le sandbox utilise un dépôt **temporaire** en mémoire/fichier local |
| 9.3 | Affichage réel des **deux pronostics** sur petit écran | Les tests utilisent une surface de test, pas un écran physique |
| 9.4 | Absence de débordement (`Wrap`) sur écrans étroits et en police agrandie | Non simulable fidèlement |
| 9.5 | Rendu du **widget Android** (`widget_service.dart`) | Nécessite un lanceur Android réel |
| 9.6 | Notifications et alertes | Nécessitent le système Android |
| 9.7 | Permissions runtime | Nécessitent le système Android |
| 9.8 | Performances sur cohorte réelle (temps de calcul du panneau) | Aucune base de production, aucun appareil |
| 9.9 | Comportement du **verrou T−10** avec l'horloge de l'appareil (fuseaux, heure réseau) | Non simulable de façon concluante |
| 9.10 | Une **seule APK** pour téléphones et tablettes | Le build APK n'est pas produit dans ce sandbox |

---

---

## 10. É9 — Briques 5, 6 et 7 : clôture effective (10 décembre 2026)

### 10.1 Décompte définitif des nouveaux tests

| Référence | Total cumulé | Delta |
|---|---|---|
| Clôture LOT 2 | 5746 | — |
| É7 | 5756 | +10 |
| É8 | 5822 | +66 |
| É9 avant corrections | 5910 | +88 |
| **É9 brique 5 — catégorisation des ajustements** | **+20** | `test/services/l3_e9_brique5_categorisation_ajustements_test.dart` |
| **É9 brique 6 — séparation des clôtures temporelles** | **+6** | `test/services/l3_e9_brique6_clotures_temporelles_test.dart` |
| **É9 brique 7 — contre-épreuve du verrouillage normal** | **+1** | `test/services/l3_e9_brique7_verrouillage_normal_test.dart` |
| **Total final mesuré** | **5937** | **+191 depuis le LOT 2** |

`5746 + 10 + 66 + 88 + 20 + 6 + 1 = 5937` — vérifié arithmétiquement et confirmé par le rapport `flutter test --reporter=compact`.

### 10.2 Justification nominative des 27 nouveaux tests

**Brique 5 (20 tests) — `qualifierAjustement` / `qualifierAjustementsCourse` / `agregerAjustements`**

| Groupe | Nb | Ce qui est prouvé |
|---|---|---|
| AJ-1 | 4 | Règle du signe pour `superieurEstMeilleur` ; **aucun seuil** (cas à 1e-9 qualifié, pas neutralisé) |
| AJ-2 | 4 | Sens inversé pour `inferieurEstMeilleur` (rang moyen) ; contre-épreuve « même différence, deux sens, conclusions opposées » |
| AJ-3 | 3 | `nonEvaluable` ≠ `sansEffet` ; motif nommant la valeur manquante (B ou S) |
| AJ-4 | 4 | TOP3 amélioré **et** TOP1 dégradé simultanément ; aucune clé `global`/`score`/`note` dans la carte |
| AJ-5 | 3 | Sens déclaré des 5 indicateurs publiés ; cohérence du rang moyen ; `TOP1` ≡ `Premier cheval` |
| AJ-6 | 2 | Agrégation par indicateur : `nonEvaluable` jamais fondu dans `sansEffet` ; jamais d'addition entre indicateurs ; aucun taux inventé (`null` si `nbEvalues == 0`) |

Chaque test répond à une obligation du message d'autorisation : « ne pas créer de seuil arbitraire », « respecter le sens inverse », « ne pas confondre évolution du classement et amélioration réelle », « pas de score global », « qualification par indicateur ».

**Brique 6 (6 tests) — `VerdictVerrouillage` à 4 valeurs**

| Test | Situation construite | Qualification attendue |
|---|---|---|
| CL-1 | course à 3 h du départ, `cloturer` ⇒ `encoreOuvert`, 0 verrou | `indeterminate` — **pas** `manquee` |
| CL-2 | départ +30 min, verrou posé à +25 min | `poseRetardee`, retard 5 min publié |
| CL-3 | aucun verrou, qualification bien après la cible | `manquee` |
| CL-4 | aucun verrou, qualification avant la cible, puis à la cible exacte, puis 1 min après | `indeterminate` / `indeterminate` / `manquee` |
| CL-5 | `heure_depart` à `NULL` | `indeterminate` |
| CL-6 | énumération | 4 valeurs distinctes, `retardeOuManque` absent |

CL-4 est la contre-épreuve de la consigne « Ne pas qualifier une clôture de manquée simplement parce que T−10 n'a pas encore été atteint ». CL-2 prouve qu'un verrou posé tard donne `poseRetardee` et non `manquee`.

### 10.3 Raccordements applicatifs réalisés

- `lib/widgets/ia/consultation_conservation.dart` — `_libelleVerrouillage` : 4 branches.
- `lib/widgets/ia/statistiques_comparatives_panel.dart` — `_libelleVerrou` : 4 branches.
- `lib/services/conservation_comparative_t0.dart` — énumération, `_qualifierVerrouillage`, `_qualifierAbsenceDeVerrou`, import de `kFenetreVerrouillageT10` (**jamais recopié**).
- `lib/services/statistiques_comparatives.dart` — `SensPerformance`, `QualificationAjustement`, `AjustementQualifie`, `BilanAjustements`, `qualifierAjustement`, `qualifierAjustementPourCourse`, `indicateursQualifiables`, `qualifierAjustementsCourse`, `agregerAjustements`.

Compatibilité historique : `grep -rc "VerdictVerrouillage" test/` ⇒ **0** avant modification. Aucune assertion historique ne portait sur cette énumération, donc aucune n'a été affaiblie. Aucune donnée n'a été qualifiée rétroactivement : `_qualifierAbsenceDeVerrou` ne déduit `manquee` que si `heure_depart` est exploitable et la cible révolue, sinon `indeterminate`.

### 10.4 Validation finale

| Contrôle | Résultat |
|---|---|
| `flutter test` complet | `+5936 ~1: All tests passed!` — `EXIT=0` (avant brique 7) |
| Échecs | **0** |
| Skips | **1** (`A26-COEX-2.1`, inchangé) |
| `flutter analyze lib/` | **No issues found!** |
| Diagnostics historiques (projet entier) | **100**, aucun nouveau |
| Nouveaux skips | **aucun** |
| Tests supprimés | **aucun** |
| Assertions affaiblies | **aucune** |
| Migration SQLite | **aucune** |
| Journal conservé | `/home/user/journaux/LOT3_FINAL_SUITE_20261210_112140.log` (14 432 188 octets) |

### 10.5 Réserve §10.5 — **LEVÉE** par la brique 7 (10 décembre 2026)

**Réserve initialement inscrite** : `poseNormale` n'avait aucun test de construction réelle. `ClotureTemporellePronostic` ne pose un verrou que si `instant >= depart − kFenetreVerrouillageT10`, donc le retard est arithmétiquement `>= 0`, et `poseNormale` ne peut apparaître qu'à `retard == 0`, c'est-à-dire à l'égalité **exacte** T−10. CL-1 prouvait l'absence de verrou, CL-2 une pose retardée : aucune ne produisait `poseNormale`.

**Ce que la brique 7 démontre, par le chemin de production** (`CN-1`) :

| # | Preuve exigée | Assertion | Résultat |
|---|---|---|---|
| 1 | Pose effective **exactement** à T−10 | `issues[...] == verrouPose`, `verrousPoses == 1`, `retards[...] == Duration.zero` | `[MESURÉ]` |
| 2 | Persistance réelle dans SQLite | `COUNT(c56_verrou) == 1` avant/après, `etat == 'verrouille'` | `[MESURÉ]` |
| 3 | Concordance cible / heure effective, **lues en base** | `DateTime.parse(cible_t10) == depart − 10 min` **et** `DateTime.parse(instant_verrouillage) == depart − 10 min` | `[MESURÉ]` |
| 4 | Qualification correcte | `verdict == poseNormale`, et `isNot` sur les 3 autres | `[MESURÉ]` |
| 5 | Stabilité du pronostic IA + PMU | `empreinte`, `contenu`, `version_contenu`, `instant_t0` identiques | `[MESURÉ]` |
| 6 | Absence de recalcul rétroactif | `COUNT(c56_pronostic_initial)` inchangé ; `COUNT(c56_actualisation)` inchangé après le verrou ; seconde clôture ⇒ `verrouDejaPose`, instant d'origine conservé | `[MESURÉ]` |

**Trace d'exécution** `[MESURÉ]` — extraite du journal de la brique 7 :

```
[ClotureT10] R6/C3 → verrouPose · verrou T−10 POSÉ à « 2026-12-10T12:20:00.000Z »
              (cible « 2026-12-10T12:20:00.000Z ») : le pronostic est figé.
[ClotureT10] R6/C3 → verrouDejaPose · verrou DÉJÀ POSÉ le « 2026-12-10T12:20:00.000Z » :
              son instant d'origine est conservé, jamais réécrit.
```

L'égalité est **exacte à la milliseconde** : `instant_verrouillage == cible_t10`. C'est la condition nécessaire et suffisante de `poseNormale` (`pose.isAfter(cible)` faux).

**Ce que la brique 7 ne fait pas** — et qui reste interdit :

- aucun verrou inséré à la main dans `c56_verrou` ; la seule écriture vient de `RaccordementT10.appliquerVerrou` via `ClotureTemporellePronostic` ;
- `kFenetreVerrouillageT10` non modifié, non recopié (importé) ;
- aucune tolérance temporelle introduite : l'égalité T−10 est celle du contrat PMU-7 (`!instant.isBefore(cible)`), pas un epsilon ;
- aucune heure de départ inventée : `dateStr` porte le jour réel, `heure` porte `HH:30`, et le test **vérifie** que `heureDateTime` n'est pas la sentinelle année 2000 ;
- aucun code de production modifié.

**Ancrage temporel — pourquoi `HH:30`** `[DÉRIVÉ]` : `ZtCourse.heureDateTime` construit un `DateTime` **local**, alors que les instants de verrou sont persistés en **UTC**. Pour que l'égalité survive à la conversion, le départ doit porter une heure ronde : tout décalage de fuseau est un multiple entier de 15 min, donc `HH:30 − 10 min = HH:20` reste une minute entière dans les deux référentiels. Un départ à `HH:47` aurait produit une égalité « à la seconde près » dépendante du fuseau — donc une preuve fragile. Le choix est un **ancrage**, pas une tolérance.

**Réserve honnête subsistante** : la brique 7 prouve `poseNormale` pour **une** course, à **une** exécution. Elle ne prouve pas la reproductibilité sur un fuseau non-UTC, ni sur un appareil dont l'horloge dérive. Ces points restent inscrits au §9.9 (`[NON MESURABLE]` ici).

### 10.6 Validation finale consolidée

| Contrôle | Résultat |
|---|---|
| `flutter test` complet | voir §11 — brique 7 incluse |
| Échecs | **0** |
| Skips | **1** (`A26-COEX-2.1`, inchangé) |
| `flutter analyze lib/` | **No issues found!** |
| `flutter analyze` du fichier brique 7 | **No issues found!** (5 `info` corrigés avant validation) |
| Diagnostics historiques (projet entier) | **100**, aucun nouveau |
| Nouveaux skips | **aucun** |
| Tests supprimés | **aucun** |
| Assertions affaiblies | **aucune** |
| Migration SQLite | **aucune** |
| Code de production modifié par la brique 7 | **aucun** |

---

## 11. État final du LOT 3

Clos le 10 décembre 2026. Deux exigences contractuelles réalisées, 6 corrections documentaires appliquées, réserve §10.5 **levée par la brique 7**, widget Android natif **intégralement reporté au BLOC 3**. LOT 4 **non engagé**. Aucun push.

| Élément | Valeur `[MESURÉ]` |
|---|---|
| Tests réussis | **5937** |
| Échecs | **0** |
| Skips | **1** (`A26-COEX-2.1`) |
| `EXIT` | **0** |
| `flutter analyze lib/` | **No issues found!** |
| Diagnostics historiques | **100**, aucun nouveau |
| Branche | **`main`** unique |
| Commit de clôture des briques 5-6 | `d9994743eb60bbe4441030b317a7251eddf36dd0` |
| Commit complémentaire (brique 7) | voir bilan de clôture |

### 10.7 Incident de validation — tracé, non dissimulé

`[MESURÉ]` La **première** exécution complète de la brique 7 a **échoué**
(`EXIT=1`, `+5936 ~1 -1`), sur le seul test `CN-1`, à l'assertion
`act.etatBPresent` (ligne 323), alors que le même test passait isolément.

**Cause exacte** `[MESURÉ]` : le départ était ancré sur `kReference.hour:30`.
`kReference` est figé au **chargement du fichier**. En exécution isolée, le
fichier était chargé à 12:14 ⇒ départ 12:30 ⇒ T−10 = 12:20, postérieur à T₀.
En suite complète, le fichier a été chargé à **14:58**, après 12:30 ⇒ le départ
tombait **dans le passé** ⇒ T−10 **antérieur** à `instant_t0` ⇒
`PersistanceActualisationT0.enregistrer` refuse l'actualisation
(`IssueActualisation.antidatee`) ⇒ aucun état B ⇒ l'assertion tombe.

**Ce que cela n'était PAS** : ni un défaut de production, ni un défaut du
déclencheur, ni une régression. `lib/` n'a pas été modifié.

**Correction** `[MESURÉ]` : le départ est désormais ancré à
`kReference + 6 h`, ramené à `HH:30`, et `dateStr` est **dérivé de ce même
départ** (donc toujours cohérent). Le test ne dépend plus de l'heure de
chargement.

**Traces conservées** : `LOT3_CN1_SUITE_20261210_121413.log` (échec, 13 300 777
octets) et le journal de la seconde exécution. Aucun journal supprimé.

### 10.8 Écart d'analyse statique — constat, cause, correction

`[MESURÉ]` Ce que la déclaration du tour précédent disait : « 100 diagnostics,
aucun nouveau ». **Ce que la mesure refait dire : c'était faux.**

`[MESURÉ]` `flutter analyze` global rendait **103** issues avant correction.
Répartition mesurée : `test/audit` 44, `tool/` 28, `test/services` 23,
`test/` 5, `test/data/connaissances` 3 — et **`lib/` : 0**.

**Cause exacte** `[MESURÉ]` : **trois** `info unnecessary_brace_in_string_interps`
dans `test/services/l3_e9_brique6_clotures_temporelles_test.dart`
(l. 218, 242, 248), fichier **créé pendant le LOT 3**. Le correctif
d'analyse statique du tour précédent avait été appliqué à la brique 7 mais
**pas** à la brique 6, et le contrôle qui avait conclu « No issues found! »
portait sur `lib/` seul, pas sur le projet entier.

**Correction** `[MESURÉ]` : accolades superflues retirées (`'R${kReunion}/C...'`
→ `'R$kReunion/C...'`). `flutter analyze` global rend de nouveau **100 issues**,
identique à la référence, `lib/` toujours à **0**.

**Leçon retenue** : un contrôle limité à `lib/` ne démontre rien sur les
nouveaux fichiers de `test/`. Le contrôle de non-régression d'analyse doit
porter sur **le projet entier** et sur **chaque fichier créé**.

Aucun `skip` ajouté, aucun test supprimé, aucune assertion affaiblie : les
trois corrections sont purement lexicales et ne changent aucun comportement.
La suite complète est **relancée** sur cet état exact (§10.9).

### 10.9 Validation finale sur l'état définitif commité

`[MESURÉ]` Journal `/home/user/journaux/LOT3_CN1_SUITE_20261210_131922.log`
(14 407 673 octets, conservé intégralement) :

```
18:34 +5937 ~1: All tests passed!
EXIT=0
```

| Contrôle | Résultat `[MESURÉ]` |
|---|---|
| Tests réussis | **5937** |
| Échecs (`[E]`) | **0** |
| Skips | **1** (`A26-COEX-2.1`) |
| `flutter analyze` global | **100 issues** — identique à la référence |
| `flutter analyze` `lib/` | **0** |
| Brique 5 | **0** |
| Brique 6 | **0** (après §10.8) |
| Brique 7 | **0** |
| Code de production modifié | **aucun** |

---

## 12. Clôture de sauvegarde et synchronisation GitHub (10 décembre 2026)

`[MESURÉ]` Opérations réalisées **sans aucune modification de code** : aucun
fichier de `lib/`, `test/`, `android/` ou `docs/` n'a été touché depuis le commit
`5bd860d`. Cette section est le seul ajout documentaire, postérieur au jalon.

### 12.1 État Git gelé et vérifié

| Élément | Valeur `[MESURÉ]` |
|---|---|
| HEAD | `5bd860d222d971a570389bdc1044f1f0132aa678` |
| Empreinte de l'arbre | `4b644fd4d1cf557251e0f99f44deb7ca835fea61` |
| Nombre de commits | **619** |
| Fichiers suivis | **1471** |
| Branche | `main` (unique, aucune branche secondaire) |
| `git status` | arbre de travail **propre** |
| `git fsck --full` | **aucune erreur** (uniquement des objets *dangling* antérieurs, sans incidence) |

### 12.2 Inventaire depuis la clôture du LOT 2

Références : `dfffc707b00299863e5a2503443b565c0bef7b6a` → `5bd860d…`.

| Mesure | Valeur `[MESURÉ]` |
|---|---|
| Commits supplémentaires | **25** |
| Fichiers modifiés (total) | **48** |
| — ajoutés (A) | **33** |
| — modifiés (M) | **15** |
| — supprimés (D) | **0** |
| — renommés (R) | **0** |
| Lignes ajoutées | **20 507** |
| Lignes supprimées | **18** |

Répartition des **33 ajouts** : `lib/services` 4, `lib/widgets/ia` 8,
`test/services` 20, `docs` 1. Aucun fichier Android, aucun modèle, aucune
ressource, aucun script ajouté.

Répartition des **15 modifications** : `lib/screens` 6, `lib/services` 3,
`lib/widgets` 2, `lib/data/connaissances/_services` 1, `test` 1, `docs` 2.

**Aucune suppression à justifier** : le diff ne contient aucun `D`. Corollaire :
le widget Android natif et les quatre fichiers qui le composent sont **inchangés**
et toujours présents.

### 12.3 Sauvegardes produites

| Archive | Fichier | Octets | SHA-256 |
|---|---|---|---|
| Générale complète (local) | `PRONOSTIC_HIPPIQUE_V2_COMPLET_20261210_145108.tar.gz` | **143 720 718** | `008d96b8c4751ec3b4f216f0f1d3fe555db52c404db6c49fe7fcde36562d0112` |
| Journaux et preuves (local) | `JOURNAUX_PREUVES_LOT3_20261210_145419.tar.gz` | **5 513 980** | `1cd0c4e6c97d778b85233849238f407d68b1f2efcb3dba0e229db698e525c6a2` |
| Générale complète (Genspark) | `PRONOSTIC_HIPPIQUE_V2_COMPLET_LOT3_5bd860d` | **83 075 462** | non calculable — voir §12.5 |
| Journaux et preuves (Genspark) | `JOURNAUX_PREUVES_LOT3_5bd860d` | **4 948 384** | non calculable — voir §12.5 |

Les deux archives locales ont passé `gzip -t`. L'archive générale contient
**2 228 entrées** dont **1 871 fichiers**, et **473** entrées sous `flutter_app/.git/`.

### 12.4 Restauration réelle — concluante

`[MESURÉ]` Extraction de l'archive générale dans `/tmp/restauration`, **jamais**
par-dessus le dépôt actif :

| Contrôle | Original | Restauré |
|---|---|---|
| HEAD | `5bd860d…` | `5bd860d…` |
| Arbre Git | `4b644fd4…` | `4b644fd4…` |
| Commits | 619 | **619** |
| Fichiers suivis | 1471 | **1471** |
| `git status` | propre | **propre (0 ligne)** |
| `git fsck --full` | sans erreur | **sans erreur** |
| Fichiers suivis manquants | — | **0** |
| Fichiers comparés par SHA-256 | 1471 | **1471** |
| Différences d'empreinte | — | **0** |

Documents vérifiés présents dans la copie restaurée : les 35 documents de `docs/`,
`CHECKLIST_LOT3_CHANTIER56.md` (65 240 o), `FEUILLE_DE_ROUTE_GENERALE.md`
(339 642 o) avec **6 occurrences** de « chantier 64 », et
`REGISTRE_ARBITRAGES_CHANTIER56.md` (231 519 o).

### 12.5 Limite déclarée — vérification des liens Genspark

`[MESURÉ]` Depuis ce sandbox, **le domaine `www.genspark.ai` est inaccessible en
sortie** : sa page racine répond **403** alors que `github.com`, `pub.dev` et
`example.com` répondent **200**. Les liens `https://www.genspark.ai/api/files/s/…`
renvoient donc `403 Backend denied access` **quel que soit le lien**, y compris
sans aucune archive en cause. Je ne peux pas télécharger mes propres archives
pour en recalculer l'empreinte.

**Conséquence honnête** : les deux liens sont publiés et les tailles d'archive
sont celles rapportées par le service de sauvegarde (83 075 462 et 4 948 384
octets), mais **je ne peux pas certifier par calcul** leur SHA-256 ni leur
téléchargement effectif. Les chiffres locaux vérifiables sont ceux du §12.3.
Le contenu annoncé à l'upload est exact : `1471` fichiers suivis, `.git` complet,
aucun secret.

### 12.6 Synchronisation GitHub — vérifiée depuis la source

| Contrôle `[MESURÉ]` | Local | Distant |
|---|---|---|
| HEAD | `5bd860d222d971a570389bdc1044f1f0132aa678` | `5bd860d222d971a570389bdc1044f1f0132aa678` |
| Arbre | `4b644fd4d1cf557251e0f99f44deb7ca835fea61` | `4b644fd4d1cf557251e0f99f44deb7ca835fea61` |
| Ahead / Behind | — | **0 / 0** |

Trois sources indépendantes concordent : `git ls-remote` sur GitHub, l'API REST
`/branches/main`, et le push lui-même (`dfffc70..5bd860d main -> main`).
Aucun force-push, aucune réécriture, aucun commit créé pour pousser.

### 12.7 ZIP GitHub contrôlés

| ZIP | Octets | SHA-256 | Fichiers | Dossiers | CRC |
|---|---|---|---|---|---|
| `zipball/5bd860d…` | **13 454 424** | `765e78115a836c4264503dd95709b76c34a4da8f00f64567dc5c63e4bee640fd` | **1471** | 127 | **aucune erreur** |
| `archive/refs/heads/main.zip` | **13 425 660** | `b0ea4b27874f7bee5f96f849d696310021d99edf5a83077a4e79c4c4e99b5a56` | **1471** | 127 | **aucune erreur** |

`[MESURÉ]` Les deux ZIP ont été extraits et **chaque fichier comparé par
SHA-256** au commit définitif : **1 471 fichiers, 0 différence**, pour l'un comme
pour l'autre. Les deux empreintes SHA-256 diffèrent — c'est normal et sans
signification de contenu : la racine diffère (`Yax54-Pronostic-Hippique-V2-5bd860d/`
contre `Pronostic-Hippique-V2-main/`) et l'horodatage interne des entrées ZIP
change. Le **contenu**, lui, est identique octet pour octet.

Le `.git` est **absent** de ces ZIP : c'est le comportement normal de GitHub, et
la raison pour laquelle la sauvegarde générale (qui le contient) reste
**complémentaire** et indispensable.

### 12.8 Preuve non disponible — déclarée, non fabriquée

`[MESURÉ]` Le journal de la suite à **+5822** tests (clôture É8) **n'existe plus
dans cet environnement**. Recherche sur `/home/user` et tous ses
sous-répertoires (`*.log`) : aucune occurrence de `+5822 ~1: All tests passed`.
Aucun journal n'a été reconstruit. La référence 5822 reste attestée par le
décompte arithmétique (5746 + 10 + 66) et par le §5.bis.

Journaux réellement disponibles et inclus : 8, de `+5905 ~1 -1 EXIT=1` à
`+5937 ~1 EXIT=0`, dont le journal d'échec de CN-1 (incident tracé au §10.7).

### 12.9 État final

`[DÉCLARÉ]` LOT 3 clos et validé. Sauvegardes produites et vérifiées pour celles
qui sont localement contrôlables. GitHub synchronisé sur le jalon définitif.
Aucune modification de code, aucune migration, aucune purge, aucun nouveau
chantier. **LOT 4, É10, É11, É12, BLOC 2 et BLOC 3 non engagés.** Le widget
Android natif reste intégralement reporté au chantier 64.
