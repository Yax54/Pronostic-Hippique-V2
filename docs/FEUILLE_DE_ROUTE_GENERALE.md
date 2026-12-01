# FEUILLE DE ROUTE GÉNÉRALE — PRONOSTIC-HIPPIQUE-V2

> **Document de référence permanent.**
> Remplace `docs/FEUILLE_DE_ROUTE_REPRISE_20261130.md` comme **point d'entrée unique**,
> sans l'effacer : les anciens documents restent en place pour la traçabilité.
>
> **Jalon de référence de ce document :** commit `72f328f7eabb4550d3d006ffebe29aee3a058c38`,
> branche `main`, sauvegardé sur GitHub (`Yax54/Pronostic-Hippique-V2`).
>
> **Nature de cette mise à jour : exclusivement documentaire.** Aucun code de production,
> aucun test, aucun mécanisme protégé n'a été modifié pour produire ce document.

---

## §0 — RÈGLES DE LECTURE — NON NÉGOCIABLES

Ces règles s'appliquent à **toute** reprise de développement, y compris dans une nouvelle
conversation.

| # | Règle |
|---|---|
| R0.1 | Branche **`main` uniquement**. Aucune branche secondaire, aucun force-push, aucune réécriture d'historique. |
| R0.2 | Flutter **3.35.4** / Dart **3.9.2**, Android API 24–36 (`compileSdk 36`, `minSdk 24`), build-tools 35.0.0, Java 17. **Ne jamais mettre à jour.** |
| R0.3 | Une **seule** APK, appareils 4 Go de RAM minimum. |
| R0.4 | Source externe : **PMU / DATAHIPPIQUE uniquement**. Aucun contournement du HTTP 420. |
| R0.5 | Les domaines protégés (§3) ne sont **jamais** modifiés sans décision utilisateur explicite et écrite. |
| R0.6 | **Une compilation réussie n'est pas une preuve de comportement Android.** Les statuts distinguent toujours production / test unitaire / test d'intégration / simulation / prototype / harnais JVM / compilation Kotlin / test Android réel. |
| R0.7 | Aucun test ne doit être neutralisé, supprimé ou affaibli pour obtenir un résultat artificiellement positif. |
| R0.8 | Un chantier terminé **ne se rouvre pas**. Un chantier à moitié fait ne se déclare pas terminé. |
| R0.9 | Toute information introuvable est **signalée** (§13), jamais inventée. |

---

## §1 — OBJET ET PÉRIMÈTRE DE CE DOCUMENT

Ce document a trois fonctions :

1. **Empêcher la perte d'état** — tout ce qui a été fait, avec son commit, est listé.
2. **Empêcher la reprise de travaux déjà terminés** — notamment B5c et V10/T2 (§5).
3. **Empêcher les affirmations non prouvées** — chaque statut est adossé à une preuve citée,
   ou déclaré non documenté.

Il est structuré en trois couches **qui ne doivent jamais être confondues** :

| Couche | Contenu | § |
|---|---|---|
| **A. Chantiers historiques** | Lots A, B-0 → B-5c, B1-T12, V10/T2, poids IA, écrans | §5 |
| **B. Les trois grands blocs de l'audit** | BLOC 1 (intelligence), BLOC 2 (analyse), BLOC 3 (intégration) | §6 |
| **C. Les dix blocs techniques de reprise** | BLOC 0 → BLOC 9 : dépendances réelles d'implémentation | §8 |

Le chantier **R21** (§7) n'est **pas** une quatrième couche : c'est un ensemble de corrections
qui répondent à des anomalies déjà inscrites dans A, B ou C. Il est donc cartographié, pas
juxtaposé.

---

## §2 — VOLUMÉTRIE MESURÉE DU DÉPÔT AU JALON `72f328f`

Mesures exécutées sur le dépôt, pas estimées :

| Indicateur | Valeur mesurée |
|---|---|
| Fichiers suivis par Git | **1 220** |
| Fichiers Dart dans `lib/` | **170** |
| Fichiers Kotlin dans `android/` | **9** |
| Fichiers de test Dart dans `test/` | **304** |
| Commits sur `main` | **419** |
| Commits du chantier R21 (`0168d3f..72f328f`) | **40** |
| Diff R21 global | **113 fichiers, +22 102 / −682** |
| Diff R21 sur `lib/` + `android/` | **30 fichiers, +7 757 / −569** |
| Diff R21 sur `test/` + `tool/` | **83 fichiers, +14 345 / −113** |
| Tests de la suite complète | **4 311 réussis, 0 échec** |
| `flutter analyze` | **0 erreur, 0 avertissement, 61 informations** |

**Points d'intégrité vérifiés au jalon :**

- `lib/services/ia_memory_models.dart` — **aucune modification** sur tout R21
  (`git diff --stat 0168d3f..HEAD` sur ce fichier = **vide**), SHA-256 `1b969167ad80fb4d…`.
  Ce fichier porte `IaPoidsAdaptatifs` et `SeuilsConfianceAdaptatifs` : **les 19 poids et les
  seuils de confiance sont donc intacts par construction**, pas par affirmation.
- `lib/services/elo_service.dart` — `_kFactor = 32.0` (l.869) **hors diff**.
- `mouvCote` — présent et inchangé dans `ia_memory_models.dart` (l.32, l.68).
- TOP3 — mécanisme de comptage inchangé dans `ia_memory_service.dart` (l.1258-1277).

**Observation à traiter, signalée sans correction** (l'intervention est documentaire) :
`android/build/reports/problems/problems-report.html` (663 lignes) a été **introduit par R21**
et est **versionné**. C'est un artefact de build, contraire à la règle d'exclusion de `build/`.
Voir §13, limite L-04. Aucune action n'a été prise : la décision appartient à l'utilisateur.

---

## §3 — DOMAINES À PROTECTION ABSOLUE

Toute intervention qui touche l'un de ces domaines est **interdite sans décision utilisateur
explicite, écrite et citée dans ce document**.

| # | Domaine protégé |
|---|---|
| P1 | Les **19 critères** : `forme, gains, record, cote, constance, victoires, discipline, distSpec, jockey, repos, hippo, entraineur, elo, terrain, divergence, poidsRel, progression, mouvCote, placeDepart` |
| P2 | Les **poids** (`IaPoidsAdaptatifs`, `ia_poids_v3`) et les **seuils de confiance** (`SeuilsConfianceAdaptatifs`) |
| P3 | La **descente de gradient** et le **momentum** |
| P4 | Le **TOP3** et son apprentissage |
| P5 | Les **matrices** et le **corpus d'apprentissage** |
| P6 | Les **mécanismes ELO** (formule, `_kFactor`, échelle) |
| P7 | Les **règles métier PMU** déjà validées |
| P8 | Les **calculs de gains** officiels |
| P9 | Les **règles de purge** déjà validées |

**Précision indispensable :** « protéger » ne signifie pas « ne jamais lire ». R21 a **lu** ces
domaines pour les vérifier, et n'a **modifié** aucun de leurs calculs. La seule suppression
exécutable de R21 dans `ia_memory_service.dart` est un `} catch (_) {}` remplacé par une capture
qui trace **sans changer les valeurs**.

---

## §4 — DÉCISIONS UTILISATEUR VALIDÉES — À CONSERVER SANS EXCEPTION

Chaque décision ci-dessous est **acquise**. Elle n'est pas rouverte par ce document.

### D1 — Protection de l'intelligence
Protection absolue des 19 critères, des poids, des seuils, du gradient, du momentum, du TOP3,
des matrices et du corpus d'apprentissage. **Aucune modification automatique.**

### D2 — Notifications de cotes
**Suppression de toutes les notifications exclusivement liées aux cotes.**
Conséquence directe et assumée : `verifierCotesChute()` a été **supprimée**. Elle ne doit
**jamais** être réintroduite (voir §9, point 3).

### D3 — Acquisition des cotes — conservée intégralement
Conservation de l'**acquisition** des cotes, du **suivi toutes les 3 minutes**, des
**historiques**, des **mouvements**, des **affichages** et de leur **exploitation par l'IA**.
La décision D2 ne porte **que** sur les notifications, pas sur la donnée ni sur son usage.

### D4 — Historiques de notifications
Les historiques de notifications sont **conservés**. Une remise en cause de livraison ne doit
jamais effacer l'historique (voir R21, §7).

### D5 — Gains officiels tardifs
Les règles des **gains officiels tardifs** déjà validées sont conservées.

### D6 — Décisions Accepter/Refuser
La **persistance** des décisions Accepter/Refuser est conservée.

### D7 — Règles PMU
Les règles PMU déjà validées sont conservées.

### D8 — Purge et rétention
- Purge à **90 jours** **uniquement** pour les pronostics **sans résultat officiel**.
- Conservation **sans limite de durée** des pronostics **avec résultat officiel**.

### D9 — Réseau
**Aucun contournement du HTTP 420.** L'acquisition est bloquée, pas contournée.

### D10 — Dépôt
Branche **`main` uniquement**. Pas de branche secondaire, pas de force-push.

### D11 — Environnement
Flutter, Dart, Android, Java **inchangés**.

### D12 — Décisions métier
**Aucune décision métier automatique non autorisée.**

### D13 — Garantie absolue sans perte ni doublon
**Techniquement impossible** — dit explicitement et accepté par l'utilisateur avec ses limites
résiduelles (source : `docs/CLOTURE_20261129.md` §3.5). Conséquence opérationnelle : devant
l'arbitrage « doublon réparable » vs « perte irréparable », **on préfère toujours le doublon
réparable**.

---

## §5 — CHANTIERS HISTORIQUES — INVENTAIRE AVEC PREUVES

Reconstitution à partir de l'historique Git réel. **Aucun de ces chantiers ne doit être rouvert.**

### §5.1 — Lot A6 et ses sous-lots

| Élément | Preuve |
|---|---|
| Objectif | Fiabiliser les arrivées officielles, les ex æquo, les débordements d'affichage 320 dp, et couvrir l'écran réel Mes Paris |
| Commits | `5fe2413` (fiabilisation arrivées officielles + ex æquo), `5ecea51` (tests P4/P5 + écran réel Mes Paris), `bf99f91` (suppression de 2 débordements 320 dp : countdown + badge IA), `0a0b299` (v10.87 A6-S : référence temporelle réelle du statut des courses), `252e721` (réseau simulé dans le harnais, 5 échecs résolus), `fee0fea` (R21 : blocages `a0_04`/`a0_05`/A6 résolus, harnais uniquement) |
| Statut | **TERMINÉ ET VALIDÉ** |
| Limite | `fee0fea` est une correction **de harnais**, pas de production. Ne pas en conclure un changement de comportement applicatif. |

### §5.2 — Chaîne des gains PMU : B-0 → B-4.7

Cette chaîne est le socle du calcul des gains officiels (domaine protégé P8). Elle a été
construite en lots successifs, **chacun sans branchement sur le lot suivant**.

| Lot | Objet | Commit | Statut |
|---|---|---|---|
| **B-0** | Socle de types purs pour les gains PMU — **aucun branchement** | `b485e19` | **TERMINÉ ET VALIDÉ** |
| **B-1** | Champs de gain PMU persistés — **stockage seul, aucun calcul** | `034dff4` | **TERMINÉ ET VALIDÉ** |
| **B-2** | Arrivée officielle structurée (groupes ex æquo + caractère définitif) | `67e70ad` | **TERMINÉ ET VALIDÉ** |
| **B-2 bis** | Conservation des ex æquo + affichage des rangs/badges officiels | `7854b43` | **TERMINÉ ET VALIDÉ** |
| **B-3** | Moteur **pur** de résolution des gains PMU | `6fb0e2c` | **TERMINÉ ET VALIDÉ** |
| **B-4.1** | Couche de passage pure API → moteur B-3 | `dd9538a` | **TERMINÉ ET VALIDÉ** |
| **B-4.2** | Validation du convertisseur existant, comblement de 2 trous de couverture | `fc8a3d1` | **TERMINÉ ET VALIDÉ** |
| **B-4.3** | `copyWith` sûr + enregistreur de verdict, **sans huitième champ** | `b4e2394` | **TERMINÉ ET VALIDÉ** |
| **B-4.4** | Verdict persisté sur `TrackedCourse`, décision B-4.3 extraite | `2695c5f` | **TERMINÉ ET VALIDÉ** |
| **B-4.5** | Verdict officiel branché, `reduce(MAX)` neutralisé, affichage structurel + tests de comportement (15 groupes, 82 tests) + protection Gagnant+Place (faux gain 180 EUR), harnais A6 ancré par contenu | `a18d545`, `a54d9af`, `df929a9` | **TERMINÉ ET VALIDÉ** |
| **B-4.6** | Diagnostic API, codes PMU, absence de rapports, verdicts, sauvegardes, concurrence, cas particuliers | `6307a51` | **TERMINÉ ET VALIDÉ** |
| **B-4.7** | Perte démontrée, variante du libellé joué, affichage du verdict indéterminé | `ed36f46` | **TERMINÉ ET VALIDÉ** |

**Preuve d'intégrité :** le commit `a63d737` (« BLOC 1 (t6e) — Best Bet : estimations honnêtes,
aucune cote inventée, cote Gagnant jamais dividende d'un Couple/Tiercé/Quarté/Quinté+ ») est le
raccordement final de cette chaîne : il interdit explicitement qu'une cote Gagnant serve de
dividende à un autre type de pari.

### §5.3 — B-5 et B5c — **TERMINÉ, NE PAS RÉINTRODUIRE**

| Élément | Preuve |
|---|---|
| Objectif | Stabilisation des resets, de la concurrence et des résultats IA |
| Commit | `4563110` — « B5c — Stabilisation reset, concurrence et résultats IA » |
| Couverture citée par `audit/RAPPORT_BLOC3.md` l.2993 | « B5/B5b/B5c — 100+ tests, cinq barrières de concurrence, un balayage dynamique, un `StateError` » |
| Statut | **TERMINÉ ET VALIDÉ** |

**Réserve honnête :** les étapes individuelles **1 à 7 de B5c ne sont pas documentées une par une**
dans un fichier de ce dépôt. L'existence de B5, B5b et B5c est prouvée par le commit `4563110`
et par la citation du rapport BLOC 3. La ventilation 1→7 provient du mandat utilisateur, pas d'un
document du dépôt : **elle est acceptée comme historique de travail, mais son détail par étape
n'est pas reconstituable ici**. Voir §13, limite L-01.

**Conséquence opérationnelle :** B5c ne figure **pas** dans les travaux restants (§10, §11).

### §5.4 — B1-T12 — gains officiels tardifs — **TERMINÉ**

Chaîne en 2 étapes et 11 commits, sur la **sécurisation du chemin d'écriture du gain officiel**.

| Étape | Objet | Commits |
|---|---|---|
| Étape 0 | Contribution financière G+P neutralisée dans les stats IA | `d340666` |
| Étape 1 | Gain manuel brut + liaison certaine entre les deux modèles | `05ab43f` |
| Étape 1 complément | Unicité des identifiants de ticket + liaison symétrique prouvée | `7d802ff` |
| Étape 2 / lot 2-A | Saisie manuelle du gain, virgule acceptée, persistée sur le ticket | `e468cc5` |
| Étape 2 / lot 2-B | Saisie numérique de la mise, `Slider` supprimé | `c2a6729` |
| Étape 2 / lot 2-C | Raccordement du gain durable (décision PMU, issue d'écriture nommée, vue unique) | `07e4619` |
| Étape 2 / lot 2-C | Tests du raccordement (132 verts) + correctif de preuve de persistance | `94e0d5a` |
| Étape 2 / lot 2-C | Propagation réelle du refus d'écriture (`_save`) + badge Gain gagné hors dépendance au verdict | `ff9b12a` |
| Étape 2 / lot 2-C | Dernier verrou : **écriture du verdict prouvée** | `274f0a5` |
| Étape 2 / lot 2-C | Raccordement des gains officiels tardifs (détection + conversion pure) | `4ab446d` |
| P1 | **Sécurisation complète** du chemin `enregistrerMontantOfficiel` | `412edba` |

**Statut : TERMINÉ ET VALIDÉ.** Ce chantier correspond à la décision **D5** (§4).

### §5.5 — V10 / T2 — **TERMINÉ, NE PAS RÉINTRODUIRE**

| Élément | Preuve |
|---|---|
| Objectif | Correction de la date réelle des étoiles premium + stabilité de la classification d'une course future au passage de minuit |
| Commits | `24a3bfc` — « V10/T2 A-2 — Correction date réelle des étoiles premium » ; `16610df` — « test(V10): stabilize future race classification across midnight » |
| Statut | **TERMINÉ ET VALIDÉ** |

**Conséquence opérationnelle :** V10/T2 ne figure **pas** dans les travaux restants.

### §5.6 — Chantier spécifique des poids IA

| Élément | Preuve |
|---|---|
| Défaut corrigé | `IaPoidsAdaptatifs.toJson()` n'écrivait pas `mouvCote` ni `placeDepart` : les critères 18 et 19 étaient **perdus à chaque sauvegarde** |
| Commit | `7654578` — « Fix v9.96 : `IaPoidsAdaptatifs.toJson()` — mouvCote et placeDepart désormais persistés dans `ia_poids_v3` » |
| Complément structurel | `56f0c6f` — « Fix v9.95 audit : 19 critères A→S complets dans toutes les maps de poids » |
| Statut | **TERMINÉ ET VALIDÉ** pour la persistance |
| Reprise par R21 | La **protection** des poids (D18) a été reprise par R21 sous un autre angle : préservation en cas de JSON illisible. Voir §7, ligne R21-D18 |

**Attention :** « 19 critères persistaient mal » est corrigé. « Les poids sont protégés contre
toute perte » ne l'était pas — c'est l'objet du journal `ia_poids_fautif_v1` (§7).

### §5.7 — Écrans et sous-chantiers d'interface

| Chantier | Objet | Preuve | Statut |
|---|---|---|---|
| **MesPariScreen** | Écran réel Mes Paris, couverture P4/P5 | `5ecea51` (A6 — tests complémentaires P4/P5 et écran réel Mes Paris) ; `bf99f91` (débordements 320 dp) | **TERMINÉ ET VALIDÉ** pour l'existence et la couverture de test. **Réserve :** l'audit BLOC 3 y mesure encore des défauts de datation (§6.3, A05/A29) — ce sont des anomalies **nouvelles**, pas une réouverture du chantier. |
| **IAStatScreen** | Statistiques IA — calendrier, paliers, précision par type | Chaîne `c7a15a4` → `8c8cf33` (≈ 25 commits v10.25 → v10.37 : calendrier, paliers OR, seuils éditables, `TypePariBadge`, backtesting par type, Kelly) | **TERMINÉ ET VALIDÉ** pour la construction. **Réserve majeure :** l'audit BLOC 2 mesure que des blocs de `IaTabStats` sont **fabriqués** (§6.2, BL2-A09) — anomalie **nouvelle** de contenu, pas de structure. |
| **Mode Sommeil** | Plage de sommeil, cache RAM, cohérence Kotlin/Dart | `ae7d7eb` (cache RAM remis à l'état initial par le reset), `f787df1` (famille reset, 7 fichiers) | **TERMINÉ** pour R21. **Réserve :** BL3-A11 mesure que le contrôle était inerte — voir §6.3. |
| **Favoris / heure** | Bombe à retardement temporelle sur les favoris | `0f34edd` — « `r21_heure_favoris` 7/1 → 8/8 : une BOMBE À RETARDEMENT temporelle, pas une régression » | **TERMINÉ ET VALIDÉ** (R21) |

### §5.8 — Chantiers antérieurs clos cités par `docs/CLOTURE_20261129.md` §3.4

Ces huit points sont **clos et ne doivent pas être rouverts** :

1. Correction de l'identité du cheval au décodage (`_adapters`, `identifiants.dart`).
2. Correction du défaut `robe`, du repli par nom, de l'année de course ≠ naissance.
3. Producteurs des tables `chevaux` / `entites_nommees`.
4. Non-fuite temporelle publication/acquisition (commit `3f4c1e2`).
5. Chaîne DATAHIPPIQUE prouvée, `loadEquidiaPronostics` raccordé (`c7e96e1`, `2eaaf37`).
6. Fuseau Europe/Paris avec règle DST réelle, plus aucun décalage constant (`4399f5e`).
7. M7-a : non-déterminisme mesuré, mécanisme identifié (`docs/M7A_ETAT_REEL.md`).
8. Contrôle d'identité PMU exercé par le chemin réel + reproduction du changement de journée
   (`4fd59b3`, 5 + 2 tests).

**Point 7 — précision importante :** M7-a est **mesuré et documenté**, mais le correctif n'est
**pas implémenté** (`docs/M7A_ETAT_REEL.md` §4 : « Pourquoi le correctif n'est PAS implémenté »).
Statut réel : **STATUT NON DOCUMENTÉ** quant à la décision de le corriger → voir §10, chantier 24.

---

## §6 — LES TROIS GRANDS BLOCS DE L'AUDIT INITIAL

Structure **conservée à l'identique**. Aucune référence d'origine n'est supprimée.

**Décompte consolidé** (source `audit/SYNTHESE_TROIS_BLOCS.md`) :
**92 numéros · 91 identifiants distincts · 88 anomalies distinctes** après rapprochement par
cause technique, sans double comptage.

### §6.1 — BLOC 1 — Intelligence et performances — **CLOS, NE PAS ROUVRIR**

- **Périmètre :** 20 anomalies, `BL1-A01 → BL1-A20`, **20 réellement nouvelles**.
- **Rapports :** `audit/RAPPORT_FINAL_BLOC1.md` (1 102 lignes), `audit/RAPPORT_CONSOLIDE_BLOC1.md`
  (619 lignes).
- **Point de départ de la clôture :** `fd8348e`. 3 échecs corrigés **à la racine**.
- **Mesure de clôture :** `+3308: All tests passed!` `EXIT=0` · **0 erreur, 29 avertissements,
  500 issues** · 19 fichiers · **+1 581 / −100** · aucun push, aucune branche, aucune APK.
- **Statut : TERMINÉ ET VALIDÉ.** Clôturé et sauvegardé sur GitHub.

**Statuts par anomalie obtenus dans le rapport de clôture** (CT = corrigé et testé,
DU = décision utilisateur requise, DM = documenté) :

| ID | Statut | Commits / précision |
|---|---|---|
| A01 | CT | `f764f1f`, `a439ec6` |
| A02 | CT | `643af65`, `6ed12d1`, `1ec25ac`, `8f54344` — **9 consommateurs** de `cascadeRecommandation` |
| A03 | CT | — |
| A04 | DU | Décision utilisateur |
| A05 | CT | `f764f1f` |
| A06 | DU | Décision utilisateur |
| A07 | DM | Documenté |
| A08 | CT | **Documentation seule**, valeur 50 **inchangée** |
| A09 | CT | — |
| A10 | CT | — |
| A11 | CT | — |
| A12 | CT | — |
| A13 | CT | — |
| A14 | CT | — |
| A15 | DU | Décision utilisateur |
| A16 | DU | Décision utilisateur |
| A17 | DU | Décision utilisateur — **ne pas reconnecter** |
| A18 | DM | **Non supprimé** |
| A19 | CT | — |
| A20 | DM | Documenté |

**Conformité de clôture vérifiée :** aucune valeur protégée modifiée, aucune assertion affaiblie.

**Preuve négative à retenir** (`audit/RAPPORT_FINAL_BLOC1.md`) : la **cartographie automatique
des références a ÉCHOUÉ** (`findElementReferences` n'émet jamais `search.results`). Le fichier
`carto.json` (3,7 Mo, `refs: []` sur 10 489/10 489 éléments) est **INVALIDE** et a été exclu.
Il ne doit **jamais** servir de base à une décision.

### §6.2 — BLOC 2 — Analyse, statistiques et outils de contrôle

- **Périmètre :** 22 anomalies, `BL2-A01 → BL2-A22`, dont **19 réellement nouvelles**
  (3 recoupements avec le BLOC 1 : A06→BL1-A09, A12→BL1-A11, A13→BL1-A06).
- **Rapport :** `audit/RAPPORT_BLOC2.md` (1 358 lignes).
- **Répartition mesurée :** CRITIQUE **2** · ÉLEVÉE **5** · MOYENNE **9** · FAIBLE **6**.
- **Constat de sûreté majeur :** aucune anomalie BLOC 2 n'entraîne de perte de données ni de
  corruption d'apprentissage. Le Laboratoire, l'IA interactive et le ROI/Value **n'écrivent rien**.
  Le seul écrivain du BLOC 2 est `IaTabBacktesting` (`conseils_*`, déjà connu sous BL1-A13).

**Anomalies BL2 et rattachements BLOC 3** (les rattachements sont ceux fixés par
`audit/RAPPORT_BLOC3.md` §21.3 — ils ne sont pas de mon invention) :

| ID | Gravité | Objet | BL3 rattaché | Statut |
|---|---|---|---|---|
| BL2-A01 | Faible | Boutons ± contournent la borne 0.50–2.00 | — | **À RÉALISER** |
| BL2-A02 | Élevée | Deux échelles de score : moyenne pondérée ≠ `_normaliserScores` ⇒ Δ gonflé | — | **À RÉALISER** |
| BL2-A03 | Élevée | Aucun Δ nul à multiplicateurs 1.00 ⇒ Laboratoire non témoin neutre | — | **À RÉALISER** (une seule correction avec A02) |
| BL2-A04 | Moyenne | Pas de séparation apprentissage/évaluation, pas de divulgation | — | **À RÉALISER** |
| BL2-A05 | Faible | `labo_ia_etat_v1` absent de la sauvegarde | — | **À RÉALISER** |
| BL2-A06 | Élevée | Profondeur annoncée > réelle (600 fiches) sur 8 outils | **A03, A04, A06** | **À RÉALISER** |
| BL2-A07 | Moyenne | 5 critères déclarés inactifs en dur, dont 2 au motif **faux** (`pd`, `rp` alimentés) | — | **À RÉALISER** |
| BL2-A08 | Moyenne | Deux `_scoreConfiance`, écart jusqu'à 15 pts | — | **À RÉALISER** |
| **BL2-A09** | **CRITIQUE / P0** | **8 blocs de statistiques fabriqués**, « +43 % », identiques pour tous | **A01, A02** | **À RÉALISER** |
| BL2-A10 | Faible | Table dupliquée `// ignore: unused_field` | — | **À RÉALISER** |
| BL2-A11 | Moyenne | `score == 50.0` pris pour un fallback ⇒ peut déclarer mort un critère vivant | — | **À RÉALISER** |
| **BL2-A12** | **CRITIQUE / P0** | `retours += coteFavori` pour les 7 types ⇒ **ROI faux**, contourne la chaîne financière | **A01, A02** | **À RÉALISER** — **dépend de BL2-A19** |
| BL2-A13 | Moyenne | Pourcentages fabriqués propagés + 2ᵉ référentiel 0.25 vs 0.32 | **A01, A02** | **À RÉALISER** |
| BL2-A14 | Élevée | 5 définitions concurrentes du « taux de réussite » | **A01, A02** | **À RÉALISER** |
| BL2-A15 | Moyenne | 4 champs narratifs figés ⇒ branches et templates morts | — | **À RÉALISER** |
| BL2-A16 | Moyenne | 3 fichiers inaccessibles : `stats_screen` (273 l.), `comparaison_screen` (1 197 l.), `ia_tab_algo_conseils` (488 l.) — **0 import** | — | **EN ATTENTE DE DÉCISION UTILISATEUR** (réactiver ou supprimer ?) |
| BL2-A17 | Moyenne | Deux onglets de diagnostic appliquent des règles différentes au même objet | — | **À RÉALISER** |
| BL2-A18 | Moyenne | `IaAuditCacheService` : validité par égalité de compteur ⇒ cache périmé servi | — | **À RÉALISER** |
| **BL2-A19** | **Élevée / BLOQUANT** | Le test `A4-4-T9` **verrouille** BL2-A12 comme règle attendue ⇒ **bloque la correction** | — | **EN ATTENTE DE DÉCISION UTILISATEUR** |
| BL2-A20 | Faible | `SimulationParams.reset()` jamais appelé | **A28, A43** | **À RÉALISER** |
| BL2-A21 | Faible | `IaPersonalityService.messageMatin` : 1 seul appelant interne | — | **À RÉALISER** |
| BL2-A22 | Faible | `RoiValueService._filtrer` : fenêtre rétrécissante, filtres non persistés | — | **À RÉALISER** |

**Point bloquant à comprendre avant d'agir :** `BL2-A19` **doit** être tranché par l'utilisateur
**avant** `BL2-A12`. Corriger BL2-A12 sans réécrire `A4-4-T9` rendrait la suite rouge — donc
« corriger » reviendrait à casser un test qui affirme aujourd'hui le contraire. **Aucune
contraction de test n'a été faite et ne sera faite sans accord.**

**Aucune correction BLOC 2 n'a été engagée à ce jour.** BLOC 2 est un audit **livré**, pas un
audit **corrigé**. C'est la distinction que ce document maintient partout.

### §6.3 — BLOC 3 — Fonctionnement général et intégration

- **Périmètre :** 50 numéros, `BL3-A01 → BL3-A50`. **A20 fusionné** dans A19 (conséquence) ⇒
  **49 anomalies distinctes**.
- **Rapport :** `audit/RAPPORT_BLOC3.md` (3 847 lignes).
- **Répartition mesurée :** CRITIQUE **2** (A22, A26) · HAUTE **5** (A05, A21, A29, A31, A32) ·
  MOYENNE **22** · FAIBLE **20** · fusionné **1** (A20).

**Les 9 familles transversales** — une cause, plusieurs sites (source : `SYNTHESE_TROIS_BLOCS.md`) :

| Famille | Défaut | Sites / IDs |
|---|---|---|
| **F1** | Clé de course sans date | 7 sites — A05, A29, A35, A37 |
| **F2** | Critère IA neutralisé | A22, A23, A24 |
| **F3** | 7 barèmes concurrents | A26, A27 |
| **F4** | Paramètre UI sans effet | 12 constats — A07→A18 |
| **F5** | Préfixe `flutter.` ignoré | 6 canaux — A32 |
| **F6** | Double moteur de notification | A31, A34 |
| **F7** | Validation d'entrée absente | A40, A41, A42 |
| **F8** | Fonction sans appelant | A28, A43 |
| **F9** | Conversion temporelle non centralisée | A45, A46, A47 |

**Les 6 défauts P0 du BLOC 3, par rang de priorité absolue :**

| Rang | ID | Défaut | Conséquence mesurée |
|---|---|---|---|
| 1 | **A22** | Ancre produite (`$numOfficiel$numOrdre`) ≠ ancre attendue par le critère R | **Critère R neutralisé en permanence** (6 % du score) |
| 2 | **A26** | 7 barèmes concurrents, 4 figés | La recommandation **affichée** n'est pas celle **enregistrée** |
| 3 | **A05 / A29** | Clé de course sans date | **Un pari d'hier peut être réglé par la course d'aujourd'hui** |
| 4 | **A32** | 6 canaux natifs violent le préfixe `flutter.` | 3 fonctionnalités d'arrière-plan **inertes** |
| 5 | **A31** | 17 champs d'`AlertConfig` ignorés en arrière-plan | L'utilisateur reçoit des alertes qu'il a désactivées |
| 6 | **A21** | Panne réseau présentée comme « aucune course » | L'utilisateur croit qu'il n'y a pas de course |

**Registre des 50 anomalies BL3 avec statut réel post-R21 :**

| ID | Gravité | Intitulé court | R21 ? | Statut actuel |
|---|---|---|---|---|
| A01 | MOYENNE | Incohérences page d'accueil (recommandation vs affichage) | Non | **À RÉALISER** |
| A02 | MOYENNE | Barème d'accueil divergent du moteur | Non | **À RÉALISER** |
| A03 | FAIBLE | Compteur d'accueil non raccordé à la donnée réelle | Non | **À RÉALISER** |
| A04 | FAIBLE | État vide non distingué de l'erreur réseau | Non | **À RÉALISER** |
| **A05** | **HAUTE / P0** | Corrélations de course sans date : mauvais ticket réglé | Non | **À RÉALISER** |
| A06 | FAIBLE | Rafraîchissement d'accueil sans retour d'état | Non | **À RÉALISER** |
| A07…A18 | MOY./FAIBLE | Paramètres du Profil sans effet réel (12 constats distincts) | **Partiel** | **PARTIELLEMENT RÉALISÉ** — R21 a corrigé le cas « mode Sommeil » (A11) et la famille reset (7 fichiers, `f787df1`, `ae7d7eb`). **Les 11 autres constats restent À RÉALISER.** |
| A11 | FAIBLE | Mode Sommeil : contrôle inerte, texte de promesse faux | **Oui** | **TERMINÉ TECHNIQUEMENT** — cache RAM + plage + cohérence Kotlin (`ae7d7eb`, `f787df1`, tests `r21_mode_sommeil_*`, `r21_t6_sommeil_reset`). Validation Android restante. |
| A19 | MOYENNE | Deux instances de `ProgrammeScreen` simultanées | Non | **À RÉALISER** |
| A20 | — | *(fusionné dans A19, non compté)* | — | — |
| **A21** | **HAUTE / P0** | Panne réseau présentée comme « aucune course aujourd'hui » | Non | **À RÉALISER** |
| **A22** | **CRITIQUE / P0** | Ancre produite ≠ attendue : **critère R neutralisé** | Non | **À RÉALISER** |
| A23 | MOYENNE | Terrain figé à « Pelouse » : critère Terrain neutralisé | Non | **À RÉALISER** — mesuré : `score ≠ 50` sur **0/452** partants |
| A24 | MOYENNE | Catégorie vide : ajustement Handicap/Réclamer inopérant | Non | **À RÉALISER** |
| A25 | FAIBLE | Pronostic ZT jamais alimenté : 3 affichages morts | Non | **À RÉALISER** |
| **A26** | **CRITIQUE / P0** | Sept barèmes concurrents dont 4 figés | Non | **À RÉALISER** |
| A27 | MOYENNE | `BestBetEngine` (587 l.) jamais exécuté ; `FusionConfig` seconde identité de classe | Non | **À RÉALISER** |
| A28 | FAIBLE | `updateFromOpportunities` = stub qui journalise | Non | **À RÉALISER** |
| **A29** | **HAUTE / P0** | « Analyser » applique le verdict à tous les paris R/C, sans date | Non | **À RÉALISER** |
| A30 | MOYENNE | `PmuProvider` charge un 2ᵉ programme PMU en parallèle | Non | **À RÉALISER** |
| **A31** | **HAUTE / P0** | 17 champs d'`AlertConfig` non respectés hors premier plan | **Partiel** | **PARTIELLEMENT RÉALISÉ** — R21 a tracé les 8 états par tâche (`a536d78`) mais **n'a pas** fait lire les 17 champs. Reste **À RÉALISER**. |
| **A32** | **HAUTE / P0** | 6 canaux sur 6 violent le préfixe `flutter.` : 3 fonctions inertes | **Oui** | **TERMINÉ TECHNIQUEMENT** — `PrefsFlutter.kt` (nouveau), `HippiqueWorker.kt` corrigé (`66cef8c`), `r21_migration_prefixe` 9/9, `r20_prefixe_pending_notifs`, `Preuve_kotlin/CanauxQuatreConfigurations` (450 l.). Validation Android restante. |
| A33 | MOYENNE | Vibration non désactivable, figée à la création des canaux | **Partiel** | **PARTIELLEMENT RÉALISÉ** — preuves Kotlin produites (`CanauxQuatreConfigurations.kt`), **décision utilisateur sur les 28 canaux toujours en attente** (§8, BLOC 0). |
| A34 | MOYENNE | Triples notifications Dart + Kotlin | **Oui** | **TERMINÉ TECHNIQUEMENT** — propriétaire natif unique de la file (`aecbfca`, `a084dc8`), `r21_t7_proprietaire_natif_test`. Validation Android restante. |
| A35 | MOYENNE | Deep-link par sous-chaîne sans date (F1, site 6) | Non | **À RÉALISER** — **dépend de A05** |
| A36 | MOYENNE | Gains tardifs sans worker natif : premier plan obligatoire | Non | **À RÉALISER** |
| A37 | FAIBLE | `_equidiaCache` : seul cache sans purge ni `dispose()` | Non | **À RÉALISER** |
| A38 | FAIBLE | Commentaire contredisant 4 `.ignore()`, erreurs invisibles | **Partiel** | **PARTIELLEMENT RÉALISÉ** — `8ce5754` (dernier `catch` muet de `coursePasseFiltre` tracé). Les 4 `.ignore()` ne sont pas tous traités. |
| A39 | FAIBLE | Diagnostic `DateTime(2026,5,21)` en chemin de production | Non | **À RÉALISER** |
| A40 | MOYENNE | Import sans somme de contrôle ; `backupVer` jamais comparé | **Partiel** | **PARTIELLEMENT RÉALISÉ** — `backup_service.dart` retravaillé (+288 lignes), périmètres complétés (`d2f3eba`, `f092ddd`). La somme de contrôle **n'est pas** ajoutée. |
| A41 | MOYENNE | 3 groupes absents d'`ImportResult` | **Partiel** | **PARTIELLEMENT RÉALISÉ** — périmètre complété, `ImportResult` non modifié. |
| A42 | MOYENNE | 5 booléens de setters ignorés ⇒ restauration réputée réussie | Non | **À RÉALISER** |
| A43 | MOYENNE | `reinitialiserComplet` : 1 occurrence `lib/`, 130+ dans `test/` | Non | **À RÉALISER** |
| A44 | FAIBLE | `clearAllPredictions` hors barrière, booléen ignoré | Non | **À RÉALISER** |
| A45 | MOYENNE | 3 formats de date, aucune conversion centralisée | Non | **À RÉALISER** — **dépend de A05/A29** |
| A46 | MOYENNE | Widget : seul horodatage sans `.toLocal()` | Non | **À RÉALISER** |
| A47 | FAIBLE | Sentinelle 2000 en contradiction avec la purge 90 j | Non | **À RÉALISER** |
| A48 | FAIBLE | Aucune config R8/ProGuard | Non | **À RÉALISER** |
| A49 | FAIBLE | 3 fichiers `.bak` versionnés | **Non** | **À RÉALISER** — **toujours présents** : `android/app/build.gradle.kts.bak`, `AndroidManifest.xml.bak`, `RacePredictorWidget.kt.bak` (vérifié au jalon) |
| A50 | MOYENNE | `USE_EXACT_ALARM` sans usage démontré | Non | **À RÉALISER** |

**Corrections BLOC 3 rattachées au chantier BLOC 1** (décision de non-duplication déjà fixée) :
A22, A23, A24, A26, A27 → **corrigées une seule fois, dans le chantier BLOC 1**.

**Corrections BLOC 3 rattachées au chantier BLOC 2** : A01, A02, A03, A04, A06, A28, A39, A43.

**Tout le reste** est rattaché au chantier BLOC 3 : A05, A07–A18, A19, A21, A29, A30, A31,
A32, A33, A34, A35, A36, A37, A38, A40, A41, A42, A44, A45, A46, A47, A48, A49, A50.

**Dépendances à respecter impérativement entre les trois chantiers :**

```
CHANTIER 1 (IA)      A22 ──► fournit une ancre normalisée
   │
   ▼
CHANTIER 2 (Analyse) consomme les scores du chantier 1
   A01/A02 dépendent de A26 (barème unique) : corriger A26 AVANT A01/A02
   │
   ▼
CHANTIER 3 (Intégration) consomme les données des chantiers 1 et 2
   A05/A29 dépendent de A30 (source de vérité unique du programme)
   A45/A46 dépendent de A05/A29 (une seule datation)
   A40/A41/A42 dépendent de A43 (quelle réinitialisation est exposée ?)
```

**Corrections à ne surtout pas appliquer sans précaution** (source `RAPPORT_BLOC3.md` §20.5) :

- **A22** : corriger **le raccordement des données uniquement**. **Ne pas** toucher la formule
  du critère R, son poids (`mouvCote: 0.06`), ni les scores historiques. Un recalcul rétroactif
  **corromprait l'apprentissage**.
- **A26** : distinguer quatre incidences avant toute action — (a) recommandation affichée,
  (b) type de pari enregistré, (c) statistiques, (d) apprentissage effectif.
  **Aucune corruption de l'apprentissage n'est prouvée : ne pas l'affirmer.**
- **A05 / A29** : ajouter la date au raccordement, **sans** réécrire les clés historiques
  persistées.

### §6.4 — Ce que l'audit n'a PAS prouvé

À conserver comme limite permanente (source `SYNTHESE_TROIS_BLOCS.md` §5) :

- Aucun calcul n'a été **exécuté** pour le BLOC 2 : Laboratoire, ROI/Value, 4 onglets d'audit et
  moteur narratif sont analysés par **lecture**, pas par exécution.
- « 0 import » / « grep vide » **ne prouvent pas** l'absence d'usage dynamique
  (`Function.apply`, réflexion, code généré).
- Le **manifeste Android fusionné** n'est pas lisible sans build : `android:process` est absent
  du manifeste source, ce qui ne prouve rien sur le fusionné.
- Aucun comportement **Android réel** n'a été observé : ni Worker, ni `WorkManager`, ni
  notification système, ni canal.
- La cartographie automatique des références du BLOC 1 est **invalide** (§6.1).

---

## §7 — CHANTIER R21 — INTÉGRATION COMPLÈTE ET CARTOGRAPHIE

**R21 n'est pas un chantier indépendant.** Ses corrections répondent à des anomalies déjà
inscrites dans les blocs ci-dessus. Ce paragraphe les cartographie, il ne les ajoute pas.

### §7.1 — Mesure finale de R21

| Indicateur | Valeur |
|---|---|
| Commits | **40** (`0168d3f..72f328f`) |
| Tests | **4 311 réussis, 0 échec** |
| `flutter analyze` | **0 erreur, 0 avertissement, 61 informations** |
| Fichiers créés en `test/` | **31** |
| Fichiers créés en `lib/` + `android/` | **14** (dont 1 artefact, §2) |
| Fichiers modifiés en `lib/` + `android/` | **15** |
| SHA final | `72f328f7eabb4550d3d006ffebe29aee3a058c38` |

### §7.2 — Cartographie R21 → bloc / anomalie / point hors bloc

Chaque ligne indique **à quoi** la correction répond. Aucune correction n'est orpheline.

| # | Commit | Correction | Répond à | Statut |
|---|---|---|---|---|
| 1 | `c5c9bb2` | Surveillance ELO dynamique intégrée + 35 tests chaîne réelle + journal `ia_poids_fautif_v1` | BLOC 2 (D18 / préservation) | **TERMINÉ TECHNIQUEMENT** |
| 2 | `dcf557e` | Audit arrière-plan ELO mesuré — **aucune suppression Kotlin** car la condition §4 n'était pas remplie | BLOC 4 (notifications) | **TERMINÉ** (mesure) |
| 3 | `d75effa` | 3 anomalies de **production** corrigées et prouvées (12 tests) | BLOC 10 / §10 du mandat R21 | **TERMINÉ TECHNIQUEMENT** |
| 4 | `c1a0eae` | Étude d'impact A/B/C + prototype C compilé | BLOC 0 (canaux) — **prototype seulement** | **PARTIELLEMENT RÉALISÉ** — le prototype n'est **pas** intégré |
| 5 | `66cef8c` | 3 défauts de **lecture native** corrigés (13 tests) | **BL3-A32** (préfixe `flutter.`) | **TERMINÉ TECHNIQUEMENT** |
| 6 | `4d0acce` | Contrat de données Flutter↔Kotlin (document de référence, 546 l.) | BLOC 10 — documentaire | **TERMINÉ** |
| 7 | `8ce5754` | Dernier `catch` muet de `coursePasseFiltre` tracé | **BL3-A38** | **PARTIELLEMENT RÉALISÉ** |
| 8 | `4661ba6` | File de notifications sécurisée + widget qualifié | **BL3-A34**, BLOC 4 | **TERMINÉ TECHNIQUEMENT** |
| 9 | `6ea0a54` | C1b : relecture avant réécriture dans le Worker (+7 tests miroirs) | BLOC 5 (écritures) | **TERMINÉ TECHNIQUEMENT** |
| 10 | `b0e9b38` | 2 régressions résolues : périmètre reset incomplet + test R01c-H renforcé | BLOC 10 / reset | **TERMINÉ** |
| 11 | `f092ddd` | Widget natif entre au périmètre de reset + commentaire D18 corrigé | **BL3-A07→A18** (famille reset) | **TERMINÉ** |
| 12 | `a536d78` | Traçabilité du Worker : 8 états par tâche, 1 ligne de log par cycle | **BL3-A31** (partiel) | **PARTIELLEMENT RÉALISÉ** |
| 13 | `15730fa` | 2 anomalies D18 + C1a migration sérialisée + sonde de mesure | BLOC 2 (D18) | **TERMINÉ TECHNIQUEMENT** |
| 14 | `ae7d7eb` | Mode Sommeil : cache RAM remis à l'état initial par le reset | **BL3-A11** | **TERMINÉ TECHNIQUEMENT** |
| 15 | `d2f3eba` | `ia_rapport_hebdo_v1` au périmètre + garde-fou d'exhaustivité | **BL3-A40/A41** (périmètre) | **PARTIELLEMENT RÉALISÉ** |
| 16 | `aecbfca` | **Propriétaire natif unique** de la file de notifications | **BL3-A34** | **TERMINÉ TECHNIQUEMENT** |
| 17 | `be516e4` | Aucune perte silencieuse : identifiant de dédup non brûlé avant persistance | BLOC 4 / R21 §2 | **TERMINÉ TECHNIQUEMENT** |
| 18 | `4072f22` | Harnais JVM : **73 assertions sur le composant Kotlin RÉEL** | BLOC 8 (mesures) | **TERMINÉ** (harnais) |
| 19 | `a084dc8` | Contrat documentaire aligné sur l'architecture en vigueur | BLOC 10 — documentaire | **TERMINÉ** |
| 20 | `5e173b0` | `resultat_officiel_pending_v1` : mécanisme mort démontré, **motif mensonger corrigé** | BLOC 4bis (statuts PMU) | **TERMINÉ** |
| 21 | `59faad3` | Inventaire exhaustif des **44 opérations** + anomalie de transaction **MESURÉE** | BLOC 5 (A3) | **TERMINÉ** (mesure) |
| 22 | `ec52120` | **Correction** du défaut transactionnel de `DepotSqlite` | BLOC 5 (A3) | **TERMINÉ TECHNIQUEMENT** |
| 23 | `6e58acd` | Ne pas confondre « en mémoire » et « persisté » — fausse vérification retirée | BLOC 7 (journal de reprise) | **TERMINÉ** |
| 24 | `dbadada` | `reload()` **inexistant** : méthode inventée retirée, garde d'incertitude réelle, garde-fou de compilation contre le vrai `android.jar` | BLOC 3 (D18) | **TERMINÉ** |
| 25 | `fee0fea` | Blocages `a0_04`/`a0_05`/A6 résolus — **harnais uniquement** + régression Kotlin corrigée | §5.1 (A6) | **TERMINÉ** (harnais) |
| 26 | `17f9f58` | Double de canal : liaison de test garantie + mode « réfléchit le stockage » | BLOC 8 (testabilité) | **TERMINÉ** |
| 27 | `f787df1` | Famille reset : **une seule cause, sept fichiers** | **BL3-A07→A18** | **TERMINÉ TECHNIQUEMENT** |
| 28 | `053a2a3` | B2-A résolu : cause démontrée par **réduction minimale** | BLOC 2 | **TERMINÉ** |
| 29 | `2b31645` | Reclassement des fichiers dits bloqués : **deux causes, pas dix** | BLOC 8 | **TERMINÉ** (mesure) |
| 30 | `4cf238e` | `a0_06` (cas B) et `a4_lot2` (cas B) : deux causes distinctes, **aucune assertion affaiblie** | BLOC 8 | **TERMINÉ** |
| 31 | `58e14f4` | Groupe 1 (reset) : `v5_backup` 17/17, `l0_arrivee` 22/22, `l0_correctifs` 24/24 | BLOC 10 | **TERMINÉ** |
| 32 | `5712cb6` | `r21_migration_prefixe` 9/9 + **correction d'une INFIDÉLITÉ de mon propre double** | **BL3-A32** | **TERMINÉ** |
| 33 | `0f34edd` | `r21_heure_favoris` 7/1 → 8/8 : **bombe à retardement temporelle**, pas une régression | BLOC 10 | **TERMINÉ** |
| 34 | `76cacc4` | **ANOMALIE DE PRODUCTION** : l'identifiant de dédup consommé n'était **JAMAIS** persisté | BLOC 4 / R21 §2 | **TERMINÉ TECHNIQUEMENT** |
| 35 | `cedfcf6` | Cohérence historique / déduplication : **fenêtre de perte mesurée et fermée** | BLOC 4 | **TERMINÉ TECHNIQUEMENT** |
| 36 | `d6f78c7` | `r21_section4` 0/4 → 10/10 : **course mesurée** (2 appels), puis fermée | BLOC 4 | **TERMINÉ** |
| 37 | `bf9c997` | **Trois responsabilités séparées** : historique / réservation / confirmation | BLOC 4 | **TERMINÉ TECHNIQUEMENT** |
| 38 | `1c7c712` | `r21_d18_preservation_poids` 3/10 → 10/10 : **mes assertions étaient fausses**, pas la production | BLOC 2 (D18) | **TERMINÉ** |
| 39 | `ed1ceee` | `r21_elo_chaine_reelle` 33/35 → 35/35 : **les deux échecs étaient deux voies de remise ABSENTES** | BLOC 2 / ELO | **TERMINÉ** |
| 40 | `72f328f` | Finalisation : 65 issues (**4 AVERTISSEMENTS**) → 61 issues (**0 avertissement**) | Hygiène d'analyse | **TERMINÉ** |

### §7.3 — Trois auto-corrections à retenir de R21

Elles sont documentées parce qu'elles montrent **comment** une conclusion fausse a été détectée
et corrigée. Ce sont des faits, pas des excuses.

**A. « 0 erreur, 0 avertissement » était faux.**
Mon `grep '^\s+(error|warning) •'` exigeait une indentation, mais `flutter analyze` écrit les
avertissements **en colonne 0**. Le comptage renvoyait donc silencieusement 0. État réel :
**65 issues = 61 infos + 4 avertissements**, les 4 dans des fichiers **créés par R21**.
Correction : 3 constantes mortes supprimées, 1 `@override` erroné supprimé (méthode **conservée**).
Résultat : **0 erreur, 0 avertissement, 61 infos**. Les 61 infos restantes sont **réellement**
préexistantes (`tool/m_dateiso.dart` 15, `tool/m_cles.dart` 13, inchangés ; 33 dans des tests R21).

**B. `r21_d18_preservation_poids` 3/10 : la production n'était pas fautive.**
`c5c9bb2` a introduit la production **et** le test ensemble ; `encoderPreservation` produisait
déjà une liste JSON à ce commit ; `git diff c5c9bb2 HEAD -- <fichier de test>` est **VIDE**.
Conclusion mesurée : **le test n'a jamais pu passer** — il vérifiait une *forme de stockage*, pas
la garantie d'exactitude octet par octet de son propre titre. Les assertions ont été adaptées
pour lire le journal **via le décodeur de production** et **renforcées** par une identité SHA-256.
Discriminance prouvée : injecter `if (false)` avant l'écriture de préservation reproduit
exactement +3 / −7.

**C. `r21_elo_chaine_reelle` 33/35 : deux voies de remise étaient ABSENTES du harnais.**
Ni gestionnaire de canal, ni propriétaire de fichier ⇒ le verdict valait toujours `false`,
l'identifiant n'était jamais consommé, le fichier jamais écrit. Ajout du double de fichier
partagé : **zéro assertion modifiée**. Discriminance prouvée par deux injections indépendantes
(`return false` → C7-2 échoue ; `entreeEnfilee = null` → C7-3 échoue).

### §7.4 — Le point de production le plus important de R21 : `priseEnCharge`

**Sémantique exacte** — et elle ne doit jamais être surinterprétée :

> « au moins une voie de remise a **PRIS EN CHARGE** cette notification »
> = émission native confirmée **OU** entrée réellement persistée dans le fichier du Worker.

Elle ne prétend **pas** que l'utilisateur a reçu, vu ou entendu la notification.

**Trois responsabilités séparées** (commit `bf9c997`) :

| # | Responsabilité | Support | Comportement en cas d'échec |
|---|---|---|---|
| 1 | **HISTORIQUE** | `_alerts` | **jamais vidé** |
| 2 | **RÉSERVATION** | `_reservations` — **en mémoire seulement, jamais persistée** | libérée |
| 3 | **CONFIRMATION DURABLE** | `_sentAlertIds` + `_alerts[].priseEnCharge` | `priseEnCharge = false`, historique conservé |

**Pourquoi la réservation n'est PAS persistée :** persister écrirait « consommé » **avant** de
savoir si quoi que ce soit porte la notification ⇒ **perte certaine** en cas d'interruption
brutale. Conformément à **D13**, on préfère un **doublon réparable** à une **perte irréparable**.

**Pourquoi le défaut de `priseEnCharge` est `true` :** un défaut `false` rouvre la fenêtre
asynchrone que `cedfcf6` avait fermée — mesuré : `f6` P5.7 `Expected: <1>` / `Actual: <2>`.
`toJson` n'écrit la clé **que** si elle vaut `false` ⇒ JSON du cas normal **identique octet par
octet** à l'ancien format. `fromJson` fait `?? true`.

**Verdict de `_sendNativeNotification` :** `emissionConfirmee || entreeEnfilee != null`.
Une émission refusée **seule** ne vaut pas perte : si le FICHIER a accepté l'entrée, le Worker
la traitera et la consommation est légitime. **La perte réelle exige que LES DEUX voies
échouent.** C'est le cœur de la correction.

**Rappel de contrat :** `_addAlert` est **SYNCHRONE** (ses appelants en dépendent). L'émission
n'est pas attendue ; le verdict de consommation vit dans la continuation `.then(...)`.

### §7.5 — Réserves R21 déclarées, non refermées

1. **Rien n'est prouvé sur un appareil Android réel.** Ni Worker, ni `WorkManager`, ni
   notification système, ni canal n'ont été exécutés. Tous les statuts « TERMINÉ TECHNIQUEMENT »
   s'arrêtent là.
2. `surveillance_elo_*`, `mode_sommeil.dart`, `data_refresh_service.dart` n'ont pas été lus ligne
   à ligne (ajouts purs, **0 suppression**).
3. Les 40 commits R21 conservent leurs auteurs d'origine (pas de réécriture).
4. L'artefact de build versionné (§2, L-04) n'a pas été traité.

---

## §8 — LES DIX BLOCS TECHNIQUES DE REPRISE — ÉTAT APRÈS R21

**Ne pas confondre avec les trois grands blocs de l'audit (§6).** Ces dix blocs suivent les
**dépendances réelles d'implémentation**, pas un découpage thématique.

### BLOC 0 — Décision en attente : 28 canaux Android

| Rubrique | Contenu |
|---|---|
| **Objectif** | Décider du nombre et du contenu des canaux de notification Android |
| **Problème initial** | 6 canaux créés, jamais recréés. `enableVibration` codé en dur. Le modèle « canal = comportement figé » est imposé par Android, pas par nous |
| **Travaux réalisés** | R21 a produit les **preuves** nécessaires : `CanauxQuatreConfigurations.kt` (450 l.), `CanauxAntiContournement.kt` (205 l.), `sortie_canaux_quatre_configurations.txt` (85 l.), étude d'impact A/B/C (`c1a0eae`, `tool/journaux/r21_comparaison_A_B_C.md` 194 l.) |
| **Décisions utilisateur** | **AUCUNE. Décision toujours en attente.** C'est la seule décision explicitement listée comme telle dans `CLOTURE_20261129.md` §3.6 |
| **Travaux restants** | La décision elle-même, puis l'implémentation |
| **Dépendances** | Conditionne **BLOC 4** et **BL3-A33** |
| **Tests** | Preuves Kotlin disponibles, **non exécutées sur appareil** |
| **Commit de référence** | `c1a0eae` (étude), `17f9f58` (double de canal) |
| **Statut** | **EN ATTENTE DE DÉCISION UTILISATEUR** |

### BLOC 1 — Correction D1 : préfixe littéral des notifications

| Rubrique | Contenu |
|---|---|
| **Objectif** | Corriger la clé logique `flutter.hippique_pending_notifs` qui produisait la clé physique `flutter.flutter.…` |
| **Problème initial** | Défaut historique : la clé écrite par Dart était **déjà** préfixée, donc `shared_preferences` ajoutait un second `flutter.` |
| **Travaux réalisés** | **Corrigé.** `PrefsFlutter.kt` (nouveau, 159 l.), `HippiqueWorker.kt` (`66cef8c`), `notif_file_v2.dart` (`kCleLogiqueFileNotifs` l.33, `kCleLogiqueFautive` l.39), migration sérialisée (`15730fa`), `r21_migration_prefixe` 9/9 |
| **Décisions utilisateur** | Règle acquise : `flutter.` + clé logique, constantes Kotlin dans le référentiel physique |
| **Travaux restants** | **Validation Android réelle** uniquement |
| **Dépendances** | Bloque **BLOC 4** |
| **Tests** | `r21_migration_prefixe` 9/9 · `r20_prefixe_pending_notifs` · `r21_t5_c1a_migration_sous_chaine` · miroirs Worker ×7 |
| **Commit de référence** | `66cef8c`, `15730fa`, `5712cb6` |
| **Statut** | **TERMINÉ TECHNIQUEMENT — VALIDATION ANDROID RESTANTE** |

### BLOC 2 — D18 : rechargement et préservation des poids

| Rubrique | Contenu |
|---|---|
| **Objectif** | Garantir qu'aucun poids n'est perdu si le JSON de `ia_poids_v3` est illisible |
| **Problème initial** | `} catch (_) {}` : une erreur de décodage faisait **disparaître** les poids sans trace |
| **Travaux réalisés** | Journal `ia_poids_fautif_v1` : append-only, dédoublonné par SHA-256, `List.unmodifiable`, **sans plafond ni purge**. `decoderPreservation` accepte **3 formes** dont le texte brut historique ⇒ les anciennes données restent lisibles. `reload()` **inexistant** retiré (`dbadada`), garde d'incertitude réelle ajoutée |
| **Décisions utilisateur** | Protection absolue des poids (**D1**, §4) |
| **Travaux restants** | **Validation Android réelle**. La règle « premier témoin conservé » a été **supprimée** par `c5c9bb2` ; elle n'a **jamais été explicitement validée** ⇒ ce point est une **réserve** ouverte, pas une décision |
| **Dépendances** | Aucune. Peut avancer seul |
| **Tests** | `r21_d18_preservation_poids` 10/10 · `r21_d18_preservation_module` · `r21_d18_protection_complete` · `d18_recharger_poids_mesure` · `mesure_somme_poids.dart` |
| **Commit de référence** | `c5c9bb2`, `15730fa`, `dbadada`, `1c7c712` |
| **Statut** | **TERMINÉ TECHNIQUEMENT — VALIDATION ANDROID RESTANTE** |
| **Limite** | Les **seuls lecteurs** du journal sont le site de préservation (`ia_memory_service.dart` l.3194, l.3206) et `backup_service.dart` l.434. Il n'est **jamais** lu par le calcul IA. C'est ce qui garantit qu'il ne peut pas influencer l'apprentissage. |

### BLOC 3 — Rechargements manquants des cinq services

| Rubrique | Contenu |
|---|---|
| **Objectif** | Cinq services ne rechargeaient pas leur état après restauration/écriture externe |
| **Problème initial** | État en mémoire divergent du stockage après une restauration |
| **Travaux réalisés** | R21 a traité une partie : `6e58acd` (« ne pas confondre en mémoire et persisté », fausse vérification retirée), `f092ddd` (widget natif au périmètre de reset), `f787df1` (famille reset, 7 fichiers), `d2f3eba` (`ia_rapport_hebdo_v1` au périmètre) |
| **Travaux restants** | La couverture **complète** des cinq services n'est pas démontrable à partir des documents disponibles. Voir §13, limite L-02 |
| **Dépendances** | Conditionne **BLOC 5** (A3 suppose des services cohérents) |
| **Tests** | `r21_t6_inventaire_persistance`, `r21_t6_exhaustivite_perimetre`, `r21_t6_sommeil_reset` |
| **Commit de référence** | `6e58acd`, `f092ddd`, `f787df1`, `d2f3eba` |
| **Statut** | **PARTIELLEMENT RÉALISÉ** |

### BLOC 4 — Notifications : défauts mesurés restants

| Rubrique | Contenu |
|---|---|
| **Objectif** | Rendre les notifications fiables : pas de perte silencieuse, pas de doublon, config respectée |
| **Problème initial** | **D3** (`alerter30MinAvantDepart` sans `dejaParI`, `KEY_NOTIF_SENT` marqué **avant** envoi) · **D6** (`result.success(true)` inconditionnel) · **D9** (`take(200)` garde les **plus anciens**) · **D10** (`_addAlert` sans contrôle de config) · **D11/D12/D13** (statuts PMU) · plus `verifierCotesChute` **0 appelant** |
| **Travaux réalisés** | **Beaucoup.** Propriétaire natif unique de la file (`aecbfca`, `a084dc8`), identifiant de dédup non brûlé avant persistance (`be516e4`), **identifiant de dédup jamais persisté** corrigé (`76cacc4`), fenêtre de perte fermée (`cedfcf6`), course mesurée puis fermée (`d6f78c7`), **trois responsabilités séparées** (`bf9c997`), `verifierCotesChute` **supprimée** conformément à **D2** |
| **Décisions utilisateur** | **D2** (suppression des notifications de cotes), **D3** (acquisition et suivi conservés), **D4** (historiques conservés) |
| **Travaux restants** | **BL3-A31** (les 17 champs d'`AlertConfig` ne sont **pas** lus en arrière-plan — seule la traçabilité a été ajoutée) · **BL3-A33** (vibration, bloqué par BLOC 0) · **D9 `take(200)`** : correction **à valider** (voir §9, point 9) |
| **Dépendances** | **Bloqué partiellement par BLOC 0** (décision canaux) et **BLOC 1** (fait) |
| **Tests** | `f6` 8/8 · `r21_section4` 12/12 · `r21_t7_proprietaire_natif` · `r21_t8_aucune_perte_silencieuse` · `r21_file_v2_routage` · `r21_notif_file_v2_production` · `r21_section3_file_notifications` · `r21_section3_c1b_worker_reecriture` · `r21_section6_worker_lectures` |
| **Commit de référence** | `4661ba6`, `aecbfca`, `be516e4`, `76cacc4`, `cedfcf6`, `d6f78c7`, `bf9c997` |
| **Statut** | **PARTIELLEMENT RÉALISÉ** |

### BLOC 4bis — Statuts PMU

| Rubrique | Contenu |
|---|---|
| **Objectif** | Traiter D11/D12/D13 : statuts de course et de réunion |
| **Problème initial** | Mesuré : **11** courses non définitives sur 316 (`ARRIVEE_DEFINITIVE_COMPLETE` 298, `FIN_COURSE` 10, `COURSE_ANNULEE` 7, `ARRIVEE_PROVISOIRE_NON_VALIDEE` 1). Les statuts de **réunion** (`TERMINEE` 40, `ANNULEE` 1, `PROGRAMMEE` 1) ne sont **jamais lus** (`PmuReunion.fromJson` l.75-89) |
| **Travaux réalisés** | R21 a corrigé un point voisin : `5e173b0` — `resultat_officiel_pending_v1` s'est révélé un **mécanisme mort**, et son **motif mensonger a été corrigé** |
| **Travaux restants** | La lecture des statuts de **réunion**. Non traitée |
| **Dépendances** | Indépendant. Peut avancer seul |
| **Tests** | Aucun test dédié aux statuts de réunion |
| **Commit de référence** | `5e173b0` (correctif voisin uniquement) |
| **Statut** | **PARTIELLEMENT RÉALISÉ** |

### BLOC 5 — A3 : propriétaire unique des écritures

| Rubrique | Contenu |
|---|---|
| **Objectif** | Un **propriétaire unique** des écritures (architecture A3). A1 (verrou Kotlin natif partagé) et A2 (`BEGIN EXCLUSIVE` SQLite) **rejetées** |
| **Problème initial** | E2 a mesuré que deux connexions SQLite ⇒ **la dernière écriture gagne**, sans erreur visible. E9 : aucun registre ne franchit une frontière de moteur (`static` = par isolate) |
| **Décisions utilisateur** | **A3 retenue dans son principe**, `VALIDÉE` ; **l'implémentation détaillée n'est PAS validée** (MethodChannel, FIFO durable, preuve par relecture) |
| **Travaux réalisés** | R21 a **mesuré** : inventaire exhaustif des **44 opérations** (`59faad3`), anomalie de transaction **mesurée**, puis **corrigée** (`ec52120`). Prévention de la fuite de contexte : `_txn` remplacé par un contexte **Zone** (`_cleZone`, `_ZoneTxn`, `_chaineTransactions`, `StateError` en cas de fuite). `6ea0a54` (relecture avant réécriture dans le Worker) |
| **Travaux restants** | Le **propriétaire unique** lui-même : non implémenté. Preuve d'unicité (`FileChannel.tryLock`) : **proposée, non implémentée, non exécutée**. `android:process` : **absent** du manifeste source, mais le **manifeste fusionné n'est pas vérifiable sans build Android** ⇒ **[NON MESURÉ]** |
| **Dépendances** | Conditionne **BLOC 6** et **BLOC 7** |
| **Tests** | `r21_a3_transaction_concurrence` · 73 assertions JVM (`4072f22`) |
| **Commit de référence** | `59faad3`, `ec52120`, `6ea0a54` |
| **Statut** | **PARTIELLEMENT RÉALISÉ** — la mesure et la correction transactionnelle sont faites, l'architecture A3 ne l'est pas |
| **Limite** | Un `object` Kotlin est unique **par classloader par processus**. Deux processus (`android:process`) ⇒ deux singletons. **Non mesurable ici** |

### BLOC 6 — Migration SQLite V5

| Rubrique | Contenu |
|---|---|
| **Objectif** | Schéma à **deux tables** (`pronostic_contenus` + `pronostic_confirmations`) résolvant le conflit UNIQUE sans contournement |
| **Problème initial** | Conflit UNIQUE non résoluble avec un seul schéma |
| **Travaux réalisés** | **Expérimenté 59/59** (E3), **NON INTÉGRÉ**. Vérifié au jalon : `kVersionSchema = 4` dans `schema_sqlite.dart` l.32 ⇒ **le schéma V5 n'est pas en production** |
| **Décisions utilisateur** | Schéma à deux tables **VALIDÉ** |
| **Travaux restants** | **L'intégration complète.** L'expérience réussie n'est **pas** une correction intégrée |
| **Dépendances** | Résout **D14 (A→B→A)** · conditionné par **BLOC 5** |
| **Tests** | E3 : 59/59 · E4 : 5 000 lignes · E5 : interruption/reprise |
| **Commit de référence** | Aucun commit d'intégration |
| **Statut** | **À RÉALISER** (conception validée, prototype testé, **zéro intégration**) |

### BLOC 7 — Journal de reprise d'apprentissage

| Rubrique | Contenu |
|---|---|
| **Objectif** | Journal de reprise **à deux phases** protégeant l'apprentissage contre les interruptions |
| **Problème initial** | Un apprentissage interrompu peut laisser un état incohérent |
| **Travaux réalisés** | R21 a posé une brique connexe : `6e58acd` — ne pas confondre « en mémoire » et « persisté », **fausse vérification retirée**. Le journal `ia_poids_fautif_v1` (BLOC 2) est un journal de **préservation**, **pas** de reprise |
| **Travaux restants** | Le journal à deux phases lui-même. **Non implémenté** |
| **Décisions utilisateur** | **PROPOSÉ**, non validé |
| **Dépendances** | Conditionné par **BLOC 5** |
| **Commit de référence** | Aucun |
| **Statut** | **À RÉALISER** |

### BLOC 8 — Mesures Android réelles

| Rubrique | Contenu |
|---|---|
| **Objectif** | Mesurer tout ce qui est `[NON MESURÉ]` : manifeste fusionné, Worker, `WorkManager`, notifications, canaux, SQLite Android (WAL, `busy_timeout`) |
| **Problème initial** | Aucun appareil disponible ⇒ toute conclusion Android serait une hypothèse |
| **Travaux réalisés** | R21 a **considérablement réduit** le périmètre non mesuré **sans appareil** : harnais JVM **73 assertions sur le composant Kotlin réel** (`4072f22`), garde-fou de compilation contre le vrai `android.jar` (`dbadada`), reclassement des fichiers dits bloqués (**deux causes, pas dix**, `2b31645`), `a0_06` et `a4_lot2` (deux causes distinctes, `4cf238e`), sas de test de canal (`17f9f58`) |
| **Travaux restants** | **Tout ce qui exige l'appareil.** Aucune substitution possible |
| **Dépendances** | Aucune — mais **conditionne la validation de presque tous les autres blocs** |
| **Tests** | Harnais JVM (73 assertions) · `MoteurDartArrierePlan.kt` (prototype, 256 l.) |
| **Commit de référence** | `4072f22`, `dbadada`, `2b31645`, `4cf238e`, `17f9f58` |
| **Statut** | **PARTIELLEMENT RÉALISÉ** — et **structurellement bloqué** pour le reste |
| **Interdit** | Demander à l'utilisateur de reconnecter le téléphone : **hors périmètre de mes moyens**. La mesure reste à faire **par l'utilisateur** |

### BLOC 9 — A-2 / A-3 : acquisition PMU et restriction HTTP 420

| Rubrique | Contenu |
|---|---|
| **Objectif** | Compléter l'acquisition PMU authentique (pronostics) et traiter la restriction HTTP 420 |
| **Problème initial** | Le serveur renvoie **420**. Contourner est **interdit** par **D9** |
| **Travaux réalisés** | **Aucun** sur le contournement — c'est la décision. Le périmètre reste bloqué |
| **Travaux restants** | Dépend d'un changement **externe** (PMU) ou d'une décision utilisateur sur une autre voie d'accès légitime |
| **Dépendances** | **Externe** |
| **Commit de référence** | Aucun |
| **Statut** | **BLOQUÉ PAR UNE RESTRICTION EXTERNE** |

### §8.1 — Ordre réel des travaux restants (dépendances, pas préférences)

```
BLOC 0  décision 28 canaux ──┐
BLOC 9  HTTP 420 (externe)   │ (parallélisables : aucune dépendance)
BLOC 2  D18 → validation     │
BLOC 3  rechargements ───────┴─► BLOC 5 (A3) ──┬─► BLOC 6 (SQLite V5)
                                               └─► BLOC 7 (journal reprise)
BLOC 4  notifications ◄── BLOC 0 + BLOC 1 (fait)
BLOC 8  mesures Android ◄── valide TOUS les blocs ci-dessus
```

**Lecture honnête :** les blocs **0, 2, 3, 9** peuvent avancer **maintenant**. Les blocs **5, 6, 7**
sont chaînés. Le bloc **8** ne peut pas être débloqué par moi : il exige un appareil.

---

## §9 — LES ONZE POINTS HORS BLOCS — STATUT INDIVIDUEL

Source : `docs/FEUILLE_DE_ROUTE_REPRISE_20261130.md` §« Points ouverts SANS bloc assigné ».
**Chaque point est conservé.** Aucun n'est supprimé. Le statut est celui **mesuré au jalon
`72f328f`**, pas celui supposé.

| # | Point | Nature d'origine | Statut au jalon | Preuve mesurée |
|---|---|---|---|---|
| **1** | `_mettreAJourCalibration` — **idempotence** | Jamais mesurée. À instrumenter | **À RÉALISER** | Toujours appelé depuis `ia_memory_service.dart` l.4078. **Aucune instrumentation d'idempotence ajoutée par R21.** Non mesuré |
| **2** | Lecteurs résiduels de `cote_mouvements_live_v1` après suppression des 2 notifications | `[NON MESURÉ]` | **PARTIELLEMENT RÉALISÉ** | **Mesuré maintenant** : la clé est toujours **écrite** (`cote_tracker_service.dart` l.641) et toujours **sauvegardée** (`backup_service.dart` l.502), et **explicitement préservée** par le nettoyage natif (`NettoyageCotesObsoletes.kt` l.19, `MainActivity.kt` l.64). Conforme à **D3**. **Reste à savoir : qui la LIT.** Aucun lecteur Kotlin identifié ⇒ le suivi des mouvements est conservé mais son consommateur natif n'est pas démontré |
| **3** | `verifierCotesChute` (l.1956-2002) : **0 appelant** | Code mort à trancher | **TERMINÉ ET VALIDÉ — NE PAS RÉINTRODUIRE** | **Supprimée.** Vérifié : plus aucune définition ; seules 4 **commentaires** la mentionnent (`alert_service.dart` l.483, l.501, l.3079 ; `backup_service.dart` l.632). Sa suppression découle de **D2** |
| **4** | D7 : `_doRefresh` `if (_loading) return` ⇒ **demande perdue sans trace** | File d'attente à concevoir | **À RÉALISER** | Vérifié : `data_refresh_service.dart` l.764 `if (_loading) return;` **toujours présent**, et **aucune** file d'attente (`grep` sur `_demandeEnAttente`, `_refreshEnAttente`, `fileAttente` ⇒ **0 résultat**). R21 a ajouté 103 lignes au fichier mais **pas** cette correction |
| **5** | D16 : deux `generationCache` séparés | Compteur global proposé | **PARTIELLEMENT RÉALISÉ** | `alert_service.dart` a désormais **un** `_generationCache` unique (l.727), incrémenté l.4476, contrôlé l.1036/l.1041 — **c'est un progrès réel**. Mais `pmu_provider.dart` conserve un **`_generationGainManuel` distinct** (l.711, 8 usages). **Deux compteurs subsistent**, pour des objets différents. Le compteur **global** proposé n'existe pas |
| **6** | D14 : A→B→A perdu | Résolu par BLOC 6, **pas avant** | **BLOQUÉ PAR UNE DÉPENDANCE** | `ia_archive_service.dart` conserve `_moisARepersister` (l.254) et `_evictionsNonArchivees` (l.245). Schéma V5 **non intégré** (`kVersionSchema = 4`) ⇒ le point ne peut pas être résolu |
| **7** | `utilisableAvantCourse` **absent** du contenu stocké (16 clés) | Réponse tardive peut écraser une référence pré-départ | **TERMINÉ ET VALIDÉ** — **antérieur à R21** | **Corrigé, et pas par R21.** Présent dans le contenu stocké : `depot_pronostics_externes.dart` l.331, écrit l.361. Commit : `3f4c1e2` (« preuve de non-fuite adossée à l'horloge d'acquisition »). `git diff 0168d3f..HEAD` sur ce fichier = **vide** ⇒ R21 n'y a pas touché. La feuille du 30/11 était **périmée** sur ce point |
| **8** | `_evictionsNonArchivees` / `_moisARepersister` **mémoire seule** | Perdus au redémarrage | **À RÉALISER** | Confirmé : `ia_archive_service.dart` l.245 et l.254 sont des `List`/`Set` **en mémoire**, `clear()` l.526/l.528. Aucune persistance. **Non corrigé** |
| **9** | D8 : `take(200)` garde les **plus anciens** | Correction à valider | **EN ATTENTE DE DÉCISION UTILISATEUR** | Toujours présent : `alert_service.dart` l.1126 `_sentAlertIds.take(200).toList()`. **Aucune correction appliquée** — la décision (garder les 200 **plus récents** ?) appartient à l'utilisateur, et l'impact est comportemental |
| **10** | Purge 90 jours **jamais exécutée** | Interdite par la consigne de clôture | **EN ATTENTE DE DÉCISION UTILISATEUR** | Constante présente (`ia_memory_service.dart` l.183 `_maxPronosticsAge = 90`) et politique écrite (`politiques_conservation.dart` l.173). **La purge n'a pas été exécutée.** C'est conforme à **D8** et à l'interdiction explicite. Décision d'exécution à prendre |
| **11** | `_resetEnCours` bloqué à `true` après interruption | Non mesuré en exécution | **TERMINÉ ET VALIDÉ** | **Corrigé.** `alert_service.dart` l.4541-4542 : `} finally { _resetEnCours = false; }` avec le commentaire « Libération inconditionnelle, même sur exception : sans ce `finally`, une erreur laisserait le service muet jusqu'au redémarrage. » Le point de la feuille du 30/11 est **périmé**. **Réserve :** le `finally` protège d'une **exception Dart**, pas d'un **kill de processus** — ce dernier cas reste **non mesurable ici** |

### §9.1 — Bilan des onze points

| Statut | Points | Décompte |
|---|---|---|
| **TERMINÉ ET VALIDÉ** | 3 (`verifierCotesChute`), 7 (`utilisableAvantCourse`), 11 (`_resetEnCours`) | **3** |
| **PARTIELLEMENT RÉALISÉ** | 2 (`cote_mouvements_live_v1`), 5 (`generationCache`) | **2** |
| **À RÉALISER** | 1 (`_mettreAJourCalibration`), 4 (D7), 8 (mémoire seule) | **3** |
| **EN ATTENTE DE DÉCISION UTILISATEUR** | 9 (D8 `take(200)`), 10 (purge 90 j) | **2** |
| **BLOQUÉ PAR UNE DÉPENDANCE** | 6 (D14) | **1** |

**Deux corrections d'état importantes par rapport à la feuille du 30 novembre :**
- Le point **11** (`_resetEnCours`) **était déjà résolu** par un `finally` — la feuille du 30/11
  ne le mentionnait pas.
- Le point **7** (`utilisableAvantCourse`) **était déjà résolu** en `3f4c1e2`, avant R21.
- Le point **3** est **résolu par suppression** et ne doit **jamais** réapparaître.

---

## §10 — TABLEAU CHRONOLOGIQUE NUMÉROTÉ DE TOUS LES CHANTIERS

**Convention de lecture :** l'ordre suit les **dépendances techniques réelles** et la chronologie
constatée. Il ne suit **aucune** préférence arbitraire. Un chantier ne peut démarrer que si tous
ceux dont il dépend sont dans un état compatible.

Les 9 statuts autorisés sont : **TERMINÉ ET VALIDÉ** · **TERMINÉ TECHNIQUEMENT — VALIDATION
ANDROID RESTANTE** · **PARTIELLEMENT RÉALISÉ** · **EN COURS** · **À RÉALISER** · **EN ATTENTE DE
DÉCISION UTILISATEUR** · **BLOQUÉ PAR UNE DÉPENDANCE** · **BLOQUÉ PAR UNE RESTRICTION EXTERNE** ·
**STATUT NON DOCUMENTÉ**.

### §10.1 — Chantiers TERMINÉS (ne pas rouvrir)

| # | Chantier | Nature | Preuve de clôture | Statut |
|---|---|---|---|---|
| 1 | Chantiers antérieurs clos (identité cheval, `robe`, tables, non-fuite, DATAHIPPIQUE, fuseau DST, M7-a mesuré, contrôle identité PMU) | Production | `docs/CLOTURE_20261129.md` §3.4 — 8 points | **TERMINÉ ET VALIDÉ** (sauf M7-a : mesuré, correctif non implémenté) |
| 2 | **Lot A6** (+ A6-S) | Production + harnais | `5fe2413`, `5ecea51`, `bf99f91`, `0a0b299`, `252e721`, `fee0fea` | **TERMINÉ ET VALIDÉ** |
| 3 | **B-0** socle de types purs gains PMU | Production | `b485e19` | **TERMINÉ ET VALIDÉ** |
| 4 | **B-1** champs de gain persistés (stockage seul) | Production | `034dff4` | **TERMINÉ ET VALIDÉ** |
| 5 | **B-2** arrivée officielle structurée | Production | `67e70ad` | **TERMINÉ ET VALIDÉ** |
| 6 | **B-2 bis** ex æquo + rangs/badges | Production | `7854b43` | **TERMINÉ ET VALIDÉ** |
| 7 | **B-3** moteur pur de résolution des gains | Production | `6fb0e2c` | **TERMINÉ ET VALIDÉ** |
| 8 | **B-4** (subdivisions 4.1 → 4.7) | Production + tests | `dd9538a`, `fc8a3d1`, `b4e2394`, `2695c5f`, `a18d545`, `a54d9af`, `df929a9`, `6307a51`, `ed36f46` | **TERMINÉ ET VALIDÉ** |
| 9 | Raccordement final Best Bet (honnêteté des cotes) | Production | `a63d737` | **TERMINÉ ET VALIDÉ** |
| 10 | **B-5 / B5b / B5c** (étapes 1→7) | Production + 100+ tests | `4563110` ; `RAPPORT_BLOC3.md` l.2993 | **TERMINÉ ET VALIDÉ** — **ne pas réintroduire** |
| 11 | **B1-T12** gains officiels tardifs (étapes 0→2, lots 2-A/2-B/2-C, P1) | Production | 11 commits, `d340666` → `412edba` | **TERMINÉ ET VALIDÉ** |
| 12 | **V10 / T2** étoiles premium + classification au passage de minuit | Production + test | `24a3bfc`, `16610df` | **TERMINÉ ET VALIDÉ** — **ne pas réintroduire** |
| 13 | Poids IA — persistance des critères 18/19 | Production | `56f0c6f`, `7654578` | **TERMINÉ ET VALIDÉ** |
| 14 | **IAStatScreen** — construction (≈25 commits v10.25→v10.37) | Production | `c7a15a4` → `8c8cf33` | **TERMINÉ ET VALIDÉ** (construction ; contenu à corriger : BL2-A09) |
| 15 | **MesPariScreen** — existence + couverture P4/P5 | Production + tests | `5ecea51`, `bf99f91` | **TERMINÉ ET VALIDÉ** (datation à corriger : BL3-A05/A29) |
| 16 | **BLOC 1 de l'audit** — 20 anomalies | Production | `fd8348e` → clôture : `+3308` EXIT=0, 19 fichiers | **TERMINÉ ET VALIDÉ** — **ne pas rouvrir** |
| 17 | **R21** — 40 commits | Production + tests + harnais | `0168d3f..72f328f` · 4 311 tests · 0 err / 0 warn | **TERMINÉ TECHNIQUEMENT — VALIDATION ANDROID RESTANTE** (voir §10.2) |

### §10.2 — Chantiers R21 pris individuellement

| # | Chantier R21 | Bloc / point visé | Statut |
|---|---|---|---|
| 18 | File de notifications sécurisée + propriétaire natif unique | BLOC 4 · A34 | **TERMINÉ TECHNIQUEMENT** |
| 19 | Déduplication : identifiant jamais brûlé, puis jamais persisté (2 défauts réels) | BLOC 4 | **TERMINÉ TECHNIQUEMENT** |
| 20 | Trois responsabilités séparées (`priseEnCharge`) | BLOC 4 | **TERMINÉ TECHNIQUEMENT** |
| 21 | Préfixe `flutter.` + migration sérialisée | BLOC 1 · A32 | **TERMINÉ TECHNIQUEMENT** |
| 22 | D18 préservation des poids + journal `ia_poids_fautif_v1` | BLOC 2 | **TERMINÉ TECHNIQUEMENT** |
| 23 | Mode Sommeil (cache RAM, reset, cohérence Kotlin) | A11 | **TERMINÉ TECHNIQUEMENT** |
| 24 | Famille reset — une seule cause, sept fichiers | A07→A18 (partiel) | **TERMINÉ TECHNIQUEMENT** |
| 25 | Défaut transactionnel `DepotSqlite` + contexte Zone | BLOC 5 | **TERMINÉ TECHNIQUEMENT** |
| 26 | 3 défauts de lecture native | BLOC 1 | **TERMINÉ TECHNIQUEMENT** |
| 27 | Surveillance ELO dynamique | BLOC 2 (nouveau) | **TERMINÉ TECHNIQUEMENT** |
| 28 | Harnais JVM — 73 assertions sur Kotlin réel | BLOC 8 | **TERMINÉ ET VALIDÉ** (harnais) |
| 29 | `resultat_officiel_pending_v1` — mécanisme mort + motif mensonger | BLOC 4bis | **TERMINÉ ET VALIDÉ** |
| 30 | 8 états par tâche dans le Worker | A31 (partiel) | **PARTIELLEMENT RÉALISÉ** |
| 31 | Étude d'impact A/B/C + prototype C | BLOC 0 | **PARTIELLEMENT RÉALISÉ** (prototype non intégré) |
| 32 | Hygiène d'analyse (4 avertissements → 0) | Hygiène | **TERMINÉ ET VALIDÉ** |
| 33 | Corrections de mes propres dispositifs de test (D18, ELO, section 4) | Testabilité | **TERMINÉ ET VALIDÉ** |

### §10.3 — Chantiers RESTANTS, dans l'ordre de dépendance

| # | Chantier | Dépend de | Validation Android | Statut |
|---|---|---|---|---|
| 34 | **Décision utilisateur : 28 canaux Android** (BLOC 0) | aucune | Non | **EN ATTENTE DE DÉCISION UTILISATEUR** |
| 35 | **Décision utilisateur : BL2-A19** (réécrire `A4-4-T9` ?) | aucune | Non | **EN ATTENTE DE DÉCISION UTILISATEUR** — **bloque le chantier 42** |
| 36 | **Décision utilisateur : D8 `take(200)`** (§9, pt 9) | aucune | Non | **EN ATTENTE DE DÉCISION UTILISATEUR** |
| 37 | **Décision utilisateur : BL2-A16** (réactiver 3 écrans ? 1 958 lignes) | aucune | Non | **EN ATTENTE DE DÉCISION UTILISATEUR** |
| 38 | **Décision utilisateur : exécuter la purge 90 j** (§9, pt 10) | aucune | Non | **EN ATTENTE DE DÉCISION UTILISATEUR** |
| 39 | **Décision utilisateur : BLOC 6** — intégrer le schéma V5 | BLOC 5 | Oui | **BLOQUÉ PAR UNE DÉPENDANCE** |
| 40 | **Validation Android de R21** (BLOC 8) | un appareil | **Oui, obligatoire** | **À RÉALISER — par l'utilisateur** |
| 41 | **Chantier BLOC 1 (corrections)** — A22, A23, A24, A26, A27 | aucune (le BLOC 1 **d'audit** est clos ≠ les **corrections** sont faites) | Oui | **À RÉALISER** |
| 42 | **Chantier BLOC 2** — 22 anomalies BL2 + 8 BL3 rattachées | #35 **et #41** (A26 doit être corrigé **avant** A01/A02) | Oui si UI touchée | **À RÉALISER** |
| 43 | **Chantier BLOC 3** — datation (F1 : A05, A29, A35, A37) | A30 | Oui | **À RÉALISER** |
| 44 | **Chantier BLOC 3** — paramètres Profil sans effet (11 constats restants) | A11 fait | Oui | **À RÉALISER** |
| 45 | **Chantier BLOC 3** — intégrité sauvegarde (A40, A41, A42, A44) | A43 | Oui | **À RÉALISER** |
| 46 | **Chantier BLOC 3** — A31 (17 champs `AlertConfig` hors premier plan) | #34 | **Oui, obligatoire** | **À RÉALISER** |
| 47 | **Chantier BLOC 3** — A21, A36, A38, A39, A48, A49, A50 | — | Partiel | **À RÉALISER** |
| 48 | **BLOC 3 technique** — rechargements des 5 services (couverture complète) | — | Oui | **PARTIELLEMENT RÉALISÉ** |
| 49 | **BLOC 4bis** — statuts de réunion PMU | — | Oui | **PARTIELLEMENT RÉALISÉ** |
| 50 | **BLOC 5** — architecture A3 (propriétaire unique) | BLOC 3 technique (#48) | Oui | **À RÉALISER** |
| 51 | **BLOC 7** — journal de reprise d'apprentissage | BLOC 5 (#50) | Oui | **À RÉALISER** |
| 52 | **§9 pt 1, 4, 8** — idempotence calibration, D7, persistance archive | — | Partiel | **À RÉALISER** |
| 53 | **§9 pt 2, 5** — lecteurs de `cote_mouvements_live_v1`, compteur global | — | Non | **PARTIELLEMENT RÉALISÉ** |
| 54 | **BLOC 9** — acquisition PMU / HTTP 420 | externe | Non | **BLOQUÉ PAR UNE RESTRICTION EXTERNE** |
| 55 | **M7-a** — correctif du non-déterminisme | décision | Oui | **STATUT NON DOCUMENTÉ** |

### §10.4 — Futurs chantiers obligatoires (déjà décidés)

| # | Chantier | Dépend de | Statut |
|---|---|---|---|
| 56 | **Étude mathématique conjointe de l'IA** (ChatGPT + Genspark + validation utilisateur) | #40, #41, #42 | **À RÉALISER** |
| 57 | **Affichage adaptatif + zoom tactile global** (une APK, portrait/paysage, pincer, déplacer, retour simple ; Galaxy S/A/M/Z Fold/Z Flip/Tab S/Tab A compatibles) | #40 | **À RÉALISER** |
| 58 | **Audit TOTAL de l'application** (100 % : 3 blocs, 10 blocs techniques, 11 points, IA et apprentissage, TOP3/ELO, laboratoire, IA interactive, outils de vérification/test/évaluation/diagnostic, statistiques, PROFIL, écrans/menus/sous-menus/onglets/paramètres, Mes paris + règles PMU, notifications, historiques, import/export, sauvegarde/restauration, réinitialisation/réinstallation, SQLite, widgets, Worker Android, réserves documentées) puis correction, stabilisation, sauvegarde | #40, #41, #42, #43–#55 | **À RÉALISER** |
| 59 | **Test grandeur réelle 10 jours** (état initial validé, sauvegarde J0, 10 jours, sauvegarde J10, comparaison J0/J10, comparaisons laboratoire 1.40 / 1.30 / 0.0) | #58 | **À RÉALISER** |
| 60 | **Agent IA indépendant local** (sans API externe ; Galaxy S24 Ultra SM-S928B/DS, 12 Go, 1 To ; mémoire et raisonnement propres ; apprentissage autonome ; conversation écrite et vocale ; analyse hippique indépendante ; Tiercé/Quarté+/Quinté+ ; contrôle qualité indépendant ; supervision des outils IA ; notifications activables avec plages horaires ; remplacement de l'IA interactive après validation ; affichage adaptatif + zoom) | #59 | **À RÉALISER** |
| 61 | **Compte utilisateur + synchronisation multi-appareils** — **IMPÉRATIVEMENT LE DERNIER** | #60 | **À RÉALISER** |

**Contraintes du chantier 61, déjà fixées :** mesurer les **volumes réels** (APK, données,
historiques, mémoires IA) **avant** de choisir une architecture. **Aucune solution cloud n'est
sélectionnée à ce jour.** Ne commencer qu'après finalisation de l'application **et** de l'agent IA.

---

## §11 — OÙ NOUS EN SOMMES, ET QUEL EST LE PROCHAIN CHANTIER

### §11.1 — État exact du développement

| Question | Réponse mesurée |
|---|---|
| Le code est-il sain ? | **Oui** : 4 311 tests verts, 0 échec, `flutter analyze` 0 erreur / 0 avertissement |
| Est-il sauvegardé ? | **Oui** : `main` = `origin/main` = `72f328f`, 1 220 fichiers suivis |
| Les mécanismes protégés sont-ils intacts ? | **Oui**, et par construction : `ia_memory_models.dart` n'a **pas** été touché sur tout R21 |
| L'application est-elle validée ? | **NON.** Aucun comportement Android réel n'a été observé. **Aucun chantier R21 n'est « validé » au sens produit** |
| L'audit est-il terminé ? | **L'audit est livré** (3 blocs, 88 anomalies distinctes). **Les corrections ne sont pas faites** |
| Combien d'anomalies restent ? | **Voir §11.2** — décompte honnêté, sans arrondi complaisant |

### §11.2 — Décompte réel des anomalies restantes

**Méthode :** chaque anomalie est comptée dans **une seule** catégorie, sans arrondi.
Source des chiffres : les tableaux du §6.1 (BLOC 1), §6.2 (BLOC 2), §6.3 (BLOC 3) et §9
(onze points). Ce sont **les mêmes chiffres**, recomptés — pas de nouvelle estimation.

| Source | Total | Terminé (CT/validé) | Partiel | Décision utilisateur | Restant réel |
|---|---|---|---|---|---|
| **BLOC 1 (audit)** | 20 | **12 CT** (A01, A02, A03, A05, A08, A09, A10, A11, A12, A13, A14, A19) | 0 | **5 DU** (A04, A06, A15, A16, A17) | **3 DM** (A07, A18, A20) — documentés, pas corrigés |
| **BLOC 2** | 22 | **0** | 0 | 1 (BL2-A19) + 1 (BL2-A16) = **2** | **20** |
| **BLOC 3 (49 distinctes)** | 49 | **3** (A11, A32, A34) | **5** (A31, A33, A38, A40, A41) | 0 | **41** |
| **Points hors blocs** | 11 | **3** (pts 3, 7, 11) | **2** (pts 2, 5) | **2** (pts 9, 10) | **4** (pts 1, 4, 8, + 1 bloqué : pt 6) |
| **TOTAL** | **102** | **18** | **7** | **9** | **68** |

**Vérification arithmétique :** 20 + 22 + 49 + 11 = **102**. 18 + 7 + 9 + 68 = **102**. ✓

**Lecture honnête de ce tableau :**

- **18 éléments terminés**, dont **3 seulement** sont terminés **et validés sans réserve** (pts 3,
  7, 11 des hors blocs). Les 15 autres sont **TERMINÉS TECHNIQUEMENT — VALIDATION ANDROID
  RESTANTE**.
- **7 partiels** ne sont **pas** des terminés. Ils seront recomptés au fur et à mesure.
- **9 attendent une décision utilisateur** — aucun code ne peut avancer sans elle.
- **68 restent réellement à traiter**, dont **41 sur le seul BLOC 3**.

**Ce que ce décompte ne dit pas :** il ne mesure **pas la difficulté**. BL2-A12 (ROI faux) est
une anomalie unique mais P0. A22 (critère R neutralisé) est une anomalie unique mais P0.
**Le nombre n'est pas la priorité.** Les 6 P0 du §6.3 passent avant les 41 autres.

### §11.3 — Le prochain chantier à commencer

Il y a **trois décisions utilisateur sans dépendance** qui débloquent le plus de travail. Elles
coûtent **zéro ligne de code** et bloquent des chantiers entiers :

| Rang | Décision | Débloque |
|---|---|---|
| **1** | **BL2-A19** — autoriser la réécriture du test `A4-4-T9` ? | **Débloque BL2-A12 (P0 : ROI faux sur les 7 types de pari)** ⇒ ouvre le chantier 42 |
| **2** | **28 canaux Android** (BLOC 0) | Débloque BL3-A33 et BLOC 4 complet (chantier 46) |
| **3** | **BL2-A16** — réactiver ou supprimer 3 écrans morts (1 958 lignes) ? | Ferme un doute permanent sur du code inaccessible |

**Si aucune décision n'est prise, le prochain chantier technique réellement démarrable est le
chantier 42 — BLOC 1 corrections (A22, A23, A24, A26, A27)** : il ne dépend d'aucune décision
utilisateur autre que celle déjà acquise de **protéger les formules**.

**Attention capitale pour le chantier 42 :** A22, A23 et A24 consistent à **raccorder la donnée**.
**Interdiction absolue** de toucher la formule du critère R, `mouvCote: 0.06`, les 19 poids, les
seuils, le gradient, le TOP3, ou de recalculer l'historique. Un recalcul rétroactif
**corromprait l'apprentissage** — c'est écrit dans le rapport d'audit, ce n'est pas une précaution
de style.

### §11.4 — Ce qu'il ne faut PAS refaire

Source : `docs/FEUILLE_DE_ROUTE_REPRISE_20261130.md` §« Ce qu'il ne faut PAS refaire demain »,
17 investigations déjà menées et **mesurées**. Y ajouter, après R21 :

18. Ne pas re-mesurer la convention des clés : `flutter.` + logique, **E1 4/4**, corrigé et
    migré.
19. Ne pas re-chercher les 8 échecs ELO : ils étaient **deux voies de remise absentes du
    harnais**, pas des défauts de production (`ed1ceee`).
20. Ne pas re-diagnostiquer `r21_d18_preservation_poids` : **mes assertions étaient fausses**,
    la production était correcte (`1c7c712`).
21. Ne pas re-chercher `reload()` : il **n'existe pas** et la méthode inventée a été retirée
    (`dbadada`).
22. Ne pas relancer la cartographie automatique des références : elle **échoue** (§6.1).
23. Ne pas re-trancher les 28 canaux : c'est une **décision utilisateur**, pas un travail.
24. Ne pas réintroduire `verifierCotesChute` : sa suppression est une **décision** (**D2**).

---

## §12 — AUTRES ARBITRAGES DOCUMENTÉS À CONSERVER

Au-delà des décisions du §4, ces arbitrages sont établis par les rapports antérieurs et
s'appliquent :

| # | Arbitrage | Source |
|---|---|---|
| Ar1 | **Une correction a UN SEUL chantier responsable.** Aucune duplication entre chantiers | `audit/FEUILLE_DE_ROUTE.md` |
| Ar2 | **A3 retenue dans son principe** ; **A1 et A2 rejetées** (verrou natif partagé, `BEGIN EXCLUSIVE`) | `CLOTURE_20261129.md` §4.1 |
| Ar3 | **Un demandeur soumet une INTENTION (fonction), jamais une valeur finale pré-calculée** (sinon deux traitements calculent depuis le même état périmé et s'écrasent) | `CLOTURE_20261129.md` §4.1 |
| Ar4 | **Aucun arbitrage automatique** des résultats officiels contradictoires | `CLOTURE_20261129.md` §3.5 |
| Ar5 | Le journal de préservation est **append-only, sans plafond, sans purge** : on ne perd jamais une trace de poids fautif | `preservation_donnees.dart` |
| Ar6 | Le double de test doit **réfléchir le stockage**, pas le simuler approximativement (R21 a corrigé une **infidélité de son propre double**, `5712cb6`) | `double_canal_file_notifs.dart` |
| Ar7 | Un test qui **verrouille une anomalie** doit être **signalé comme bloquant**, pas contourné (`BL2-A19`) | `RAPPORT_BLOC2.md` §8.3 |
| Ar8 | Distinguer **« en mémoire »** de **« persisté »** dans toute vérification | `6e58acd` |
| Ar9 | Un **prototype compilé n'est pas une intégration**. `MoteurDartArrierePlan.kt` reste un prototype | `c1a0eae` |
| Ar10 | Ne jamais présenter une **conception validée** ni un **prototype testé** comme une implémentation terminée | mandat §8 |

---

## §13 — LIMITES DE CE DOCUMENT — DÉCLARÉES, NON MASQUÉES

Conformément au mandat (« si une information est introuvable, la signaler clairement »), voici
**tout ce qui n'a pas pu être établi** à partir des documents, rapports et de l'historique Git
disponibles.

| Réf. | Limite | Impact |
|---|---|---|
| **L-01** | **Le détail étape par étape de B5c (1→7) n'existe dans aucun document du dépôt.** Seules l'existence de B5/B5b/B5c, le commit `4563110` et la citation du rapport BLOC 3 sont prouvés | Aucun : B5c est **terminé** et ne sera pas réintroduit. La ventilation reste invérifiable |
| **L-02** | **L'identité nominative des « cinq services » du BLOC 3 technique n'est pas documentée.** R21 a traité plusieurs rechargements (`widget_service`, `ia_memory`, family reset, `ia_rapport_hebdo`), mais la liste des 5 d'origine n'est pas reconstituable | Empêche de **certifier** BLOC 3 technique comme terminé ⇒ statut maintenu **PARTIELLEMENT RÉALISÉ** |
| **L-03** | **Le texte original du mandat R21 n'a jamais été fourni.** Ses §1 et §2 (inventaire, exigence par exigence) n'ont donc pas pu être produits | Les 40 commits sont cartographiés par leur **message et leur diff**, pas par confrontation au cahier des charges initial |
| **L-04** | **`android/build/reports/problems/problems-report.html` (663 l.) est versionné et a été introduit par R21.** C'est un artefact de build, contraire à la règle d'exclusion | Non corrigé : l'intervention est documentaire. **Décision utilisateur requise** sur son retrait |
| **L-05** | **Aucune mesure sur appareil Android réel.** Ni Worker, ni `WorkManager`, ni notification système, ni canal, ni SQLite Android (WAL, `busy_timeout`), ni manifeste fusionné | Tous les statuts « TERMINÉ TECHNIQUEMENT » s'arrêtent à la frontière du code |
| **L-06** | **`surveillance_elo_*` (3 fichiers, 1 154 l.), `mode_sommeil.dart` (230 l.), `data_refresh_service.dart` (+103 l.) n'ont pas été lus ligne à ligne** | Ajouts purs, **0 suppression** ⇒ le risque est faible, mais non nul |
| **L-07** | **Le journal `ia_poids_fautif_v1` n'a aucun plafond ni rétention.** Sa croissance n'est pas bornée | Non mesuré. À surveiller lors de l'audit TOTAL (chantier 58) |
| **L-08** | **La règle « premier témoin conservé » a été supprimée par `c5c9bb2`** sans validation explicite documentée | Réserve ouverte sur BLOC 2. À trancher |
| **L-09** | **Le nombre exact de « 100+ tests » de B5c n'est pas vérifiable** depuis le dépôt au jalon | Ordre de grandeur accepté, chiffre non certifié |
| **L-10** | **`docs/CHANTIER_GLOBAL_RAPPORT_CONSOLIDE(_V2)` sont déclarés PÉRIMÉS** par `CLOTURE_20261129.md` §3.1 | Ils ne sont **pas** cités comme état actuel dans ce document. Conservés pour l'historique uniquement |
| **L-11** | **`docs/PROPOSITIONS_CONFRONTATION_EXTERNE.md` : AUCUNE proposition n'est implémentée.** 10 propositions P1→P10, soumises à validation conjointe | Ne jamais citer comme acquis. C'est un **document de propositions** |
| **L-12** | **Le décompte du §11.2 est exact par construction** (102 = 18 + 7 + 9 + 68), mais il **compte des unités hétérogènes** : une anomalie BLOC 3 de gravité FAIBLE pèse autant qu'un P0. Il ne mesure **pas la difficulté** | À lire avec les 6 P0 du §6.3 en tête, jamais seul |

---

## §14 — INDEX DES DOCUMENTS DE RÉFÉRENCE

**Aucun document antérieur n'a été supprimé.** Conservation intégrale.

### §14.1 — Documents de référence ACTIFS

| Document | Lignes | Statut | Rôle |
|---|---|---|---|
| **`docs/FEUILLE_DE_ROUTE_GENERALE.md`** (ce document) | — | **À JOUR — RÉFÉRENCE UNIQUE** | **Point d'entrée permanent** |
| `docs/CLOTURE_20261129.md` | 1 804 | **À JOUR** pour le chantier du 29/11 | Référence de clôture : 27 sujets, 10 expérimentations E1→E10 |
| `docs/FEUILLE_DE_ROUTE_REPRISE_20261130.md` | 272 | **SUPERSEDED** par ce document, **conservé** | BLOC 0→9, 11 points hors blocs. **Périmé sur 2 points** (§9 : pts 7 et 11 étaient déjà résolus) |
| `audit/SYNTHESE_TROIS_BLOCS.md` | 105 | **ACTIF** | Décompte 92/91/88, 9 familles F1→F9, 6 P0 |
| `audit/RAPPORT_BLOC2.md` | 1 358 | **ACTIF** — audit livré, **corrections non faites** | 22 anomalies BL2, 4 vagues de correction proposées |
| `audit/RAPPORT_BLOC3.md` | 3 847 | **ACTIF** — audit livré, **corrections non faites** | 50 numéros BL3, registre consolidé §20.1, dépendances §21.4 |
| `audit/RAPPORT_CONSOLIDE_BLOC1.md` | 619 | **ACTIF** — clôture | Mesure de clôture, statuts CT/DU/DM par anomalie |
| `audit/RAPPORT_FINAL_BLOC1.md` | 1 102 | **ACTIF** — preuve négative | Démontre l'échec de la cartographie automatique |
| `audit/FEUILLE_DE_ROUTE.md` | 137 | **ACTIF** — règle | « Un seul chantier responsable par correction » (Ar1) |
| `docs/M7A_ETAT_REEL.md` | 260 | **ACTIF** | Non-déterminisme M7-a mesuré, correctif **non implémenté** |
| `docs/AUDIT_FONCTIONNEL_19_CRITERES.md` | 380 | **ACTIF** | Qualification mesurée des 4 critères neutralisés |
| `docs/RAPPORT_CONSOLIDE_CHANTIER.md` | 647 | **PARTIELLEMENT À JOUR** | Parties 1-11 = corrections prouvées ; **Partie 4 (mathématiques) reste PROPOSITION** |
| `docs/PROPOSITIONS_CONFRONTATION_EXTERNE.md` | 904 | **[PROPOSITION] — RIEN D'IMPLÉMENTÉ** | P1→P10, soumises à validation conjointe |
| `tool/journaux/r21_contrat_donnees_flutter_kotlin.md` | 546 | **ACTIF** | Contrat de données Flutter↔Kotlin |
| `tool/journaux/r21_comparaison_A_B_C.md` | 194 | **ACTIF** | Étude d'impact BLOC 0 |
| `tool/journaux/r21_elo_audit_arriere_plan.md` | 197 | **ACTIF** | Audit arrière-plan ELO |

### §14.2 — Documents déclarés PÉRIMÉS — à ne pas citer comme état actuel

| Document | Lignes | Motif |
|---|---|---|
| `docs/CHANTIER_GLOBAL_RAPPORT_CONSOLIDE.md` | 1 687 | Périmé (26/11) — conservé pour l'historique |
| `docs/CHANTIER_GLOBAL_RAPPORT_CONSOLIDE_V2.md` | 2 671 | Périmé (26/11) — conservé pour l'historique |

### §14.3 — Règle de mise à jour de ce document

**À chaque clôture de chantier**, ce document **doit** être actualisé et sauvegardé avec le jalon
correspondant (mandat §12). La mise à jour doit :

1. Passer le statut du chantier concerné à l'un des **9 statuts autorisés**.
2. Renseigner le **commit de clôture** et la **preuve** correspondante.
3. Mettre à jour le **SHA du jalon** en tête de document.
4. **Ne supprimer aucune ligne** : marquer les lignes périmées plutôt que les effacer.

---

## §15 — CLÔTURE

Ce document est **exclusivement documentaire**. Il ne contient **aucune** correction nouvelle,
**aucune** campagne de tests, **aucune** réouverture de chantier clos, **aucun** développement.

**État au jalon `72f328f7eabb4550d3d006ffebe29aee3a058c38`, branche `main` :**

- Code sain : **4 311 tests verts**, **0 échec**, **0 erreur d'analyse**, **0 avertissement**.
- Domaines protégés : **intacts**, et `ia_memory_models.dart` **jamais modifié** sur tout R21.
- Audit : **livré** (3 blocs, 88 anomalies distinctes). **Corrections : largement à faire.**
- Application : **non validée** au sens produit — aucune mesure Android réelle.
- Prochain chantier : **décision BL2-A19**, à défaut **chantier 42 — BLOC 1 corrections
  (A22, A23, A24, A26, A27)**, sans jamais toucher aux formules.
